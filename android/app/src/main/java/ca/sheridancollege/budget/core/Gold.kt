package ca.sheridancollege.budget.core

import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/** Today's market price from the same free list as the iPhone & web apps. Nothing about the person is sent. */
class GoldPrices(val date: String, private val ounce: JSONObject) {
    fun gram(code: String): Double? = ounce.optDouble(code, 0.0).takeIf { it > 0 }?.div(31.1034768)
    fun json(): JSONObject = JSONObject().put("date", date).put("ounce", ounce)
}
val KARATS = listOf(24, 22, 21, 18, 14, 10)
val GOLD_CODES = listOf("CAD", "USD", "EUR", "GBP", "AED", "SAR", "OMR", "KWD", "INR", "PKR")

private fun load(version: String): GoldPrices? = runCatching {
    val c = URL("https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@$version/v1/currencies/xau.min.json").openConnection() as HttpURLConnection
    c.connectTimeout = 10_000; c.readTimeout = 10_000
    try {
        val all = JSONObject(c.inputStream.use { it.reader().readText() })
        val xau = all.getJSONObject("xau")
        val ounce = JSONObject()
        for (key in xau.keys()) if (key.length == 3 && xau.getDouble(key) > 0) ounce.put(key.uppercase(), xau.getDouble(key))
        GoldPrices(all.getString("date"), ounce).takeIf { it.gram("USD") != null }
    } finally { c.disconnect() }
}.getOrNull()

fun readGold(saved: String?): List<GoldPrices?> = runCatching {
    JSONArray(saved).let { a -> (0 until 3).map { i -> a.optJSONObject(i)?.let { GoldPrices(it.getString("date"), it.getJSONObject("ounce")) } } }
}.getOrDefault(listOf(null, null, null))
fun writeGold(prices: List<GoldPrices?>): String = JSONArray(prices.map { it?.json() ?: JSONObject.NULL }).toString()

/** Now, 30 days ago & a year ago. Keeps the last known price when a download fails. Call it off the main thread. */
fun goldPrices(old: List<GoldPrices?>, today: String): List<GoldPrices?> =
    if ((old[0]?.date ?: "") >= today) old else listOf("latest", addDays(today, -30), addDays(today, -365)).mapIndexed { i, v -> load(v) ?: old[i] }
