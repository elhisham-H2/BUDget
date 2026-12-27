package ca.sheridancollege.budget.core

import java.math.BigInteger
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.time.temporal.ChronoUnit

/** The same calculations as shared/calc/calc.mjs. ISO dates sort correctly as text. */
data class Cycle(val start: String, val end: String, val daysLeft: Long)

data class Summary(
    val cycle: Cycle, val income: Long, val expense: Long, val net: Long, val budget: Long, val remaining: Long,
    val safeToSpendToday: Long, val savingsRateBps: Long, val cashback: Long, val spentByCategory: Map<String, Long>,
    val uncategorized: Long, val unpaidBills: Long, val billDueDates: Map<String, String>, val cardBalances: Map<String, Long>,
    val assets: Long, val liabilities: Long, val netWorth: Long,
)

/** Multiplies, divides and rounds halves up without overflowing. */
fun mulDivRound(a: Long, b: Long, divisor: Long): Long {
    val d = BigInteger.valueOf(divisor).shiftLeft(1)
    val n = BigInteger.valueOf(a).multiply(BigInteger.valueOf(b)).shiftLeft(1).add(BigInteger.valueOf(divisor))
    val (q, r) = n.divideAndRemainder(d)
    return (if (r.signum() < 0) q - BigInteger.ONE else q).toLong()
}

fun localDate(instant: Instant, timeZone: String): String =
    instant.atZone(runCatching { ZoneId.of(timeZone) }.getOrDefault(ZoneId.systemDefault())).toLocalDate().toString()

/** `end` is exclusive: it is the first day of the next cycle. */
fun cycleFor(today: String, startDay: Int): Cycle {
    val date = LocalDate.parse(today)
    val month = YearMonth.from(date).let { if (date.dayOfMonth >= startDay) it else it.minusMonths(1) }
    val end = month.plusMonths(1).atDay(startDay)
    return Cycle(month.atDay(startDay).toString(), end.toString(), ChronoUnit.DAYS.between(date, end))
}

fun dueDate(cycle: Cycle, dueDay: Int): String {
    val month = YearMonth.from(LocalDate.parse(cycle.start))
    fun within(m: YearMonth) = m.atDay(minOf(dueDay, m.lengthOfMonth())).toString()
    return within(month).takeIf { it >= cycle.start } ?: within(month.plusMonths(1))
}

private fun moneyIn(t: Rec, cardId: String): Long {
    val amount = t.n("amountMinor")
    if (t.s("type") == "transfer") return (if (t.s("toCardId") == cardId) amount else 0) - (if (t.s("cardId") == cardId) amount else 0)
    if (t.s("cardId") != cardId) return 0
    return if (t.s("type") == "income") amount else -amount
}

/** `transactions` must already leave out deleted records. */
fun cardBalance(card: Rec, transactions: List<Rec>): Long {
    val anchor = Instant.parse(card.s("anchorAt"))
    val change = transactions.sumOf { t ->
        val x = moneyIn(t, card.id)
        if (x != 0L && Instant.parse(t.s("occurredAt")) > anchor) x else 0L
    }
    return card.n("anchorBalanceMinor") + if (card.b("isCredit")) -change else change
}

fun summarize(profile: Rec, data: Data, today: String): Summary {
    val cycle = cycleFor(today, profile.n("cycleStartDay").toInt())
    val categories = data.live(Kind.CATEGORIES)
    val cards = data.live(Kind.CARDS)
    val transactions = data.live(Kind.TRANSACTIONS)
    val bills = data.live(Kind.BILLS)
    val inCycle = transactions.filter { it.s("localDate")!! >= cycle.start && it.s("localDate")!! < cycle.end }
    val expenses = inCycle.filter { it.s("type") == "expense" }

    val income = inCycle.filter { it.s("type") == "income" }.sumOf { it.n("amountMinor") }
    val expense = expenses.sumOf { it.n("amountMinor") }
    val net = income - expense
    val budget = categories.sumOf { it.n("limitMinor") }
    val remaining = budget - expense

    val known = categories.map { it.id }.toSet()
    val cardById = cards.associateBy { it.id }
    val balances = cards.associate { it.id to cardBalance(it, transactions) }
    val spent = expenses.groupBy { it.s("categoryId") }.mapValues { (_, list) -> list.sumOf { it.n("amountMinor") } }

    val cash = cards.filter { !it.b("isCredit") }.sumOf { balances.getValue(it.id) }
    val creditOwed = cards.filter { it.b("isCredit") }.sumOf { balances.getValue(it.id) }
    val assets = data.live(Kind.GOALS).sumOf { it.n("currentMinor") } + cash + profile.n("manualAssetsMinor")
    val liabilities = data.live(Kind.DEBTS).sumOf { it.n("balanceMinor") } + creditOwed

    return Summary(
        cycle, income, expense, net, budget, remaining,
        safeToSpendToday = maxOf(0, remaining) / cycle.daysLeft,
        savingsRateBps = if (income > 0 && net > 0) mulDivRound(net, 10_000, income) else 0,
        cashback = expenses.sumOf { mulDivRound(it.n("amountMinor"), cardById[it.s("cardId")]?.n("cashbackBps") ?: 0, 10_000) },
        spentByCategory = categories.associate { it.id to (spent[it.id] ?: 0L) },
        uncategorized = spent.filterKeys { it !in known }.values.sum(),
        unpaidBills = bills.filter { it.s("lastPaidCycle") != cycle.start }.sumOf { it.n("amountMinor") - it.n("reimbursementMinor") },
        billDueDates = bills.associate { it.id to dueDate(cycle, it.n("dueDay").toInt()) },
        cardBalances = balances, assets = assets, liabilities = liabilities, netWorth = assets - liabilities,
    )
}
