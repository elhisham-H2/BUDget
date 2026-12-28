package ca.sheridancollege.budget.ui

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import ca.sheridancollege.budget.core.*
import ca.sheridancollege.budget.store.NewRecord
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.Locale
import java.util.UUID
import kotlin.math.abs
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.roundToLong

/** The same names, icons & order as every other BUDget app. See section 5A of shared/SPEC.md. */
private val TOOLS = listOf(
    "places" to "0F766E", "receipts" to "A16207", "work" to "CA8A04", "car" to "3B82F6", "payday" to "14B8A6", "afford" to "0D9488", "recap" to "A855F7", "dates" to "2563EB", "trials" to "EA580C", "faith" to "9333EA", "friends" to "0891B2",
)
internal val MONEY = Field("amount", FieldKind.MONEY, "amount", null, required = true)
private val KM = Field("km", FieldKind.KM, "km", null, required = true)
private val DATE = Field("date", FieldKind.DATE, "date", "", required = true)

internal val good: Color @Composable get() = MaterialTheme.colorScheme.tertiary
internal val bad: Color @Composable get() = MaterialTheme.colorScheme.error
@Composable internal fun prefs() = LocalContext.current.getSharedPreferences("budget-tools", Context.MODE_PRIVATE)

@Composable
fun ToolTiles(b: Budget) {
    Text(b.t("tools").uppercase(), Modifier.semantics { heading() }, MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.Bold)
    Row(Modifier.horizontalScroll(rememberScrollState()).height(IntrinsicSize.Max), Arrangement.spacedBy(10.dp)) {
        TOOLS.filter { (id) -> id != "faith" || b.faiths.isNotEmpty() }.forEach { (id, color) ->
            Surface({ b.model.screen = "tool:$id" }, Modifier.width(156.dp).fillMaxHeight(), shape = RoundedCornerShape(18.dp), color = MaterialTheme.colorScheme.surfaceContainer, border = LocalLook.current.edge) {
                Column(Modifier.padding(14.dp), Arrangement.spacedBy(4.dp)) {
                    Box(Modifier.padding(bottom = 4.dp).size(38.dp).background(hex(color).copy(alpha = .18f), RoundedCornerShape(10.dp)), Alignment.Center) { Icon(icon("tool_$id"), null, tint = hex(color)) }
                    Text(b.t("tool_$id"), fontWeight = FontWeight.Bold)
                    Muted(b.t("tool_${id}_sub"))
                }
            }
        }
    }
}

@Composable
fun ToolPage(b: Budget, id: String) = Sheet(b.t("tool_$id"), b.t("close"), { b.model.screen = null }, mark = "‹") {
    when (id) {
        "places" -> Places(b)
        "faith" -> Faith(b)
        "receipts" -> Receipts(b)
        "work" -> Work(b)
        "car" -> MyCar(b)
        "payday" -> Payday(b)
        "afford" -> Afford(b)
        "recap" -> Week(b)
        "dates" -> SaveForDate(b)
        "trials" -> Trials(b)
        "friends" -> Friends(b)
    }
}

