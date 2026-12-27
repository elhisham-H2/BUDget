package ca.sheridancollege.budget.core

import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.util.Locale

// The same advice as the iPhone app. Weather is free data from MET Norway & covers about nine days.
/** `wind` is km an hour & `rain` is mm an hour. */
data class Hour(val time: Instant, val temperature: Double, val wind: Double, val rain: Double, val symbol: String) {
    val wet: Boolean get() = rain >= 0.3 || listOf("rain", "sleet", "snow", "thunder").any { it in symbol }
}
/** `dry` is the closest dry hour that day, when the plan looks wet. */
data class Weather(val hour: Hour, val dry: Instant?) {
    val advice: String get() = when {
        "thunder" in hour.symbol -> "w_thunder"
        hour.wet -> if ("snow" in hour.symbol || hour.temperature <= 0) "w_snow" else "w_wet"
        hour.temperature <= -12 -> "w_freezing"
        hour.wind >= 45 -> "w_windy"
        hour.temperature <= 8 -> "w_cold"
        hour.temperature >= 30 -> "w_hot"
        else -> "w_good"
    }
    val picture: String get() = hour.symbol.let { s ->
        val night = s.endsWith("_night")
        when {
            "thunder" in s -> "⛈️"
            "snow" in s || "sleet" in s -> "🌨️"
            "rain" in s -> "🌧️"
            s.startsWith("fog") -> "🌫️"
            s.startsWith("clearsky") -> if (night) "🌙" else "☀️"
            !night && (s.startsWith("fair") || s.startsWith("partlycloudy")) -> "🌤️"
            else -> "☁️"
        }
    }
}
val EMOJIS = listOf("🎉", "🍽️", "☕️", "🎬", "🎳", "🏀", "🏒", "🎤", "🏕️", "🏖️", "🛍️", "✈️")

fun startsAt(date: String, time: String, zone: ZoneId = ZoneId.systemDefault()): Instant? = runCatching { LocalDate.parse(date).atTime(LocalTime.parse(time)).atZone(zone).toInstant() }.getOrNull()
fun tooFar(at: Instant, now: Instant = Instant.now()): Boolean = at > now.plus(Duration.ofHours(228))

fun weatherAt(at: Instant, hours: List<Hour>, zone: ZoneId = ZoneId.systemDefault()): Weather? {
    fun gap(h: Hour) = Duration.between(at, h.time).abs()
    val hour = hours.minByOrNull(::gap)?.takeIf { gap(it) <= Duration.ofMinutes(210) } ?: return null
    val day = at.atZone(zone).toLocalDate()
    val dry = if (!hour.wet) null else hours.filter { h -> h.time.atZone(zone).let { !h.wet && it.toLocalDate() == day && it.hour in 9..22 } }.minByOrNull(::gap)
    return Weather(hour, dry?.time)
}

private val saved = mutableMapOf<String, Pair<Instant, List<Hour>>>()
/** Asks about an area about 1 km wide. No name, plan or account is sent. Call it off the main thread. */
fun forecast(latE2: Long, lonE2: Long, at: Instant): Weather? {
    val now = Instant.now()
    if (at < now.minusSeconds(3600) || tooFar(at, now)) return null
    val spot = String.format(Locale.US, "lat=%.2f&lon=%.2f", latE2 / 100.0, lonE2 / 100.0)
    val hours = synchronized(saved) { saved[spot]?.takeIf { it.first > now.minusSeconds(3600) }?.second } ?: runCatching {
        val c = URL("https://api.met.no/weatherapi/locationforecast/2.0/compact?$spot").openConnection() as HttpURLConnection
        c.connectTimeout = 12_000; c.readTimeout = 12_000
        // MET Norway asks every app to say who it is & where to reach its developer.
        c.setRequestProperty("User-Agent", "BUDget/1.0 https://github.com/elhisham-H2/BUDget")
        try { decodeForecast(c.inputStream.use { it.reader().readText() }) } finally { c.disconnect() }
    }.getOrNull()?.also { synchronized(saved) { saved[spot] = now to it } } ?: return null
    return weatherAt(at, hours)
}
private fun decodeForecast(text: String): List<Hour> {
    val steps = JSONObject(text).getJSONObject("properties").getJSONArray("timeseries")
    return (0 until steps.length()).mapNotNull { i ->
        val step = steps.getJSONObject(i)
        val data = step.getJSONObject("data")
        val now = data.getJSONObject("instant").getJSONObject("details")
        val one = data.optJSONObject("next_1_hours")
        val next = one ?: data.optJSONObject("next_6_hours")
        if (next == null || !now.has("air_temperature")) return@mapNotNull null
        val rain = next.optJSONObject("details")?.optDouble("precipitation_amount", 0.0) ?: 0.0
        Hour(Instant.parse(step.getString("time")), now.getDouble("air_temperature"), now.optDouble("wind_speed", 0.0) * 3.6, if (one == null) rain / 6 else rain, next.getJSONObject("summary").getString("symbol_code"))
    }
}

/** Leaves the budget out. It's the person's own business. */
fun invite(h: Rec, time: String, youIn: String): String =
    listOfNotNull("${h.s("emoji")} ${h.s("title")}", "🗓️ $time", h.s("place")?.let { "📍 $it" }, h.s("notes"), youIn).joinToString("\n")
