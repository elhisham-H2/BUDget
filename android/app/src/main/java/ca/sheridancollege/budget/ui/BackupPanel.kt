package ca.sheridancollege.budget.ui

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import ca.sheridancollege.budget.core.LockedFile
import ca.sheridancollege.budget.store.BackupProblem
import kotlinx.coroutines.launch
import java.text.DateFormat
import java.util.Date
import java.util.Locale

@Composable
fun BackupPanel(b: Budget) {
    val backup = b.model.backup
    val wide = Modifier.fillMaxWidth()
    val scope = rememberCoroutineScope()
    var isOn by remember { mutableStateOf(backup.isOn) }
    var lastSaved by remember { mutableStateOf(backup.lastSaved) }
    var password by remember { mutableStateOf("") }
    var again by remember { mutableStateOf("") }
    var restoring by remember { mutableStateOf<Uri?>(null) }
    var message by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }

    fun run(done: String, work: suspend () -> Unit) {
        busy = true; message = ""
        scope.launch {
            message = try { work(); b.t(done) } catch (e: BackupProblem) { b.t(e.key) } finally { busy = false }
            isOn = backup.isOn; lastSaved = backup.lastSaved
        }
    }
    fun save() = run("backupDone") { b.model.state?.let { backup.save(it) } }

    val create = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { file ->
        if (file != null) {
            if (runCatching { backup.turnOn(file, password) }.isSuccess) { password = ""; again = ""; save() } else message = b.t("backupFailed")
        }
    }
    val open = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { file -> password = ""; again = ""; restoring = file }

    @Composable fun Secret(value: String, label: String, onChange: (String) -> Unit) = OutlinedTextField(
        value, onChange, wide, label = { Text(b.t(label)) }, singleLine = true, visualTransformation = PasswordVisualTransformation(),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
    )

    Panel(b.t("backup")) {
        val file = restoring
        if (file != null) {
            Muted(b.t("backupMerge"))
            Secret(password, "backupPassword") { password = it }
            Button({
                run("backupBack") {
                    val saved = backup.read(file, password)
                    b.model.state?.let { backup.restore(saved, b.store, it) }
                    password = ""; restoring = null
                }
            }, wide, enabled = !busy && password.isNotEmpty()) { Text(b.t("backupRestore")) }
            OutlinedButton({ restoring = null; password = "" }, wide, enabled = !busy) { Text(b.t("cancel")) }
        } else {
            if (isOn) {
                val date = if (lastSaved == 0L) "…" else DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT, if (b.model.arabic) Locale("ar") else Locale.CANADA).format(Date(lastSaved))
                Text("${b.t("backupLast")}: $date")
                Muted(b.t("backupAuto"))
                Button({ save() }, wide, enabled = !busy) { Text(b.t("backupNow")) }
                OutlinedButton({ backup.turnOff(); isOn = false; message = "" }, wide, enabled = !busy) { Text(b.t("backupOff")) }
            } else {
                Muted(b.t("backupHint"))
                Secret(password, "backupPassword") { password = it }
                Secret(again, "backupAgain") { again = it }
                Button({ create.launch("BUDget backup.json") }, wide, enabled = !busy && password.length >= LockedFile.MIN_PASSWORD && password == again) { Text(b.t("backupPick")) }
            }
            OutlinedButton({ open.launch(arrayOf("application/json", "application/octet-stream", "text/plain")) }, wide, enabled = !busy) { Text(b.t("backupRestore")) }
        }
        if (message.isNotEmpty()) Text(message)
    }
}
