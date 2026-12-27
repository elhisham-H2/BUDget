package ca.sheridancollege.budget.store

import android.content.Context
import ca.sheridancollege.budget.BuildConfig
import ca.sheridancollege.budget.core.Data
import ca.sheridancollege.budget.core.Kind
import ca.sheridancollege.budget.core.Rec
import ca.sheridancollege.budget.core.TIMESTAMPS
import ca.sheridancollege.budget.core.Values
import com.google.android.gms.tasks.Task
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseNetworkException
import com.google.firebase.FirebaseOptions
import com.google.firebase.FirebaseTooManyRequestsException
import com.google.firebase.Timestamp
import com.google.firebase.auth.EmailAuthProvider
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseAuthInvalidCredentialsException
import com.google.firebase.auth.FirebaseAuthInvalidUserException
import com.google.firebase.auth.FirebaseAuthUserCollisionException
import com.google.firebase.auth.FirebaseAuthWeakPasswordException
import com.google.firebase.auth.FirebaseUser
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import com.google.firebase.firestore.ListenerRegistration
import com.google.firebase.firestore.MetadataChanges
import com.google.firebase.firestore.SnapshotMetadata
import com.google.firebase.firestore.Source
import kotlinx.coroutines.tasks.await
import java.io.IOException
import java.time.Instant
import java.util.Date

/** Connects to Firebase with the settings from android/local.properties, or to the local emulators. */
object Cloud {
    private val emulators = BuildConfig.USE_EMULATORS
    val available = emulators || listOf(BuildConfig.FIREBASE_API_KEY, BuildConfig.FIREBASE_PROJECT_ID, BuildConfig.FIREBASE_APP_ID).all { it.isNotBlank() }
    private lateinit var app: FirebaseApp
    val auth: FirebaseAuth by lazy { FirebaseAuth.getInstance(app).also { if (emulators) it.useEmulator("10.0.2.2", 9099) } }

    fun start(context: Context) {
        if (!available) return
        val options = FirebaseOptions.Builder()
        if (emulators) options.setApiKey("demo").setProjectId("demo-budget").setApplicationId("1:1:android:1")
        else options.setApiKey(BuildConfig.FIREBASE_API_KEY).setProjectId(BuildConfig.FIREBASE_PROJECT_ID).setApplicationId(BuildConfig.FIREBASE_APP_ID)
        app = FirebaseApp.initializeApp(context, options.build())
    }
    /** Offline storage is on by default. A new instance is needed after each sign-out. */
    private var configured: FirebaseFirestore? = null
    fun firestore(): FirebaseFirestore = FirebaseFirestore.getInstance(app).also {
        if (emulators && it !== configured) it.useEmulator("10.0.2.2", 8080)
        configured = it
    }
}

/** Records this app doesn't show yet. Deleting an account must still erase them. */
private val WEB_ONLY = listOf("jobs", "payEntries", "taxCosts", "freeTrials", "receipts")

class CloudStore(private val user: FirebaseUser) : Store {
    private val db = Cloud.firestore()
    private val root = db.collection("users").document(user.uid)
    private var stops = emptyList<ListenerRegistration>()
    private var onError: (Throwable) -> Unit = {}

    override val uid: String = user.uid
    override val onDevice = false

    private fun at(kind: Kind, id: String) = root.collection(kind.key).document(id)
    private fun send(task: Task<Void>) { task.addOnFailureListener { onError(it) } }

    // Estimates matter: a record deleted offline would otherwise read as deletedAt: null and reappear.
    private fun read(d: DocumentSnapshot) = Rec(d.getData(DocumentSnapshot.ServerTimestampBehavior.ESTIMATE).orEmpty()
        .mapValues { (_, x) -> if (x is Timestamp) x.toDate().toInstant().toString() else x } + ("id" to d.id))
    private fun toServer(values: Values) = values.mapValues { (k, x) -> if (k in TIMESTAMPS && x is String) Timestamp(Date.from(Instant.parse(x))) else x }

