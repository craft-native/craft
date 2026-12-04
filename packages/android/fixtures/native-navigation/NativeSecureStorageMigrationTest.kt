package dev.craft.navigationtest

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.util.UUID
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Secure values written by Craft v0.0.565, which stored "craft_secure_prefs"
 * through androidx EncryptedSharedPreferences, survive the move to
 * CraftSecurePreferences: the session token above all, or every signed-in
 * person is signed out by the update. Each test seeds that exact format with
 * the library v0.0.565 used, in a file of its own.
 */
@RunWith(AndroidJUnit4::class)
class NativeSecureStorageMigrationTest {
    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext

    private fun fixture(test: (String) -> Unit) {
        val name = "craft_secure_migration_${UUID.randomUUID()}"
        try { test(name) }
        finally {
            context.deleteSharedPreferences(name)
            context.deleteSharedPreferences("${name}__craft_migration")
        }
    }

    /** What v0.0.565 opened: the same file, master key and schemes. */
    private fun legacy(name: String): SharedPreferences = EncryptedSharedPreferences.create(
        context,
        name,
        MasterKey.Builder(context).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
    )

    private fun raw(name: String) = context.getSharedPreferences(name, Context.MODE_PRIVATE).all.keys

    private fun assertOnlyCurrentFormat(name: String) {
        val leftovers = raw(name).filterNot { it.startsWith("k1:") || it.startsWith("n1:") }
        assertTrue("v0.0.565 entries left behind: $leftovers", leftovers.isEmpty())
    }

    @Test fun valuesStoredByVersion565SurviveTheUpgradeAndTheOldEntriesGo() = fixture { name ->
        assertTrue(legacy(name).edit()
            .putString("auth.token", "token-565")
            .putString("empty", "")
            .putInt("count", 7)
            .putBoolean("flag", true)
            .putStringSet("set", mutableSetOf("a", "b"))
            .commit())
        assertTrue(raw(name).contains("__androidx_security_crypto_encrypted_prefs_key_keyset__"))

        val secure = CraftSecurePreferences.create(context, name)
        assertEquals("token-565", secure.getString("auth.token", null))
        assertEquals("", secure.getString("empty", null))
        assertEquals(7, secure.getInt("count", 0))
        assertTrue(secure.getBoolean("flag", false))
        assertEquals(setOf("a", "b"), secure.getStringSet("set", null))
        assertOnlyCurrentFormat(name)

        // Idempotent: a second open (another host, the next launch) changes nothing.
        val again = CraftSecurePreferences.create(context, name)
        assertEquals("token-565", again.getString("auth.token", null))
        assertEquals(5, again.all.size)
        assertOnlyCurrentFormat(name)
    }

    @Test fun aValueWrittenSinceIsNotOverwrittenByTheOldOne() = fixture { name ->
        // A build after v0.0.565 already wrote the token in the new format...
        assertTrue(CraftSecurePreferences.create(context, name).edit().putString("auth.token", "token-new").commit())
        // ...and the same file still holds v0.0.565's entries.
        assertTrue(legacy(name).edit().putString("auth.token", "token-565").putString("theme", "dark").commit())

        val secure = CraftSecurePreferences.create(context, name)
        assertEquals("token-new", secure.getString("auth.token", null))
        assertEquals("dark", secure.getString("theme", null))
        assertOnlyCurrentFormat(name)
    }

    @Test fun aKeyRemovedBeforeTheOldValuesAreCarriedOverStaysRemoved() = fixture { name ->
        val open = CraftSecurePreferences.create(context, name)
        assertTrue(legacy(name).edit().putString("auth.token", "token-565").putString("theme", "dark").commit())
        // A sign-out while the old entries are still in the file.
        assertTrue(open.edit().remove("auth.token").commit())

        val secure = CraftSecurePreferences.create(context, name)
        assertNull("a sign-out must not be undone by the migration", secure.getString("auth.token", null))
        assertEquals("dark", secure.getString("theme", null))
        assertOnlyCurrentFormat(name)
    }

    @Test fun removeAndClearLeaveNothingOfEitherFormat() = fixture { name ->
        assertTrue(legacy(name).edit().putString("auth.token", "token-565").putString("theme", "dark").commit())
        val secure = CraftSecurePreferences.create(context, name)
        assertTrue(secure.edit().remove("auth.token").commit())
        assertNull(secure.getString("auth.token", null))
        assertNull(CraftSecurePreferences.create(context, name).getString("auth.token", null))
        assertOnlyCurrentFormat(name)

        assertTrue(secure.edit().clear().commit())
        assertTrue(raw(name).isEmpty())
        assertTrue(CraftSecurePreferences.create(context, name).all.isEmpty())
    }
}