@Composable
internal fun Line(label: String, value: String, color: Color = Color.Unspecified) = Row(Modifier.fillMaxWidth().heightIn(min = 38.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
    Text(label, Modifier.weight(1f)); Text(value, color = color, fontWeight = FontWeight.SemiBold)
}
@Composable internal fun BigText(text: String, color: Color = Color.Unspecified) = Text(text, color = color, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)

private fun number(value: Double, digits: Int = 0) = "\u2066${String.format(Locale.CANADA, "%,.${digits}f", value)}\u2069"
private fun km(metres: Long, digits: Int = 0) = number(metres / 1000.0, digits)
/** Gas costs cents a km, so two decimals can hide a real difference. */
private fun Budget.small(minor: Double) = "\u2066${formatMoney((minor * 10.0.pow(3 - exponent)).roundToLong(), profile.s("currency")!!, 3)}\u2069"
private fun Budget.addMoney(title: String, amount: Long, type: String, date: String) = store.create(Kind.TRANSACTIONS, listOf(NewRecord(UUID.randomUUID().toString(), mapOf(
    "title" to title.take(120), "amountMinor" to amount, "type" to type, "localDate" to date, "occurredAt" to occurredAt(date, today), "categoryId" to null, "cardId" to null,
    "toCardId" to null, "paymentMethod" to "debit", "source" to "manual", "importRef" to null, "notes" to null,
))))

/** Tax costs that come from a receipt or fill-up share its ID. */
fun Budget.saveTaxCost(id: String, kind: String?, date: String, amount: Long, notes: String?) {
    val cost = data[Kind.TAX].firstOrNull { it.id == id }
    if (kind == null) { if (cost?.live == true) store.setDeleted(Kind.TAX, id, true); return }
    val same = mapOf("kind" to kind, "localDate" to date, "amountMinor" to amount)
    if (cost == null) return store.create(Kind.TAX, listOf(NewRecord(id, same + mapOf("workBps" to 10_000L, "paidBackMinor" to 0L, "isOfficial" to false, "notes" to notes))))
    if (!cost.live) store.setDeleted(Kind.TAX, id, false)
    store.update(Kind.TAX, id, same + ("paidBackMinor" to minOf(cost.n("paidBackMinor"), amount)))
}
/** "Also add it to my budget" for a new fill-up, pay or tax cost. */
fun Budget.alsoAdd(kind: Kind, v: Values) {
    val pay = kind == Kind.PAY
    val amount = if (pay) (v["earnedMinor"] as Long) - (v["takenOffMinor"] as Long) else (v["totalMinor"] ?: v["amountMinor"]) as Long
    if (amount <= 0) return
    val title = if (pay) data[Kind.JOBS].firstOrNull { it.id == v["jobId"] }?.s("name") ?: t("pay") else t(if (kind == Kind.FILLS) "gas" else v["kind"] as String)
    addMoney(title, amount, if (pay) "income" else "expense", v["localDate"] as String)
}

@Composable
private fun Afford(b: Budget) {
    var text by rememberSaveable { mutableStateOf("") }
    var category by rememberSaveable { mutableStateOf("") }
    val categories = b.data.live(Kind.CATEGORIES)
    val picked = categories.firstOrNull { it.id == category }
    val price = parseMoney(text, b.exponent)
    Panel(null) {
        FieldInput(b, MONEY, text, b.t("price"), null) { text = it }
        Choice(b.t("category"), category, listOf("" to b.t("anyCategory")) + categories.map { it.id to it.s("name")!! }, Modifier.fillMaxWidth()) { category = it }
        if (b.summary.budget <= 0) Muted(b.t("setLimits"))
        else if (price != null && price > 0) {
            val (verdict, after) = afford(price, b.summary, picked?.let { it.n("limitMinor") - (b.summary.spentByCategory[it.id] ?: 0) })
            BigText(b.t("afford_${verdict.name.lowercase()}"), when (verdict) { Verdict.YES -> good; Verdict.NO -> bad; else -> Color.Unspecified })
            Line(b.t("safeAfter"), b.money(after))
        }
    }
}

@Composable
private fun Week(b: Budget) = Panel(null) {
    val r = recap(b.data[Kind.TRANSACTIONS], b.today)
    val change = r.spent - r.before
    Line(b.t("spent"), b.money(r.spent)); Line(b.t("income"), b.money(r.earned), good)
    if (r.before > 0) Line(b.t(if (change > 0) "moreThanBefore" else "lessThanBefore"), b.money(abs(change)), if (change > 0) bad else good)
    if (r.topCategory != null) Line("${b.t("mostOn")} ${b.data[Kind.CATEGORIES].firstOrNull { it.id == r.topCategory }?.s("name") ?: b.t("uncategorized")}", b.money(r.topAmount))
    r.biggest?.let { Line("${b.t("biggest")}: ${it.s("title")}", b.money(it.n("amountMinor"))) }
}

@Composable
private fun Payday(b: Budget) {
    val prefs = prefs()
    var text by rememberSaveable { mutableStateOf("") }
    var next by rememberSaveable { mutableStateOf(addDays(b.today, 14)) }
    var percent by rememberSaveable { mutableStateOf(prefs.getInt("paydaySavings", 20)) }
    val pay = parseMoney(text, b.exponent)
    val bills = if (next > b.today) billsBefore(b.data[Kind.BILLS], b.today, next, b.profile.n("cycleStartDay").toInt()) else emptyList()
    Panel(null) {
        FieldInput(b, MONEY, text, b.t("whatCameIn"), null) { text = it }
        FieldInput(b, DATE, next, b.t("nextPayday"), null) { next = it }
        Line(b.t("savePercent"), "$percent%")
        Slider(percent.toFloat(), { percent = (it / 5).roundToInt() * 5 }, Modifier.semantics { contentDescription = b.t("savePercent") }, valueRange = 0f..100f, steps = 19, onValueChangeFinished = { prefs.edit().putInt("paydaySavings", percent).apply() })
        if (pay != null && pay > 0) {
            val split = splitPay(pay, bills.sumOf { it.n("amountMinor") - it.n("reimbursementMinor") }, percent.toLong())
            Line("${b.t("bills")} (${bills.size})", b.money(split.bills)); Line(b.t("savings"), b.money(split.savings), good); Line(b.t("toSpend"), b.money(split.spending))
            if (split.short > 0) Line(b.t("shortBy"), b.money(split.short), bad)
            Button({ b.addMoney(b.t("pay"), pay, "income", b.today); text = ""; b.model.notice = ca.sheridancollege.budget.Notice(b.t("payAdded")) }) { Text(b.t("addPay")) }
        }
    }
}

@Composable
private fun SaveForDate(b: Budget) {
    val goals = b.data.live(Kind.GOALS).filter { it.s("deadline") != null }.sortedBy { it.s("deadline") }
    Section(b, Kind.GOALS, goals.isEmpty(), b.t("saveForDate")) {
        goals.forEach { g ->
            val saved = g.n("currentMinor"); val target = g.n("targetMinor"); val by = g.s("deadline")!!
            val open = saved < target && by >= b.today
            ItemRow(
                g.s("name")!!, if (saved >= target) b.t("ready") else if (by < b.today) b.t("datePassed") else b.money(perWeek(target, saved, by, b.today)),
                { b.edit(Kind.GOALS, g) }, b.day(by), if (open) b.t("aWeek") else null, hex(g.s("color")),
            ) { Bar(minOf(saved, target), target, g.s("name")!!, hex(g.s("color")), warnOver = false) }
        }
    }
}

@Composable
private fun Trials(b: Budget) {
    val trials = b.data.live(Kind.TRIALS).sortedBy { it.s("endsOn") }
    Section(b, Kind.TRIALS, trials.isEmpty()) {
        trials.forEach { x ->
            val left = daysBetween(b.today, x.s("endsOn")!!)
            ItemRow(x.s("name")!!, b.money(x.n("priceMinor")), { b.edit(Kind.TRIALS, x) }, b.day(x.s("endsOn")!!), if (left < 0) b.t("ended") else if (left == 0L) b.t("endsToday") else "$left ${b.t("days")}", endColor = if (left in 0..2) bad else Color.Unspecified)
        }
    }
}

@Composable
private fun Receipts(b: Budget) {
    val list = b.data.live(Kind.RECEIPTS).sortedByDescending { it.s("localDate") }
    Section(b, Kind.RECEIPTS, list.isEmpty()) {
        list.forEach { x ->
            val note = listOf("returnBy", "warrantyUntil").firstOrNull { (x.s(it) ?: "") >= b.today }?.let { "${b.t(it)} ${b.day(x.s(it)!!)}" }
            ItemRow(x.s("store")!!, b.money(x.n("amountMinor")), { b.edit(Kind.RECEIPTS, x) }, listOfNotNull(x.s("item"), b.day(x.s("localDate")!!), note).joinToString(" · "))
        }
    }
}

@Composable
private fun Work(b: Budget) {
    val prefs = prefs()
    var year by rememberSaveable { mutableStateOf(b.today.take(4)) }
    val key = "km.${b.store.uid}.$year"
    var total by rememberSaveable(key) { mutableStateOf(prefs.getString(key, "")!!) }
    val y = workYear(b.data, year, parseMoney(total, 3) ?: 0)
    val pay = b.data.live(Kind.PAY); val costs = b.data.live(Kind.TAX); val jobs = b.data.live(Kind.JOBS)
    fun inYear(list: List<Rec>) = list.filter { it.s("localDate")!!.startsWith(year) }.sortedByDescending { it.s("localDate") }
    val years = (listOf(b.today) + (pay + costs).map { it.s("localDate")!! }).map { it.take(4) }.distinct().sortedDescending()
    Choice(b.t("year"), year, years.map { it to it }, Modifier.fillMaxWidth()) { year = it }
    Panel(b.t("yearSoFar")) {
        fun tone(n: Long, yes: Color, no: Color) = if (n < 0) no else yes
        Line(b.t("jobPay"), b.money(y.jobPay)); Line(b.t("takenOff"), b.money(y.takenOff)); Line(b.t("gigPay"), b.money(y.gigPay))
        Line(b.t("gigProfit"), b.money(y.gigProfit), tone(y.gigProfit, good, bad))
        y.perHour?.let { Line(b.t("perHour"), b.money(it), tone(it, good, bad)) }
        FieldInput(b, KM, total, "${b.t("totalKm")} $year", null) { total = it; prefs.edit().putString(key, it).apply() }
        Muted(b.t("totalKmHint"))
        Line(b.t("carClaim") + (y.carShare?.let { " (${(it * 100).roundToInt()}%)" } ?: ""), b.money(y.carClaim)); Line(b.t("workCosts"), b.money(y.workCosts))
        Line(b.t("healthCosts"), b.money(y.health)); Line(b.t("tuition"), b.money(y.tuition)); Line(b.t("studentLoanInterest"), b.money(y.loanInterest)); Line(b.t("donations"), b.money(y.donations))
        Muted(b.t("taxNote"))
    }
    Section(b, Kind.JOBS, jobs.isEmpty()) {
        jobs.forEach { j -> val rate = j.n("hourlyRateMinor"); ItemRow(j.s("name")!!, if (rate > 0) b.money(rate) else "", { b.edit(Kind.JOBS, j) }, b.t(if (j.b("isSelfEmployed")) "selfEmployed" else "employee"), if (rate > 0) b.t("anHour") else null) }
    }
    if (jobs.isNotEmpty()) inYear(pay).let { list ->
        Section(b, Kind.PAY, list.isEmpty()) {
            list.forEach { p ->
                val sub = listOfNotNull(b.day(p.s("localDate")!!), p.n("minutes").takeIf { it > 0 }?.let { "${number(it / 60.0, 2)} ${b.t("hoursShort")}" }, p.n("metres").takeIf { it > 0 }?.let { "${km(it, 1)} km" })
                ItemRow(b.data[Kind.JOBS].firstOrNull { it.id == p.s("jobId") }?.s("name") ?: "…", b.money(p.n("earnedMinor")), { b.edit(Kind.PAY, p) }, sub.joinToString(" · "))
            }
        }
    }
    inYear(costs).let { list ->
        Section(b, Kind.TAX, list.isEmpty()) { list.forEach { c -> ItemRow(b.t(c.s("kind")!!), b.money(c.n("amountMinor")), { b.edit(Kind.TAX, c) }, listOfNotNull(b.day(c.s("localDate")!!), c.s("notes")).joinToString(" · ")) } }
    }
}

@Composable
private fun MyCar(b: Budget) {
    var doing by remember { mutableStateOf<Rec?>(null) }
    val year = b.today.take(4)
    val costs = b.data.live(Kind.TAX).filter { taxGroup(it.s("kind")) == "car" && it.s("localDate")!!.startsWith(year) }
    val all = costs.sumOf { it.n("amountMinor") }
    val driven = drivenIn(b.data, year)
    Panel(year) {
        Line(b.t("gas"), b.money(costs.filter { it.s("kind") == "gas" }.sumOf { it.n("amountMinor") })); Line(b.t("everything"), b.money(all))
        val use = fuelUse(b.data[Kind.FILLS])
        if (use == null) Muted(b.t("twoTanks")) else { Line(b.t("fuelUse"), "${number(use.per100, 1)} L/100 km"); Line(b.t("gasPerKm"), b.small(use.costPerKm)) }
        if (driven > 0) { Line(b.t("drivenYear"), "${km(driven)} km"); if (all > 0) Line(b.t("allPerKm"), b.small(all.toDouble() / driven * 1000)) }
    }
    val fills = b.data.live(Kind.FILLS).sortedWith(compareByDescending<Rec> { it.s("localDate") }.thenByDescending { it.n("odometerMetres") })
    Section(b, Kind.FILLS, fills.isEmpty(), b.t("gas"), b.t("gasHint")) {
        fills.forEach { f -> ItemRow(b.day(f.s("localDate")!!), b.money(f.n("totalMinor")), { b.edit(Kind.FILLS, f) }, "${number(f.n("millilitres") / 1000.0, 1)} L · ${km(f.n("odometerMetres"))} km", "${b.small(f.n("totalMinor").toDouble() / f.n("millilitres") * 1000)}/L") }
    }
    val services = b.data.live(Kind.SERVICES).map { it to serviceDue(it, b.data, b.today) }.sortedWith(compareBy({ it.second.status }, { it.second.date ?: "9" }))
    Section(b, Kind.SERVICES, services.isEmpty(), b.t("services"), b.t("servicesHint"), footer = {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            SERVICE_IDEAS.filter { idea -> services.none { it.first.s("name") == b.t(idea.first) } }.forEach { (name, months, metres) ->
                AssistChip({ b.edit(Kind.SERVICES, null, mapOf("name" to b.t(name), "everyMonths" to months, "everyMetres" to metres, "lastOdometerMetres" to odometer(b.data))) }, { Text("+ ${b.t(name)}") })
            }
        }
        monthlySetAside(b.data).let { if (it > 0) Line(b.t("asideMonth"), b.money(it), good) }
        Muted(b.t("manualNote"))
    }) {
        services.forEach { (s, due) ->
            val left = due.metresLeft?.let { "${km(abs(it))} km ${b.t(if (it < 0) "over" else "left")}" }
            ItemRow(
                s.s("name")!!, b.t(due.status.name.lowercase()), { b.edit(Kind.SERVICES, s) }, listOfNotNull(due.date?.let { "${b.t("due")} ${b.day(it)}" }, left).joinToString(" · "),
                endColor = when (due.status) { ServiceStatus.OVERDUE -> bad; ServiceStatus.SOON -> hex("D97706"); else -> good },
                action = { Quiet(b.t("done"), "${b.t("done")}: ${s.s("name")}") { doing = s } },
            )
        }
    }
    doing?.let { ServiceDone(b, it) { doing = null } }
}

