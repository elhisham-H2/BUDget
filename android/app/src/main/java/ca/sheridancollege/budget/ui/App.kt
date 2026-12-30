package ca.sheridancollege.budget.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Snackbar
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import ca.sheridancollege.budget.AppModel
import ca.sheridancollege.budget.Editing
import ca.sheridancollege.budget.MainActivity
import ca.sheridancollege.budget.Notice
import ca.sheridancollege.budget.core.Data
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.store.NewRecord
import ca.sheridancollege.budget.core.paidChange
import ca.sheridancollege.budget.core.occurredAt
import ca.sheridancollege.budget.core.Rec
import ca.sheridancollege.budget.core.Summary
import ca.sheridancollege.budget.core.Values
import ca.sheridancollege.budget.core.draftFor
import ca.sheridancollege.budget.core.formatMoney
import ca.sheridancollege.budget.core.localDate
import ca.sheridancollege.budget.core.summarize
import ca.sheridancollege.budget.store.Store
import kotlinx.coroutines.delay
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.util.Locale

/** What the screens need to show one budget. */
class Budget(val model: AppModel, val store: Store, val profile: Rec, val data: Data, val summary: Summary, val today: String) {
    val exponent = profile.n("currencyExponent").toInt()
    private val dates = DateTimeFormatter.ofPattern("d MMM", if (model.arabic) Locale("ar") else Locale.CANADA)
    fun t(key: String) = model.t(key)
    /** Keeps amounts in the right order inside Arabic text. */
    fun money(minor: Long, prefix: String = "") = "\u2066$prefix${formatMoney(minor, profile.s("currency")!!, exponent)}\u2069"
    fun day(date: String): String = LocalDate.parse(date).format(dates)
    fun balance(record: Rec?) = record?.let { summary.cardBalances[it.id] }
    fun edit(kind: Kind, record: Rec? = null, preset: Values = emptyMap()) {
        val start = if (kind == Kind.PAY) preset + ("jobId" to data.live(Kind.JOBS).firstOrNull()?.id) else preset
        model.editing = Editing(kind, record, draftFor(kind, record, exponent, today, balance(record), start))
    }
    fun togglePaid(kind: Kind, r: Rec) {
        val change = paidChange(kind, r, data, summary.cycle.start, today, occurredAt(today, today))
        store.update(kind, r.id, change.record)
        if (change.removes) store.setDeleted(Kind.TRANSACTIONS, change.purchaseId, true)
        val purchase = change.purchase ?: return
        if (change.exists) {
            store.update(Kind.TRANSACTIONS, change.purchaseId, purchase)
            store.setDeleted(Kind.TRANSACTIONS, change.purchaseId, false)
        } else store.create(Kind.TRANSACTIONS, listOf(NewRecord(change.purchaseId, purchase + mapOf("source" to "manual", "importRef" to null))))
    }
    fun remove(kind: Kind, id: String) {
        store.setDeleted(kind, id, true)
        model.notice = Notice(t("deleted")) { store.setDeleted(kind, id, false) }
    }
}

@Composable
fun App(model: AppModel, activity: MainActivity) {
    val dark = isDark(model)
    val view = androidx.compose.ui.platform.LocalView.current
    SideEffect {
        activity.hidePreview(model.lock)
        WindowCompat.getInsetsController(activity.window, view).run { isAppearanceLightStatusBars = !dark; isAppearanceLightNavigationBars = !dark }
    }
    LaunchedEffect(model.notice) { if (model.notice != null) { delay(7000); model.notice = null } }
    BudgetTheme(model.accent, dark, model.icon) {
        CompositionLocalProvider(LocalLayoutDirection provides if (model.arabic) LayoutDirection.Rtl else LayoutDirection.Ltr) {
            Surface(Modifier.fillMaxSize().backdrop(LocalLook.current), color = Color.Transparent, contentColor = MaterialTheme.colorScheme.onBackground) {
                Box(Modifier.fillMaxSize()) {
                    val store = model.store
                    when {
                        model.locked -> Locked(model, activity)
                        store != null -> Main(model, store, activity)
                        model.checkingAccount -> Loading(model)
                        else -> Welcome(model)
                    }
                    if (!model.locked) model.notice?.let { n ->
                        Snackbar(
                            Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(12.dp).padding(bottom = 76.dp).semantics { liveRegion = LiveRegionMode.Polite },
                            action = n.undo?.let { undo -> { TextButton({ undo(); model.notice = null }) { Text(model.t("undo")) } } },
                        ) { Text(n.text) }
                    }
                }
            }
        }
    }
}

