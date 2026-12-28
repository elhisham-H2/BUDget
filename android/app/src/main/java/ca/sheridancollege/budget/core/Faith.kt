package ca.sheridancollege.budget.core

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.chrono.HijrahDate
import java.time.temporal.ChronoField
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.asin
import kotlin.math.atan
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.roundToLong
import kotlin.math.sin
import kotlin.math.tan

/** The same answers as web/src/faith.ts. Worked out on the phone, with nothing sent. */
val FAITHS = listOf("christian", "islamic", "jewish")
data class Holiday(val name: String, val date: String, val note: String? = null)

private fun next(today: String, note: String?, days: List<Pair<String, (Int) -> LocalDate>>, years: IntRange): List<Holiday> {
    val from = LocalDate.parse(today)
    return days.map { (name, on) -> Holiday(name, years.map(on).first { it >= from }.toString(), note) }.sortedBy { it.date }
}

/** Days from the start of the Hebrew calendar to a year's first day, before the two rules that move it. */
private fun molad(year: Int): Long {
    val months = Math.floorDiv(235L * year - 234, 19L)
    val parts = 12_084 + 13_753 * months
    val day = 29 * months + Math.floorDiv(parts, 25_920L)
    return if (Math.floorMod(3 * (day + 1), 7L) < 3) day + 1 else day
}
private fun roshHashanah(year: Int): LocalDate {
    val delay = if (molad(year + 1) - molad(year) == 356L) 2 else if (molad(year) - molad(year - 1) == 382L) 1 else 0
    return LocalDate.ofEpochDay(-1_373_427L - 719_163 + molad(year) + delay)
}
/** Jewish days begin the evening before. Purim is in Adar II in a leap year. */
fun jewish(today: String): List<Holiday> {
    fun tishri(day: Long) = { y: Int -> roshHashanah(y).plusDays(day - 1) }
    fun passover(plus: Long) = { y: Int -> roshHashanah(y + 1).minusDays(163).plusDays(plus) }
    fun hanukkah(y: Int): LocalDate {
        val length = roshHashanah(y + 1).toEpochDay() - roshHashanah(y).toEpochDay()
        return roshHashanah(y).plusDays(30 + (if (length % 10 == 5L) 30L else 29L) + 24)
    }
    val year = today.take(4).toInt() + 3760
    return next(today, "eveningBefore", listOf(
        "Rosh Hashanah" to tishri(1), "Yom Kippur" to tishri(10), "Sukkot" to tishri(15), "Hanukkah" to ::hanukkah,
        "Purim" to passover(-30), "Passover" to passover(0), "Shavuot" to passover(50),
    ), year..year + 2)
}
/** The real days depend on the moon sighting, so they can be a day off. */
fun islamic(today: String): List<Holiday> {
    fun on(month: Int, day: Int) = { y: Int -> LocalDate.from(HijrahDate.of(y, month, day)) }
    val year = HijrahDate.from(LocalDate.parse(today)).get(ChronoField.YEAR)
    return next(today, "moonSighting", listOf("Ramadan" to on(9, 1), "Eid al-Fitr" to on(10, 1), "Hajj" to on(12, 8), "Eid al-Adha" to on(12, 10)), year..year + 1)
}

fun easter(year: Int, orthodox: Boolean): LocalDate {
    if (orthodox) { // Worked out on the Julian calendar, then moved 13 days. Right until 2100.
        val d = (19 * (year % 19) + 15) % 30
        val f = d + (2 * (year % 4) + 4 * (year % 7) - d + 34) % 7 + 114
        return LocalDate.of(year, f / 31, f % 31 + 1).plusDays(13)
    }
    val a = year % 19; val b = year / 100; val c = year % 100
    val h = (19 * a + b - b / 4 - (8 * b + 13) / 25 + 15) % 30
    val l = (32 + 2 * (b % 4) + 2 * (c / 4) - h - c % 4) % 7
    val f = h + l - 7 * ((a + 11 * h + 22 * l) / 451) + 114
    return LocalDate.of(year, f / 31, f % 31 + 1)
}
fun christian(today: String, orthodox: Boolean): List<Holiday> {
    fun from(days: Long) = { y: Int -> easter(y, orthodox).plusDays(days) }
    val year = today.take(4).toInt()
    return next(today, null, listOf(
        if (orthodox) "Great Lent begins" to from(-48) else "Ash Wednesday" to from(-46), "Palm Sunday" to from(-7), "Good Friday" to from(-2),
        "Easter" to from(0), "Pentecost" to from(49), "Christmas" to { y: Int -> LocalDate.of(y, 12, 25) },
    ), year..year + 1)
}
fun holidaysFor(faith: String, today: String, orthodox: Boolean) = when (faith) { "islamic" -> islamic(today); "jewish" -> jewish(today); else -> christian(today, orthodox) }

