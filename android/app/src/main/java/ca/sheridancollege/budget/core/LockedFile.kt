package ca.sheridancollege.budget.core

import java.security.GeneralSecurityException
import java.security.SecureRandom
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/** The same locked file as the iPhone app: AES-256-GCM with a key made from the backup password. */
object LockedFile {
    const val MIN_PASSWORD = 8
    private const val FORMAT = "h2-encrypted-backup"
    private const val ITERATIONS = 210_000
    private const val NONCE = 12

    fun seal(plain: ByteArray, password: String): String {
        require(password.length >= MIN_PASSWORD)
        val salt = ByteArray(16).also(SecureRandom()::nextBytes)
        val nonce = ByteArray(NONCE).also(SecureRandom()::nextBytes)
        val sealed = nonce + cipher(Cipher.ENCRYPT_MODE, password, salt, ITERATIONS, nonce).doFinal(plain)
        val base64 = Base64.getEncoder()
        return """{"createdAt":"${Instant.now().truncatedTo(ChronoUnit.SECONDS)}","format":"$FORMAT","iterations":$ITERATIONS,"kdf":"pbkdf2-sha512",""" +
            """"salt":"${base64.encodeToString(salt)}","sealed":"${base64.encodeToString(sealed)}","version":1}"""
    }

    /** Null when the password is wrong, or the file isn't a backup or was changed. */
    fun open(text: String, password: String): ByteArray? {
        if (field(text, "format") != FORMAT) return null
        val iterations = Regex("\"iterations\"\\s*:\\s*(\\d{1,8})").find(text)?.groupValues?.get(1)?.toInt()?.takeIf { it in 1..5_000_000 } ?: return null
        return try {
            val salt = Base64.getDecoder().decode(field(text, "salt") ?: return null)
            val sealed = Base64.getDecoder().decode(field(text, "sealed") ?: return null)
            if (sealed.size <= NONCE) return null
            cipher(Cipher.DECRYPT_MODE, password, salt, iterations, sealed.copyOf(NONCE)).doFinal(sealed, NONCE, sealed.size - NONCE)
        } catch (_: GeneralSecurityException) { null } catch (_: IllegalArgumentException) { null }
    }

    /** These fields never hold quotes. Apple writes "/" as "\/". */
    private fun field(text: String, name: String) = Regex("\"$name\"\\s*:\\s*\"([^\"]*)\"").find(text)?.groupValues?.get(1)?.replace("\\/", "/")

    private fun cipher(mode: Int, password: String, salt: ByteArray, iterations: Int, nonce: ByteArray): Cipher {
        val key = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA512").generateSecret(PBEKeySpec(password.toCharArray(), salt, iterations, 256)).encoded
        return Cipher.getInstance("AES/GCM/NoPadding").apply { init(mode, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce)) }
    }
}
