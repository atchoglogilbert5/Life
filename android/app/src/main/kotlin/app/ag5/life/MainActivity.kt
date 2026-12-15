package app.ag5.life

import android.content.Context
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import androidx.work.*
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.util.Properties
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import javax.mail.*
import javax.mail.internet.*

class MainActivity : FlutterActivity() {
    private val executor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "ops/mail").setMethodCallHandler { call, result ->
            executor.execute {
                try {
                    val data = Mail.command(applicationContext, call.method,
                        call.arguments as? Map<*, *> ?: emptyMap<String,String>())
                    runOnUiThread { result.success(data) }
                } catch (e: Exception) {
                    val message = when(e) {
                        is AuthenticationFailedException -> "Check your Gmail address and Google app password."
                        is IllegalArgumentException -> e.message
                        else -> "Could not access mail. Check your connection and account settings."
                    }
                    runOnUiThread { result.error("mail", message, null) }
                }
            }
        }
    }

    override fun onDestroy() {
        executor.shutdown()
        super.onDestroy()
    }
}

private object Mail {
    private val lock = Any()
    private var storage: android.content.SharedPreferences? = null
    private fun prefs(c: Context) = storage ?: EncryptedSharedPreferences.create(
        c, "ops_mail", MasterKey.Builder(c).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
    ).also { storage = it }

    private fun <T> transaction(c: Context, change: (JSONObject) -> T): T = synchronized(lock) {
        val p = prefs(c)
        val root = JSONObject(p.getString("accounts", "{}")!!)
        val value = change(root)
        check(p.edit().putString("accounts", root.toString()).commit())
        value
    }

    private fun session() = Session.getInstance(Properties().apply {
        for (protocol in listOf("imaps", "smtps")) {
            for (key in listOf("connectiontimeout","timeout","writetimeout"))
                setProperty("mail.$protocol.$key", "20000")
            setProperty("mail.$protocol.ssl.checkserveridentity", "true")
        }
        setProperty("mail.imaps.peek", "true")
    })

    private fun body(p: Part): String {
        if (p.disposition.equals(Part.ATTACHMENT, true)) return ""
        if (p.isMimeType("text/plain")) return p.content.toString().take(5000)
        if (p.isMimeType("text/html")) return android.text.Html.fromHtml(
            p.content.toString(), android.text.Html.FROM_HTML_MODE_LEGACY).toString().take(5000)
        if (p.isMimeType("multipart/*")) {
            val parts = p.content as Multipart
            for (i in 0 until parts.count) {
                val text = body(parts.getBodyPart(i))
                if (text.isNotBlank()) return text
            }
        }
        return ""
    }

