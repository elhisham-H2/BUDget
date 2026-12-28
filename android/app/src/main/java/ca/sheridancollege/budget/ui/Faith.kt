package ca.sheridancollege.budget.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.text.format.DateFormat
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat
import ca.sheridancollege.budget.core.*
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.pow
import kotlin.math.roundToInt

private val PERCENT = Field("percent", FieldKind.PERCENT, "impure", 0L, required = true)
val Budget.faiths: List<String> get() = FAITHS.filter { model.own["faith.$it"].isNotEmpty() }

@Composable
fun FaithSettings(b: Budget) = Panel(b.t("faithTitle")) {
    Muted(b.t("faithHint"))
    FAITHS.forEach { f ->
        Check(b.t(f), f in b.faiths) { b.model.own["faith.$f"] = if (it) "1" else "" }
        Muted(b.t("${f}Hint"))
    }
    if ("christian" in b.faiths) Choice(b.t("easterDates"), b.model.own["orthodox"], listOf("" to b.t("western"), "1" to b.t("orthodoxDates")), Modifier.fillMaxWidth()) { b.model.own["orthodox"] = it }
}

/** Asks the phone once for a rough spot. `done` gets null when there isn't one. */
@SuppressLint("MissingPermission") // Only called after the person allows it.
private fun findSpot(context: Context, done: (Location?) -> Unit) {
    runCatching {
        val manager = context.getSystemService(LocationManager::class.java)
        val on = manager.getProviders(true)
        val provider = listOf("fused", "network", "gps").first { it in on }
        LocationManagerCompat.getCurrentLocation(manager, provider, null as android.os.CancellationSignal?, ContextCompat.getMainExecutor(context)) { done(it) }
    }.onFailure { done(null) }
}
/** An area about 1 km wide, kept on this phone. */
private fun Budget.area(): Pair<Double, Double>? = model.own["area"].split(',').mapNotNull { it.toDoubleOrNull() }.takeIf { it.size == 2 }?.let { it[0] to it[1] }

@Composable
private fun AreaButton(b: Budget) {
    val context = LocalContext.current
    var note by remember { mutableStateOf("") }
    fun find() {
        note = "finding"
        findSpot(context) { spot ->
            note = if (spot == null) "noLocation" else ""
            if (spot != null) b.model.own["area"] = String.format(Locale.US, "%.2f,%.2f", spot.latitude, spot.longitude)
        }
    }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { allowed -> if (allowed) find() else note = "noLocation" }
    val again = b.area() != null
    OutlinedButton({
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) find() else ask.launch(Manifest.permission.ACCESS_COARSE_LOCATION)
    }, enabled = note != "finding") { Text(b.t(if (again) "updateArea" else "useArea")) }
    if (note.isNotEmpty() || !again) Muted(b.t(note.ifEmpty { "areaHint" }))
}

@Composable
private fun clock(b: Budget): (Long, Boolean) -> String {
    val context = LocalContext.current
    val hours = if (DateFormat.is24HourFormat(context)) "HH:mm" else "h:mm a"
    val locale = if (b.model.arabic) Locale("ar") else Locale.CANADA
    return { time, weekday -> Instant.ofEpochMilli(time).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern(if (weekday) "EEEE $hours" else hours, locale)) }
}

@Composable
private fun NoteLine(label: String, note: String?, value: String, bold: Boolean = false, end: @Composable () -> Unit = {}) =
    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) { Text(label, fontWeight = if (bold) FontWeight.Bold else null, color = if (bold) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface); if (note != null) Muted(note) }
        end()
        Text(value, fontWeight = FontWeight.SemiBold)
    }

@Composable
private fun Prayers(b: Budget) = Panel(b.t("prayerQibla")) {
    val own = b.model.own
    val show = clock(b)
    val area = b.area()
    if (area != null) {
        val times = prayerTimes(b.today, area.first, area.second, own["prayer.method"], own["prayer.hanafi"].isNotEmpty())
        val soon = times?.indexOfFirst { it > System.currentTimeMillis() }
        times?.forEachIndexed { i, time -> NoteLine(b.t(PRAYERS[i]), if (i == soon) b.t("nextOne") else null, show(time, false), bold = i == soon) }
        val angle = qibla(area.first, area.second)
        NoteLine(b.t("qibla"), b.t("qiblaHint"), "\u2066${angle.roundToInt()}°\u2069") { Icon(icon("compass"), null, Modifier.size(22.dp).rotate(angle.toFloat()), MaterialTheme.colorScheme.primary) }
    }
    AreaButton(b)
    if (area != null) {
        Choice(b.t("calculation"), own["prayer.method"].ifEmpty { METHODS[0].id }, METHODS.map { it.id to it.title }, Modifier.fillMaxWidth()) { own["prayer.method"] = it }
        Check(b.t("hanafi"), own["prayer.hanafi"].isNotEmpty()) { own["prayer.hanafi"] = if (it) "1" else "" }
    }
    Muted(b.t("prayerNote"))
}

