package ca.sheridancollege.budget.ui

import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.Dp
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import ca.sheridancollege.budget.core.Data
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.PRAYERS
import ca.sheridancollege.budget.core.Place
import ca.sheridancollege.budget.core.Rec
import ca.sheridancollege.budget.core.moments
import ca.sheridancollege.budget.core.moneyInput
import ca.sheridancollege.budget.core.parseMoney
import ca.sheridancollege.budget.core.percentText
import ca.sheridancollege.budget.core.prayerSoon
import ca.sheridancollege.budget.core.prayerTimes
import ca.sheridancollege.budget.core.serviceDue
import ca.sheridancollege.budget.core.ServiceStatus
import java.time.LocalTime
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

/** Buddy talks first, one thing at a time. */
@Composable
private fun Stage(b: Budget, net: Long) {
    val s = b.summary
    val look = LocalLook.current
    var index by rememberSaveable { mutableStateOf(0) }
    var asking by remember { mutableStateOf<Rec?>(null) }
    val own = b.model.own
    val prayer = if ("islamic" in b.faiths) b.area()?.let { (lat, lon) -> prayerSoon(PRAYERS, prayerTimes(b.today, lat, lon, own["prayer.method"], own["prayer.hanafi"].isNotEmpty()), System.currentTimeMillis()) } else null
    val service = b.data.live(Kind.SERVICES).firstOrNull { serviceDue(it, b.data, b.today).status != ServiceStatus.FINE }?.s("name")
    val list = moments(LocalTime.now().hour, b.today, b.data.live(Kind.BILLS), s.billDueDates, s.cycle.start, s.remaining < 0, prayer, service)
    val m = list[index % list.size]
    val next = { index = (index + 1) % list.size }
    val safe = s.safeToSpendToday
    val title: String
    val note: String
    val button: String
    val act: () -> Unit
    val bill = m.bill
    when {
        bill != null -> {
            title = "${bill.s("name")}, ${b.money(bill.n("amountMinor") - bill.n("reimbursementMinor"))}"
            note = if (m.days == 0) b.t("dueToday") else "${b.t("dueIn")} ${m.days} ${b.t(if (m.days == 1) "dayWord" else "daysWord")}"
            button = b.t("iPaidIt"); act = { asking = bill }
        }
        m.place == Place.PRAYER -> { title = "${b.t(m.name)}."; note = if (m.days < 1) b.t("nowWord") else "${b.t("inWord")} ${m.days} ${b.t(if (m.days == 1) "minuteWord" else "minutesWord")}"; button = b.t("showQibla"); act = { b.model.screen = "tool:faith" } }
        m.place == Place.CAR -> { title = "${m.name}."; note = b.t("carSoon"); button = b.t("tool_car"); act = { b.model.screen = "tool:car" } }
        m.place == Place.NIGHT -> { title = b.t("goodNight"); note = b.t("nothingLeft"); button = b.t("sleepWell"); act = next }
        m.place == Place.SLOW -> { title = b.t("slowDown"); note = "${b.t("overBudgetBy")} ${b.money(-s.remaining)}"; button = b.t("seePlan"); act = { b.model.tab = "plan" } }
        else -> { title = if (safe > 0) "${b.money(safe)} ${b.t("spendNow")}" else b.money(net); note = b.t(if (safe > 0) "todayTitle" else "totalNet"); button = b.t("iSpentIt"); act = { b.edit(Kind.TRANSACTIONS) } }
    }
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(44.dp)).background(look.hero)) {
        Column(Modifier.padding(start = 24.dp, end = 24.dp, top = 24.dp).semantics { liveRegion = LiveRegionMode.Polite }) {
            Text(title, Modifier.semantics { heading() }, Color.White, fontSize = 54.sp, lineHeight = 54.sp, letterSpacing = (-2).sp, fontWeight = FontWeight.ExtraBold)
            Text(note, Modifier.padding(top = 8.dp), Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        }
        Scene(m.place, Modifier.fillMaxWidth(.94f).align(Alignment.CenterHorizontally).clickable(enabled = list.size > 1, onClickLabel = b.t("nextThing"), onClick = next).semantics { contentDescription = "Buddy" })
        Column(Modifier.fillMaxWidth().background(look.ground).padding(start = 20.dp, end = 20.dp, bottom = 20.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
            Button(act, Modifier.fillMaxWidth().heightIn(min = 64.dp), colors = ButtonDefaults.buttonColors(Color.White, Color(0xFF0F0D17))) { Text(button, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold) }
            if (list.size > 1) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                list.forEach { Box(Modifier.size(if (it == m) 24.dp else 9.dp, 9.dp).background(Color.White.copy(alpha = if (it == m) 1f else .4f), CircleShape)) }
            }
        }
    }
    asking?.let { bill ->
        AlertDialog(
            { asking = null }, { TextButton({ b.togglePaid(Kind.BILLS, bill); asking = null; index = 0 }) { Text(b.t("markPaid")) } },
            dismissButton = { TextButton({ asking = null }) { Text(b.t("cancel")) } }, title = { Text("${b.t("markPaid")}: ${bill.s("name")}?") },
        )
    }
}

