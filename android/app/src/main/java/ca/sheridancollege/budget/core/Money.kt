package ca.sheridancollege.budget.core

import kotlin.math.abs

const val MAX_MINOR = 9_000_000_000_000L

private fun latin(s: String) = s.map { if (it in '٠'..'٩') '0' + (it - '٠') else it }.joinToString("")
    .replace('٫', '.').replace('٬', ',').replace('−', '-')
private val PREFIX = Regex("""^([-+]?)\s*(?:[A-Za-z]{2,3}\s*\$?|\$|£|€)\s*""")
private val SUFFIX = Regex("""\s*[A-Za-z]{3}$""")
private val AMOUNT = Regex("""^([-+]?)(\d{1,3}(?:,\d{3})+|\d*)(?:\.(\d*))?$""")

/** Turns typed text such as "$1,234.50" or "(12.00)" into minor units. Returns null if it isn't an exact amount. */
fun parseMoney(text: String, exponent: Int): Long? {
    var s = latin(text).trim()
    var negative = false
    if (s.length > 1 && s.startsWith("(") && s.endsWith(")")) { negative = true; s = s.substring(1, s.length - 1) }
    s = PREFIX.replace(s) { it.groupValues[1] }
    s = SUFFIX.replace(s, "").filterNot { it.isWhitespace() }
    val (sign, whole, fraction) = AMOUNT.matchEntire(s)?.destructured ?: return null
    if (whole.isEmpty() && fraction.isEmpty()) return null
    if (fraction.drop(exponent).any { it != '0' }) return null
    val n = (whole.replace(",", "") + fraction.take(exponent).padEnd(exponent, '0')).ifEmpty { "0" }.toBigInteger()
    if (n > MAX_MINOR.toBigInteger()) return null
    return if (negative != (sign == "-")) -n.toLong() else n.toLong()
}

private fun digits(minor: Long, exponent: Int, group: Boolean): String {
    val s = abs(minor).toString().padStart(exponent + 1, '0')
    val whole = s.dropLast(exponent).let { w -> if (group) w.reversed().chunked(3).joinToString(",").reversed() else w }
    return if (exponent > 0) "$whole.${s.takeLast(exponent)}" else whole
}

/** Plain text for an input box, for example 123450 -> "1234.50". */
fun moneyInput(minor: Long, exponent: Int): String = (if (minor < 0) "-" else "") + digits(minor, exponent, false)

fun formatMoney(minor: Long, currency: String, exponent: Int): String {
    val symbol = when (currency) { "CAD", "USD" -> "$"; "EUR" -> "€"; "GBP" -> "£"; "JPY" -> "¥"; else -> "$currency\u00A0" }
    return (if (minor < 0) "-" else "") + symbol + digits(minor, exponent, true)
}

/** Basis points as typed text, for example 2099 -> "20.99" and 200 -> "2". */
fun percentText(bps: Long): String = moneyInput(bps, 2).trimEnd('0').trimEnd('.')