@Composable
private fun ZakatPanel(b: Budget) = Panel(b.t("zakat")) {
    var other by rememberSaveable { mutableStateOf("") }
    var debts by rememberSaveable { mutableStateOf("") }
    fun amount(text: String) = maxOf(0, parseMoney(text.ifBlank { "0" }, b.exponent) ?: 0)
    val cash = maxOf(0, b.data.live(Kind.CARDS).filter { !it.b("isCredit") }.sumOf { b.summary.cardBalances[it.id] ?: 0 })
    val savings = b.data.live(Kind.GOALS).sumOf { it.n("currentMinor") }
    val prefs = prefs()
    val gram = remember { readGold(prefs.getString("gold", null))[0]?.gram(b.profile.s("currency")!!) }
    Line(b.t("cashDebit"), b.money(cash)); Line(b.t("savingsGoals"), b.money(savings))
    FieldInput(b, MONEY, other, b.t("otherZakat"), null) { other = it }
    FieldInput(b, MONEY, debts, b.t("debtsNow"), null) { debts = it }
    val z = zakat(cash + savings + amount(other), amount(debts), gram?.let { it * 10.0.pow(b.exponent) })
    if (z == null) Text(b.t("needGold"), color = bad)
    else { Line(b.t("nisab"), b.money(z.nisab)); Line(b.t(if (z.due > 0) "zakatDue" else "belowNisab"), b.money(z.due), good) }
    Muted(b.t("zakatNote"))
}

@Composable
private fun Purify(b: Budget) = Panel(b.t("purify")) {
    var dividends by rememberSaveable { mutableStateOf("") }
    var percent by rememberSaveable { mutableStateOf("") }
    FieldInput(b, MONEY, dividends, b.t("dividends"), null) { dividends = it }
    FieldInput(b, PERCENT, percent, b.t("impure"), null) { percent = it }
    val share = (parseMoney(percent.ifBlank { "0" }, 2) ?: 0).coerceIn(0, 10_000)
    Line(b.t("giveAway"), b.money(mulDivRound(maxOf(0, parseMoney(dividends.ifBlank { "0" }, b.exponent) ?: 0), share, 10_000)), good)
    Muted(b.t("purifyNote"))
}

@Composable
private fun ShabbatPanel(b: Budget) = Panel(b.t("shabbat")) {
    val show = clock(b)
    val times = b.area()?.let { (lat, lon) -> shabbat(b.today, System.currentTimeMillis(), lat, lon) }
    if (times != null) { Line(b.t("candles"), show(times.first, true)); Line(b.t("shabbatEnds"), show(times.second, true)) }
    AreaButton(b)
    if (times != null) Muted(b.t("shabbatNote"))
}

@Composable
private fun Giving(b: Budget, title: String, hint: String, key: String) = Panel(b.t(title), { Quiet("+ ${b.t("add")}", "${b.t("add")} ${b.t("donation")}") { b.edit(Kind.TAX, null, mapOf("kind" to "donation")) } }) {
    val year = b.today.take(4)
    var percent by remember { mutableStateOf(b.model.own[key].toIntOrNull() ?: 10) }
    val income = b.data.live(Kind.TRANSACTIONS).filter { it.s("type") == "income" && it.s("localDate")!!.startsWith(year) }.sumOf { it.n("amountMinor") }
    val gifts = b.data.live(Kind.TAX).filter { it.s("kind") == "donation" && it.s("localDate")!!.startsWith(year) }.sortedByDescending { it.s("localDate") }
    val given = gifts.sumOf { it.n("amountMinor") }
    val goal = mulDivRound(maxOf(0, income), percent.toLong(), 100)
    Line(b.t("givenYear"), b.money(given), good); Line(b.t("myGoal"), b.money(goal))
    if (goal > 0) Bar(minOf(given, goal), goal, b.t("myGoal"), warnOver = false)
    Line(b.t("incomeShare"), "$percent%")
    Slider(percent.toFloat(), { percent = it.roundToInt() }, Modifier.semantics { contentDescription = b.t("incomeShare") }, valueRange = 0f..50f, onValueChangeFinished = { b.model.own[key] = "$percent" })
    gifts.take(8).forEach { g -> ItemRow(g.s("notes") ?: b.t("donation"), b.money(g.n("amountMinor")), { b.edit(Kind.TAX, g) }, b.day(g.s("localDate")!!)) }
    Muted(b.t(hint))
}

private val NEARBY = mapOf("islamic" to ("findMosque" to "mosque"), "jewish" to ("findSynagogue" to "synagogue"), "christian" to ("findChurch" to "church"))

@Composable
fun Faith(b: Budget) {
    val context = LocalContext.current
    var picked by rememberSaveable { mutableStateOf("") }
    val on = b.faiths
    val faith = picked.takeIf { it in on } ?: on.firstOrNull() ?: return Panel(null) { Text(b.t("faithOff")) }
    if (on.size > 1) FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { on.forEach { f -> FilterChip(f == faith, { picked = f }, { Text(b.t(f)) }) } }
    when (faith) {
        "islamic" -> { Prayers(b); ZakatPanel(b) }
        "jewish" -> { ShabbatPanel(b); Giving(b, "maaser", "maaserHint", "giving.jewish") }
        else -> Giving(b, "tithes", "titheHint", "giving.christian")
    }
    val orthodox = b.model.own["orthodox"].isNotEmpty()
    val dates = DateTimeFormatter.ofPattern("d MMM yyyy", if (b.model.arabic) Locale("ar") else Locale.CANADA)
    Panel(b.t("upNext")) { remember(faith, b.today, orthodox) { holidaysFor(faith, b.today, orthodox) }.forEach { h -> NoteLine(b.t(h.name), h.note?.let(b::t), LocalDate.parse(h.date).format(dates)) } }
    if (faith == "islamic") Purify(b)
    Panel(null) {
        Text(b.t("${faith}Saving"))
        OutlinedButton({ b.edit(Kind.GOALS, null, if (faith == "islamic") mapOf("name" to b.t("hajjGoal")) else emptyMap()) }) { Text(b.t("startSaving")) }
        NEARBY.getValue(faith).let { (label, search) -> Quiet("${b.t(label)} ↗", b.t(label)) { context.openMap(search) } }
    }
}
