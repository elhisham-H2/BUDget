package ca.sheridancollege.budget.core

import java.security.MessageDigest

/** Stores bought from before, by name. Where they are isn't known, because places never sync. */
class Visited(val name: String, val visits: Int, val average: Long, val last: String)
fun visited(list: List<Rec>): List<Visited> = list.filter { it.live && it.s("type") == "expense" }.groupBy { it.s("title")!!.trim().lowercase() }.values.map { group ->
    val last = group.maxBy { it.s("localDate")!! }
    Visited(last.s("title")!!.trim(), group.size, mulDivRound(group.sumOf { it.n("amountMinor") }, 1, group.size.toLong()), last.s("localDate")!!)
}.sortedWith(compareByDescending<Visited> { it.visits }.thenByDescending { it.last })

/** The grown-up PIN for Kids View is only kept scrambled with random text. */
fun hashPin(pin: String, salt: String): String = MessageDigest.getInstance("SHA-256").digest("$salt:$pin".toByteArray()).joinToString("") { "%02x".format(it) }
fun pinDigits(text: String): String = text.filter { it.isDigit() }.map { it.digitToInt() }.joinToString("").take(8)
/** How long to wait after this many wrong PINs, in milliseconds. */
fun pinWait(tries: Int): Long = if (tries < 5) 0 else 30_000L shl minOf(tries - 5, 5)
/** After a forgotten PIN, Kids View can be closed a day later, so nobody is locked out for good. */
fun canLeaveWithoutPin(forgotAt: Long?, now: Long) = forgotAt != null && now - forgotAt > 86_400_000