    fun command(c: Context, method: String, args: Map<*, *>): Any {
        fun field(k: String) = (args[k] as? String).orEmpty().trim()
        val email = field("email").lowercase()
        val password = field("password").replace(" ", "")
        if (method == "connect" || method == "inbox") {
            val secret = if (method == "connect") {
                require(android.util.Patterns.EMAIL_ADDRESS.matcher(email).matches() && password.length == 16) {
                    "Enter an email and a 16-character Google app password."
                }
                password
            } else transaction(c) { it.getJSONObject(email).getString("secret") }
            session().getStore("imaps").use { store ->
                store.connect("imap.gmail.com", 993, email, secret)
                if (method == "inbox") {
                    val folder = store.getFolder("INBOX")
                    folder.open(Folder.READ_ONLY)
                    val n = folder.messageCount
                    return (n downTo maxOf(1,n-14)).map { i ->
                        val m = folder.getMessage(i)
                        mapOf("from" to m.from?.firstOrNull().toString(), "subject" to m.subject.orEmpty(),
                            "body" to if (m.size > 2000000) "Large message — open Gmail." else body(m))
                    }
                }
            }
            session().getTransport("smtps").use { it.connect("smtp.gmail.com",465,email,secret) }
        }
        val state = transaction(c) { root ->
            val account = root.optJSONObject(email)
            when(method) {
                "connect" -> root.put(email, (account ?: JSONObject().put("active",false)
                    .put("jobs",JSONObject())).put("secret",password))
                "remove" -> root.remove(email)
                "toggle" -> account!!.put("active",args["active"] as Boolean)
                "cancel" -> {
                    val jobs = account!!.getJSONObject("jobs")
                    if (jobs.getJSONObject(field("id")).getString("status") == "Queued") jobs.remove(field("id"))
                }
                "queue" -> {
                    val to = field("to")
                    require(android.util.Patterns.EMAIL_ADDRESS.matcher(to).matches() &&
                        field("subject").isNotEmpty() && field("body").isNotEmpty() &&
                        !field("subject").contains(Regex("[\\r\\n]"))) { "Enter one recipient, a subject and a message." }
                    val jobs = account!!.getJSONObject("jobs")
                    val job = JSONObject().put("to",to).put("subject",field("subject")).put("body",field("body"))
                    require(jobs.keys().asSequence().none {
                        val j = jobs.getJSONObject(it)
                        j.getString("to").equals(to,true) && j.getString("subject")==field("subject") &&
                            j.getString("body")==field("body")
                    }) { "This application already exists." }
                    jobs.put(UUID.randomUUID().toString(),job.put("status","Queued"))
                }
            }
            root.keys().asSequence().map { address ->
                val a = root.getJSONObject(address)
                val jobs = a.getJSONObject("jobs")
                mapOf("email" to address,"active" to a.getBoolean("active"),
                    "jobs" to jobs.keys().asSequence().map { id ->
                        val j = jobs.getJSONObject(id)
                        mapOf("id" to id,"to" to j.getString("to"),"subject" to j.getString("subject"),
                            "status" to j.getString("status"))
                    }.toList())
            }.toList()
        }
        val manager = WorkManager.getInstance(c)
        val network = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
        if (state.any { it["active"] == true }) {
            manager.enqueueUniquePeriodicWork("applications",ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequest.Builder(ApplicationWorker::class.java,15,TimeUnit.MINUTES)
                    .setConstraints(network).build())
            if (method != "list") manager.enqueue(OneTimeWorkRequest.Builder(ApplicationWorker::class.java)
                .setConstraints(network).build())
        } else manager.cancelUniqueWork("applications")
        return state
    }

    fun drain(c: Context) {
        val emails = transaction(c) { it.keys().asSequence().toList() }
        for (email in emails) {
            val a = transaction(c) { it.optJSONObject(email) } ?: continue
            if (!a.getBoolean("active")) continue
            val jobs = a.getJSONObject("jobs")
            val pending = jobs.keys().asSequence().filter { jobs.getJSONObject(it).getString("status")=="Queued" }.toList()
            if (pending.isEmpty()) continue
            try {
                val session = session()
                session.getTransport("smtps").use { smtp ->
                    smtp.connect("smtp.gmail.com",465,email,a.getString("secret"))
                    for (id in pending) {
                        val job = jobs.getJSONObject(id)
                        val message = MimeMessage(session).apply {
                            setFrom(InternetAddress(email))
                            setRecipient(Message.RecipientType.TO, InternetAddress(job.getString("to")))
                            setSubject(job.getString("subject"),"UTF-8")
                            setText(job.getString("body"),"UTF-8")
                            saveChanges()
                        }
                        // Persist the claim before SMTP. Never retry an ambiguous delivery.
                        val claimed = transaction(c) {
                            val current = it.optJSONObject(email)
                            val j = current?.getJSONObject("jobs")?.optJSONObject(id)
                            if (current?.getBoolean("active")==true && j?.getString("status")=="Queued") {
                                j.put("status","Sending · check Sent if interrupted")
                                true
                            } else false
                        }
                        if (!claimed) continue
                        val status = try {
                            smtp.sendMessage(message,message.allRecipients)
                            "Sent"
                        } catch (_: Exception) { "Uncertain · check Gmail Sent" }
                        transaction(c) { it.optJSONObject(email)?.getJSONObject("jobs")?.optJSONObject(id)?.put("status",status) }
                    }
                }
            } catch (_: Exception) {
                // Connection failed before claiming. Periodic work retries queued items.
            }
        }
    }
}

class ApplicationWorker(context: Context, params: WorkerParameters) : Worker(context,params) {
    override fun doWork(): Result {
        Mail.drain(applicationContext)
        return Result.success()
    }
}
