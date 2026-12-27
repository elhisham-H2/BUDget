package ca.sheridancollege.budget.store

import android.content.Context
import android.util.AtomicFile
import ca.sheridancollege.budget.core.Data
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.Rec
import ca.sheridancollege.budget.core.Values
import ca.sheridancollege.budget.core.nowIso
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

internal fun toRec(o: JSONObject) = Rec(o.keys().asSequence().associateWith { k ->
    when (val x = o.get(k)) { JSONObject.NULL -> null; is Int -> x.toLong(); else -> x }
})
internal fun toJson(r: Rec) = JSONObject().apply { r.v.forEach { (k, x) -> put(k, x ?: JSONObject.NULL) } }

/** Keeps everything in one private file on this phone. Useful for trying the app without an account. */
class DeviceStore(context: Context) : Store {
    private class Saved(val uid: String, val profile: Rec?, val data: Data)

    private val file = AtomicFile(File(context.filesDir, "budget-device.json"))
    private var saved = read()
    private var onState: (StoreState) -> Unit = {}
    private var onError: (Throwable) -> Unit = {}

    override val uid get() = saved.uid
    override val onDevice = true

    private fun read(): Saved {
        if (!file.baseFile.exists()) return Saved("device-${UUID.randomUUID()}", null, Data())
        val json = JSONObject(file.readFully().decodeToString())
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
            val out = file.startWrite()
            try { out.write(json.toString().toByteArray()); file.finishWrite(out) } catch (e: Exception) { file.failWrite(out); throw e }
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
}