/** Logs what was paid & starts the count again. */
@Composable
private fun ServiceDone(b: Budget, s: Rec, close: () -> Unit) {
    var date by remember { mutableStateOf(b.today) }
    var reading by remember { mutableStateOf(odometer(b.data)?.let { moneyInput(it, 3).trimEnd('0').trimEnd('.') }.orEmpty()) }
    var paid by remember { mutableStateOf(s.n("costMinor").let { if (it > 0) moneyInput(it, b.exponent) else "" }) }
    var adds by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    fun save() {
        val metres = if (reading.isBlank()) null else parseMoney(reading, 3)?.takeIf { it > 0 }
        val amount = parseMoney(paid.ifBlank { "0" }, b.exponent)
        error = when {
            amount == null || amount < 0 -> "badMoney"
            metres == null && (reading.isNotBlank() || s.n("everyMetres") > 0) -> "badNumber"
            metres != null && !readingFits(metres, date, b.data, s.id) -> "badReading"
            else -> null
        }
        if (error != null) return
        b.store.update(Kind.SERVICES, s.id, mapOf("lastDate" to date, "lastOdometerMetres" to metres) + if (amount!! > 0) mapOf("costMinor" to amount) else emptyMap())
        if (amount > 0) {
            val name = s.s("name")!!
            b.saveTaxCost(UUID.randomUUID().toString(), if (name == "Insurance renewal" || name == b.t("Insurance renewal")) "carInsurance" else "maintenance", date, amount, name)
            if (adds) b.addMoney(name, amount, "expense", date)
        }
        close()
    }
    AlertDialog(close, { Button(::save) { Text(b.t("save")) } }, dismissButton = { TextButton(close) { Text(b.t("cancel")) } }, title = { Text(s.s("name")!!) }, text = {
        Column(Modifier.verticalScroll(rememberScrollState()), Arrangement.spacedBy(8.dp)) {
            FieldInput(b, DATE, date, b.t("date"), null) { date = it }
            FieldInput(b, KM, reading, b.t("dashboardKm"), null) { reading = it }
            FieldInput(b, MONEY, paid, b.t("totalPaid"), null) { paid = it }
            Check(b.t("alsoAdd"), adds) { adds = it }
            error?.let { Text(b.t(it), color = bad) }
        }
    })
}

