package ca.sheridancollege.budget.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.autofill.ContentType
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentType
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import ca.sheridancollege.budget.AppModel
import ca.sheridancollege.budget.Notice
import ca.sheridancollege.budget.R
import ca.sheridancollege.budget.core.CURRENCIES
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.store.Cloud
import ca.sheridancollege.budget.store.NewRecord
import ca.sheridancollege.budget.store.Store
import ca.sheridancollege.budget.store.errorKey
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import java.time.ZoneId
import java.util.UUID

@Composable
private fun StartPage(model: AppModel, onLanguage: () -> Unit, content: @Composable ColumnScope.() -> Unit) = Column(
    Modifier.fillMaxSize().safeDrawingPadding().imePadding().verticalScroll(rememberScrollState()).padding(24.dp),
    Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally,
) {
    Quiet(if (model.arabic) "English" else "العربية", onClick = onLanguage)
    Column(Modifier.widthIn(max = 460.dp), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally, content)
}

@Composable
fun Welcome(model: AppModel) = StartPage(model, { model.changeLanguage(!model.arabic) }) {
    val t = model::t
    var creating by rememberSaveable { mutableStateOf(false) }
    var email by rememberSaveable { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var message by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    fun run(done: String = "", work: suspend () -> Unit) {
        busy = true; message = ""
        scope.launch {
            try { work(); message = done } catch (e: CancellationException) { throw e } catch (e: Exception) { message = t(errorKey(e)) } finally { busy = false }
        }
    }
    Image(painterResource(R.drawable.ic_logo), null, Modifier.size(84.dp))
    Text("BUDget", style = MaterialTheme.typography.headlineLarge, fontWeight = FontWeight.Bold)
    Text(t("tagline"), textAlign = TextAlign.Center)
    if (!Cloud.available) Muted(t("cloudOff")) else {
        OutlinedTextField(
            email, { email = it }, Modifier.fillMaxWidth().semantics { contentType = ContentType.EmailAddress }, label = { Text(t("email")) }, singleLine = true,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email),
        )
        OutlinedTextField(
            password, { password = it }, Modifier.fillMaxWidth().semantics { contentType = if (creating) ContentType.NewPassword else ContentType.Password },
            label = { Text(t("password")) }, singleLine = true, visualTransformation = PasswordVisualTransformation(),
            supportingText = if (creating) { { Text(t("weak")) } } else null, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
        )
        if (message.isNotEmpty()) Text(message, color = MaterialTheme.colorScheme.error)
        Button({
            if (creating && password.length < 10) message = t("weak") else run {
                if (creating) Cloud.auth.createUserWithEmailAndPassword(email.trim(), password).await() else Cloud.auth.signInWithEmailAndPassword(email.trim(), password).await()
            }
        }, Modifier.fillMaxWidth(), enabled = !busy && email.isNotBlank() && password.isNotEmpty()) { Text(t(if (creating) "signUp" else "signIn")) }
        Quiet(t(if (creating) "haveAccount" else "needAccount")) { creating = !creating; message = "" }
        if (!creating) TextButton({
            // Doesn't say whether the email has an account.
            run(t("resetSent")) { try { Cloud.auth.sendPasswordResetEmail(email.trim()).await() } catch (e: Exception) { if (errorKey(e) != "badLogin") throw e } }
        }, enabled = email.isNotBlank() && !busy) { Text(t("forgot")) }
    }
    OutlinedButton(model::useDevice, enabled = !busy) { Text(t("tryDevice")) }
    Muted(t("deviceNote"))
}

@Composable
fun Onboarding(model: AppModel, store: Store) = StartPage(model, { model.changeLanguage(!model.arabic) }) {
    val t = model::t
    var name by rememberSaveable { mutableStateOf("") }
    var currency by rememberSaveable { mutableStateOf("CAD") }
    var day by rememberSaveable { mutableIntStateOf(1) }
    var starter by rememberSaveable { mutableStateOf(true) }
    val scope = rememberCoroutineScope()
    Text(t("setUp"), style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
    OutlinedTextField(name, { name = it.take(80) }, Modifier.fillMaxWidth(), label = { Text(t("yourName")) }, singleLine = true)
    Choice(t("currency"), currency, CURRENCIES.keys.map { it to it }, Modifier.fillMaxWidth()) { currency = it }
    Muted(t("currencyFixed"), Modifier.fillMaxWidth())
    Choice(t("cycleStartDay"), "$day", (1..28).map { "$it" to "$it" }, Modifier.fillMaxWidth()) { day = it.toInt() }
    Muted(t("cycleHint"), Modifier.fillMaxWidth())
    Row(Modifier.fillMaxWidth().toggleable(starter, role = Role.Checkbox) { starter = it }.padding(vertical = 12.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Checkbox(starter, null); Text(t("starter"))
    }
    Button({
        store.createProfile(mapOf(
            "displayName" to name.trim(), "currency" to currency, "currencyExponent" to CURRENCIES.getValue(currency).toLong(), "cycleStartDay" to day.toLong(),
            "language" to if (model.arabic) "ar" else "en", "manualAssetsMinor" to 0L, "timeZone" to ZoneId.systemDefault().id,
        ))
        val colors = listOf("7C3AED", "16A34A", "EA580C", "2563EB", "CA8A04", "DB2777")
        if (starter) store.create(Kind.CATEGORIES, t("starterNames").split(",").mapIndexed { i, n ->
            NewRecord(UUID.randomUUID().toString(), mapOf("name" to n, "limitMinor" to 0L, "color" to colors[i], "icon" to "tag", "isEssential" to (i < 2 || i == 4)))
        })
    }, Modifier.fillMaxWidth(), enabled = name.isNotBlank()) { Text(t("start")) }
    Quiet(t(if (store.onDevice) "switchMode" else "signOut")) {
        scope.launch { try { model.leave { it.leave() } } catch (e: CancellationException) { throw e } catch (e: Exception) { model.notice = Notice(t(errorKey(e))) } }
    }
}
