package ca.sheridancollege.budget.store

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.LockedFile
import ca.sheridancollege.budget.core.Rec
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** A problem to show the person. `key` is a word in Words.kt. */
class BackupProblem(val key: String) : Exception(key)

/**
 * Keeps a locked copy of the budget in one file the person picks, such as one in Google Drive.
 * It's encrypted before it leaves the phone. Drive only lets apps write to a chosen file, not a folder.
 */
class Backup(private val context: Context, private val prefs: SharedPreferences) {
    private val access = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION

    val isOn get() = prefs.contains(FILE)
    val lastSaved get() = prefs.getLong(DATE, 0)
    fun isDue(now: Long = System.currentTimeMillis()) = isOn && now - lastSaved > 3_600_000

    fun turnOn(file: Uri, password: String) {
        context.contentResolver.takePersistableUriPermission(file, access)
        prefs.edit().putString(FILE, file.toString()).putString(SECRET, hide(password)).remove(DATE).apply()
    }

    /** Forgets the file & password. The file itself stays where it is. */
    fun turnOff() {
        prefs.getString(FILE, null)?.let { runCatching { context.contentResolver.releasePersistableUriPermission(Uri.parse(it), access) } }
        prefs.edit().remove(FILE).remove(SECRET).remove(DATE).apply()
    }

    suspend fun save(state: StoreState) = withContext(Dispatchers.IO) {
        val file = prefs.getString(FILE, null)?.let(Uri::parse) ?: throw BackupProblem("backupFailed")
        // A budget that was just erased must never replace a good backup.
        if (!state.ready || Kind.entries.all { state.data.live(it).isEmpty() }) throw BackupProblem("backupEmpty")
        val json = JSONObject().put("app", APP).put("profile", toJson(state.profile ?: throw BackupProblem("backupEmpty")))
        for (kind in Kind.entries) json.put(kind.key, JSONArray(state.data.live(kind).map(::toJson)))
        try {
            val locked = LockedFile.seal(json.toString().toByteArray(), show(prefs.getString(SECRET, null)!!)).toByteArray()
            context.contentResolver.openOutputStream(file, "wt")!!.use { it.write(locked) }
        } catch (_: Exception) { throw BackupProblem("backupFailed") }
        prefs.edit().putLong(DATE, System.currentTimeMillis()).apply()
    }

    suspend fun read(file: Uri, password: String): JSONObject = withContext(Dispatchers.IO) {
        val text = try {
            context.contentResolver.openInputStream(file)!!.use { it.readBytes().decodeToString() }
        } catch (_: Exception) { throw BackupProblem("backupFailed") }
        val plain = LockedFile.open(text, password) ?: throw BackupProblem("backupWrong")
        runCatching { JSONObject(plain.decodeToString()) }.getOrNull()?.takeIf { it.optString("app") in APPS } ?: throw BackupProblem("backupOther")
    }

    /** Puts back everything in the backup. Anything added since then stays. */
    fun restore(json: JSONObject, store: Store, state: StoreState) {
        if (toRec(json.getJSONObject("profile")).s("currency") != state.profile?.s("currency")) throw BackupProblem("backupCurrency")
        for (kind in Kind.entries) {
            val list = json.optJSONArray(kind.key) ?: continue
            val saved = List(list.length()) { toRec(list.getJSONObject(it)) }
            val current = state.data[kind].associateBy { it.id }
            val missing = saved.filter { it.id !in current }.map { NewRecord(it.id, it.v - MANAGED) }
            if (missing.isNotEmpty()) store.create(kind, missing)
            for (record in saved) {
                val now = current[record.id] ?: continue
                if (!now.live) store.setDeleted(kind, record.id, false)
                if (now.v - MANAGED != record.v - MANAGED) store.update(kind, record.id, record.v - MANAGED)
            }
        }
    }

    // The password is kept with a key that never leaves this phone's secure storage.
    private fun key(): SecretKey {
        val keys = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keys.getKey(APP, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(
                KeyGenParameterSpec.Builder(APP, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).setKeySize(256).build(),
            )
        }.generateKey()
    }
    private fun hide(text: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) }
        return Base64.encodeToString(cipher.iv + cipher.doFinal(text.toByteArray()), Base64.NO_WRAP)
    }
    private fun show(text: String): String {
        val bytes = Base64.decode(text, Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes, 0, 12)) }
        return cipher.doFinal(bytes, 12, bytes.size - 12).decodeToString()
    }

    private companion object {
        const val APP = "budget-android"
        /** The website keeps records in the same shape, so each can open the other's backup. */
        val APPS = listOf(APP, "budget-web")
        const val FILE = "backupFile"
        const val SECRET = "backupSecret"
        const val DATE = "backupDate"
        /** The store sets these itself. */
        val MANAGED = setOf("id", "schemaVersion", "createdAt", "updatedAt", "deletedAt")
    }
}
