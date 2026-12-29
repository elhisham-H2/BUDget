package ca.sheridancollege.budget.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import ca.sheridancollege.budget.core.Data
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.Rec
import ca.sheridancollege.budget.core.moneyInput
import ca.sheridancollege.budget.core.parseMoney
import ca.sheridancollege.budget.core.percentText
import kotlin.math.abs

@Composable
private fun Page(padding: PaddingValues, content: @Composable ColumnScope.() -> Unit) = Column(
    Modifier.fillMaxSize().padding(padding).verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, bottom = 96.dp),
    Arrangement.spacedBy(14.dp), content = content,
)
@Composable
fun Section(
    b: Budget, kind: Kind, empty: Boolean, title: String = b.t(kind.key), hint: String = b.t("empty"), footer: @Composable ColumnScope.() -> Unit = {}, content: @Composable ColumnScope.() -> Unit,
) = Panel(title, { Quiet("+ ${b.t("add")}", "${b.t("add")} ${b.t("one_${kind.key}")}") { b.edit(kind) } }) {
    if (empty) Muted(hint) else content()
    footer()
}

private val newest = compareByDescending<Rec> { it.s("localDate") }.thenByDescending { it.s("occurredAt") }

@Composable
private fun TransactionRow(b: Budget, x: Rec) {
    fun card(key: String) = b.data[Kind.CARDS].firstOrNull { it.live && it.id == x.s(key) }?.s("nickname")
    val category = b.data[Kind.CATEGORIES].firstOrNull { it.live && it.id == x.s("categoryId") }
    val type = x.s("type")
    val detail = if (type == "transfer") "${card("cardId") ?: "…"} → ${card("toCardId") ?: "…"}"
    else listOfNotNull(if (type == "expense") category?.s("name") ?: b.t("uncategorized") else b.t("income"), card("cardId")).joinToString(" · ")
    val sign = when (type) { "income" -> "+"; "expense" -> "−"; else -> "" }
    ItemRow(
        x.s("title")!!, b.money(x.n("amountMinor"), sign), { b.edit(Kind.TRANSACTIONS, x) }, detail, b.day(x.s("localDate")!!),
        category?.let { hex(it.s("color")) } ?: if (type == "income") hex("16A34A") else hex("64748B"),
        if (type == "income") MaterialTheme.colorScheme.tertiary else Color.Unspecified,
    )
}
@Composable
private fun PaidChip(b: Budget, kind: Kind, r: Rec) {
    val paid = r.s("lastPaidCycle") == b.summary.cycle.start
    FilterChip(
        paid, { b.togglePaid(kind, r) },
        { Text(if (paid) "✓ ${b.t("paid")}" else b.t("markPaid")) },
        Modifier.semantics { contentDescription = "${b.t(if (paid) "markUnpaid" else "markPaid")}: ${r.s("name")}" },
    )
}
@Composable
private fun BillRow(b: Budget, r: Rec) = ItemRow(
    r.s("name")!!, b.money(r.n("amountMinor") - r.n("reimbursementMinor")), { b.edit(Kind.BILLS, r) }, "${b.t("due")} ${b.day(b.summary.billDueDates.getValue(r.id))}",
    action = { PaidChip(b, Kind.BILLS, r) },
)

