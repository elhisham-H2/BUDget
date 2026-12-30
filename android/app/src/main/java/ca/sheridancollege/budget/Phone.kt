package ca.sheridancollege.budget

import android.app.Notification
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.widget.RemoteViews
import ca.sheridancollege.budget.core.Alert
import ca.sheridancollege.budget.core.PRAYERS
import ca.sheridancollege.budget.core.Rec
import ca.sheridancollege.budget.core.Data
import ca.sheridancollege.budget.core.alertFrom
import ca.sheridancollege.budget.core.formatMoney
import ca.sheridancollege.budget.core.isSamePurchase
import ca.sheridancollege.budget.core.prayerTimes
import ca.sheridancollege.budget.core.summarize
import org.json.JSONArray
import org.json.JSONObject
import java.text.DateFormat
import java.time.LocalDate
import java.util.Date

/** Purchases seen while BUDget was closed wait here, on this phone only, until the budget opens. */
class AlertQueue(context: Context) {
    private val prefs = context.getSharedPreferences("budget-alerts", Context.MODE_PRIVATE)
    var isOn: Boolean
        get() = prefs.getBoolean("on", false)
        set(value) = prefs.edit().putBoolean("on", value).apply()

    private fun list(key: String): List<Alert> = runCatching {
        val saved = JSONArray(prefs.getString(key, "[]"))
        (0 until saved.length()).map { saved.getJSONObject(it) }.map { Alert(it.getString("store"), it.getLong("amount"), it.optString("last4").ifEmpty { null }, it.getLong("at"), it.optString("app"), it.optBoolean("wallet")) }
    }.getOrDefault(emptyList())
    private fun save(key: String, list: List<Alert>) = prefs.edit().putString(key, JSONArray(list.map {
        JSONObject().put("store", it.store).put("amount", it.amount).put("last4", it.last4.orEmpty()).put("at", it.at).put("app", it.app).put("wallet", it.wallet)
    }).toString()).commit()

    /** False when it's one that was already counted. An alert only ever matches once. */
    @Synchronized fun add(alert: Alert): Boolean {
        val recent = list("recent").filter { alert.at - it.at < 3_600_000 }.toMutableList()
        // Apps often post the same notification again when it changes.
        if (recent.any { it.app == alert.app && it.amount == alert.amount && it.store == alert.store && kotlin.math.abs(it.at - alert.at) < 5_000 }) return false
        val same = recent.indexOfFirst { isSamePurchase(it, alert) }
        if (same >= 0) { recent.removeAt(same); save("recent", recent); return false }
        save("recent", recent + alert)
        save("waiting", list("waiting") + alert)
        return true
    }
    @Synchronized fun take(): List<Alert> = list("waiting").also { if (it.isNotEmpty()) save("waiting", emptyList()) }
    fun erase() { prefs.edit().clear().apply() }
}

/** Reads purchase notifications from Google Wallet & bank apps, only after someone turns it on in Android's settings & in BUDget. */
class PurchaseListener : NotificationListenerService() {
    override fun onNotificationPosted(item: StatusBarNotification) {
        val queue = AlertQueue(this)
        if (!queue.isOn || item.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        val extras = item.notification.extras
        val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: extras.getCharSequence(Notification.EXTRA_TEXT) ?: return).toString()
        val alert = alertFrom(item.packageName, extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty(), text, item.postTime) ?: return
        if (queue.add(alert)) Handler(Looper.getMainLooper()).post { (application as BudgetApplication).model.logAlerts() }
    }
}

fun canReadAlerts(context: Context): Boolean =
    android.provider.Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners").orEmpty().split(':').any { ComponentName.unflattenFromString(it)?.packageName == context.packageName }

/** The few words the home screen widgets show. They're erased at sign-out. */
class WidgetWords(private val context: Context) {
    val prefs = context.getSharedPreferences("budget-widget", Context.MODE_PRIVATE)