    override fun subscribe(onState: (StoreState) -> Unit, onError: (Throwable) -> Unit) {
        this.onError = onError
        val seen = mutableSetOf<String>()
        val waiting = mutableSetOf<String>()
        val cached = mutableSetOf<String>()
        var profile: Rec? = null
        var data = Data()
        fun note(key: String, meta: SnapshotMetadata) {
            seen.add(key)
            if (meta.hasPendingWrites()) waiting.add(key) else waiting.remove(key)
            if (meta.isFromCache) cached.add(key) else cached.remove(key)
            // A missing profile is only certain once the server has answered.
            val ready = seen.size == Kind.entries.size + 1 && (profile != null || "profile" !in cached)
            onState(StoreState(ready, profile, data, pending = waiting.isNotEmpty(), offline = cached.isNotEmpty()))
        }
        stops = listOf(root.addSnapshotListener(MetadataChanges.INCLUDE) { s, e ->
            if (e != null) onError(e)
            if (s != null) { profile = if (s.exists()) read(s) else null; note("profile", s.metadata) }
        }) + Kind.entries.map { kind ->
            root.collection(kind.key).addSnapshotListener(MetadataChanges.INCLUDE) { s, e ->
                if (e != null) onError(e)
                if (s != null) { data = data.with(kind, s.documents.map(::read)); note(kind.key, s.metadata) }
            }
        }
    }
    override fun unsubscribe() { stops.forEach { it.remove() }; stops = emptyList(); onError = {} }

    private val now get() = FieldValue.serverTimestamp()
    override fun createProfile(values: Values) = send(root.set(values + mapOf("schemaVersion" to 1L, "createdAt" to now, "updatedAt" to now)))
    override fun updateProfile(changes: Values) = send(root.update(changes + ("updatedAt" to now)))
    override fun create(kind: Kind, records: List<NewRecord>) = records.chunked(200).forEach { part ->
        val batch = db.batch()
        for (r in part) batch.set(at(kind, r.id), toServer(r.values) + mapOf("schemaVersion" to 1L, "createdAt" to now, "updatedAt" to now, "deletedAt" to null))
        send(batch.commit())
    }
    override fun update(kind: Kind, id: String, changes: Values) = send(at(kind, id).update(toServer(changes) + ("updatedAt" to now)))
    override fun setDeleted(kind: Kind, id: String, deleted: Boolean) =
        send(at(kind, id).update(mapOf("deletedAt" to if (deleted) now else null, "updatedAt" to now)))

    private suspend fun clear() { db.terminate().await(); db.clearPersistence().await() }

    override suspend fun leave() { unsubscribe(); Cloud.auth.signOut(); clear() }

    override suspend fun deleteEverything(password: String) {
        user.reauthenticate(EmailAuthProvider.getCredential(user.email!!, password)).await()
        for (name in Kind.entries.map { it.key } + WEB_ONLY) {
            for (part in root.collection(name).get(Source.SERVER).await().documents.chunked(400)) {
                val batch = db.batch()
                part.forEach { batch.delete(it.reference) }
                batch.commit().await()
            }
        }
        unsubscribe()
        root.delete().await()
        user.delete().await()
        clear()
    }
}

/** The message key for a failure. */
fun errorKey(e: Throwable): String = when (e) {
    is FirebaseAuthWeakPasswordException -> "weak"
    is FirebaseAuthInvalidCredentialsException, is FirebaseAuthInvalidUserException -> "badLogin"
    is FirebaseAuthUserCollisionException -> "emailUsed"
    is FirebaseNetworkException -> "network_"
    is FirebaseTooManyRequestsException -> "tooMany"
    is FirebaseFirestoreException -> when (e.code) {
        FirebaseFirestoreException.Code.PERMISSION_DENIED -> "denied"
        FirebaseFirestoreException.Code.UNAVAILABLE -> "network_"
        else -> "failed"
    }
    is IOException -> "storageFull"
    else -> "failed"
}
