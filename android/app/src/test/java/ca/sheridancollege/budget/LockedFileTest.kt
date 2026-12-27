package ca.sheridancollege.budget

import ca.sheridancollege.budget.core.LockedFile
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LockedFileTest {
    /** The iPhone app has the same test, so the two always use one format. */
    @Test fun opensTheSharedFile() {
        val shared = """{"createdAt":"2027-01-01T00:00:00Z","format":"h2-encrypted-backup","iterations":1000,"kdf":"pbkdf2","salt":"AAECAwQFBgcICQoLDA0ODw==","sealed":"AAECAwQFBgcICQoLgweofkLPs8UwhHDHuiomX1nFjKd/4Fwk9nGSZjB3mdGeUA==","version":1}"""
        val plain = """{"hello":"BUDget"}"""
        assertEquals(plain, LockedFile.open(shared, "made-up-password")!!.decodeToString())
        assertEquals(plain, LockedFile.open(shared.replace("/", "\\/"), "made-up-password")!!.decodeToString())
        assertNull(LockedFile.open(shared, "wrong-password"))
    }

    @Test fun locksAndOpens() {
        val file = LockedFile.seal("Groceries".toByteArray(), "made-up-password")
        assertEquals("Groceries", LockedFile.open(file, "made-up-password")!!.decodeToString())
        assertNull(LockedFile.open(file, "made-up-passwore"))
        assertNull(LockedFile.open("not a backup", "made-up-password"))
    }
}
