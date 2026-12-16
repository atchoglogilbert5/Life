package app.ag5.life

import android.content.Context
import android.content.Intent
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.common.ConnectionResult
import android.accounts.AccountManager
import android.app.Activity
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.common.api.ApiException
import android.accounts.Account
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.common.api.Scope
import com.google.android.gms.tasks.Tasks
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

private fun googleFailure(e: Exception): String {
    val api = generateSequence<Throwable>(e) { it.cause }.filterIsInstance<ApiException>().firstOrNull()
    val code = api?.statusCode
    if (e is IllegalArgumentException && code == null) return e.message ?: "Reconnect Gmail in Profile."
    return when (code) {
        7 -> "Google is offline. Check your connection and retry."
        10 -> "Google rejected the Android OAuth client (10). Register app.ag5.life with this release signing SHA-1: 99:AD:D1:6A:B5:80:76:4A:65:A6:09:77:08:53:8D:E5:AD:6F:7B:42."
        16, 12501 -> "Google authorization cancelled ($code)."
        12500 -> "Google sign-in failed (12500). Check the OAuth consent screen and test-user access."
        4 -> "Sign into Google on this phone, then reconnect."
        else -> "Google authorization failed (${code ?: e.javaClass.simpleName}). Check the OAuth client and consent settings."
    }
}

private const val gmailScope = "https://mail.google.com/"
private fun requestFor(email: String) = AuthorizationRequest.builder()
    .setAccount(Account(email, "com.google"))
    .setRequestedScopes(listOf(Scope(gmailScope)))
    .build()

