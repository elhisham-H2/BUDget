package ca.sheridancollege.budget.ui

import android.content.Context
import android.speech.tts.TextToSpeech
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import ca.sheridancollege.budget.Notice
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.Rec
import ca.sheridancollege.budget.core.canLeaveWithoutPin
import ca.sheridancollege.budget.core.hashPin
import ca.sheridancollege.budget.core.occurredAt
import ca.sheridancollege.budget.core.parseMoney
import ca.sheridancollege.budget.core.pinDigits
import ca.sheridancollege.budget.core.pinWait
import ca.sheridancollege.budget.store.NewRecord
import java.util.UUID

/** Settings: everything, a simple screen or a child's screen. */
@Composable
fun ViewPicker(b: Budget) = Panel(b.t("view")) {
    var kids by remember { mutableStateOf(false) }
    val view = b.model.own["view"]
    for ((id, name) in listOf("" to "fullView", "simple" to "simpleView", "kids" to "kidsView")) {
        Row(Modifier.fillMaxWidth().selectable(view == id, role = Role.RadioButton) { if (id == "kids") kids = true else b.model.own["view"] = id }.heightIn(min = 52.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            RadioButton(view == id, null)
            Column(Modifier.weight(1f)) { Text(b.t(name)); if (id.isNotEmpty()) Muted(b.t("${name}Hint")) }
        }
    }
    if (kids) KidsSetup(b) { kids = false }
}

@Composable
private fun Calm(content: @Composable ColumnScope.() -> Unit) =
    Column(Modifier.fillMaxSize().safeDrawingPadding().verticalScroll(rememberScrollState()).padding(16.dp), Arrangement.spacedBy(14.dp), content = content)
@Composable
private fun BigButton(picture: String, color: Long, text: String, onClick: () -> Unit) = Surface(onClick, Modifier.fillMaxWidth(), shape = RoundedCornerShape(22.dp), color = MaterialTheme.colorScheme.surfaceContainer, border = LocalLook.current.edge) {
    Row(Modifier.heightIn(min = 84.dp).padding(16.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
        Box(Modifier.size(54.dp).background(Color(color), CircleShape).clearAndSetSemantics {}, Alignment.Center) { Text(picture, color = Color.White, style = MaterialTheme.typography.headlineSmall) }
        Text(text, Modifier.weight(1f), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
    }
}

/** Reads aloud with a voice saved on the phone, so the amounts are never sent anywhere. */
private class Reader(context: Context) {
    private var ready = false
    private val speech = TextToSpeech(context.applicationContext) { ready = it == TextToSpeech.SUCCESS }
    fun say(text: String, language: String): Boolean {
        if (!ready) return false
        val voice = runCatching { speech.voices }.getOrNull().orEmpty().firstOrNull {
            it.locale.language == language && !it.isNetworkConnectionRequired && TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty()
        } ?: return false
        speech.voice = voice
        speech.setSpeechRate(.9f)
        return speech.speak(text.filter { it != '\u2066' && it != '\u2069' }, TextToSpeech.QUEUE_FLUSH, null, "budget") == TextToSpeech.SUCCESS
    }
    fun close() = speech.shutdown()
}

private fun Budget.owed(bill: Rec) = bill.n("amountMinor") - bill.n("reimbursementMinor")
private fun Budget.isPaid(bill: Rec) = bill.s("lastPaidCycle") == summary.cycle.start

/** Big text & a few big buttons. It can also read the numbers aloud. */
@Composable
fun SimpleHome(b: Budget) = Calm {
    val context = LocalContext.current
    val reader = remember { Reader(context) }
    DisposableEffect(Unit) { onDispose { reader.close() } }
    val s = b.summary
    fun speak() {
        val bill = b.data.live(Kind.BILLS).filter { !b.isPaid(it) }.minByOrNull { it.n("dueDay") }
        val text = "${b.t("spendToday")} ${b.money(s.safeToSpendToday)}. ${b.t("spentMonth")} ${b.money(s.expense)}." + (bill?.let { " ${b.t("nextBill")} ${it.s("name")}, ${b.money(b.owed(it))}." } ?: "")
        if (!reader.say(text, if (b.model.arabic) "ar" else "en")) b.model.notice = Notice(b.t("noVoice"))
    }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text("BUDget", Modifier.weight(1f).semantics { heading() }, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.ExtraBold)
        OutlinedButton({ b.model.screen = "settings" }) { Text(b.t("settings"), style = MaterialTheme.typography.titleMedium) }
    }
    Panel(null) {
        Text(b.t("spendToday"), style = MaterialTheme.typography.titleLarge)
        Text(b.money(s.safeToSpendToday), style = MaterialTheme.typography.displayMedium, fontWeight = FontWeight.ExtraBold)
        Text("${b.t("spentMonth")} ${b.money(s.expense)}", style = MaterialTheme.typography.titleMedium)
        OutlinedButton(::speak, Modifier.fillMaxWidth().heightIn(min = 56.dp)) { Text("🔊 ${b.t("readAloud")}", style = MaterialTheme.typography.titleMedium) }
    }
    BigButton("−", 0xFFDC2626, b.t("iSpent")) { b.edit(Kind.TRANSACTIONS) }
    BigButton("+", 0xFF15803D, b.t("iGot")) { b.edit(Kind.TRANSACTIONS, null, mapOf("type" to "income")) }
    BigButton("🗓", 0xFF2563EB, b.t("myBills")) { b.model.screen = "simple:bills" }
    BigButton("💳", 0xFFC2410C, b.t("myCards")) { b.model.screen = "simple:cards" }
}

@Composable
fun SimplePage(b: Budget, id: String) = Sheet(b.t(if (id == "bills") "myBills" else "myCards"), b.t("close"), { b.model.screen = null }, mark = "‹") {
    if (id != "bills") return@Sheet Cards(b)
    val bills = b.data.live(Kind.BILLS).sortedBy { it.n("dueDay") }
    if (bills.isEmpty()) Text(b.t("noBills"), style = MaterialTheme.typography.titleLarge)
    bills.forEach { bill ->
        val paid = b.isPaid(bill)
        Panel(bill.s("name")!!) {
            Text(b.money(b.owed(bill)), style = MaterialTheme.typography.headlineLarge, fontWeight = FontWeight.Bold)
            Text(if (paid) b.t("paid") else "${b.t("dueOnDay")} ${bill.n("dueDay")}", color = if (paid) good else bad, style = MaterialTheme.typography.titleMedium)
            OutlinedButton({ b.store.update(Kind.BILLS, bill.id, mapOf("lastPaidCycle" to if (paid) null else b.summary.cycle.start)) }, Modifier.fillMaxWidth().heightIn(min = 56.dp)) { Text(b.t(if (paid) "markUnpaid" else "markPaid"), style = MaterialTheme.typography.titleMedium) }
        }
    }
    Button({ b.edit(Kind.BILLS) }, Modifier.fillMaxWidth().heightIn(min = 56.dp)) { Text("+ ${b.t("addBill")}", style = MaterialTheme.typography.titleMedium) }
}

@Composable
private fun PinInput(b: Budget, pin: String, onChange: (String) -> Unit) = OutlinedTextField(
    pin, { onChange(pinDigits(it)) }, Modifier.fillMaxWidth(), label = { Text(b.t("grownUpPin")) }, singleLine = true,
    visualTransformation = PasswordVisualTransformation(), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
)
@Composable
private fun Ask(b: Budget, title: String, button: String, enabled: Boolean, onDone: () -> Unit, onClose: () -> Unit, content: @Composable ColumnScope.() -> Unit) = AlertDialog(
    onClose, { Button(onDone, enabled = enabled) { Text(button) } }, dismissButton = { TextButton(onClose) { Text(b.t("cancel")) } }, title = { Text(title) },
    text = { Column(Modifier.verticalScroll(rememberScrollState()), Arrangement.spacedBy(10.dp), content = content) },
)

@Composable
private fun KidsSetup(b: Budget, close: () -> Unit) {
    val own = b.model.own
    var allowance by rememberSaveable { mutableStateOf("") }
    var pin by rememberSaveable { mutableStateOf("") }
    var error by remember { mutableStateOf("") }
    Ask(b, b.t("kidsView"), b.t("turnOn"), true, {
        val amount = parseMoney(allowance, b.exponent) ?: 0
        error = if (amount <= 0) "badMoney" else if (pin.length < 4) "badPin" else ""
        if (error.isEmpty()) {
            val salt = UUID.randomUUID().toString()
            own["kids.allowance"] = "$amount"; own["kids.pin"] = "$salt:${hashPin(pin, salt)}"
            for (key in listOf("forgot", "tries", "until")) own["kids.$key"] = ""
            b.model.screen = null; b.model.editing = null; b.model.notice = null; b.model.tab = "home"
            own["view"] = "kids"
        }
    }, close) {
        Text(b.t("kidsHint"))
        FieldInput(b, MONEY, allowance, b.t("allowance"), null) { allowance = it }
        PinInput(b, pin) { pin = it }
        if (error.isNotEmpty()) Text(b.t(error), color = bad)
    }
}

@Composable
private fun LeaveKids(b: Budget, close: () -> Unit) {
    val own = b.model.own
    var pin by remember { mutableStateOf("") }
    var error by remember { mutableStateOf("") }
    val forgot = own["kids.forgot"].toLongOrNull()
    val open = canLeaveWithoutPin(forgot, System.currentTimeMillis())
    fun leave() { for (key in listOf("allowance", "pin", "forgot", "tries", "until")) own["kids.$key"] = ""; own["view"] = "" }
    Ask(b, b.t("grownUps"), b.t("leaveKids"), open || pin.isNotEmpty(), {
        val (salt, saved) = own["kids.pin"].split(':').let { it[0] to it.getOrNull(1) }
        val now = System.currentTimeMillis()
        when {
            open || saved == null -> leave()
            now < (own["kids.until"].toLongOrNull() ?: 0) -> error = "pinWait"
            hashPin(pin, salt) == saved -> leave()
            else -> {
                val tries = (own["kids.tries"].toIntOrNull() ?: 0) + 1
                own["kids.tries"] = "$tries"
                if (pinWait(tries) > 0) own["kids.until"] = "${now + pinWait(tries)}"
                pin = ""; error = "wrongPin"
            }
        }
    }, close) {
        if (open) Text(b.t("forgotReady")) else PinInput(b, pin) { pin = it; error = "" }
        if (error.isNotEmpty()) Text(b.t(error), color = bad)
        if (!open) { if (forgot != null) Muted(b.t("forgotWait")) else Quiet(b.t("forgotPin")) { own["kids.forgot"] = "${System.currentTimeMillis()}" } }
    }
}

/** An allowance, what was spent & a savings jar. No links, maps or settings, & a grown-up unlocks the way out. */
@Composable
fun KidsHome(b: Budget) = Calm {
    var sheet by rememberSaveable { mutableStateOf("") }
    val allowance = b.model.own["kids.allowance"].toLongOrNull() ?: 0
    val left = maxOf(0, allowance - b.summary.expense)
    val jar = b.data.live(Kind.GOALS).firstOrNull()
    Text("${b.t("hi")} ${b.profile.s("displayName").orEmpty().substringBefore(' ')}! 👋", Modifier.semantics { heading() }, style = MaterialTheme.typography.headlineLarge, fontWeight = FontWeight.ExtraBold)
    Column(Modifier.fillMaxWidth().mainCard(LocalLook.current), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
        Text("🐷", Modifier.clearAndSetSemantics {}, style = MaterialTheme.typography.displayLarge)
        Text(b.t("youHaveLeft"), color = Color.White, style = MaterialTheme.typography.titleLarge)
        Text(b.money(left), color = Color.White, style = MaterialTheme.typography.displayMedium, fontWeight = FontWeight.ExtraBold)
        Bar(left, allowance, b.t("youHaveLeft"), if (left > allowance / 4) Color(0xFF4ADE80) else Color(0xFFFBBF24))
        Text(b.t(if (left <= 0) "usedUp" else if (left < allowance / 4) "almostUsed" else "doingGreat"), color = Color.White, style = MaterialTheme.typography.titleMedium)
    }
    if (jar != null) Panel("🫙 ${jar.s("name")}") {
        Bar(minOf(jar.n("currentMinor"), jar.n("targetMinor")), jar.n("targetMinor"), jar.s("name")!!, Color(0xFFF59E0B), warnOver = false)
        Text("${b.money(jar.n("currentMinor"))} / ${b.money(jar.n("targetMinor"))}", style = MaterialTheme.typography.titleMedium)
        if (jar.n("currentMinor") >= jar.n("targetMinor")) Text(b.t("youDidIt"), style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
    }
    BigButton("🛍️", 0xFFEA580C, b.t("bought")) { sheet = "spend" }
    BigButton("⭐️", 0xFF15803D, b.t(if (jar != null) "putInJar" else "startJar")) { sheet = "save" }
    Quiet("🔒 ${b.t("grownUps")}", b.t("grownUps")) { sheet = "out" }
    when (sheet) {
        "out" -> LeaveKids(b) { sheet = "" }
        "spend", "save" -> KidsAmount(b, sheet == "save", jar, left) { sheet = "" }
    }
}

@Composable
private fun KidsAmount(b: Budget, saving: Boolean, jar: Rec?, limit: Long, close: () -> Unit) {
    var text by rememberSaveable { mutableStateOf("") }
    var title by rememberSaveable { mutableStateOf("") }
    val amount = parseMoney(text, b.exponent) ?: 0
    val isNew = saving && jar == null
    val named = !saving || isNew
    val tooMuch = !saving && amount > limit
    fun save() {
        val id = UUID.randomUUID().toString()
        when {
            !saving -> b.store.create(Kind.TRANSACTIONS, listOf(NewRecord(id, mapOf(
                "type" to "expense", "amountMinor" to amount, "title" to title.trim(), "localDate" to b.today, "occurredAt" to occurredAt(b.today, b.today), "categoryId" to b.data.live(Kind.CATEGORIES).firstOrNull()?.id,
                "cardId" to null, "toCardId" to null, "paymentMethod" to "cash", "source" to "manual", "importRef" to null, "notes" to null,
            ))))
            jar != null -> b.store.update(Kind.GOALS, jar.id, mapOf("currentMinor" to jar.n("currentMinor") + amount))
            else -> b.store.create(Kind.GOALS, listOf(NewRecord(id, mapOf("name" to title.trim(), "targetMinor" to amount, "currentMinor" to 0L, "color" to "F59E0B", "icon" to "star", "deadline" to null, "notes" to null))))
        }
        close()
    }
    val question = b.t(if (isNew) "savingFor" else if (saving) "savingHowMuch" else "whatBought")
    Ask(b, question, b.t("done"), amount > 0 && !tooMuch && (!named || title.isNotBlank()), ::save, close) {
        if (named) OutlinedTextField(title, { title = it.take(80) }, Modifier.fillMaxWidth(), label = { Text(b.t(if (isNew) "aBike" else "iceCream")) }, singleLine = true)
        FieldInput(b, MONEY, text, b.t(if (isNew) "howMuchCost" else "howMuch"), null) { text = it }
        if (tooMuch) Text(b.t("tooMuch"), color = bad)
    }
}