@Composable
fun Home(b: Budget, padding: PaddingValues) = Page(padding) {
    val s = b.summary
    fun total(type: String) = b.data.live(Kind.TRANSACTIONS).filter { it.s("type") == type }.sumOf { it.n("amountMinor") }
    val income = total("income")
    val spent = total("expense")
    Stage(b, income - spent)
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
    Hero(b.t(if (s.remaining < 0) "overBudgetBy" else "leftInPlan"), b.money(abs(s.remaining)), if (s.remaining < 0) Place.SLOW else Place.PLAN, "${b.money(s.expense)} ${b.t("of")} ${b.money(s.budget)}") {
        HeroBar(s.expense, s.budget, b.t("spent"), "", "${s.cycle.daysLeft} ${b.t("daysToGo")}")
    }
    MonthChart(b)
    WeekChart(b)
    WhereChart(b)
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
                Hero(b.t("spentThisBudget"), b.money(b.summary.expense), Place.RECEIPT, "${b.money(b.summary.income)} ${b.t("cameIn")}")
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
    Hero(b.t("ownMoney"), b.money(sum(false)), Place.WALLET) { HeroPair(b.t("cardDebt") to b.money(sum(true)), b.t("cashbackEarned") to b.money(b.summary.cashback)) }
    CardStack(b)
}
private val cardColors = listOf(0xFF4338CA, 0xFF0F766E, 0xFFBE185D, 0xFFB45309, 0xFF1D4ED8, 0xFF6D28D9).map { Color(it) }
/** The cards, one behind the other. Tap one to open it. */
@Composable
private fun CardStack(b: Budget) {
    val cards = b.data.live(Kind.CARDS)
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(b.t("cards"), Modifier.weight(1f).semantics { heading() }, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.ExtraBold)
        Quiet("+ ${b.t("add")}", "${b.t("add")} ${b.t("one_cards")}") { b.edit(Kind.CARDS) }
    }
    if (cards.isEmpty()) Muted(b.t("empty"))
    val layout = b.model.own["cardLayout"].ifEmpty { "stack" }
    if (cards.size > 1) Row(Modifier.fillMaxWidth().clip(CircleShape).background(MaterialTheme.colorScheme.surfaceContainer).padding(4.dp).semantics { contentDescription = b.t("cardLook") }) {
        for (x in listOf("stack", "swipe", "grid", "list")) {
            val on = x == layout
            Box(Modifier.weight(1f).heightIn(min = 48.dp).clip(CircleShape).background(if (on) Color.White else Color.Transparent).selectable(on, role = Role.RadioButton) { b.model.own["cardLayout"] = x }, Alignment.Center) {
                Text(b.t("look_$x"), color = if (on) Color(0xFF0F0D17) else MaterialTheme.colorScheme.onSurface, fontWeight = FontWeight.ExtraBold, maxLines = 1)
            }
        }
    }
    when (layout) {
        "swipe" -> {
            val state = rememberLazyListState()
            LazyRow(state = state, flingBehavior = rememberSnapFlingBehavior(state), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                itemsIndexed(cards, key = { _, c -> c.id }) { i, c -> CardFace(b, c, i, Modifier.fillParentMaxWidth(if (cards.size > 1) .88f else 1f).heightIn(min = 220.dp)) }
            }
        }
        "grid" -> cards.withIndex().chunked(2).forEach { pair ->
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), Arrangement.spacedBy(12.dp)) {
                pair.forEach { (i, c) -> CardFace(b, c, i, Modifier.weight(1f).fillMaxHeight().heightIn(min = 150.dp), tall = true) }
                if (pair.size == 1) Spacer(Modifier.weight(1f))
            }
        }
        "list" -> cards.forEachIndexed { i, c -> CardFace(b, c, i, Modifier.fillMaxWidth().heightIn(min = 72.dp), corner = 24.dp) }
        else -> Column(verticalArrangement = Arrangement.spacedBy((-38).dp)) {
            cards.forEachIndexed { i, c -> CardFace(b, c, i, Modifier.fillMaxWidth().heightIn(min = if (i == cards.lastIndex) 104.dp else 136.dp)) }
        }
    }
}
/** One card. `tall` puts the amount under the name. */
@Composable
private fun CardFace(b: Budget, c: Rec, index: Int, modifier: Modifier, tall: Boolean = false, corner: Dp = 38.dp) {
    val face = modifier.clip(RoundedCornerShape(corner)).background(cardColors[index % cardColors.size]).clickable { b.edit(Kind.CARDS, c) }.padding(horizontal = 22.dp, vertical = if (corner < 30.dp) 14.dp else 22.dp)
    val name: @Composable () -> Unit = {
        Text(c.s("nickname").orEmpty(), color = Color.White, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.ExtraBold, maxLines = if (tall) 2 else 1)
        Text(listOfNotNull(if (c.b("isCredit")) b.t("youOwe") else null, c.s("last4")?.let { "••$it" }).joinToString(" "), color = Color.White, fontWeight = FontWeight.Bold)
    }
    val amount: @Composable () -> Unit = { Text(b.money(b.summary.cardBalances.getValue(c.id)), color = Color.White, fontSize = if (tall) 22.sp else 28.sp, fontWeight = FontWeight.ExtraBold) }
    if (tall) Column(face, Arrangement.SpaceBetween) { Column { name() }; amount() }
    else Row(face, Arrangement.spacedBy(12.dp)) { Column(Modifier.weight(1f)) { name() }; amount() }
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
    Hero(b.t("netWorth"), b.money(s.netWorth), Place.GROW) { HeroPair(b.t("assets") to b.money(s.assets), b.t("liabilities") to b.money(s.liabilities)) }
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
