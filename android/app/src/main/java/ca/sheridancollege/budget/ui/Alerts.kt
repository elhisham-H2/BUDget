package ca.sheridancollege.budget.ui

import android.content.Intent
import android.provider.Settings
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import ca.sheridancollege.budget.canReadAlerts

@Composable
fun AlertSettings(b: Budget) {
    val context = LocalContext.current
    var on by remember { mutableStateOf(b.model.alerts.isOn) }
    var allowed by remember { mutableStateOf(canReadAlerts(context)) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { allowed = canReadAlerts(context) }
    fun ask() = runCatching { context.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)) }
    Check(b.t("alerts"), on) { on = it; b.model.alerts.isOn = it; if (it && !allowed) ask() }
    Muted(b.t("alertsHint"))
    if (on && !allowed) OutlinedButton({ ask() }, Modifier.fillMaxWidth()) { Text(b.t("alertsAllow")) }
}
