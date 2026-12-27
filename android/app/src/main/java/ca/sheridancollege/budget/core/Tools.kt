package ca.sheridancollege.budget.core

import java.time.LocalDate
import java.time.temporal.ChronoUnit
import kotlin.math.roundToLong

/** The same answers as web/src/tools.ts & car.ts, and the iPhone app. Distances are in metres & fuel is in millilitres. */
fun addDays(date: String, days: Long): String = LocalDate.parse(date).plusDays(days).toString()
fun daysBetween(from: String, to: String): Long = ChronoUnit.DAYS.between(LocalDate.parse(from), LocalDate.parse(to))

enum class Verdict { YES, TIGHT, NO }
/** `categoryLeft` is null when no category was picked. */
fun afford(price: Long, s: Summary, categoryLeft: Long?): Pair<Verdict, Long> {
    val after = s.remaining - price
    val verdict = if (after < 0 || (categoryLeft != null && categoryLeft < price)) Verdict.NO else if (price * 2 <= s.safeToSpendToday * 5) Verdict.YES else Verdict.TIGHT
    return verdict to maxOf(0, after) / s.cycle.daysLeft
}

data class Recap(val spent: Long, val before: Long, val earned: Long, val topCategory: String?, val topAmount: Long, val biggest: Rec?)
/** The last seven days, today included, next to the seven before them. */
fun recap(transactions: List<Rec>, today: String): Recap {
    val start = addDays(today, -6)
    val before = addDays(today, -13)
    fun List<Rec>.sum() = sumOf { it.n("amountMinor") }
    val recent = transactions.filter { it.live && it.s("localDate")!! in before..today }
    val expenses = recent.filter { it.s("type") == "expense" }
    val week = expenses.filter { it.s("localDate")!! >= start }
    val top = week.filter { it.s("categoryId") != null }.groupBy { it.s("categoryId") }.mapValues { it.value.sum() }.maxByOrNull { it.value }
    return Recap(week.sum(), expenses.sum() - week.sum(), recent.filter { it.s("type") == "income" && it.s("localDate")!! >= start }.sum(), top?.key, top?.value ?: 0, week.maxByOrNull { it.n("amountMinor") })
}

/** Unpaid bills due from today up to the day before the next payday. */
fun billsBefore(bills: List<Rec>, today: String, payday: String, startDay: Int): List<Rec> {
    val now = cycleFor(today, startDay)
    val next = cycleFor(now.end, startDay)
    return bills.filter { b -> b.live && listOf(now, next).any { c -> dueDate(c, b.n("dueDay").toInt()).let { it >= today && it < payday && b.s("lastPaidCycle") != c.start } } }
}
data class PaySplit(val bills: Long, val savings: Long, val spending: Long, val short: Long)
/** Bills come first, then savings from what's left. The rest is for spending. */
fun splitPay(pay: Long, bills: Long, savingsPercent: Long): PaySplit {
    val forBills = minOf(pay, bills)
    val left = pay - forBills
    val savings = mulDivRound(left, savingsPercent.coerceIn(0, 100), 100)
    return PaySplit(forBills, savings, left - savings, maxOf(0, bills - pay))
}
fun perWeek(target: Long, saved: Long, by: String, today: String): Long {
    val days = maxOf(7, daysBetween(today, by))
    return (maxOf(0, target - saved) * 7 + days - 1) / days
}

private val CAR = listOf("gas", "maintenance", "carInsurance", "registration")
private val WORK = listOf("parking", "phone", "supplies", "otherWork")
private val HEALTH = listOf("medicine", "medical")
val TAX_KINDS = CAR + WORK + HEALTH + listOf("tuition", "studentLoanInterest", "donation")
fun taxGroup(kind: String?) = when (kind) { in CAR -> "car"; in WORK -> "work"; in HEALTH -> "health"; else -> "other" }

data class WorkYear(
    val jobPay: Long, val takenOff: Long, val gigPay: Long, val carShare: Double?, val carClaim: Long, val workCosts: Long,
    val gigProfit: Long, val perHour: Long?, val health: Long, val tuition: Long, val loanInterest: Long, val donations: Long,
)
/** `totalMetres` is everything the car drove that year. Without it, no car costs are counted. */
fun workYear(data: Data, year: String, totalMetres: Long): WorkYear {
    val gigs = data[Kind.JOBS].filter { it.b("isSelfEmployed") }.map { it.id }.toSet()
    val (gig, job) = data.live(Kind.PAY).filter { it.s("localDate")!!.startsWith(year) }.partition { it.s("jobId") in gigs }
    val costs = data.live(Kind.TAX).filter { it.s("localDate")!!.startsWith(year) }
    fun sum(match: (Rec) -> Boolean) = costs.filter(match).sumOf { it.n("amountMinor") }
    val gigPay = gig.sumOf { it.n("earnedMinor") }
    val minutes = gig.sumOf { it.n("minutes") }
    val share = if (totalMetres > 0) minOf(1.0, gig.sumOf { it.n("metres") }.toDouble() / totalMetres) else null
    val carClaim = (sum { taxGroup(it.s("kind")) == "car" } * (share ?: 0.0)).roundToLong()
    val workCosts = costs.filter { taxGroup(it.s("kind")) == "work" }.sumOf { mulDivRound(it.n("amountMinor"), it.n("workBps"), 10_000) }
    val profit = gigPay - carClaim - workCosts
    return WorkYear(
        job.sumOf { it.n("earnedMinor") }, job.sumOf { it.n("takenOffMinor") }, gigPay, share, carClaim, workCosts, profit, if (minutes > 0) mulDivRound(profit, 60, minutes) else null,
        costs.filter { taxGroup(it.s("kind")) == "health" }.sumOf { it.n("amountMinor") - it.n("paidBackMinor") },
        sum { it.s("kind") == "tuition" }, sum { it.s("kind") == "studentLoanInterest" }, sum { it.s("kind") == "donation" && it.b("isOfficial") },
    )
}