@Composable
fun GoldPanel(b: Budget) {
    val prefs = prefs()
    val own = b.profile.s("currency")!!
    var prices by remember { mutableStateOf(readGold(prefs.getString("gold", null))) }
    var code by rememberSaveable { mutableStateOf(own) }
    var text by rememberSaveable { mutableStateOf("") }
    var karat by rememberSaveable { mutableStateOf(24) }
    LaunchedEffect(b.today) {
        prices = withContext(Dispatchers.IO) { goldPrices(prices, b.today) }
        if (prices[0] != null) prefs.edit().putString("gold", writeGold(prices)).apply()
    }
    val price = prices[0]?.gram(code)
    val amount = parseMoney(text, 2)?.takeIf { it > 0 }
    Panel(b.t("gold")) {
        BigText(price?.let { "\u2066${formatMoney((it * 100).roundToLong(), code, 2)}\u2069" } ?: "—"); Muted(b.t("pureGram"))
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            listOf("days30" to prices[1], "year1" to prices[2]).forEach { (label, old) ->
                val was = old?.gram(code)
                if (was != null && price != null) ((price / was - 1) * 100).let { p -> Text("${if (p < 0) "↘" else "↗"} ${b.t(label)} \u2066${if (p > 0) "+" else ""}${String.format(Locale.CANADA, "%.1f", p)}%\u2069", color = if (p < 0) bad else good, fontWeight = FontWeight.SemiBold) }
            }
        }
        Muted(prices[0]?.let { "${b.t("marketFrom")} ${it.date}" } ?: b.t("goldOffline"))
        Choice(b.t("currency"), code, (listOf(own) + GOLD_CODES).distinct().map { it to it }, Modifier.fillMaxWidth()) { code = it }
        if (price != null) {
            Text(b.t("wouldBuy"), Modifier.padding(top = 10.dp), fontWeight = FontWeight.Bold)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { listOf(50, 100, 500, 1000).forEach { n -> AssistChip({ text = "$n" }, { Text("$n") }) } }
            FieldInput(b, MONEY, text, "${b.t("amount")} ($code)", null) { text = it }
            Choice(b.t("purity"), "$karat", KARATS.map { "$it" to "${it}K" }, Modifier.fillMaxWidth()) { karat = it.toInt() }
            if (amount != null) {
                BigText("\u2066≈ ${String.format(Locale.CANADA, "%.2f", amount / 100.0 / (price * karat / 24))} g\u2069")
                if (code == own && b.summary.budget > 0) (amount * 10.0.pow(b.exponent - 2) <= b.summary.remaining).let { fits -> Text(b.t(if (fits) "fitsBudget" else "overBudget"), color = if (fits) good else bad) }
                Muted(b.t("shopsCharge"))
            }
        }
    }
}