private fun rad(x: Double) = x * PI / 180
private fun deg(x: Double) = x * 180 / PI
private fun wrap(x: Double, n: Double) = ((x % n) + n) % n
/** Low-precision sun position, good to about a minute. */
private class Sun(date: String, lat: Double, lon: Double) {
    private val midnight = LocalDate.parse(date).atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli()
    private val days = midnight / 864e5 + 2_440_587.5 + .5 - lon / 360 - 2_451_545
    val phi = rad(lat)
    val declination: Double
    val noon: Double
    init {
        val anomaly = rad(357.529 + .98560028 * days); val mean = wrap(280.459 + .98564736 * days, 360.0)
        val along = rad(mean + 1.915 * sin(anomaly) + .02 * sin(2 * anomaly)); val tilt = rad(23.439 - 3.6e-7 * days)
        var equation = mean / 15 - wrap(deg(atan2(cos(tilt) * sin(along), cos(along))) / 15, 24.0)
        if (equation > 12) equation -= 24 else if (equation < -12) equation += 24
        declination = asin(sin(tilt) * sin(along))
        noon = 12 - lon / 15 - equation
    }
    fun at(hour: Double) = midnight + (hour * 60).roundToLong() * 60_000
    /** Hours from noon until the sun is this far below the horizon, or null when it never is. */
    fun hours(angle: Double): Double? {
        val c = (-sin(rad(angle)) - sin(declination) * sin(phi)) / (cos(declination) * cos(phi))
        return if (abs(c) <= 1) deg(acos(c)) / 15 else null
    }
}
/** How far the sun is below the horizon at Fajr & Isha. A null Isha means 90 minutes after Maghrib. */
class Method(val id: String, val title: String, val fajr: Double, val isha: Double?)
val METHODS = listOf(
    Method("northAmerica", "ISNA (North America)", 15.0, 15.0), Method("muslimWorldLeague", "Muslim World League", 18.0, 17.0), Method("egypt", "Egypt", 19.5, 17.5),
    Method("ummAlQura", "Umm al-Qura (Makkah)", 18.5, null), Method("karachi", "Karachi", 18.0, 18.0),
)
val PRAYERS = listOf("Fajr", "Dhuhr", "Asr", "Maghrib", "Isha")
/** Five moments in milliseconds, or null where the sun doesn't rise or set that day. */
fun prayerTimes(date: String, lat: Double, lon: Double, method: String = "", hanafi: Boolean = false): List<Long>? {
    val s = Sun(date, lat, lon)
    val set = s.hours(.833) ?: return null
    val asr = s.hours(-deg(atan(1 / ((if (hanafi) 2 else 1) + tan(abs(s.phi - s.declination)))))) ?: return null
    // Far north or south the sky can stay light all night. Fajr & Isha then take a share of the night.
    val night = 24 - 2 * set
    fun twilight(angle: Double) = minOf(s.hours(angle) ?: Double.MAX_VALUE, set + night * angle / 60)
    val m = METHODS.firstOrNull { it.id == method } ?: METHODS[0]
    return listOf(s.noon - twilight(m.fajr), s.noon, s.noon + asr, s.noon + set, s.noon + (m.isha?.let(::twilight) ?: (set + 1.5))).map(s::at)
}
/** Degrees clockwise from true north. */
fun qibla(lat: Double, lon: Double): Double {
    val from = rad(lat); val turn = rad(39.8262 - lon)
    return wrap(deg(atan2(sin(turn), cos(from) * tan(rad(21.4225)) - sin(from) * cos(turn))), 360.0)
}
/** Candle lighting 18 minutes before sunset on Friday, & nightfall on Saturday. */
fun shabbat(today: String, now: Long, lat: Double, lon: Double): Pair<Long, Long>? {
    for (i in -1L..7L) {
        val day = addDays(today, i)
        if (LocalDate.parse(day).dayOfWeek != DayOfWeek.FRIDAY) continue
        val a = Sun(day, lat, lon); val b = Sun(addDays(day, 1), lat, lon)
        val set = a.hours(.833); val dark = b.hours(8.5)
        if (set != null && dark != null && b.at(b.noon + dark) > now) return a.at(a.noon + set) - 18 * 60_000 to b.at(b.noon + dark)
    }
    return null
}
class Zakat(val nisab: Long, val due: Long)
/** 85 g of pure gold is the common measure of nisab. `gram` is the price of one gram, in minor units. */
fun zakat(assets: Long, debts: Long, gram: Double?): Zakat? {
    if (gram == null || gram <= 0) return null
    val nisab = (85 * gram).roundToLong()
    val wealth = maxOf(0, assets - maxOf(0, debts))
    return Zakat(nisab, if (wealth >= nisab) mulDivRound(wealth, 1, 40) else 0)
}
