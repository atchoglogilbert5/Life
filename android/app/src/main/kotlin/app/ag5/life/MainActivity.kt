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

private fun tokenFor(c: Context, email: String, timeoutSeconds: Long = 45): String {
    val result = Tasks.await(Identity.getAuthorizationClient(c).authorize(requestFor(email)), timeoutSeconds, TimeUnit.SECONDS)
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
    private val calendarCacheExecutor = Executors.newSingleThreadExecutor()
    private val calendarBusy = java.util.concurrent.atomic.AtomicBoolean(false)

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger,"ops/standards").setMethodCallHandler { call,result ->
            try{
                when(call.method){
                    "read","save" -> result.success(ApplicationDraft.settings(applicationContext,call.arguments as? Map<*,*>))
                    "jobs" -> {
                        val p=getSharedPreferences("ops_standards",0)
                        result.success(mapOf("rows" to p.getString("jobs","[]"),"offline" to p.getBoolean("offline",false)))
                    }
                    "open" -> {
                        val ref=call.arguments as String
                        require(ref.matches(Regex("[a-zA-Z0-9_-]+")))
                        val url=if(ref=="instaff") "https://www.instaff.jobs/kurzfristige-mini-jobs/dortmund" else "https://www.arbeitsagentur.de/jobsuche/jobdetail/"+ref
                        startActivity(Intent(Intent.ACTION_VIEW,android.net.Uri.parse(url)))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }catch(_:Exception){result.error("settings","Could not complete the request.",null)}
        }
        MethodChannel(engine.dartExecutor.binaryMessenger,"ops/openai").setMethodCallHandler { call, result ->
            executor.execute {
                try {
                    val connected = Mail.openAI(applicationContext, call.method, call.arguments as? String)
                    runOnUiThread { result.success(connected) }
                } catch (_: Exception) {
                    runOnUiThread { result.error("openai","Could not verify OpenAI. Check your API key, model permissions and connection.",null) }
                }
            }
        }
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
            val sync = call.method == "sync"
            if (sync && !calendarBusy.compareAndSet(false,true)) {
                result.error("calendar_busy","An inbox refresh is already running. Retry shortly.",null)
                return@setMethodCallHandler
            }
            (if (sync) calendarExecutor else calendarCacheExecutor).execute {
                try {
                    val data = Mail.calendar(applicationContext, sync)
                    runOnUiThread { result.success(data) }
                } catch (e: Exception) {
                    runOnUiThread { result.error("calendar","Inbox sync failed (${e.javaClass.simpleName}).",null) }
                } finally {
                    if (sync) calendarBusy.set(false)
                }
            }
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "ops/activity").setMethodCallHandler { call, result ->
            if(call.method!="status") { result.notImplemented(); return@setMethodCallHandler }
            calendarCacheExecutor.execute {
                try {
                    val data=Mail.activity(applicationContext)
                    runOnUiThread { result.success(data) }
                } catch(e:Exception) {
                    runOnUiThread { result.error("activity","Could not read live activity.",null) }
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
    private val sendingActivity=java.util.concurrent.ConcurrentHashMap<String,String>()
    private val currentApplication=java.util.concurrent.ConcurrentHashMap<String,String>()
    private val inboxActivity=java.util.concurrent.ConcurrentHashMap.newKeySet<String>()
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

    // Each account scans independently. Reuse unchanged mail by IMAP UID and UIDVALIDITY.
    private val inboxWorkers = Executors.newFixedThreadPool(3)

    private fun saveCalendarError(c: Context,email: String,message: String) {
        synchronized(lock) {
            val root=JSONObject(prefs(c).getString("accounts","{}")!!)
            if(root.optJSONObject(email)?.optBoolean("oauth")==true)
                prefs(c).edit().putString("calendar:$email:error",message).commit()
        }
    }

    private fun scanInbox(c: Context,email: String) {
        val cacheKey="calendar:$email"
        val deadline=System.nanoTime()+TimeUnit.SECONDS.toNanos(85)
        val old=synchronized(lock) {
            val p=prefs(c)
            Pair(p.getLong("$cacheKey:validity",-1),org.json.JSONArray(p.getString(cacheKey,"[]")!!))
        }
        var failure: Exception?=null
        for(attempt in 0..1) {
            if(Thread.currentThread().isInterrupted || System.nanoTime()>=deadline) break
            try {
                val token=tokenFor(c,email,15)
                saveName(c,email,token)
                val rows=org.json.JSONArray()
                var validity=-1L
                val inboxSession=session()
                for(key in listOf("connectiontimeout","timeout","writetimeout"))
                    inboxSession.properties.setProperty("mail.imaps.$key","12000")
                inboxSession.getStore("imaps").use { store ->
                    store.connect("imap.gmail.com",993,email,token)
                    val folder=store.getFolder("INBOX")
                    folder.open(Folder.READ_ONLY)
                    try {
                        val uidFolder=folder as? UIDFolder
                        validity=uidFolder?.uidValidity ?: -1
                        val known=mutableMapOf<Long,JSONObject>()
                        if(validity>=0 && validity==old.first) {
                            for(i in 0 until old.second.length()) {
                                val row=old.second.getJSONObject(i)
                                val uid=row.optLong("uid",-1)
                                if(uid>=0)known[uid]=row
                            }
                        }
                        val n=folder.messageCount
                        if(n>0) {
                            val messages=folder.getMessages(maxOf(1,n-299),n)
                            val metadata=FetchProfile().apply {
                                add(FetchProfile.Item.ENVELOPE)
                                add(FetchProfile.Item.SIZE)
                                add(UIDFolder.FetchProfileItem.UID)
                                add("Auto-Submitted")
                                add("X-Autoreply")
                                add("X-Autorespond")
                            }
                            folder.fetch(messages,metadata)
                            val since=System.currentTimeMillis()-TimeUnit.DAYS.toMillis(90)
                            for(batch in messages.reversed().chunked(15)) {
                                if(Thread.currentThread().isInterrupted || System.nanoTime()>=deadline)
                                    throw java.util.concurrent.TimeoutException("Inbox scan exceeded its time budget")
                                for(m in batch) {
                                    if(Thread.currentThread().isInterrupted || System.nanoTime()>=deadline)
                                        throw java.util.concurrent.TimeoutException("Inbox scan exceeded its time budget")
                                    val received=m.receivedDate?.time ?: m.sentDate?.time ?: continue
                                    if(received<since || m.size>2000000)continue
                                    val uid=uidFolder?.getUID(m) ?: -1
                                    val previous=known[uid]
                                    if(previous!=null){rows.put(previous);continue}
                                    val from=m.from?.firstOrNull() as? InternetAddress ?: continue
                                    val automatic=m.getHeader("Auto-Submitted")?.any{!it.trim().equals("no",true)}==true || m.getHeader("X-Autoreply")!=null || m.getHeader("X-Autorespond")!=null
                                    rows.put(JSONObject().put("uid",uid).put("account",email).put("automatic",automatic)
                                        .put("from",from.address.orEmpty()).put("company",from.personal ?: from.address.orEmpty())
                                        .put("subject",m.subject.orEmpty()).put("body",body(m)).put("received",received))
                                }
                                // Save a checkpoint so a later retry can reuse successfully fetched messages.
                                if(validity>=0 && !Thread.currentThread().isInterrupted) {
                                    val merged=linkedMapOf<Long,JSONObject>()
                                    for(i in 0 until rows.length()) {
                                        val r=rows.getJSONObject(i)
                                        merged[r.optLong("uid")]=r
                                    }
                                    for((uid,r) in known)if(!merged.containsKey(uid))merged[uid]=r
                                    val partial=org.json.JSONArray(merged.values.sortedByDescending{it.optLong("received")}.take(300))
                                    synchronized(lock) {
                                        val root=JSONObject(prefs(c).getString("accounts","{}")!!)
                                        if(root.optJSONObject(email)?.optBoolean("oauth")==true && !Thread.currentThread().isInterrupted)
                                            prefs(c).edit().putString(cacheKey,partial.toString()).putLong("$cacheKey:validity",validity).commit()
                                    }
                                }
                            }
                        }
                    } finally {
                        try { if(folder.isOpen)folder.close(false) } catch (_:Exception) {}
                    }
                }
                if(Thread.currentThread().isInterrupted || System.nanoTime()>=deadline)
                    throw java.util.concurrent.TimeoutException("Inbox scan exceeded its time budget")
                synchronized(lock) {
                    val root=JSONObject(prefs(c).getString("accounts","{}")!!)
                    if(root.optJSONObject(email)?.optBoolean("oauth")==true && !Thread.currentThread().isInterrupted) {
                        check(prefs(c).edit().putString(cacheKey,rows.toString())
                            .putLong("$cacheKey:validity",validity).putLong("$cacheKey:at",System.currentTimeMillis())
                            .remove("$cacheKey:error").commit())
                    }
                }
                return
            } catch(e:Exception) {
                if(Thread.currentThread().isInterrupted || e is InterruptedException)return
                failure=e
                if(e is AuthenticationFailedException || e is ApiException || e is IllegalArgumentException || e is java.util.concurrent.TimeoutException)break
            }
        }
        if(Thread.currentThread().isInterrupted)return
        val e=failure
        val message=when(e) {
            is AuthenticationFailedException -> "Inbox authorization rejected. Reconnect Gmail in Settings."
            is ApiException -> googleFailure(e)
            is IllegalArgumentException -> e.message ?: "Renew Google authorization."
            is java.util.concurrent.TimeoutException, null -> "Inbox scan timed out. Cached messages retained; tap Retry."
            else -> "Inbox connection failed (${e.javaClass.simpleName}). Cached messages retained; retry on a stable connection."
        }
        saveCalendarError(c,email,message)
    }

    fun calendar(c: Context, sync: Boolean): List<Map<String, Any>> {
        val emails=transaction(c){root->root.keys().asSequence().filter{root.getJSONObject(it).optBoolean("oauth")}.toList()}
        if(sync && emails.isNotEmpty()) {
            val jobs=emails.map { email -> java.util.concurrent.Callable {
                inboxActivity.add(email)
                try { scanInbox(c,email) } finally { inboxActivity.remove(email) }
            } }
            val futures=inboxWorkers.invokeAll(jobs,95,TimeUnit.SECONDS)
            for((index,future) in futures.withIndex()) {
                if(future.isCancelled)saveCalendarError(c,emails[index],"Inbox scan timed out. Cached messages retained; tap Retry.")
                else try{future.get()}catch(e:Exception){saveCalendarError(c,emails[index],"Inbox sync failed (${e.javaClass.simpleName}). Tap Retry.")}
            }
        }
        return synchronized(lock) {
            val p=prefs(c)
            val root=JSONObject(p.getString("accounts","{}")!!)
            emails.filter{root.optJSONObject(it)?.optBoolean("oauth")==true}.map { email ->
                val key="calendar:$email"
                val cached=org.json.JSONArray(p.getString(key,"[]")!!)
                val messages=(0 until cached.length()).map { i ->
                    val row=cached.getJSONObject(i)
                    mapOf("account" to row.optString("account"),"from" to row.optString("from"),
                        "company" to row.optString("company"),"subject" to row.optString("subject"),
                        "body" to row.optString("body"),"received" to row.optLong("received"),"automatic" to row.optBoolean("automatic"))
                }
                mapOf("email" to email,"messages" to messages,"error" to p.getString("$key:error","").orEmpty(),"syncedAt" to p.getLong("$key:at",0))
            }
        }
    }

    private fun sentTargets(jobs: JSONObject): Int = jobs.keys().asSequence().map { jobs.getJSONObject(it) }
        .filter { it.optString("status")=="Sent" }
        .map { job ->
            val company=job.optString("company").trim().lowercase(java.util.Locale.ROOT)
            val recipient=job.optString("to").trim().lowercase(java.util.Locale.ROOT)
            val domain=recipient.substringAfter('@',"")
            if(company.isNotBlank()) "company:$company"
            else if(domain.isNotBlank() && domain !in setOf("gmail.com","googlemail.com","outlook.com","hotmail.com","yahoo.com","gmx.de","gmx.net","web.de","icloud.com","live.com","aol.com","proton.me","protonmail.com")) "domain:$domain"
            else "recipient:$recipient"
        }.filter { it!="recipient:" }.distinct().count()

    private fun applicationDetails(job: JSONObject): Map<String,Any> = mapOf(
        "company" to job.optString("company"),
        "recipient" to job.optString("to"),
        "subject" to job.optString("subject"),
        "body" to job.optString("body"),
        "status" to job.optString("status"),
        "sentAt" to job.optLong("sentAt"))

    fun activity(c: Context): Map<String,Any> = synchronized(lock) {
        val root=JSONObject(prefs(c).getString("accounts","{}")!!)
        val accounts=root.keys().asSequence().associateWith { email ->
            val account=root.getJSONObject(email)
            val jobs=account.getJSONObject("jobs")
            val current=currentApplication[email]?.let { jobs.optJSONObject(it) }
            val recent=jobs.keys().asSequence().map { jobs.getJSONObject(it) }
                .filter { it.optString("status")=="Sent" }
                .sortedByDescending { it.optLong("sentAt") }.take(5).map { applicationDetails(it) }.toList()
            mapOf("sending" to sendingActivity[email].orEmpty(),
                "currentApplication" to (current?.let { applicationDetails(it) } ?: emptyMap<String,Any>()),
                "recentApplications" to recent,
                "checkingInbox" to inboxActivity.contains(email),
                "queued" to jobs.keys().asSequence().count { jobs.getJSONObject(it).optString("status")=="Queued" },
                "sent" to account.optInt("sessionSent"),
                "sentTargets" to sentTargets(jobs),
                "active" to account.optBoolean("active"),
                "error" to account.optString("lastError"))
        }
        mapOf("accounts" to accounts)
    }

    private fun get(url:String, token:String):String {
        val conn=java.net.URL(url).openConnection() as javax.net.ssl.HttpsURLConnection
        try {
            conn.instanceFollowRedirects=false
            conn.connectTimeout=5000
            conn.readTimeout=8000
            conn.setRequestProperty("Authorization","Bearer "+token)
            check(conn.responseCode==200)
            return conn.inputStream.bufferedReader().use { it.readText() }
        } finally { conn.disconnect() }
    }

    private val discovering=java.util.concurrent.atomic.AtomicBoolean(false)

    private fun eligible(root:JSONObject)=root.keys().asSequence().filter {
        val a=root.getJSONObject(it)
        a.optBoolean("active") && a.optBoolean("oauth") && a.optString("lastError").isBlank()
    }.sorted().toList()

    private fun targets(root:JSONObject):List<String> = root.keys().asSequence().flatMap { address ->
        val jobs=root.getJSONObject(address).getJSONObject("jobs")
        jobs.keys().asSequence().flatMap { id ->
            val j=jobs.getJSONObject(id)
            sequenceOf(j.optString("company").trim().lowercase(),j.optString("to").substringAfter('@',"").lowercase())
        }
    }.filter { it.isNotBlank() }.distinct().toList()

    fun discover(c:Context) {
        if(!discovering.compareAndSet(false,true))return
        var selected:String?=null
        try {
            val p=prefs(c)

            val now=System.currentTimeMillis()
            if(now<p.getLong("nextLocalSearch",0L))return
            val root=synchronized(lock){JSONObject(p.getString("accounts","{}")!!)}
            val active=eligible(root)
            if(active.isEmpty())return
            val email=active.firstOrNull{it>p.getString("lastSender","").orEmpty()} ?: active.first()
            if(sendingActivity.putIfAbsent(email,"Checking Dortmund vacancies")!=null)return
            selected=email
            check(p.edit().putLong("nextLocalSearch",now+TimeUnit.HOURS.toMillis(6)).putString("lastSender",email).commit())
            val excluded=targets(root).toMutableSet()
            for(address in root.keys()){
                val cache=org.json.JSONArray(p.getString("calendar:"+address,"[]")!!)
                for(n in 0 until cache.length()){
                    val domain=cache.getJSONObject(n).optString("from").substringAfter('@',"").lowercase()
                    if(domain.isNotBlank())excluded.add(domain)
                }
            }
            val job=ApplicationDraft.find(c,excluded) ?: return
            val template=ApplicationDraft.settings(c,null)
            transaction(c){ current ->
                val prior=targets(current)
                if(email !in eligible(current) ||
                    job.getString("company").trim().lowercase() in prior ||
                    job.getString("to").substringAfter('@') in prior)return@transaction
                val signature=p.getString("name:"+email,"").orEmpty().trim().ifEmpty {email}
                job.put("body",ApplicationDraft.render(template.getValue("body"),job,signature))
                    .put("subject",ApplicationDraft.render(template.getValue("title"),job,signature).replace(Regex("[\r\n]")," "))
                    .put("status","Queued").put("automatic",true)
                current.getJSONObject(email).getJSONObject("jobs").put(UUID.randomUUID().toString(),job)
            }
        }finally{
            selected?.let {sendingActivity.remove(it)}
            discovering.set(false)
        }
    }

    fun openAI(c:Context, method:String, key:String?):Boolean {
        val store=prefs(c)
        val field="openai_key"
        if(method=="disconnect") {
            check(store.edit().remove(field).commit())
            return false
        }
        val token=if(method=="connect") key else store.getString(field,null) ?: return false
        require(!token.isNullOrBlank())
        try {
            JSONObject(get("https://api.openai.com/v1/models",token)).getJSONArray("data")
        } catch(e:Exception) {
            if(method=="status") {store.edit().putString("aiError","OpenAI verification failed. Check your connection or reconnect OpenAI.").apply();return false}
            throw e
        }
        if(method=="connect")check(store.edit().putString(field,token).commit())
        return true
    }

    private fun saveName(c:Context,email:String,authorizedToken:String,refresh:Boolean=false) {
        if (refresh || !prefs(c).contains("name:"+email)) {
            runCatching {
                val url="https://gmail.googleapis.com/gmail/v1/users/me/settings/sendAs/"+android.net.Uri.encode(email)
                val name=JSONObject(get(url,authorizedToken)).optString("displayName")
                prefs(c).edit().putString("name:"+email,name).apply()
            }
        }
    }

    fun command(c: Context, method: String, args: Map<*, *>, authorizedToken:String? = null): Any {
        fun field(k: String) = (args[k] as? String).orEmpty().trim()
        val email = field("email").lowercase()
        if (method == "oauth" && authorizedToken!=null) saveName(c,email,authorizedToken,true)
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
                    prefs(c).edit().remove("calendar:$email").remove("calendar:$email:at").remove("calendar:$email:validity").remove("calendar:$email:error").commit()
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
                    val job = JSONObject().put("to",to).put("company",field("company")).put("subject",field("subject")).put("body",field("body"))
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
                mapOf("email" to address,"fullName" to prefs(c).getString("name:"+address,""),"oauth" to a.optBoolean("oauth"),"active" to a.getBoolean("active"),
                    "lastError" to a.optString("lastError"),"lastErrorAt" to a.optLong("lastErrorAt"),
                    "sendingActivity" to sendingActivity[address].orEmpty(),"checkingInbox" to inboxActivity.contains(address),
                    "sessionStartedAt" to a.optLong("sessionStartedAt"),"sessionSent" to a.optInt("sessionSent"),"sentTargets" to sentTargets(jobs),
                    "jobs" to jobs.keys().asSequence().map { id ->
                        val j = jobs.getJSONObject(id)
                        mapOf("id" to id,"to" to j.getString("to"),"company" to j.optString("company"),"sentAt" to j.optLong("sentAt"),"subject" to j.getString("subject"),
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
            if(sendingActivity.putIfAbsent(email,"Authorizing Gmail")!=null)continue
            try {
                currentApplication[email]=pending.first()
                val secret = tokenFor(c,email)
                stage = "SMTP connection"
                sendingActivity[email]="Connecting to Gmail SMTP"
                val session = session()
                session.getTransport("smtps").use { smtp ->
                    smtp.connect("smtp.gmail.com",465,email,secret)
                    recordError(c,email,null)
                    stage = "Sending"
                    for (id in pending) {
                        currentApplication[email]=id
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
                        sendingActivity[email]="Sending application"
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
            } finally {
                currentApplication.remove(email)
                sendingActivity.remove(email)
            }
        }
    }
}

class ApplicationWorker(context: Context, params: WorkerParameters) : Worker(context,params) {
    override fun doWork(): Result {
        try { Mail.discover(applicationContext) } catch (_:Exception) { /* Keep previously queued mail deliverable. */ }
        Mail.drain(applicationContext)
        return Result.success()
    }
}
