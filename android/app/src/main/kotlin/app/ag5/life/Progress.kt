package app.ag5.life

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.util.Base64
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import androidx.work.*
import org.json.JSONObject
import org.json.JSONArray
import java.net.URL
import java.security.SecureRandom
import java.util.concurrent.TimeUnit
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec
import javax.net.ssl.HttpsURLConnection

private class ProgressDatabase(context: Context) : SQLiteOpenHelper(context,"ops.db",null,1) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE collections (name TEXT PRIMARY KEY, payload TEXT NOT NULL)")
        db.execSQL("CREATE TABLE metadata (name TEXT PRIMARY KEY, value TEXT NOT NULL)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion:Int, newVersion:Int) {
        error("Unsupported schema update from $oldVersion to $newVersion")
    }
}

internal object Progress {
    private val keys = setOf("ops_records_v1_shift","ops_records_v1_income","ops_records_v1_obligation",
        "ops_availability_v1","ops.results.v1")
    private const val endpoint = "https://api.github.com/repos/atchoglogilbert5/Ops-Data"
    private const val file = "/contents/progress.v1"
    private var helper: ProgressDatabase? = null
    private var vault: android.content.SharedPreferences? = null
    private fun database(c: Context) = (helper ?: ProgressDatabase(c).also { helper=it }).writableDatabase
    private fun credentials(c: Context) = vault ?: EncryptedSharedPreferences.create(
        c,"ops_backup",MasterKey.Builder(c).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM).also { vault=it }

    private fun SQLiteDatabase.meta(name:String):String = rawQuery("SELECT value FROM metadata WHERE name=?",arrayOf(name))
        .use { if(it.moveToFirst()) it.getString(0) else "" }
    private fun SQLiteDatabase.mark(name:String,value:String) =
        execSQL("INSERT OR REPLACE INTO metadata VALUES(?,?)",arrayOf(name,value))

    private fun SQLiteDatabase.atomic(block:()->Unit) {
        beginTransaction()
        try { block(); setTransactionSuccessful() } finally { endTransaction() }
    }

    private fun SQLiteDatabase.store(name:String,value:String) {
        require(name in keys)
        if(name=="ops.results.v1") JSONObject(value) else JSONArray(value)
        execSQL("INSERT OR REPLACE INTO collections VALUES(?,?)",arrayOf(name,value))
    }

    private fun SQLiteDatabase.snapshot():JSONObject {
        val records=JSONObject()
        rawQuery("SELECT name,payload FROM collections",null).use {
            while(it.moveToNext()) records.put(it.getString(0),it.getString(1))
        }
        return records
    }

    private fun schedule(c:Context) {
        val request=OneTimeWorkRequest.Builder(BackupWorker::class.java)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .setInitialDelay(10,TimeUnit.SECONDS).build()
        WorkManager.getInstance(c).enqueueUniqueWork("ops-progress",ExistingWorkPolicy.REPLACE,request)
    }

    @Synchronized fun local(c:Context,method:String,args:Map<*,*>):Any? {
        val db=database(c)
        val name=args["key"] as? String ?: ""
        when(method) {
            "init" -> {
                if(db.meta("schema").isEmpty()) db.atomic {
                    for(key in keys) (args[key] as? String)?.let { db.store(key,it) }
                    db.mark("schema","1")
                }
                if(db.meta("dirty")=="1") schedule(c)
            }
            "read" -> return db.rawQuery("SELECT payload FROM collections WHERE name=?",arrayOf(name))
                .use { if(it.moveToFirst()) it.getString(0) else null }
            "write" -> {
                db.atomic {
                    db.store(name,args["value"] as String)
                    db.mark("revision",java.util.UUID.randomUUID().toString())
                    if(db.meta("enabled")=="1") db.mark("dirty","1")
                }
                if(db.meta("dirty")=="1") schedule(c)
            }
            "status" -> return mapOf("initialized" to (db.meta("schema")=="1"),"enabled" to (db.meta("enabled")=="1"),
                "pending" to (db.meta("dirty")=="1"),"time" to db.meta("time"),"error" to db.meta("error"))
            "disconnect" -> {
                db.mark("enabled","0")
                db.mark("dirty","0")
                db.mark("error","")
                credentials(c).edit().clear().commit()
                WorkManager.getInstance(c).cancelUniqueWork("ops-progress")
            }
        }
        return null
    }

    private fun request(token:String,path:String,body:JSONObject?=null):JSONObject? {
        val conn=URL(endpoint+path).openConnection() as HttpsURLConnection
        try {
            conn.instanceFollowRedirects=false
            conn.useCaches=false
            conn.connectTimeout=15000
            conn.readTimeout=20000
            conn.setRequestProperty("Authorization","Bearer $token")
            conn.setRequestProperty("Accept","application/vnd.github+json")
            conn.setRequestProperty("User-Agent","Ops-Android")
            if(body!=null) {
                conn.requestMethod="PUT"
                conn.doOutput=true
                conn.setRequestProperty("Content-Type","application/json")
                conn.outputStream.use { it.write(body.toString().toByteArray()) }
            }
            val status=conn.responseCode
            if(status==404 && path==file && body==null) return null
            require(status in 200..299) {
                if(status==409 || status==422) "GitHub has a newer backup. Review it before restoring."
                else "GitHub error $status. Check access to Ops-Data and Contents permissions."
            }
            return JSONObject(conn.inputStream.bufferedReader().use { it.readText() })
        } finally { conn.disconnect() }
    }

