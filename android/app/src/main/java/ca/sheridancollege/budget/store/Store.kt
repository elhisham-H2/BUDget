package ca.sheridancollege.budget.store

import ca.sheridancollege.budget.core.Data
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.Rec
import ca.sheridancollege.budget.core.Values

data class StoreState(val ready: Boolean, val profile: Rec?, val data: Data, val pending: Boolean, val offline: Boolean)
class NewRecord(val id: String, val values: Values)

/** Writes return at once and sync in the background. Failures go to `onError`. */
interface Store {
    val uid: String
    val onDevice: Boolean
    fun subscribe(onState: (StoreState) -> Unit, onError: (Throwable) -> Unit)
    fun unsubscribe()
    fun createProfile(values: Values)
    fun updateProfile(changes: Values)
    fun create(kind: Kind, records: List<NewRecord>)
    fun update(kind: Kind, id: String, changes: Values)
    fun setDeleted(kind: Kind, id: String, deleted: Boolean)
    /** Signs out and clears this account's copy from the phone. Device mode keeps its data. */
    suspend fun leave()
    suspend fun deleteEverything(password: String)
}