@Composable
private fun Loading(model: AppModel) = Column(Modifier.fillMaxSize(), Arrangement.spacedBy(16.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
    CircularProgressIndicator(); Muted(model.t("loading"))
}

@Composable
private fun Locked(model: AppModel, activity: MainActivity) {
    LaunchedEffect(Unit) { activity.unlock() }
    Column(Modifier.fillMaxSize(), Arrangement.spacedBy(16.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
        Text(model.t("locked"), style = MaterialTheme.typography.titleLarge)
        Button({ activity.unlock() }) { Text(model.t("unlock")) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Main(model: AppModel, store: Store, activity: MainActivity) {
    val state = model.state
    if (state == null || !state.ready) return Loading(model)
    val profile = state.profile ?: return Onboarding(model, store)
    var now by remember { mutableStateOf(Instant.now()) }
    LaunchedEffect(Unit) { while (true) { delay(30_000); now = Instant.now() } }
    val today = localDate(now, profile.s("timeZone")!!)
    val summary = remember(profile, state.data, today) { summarize(profile, state.data, today) }
    // Trials & hangouts change no totals, so the data itself has to be a key too.
    val budget = remember(profile, state.data, today, model.arabic) { Budget(model, store, profile, state.data, summary, today) }

    val view = model.own["view"]
    if (view == "kids") return KidsHome(budget)
    LaunchedEffect(model.wantsLog) { if (model.wantsLog) { model.wantsLog = false; if (model.editing == null) budget.edit(Kind.TRANSACTIONS) } }
    val editing = model.editing
    when {
        editing != null -> return RecordForm(budget, editing)
        model.screen == "settings" -> return Settings(budget, activity)
        model.screen == "import" -> return Import(budget)
        model.screen?.startsWith("tool:") == true -> return ToolPage(budget, model.screen!!.substringAfter(":"))
        model.screen?.startsWith("simple:") == true -> return SimplePage(budget, model.screen!!.substringAfter(":"))
        view == "simple" -> return SimpleHome(budget)
    }
    BackHandler(model.tab != "home") { model.tab = "home" }
    Scaffold(
        containerColor = Color.Transparent,
        topBar = {
            TopAppBar(
                {
                    if (model.tab == "home") Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Logo(model.icon, 38, Modifier.clickable { model.screen = "settings" }.semantics { contentDescription = model.t("settings") })
                        Column {
                            val hour = LocalTime.now().hour
                            Text("${model.t(if (hour < 4 || hour >= 17) "goodEvening" else if (hour < 12) "goodMorning" else "goodAfternoon")}, ${profile.s("displayName").orEmpty().substringBefore(' ')}", color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.labelMedium, maxLines = 1)
                            Text("BUDget", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.ExtraBold)
                        }
                    } else Text(model.t(model.tab), fontWeight = FontWeight.ExtraBold)
                },
                actions = {
                    val status = if (store.onDevice) "deviceOnly" else if (state.pending) "waiting" else if (state.offline) "offline" else "synced"
                    Muted(model.t(status))
                    if (model.tab != "home") Quiet(model.t("settings")) { model.screen = "settings" } else Spacer(Modifier.width(16.dp))
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
        bottomBar = {
            NavigationBar(containerColor = MaterialTheme.colorScheme.surfaceContainer) {
                for (tab in listOf("home", "plan", "activity", "wallet", "wealth")) {
                    NavigationBarItem(model.tab == tab, { model.tab = tab }, { Icon(icon(tab), null) }, label = { Text(model.t(tab), maxLines = 1) }, colors = NavigationBarItemDefaults.colors(MaterialTheme.colorScheme.primary, MaterialTheme.colorScheme.primary, Color.Transparent))
                }
            }
        },
        floatingActionButton = {
            if (model.tab != "home") FloatingActionButton({ budget.edit(Kind.TRANSACTIONS) }, containerColor = LocalLook.current.primary, contentColor = Color.White, shape = CircleShape, modifier = Modifier.semantics { contentDescription = model.t("addTransaction") }) { Icon(icon("add"), null) }
        },
    ) { padding ->
        when (model.tab) {
            "plan" -> Plan(budget, padding)
            "activity" -> Activity(budget, padding)
            "wallet" -> Wallet(budget, padding)
            "wealth" -> Wealth(budget, padding)
            else -> Home(budget, padding)
        }
    }
}
