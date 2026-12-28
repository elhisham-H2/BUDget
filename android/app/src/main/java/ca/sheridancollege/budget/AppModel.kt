package ca.sheridancollege.budget

import android.app.Application
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.os.SystemClock
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import ca.sheridancollege.budget.core.ICON_CHOICES
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.Rec
import ca.sheridancollege.budget.core.word
import ca.sheridancollege.budget.store.Backup
import ca.sheridancollege.budget.store.Cloud
import ca.sheridancollege.budget.store.CloudStore
import ca.sheridancollege.budget.store.DeviceStore
import ca.sheridancollege.budget.store.Store
import ca.sheridancollege.budget.store.StoreState
import ca.sheridancollege.budget.store.errorKey
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.util.Locale

class BudgetApplication : Application() {
    lateinit var model: AppModel
        private set
    override fun onCreate() { super.onCreate(); Cloud.start(this); model = AppModel(this) }
}

/** A form that's open. It lives here so turning the phone doesn't lose what was typed. */
class Editing(val kind: Kind, val record: Rec?, draft: Map<String, String>) {
    val draft = mutableStateMapOf<String, String>().apply { putAll(draft) }
    val errors = mutableStateMapOf<String, String>()
}
class Notice(val text: String, val undo: (() -> Unit)? = null)

/** Choices that stay on this phone, like the faith sections & Kids View. They never sync & are erased at sign-out. */
class PrivateChoices(private val saved: SharedPreferences) {
    private val all = mutableStateMapOf<String, String>().apply { saved.all.forEach { (key, value) -> if (value is String) put(key, value) } }
    operator fun get(key: String): String = all[key].orEmpty()
    operator fun set(key: String, value: String) {
        if (value.isEmpty()) { all.remove(key); saved.edit().remove(key).apply() } else { all[key] = value; saved.edit().putString(key, value).apply() }
    }
    fun erase() { all.clear(); saved.edit().clear().apply() }
}

/** Everything that outlives a screen. Use it on the main thread only. */
class AppModel(private val app: Application) {
    private val prefs = app.getSharedPreferences("budget", Context.MODE_PRIVATE)
    private var deviceMode = prefs.getBoolean("device", false)
    private var busy = false
    private val background = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    val backup = Backup(app, prefs)
    val own = PrivateChoices(app.getSharedPreferences("budget-private", Context.MODE_PRIVATE))

    var arabic by mutableStateOf(prefs.getString("lang", Locale.getDefault().language) == "ar"); private set
    var theme by mutableStateOf(prefs.getString("theme", "auto")!!); private set
    var accent by mutableStateOf(prefs.getString("accent", "royalPurple")!!); private set
    var icon by mutableStateOf(prefs.getString("icon", "classic")!!); private set
    var lock by mutableStateOf(prefs.getBoolean("lock", false)); private set
    var locked by mutableStateOf(lock)
    var unlocking = false
    private var stoppedAt = 0L

    var checkingAccount by mutableStateOf(Cloud.available && !deviceMode); private set
    var store by mutableStateOf<Store?>(null); private set
    var state by mutableStateOf<StoreState?>(null); private set
    var tab by mutableStateOf("home")
    var editing by mutableStateOf<Editing?>(null)
    var screen by mutableStateOf<String?>(null)
    var notice by mutableStateOf<Notice?>(null)

    init {
        if (deviceMode) attach(DeviceStore(app))
        if (Cloud.available) Cloud.auth.addAuthStateListener { if (!deviceMode && !busy) followUser() }
    }

    fun t(key: String) = word(key, arabic)
    fun changeLanguage(value: Boolean) { arabic = value; prefs.edit().putString("lang", if (value) "ar" else "en").apply() }
    fun changeTheme(value: String) { theme = value; prefs.edit().putString("theme", value).apply() }
    fun changeAccent(value: String) { accent = value; prefs.edit().putString("accent", value).apply() }
    /** Each icon is its own launcher entry in the manifest, & only one is on at a time. */
    fun changeIcon(value: String) {
        fun set(id: String, on: Boolean) = app.packageManager.setComponentEnabledSetting(
            ComponentName(app, "ca.sheridancollege.budget.Icon_$id"), if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP,
        )
        set(value, true)
        ICON_CHOICES.forEach { if (it.id != value) set(it.id, false) }
        icon = value; prefs.edit().putString("icon", value).apply()
    }
    fun changeLock(value: Boolean) { lock = value; prefs.edit().putBoolean("lock", value).apply() }

    fun stopped() {
        stoppedAt = SystemClock.elapsedRealtime()
        val current = state ?: return
        if (backup.isDue()) background.launch { runCatching { backup.save(current) }.onFailure { Log.w("BUDget", "Backup failed", it) } }
    }
    fun started() { if (lock && !unlocking && stoppedAt > 0 && SystemClock.elapsedRealtime() - stoppedAt > 30_000) locked = true }

    private fun followUser() {
        checkingAccount = false
        val user = Cloud.auth.currentUser
        if (user?.uid != store?.uid) { if (store != null) own.erase(); attach(user?.let(::CloudStore)) }
    }
    private fun attach(next: Store?) {
        store?.unsubscribe()
        store = next; state = null; tab = "home"; editing = null; screen = null
        next?.subscribe({ s ->
            state = s
            s.profile?.s("language")?.let { if ((it == "ar") != arabic) changeLanguage(it == "ar") }
        }, { e -> Log.w("BUDget", "Sync failed", e); notice = Notice(t(errorKey(e))) })
    }
    fun useDevice() { setDeviceMode(true); attach(DeviceStore(app)) }
    private fun setDeviceMode(value: Boolean) { deviceMode = value; prefs.edit().putBoolean("device", value).apply() }

    /** Runs a sign-out or deletion, then goes back to the first screen. Throws if it fails. */
    suspend fun leave(work: suspend (Store) -> Unit) {
        val current = store ?: return
        busy = true
        try {
            work(current)
            setDeviceMode(false)
            changeLock(false)
            backup.turnOff()
            own.erase()
            attach(null)
        } finally { busy = false }
        if (Cloud.available) followUser()
    }
}
