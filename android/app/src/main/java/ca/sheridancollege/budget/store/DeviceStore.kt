package ca.sheridancollege.budget.store

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import ca.sheridancollege.budget.core.Data
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.Rec
import ca.sheridancollege.budget.core.Values
import ca.sheridancollege.budget.core.nowIso
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.util.Base64
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal fun toRec(o: JSONObject) = Rec(o.keys().asSequence().associateWith { k ->
    when (val x = o.get(k)) { JSONObject.NULL -> null; is Int -> x.toLong(); else -> x }
})
internal fun toJson(r: Rec) = JSONObject().apply { r.v.forEach { (k, x) -> put(k, x ?: JSONObject.NULL) } }

/** Keeps everything sealed with Android Keystore AES-256-GCM in a private file on this phone. */
class DeviceStore(context: Context) : Store {
    private class Saved(val uid: String, val profile: Rec?, val data: Data)

    private val file = AtomicFile(File(context.filesDir, "budget-device.json"))
    private var saved = read()
    private var onState: (StoreState) -> Unit = {}
    private var onError: (Throwable) -> Unit = {}

    override val uid get() = saved.uid
    override val onDevice = true

    private fun storeKey(): SecretKey {
        val ks = KeyStore.getInstance(KEYSTORE_PROVIDER).apply { load(null) }
        (ks.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        val spec = KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE_PROVIDER).apply { init(spec) }.generateKey()
    }

    private fun sealBytes(plain: ByteArray): ByteArray {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, storeKey()) }
        val iv = cipher.iv
        val encrypted = cipher.doFinal(plain)
        return (ENVELOPE_PREFIX + Base64.getEncoder().encodeToString(iv + encrypted)).encodeToByteArray()
    }

    private fun openBytes(raw: ByteArray): String {
        val text = raw.decodeToString()
        if (!text.startsWith(ENVELOPE_PREFIX)) return text
        val payload = Base64.getDecoder().decode(text.removePrefix(ENVELOPE_PREFIX))
        val iv = payload.copyOfRange(0, GCM_IV_LENGTH)
        val cipherText = payload.copyOfRange(GCM_IV_LENGTH, payload.size)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.DECRYPT_MODE, storeKey(), GCMParameterSpec(128, iv))
        }
        return cipher.doFinal(cipherText).decodeToString()
    }

    private fun read(): Saved {
        if (!file.baseFile.exists()) return Saved("device-${UUID.randomUUID()}", null, Data())
        val decoded = openBytes(file.readFully())
        val json = JSONObject(decoded)
        return Saved(
            json.getString("uid"), json.optJSONObject("profile")?.let(::toRec),
            Data(Kind.entries.associateWith { k -> json.optJSONArray(k.key)?.let { a -> List(a.length()) { toRec(a.getJSONObject(it)) } } ?: emptyList() }),
        )
    }

    private fun emit() = onState(StoreState(ready = true, saved.profile, saved.data, pending = false, offline = false))

    private fun commit(profile: Rec? = saved.profile, data: Data = saved.data) {
        try {
            val json = JSONObject().put("uid", saved.uid)
            profile?.let { json.put("profile", toJson(it)) }
            for (k in Kind.entries) json.put(k.key, JSONArray(data[k].map(::toJson)))
            val sealed = sealBytes(json.toString().encodeToByteArray())
            val out = file.startWrite()
            try { out.write(sealed); file.finishWrite(out) } catch (e: Exception) { file.failWrite(out); throw e }
            saved = Saved(saved.uid, profile, data)
            emit()
        } catch (e: Exception) { onError(e) }
    }

    override fun subscribe(onState: (StoreState) -> Unit, onError: (Throwable) -> Unit) { this.onState = onState; this.onError = onError; emit() }
    override fun unsubscribe() { onState = {}; onError = {} }

    override fun createProfile(values: Values) = commit(profile = Rec(values + mapOf("schemaVersion" to 1L, "createdAt" to nowIso(), "updatedAt" to nowIso())))
    override fun updateProfile(changes: Values) = commit(profile = saved.profile?.let { Rec(it.v + changes + ("updatedAt" to nowIso())) })
    override fun create(kind: Kind, records: List<NewRecord>) = commit(data = saved.data.with(kind, saved.data[kind] + records.map {
        Rec(it.values + mapOf("id" to it.id, "schemaVersion" to 1L, "createdAt" to nowIso(), "updatedAt" to nowIso(), "deletedAt" to null))
    }))
    override fun update(kind: Kind, id: String, changes: Values) = commit(data = saved.data.with(kind, saved.data[kind].map {
        if (it.id == id) Rec(it.v + changes + ("updatedAt" to nowIso())) else it
    }))
    override fun setDeleted(kind: Kind, id: String, deleted: Boolean) = update(kind, id, mapOf("deletedAt" to if (deleted) nowIso() else null))

    override suspend fun leave() = Unit
    override suspend fun deleteEverything(password: String) { file.delete(); saved = read() }

    private companion object {
        const val KEYSTORE_PROVIDER = "AndroidKeyStore"
        const val KEY_ALIAS = "ca.sheridancollege.budget.device.store"
        const val ENVELOPE_PREFIX = "H2A1:"
        const val GCM_IV_LENGTH = 12
    }
}