    private fun encode(data:ByteArray)=Base64.encodeToString(data,Base64.NO_WRAP)
    private fun decode(text:String)=Base64.decode(text,Base64.DEFAULT)

    private fun crypt(password:String,bytes:ByteArray,encrypt:Boolean):ByteArray {
        val salt=if(encrypt) ByteArray(16).also { SecureRandom().nextBytes(it) } else bytes.copyOfRange(0,16)
        val spec=PBEKeySpec(password.toCharArray(),salt,600000,256)
        val raw=SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded
        spec.clearPassword()
        val aes=Cipher.getInstance("AES/GCM/NoPadding")
        val key=SecretKeySpec(raw,"AES")
        if(encrypt) {
            aes.init(Cipher.ENCRYPT_MODE,key)
            return salt+aes.iv+aes.doFinal(bytes)
        }
        aes.init(Cipher.DECRYPT_MODE,key,GCMParameterSpec(128,bytes,16,12))
        return aes.doFinal(bytes,28,bytes.size-28)
    }

    private val networkLock=Any()
    fun sync(c:Context,args:Map<*,*>,restore:Boolean,automatic:Boolean=false) = synchronized(networkLock) outer@ {
        val db:SQLiteDatabase
        val secrets:android.content.SharedPreferences
        val revision:String
        val previous:String
        val data:JSONObject
        synchronized(this) {
            db=database(c)
            if(automatic && (db.meta("enabled")!="1" || db.meta("dirty")!="1")) return@outer
            secrets=credentials(c)
            revision=db.meta("revision")
            previous=db.meta("sha")
            data=db.snapshot()
        }
        val token=(args["token"] as? String)?.trim()?.ifBlank { null } ?: secrets.getString("token","").orEmpty()
        val pass=(args["pass"] as? String)?.ifBlank { null } ?: secrets.getString("pass","").orEmpty()
        require(token.isNotBlank() && pass.length>=12) { "Enter a GitHub token and a recovery phrase of at least 12 characters." }
        val repo=request(token,"")!!
        require(repo.getBoolean("private") && repo.getLong("id")==1499157715L) { "Ops-Data must be private." }
        val remote=request(token,file)
        val sha=remote?.getString("sha") ?: ""
        var newSha=sha
        var restored:JSONObject?=null
        if(restore) {
            require(remote!=null) { "No GitHub backup exists yet." }
            restored=try {
                val json=JSONObject(String(crypt(pass,decode(remote.getString("content")),false),Charsets.UTF_8))
                require(json.getInt("version")==1)
                json.getJSONObject("records")
            } catch (_:Exception) { throw IllegalArgumentException("Wrong recovery phrase or damaged backup. Local records are unchanged.") }
        } else {
            require(sha==previous) { "The remote backup differs. Restore it first to avoid overwriting data." }
            val bytes=JSONObject().put("version",1).put("records",data).toString().toByteArray()
            require(bytes.size<990000) { "Backup exceeds the supported size. Your data is still on this device." }
            val body=JSONObject().put("message","Update encrypted Ops records").put("content",encode(crypt(pass,bytes,true)))
            if(sha.isNotEmpty()) body.put("sha",sha)
            newSha=request(token,file,body)!!.getJSONObject("content").getString("sha")
        }
        synchronized(this) {
            if(automatic && db.meta("enabled")!="1") return@outer
            val changed=revision!=db.meta("revision")
            require(!restore || !changed) { "Records changed during restore. Try again." }
            check(secrets.edit().putString("token",token).putString("pass",pass).commit())
            db.atomic {
                restored?.let { values ->
                    require(values.keys().asSequence().all { it in keys })
                    for(key in keys) db.store(key,values.optString(key,if(key=="ops.results.v1") "{}" else "[]"))
                    db.mark("revision",java.util.UUID.randomUUID().toString())
                }
                db.mark("sha",newSha)
                db.mark("enabled","1")
                db.mark("time",System.currentTimeMillis().toString())
                db.mark("dirty",if(changed) "1" else "0")
                db.mark("error","")
            }
            if(changed) schedule(c)
        }
    }

    @Synchronized fun failure(c: Context,reason:String) { database(c).mark("error",reason) }
}

class BackupWorker(context:Context,params:WorkerParameters):Worker(context,params) {
    override fun doWork():Result = try {
        Progress.sync(applicationContext,emptyMap<String,String>(),false,true)
        Result.success()
    } catch (e:Exception) {
        Progress.failure(applicationContext,if(e is IllegalArgumentException) e.message.orEmpty() else "Backup pending. Check network access.")
        if(e is java.io.IOException) Result.retry() else Result.failure()
    }
}