@Composable
fun Home(b: Budget, padding: PaddingValues) = Page(padding) {
    val s = b.summary
    fun total(type: String) = b.data.live(Kind.TRANSACTIONS).filter { it.s("type") == type }.sumOf { it.n("amountMinor") }
    val income = total("income")
    val spent = total("expense")
    val safe = s.safeToSpendToday
    Hero(b.t(if (safe > 0) "youCanSpend" else "totalNet"), b.money(if (safe > 0) safe else income - spent), if (safe > 0) b.t("todayLower") else null, big = true) {
        if (s.budget > 0) HeroBar(s.expense, s.budget, b.t("spent"), "${b.money(abs(s.remaining))} ${b.t(if (s.remaining < 0) "over" else "left")}", "${s.cycle.daysLeft} ${b.t("daysToGo")}")
        else Text(b.t("setLimits"), color = Color.White.copy(alpha = .84f))
    }
    Button({ b.edit(Kind.TRANSACTIONS) }, Modifier.fillMaxWidth().heightIn(min = 54.dp)) { Text(b.t("logEntry"), fontWeight = FontWeight.Bold) }
    val unpaid = b.data.live(Kind.BILLS).filter { it.s("lastPaidCycle") != s.cycle.start }.sortedBy { s.billDueDates[it.id] }.take(3)
    Panel(b.t("comingUp"), { Text(b.money(s.unpaidBills)) }) { if (unpaid.isEmpty()) Muted(b.t("allPaid")) else unpaid.forEach { BillRow(b, it) } }
    Panel(b.t("yourMoney")) {
        ItemRow(b.t("totalNet"), b.money(income - spent), { b.model.tab = "wallet" })
        ItemRow(b.t("income"), b.money(income), { b.model.tab = "activity" }, endColor = MaterialTheme.colorScheme.tertiary)
        ItemRow(b.t("expenses"), b.money(spent), { b.model.tab = "activity" })
    }
    ToolTiles(b)
    val recent = b.data.live(Kind.TRANSACTIONS).sortedWith(newest).take(5)
    Panel(b.t("recent"), { Quiet(b.t("seeAll")) { b.model.tab = "activity" } }) { if (recent.isEmpty()) Muted(b.t("empty")) else recent.forEach { TransactionRow(b, it) } }
}

@Composable
fun Plan(b: Budget, padding: PaddingValues) = Page(padding) {
    val s = b.summary
    val categories = b.data.live(Kind.CATEGORIES)
    Hero(b.t(if (s.remaining < 0) "overBudgetBy" else "leftInPlan"), b.money(abs(s.remaining)), "${b.money(s.expense)} ${b.t("of")} ${b.money(s.budget)}") {
        HeroBar(s.expense, s.budget, b.t("spent"), "", "${s.cycle.daysLeft} ${b.t("daysToGo")}")
    }
    Section(b, Kind.CATEGORIES, categories.isEmpty() && s.uncategorized == 0L) {
        categories.forEach { c ->
            val spent = s.spentByCategory[c.id] ?: 0
            val left = c.n("limitMinor") - spent
            ItemRow(
                c.s("name")!!, b.money(abs(left)), { b.edit(Kind.CATEGORIES, c) }, "${b.money(spent)} ${b.t("of")} ${b.money(c.n("limitMinor"))}", b.t(if (left < 0) "over" else "left"),
                hex(c.s("color")), if (left < 0) MaterialTheme.colorScheme.error else Color.Unspecified,
            ) { Bar(spent, c.n("limitMinor"), c.s("name")!!, hex(c.s("color"))) }
        }
        if (s.uncategorized > 0) Muted("${b.t("uncategorized")}: ${b.money(s.uncategorized)}")
    }
    val bills = b.data.live(Kind.BILLS).sortedBy { it.n("dueDay") }
    Section(b, Kind.BILLS, bills.isEmpty()) { bills.forEach { BillRow(b, it) } }
    val sources = b.data.live(Kind.INCOME)
    Section(b, Kind.INCOME, sources.isEmpty()) { sources.forEach { x -> ItemRow(x.s("name")!!, b.money(x.n("amountMinor")), { b.edit(Kind.INCOME, x) }, x.s("notes")) } }
    val debts = b.data.live(Kind.DEBTS)
    Section(b, Kind.DEBTS, debts.isEmpty()) {
        debts.forEach { d ->
            ItemRow(
                d.s("name")!!, b.money(d.n("balanceMinor")), { b.edit(Kind.DEBTS, d) }, "${b.t("payment")} ${b.money(d.n("paymentMinor"))} · ${percentText(d.n("aprBps")).ifEmpty { "0" }}%",
                action = { PaidChip(b, Kind.DEBTS, d) },
            )
        }
    }
}

