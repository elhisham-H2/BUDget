package ca.sheridancollege.budget.core

import java.security.MessageDigest
import java.time.DateTimeException
import java.time.LocalDate
import kotlin.math.abs

/** Bank file imports, for shared/SPEC.md section 7. Must give the same IDs as web/src/csv.ts. */
fun parseCsv(text: String): List<List<String>> {
    val src = text.removePrefix("\uFEFF")
    val firstLine = src.takeWhile { it != '\r' && it != '\n' }
    val sep = listOf(',', ';', '\t').maxByOrNull { c -> firstLine.count { it == c } }!!
    val rows = mutableListOf<List<String>>()
    var row = mutableListOf<String>()
    val cell = StringBuilder()
    var quoted = false
    fun endCell() { row.add(cell.toString().trim()); cell.clear() }
    fun endRow() { endCell(); if (row.any { it.isNotEmpty() }) rows.add(row); row = mutableListOf() }
    var i = 0
    while (i < src.length) {
        val c = src[i]
        when {
            quoted && c != '"' -> cell.append(c)
            quoted && src.getOrNull(i + 1) == '"' -> { cell.append('"'); i++ }
            quoted -> quoted = false
            c == '"' && cell.isBlank() -> { quoted = true; cell.clear() }
            c == sep -> endCell()
            c == '\n' || c == '\r' -> { if (c == '\r' && src.getOrNull(i + 1) == '\n') i++; endRow() }
            else -> cell.append(c)
        }
        i++
    }
    endRow()
    return rows
}

private val SPLIT_DATE = Regex("""^(\d{1,4})[-/.](\d{1,2})[-/.](\d{1,4})(?:[T\s].*)?$""")
private val JOINED_DATE = Regex("""^(\d{4})(\d{2})(\d{2})$""")

fun parseDate(text: String, dayFirst: Boolean): String? {
    val m = SPLIT_DATE.find(text.trim()) ?: JOINED_DATE.find(text.trim()) ?: return null
    val (a, b, c) = m.groupValues.drop(1).map { it.toInt() }
    val (y, month, d) = if (m.groupValues[1].length == 4) listOf(a, b, c) else if (dayFirst) listOf(c, b, a) else listOf(c, a, b)
    val year = if (y < 100) 2000 + y else y
    if (year < 1970) return null
    return try { LocalDate.of(year, month, d).toString() } catch (_: DateTimeException) { null }
}

data class Mapping(
    val header: Boolean, val date: Int, val description: Int, val amount: Int, val debit: Int, val credit: Int,
    val dayFirst: Boolean, val flip: Boolean = false,
)
data class ImportRow(val line: Int, val date: String, val description: String, val amount: Long)
data class FoundRow(val row: ImportRow, val importRef: String, val id: String)

private val DAY_CHECK = Regex("""^(\d{1,2})[-/.]\d{1,2}[-/.]""")

fun guessMapping(rows: List<List<String>>): Mapping {
    fun isDate(s: String) = parseDate(s, false) != null || parseDate(s, true) != null
    val first = rows.firstOrNull() ?: emptyList()
    val header = first.none(::isDate)
    val names = if (header) first.map { it.lowercase() } else emptyList()
    fun find(vararg words: String): Int = words.firstNotNullOfOrNull { w -> names.indexOfFirst { w in it }.takeIf { it >= 0 } } ?: -1
    val date = if (header) find("date", "posted") else first.indexOfFirst(::isDate)
    val dayFirst = rows.drop(if (header) 1 else 0).take(200)
        .any { r -> (DAY_CHECK.find(r.getOrElse(date) { "" })?.groupValues?.get(1)?.toInt() ?: 0) > 12 }
    var debit = find("debit", "withdrawal")
    var credit = find("credit", "deposit")
    val amount = find("amount", "cad", "value")
    if (amount >= 0 || debit < 0 || credit < 0 || debit == credit) { debit = -1; credit = -1 }
    return Mapping(header, date, find("description", "merchant", "payee", "details", "name", "memo"), amount, debit, credit, dayFirst)
}

/** `amount` is signed: negative means money spent. Rows that can't be read are returned as line numbers. */
fun readRows(rows: List<List<String>>, m: Mapping, exponent: Int): Pair<List<ImportRow>, List<Int>> {
    val good = mutableListOf<ImportRow>()
    val bad = mutableListOf<Int>()
    val skip = if (m.header) 1 else 0
    rows.drop(skip).forEachIndexed { i, r ->
        fun cell(at: Int) = r.getOrElse(at) { "" }
        val line = i + 1 + skip
        val date = parseDate(cell(m.date), m.dayFirst)
        val description = cell(m.description).replace(Regex("""\s+"""), " ").trim()
        val amount = if (m.amount >= 0) parseMoney(cell(m.amount), exponent) else {
            val out = if (cell(m.debit).isEmpty()) 0L else parseMoney(cell(m.debit), exponent)
            val into = if (cell(m.credit).isEmpty()) 0L else parseMoney(cell(m.credit), exponent)
            if (out == null || into == null) null else abs(into) - abs(out)
        }
        if (date == null || description.isEmpty() || amount == null || amount == 0L) bad.add(line)
        else good.add(ImportRow(line, date, description, if (m.flip) -amount else amount))
    }
    return good to bad
}

private fun hex(b: ByteArray) = b.joinToString("") { "%02x".format(it) }
private const val NAMESPACE = "6f1d3c528a574c0e9b1e2d7f4a90c3b8"

fun importRef(cardId: String?, r: ImportRow, n: Int): String =
    hex(MessageDigest.getInstance("SHA-256").digest("${cardId ?: ""}|${r.date}|${r.amount}|${r.description}|$n".toByteArray()))

/** A UUIDv5, so importing a file twice finds the same records. */
fun importId(uid: String, ref: String): String {
    val space = NAMESPACE.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
    val h = MessageDigest.getInstance("SHA-1").digest(space + "$uid:$ref".toByteArray()).copyOf(16)
    h[6] = ((h[6].toInt() and 0x0f) or 0x50).toByte()
    h[8] = ((h[8].toInt() and 0x3f) or 0x80).toByte()
    val s = hex(h)
    return listOf(s.substring(0, 8), s.substring(8, 12), s.substring(12, 16), s.substring(16, 20), s.substring(20)).joinToString("-")
}

fun identify(uid: String, cardId: String?, rows: List<ImportRow>): List<FoundRow> {
    val seen = mutableMapOf<String, Int>()
    return rows.map { r ->
        val key = "${r.date}|${r.amount}|${r.description}"
        val n = seen.getOrDefault(key, 0)
        seen[key] = n + 1
        val ref = importRef(cardId, r, n)
        FoundRow(r, ref, importId(uid, ref))
    }
}
