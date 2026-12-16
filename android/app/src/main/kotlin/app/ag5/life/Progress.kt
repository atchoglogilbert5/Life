package app.ag5.life

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.util.Base64
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import androidx.work.WorkManager
import org.json.JSONObject
import org.json.JSONArray
import java.net.URL
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec
import javax.net.ssl.HttpsURLConnection

/** GitHub is authoritative. The only persisted login is an explicitly remembered token. */
internal object Progress {
    private val keys = setOf("ops_records_v1_shift","ops_records_v1_income","ops_records_v1_obligation",
        "ops_availability_v1","ops.results.v1")
    private const val endpoint = "https://api.github.com/repos/atchoglogilbert5/Ops-Data"
    private const val file = "/contents/ops.json"
    private var session:String?=null
    private var saved:android.content.SharedPreferences?=null
    private fun encrypted(c:Context,name:String)=EncryptedSharedPreferences.create(
        c,name,MasterKey.Builder(c).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM)
    private fun login(c:Context)=saved ?: encrypted(c,"ops_backup").also { saved=it }
    private fun access(c:Context)=session ?: login(c).getString("github",null)
    private fun token(c:Context)=requireNotNull(access(c)) { "Connect GitHub in Profile to access Ops-Data." }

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
            if(status==404 && path.startsWith("/contents/") && body==null) return null
            require(status in 200..299) {
                if(status==409 || status==422) "GitHub changed. Reopen this page before saving."
                else "GitHub error $status. Check access to Ops-Data and Contents permissions."
            }
            return JSONObject(conn.inputStream.bufferedReader().use { it.readText() })
        } finally { conn.disconnect() }
    }

    private fun checkRepo(t:String) {
        val repo=request(t,"")!!
        require(repo.getBoolean("private") && repo.getLong("id")==1499157715L) {
            "Ops-Data must be the original private repository."
        }
    }

    private fun parse(key:String,raw:String):Any {
        require(key in keys)
        return if(key=="ops.results.v1") JSONObject(raw) else JSONArray(raw)
    }

    private data class Remote(val sha:String,val data:JSONObject)
    private fun fetch(t:String):Remote? {
        checkRepo(t)
        val obj=request(t,file) ?: return null
        val data=JSONObject(String(Base64.decode(obj.getString("content"),Base64.DEFAULT),Charsets.UTF_8))
        require(data.getInt("version")==2) { "Update Ops to read this data version." }
        data.getJSONObject("records")
        data.getJSONObject("accounts")
        return Remote(obj.getString("sha"),data)
    }

    private fun push(t:String,data:JSONObject,sha:String?):String {
        val bytes=data.toString(2).toByteArray()
        require(bytes.size<990000) { "Ops-Data exceeds the current file limit. No changes were saved." }
        val body=JSONObject().put("message","Update Ops progress")
            .put("content",Base64.encodeToString(bytes,Base64.NO_WRAP))
        if(sha!=null) body.put("sha",sha)
        return request(t,file,body)!!.getJSONObject("content").getString("sha")
    }

    private fun current(t:String)=requireNotNull(fetch(t)) { "Missing ops.json. Reconnect in Profile." }

    // One-time migration only. No new local records are written.
    private fun legacy(c:Context, args:Map<*,*>):JSONObject {
        val records=JSONObject()
        for(key in keys) (args[key] as? String)?.let { records.put(key,parse(key,it)) }
        val path=c.getDatabasePath("ops.db")
        if(path.exists()) {
            SQLiteDatabase.openDatabase(path.path,null,SQLiteDatabase.OPEN_READONLY).use { db ->
                db.rawQuery("SELECT name,payload FROM collections",null).use {
                    while(it.moveToNext()) records.put(it.getString(0),parse(it.getString(0),it.getString(1)))
                }
            }
        }
        val accounts=JSONObject(encrypted(c,"ops_mail").getString("accounts","{}")!!)
        for(email in accounts.keys()) {
            val a=accounts.getJSONObject(email)
            a.remove("secret")
            a.put("active",false)
        }
        return JSONObject().put("records",records).put("accounts",accounts)
    }

    private fun oldBackup(c:Context,t:String,args:Map<*,*>):JSONObject? {
        val old=request(t,"/contents/progress.v1") ?: return null
        val pass=(args["legacy"] as? String)?.ifBlank { null } ?: login(c).getString("pass",null)
        require(!pass.isNullOrEmpty()) { "An older encrypted backup exists. Enter its recovery phrase once." }
        return try {
            val bytes=Base64.decode(old.getString("content"),Base64.DEFAULT)
            val spec=PBEKeySpec(pass.toCharArray(),bytes.copyOfRange(0,16),600000,256)
            val raw=SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded
            val aes=Cipher.getInstance("AES/GCM/NoPadding")
            aes.init(Cipher.DECRYPT_MODE,SecretKeySpec(raw,"AES"),GCMParameterSpec(128,bytes,16,12))
            val oldRecords=JSONObject(String(aes.doFinal(bytes,28,bytes.size-28),Charsets.UTF_8)).getJSONObject("records")
            val result=JSONObject()
            for(key in keys) if(oldRecords.has(key)) result.put(key,parse(key,oldRecords.getString(key)))
            result
        } catch (_:Exception) { throw IllegalArgumentException("Could not read the previous backup. Check its recovery phrase.") }
    }

    private fun connect(c:Context,args:Map<*,*>) {
        val t=(args["token"] as? String).orEmpty().trim()
        require(t.isNotEmpty()) { "Enter a GitHub token." }
        val remote=fetch(t)
        val data=remote?.data ?: JSONObject().put("version",2).put("records",oldBackup(c,t,args) ?: JSONObject()).put("accounts",JSONObject())
        val initial=data.toString()
        val local=legacy(c,args)
        val source=local.getJSONObject("records")
        val records=data.getJSONObject("records")
        val accounts=data.getJSONObject("accounts")
        val oldAccounts=local.getJSONObject("accounts")
        var conflict=false
        for(key in source.keys()) {
            if(!records.has(key)) records.put(key,source.get(key))
            else if(records.get(key).toString()!=source.get(key).toString()) conflict=true
        }
        for(email in oldAccounts.keys()) {
            if(!accounts.has(email)) accounts.put(email,oldAccounts.get(email))
            else if(accounts.get(email).toString()!=oldAccounts.get(email).toString()) conflict=true
        }
        if(conflict) {
            // Keep the entire prior device snapshot in GitHub without overwriting newer edits.
            val imports=data.optJSONObject("previousDevices") ?: JSONObject()
            val id=java.util.UUID.nameUUIDFromBytes(local.toString().toByteArray()).toString()
            imports.put(id,local)
            data.put("previousDevices",imports)
        }
        if(remote==null || data.toString()!=initial) {
            val expected=push(t,data,remote?.sha)
            require(current(t).sha==expected) { "Could not confirm upload. Existing data was retained." }
        }
        val prefs=login(c).edit().clear()
        if(args["remember"]==true) prefs.putString("github",t)
        check(prefs.commit())
        session=t
        WorkManager.getInstance(c).cancelUniqueWork("ops-progress")
        encrypted(c,"ops_mail").edit().remove("accounts").commit()
        if(c.getDatabasePath("ops.db").exists()) c.deleteDatabase("ops.db")
    }

    @Synchronized fun command(c:Context,method:String,args:Map<*,*>):Any? {
        val key=args["key"] as? String ?: ""
        when(method) {
            "status" -> return mapOf("enabled" to (access(c)!=null),"remember" to login(c).contains("github"))
            "connect" -> connect(c,args)
            "disconnect" -> {
                session=null
                check(login(c).edit().remove("github").commit())
                WorkManager.getInstance(c).cancelUniqueWork("applications")
            }
            "read","write" -> {
                val t=token(c)
                val remote=current(t)
                val records=remote.data.getJSONObject("records")
                require(key in keys)
                val old=records.opt(key)?.toString()
                if(method=="read") return old
                require(old==args["expected"]) { "This data changed. Reopen the page before saving." }
                val next=parse(key,args["value"] as String)
                records.put(key,next)
                push(t,remote.data,remote.sha)
                return next.toString()
            }
        }
        return null
    }

    @Synchronized fun <T> mail(c:Context,change:(JSONObject)->T):T {
        val t=token(c)
        val remote=current(t)
        val accounts=remote.data.getJSONObject("accounts")
        val before=accounts.toString()
        val result=change(accounts)
        if(before!=accounts.toString()) push(t,remote.data,remote.sha)
        return result
    }
}
