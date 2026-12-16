package app.ag5.life

import android.text.Html
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.net.URL
import java.net.URLEncoder
import java.text.SimpleDateFormat
import java.util.*
import javax.net.ssl.HttpsURLConnection

internal object ApplicationDraft {
    const val title="Bewerbung als Aushilfe – {role}"
    const val body="""Guten Tag,

ich möchte mich bei {company} für kurzfristige Einsätze in Dortmund und Umgebung bewerben. Besonders interessieren mich freie Schichten in den nächsten Tagen und am Wochenende.

Gerne unterstütze ich Ihr Team im Service, beim Ausschank oder beim Auf- und Abbau. Haben Sie aktuell noch Bedarf? Über eine kurze Rückmeldung mit Einsatzort und Arbeitszeiten würde ich mich freuen.

Mit freundlichen Grüßen
{name}"""

    fun settings(c:android.content.Context,update:Map<*,*>?):Map<String,String> {
        val p=c.getSharedPreferences("ops_standards",0)
        if(update!=null){
            val subject=(update["title"] as? String).orEmpty().trim()
            val message=(update["body"] as? String).orEmpty().trim()
            require(subject.isNotEmpty() && !subject.contains(Regex("[\r\n]")) && message.isNotEmpty())
            check(p.edit().putString("title",subject).putString("body",message).commit())
        }
        return mapOf("title" to p.getString("title",title)!!,"body" to p.getString("body",body)!!)
    }

    fun render(template:String,job:JSONObject,name:String):String =
        Regex("""\{(name|role|company)\}""").replace(template){ match ->
            val field=match.groupValues[1]
            if(field=="name")name else job.optString(field)
        }

    private const val base="https://rest.arbeitsagentur.de/jobboerse/jobsuche-service/pc"
    private fun read(url:String):String{
        val conn=URL(url).openConnection() as HttpsURLConnection
        return try{
            conn.instanceFollowRedirects=false
            conn.connectTimeout=7000
            conn.readTimeout=10000
            if(url.startsWith(base))conn.setRequestProperty("X-API-Key","jobboerse-jobsuche")
            check(conn.responseCode==200)
            conn.inputStream.bufferedReader().use{it.readText()}
        }finally{conn.disconnect()}
    }

    private fun listing(company:String,role:String,source:String,city:String)=JSONObject()
        .put("company",company).put("role",role).put("source",source).put("city",city)

    private val invitation=Regex("""(?i)(?:bewerbung|bewirb dich|bewerben sie sich|kurze (?:e-?)?mail)[^@\n]{0,80}?(?:an|unter|per e-?mail|via e-?mail)\s*:?\s*([a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,})""")
    private val unsuitable=Regex("""(?i)online only|ausschließlich online|nur online|keine bewerbung.{0,30}mail|mit (?:deinem |ihrem )?lebenslauf|vollständige bewerbungsunterlagen|kontakt für rückfragen""")
    private val flexible=Regex("""(?i)minijob|nebenjob|kurzfristig|aushilfe|eventhelfer|veranstaltungshelfer|wochenende|weihnacht|silvester""")
    private val service=Regex("""(?i)gastro|servicekraft|servicepersonal|ausschank|kellner|catering|eventhelfer|veranstaltungshelfer|eventservice|küchenhilfe|thekenkraft""")
    private fun nearby(round:Int,excluded:Set<String>,found:JSONArray):JSONObject?{
        val term=listOf("Servicekraft","Eventhelfer","Aushilfe Gastronomie","Kellner","Veranstaltungshelfer","Catering")[round%6]
        val termId=URLEncoder.encode(term,"UTF-8")
        val results=JSONObject(read("$base/v6/jobs?was=$termId&wo=Dortmund&umkreis=30&size=100&page=1&angebotsart=1")).getJSONArray("ergebnisliste")
        val date=SimpleDateFormat("yyyy-MM-dd",Locale.ROOT).apply{timeZone=TimeZone.getTimeZone("Europe/Berlin")}
        val today=date.format(Date())
        val soon=date.format(Date(System.currentTimeMillis()+14L*86400000))
        val seen=mutableSetOf<String>()
        val jobs=(0 until results.length()).map{results.getJSONObject(it)}
            .sortedByDescending{it.optString("datumErsteVeroeffentlichung")}
        for(item in jobs){
            val company=item.optString("firma").trim()
            val role=item.optString("stellenangebotsTitel").trim()
            val ref=item.optString("referenznummer")
            val city=item.optJSONArray("stellenlokationen")?.optJSONObject(0)?.optJSONObject("adresse")?.optString("ort").orEmpty()
            val dates=item.optJSONObject("eintrittszeitraum")
            val end=item.optJSONObject("veroeffentlichungszeitraum")?.optString("bis").orEmpty()
            if(company.isBlank()||company.lowercase() in excluded||city.isBlank()||item.optDouble("entfernung",99.0)>30||
                !ref.matches(Regex("[a-zA-Z0-9_-]+"))||!service.containsMatchIn(role)||
                !(item.optBoolean("istGeringfuegigeBeschaeftigung")||flexible.containsMatchIn(role))||
                dates?.optString("von").orEmpty()>soon||(end.isNotBlank()&&end<today)||
                Regex("[\r\n]").containsMatchIn(company+role)||!seen.add(company.lowercase()))continue
            val row=listing(company,role,"https://www.arbeitsagentur.de/jobsuche/jobdetail/$ref",city).put("ref",ref)
            found.put(row)
            if(found.length()>=25)break
        }
        for(n in 0 until minOf(6,found.length())){
            val row=found.getJSONObject((round/6*6+n)%found.length())
            val code=Base64.encodeToString(row.getString("ref").toByteArray(),Base64.NO_WRAP or Base64.URL_SAFE)
            val text=try{JSONObject(read("$base/v4/jobdetails/$code")).optString("stellenangebotsBeschreibung")}catch(_:Exception){continue}
            if(unsuitable.containsMatchIn(text))continue
            val to=invitation.find(text.replace("[","").replace("*",""))?.groupValues?.get(1)?.lowercase() ?: continue
            if(to.substringAfter('@') in excluded||!android.util.Patterns.EMAIL_ADDRESS.matcher(to).matches())continue
            return row.put("to",to)
        }
        return null
    }

    fun find(c:android.content.Context,excluded:Set<String>):JSONObject?{
        val p=c.getSharedPreferences("ops_standards",0)
        val round=p.getInt("round",0)
        val found=JSONArray()
        val candidate=runCatching{nearby(round,excluded,found)}
        val edit=p.edit().putInt("round",round+1)
        if(candidate.isSuccess)edit.putString("jobs",found.toString())
        edit.putBoolean("offline",candidate.isFailure).apply()
        candidate.getOrNull()?.let{return it}
        // Direct employers that invite short email applications. Recheck before use.
        for((company,role,url,to) in listOf(
            listOf("six4media","Eventservice","https://www.six4media.com/","nebenjob@six4media.com"),
            listOf("Pizzeria De Rosa","Service","https://derosa.de/Jobs/","jobs@derosa.de")
        )){
            if(company.lowercase() in excluded||to.substringAfter('@') in excluded)continue
            val page=runCatching{Html.fromHtml(read(url),Html.FROM_HTML_MODE_LEGACY).toString().replace(160.toChar(),32.toChar())}.getOrNull()?:continue
            if(Regex("""kurze\s+Mail\s+an\s*:?\s*"""+Regex.escape(to),RegexOption.IGNORE_CASE).containsMatchIn(page))
                return listing(company,role,url,"Dortmund").put("to",to)
        }
        return null
    }
}
