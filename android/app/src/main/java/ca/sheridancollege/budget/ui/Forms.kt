package ca.sheridancollege.budget.ui

import android.app.DatePickerDialog
import android.app.TimePickerDialog
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import ca.sheridancollege.budget.Editing
import ca.sheridancollege.budget.MainActivity
import ca.sheridancollege.budget.Notice
import ca.sheridancollege.budget.core.COLORS
import ca.sheridancollege.budget.core.EMOJIS
import ca.sheridancollege.budget.core.FIELDS
import ca.sheridancollege.budget.core.Field
import ca.sheridancollege.budget.core.FieldKind
import ca.sheridancollege.budget.core.FoundRow
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.Mapping
import ca.sheridancollege.budget.core.guessMapping
import ca.sheridancollege.budget.core.identify
import ca.sheridancollege.budget.core.occurredAt
import ca.sheridancollege.budget.core.parseCsv
import ca.sheridancollege.budget.core.readForm
import ca.sheridancollege.budget.core.readingFits
import ca.sheridancollege.budget.core.readRows
import ca.sheridancollege.budget.core.startsAt
import ca.sheridancollege.budget.store.NewRecord
import ca.sheridancollege.budget.store.Store
import ca.sheridancollege.budget.store.errorKey
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.LocalTime
import java.util.UUID
import kotlin.math.abs