// My Car

data class FuelUse(val metres: Long, val millilitres: Long, val cost: Long) {
    val per100 get() = millilitres.toDouble() / metres * 100
    /** In minor units. */
    val costPerKm get() = cost.toDouble() / metres * 1000
}
/** Fuel used between full tanks. Part fills in between are added in. */
fun fuelUse(fills: List<Rec>): FuelUse? {
    var total = FuelUse(0, 0, 0)
    var start: Long? = null
    var fuel = 0L
    var cost = 0L
    for (f in fills.filter { it.live }.sortedBy { it.n("odometerMetres") }) {
        if (f.b("missedOne")) { start = null; fuel = 0; cost = 0 }
        if (start != null) { fuel += f.n("millilitres"); cost += f.n("totalMinor") }
        if (!f.b("isFull")) continue
        val at = f.n("odometerMetres")
        if (start != null && at > start && fuel > 0) total = FuelUse(total.metres + at - start, total.millilitres + fuel, total.cost + cost)
        start = at; fuel = 0; cost = 0
    }
    return total.takeIf { it.metres > 0 }
}
private fun readings(d: Data, ignore: String? = null): List<Pair<String, Long>> =
    (d.live(Kind.FILLS).filter { it.id != ignore }.map { it.s("localDate")!! to it.n("odometerMetres") } +
        d.live(Kind.SERVICES).filter { it.id != ignore && it.n("lastOdometerMetres") > 0 }.map { it.s("lastDate")!! to it.n("lastOdometerMetres") })
        .sortedWith(compareBy({ it.first }, { it.second }))
fun odometer(d: Data): Long? = readings(d).maxOfOrNull { it.second }
/** Needs a week of readings, so one long drive doesn't throw it off. */
fun metresPerDay(d: Data): Double? {
    val all = readings(d)
    if (all.isEmpty()) return null
    val days = daysBetween(all.first().first, all.last().first)
    return if (days >= 7 && all.last().second > all.first().second) (all.last().second - all.first().second).toDouble() / days else null
}
fun drivenIn(d: Data, year: String): Long = readings(d).filter { it.first.startsWith(year) }.map { it.second }.let { if (it.isEmpty()) 0 else it.max() - it.min() }
/** Catches typos: a reading can't be lower than an earlier one or higher than a later one. */
fun readingFits(at: Long, date: String, d: Data, ignore: String? = null) = readings(d, ignore).all { (day, x) -> day == date || (if (day < date) x <= at else x >= at) }

enum class ServiceStatus { OVERDUE, SOON, FINE }
data class ServiceDue(val status: ServiceStatus, val date: String?, val metresLeft: Long?)
/** Whichever comes first: the months or the distance. */
fun serviceDue(s: Rec, d: Data, today: String): ServiceDue {
    val dates = mutableListOf<String>()
    if (s.n("everyMonths") > 0) dates += LocalDate.parse(s.s("lastDate")).plusMonths(s.n("everyMonths")).toString()
    val now = odometer(d)
    var left: Long? = null
    if (s.n("everyMetres") > 0 && s.n("lastOdometerMetres") > 0 && now != null) {
        left = s.n("lastOdometerMetres") + s.n("everyMetres") - now
        val pace = metresPerDay(d)
        if (left <= 0) dates += today else if (pace != null) dates += addDays(today, minOf(left / pace, 3650.0).toLong())
    }
    val date = dates.minOrNull()
    val days = date?.let { daysBetween(today, it) }
    val status = if ((left ?: 1) <= 0 || (days ?: 1) < 0) ServiceStatus.OVERDUE else if ((left ?: Long.MAX_VALUE) <= 500_000 || (days ?: Long.MAX_VALUE) <= 14) ServiceStatus.SOON else ServiceStatus.FINE
    return ServiceDue(status, date, left)
}
/** What to put aside each month so the next services are already paid for. */
fun monthlySetAside(d: Data): Long {
    val perMonth = (metresPerDay(d) ?: 0.0) * 365.25 / 12
    return d.live(Kind.SERVICES).sumOf { s ->
        val months = minOf(s.n("everyMonths").takeIf { it > 0 }?.toDouble() ?: Double.MAX_VALUE, if (s.n("everyMetres") > 0 && perMonth > 0) s.n("everyMetres") / perMonth else Double.MAX_VALUE)
        if (months < Double.MAX_VALUE) s.n("costMinor") / months else 0.0
    }.roundToLong()
}
val SERVICE_IDEAS: List<Triple<String, Long?, Long?>> = listOf(
    Triple("Oil change", 6, 8_000_000), Triple("Tire rotation", 6, 10_000_000), Triple("Swap winter & summer tires", 6, null), Triple("Brake check", 12, 20_000_000),
    Triple("Cabin & air filters", 12, 20_000_000), Triple("Battery check", 12, null), Triple("Insurance renewal", 12, null),
)
