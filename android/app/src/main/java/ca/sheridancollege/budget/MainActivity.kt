package ca.sheridancollege.budget

import android.content.Intent
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_WEAK
import android.hardware.biometrics.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.annotation.RequiresApi
import ca.sheridancollege.budget.ui.App

class MainActivity : ComponentActivity() {
    private val model get() = (application as BudgetApplication).model

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) follow(intent)
        setContent { App(model, this) }
    }
    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); follow(intent) }
    private fun follow(intent: Intent?) { if (intent?.getStringExtra("open") == "log") { model.wantsLog = true; intent.removeExtra("open") } }
    override fun onStart() { super.onStart(); model.started() }
    override fun onStop() { model.stopped(); super.onStop() }

    /** Hides the budget from screenshots and the recent apps screen while the lock is on. */
    fun hidePreview(hide: Boolean) {
        if (hide) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE) else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    /** The lock uses the phone's own screen, which needs Android 11 or later. */
    val lockSupported = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R
    fun canLock() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
        getSystemService(BiometricManager::class.java).canAuthenticate(BIOMETRIC_WEAK or DEVICE_CREDENTIAL) == BiometricManager.BIOMETRIC_SUCCESS

    fun unlock() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R || !canLock()) {
            // The screen lock was removed from the phone, so there's nothing left to check against.
            model.changeLock(false)
            model.locked = false
        } else if (!model.unlocking) prompt()
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun prompt() {
        model.unlocking = true
        BiometricPrompt.Builder(this).setTitle(model.t("unlock")).setAllowedAuthenticators(BIOMETRIC_WEAK or DEVICE_CREDENTIAL).build()
            .authenticate(CancellationSignal(), mainExecutor, object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) { model.unlocking = false; model.locked = false }
                override fun onAuthenticationError(code: Int, message: CharSequence) { model.unlocking = false }
            })
    }
}
