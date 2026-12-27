package ca.sheridancollege.budget.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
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
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import ca.sheridancollege.budget.AppModel
import ca.sheridancollege.budget.Editing
import ca.sheridancollege.budget.MainActivity
import ca.sheridancollege.budget.Notice
import ca.sheridancollege.budget.core.Data
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.Rec
import ca.sheridancollege.budget.core.Summary
import ca.sheridancollege.budget.core.draftFor
import ca.sheridancollege.budget.core.formatMoney
import ca.sheridancollege.budget.core.localDate
import ca.sheridancollege.budget.core.summarize
import ca.sheridancollege.budget.store.Store
import kotlinx.coroutines.delay
import java.time.Instant
import java.time.LocalDate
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
    fun edit(kind: Kind, record: Rec? = null) { model.editing = Editing(kind, record, draftFor(kind, record, exponent, today, balance(record))) }
    fun remove(kind: Kind, id: String) {
        store.setDeleted(kind, id, true)
        model.notice = Notice(t("deleted")) { store.setDeleted(kind, id, false) }
    }
}

@Composable
fun App(model: AppModel, activity: MainActivity) {
    val dark = isDark(model.theme)
    val view = androidx.compose.ui.platform.LocalView.current
    SideEffect {
        activity.hidePreview(model.lock)
        WindowCompat.getInsetsController(activity.window, view).run { isAppearanceLightStatusBars = !dark; isAppearanceLightNavigationBars = !dark }
    }
    LaunchedEffect(model.notice) { if (model.notice != null) { delay(7000); model.notice = null } }
    BudgetTheme(dark) {
        CompositionLocalProvider(LocalLayoutDirection provides if (model.arabic) LayoutDirection.Rtl else LayoutDirection.Ltr) {
            Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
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
    val budget = remember(summary, model.arabic) { Budget(model, store, profile, state.data, summary, today) }

    val editing = model.editing
    when {
        editing != null -> return RecordForm(budget, editing)
        model.screen == "settings" -> return Settings(budget, activity)
        model.screen == "import" -> return Import(budget)
    }
    BackHandler(model.tab != "home") { model.tab = "home" }
    Scaffold(
        topBar = {
            TopAppBar(
                { Text(model.t(model.tab)) },
                actions = {
                    val status = if (store.onDevice) "deviceOnly" else if (state.pending) "waiting" else if (state.offline) "offline" else "synced"
                    Muted(model.t(status))
                    Quiet(model.t("settings")) { model.screen = "settings" }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.background),
            )
        },
        bottomBar = {
            NavigationBar(containerColor = MaterialTheme.colorScheme.surfaceContainer) {
                for (tab in listOf("home", "plan", "activity", "wallet", "wealth")) {
                    NavigationBarItem(model.tab == tab, { model.tab = tab }, { Icon(icon(tab), null) }, label = { Text(model.t(tab), maxLines = 1) })
                }
            }
        },
        floatingActionButton = {
            FloatingActionButton({ budget.edit(Kind.TRANSACTIONS) }, Modifier.semantics { contentDescription = model.t("addTransaction") }) { Icon(icon("add"), null) }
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
