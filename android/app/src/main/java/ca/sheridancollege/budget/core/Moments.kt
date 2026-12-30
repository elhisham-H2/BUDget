package ca.sheridancollege.budget.core

import java.time.LocalDate
import java.time.temporal.ChronoUnit
import kotlin.math.roundToInt

/** Where Buddy is, & what he's holding. The same places as BuddyScene.swift & moments.ts. */
enum class Place { MONEY, SLOW, BILL, NIGHT, PLAN, RECEIPT, WALLET, GROW, PRAYER, CAR }

data class Moment(val id: String, val place: Place, val bill: Rec? = null, val days: Int = 0, val name: String = "")

/** What Buddy says first. The most urgent thing comes first, & money is always there. */
fun moments(hour: Int, today: String, bills: List<Rec>, dueDates: Map<String, String>, cycleStart: String, isOver: Boolean, prayer: Pair<String, Int>? = null, service: String? = null): List<Moment> = buildList {
    if (prayer != null) add(Moment("prayer", Place.PRAYER, days = prayer.second, name = prayer.first))
    if (hour >= 22 || hour < 4) add(Moment("night", Place.NIGHT))
    fun days(bill: Rec) = dueDates[bill.id]?.let { ChronoUnit.DAYS.between(LocalDate.parse(today), LocalDate.parse(it)).toInt() } ?: -1
    bills.filter { it.s("lastPaidCycle") != cycleStart && days(it) in 0..3 }.sortedBy { days(it) }.take(2).forEach { add(Moment("bill-${it.id}", Place.BILL, it, days(it))) }
    add(Moment("money", Place.MONEY))
    if (isOver) add(Moment("slow", Place.SLOW))
    if (service != null) add(Moment("car", Place.CAR, name = service))
}

/** The next prayer, once it's 45 minutes away or less. */
fun prayerSoon(names: List<String>, times: List<Long>?, now: Long): Pair<String, Int>? {
    val i = times?.indexOfFirst { it >= now } ?: -1
    if (times == null || i < 0) return null
    val minutes = ((times[i] - now) / 60_000.0).roundToInt()
    return if (minutes <= 45) names[i] to minutes else null
}

/** The running total for each day from the start of the budget to today. */
fun soFar(items: List<Rec>, days: List<String>, today: String): List<Long> {
    val byDay = items.filter { it.s("type") == "expense" }.groupBy { it.s("localDate") }.mapValues { (_, list) -> list.sumOf { it.n("amountMinor") } }
    var total = 0L
    return days.filter { it <= today }.map { total += byDay[it] ?: 0; total }
}