private fun tokenFor(c: Context, email: String): String {
    val result = Tasks.await(Identity.getAuthorizationClient(c).authorize(requestFor(email)), 45, TimeUnit.SECONDS)
    require(!result.hasResolution() && result.grantedScopes.contains(gmailScope)) { "Gmail authorization must be renewed in Profile." }
    return requireNotNull(result.accessToken?.takeIf { it.isNotBlank() }) { "Reconnect Google to renew access." }
}

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var selectedEmail: String? = null

    private fun failLogin(message: String = "Google could not connect. Check Google Play services and the Android OAuth registration.") {
        Mail.recordConnectionError(applicationContext,message)
        pending?.error("oauth",message,null)
        pending = null
        selectedEmail = null
    }

    private fun connected(grant: AuthorizationResult) {
        val reply = pending ?: return
        val token = grant.accessToken
        val email = selectedEmail ?: return failLogin("Select a Google account and retry.")
        if (token.isNullOrBlank() || !grant.grantedScopes.contains(gmailScope)) return failLogin("Gmail permission was not granted. Reconnect and allow Gmail access.")
        selectedEmail = null
        pending = null
        executor.execute {
            try {
                val data = Mail.command(applicationContext,"oauth",mapOf("email" to email),token)
                runOnUiThread { reply.success(data) }
            } catch (e:Exception) {
                val reason = if (e is IllegalArgumentException) e.message else "Google permission granted, but Ops could not save or verify the connection (${e.javaClass.simpleName})."
                Mail.recordConnectionError(applicationContext,reason ?: "Gmail verification failed.")
                runOnUiThread { reply.error("oauth",reason,null) }
            }
        }
    }

    override fun onActivityResult(requestCode:Int,resultCode:Int,data:Intent?) {
        super.onActivityResult(requestCode,resultCode,data)
        if (pending == null || requestCode !in listOf(8101, 8102)) return
        if (requestCode == 8101) {
            if (resultCode != Activity.RESULT_OK || data == null) return failLogin("Google account selection cancelled ($resultCode).")
            val email = data.getStringExtra(AccountManager.KEY_ACCOUNT_NAME)
            val type = data.getStringExtra(AccountManager.KEY_ACCOUNT_TYPE)
            if (email.isNullOrBlank() || (type != null && type != "com.google")) return failLogin("No Google account returned by the account picker.")
            selectedEmail = email
            try { authorizeGoogle(email) } catch (e:Exception) { failLogin(googleFailure(e)) }
            return
        }
        // Google may attach a useful ApiException status even to a cancelled result.
        if (data == null) return failLogin("Google consent returned no result ($resultCode). Check OAuth registration and consent.")
        try {
            val grant = Identity.getAuthorizationClient(this).getAuthorizationResultFromIntent(data)
            if (resultCode != Activity.RESULT_OK) return failLogin("Google consent did not complete ($resultCode).")
            connected(grant)
        } catch (e:Exception) { failLogin(googleFailure(e)) }
    }

    private fun connectGoogle() {
        val services = GoogleApiAvailability.getInstance()
        val status = services.isGooglePlayServicesAvailable(this)
        if (status != ConnectionResult.SUCCESS) {
            return failLogin("Google Play services unavailable ($status). Enable or update Google Play services.")
        }
        startActivityForResult(AccountManager.newChooseAccountIntent(null, null, arrayOf("com.google"), null, null, null, null),8101)
    }

    private fun authorizeGoogle(email: String) {
        Identity.getAuthorizationClient(this).authorize(requestFor(email))
            .addOnSuccessListener { result ->
                try {
                    if (result.hasResolution()) {
                        startIntentSenderForResult(result.pendingIntent!!.intentSender,8102,null,0,0,0)
                    } else connected(result)
                } catch (e:Exception) { failLogin(googleFailure(e)) }
            }.addOnFailureListener { failLogin(googleFailure(it)) }
             .addOnCanceledListener { failLogin("Google authorization did not finish.") }
    }
    private val executor = Executors.newSingleThreadExecutor()
    private val calendarExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger,"ops/progress").setMethodCallHandler { call, result ->
            if (call.method=="tokenPage") {
                try {
                    val url="https://github.com/settings/personal-access-tokens/new?name=Ops+Backup&contents=write&target_name=atchoglogilbert5"
                    startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url)))
                    result.success(null)
                } catch (_:Exception) { result.error("link","Open GitHub token settings in your browser.",null) }
                return@setMethodCallHandler
            }
            executor.execute {
                try {
                    val args=call.arguments as? Map<*,*> ?: emptyMap<String,String>()
                    val value=if(call.method=="backup" || call.method=="restore") {
                        Progress.sync(applicationContext,args,call.method=="restore")
                        null
                    } else Progress.local(applicationContext,call.method,args)
                    runOnUiThread { result.success(value) }
                } catch(e:Exception) {
                    val reason=if(e is IllegalArgumentException) e.message else "Could not complete the operation. Check storage and network access."
                    runOnUiThread { result.error("progress",reason,null) }
                }
            }
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "ops/calendar").setMethodCallHandler { call, result ->
            if (call.method != "sync" && call.method != "cached") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            calendarExecutor.execute {
                try {
                    val data = Mail.calendar(applicationContext, call.method == "sync")
                    runOnUiThread { result.success(data) }
                } catch (e: Exception) {
                    runOnUiThread { result.error("calendar","Inbox sync failed (${e.javaClass.simpleName}).",null) }
                }
            }
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "ops/mail").setMethodCallHandler { call, result ->
            if (call.method == "google") {
                if (pending != null) {
                    result.error("busy","Finish the current sign-in first.",null)
                } else {
                    pending = result
                    try {
                        connectGoogle()
                    } catch (e:Exception) { failLogin(googleFailure(e)) }
                }
                return@setMethodCallHandler
            }
            executor.execute {
                try {
                    val data = Mail.command(applicationContext, call.method,
                        call.arguments as? Map<*, *> ?: emptyMap<String,String>())
                    runOnUiThread { result.success(data) }
                } catch (e: Exception) {
                    val message = when(e) {
                        is AuthenticationFailedException -> "Reconnect Gmail in Profile."
                        is IllegalArgumentException -> e.message
                        else -> "Mail operation failed (${e.javaClass.simpleName}). Check connection and account settings."
                    }
                    runOnUiThread { result.error("mail", message, null) }
                }
            }
        }
    }

    override fun onDestroy() {
        if (pending != null) failLogin("Google authorization interrupted. Reopen Profile and retry.")
        executor.shutdown()
        calendarExecutor.shutdown()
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

    fun recordConnectionError(c: Context, message: String?) {
        try {
            synchronized(lock) {
                val editor = prefs(c).edit()
                if (message == null) editor.remove("connectionError") else editor.putString("connectionError",message)
                editor.commit()
            }
        } catch (_: Exception) {
            // Do not suppress the original connection error if storage is unavailable.
        }
    }

    private fun recordError(c: Context, email: String, message: String?) {
        transaction(c) { root ->
            val account = root.optJSONObject(email) ?: return@transaction
            if (message == null) {
                account.remove("lastError")
                account.remove("lastErrorAt")
            } else {
                account.put("lastError",message)
                account.put("lastErrorAt",System.currentTimeMillis())
            }
        }
    }

    private fun session() = Session.getInstance(Properties().apply {
        for (protocol in listOf("imaps", "smtps")) {
            setProperty("mail.$protocol.auth.mechanisms","XOAUTH2")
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

    // Read-only, bounded inbox scan. Account authorization is renewed silently.
    // Cached mail stays encrypted on-device; a failed account retains its last scan.
    fun calendar(c: Context, sync: Boolean): List<Map<String, Any>> {
        val emails = transaction(c) { root -> root.keys().asSequence().filter { root.getJSONObject(it).optBoolean("oauth") }.toList() }
        val output = mutableListOf<Map<String,Any>>()
        for (email in emails) {
            val cacheKey = "calendar:$email"
            var error = synchronized(lock) { prefs(c).getString("$cacheKey:error","").orEmpty() }
            if (sync) {
                try {
                    val token = tokenFor(c,email)
                    val rows = org.json.JSONArray()
                    for (attempt in 0..1) {
                        try {
                            session().getStore("imaps").use { store ->
                                store.connect("imap.gmail.com",993,email,token)
                                val folder = store.getFolder("INBOX")
                                folder.open(Folder.READ_ONLY)
                                val since = System.currentTimeMillis() - TimeUnit.DAYS.toMillis(90)
                                val n = folder.messageCount
                                for (i in n downTo maxOf(1,n-299)) {
                                    val m = folder.getMessage(i)
                                    val received = m.receivedDate?.time ?: m.sentDate?.time ?: continue
                                    if (received < since) continue
                                    if (m.size > 2000000) continue
                                    val from = m.from?.firstOrNull() as? InternetAddress ?: continue
                                    rows.put(JSONObject().put("account",email)
                                        .put("from",from.address.orEmpty()).put("company",from.personal ?: from.address.orEmpty())
                                        .put("subject",m.subject.orEmpty()).put("body",body(m))
                                        .put("received",received))
                                }
                            }
                            break
                        } catch (e: FolderClosedException) {
                            if (attempt == 1) throw e
                            while (rows.length() > 0) rows.remove(rows.length()-1)
                        } catch (e: StoreClosedException) {
                            if (attempt == 1) throw e
                            while (rows.length() > 0) rows.remove(rows.length()-1)
                        }
                    }
                    synchronized(lock) {
                        val root = JSONObject(prefs(c).getString("accounts","{}")!!)
                        if (root.optJSONObject(email)?.optBoolean("oauth") == true) {
                            check(prefs(c).edit().putString(cacheKey,rows.toString())
                                .putLong("$cacheKey:at",System.currentTimeMillis()).remove("$cacheKey:error").commit())
                            error = ""
                        }
                    }
                } catch (e: Exception) {
                    error = when (e) {
                        is AuthenticationFailedException -> "Inbox authorization rejected; test connection in Settings."
                        is com.google.android.gms.common.api.ApiException -> googleFailure(e)
                        else -> "Inbox sync failed (${e.javaClass.simpleName}). Check the network and retry."
                    }
                    synchronized(lock) {
                        val root = JSONObject(prefs(c).getString("accounts","{}")!!)
                        if (root.optJSONObject(email)?.optBoolean("oauth") == true) prefs(c).edit().putString("$cacheKey:error",error).commit()
                    }
                }
            }
            synchronized(lock) {
                val p = prefs(c)
                val root = JSONObject(p.getString("accounts","{}")!!)
                if (root.optJSONObject(email)?.optBoolean("oauth") == true) {
                    val cached = org.json.JSONArray(p.getString(cacheKey,"[]")!!)
                    val messages = (0 until cached.length()).map { i ->
                        val row = cached.getJSONObject(i)
                        mapOf("account" to row.optString("account"),"from" to row.optString("from"),
                            "company" to row.optString("company"),"subject" to row.optString("subject"),
                            "body" to row.optString("body"),"received" to row.optLong("received"))
                    }
                    output.add(mapOf("email" to email,"messages" to messages,
                        "error" to error,"syncedAt" to p.getLong("$cacheKey:at",0)))
                }
            }
        }
        return output
    }

    fun command(c: Context, method: String, args: Map<*, *>, authorizedToken:String? = null): Any {
        fun field(k: String) = (args[k] as? String).orEmpty().trim()
        val email = field("email").lowercase()
        if (method == "diagnostics") return listOf(mapOf("message" to synchronized(lock) { prefs(c).getString("connectionError","").orEmpty() }))
        try {
        if (method in listOf("oauth","test","inbox")) {
            val secret = if (method == "oauth") {
                requireNotNull(authorizedToken?.takeIf { it.isNotBlank() }) { "Reconnect Google." }
            } else try { tokenFor(c,email) } catch(e:Exception) {
                throw IllegalArgumentException(googleFailure(e))
            }
            var stage = "Inbox (IMAP)"
            try {
            session().getStore("imaps").use { store ->
                store.connect("imap.gmail.com", 993, email, secret)
                if (method == "inbox") {
                    val folder = store.getFolder("INBOX")
                    folder.open(Folder.READ_ONLY)
                    val n = folder.messageCount
                    recordError(c,email,null)
                    return (n downTo maxOf(1,n-14)).map { i ->
                        val m = folder.getMessage(i)
                        mapOf("from" to m.from?.firstOrNull().toString(), "subject" to m.subject.orEmpty(),
                            "body" to if (m.size > 2000000) "Large message — open Gmail." else body(m))
                    }
                }
            }
            stage = "Sending (SMTP)"
            session().getTransport("smtps").use { it.connect("smtp.gmail.com",465,email,secret) }
            } catch (_: AuthenticationFailedException) {
                throw IllegalArgumentException("$stage rejected Google authorization. Check the selected Gmail account and grant Gmail access again.")
            } catch (e:Exception) {
                throw IllegalArgumentException("$stage failed (${e.javaClass.simpleName}). Check network access and try again.")
            }
        }
        } catch (e:Exception) {
            if (email.isNotBlank()) recordError(c,email,if(e is IllegalArgumentException) e.message ?: "Gmail access failed." else "Gmail access failed (${e.javaClass.simpleName}).")
            throw e
        }
        val state = transaction(c) { root ->
            // Preserve queued applications when migrating older logins to OAuth.
            root.keys().forEach { key ->
                val old = root.getJSONObject(key)
                if (!old.optBoolean("oauth")) {
                    old.remove("secret")
                    old.put("active",false)
                }
            }
            val account = root.optJSONObject(email)
            when(method) {
                "oauth" -> {
                    val linked = account ?: JSONObject().put("active",true).put("jobs",JSONObject())
                    if (account == null) {
                        linked.put("sessionId",UUID.randomUUID().toString()).put("sessionStartedAt",System.currentTimeMillis()).put("sessionSent",0)
                    }
                    linked.remove("secret")
                    linked.remove("lastError")
                    linked.remove("lastErrorAt")
                    root.put(email,linked.put("oauth",true)) // Only saved after both IMAP and SMTP authenticate.
                    recordConnectionError(c,null)
                }
                "test" -> { account?.remove("lastError"); account?.remove("lastErrorAt") }
                "remove" -> {
                    root.remove(email)
                    prefs(c).edit().remove("calendar:$email").remove("calendar:$email:at").remove("calendar:$email:error").commit()
                }
                "toggle" -> {
                    val current = requireNotNull(account) { "Connect Gmail in Profile." }
                    val enable = args["active"] as Boolean
                    if (enable && !current.optBoolean("active")) {
                        current.put("sessionId",UUID.randomUUID().toString())
                        current.put("sessionStartedAt",System.currentTimeMillis())
                        current.put("sessionSent",0)
                    }
                    current.put("active",enable)
                }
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
                mapOf("email" to address,"oauth" to a.optBoolean("oauth"),"active" to a.getBoolean("active"),
                    "lastError" to a.optString("lastError"),"lastErrorAt" to a.optLong("lastErrorAt"),
                    "sessionStartedAt" to a.optLong("sessionStartedAt"),"sessionSent" to a.optInt("sessionSent"),
                    "jobs" to jobs.keys().asSequence().map { id ->
                        val j = jobs.getJSONObject(id)
                        mapOf("id" to id,"to" to j.getString("to"),"subject" to j.getString("subject"),
                            "status" to j.getString("status"))
                    }.toList())
            }.toList()
        }
        if (method == "test") return state
        val manager = WorkManager.getInstance(c)
        val network = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
        if (state.any { it["active"] == true }) {
            manager.enqueueUniquePeriodicWork("applications",ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequest.Builder(ApplicationWorker::class.java,15,TimeUnit.MINUTES)
                    .setConstraints(network).build())
            if (method == "queue" || method == "toggle" || method == "oauth") manager.enqueue(OneTimeWorkRequest.Builder(ApplicationWorker::class.java)
                .setConstraints(network).build())
        } else manager.cancelUniqueWork("applications")
        return state
    }

    fun drain(c: Context) {
        val emails = transaction(c) { it.keys().asSequence().toList() }
        for (email in emails) {
            val a = transaction(c) { it.optJSONObject(email) } ?: continue
            if (!a.getBoolean("active") || !a.optBoolean("oauth")) continue
            val jobs = a.getJSONObject("jobs")
            val pending = jobs.keys().asSequence().filter { jobs.getJSONObject(it).getString("status")=="Queued" }.toList()
            if (pending.isEmpty()) continue
            var stage = "Google authorization"
            try {
                val secret = tokenFor(c,email)
                stage = "SMTP connection"
                val session = session()
                session.getTransport("smtps").use { smtp ->
                    smtp.connect("smtp.gmail.com",465,email,secret)
                    recordError(c,email,null)
                    stage = "Sending"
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
                                val run = current.optString("sessionId").ifEmpty {
                                    UUID.randomUUID().toString().also {
                                        current.put("sessionId",it).put("sessionStartedAt",System.currentTimeMillis()).put("sessionSent",0)
                                    }
                                }
                                j.put("status","Sending · check Sent if interrupted")
                                run
                            } else null
                        }
                        if (claimed == null) continue
                        val status = try {
                            smtp.sendMessage(message,message.allRecipients)
                            "Sent"
                        } catch (e: Exception) {
                            recordError(c,email,"SMTP delivery uncertain (${e.javaClass.simpleName}). Check Gmail Sent before retrying.")
                            "Uncertain · check Gmail Sent"
                        }
                        transaction(c) { root ->
                            val current=root.optJSONObject(email)
                            val entry=current?.getJSONObject("jobs")?.optJSONObject(id)
                            if (entry != null && current != null) {
                                entry.put("status",status)
                                if (status=="Sent") {
                                    entry.put("sentAt",System.currentTimeMillis())
                                    if (current.optString("sessionId")==claimed) current.put("sessionSent",current.optInt("sessionSent")+1)
                                }
                            }
                        }
                    }
                }
            } catch (e: Exception) {
                val detail = if(stage == "Google authorization") googleFailure(e) else "$stage failed (${e.javaClass.simpleName}). Check connection and retry."
                recordError(c,email,detail)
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