/** A full screen with a title and a close button. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Sheet(title: String, close: String, onClose: () -> Unit, action: @Composable () -> Unit = {}, mark: String = "✕", content: @Composable ColumnScope.() -> Unit) {
    BackHandler(onBack = onClose)
    Scaffold(containerColor = Color.Transparent, topBar = {
        TopAppBar({ Text(title) }, navigationIcon = { Quiet(mark, close, onClose) }, actions = { action() }, colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent))
    }) { padding ->
        Column(Modifier.fillMaxSize().padding(padding).imePadding().verticalScroll(rememberScrollState()).padding(16.dp), Arrangement.spacedBy(14.dp), content = content)
    }
}
@Composable
fun Check(label: String, value: Boolean, onChange: (Boolean) -> Unit) =
    Row(Modifier.fillMaxWidth().toggleable(value, role = Role.Checkbox, onValueChange = onChange).heightIn(min = 48.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Checkbox(value, null); Text(label)
    }

@Composable
fun RecordForm(b: Budget, editing: Editing) {
    val (kind, record) = editing.kind to editing.record
    val draft = editing.draft
    val close = { b.model.editing = null }
    val canAdd = record == null && kind in listOf(Kind.FILLS, Kind.PAY, Kind.TAX)
    fun save() {
        val r = readForm(kind, draft, record, b.exponent, b.today, b.balance(record))
        val all = record?.v.orEmpty() + r.values
        editing.errors.clear()
        val reading = if (kind == Kind.FILLS) "odometerMetres" else "lastOdometerMetres"
        if (r.errors.isEmpty() && kind in listOf(Kind.FILLS, Kind.SERVICES)) (all[reading] as Number?)?.toLong()?.let {
            if (it > 0 && !readingFits(it, (all["localDate"] ?: all["lastDate"]) as String, b.data, record?.id)) { editing.errors[reading] = "badReading"; return }
        }
        editing.errors.putAll(r.errors)
        if (r.errors.isNotEmpty()) return
        val id = record?.id ?: UUID.randomUUID().toString()
        fun amount(key: String) = (all[key] as Number).toLong()
        if (kind == Kind.RECEIPTS) b.saveTaxCost(id, all["taxKind"] as String?, all["localDate"] as String, amount("amountMinor"), all["store"] as String?)
        if (kind == Kind.FILLS) b.saveTaxCost(id, "gas", all["localDate"] as String, amount("totalMinor"), null)
        if (canAdd && draft["alsoAdd"] != "false") b.alsoAdd(kind, r.values)
        if (record == null) b.store.create(kind, listOf(NewRecord(id, r.values)))
        else if (r.values.isNotEmpty()) b.store.update(kind, record.id, r.values)
        close()
    }
    Sheet("${b.t(if (record == null) "add" else "edit")} ${b.t("one_${kind.key}")}", b.t("close"), close, { Button(::save, Modifier.padding(end = 8.dp)) { Text(b.t("save")) } }) {
        for (f in FIELDS.getValue(kind)) if (f.kind != FieldKind.SPOT && f.show(draft)) {
            FieldInput(b, f, draft[f.key].orEmpty(), if (f.key == "cardId" && draft["type"] == "transfer") b.t("fromCard") else b.t(f.label), editing.errors[f.key]?.let(b::t)) {
                draft[f.key] = it
                editing.errors.remove(f.key)
                if (f.kind == FieldKind.PLACE) { draft["latE2"] = ""; draft["lonE2"] = "" }
            }
            if (f.kind == FieldKind.PLACE) {
                PlaceSearch(b, draft[f.key].orEmpty()) { lat, lon -> draft["latE2"] = "$lat"; draft["lonE2"] = "$lon" }
                WeatherLine(b, draft["latE2"]?.toLongOrNull(), draft["lonE2"]?.toLongOrNull(), startsAt(draft["localDate"].orEmpty(), draft["localTime"].orEmpty())) { draft["localTime"] = it }
            }
        }
        if (canAdd) Check(b.t("alsoAdd"), draft["alsoAdd"] != "false") { draft["alsoAdd"] = it.toString() }
        if (record != null) TextButton({ b.remove(kind, record.id); close() }) { Text(b.t("delete"), color = MaterialTheme.colorScheme.error) }
    }
}

@Composable
fun FieldInput(b: Budget, f: Field, value: String, label: String, error: String?, onChange: (String) -> Unit) {
    val wide = Modifier.fillMaxWidth()
    when (f.kind) {
        FieldKind.BOOL -> Check(label, value == "true") { onChange(it.toString()) }
        FieldKind.SELECT -> Choice(label, value, f.options.map { it to b.t(if (it == "card") "byCard" else it.ifEmpty { "none" }) }, wide, error, onChange)
        FieldKind.CATEGORY -> Choice(label, value, listOf("" to b.t("uncategorized")) + b.data.live(Kind.CATEGORIES).map { it.id to it.s("name")!! }, wide, error, onChange)
        FieldKind.JOB -> Choice(label, value, b.data.live(Kind.JOBS).map { it.id to it.s("name")!! }, wide, error, onChange)
        FieldKind.CARD -> Choice(label, value, cardOptions(b), wide, error, onChange)
        FieldKind.COLOR -> Column {
            Muted(label)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                COLORS.forEachIndexed { i, c ->
                    Box(Modifier.size(48.dp).selectable(c == value, role = Role.RadioButton) { onChange(c) }.semantics { contentDescription = "$label ${i + 1}" }, Alignment.Center) {
                        Box(Modifier.size(34.dp).background(hex(c), CircleShape).border(3.dp, if (c == value) MaterialTheme.colorScheme.onSurface else hex(c), CircleShape))
                    }
                }
            }
        }
        FieldKind.EMOJI -> Column {
            Muted(label)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                EMOJIS.forEach { e ->
                    Box(Modifier.size(48.dp).border(2.dp, if (e == value) MaterialTheme.colorScheme.primary else Color.Transparent, CircleShape).selectable(e == value, role = Role.RadioButton) { onChange(e) }, Alignment.Center) {
                        Text(e, style = MaterialTheme.typography.titleLarge)
                    }
                }
            }
        }
        FieldKind.TIME -> Column {
            val context = LocalContext.current
            Muted(label)
            OutlinedButton({
                val at = LocalTime.parse(value.ifEmpty { "19:00" })
                TimePickerDialog(context, { _, h, m -> onChange(LocalTime.of(h, m).toString()) }, at.hour, at.minute, android.text.format.DateFormat.is24HourFormat(context)).show()
            }, wide.heightIn(min = 52.dp).semantics { contentDescription = "$label: $value" }, shape = RoundedCornerShape(10.dp)) { Text(value) }
        }
        FieldKind.DATE -> Column {
            val context = LocalContext.current
            Muted(label + if (f.required) "" else " (${b.t("optional")})")
            Row(verticalAlignment = Alignment.CenterVertically) {
                OutlinedButton({
                    val d = LocalDate.parse(value.ifEmpty { b.today })
                    DatePickerDialog(context, { _, y, m, day -> onChange(LocalDate.of(y, m + 1, day).toString()) }, d.year, d.monthValue - 1, d.dayOfMonth).show()
                }, Modifier.weight(1f).heightIn(min = 52.dp).semantics { contentDescription = "$label: $value" }, shape = RoundedCornerShape(10.dp)) { Text(value.ifEmpty { b.t("none") }) }
                if (!f.required && value.isNotEmpty()) Quiet("✕", "${b.t("delete")}: $label") { onChange("") }
            }
            if (error != null) Text(error, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall)
        }
        else -> {
            val note = error ?: f.hint?.let(b::t)
            val limit = if (f.kind == FieldKind.LAST4) 4 else if (f.kind in listOf(FieldKind.TEXT, FieldKind.LONG, FieldKind.PLACE)) f.max.toInt() else 30
            OutlinedTextField(
                value, { onChange(it.take(limit)) }, wide, isError = error != null, supportingText = note?.let { { Text(it) } },
                label = { Text(label + if (!f.required && f.kind != FieldKind.TEXT) " (${b.t("optional")})" else "") },
                singleLine = f.kind != FieldKind.LONG,
                keyboardOptions = KeyboardOptions(keyboardType = when (f.kind) {
                    FieldKind.MONEY -> if (f.min < 0) KeyboardType.Text else KeyboardType.Decimal
                    FieldKind.PERCENT, FieldKind.HOURS, FieldKind.KM, FieldKind.LITRES -> KeyboardType.Decimal
                    FieldKind.DAY, FieldKind.LAST4 -> KeyboardType.Number
                    else -> KeyboardType.Text
                }),
            )
        }
    }
}
private fun cardOptions(b: Budget) = listOf("" to b.t("none")) + b.data.live(Kind.CARDS).map { c -> c.id to c.s("nickname")!! + (c.s("last4")?.let { " ••$it" } ?: "") }

private const val MAX_FILE = 5_000_000
@Composable
fun Import(b: Budget) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var table by remember { mutableStateOf<List<List<String>>?>(null) }
    var map by remember { mutableStateOf<Mapping?>(null) }
    var cardId by remember { mutableStateOf("") }
    var failed by remember { mutableStateOf(false) }
    var found by remember { mutableStateOf<List<FoundRow>>(emptyList()) }
    var unread by remember { mutableStateOf(0) }

    fun load(uri: Uri?) {
        if (uri == null) return
        scope.launch {
            val rows = withContext(Dispatchers.IO) {
                runCatching {
                    val bytes = context.contentResolver.openInputStream(uri)!!.use { input ->
                        val out = java.io.ByteArrayOutputStream()
                        val buffer = ByteArray(64 * 1024)
                        while (out.size() <= MAX_FILE) { val n = input.read(buffer); if (n < 0) break; out.write(buffer, 0, n) }
                        out.toByteArray()
                    }
                    if (bytes.size > MAX_FILE) emptyList() else parseCsv(bytes.decodeToString())
                }.getOrDefault(emptyList())
            }
            failed = rows.isEmpty()
            found = emptyList()
            table = rows.ifEmpty { null }
            map = if (rows.isEmpty()) null else guessMapping(rows)
        }
    }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument(), ::load)
    LaunchedEffect(table, map, cardId) {
        val rows = table ?: return@LaunchedEffect
        val m = map ?: return@LaunchedEffect
        found = emptyList()
        val (good, bad) = withContext(Dispatchers.Default) { readRows(rows, m, b.exponent).let { identify(b.store.uid, cardId.ifEmpty { null }, it.first) to it.second.size } }
        found = good; unread = bad
    }
    val existing = remember(b.data) { b.data[Kind.TRANSACTIONS].map { it.id }.toSet() }
    val fresh = found.filter { it.id !in existing }
    val close = { b.model.screen = null }
    fun save() {
        b.store.create(Kind.TRANSACTIONS, fresh.map { (r, ref, id) ->
            NewRecord(id, mapOf(
                "title" to r.description.take(120), "amountMinor" to abs(r.amount), "type" to if (r.amount < 0) "expense" else "income", "localDate" to r.date,
                "occurredAt" to occurredAt(r.date, b.today), "categoryId" to null, "cardId" to cardId.ifEmpty { null }, "toCardId" to null, "paymentMethod" to "card",
                "source" to "import", "importRef" to ref, "notes" to null,
            ))
        })
        b.model.notice = Notice("${b.t("imported")}: ${fresh.size}")
        close()
    }
    Sheet(b.t("import"), b.t("close"), close, { Button(::save, Modifier.padding(end = 8.dp), enabled = fresh.isNotEmpty()) { Text("${b.t("importNow")} ${fresh.size}") } }) {
        Text(b.t("importHelp"))
        OutlinedButton({ picker.launch(arrayOf("text/*", "application/csv", "application/vnd.ms-excel", "application/octet-stream")) }) { Text(b.t("chooseFile")) }
        if (failed) Text(b.t("tooBig"), color = MaterialTheme.colorScheme.error)
        val rows = table
        val m = map
        if (rows != null && m != null) {
            val width = rows.take(50).maxOf { it.size }
            val columns = (0 until width).map { i -> "$i" to if (m.header) rows[0].getOrElse(i) { "" }.ifBlank { "${b.t("column")} ${i + 1}" } else "${b.t("column")} ${i + 1}" }
            val unused = "-1" to b.t("separateColumns")
            val wide = Modifier.fillMaxWidth()
            Choice(b.t("card"), cardId, cardOptions(b), wide) { cardId = it }
            Choice(b.t("date"), "${m.date}", listOf(unused) + columns, wide) { map = m.copy(date = it.toInt()) }
            Choice(b.t("dateOrder"), "${m.dayFirst}", listOf("false" to "MM/DD/YYYY, YYYY-MM-DD", "true" to "DD/MM/YYYY, YYYY-MM-DD"), wide) { map = m.copy(dayFirst = it == "true") }
            Choice(b.t("title"), "${m.description}", listOf(unused) + columns, wide) { map = m.copy(description = it.toInt()) }
            Choice(b.t("amount"), "${m.amount}", listOf(unused) + columns, wide) { map = m.copy(amount = it.toInt()) }
            if (m.amount < 0) {
                Choice(b.t("moneyOut"), "${m.debit}", listOf(unused) + columns, wide) { map = m.copy(debit = it.toInt()) }
                Choice(b.t("moneyIn"), "${m.credit}", listOf(unused) + columns, wide) { map = m.copy(credit = it.toInt()) }
            }
            Check(b.t("hasHeader"), m.header) { map = m.copy(header = it) }
            Check(b.t("flip"), m.flip) { map = m.copy(flip = it) }
            Text("${fresh.size} ${b.t("newRows")} · ${found.size - fresh.size} ${b.t("already")}")
            if (unread > 0) Text("$unread ${b.t("unread")}", color = MaterialTheme.colorScheme.error)
            if (fresh.isNotEmpty()) Panel(b.t("preview")) {
                fresh.take(6).forEach { (r) ->
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Muted(b.day(r.date)); Text(r.description, Modifier.weight(1f)); Text(b.money(abs(r.amount), if (r.amount < 0) "−" else "+"))
                    }
                }
            }
        }
    }
}

@Composable
fun Settings(b: Budget, activity: MainActivity) {
    val model = b.model
    val wide = Modifier.fillMaxWidth()
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf(b.profile.s("displayName")!!) }
    var deleting by remember { mutableStateOf(false) }
    var confirmLeave by remember { mutableStateOf(false) }
    var password by remember { mutableStateOf("") }
    var error by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    fun run(work: suspend (Store) -> Unit) {
        busy = true; error = ""
        scope.launch { try { model.leave(work) } catch (e: CancellationException) { throw e } catch (e: Exception) { error = b.t(errorKey(e)) } finally { busy = false } }
    }
    Sheet(b.t("settings"), b.t("close"), { if (!busy) model.screen = null }) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(name, { name = it.take(80) }, Modifier.weight(1f), label = { Text(b.t("yourName")) }, singleLine = true)
            Button({ b.store.updateProfile(mapOf("displayName" to name.trim())) }, enabled = name.isNotBlank() && name.trim() != b.profile.s("displayName")) { Text(b.t("save")) }
        }
        Choice(b.t("cycleStartDay"), "${b.profile.n("cycleStartDay")}", (1..28).map { "$it" to "$it" }, wide) { b.store.updateProfile(mapOf("cycleStartDay" to it.toLong())) }
        Choice(b.t("language"), if (model.arabic) "ar" else "en", listOf("en" to "English", "ar" to "العربية"), wide) { b.store.updateProfile(mapOf("language" to it)) }
        Choice(b.t("appearance"), model.theme, listOf("auto", "light", "dark").map { it to b.t(it) }, wide, onChange = model::changeTheme)
        ViewPicker(b)
        FaithSettings(b)
        LookPicker(model)
        Muted("${b.t("currency")}: ${b.profile.s("currency")}")
        if (activity.lockSupported) {
            Check(b.t("lock"), model.lock) { on -> if (on && !activity.canLock()) error = b.t("lockOff") else { error = ""; model.changeLock(on) } }
            Muted(b.t("lockHint"))
        }
        AlertSettings(b)
        BackupPanel(b)
        if (error.isNotEmpty()) Text(error, color = MaterialTheme.colorScheme.error)

        val leave = { run { it.leave() } }
        if (confirmLeave) Text(b.t("signOutPending"))
        OutlinedButton({ if (model.state?.pending == true && !confirmLeave) confirmLeave = true else leave() }, wide, enabled = !busy) { Text(b.t(if (b.store.onDevice) "switchMode" else "signOut")) }
        if (!deleting) TextButton({ deleting = true }, enabled = !busy) { Text(b.t(if (b.store.onDevice) "deleteDevice" else "deleteAccount"), color = MaterialTheme.colorScheme.error) }
        else Panel(null) {
            Text(b.t("deleteWarn"))
            if (!b.store.onDevice) OutlinedTextField(
                password, { password = it }, wide, label = { Text(b.t("password")) }, singleLine = true, visualTransformation = PasswordVisualTransformation(),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton({ deleting = false }, enabled = !busy) { Text(b.t("cancel")) }
                Button(
                    { run { it.deleteEverything(password) } }, enabled = !busy && (b.store.onDevice || password.isNotEmpty()),
                    colors = androidx.compose.material3.ButtonDefaults.buttonColors(MaterialTheme.colorScheme.error, MaterialTheme.colorScheme.background),
                ) { Text(b.t("deleteForever")) }
            }
        }
    }
}
