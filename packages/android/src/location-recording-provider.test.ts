import { describe, expect, it } from 'bun:test'
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { init } from './index'
import { runKotlinFixture } from './testing'

const TEMPLATES_DIR = join(import.meta.dir, '..', 'templates')

function extractLocationStoreBody(): string {
  const source = readFileSync(join(TEMPLATES_DIR, 'LocationRecordingService.kt.template'), 'utf8')
  const start = source.indexOf('class CraftRecordingException(')
  const end = source.indexOf('\nclass LocationRecordingService : Service()')
  if (start === -1 || end === -1 || end <= start) {
    throw new Error('Could not locate CraftLocationRecordingStore in LocationRecordingService.kt.template')
  }
  return source
    .slice(start, end)
    .replaceAll('android.content.SharedPreferences.Editor', 'SharedPreferences.Editor')
    .replaceAll('android.location.Location', 'Location')
    .replaceAll('android.util.Log.w', 'Log.w')
}

describe('Android location recording fused provider availability (#637)', () => {
  it('rejects startRecording and resumeRecording with POSITION_UNAVAILABLE before mutating state or starting the service', async () => {
    const storeCode = extractLocationStoreBody()
    const kotlin = `
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

object Manifest {
    object permission {
        const val ACCESS_FINE_LOCATION = "android.permission.ACCESS_FINE_LOCATION"
        const val ACCESS_COARSE_LOCATION = "android.permission.ACCESS_COARSE_LOCATION"
    }
}

object PackageManager {
    const val PERMISSION_GRANTED = 0
    const val PERMISSION_DENIED = -1
}

object ConnectionResult {
    const val SUCCESS = 0
    const val SERVICE_MISSING = 1
}

class GoogleApiAvailability {
    var status: Int = ConnectionResult.SUCCESS
    var throwOnCheck: Boolean = false
    fun isGooglePlayServicesAvailable(@Suppress("UNUSED_PARAMETER") context: Context): Int {
        if (throwOnCheck) throw IllegalStateException("Play services unavailable")
        return status
    }
    companion object {
        val shared = GoogleApiAvailability()
        fun getInstance(): GoogleApiAvailability = shared
    }
}

object Log {
    fun w(@Suppress("UNUSED_PARAMETER") tag: String, @Suppress("UNUSED_PARAMETER") message: String, @Suppress("UNUSED_PARAMETER") error: Throwable? = null) {}
}

class PowerManager(val isPowerSaveMode: Boolean = false)

object BatteryManager {
    const val EXTRA_LEVEL = "level"
    const val EXTRA_SCALE = "scale"
    const val EXTRA_PLUGGED = "plugged"
}

class IntentFilter(@Suppress("UNUSED_PARAMETER") action: String)

class Intent(
    @Suppress("UNUSED_PARAMETER") val context: Context? = null,
    @Suppress("UNUSED_PARAMETER") val target: Class<*>? = null,
) {
    var action: String? = null
    val extras = mutableMapOf<String, Any?>()
    fun setAction(value: String): Intent { action = value; return this }
    fun putExtra(key: String, value: String?): Intent { extras[key] = value; return this }
    fun getIntExtra(@Suppress("UNUSED_PARAMETER") key: String, default: Int): Int = default
    companion object {
        const val ACTION_BATTERY_CHANGED = "android.intent.action.BATTERY_CHANGED"
    }
}

class Location(@Suppress("UNUSED_PARAMETER") val provider: String) {
    var latitude: Double = 0.0
    var longitude: Double = 0.0
    var accuracy: Float = 0f
    var altitude: Double = 0.0
    var speed: Float = 0f
    var bearing: Float = 0f
    var time: Long = 0L
}

class SharedPreferences {
    private val map = linkedMapOf<String, Any>()
    val all: Map<String, Any> get() = map.toMap()
    fun getBoolean(key: String, default: Boolean): Boolean = (map[key] as? Boolean) ?: default
    fun getString(key: String, default: String?): String? = (map[key] as? String) ?: default
    fun getLong(key: String, default: Long): Long = (map[key] as? Long) ?: default
    fun edit(): Editor = Editor(map)

    class Editor(private val backing: MutableMap<String, Any>) {
        private val pending = linkedMapOf<String, Any?>()
        private var cleared = false
        fun clear(): Editor { cleared = true; pending.clear(); return this }
        fun remove(key: String): Editor { pending[key] = null; return this }
        fun putBoolean(key: String, value: Boolean): Editor { pending[key] = value; return this }
        fun putString(key: String, value: String?): Editor { pending[key] = value; return this }
        fun putLong(key: String, value: Long): Editor { pending[key] = value; return this }
        fun putInt(key: String, value: Int): Editor { pending[key] = value; return this }
        fun putFloat(key: String, value: Float): Editor { pending[key] = value; return this }
        fun commit(): Boolean {
            if (cleared) backing.clear()
            for ((k, v) in pending) {
                if (v == null) backing.remove(k) else backing[k] = v
            }
            return true
        }
    }
}

class Context(val filesDir: File, var permissionGranted: Boolean = true) {
    private val prefsMap = mutableMapOf<String, SharedPreferences>()
    val startedServices = mutableListOf<Intent>()
    val stoppedServices = mutableListOf<Intent>()
    val foregroundServices = mutableListOf<Intent>()

    fun getSharedPreferences(name: String, @Suppress("UNUSED_PARAMETER") mode: Int): SharedPreferences =
        prefsMap.getOrPut(name) { SharedPreferences() }
    fun <T> getSystemService(@Suppress("UNUSED_PARAMETER") cls: Class<T>): T? = null
    fun registerReceiver(@Suppress("UNUSED_PARAMETER") receiver: Any?, @Suppress("UNUSED_PARAMETER") filter: IntentFilter): Intent? = null
    fun startService(intent: Intent) { startedServices += intent }
    fun stopService(intent: Intent): Boolean { stoppedServices += intent; return true }

    companion object {
        const val MODE_PRIVATE = 0
    }
}

object ContextCompat {
    fun checkSelfPermission(context: Context, @Suppress("UNUSED_PARAMETER") permission: String): Int =
        if (context.permissionGranted) PackageManager.PERMISSION_GRANTED else PackageManager.PERMISSION_DENIED
    fun startForegroundService(context: Context, intent: Intent) {
        context.foregroundServices += intent
    }
}

object CraftRecordingPressure {
    fun requireAvailable(@Suppress("UNUSED_PARAMETER") context: Context) {}
    fun append(@Suppress("UNUSED_PARAMETER") context: Context, @Suppress("UNUSED_PARAMETER") id: String, @Suppress("UNUSED_PARAMETER") event: JSONObject) {}
    fun read(@Suppress("UNUSED_PARAMETER") context: Context, @Suppress("UNUSED_PARAMETER") id: String): JSONArray = JSONArray()
    fun delete(@Suppress("UNUSED_PARAMETER") context: Context, @Suppress("UNUSED_PARAMETER") id: String) {}
}

class LocationRecordingService {
    companion object {
        const val ACTION_START = "craft.location.START"
        const val ACTION_STOP = "craft.location.STOP"
        const val EXTRA_NOTIFICATION_TITLE = "craft.location.NOTIFICATION_TITLE"
        const val EXTRA_NOTIFICATION_TEXT = "craft.location.NOTIFICATION_TEXT"
    }
}

${storeCode}

fun main() {
    val root = java.nio.file.Files.createTempDirectory("craft-loc-provider-").toFile()
    try {
        val context = Context(root)
        val journal = File(root, "craft-location-recording.jsonl")

        // 1. Missing Google Play Services rejects startRecording cleanly before mutating state or launching service.
        GoogleApiAvailability.shared.status = ConnectionResult.SERVICE_MISSING
        GoogleApiAvailability.shared.throwOnCheck = false
        check(!CraftLocationRecordingStore.hasFusedLocationProvider(context)) { "expected unavailable provider" }

        val failedStart = JSONObject(CraftLocationRecordingStore.perform(context, "startRecording", JSONObject().put("recordingId", "aosp-1").toString()))
        check(!failedStart.getBoolean("ok")) { "expected start failure: $failedStart" }
        check(failedStart.getString("code") == "POSITION_UNAVAILABLE") { "expected POSITION_UNAVAILABLE, got $failedStart" }
        check(context.foregroundServices.isEmpty()) { "foreground service should not launch when provider is unavailable" }
        check(!CraftLocationRecordingStore.isActive(context)) { "recording must remain inactive" }
        check(CraftLocationRecordingStore.recordingId(context) == null) { "recordingId must remain null" }
        check(!journal.exists()) { "journal file must not be created on unavailable start" }

        // 2. Throwing GoogleApiAvailability check also fails cleanly with POSITION_UNAVAILABLE.
        GoogleApiAvailability.shared.status = ConnectionResult.SUCCESS
        GoogleApiAvailability.shared.throwOnCheck = true
        check(!CraftLocationRecordingStore.hasFusedLocationProvider(context)) { "throwing check must return false" }
        val thrownStart = JSONObject(CraftLocationRecordingStore.perform(context, "startRecording", JSONObject().put("recordingId", "aosp-2").toString()))
        check(!thrownStart.getBoolean("ok") && thrownStart.getString("code") == "POSITION_UNAVAILABLE") { "expected POSITION_UNAVAILABLE on exception: $thrownStart" }
        check(context.foregroundServices.isEmpty()) { "no foreground service launch on thrown provider check" }

        // 3. Resume with no active recording still reports NO_ACTIVE_RECORDING even when Play Services is unavailable.
        GoogleApiAvailability.shared.throwOnCheck = false
        GoogleApiAvailability.shared.status = ConnectionResult.SERVICE_MISSING
        val noActiveResume = JSONObject(CraftLocationRecordingStore.perform(context, "resumeRecording", "{}"))
        check(!noActiveResume.getBoolean("ok") && noActiveResume.getString("code") == "NO_ACTIVE_RECORDING") {
            "expected NO_ACTIVE_RECORDING, got $noActiveResume"
        }

        // 4. Start when available, save a fix, pause, then lose Play Services: resume fails without mutating paused state or losing fixes.
        GoogleApiAvailability.shared.status = ConnectionResult.SUCCESS
        check(CraftLocationRecordingStore.hasFusedLocationProvider(context)) { "expected available provider" }
        val started = JSONObject(CraftLocationRecordingStore.perform(context, "startRecording", JSONObject().put("recordingId", "rec-1").toString()))
        check(started.getBoolean("ok")) { "expected start success: $started" }
        check(context.foregroundServices.size == 1) { "expected 1 foreground launch" }

        val fix = Location("fused").apply {
            latitude = 37.7749
            longitude = -122.4194
            time = 1_700_000_555_000L
        }
        CraftLocationRecordingStore.append(context, fix, "rec-1")

        val paused = JSONObject(CraftLocationRecordingStore.perform(context, "pauseRecording", JSONObject().put("expectedId", "rec-1").toString()))
        check(paused.getBoolean("ok") && CraftLocationRecordingStore.isPaused(context)) { "expected paused recording" }

        GoogleApiAvailability.shared.status = ConnectionResult.SERVICE_MISSING
        val wrongOwnerResume = JSONObject(CraftLocationRecordingStore.perform(context, "resumeRecording", JSONObject().put("expectedId", "other").toString()))
        check(!wrongOwnerResume.getBoolean("ok") && wrongOwnerResume.getString("code") == "RECORDING_CONFLICT") {
            "expected RECORDING_CONFLICT before provider check, got $wrongOwnerResume"
        }

        val failedResume = JSONObject(CraftLocationRecordingStore.perform(context, "resumeRecording", JSONObject().put("expectedId", "rec-1").toString()))
        check(!failedResume.getBoolean("ok") && failedResume.getString("code") == "POSITION_UNAVAILABLE") {
            "expected POSITION_UNAVAILABLE on resume, got $failedResume"
        }
        check(context.foregroundServices.size == 1) { "failed resume must not launch foreground service" }
        check(CraftLocationRecordingStore.isActive(context)) { "recording must stay active after failed resume" }
        check(CraftLocationRecordingStore.isPaused(context)) { "recording must stay paused after failed resume" }
        check(CraftLocationRecordingStore.recordingId(context) == "rec-1") { "recording owner must stay intact" }
        val savedFixes = CraftLocationRecordingStore.read(context, JSONObject().put("expectedId", "rec-1"))
        check(savedFixes.length() == 1 && savedFixes.getJSONObject(0).getLong("timestamp") == 1_700_000_555_000L) {
            "saved fix must remain readable: $savedFixes"
        }

        // 5. Once Play Services is available again, resume succeeds and preserves the fix.
        GoogleApiAvailability.shared.status = ConnectionResult.SUCCESS
        val resumed = JSONObject(CraftLocationRecordingStore.perform(context, "resumeRecording", JSONObject().put("expectedId", "rec-1").toString()))
        check(resumed.getBoolean("ok") && !CraftLocationRecordingStore.isPaused(context)) { "expected resume success: $resumed" }
        check(context.foregroundServices.size == 2) { "expected second foreground launch on resume" }

        // 6. Stop recording, then fail a new start while unavailable: completed recording remains recoverable.
        val stopped = JSONObject(CraftLocationRecordingStore.perform(context, "stopRecording", JSONObject().put("expectedId", "rec-1").toString()))
        check(stopped.getBoolean("ok") && !CraftLocationRecordingStore.isActive(context)) { "expected stop success: $stopped" }
        check(context.stoppedServices.size == 1) { "expected stopService to be called once on stopRecording" }
        GoogleApiAvailability.shared.status = ConnectionResult.SERVICE_MISSING
        val failedRestart = JSONObject(CraftLocationRecordingStore.perform(context, "startRecording", JSONObject().put("recordingId", "rec-2").toString()))
        check(!failedRestart.getBoolean("ok") && failedRestart.getString("code") == "POSITION_UNAVAILABLE") { "expected restart failure: $failedRestart" }
        check(CraftLocationRecordingStore.recordingId(context) == "rec-1") { "completed recording must remain intact" }
        val recoveredFixes = CraftLocationRecordingStore.read(context, JSONObject().put("expectedId", "rec-1"))
        check(recoveredFixes.length() == 1) { "completed recording fixes must remain recoverable" }
    } finally {
        root.deleteRecursively()
    }
}
`
    await runKotlinFixture(kotlin, ['org.json:json:20240303'])
  }, 60_000)

  it('wires fused provider checks into generated LocationRecordingService and CraftNativeServices and strips them when location is disabled', async () => {
    const enabledDir = mkdtempSync(join(tmpdir(), 'craft-android-loc-on-'))
    const disabledDir = mkdtempSync(join(tmpdir(), 'craft-android-loc-off-'))
    try {
      await init({
        name: 'CourierApp',
        packageName: 'dev.craft.courier',
        output: enabledDir,
        runtimeDir: null,
        config: { renderer: 'native', enableBackgroundLocation: true },
      })
      const service = readFileSync(join(enabledDir, 'app/src/main/java/com/craft/runtime/LocationRecordingService.kt'), 'utf8')
      expect(service).toContain('import com.google.android.gms.common.ConnectionResult')
      expect(service).toContain('import com.google.android.gms.common.GoogleApiAvailability')
      expect(service).toContain('fun hasFusedLocationProvider(context: Context): Boolean')
      expect(service).toContain('requireFusedLocationProvider(context, providerAvailable)')
      expect(service).toContain('!hasForegroundLocation || !CraftLocationRecordingStore.hasFusedLocationProvider(this)')

      const nativeServices = readFileSync(join(enabledDir, 'app/src/main/java/dev/craft/courier/CraftNativeServices.kt'), 'utf8')
      expect(nativeServices).toContain('private fun hasFusedLocationProvider(): Boolean')
      expect(nativeServices).toContain('if (!hasFusedLocationProvider()) return@withLocation done(failure("POSITION_UNAVAILABLE", "Google Play Services is unavailable"))')

      await init({
        name: 'PlainApp',
        packageName: 'dev.craft.plain',
        output: disabledDir,
        runtimeDir: null,
        config: { renderer: 'native', enableGeolocation: false, enableBackgroundLocation: false },
      })
      expect(existsSync(join(disabledDir, 'app/src/main/java/com/craft/runtime/LocationRecordingService.kt'))).toBe(false)
      const strippedServices = readFileSync(join(disabledDir, 'app/src/main/java/dev/craft/plain/CraftNativeServices.kt'), 'utf8')
      expect(strippedServices).not.toContain('GoogleApiAvailability')
      expect(strippedServices).not.toContain('hasFusedLocationProvider')
    }
    finally {
      rmSync(enabledDir, { recursive: true, force: true })
      rmSync(disabledDir, { recursive: true, force: true })
    }
  })
})