private fun search(data: Data, query: String, type: String): List<Rec> {
    val names = data[Kind.CATEGORIES].associate { it.id to it.s("name").orEmpty() }
    return data.live(Kind.TRANSACTIONS).filter { x ->
        (type == "all" || x.s("type") == type) && "${x.s("title")} ${x.s("notes").orEmpty()} ${names[x.s("categoryId")].orEmpty()}".contains(query.trim(), ignoreCase = true)
    }.sortedWith(newest)
}
@Composable
fun Activity(b: Budget, padding: PaddingValues) {
    var query by rememberSaveable { mutableStateOf("") }
    var type by rememberSaveable { mutableStateOf("all") }
    val found = remember(b.data, query, type) { search(b.data, query, type) }
    LazyColumn(Modifier.fillMaxSize().padding(padding), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 96.dp)) {
        item {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Hero(b.t("spentThisBudget"), b.money(b.summary.expense), "${b.money(b.summary.income)} ${b.t("cameIn")}")
                OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth(), label = { Text(b.t("search")) }, singleLine = true)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Bottom) {
                    Choice(b.t("type"), type, listOf("all", "expense", "income", "transfer").map { it to b.t(it) }, Modifier.weight(1f)) { type = it }
                    Quiet(b.t("import")) { b.model.screen = "import" }
                }
                if (found.isEmpty()) Muted(b.t(if (b.data.live(Kind.TRANSACTIONS).isEmpty()) "empty" else "noMatch"))
            }
        }
        items(found, key = { it.id }) { TransactionRow(b, it) }
    }
}

@Composable
fun Wallet(b: Budget, padding: PaddingValues) = Page(padding) {
    fun sum(credit: Boolean) = b.data.live(Kind.CARDS).filter { it.b("isCredit") == credit }.sumOf { b.summary.cardBalances.getValue(it.id) }
    Hero(b.t("ownMoney"), b.money(sum(false))) { HeroPair(b.t("cardDebt") to b.money(sum(true)), b.t("cashbackEarned") to b.money(b.summary.cashback)) }
    Cards(b)
}
@Composable
fun Cards(b: Budget) {
    val cards = b.data.live(Kind.CARDS)
    Section(b, Kind.CARDS, cards.isEmpty()) {
        cards.forEach { c ->
            val balance = b.summary.cardBalances.getValue(c.id)
            val credit = c.b("isCredit")
            ItemRow(
                c.s("nickname")!!, b.money(balance), { b.edit(Kind.CARDS, c) }, listOfNotNull(c.s("issuer"), c.s("last4")?.let { "••$it" }).joinToString(" "),
                b.t(if (credit) "owed" else "balance"), hex(if (credit) "DB2777" else "16A34A"),
            ) { if (credit && c.n("limitMinor") > 0) Bar(maxOf(0, balance), c.n("limitMinor"), "${c.s("nickname")}: ${b.t("creditLimit")}") }
        }
    }
    Stats(Triple(b.t("cashbackEarned"), b.money(b.summary.cashback), MaterialTheme.colorScheme.onSurface))
}

@Composable
fun Wealth(b: Budget, padding: PaddingValues) = Page(padding) {
    val s = b.summary
    Hero(b.t("netWorth"), b.money(s.netWorth)) { HeroPair(b.t("assets") to b.money(s.assets), b.t("liabilities") to b.money(s.liabilities)) }
    val goals = b.data.live(Kind.GOALS)
    Section(b, Kind.GOALS, goals.isEmpty()) {
        goals.forEach { g ->
            ItemRow(
                g.s("name")!!, b.money(g.n("currentMinor")), { b.edit(Kind.GOALS, g) }, g.s("deadline")?.let(b::day), "${b.t("of")} ${b.money(g.n("targetMinor"))}", hex(g.s("color")),
            ) { Bar(g.n("currentMinor"), g.n("targetMinor"), g.s("name")!!, hex(g.s("color")), warnOver = false) }
        }
    }
    GoldPanel(b)
    val saved = b.profile.n("manualAssetsMinor")
    var text by rememberSaveable(saved) { mutableStateOf(moneyInput(saved, b.exponent)) }
    val amount = parseMoney(text.ifBlank { "0" }, b.exponent)?.takeIf { it >= 0 }
    Panel(b.t("manualAssets")) {
        Muted(b.t("manualAssetsHint"))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(
                text, { text = it }, Modifier.weight(1f).semantics { contentDescription = b.t("manualAssets") }, singleLine = true, isError = amount == null,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
            )
            Button({ b.store.updateProfile(mapOf("manualAssetsMinor" to amount)) }, enabled = amount != null && amount != saved) { Text(b.t("save")) }
        }
    }
}