    fun save(profile: Rec, data: Data, today: String, hidden: Boolean, own: PrivateChoices, t: (String) -> String) {
        val summary = summarize(profile, data, today)
        fun money(value: Long) = if (hidden) "••••" else formatMoney(value, profile.s("currency")!!, profile.n("currencyExponent").toInt())
        prefs.edit().putString("day", today).putString("safeLabel", t("safeToday")).putString("safe", money(summary.safeToSpendToday))
            .putString("left", "${money(summary.remaining)} ${t("widgetLeft")}").putString("bills", "${money(summary.unpaidBills)} ${t("widgetBills")}").putString("log", t("widgetLog"))
            .putString("staleHint", t("widgetRefreshHint")).putString("inWord", t("widgetIn"))
            .putString("prayers", if (own["faith.islamic"].isEmpty()) "" else own["area"]).putString("method", own["prayer.method"]).putBoolean("hanafi", own["prayer.hanafi"].isNotEmpty())
            .putString("names", PRAYERS.joinToString(",") { t(it) }).putString("prayerOff", t("widgetPrayerOff")).apply()
        refresh()
    }
    fun erase() { prefs.edit().clear().apply(); refresh() }

    private fun refresh() {
        val manager = AppWidgetManager.getInstance(context) ?: return
        for (kind in listOf(SpendWidget::class.java, PrayerWidget::class.java)) {
            val ids = manager.getAppWidgetIds(ComponentName(context, kind))
            if (ids.isNotEmpty()) context.sendBroadcast(Intent(context, kind).setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE).putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids))
        }
    }
}

private fun open(context: Context, screen: String?, code: Int): PendingIntent =
    PendingIntent.getActivity(context, code, Intent(context, MainActivity::class.java).putExtra("open", screen).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

class SpendWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val saved = WidgetWords(context).prefs
        // Yesterday's number would be wrong today, so it asks to be opened instead.
        val fresh = saved.getString("day", null) == LocalDate.now().toString()
        val staleHint = saved.getString("staleHint", "Open BUDget to refresh today")
        val views = RemoteViews(context.packageName, R.layout.widget_spend).apply {
            setTextViewText(R.id.label, saved.getString("safeLabel", "BUDget"))
            setTextViewText(R.id.amount, if (fresh) saved.getString("safe", "") else "↻")
            setTextViewText(R.id.left, if (fresh) saved.getString("left", "") else staleHint)
            setTextViewText(R.id.bills, if (fresh) saved.getString("bills", "") else "")
            val buddy = context.resources.getIdentifier("buddy_${context.getSharedPreferences("budget", Context.MODE_PRIVATE).getString("icon", "classic")}", "drawable", context.packageName)
            if (buddy != 0) setImageViewResource(R.id.buddy, buddy)
            setTextViewText(R.id.log, saved.getString("log", "+"))
            setOnClickPendingIntent(R.id.root, open(context, null, 1))
            setOnClickPendingIntent(R.id.log, open(context, "log", 2))
        }
        ids.forEach { manager.updateAppWidget(it, views) }
    }
}

class PrayerWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val saved = WidgetWords(context).prefs
        val spot = saved.getString("prayers", "").orEmpty().split(',').mapNotNull { it.toDoubleOrNull() }
        val names = saved.getString("names", null)?.split(',') ?: PRAYERS
        val now = System.currentTimeMillis()
        val next = if (spot.size != 2) emptyList() else (0L..1L).flatMap { day ->
            prayerTimes(LocalDate.now().plusDays(day).toString(), spot[0], spot[1], saved.getString("method", "").orEmpty(), saved.getBoolean("hanafi", false)).orEmpty().mapIndexed { index, time -> names.getOrElse(index) { PRAYERS[index] } to time }
        }.filter { it.second > now }
        val clock = DateFormat.getTimeInstance(DateFormat.SHORT)
        val first = next.firstOrNull()
        val header = if (first == null) {
            "BUDget"
        } else {
            val totalMinutes = ((first.second - now) / 60_000L).coerceAtLeast(0L)
            val hours = totalMinutes / 60L
            val mins = totalMinutes % 60L
            val countdown = if (hours > 0L) "${hours}h ${mins}m" else "${mins}m"
            val inWord = saved.getString("inWord", "in") ?: "in"
            "${first.first} · $inWord $countdown"
        }
        val views = RemoteViews(context.packageName, R.layout.widget_prayer).apply {
            setTextViewText(R.id.label, header)
            setTextViewText(R.id.amount, first?.let { clock.format(Date(it.second)) } ?: "")
            setTextViewText(R.id.left, if (next.isEmpty()) saved.getString("prayerOff", "") else next.drop(1).take(3).joinToString("   ") { "${it.first} ${clock.format(Date(it.second))}" })
            setOnClickPendingIntent(R.id.root, open(context, null, 3))
        }
        ids.forEach { manager.updateAppWidget(it, views) }
    }
}
