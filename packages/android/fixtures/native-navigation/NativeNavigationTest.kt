package dev.craft.navigationtest

import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.os.SystemClock
import android.provider.Settings
import android.text.InputFilter
import android.text.InputType
import android.text.Layout
import android.text.Spanned
import android.text.style.ReplacementSpan
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.inputmethod.EditorInfo
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.view.accessibility.AccessibilityNodeInfo
import android.webkit.WebView
import android.widget.Button
import android.widget.CheckBox
import android.widget.DatePicker
import android.widget.EditText
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.Spinner
import android.widget.Switch
import android.widget.TextView
import android.widget.TimePicker
import androidx.coordinatorlayout.widget.CoordinatorLayout
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.swiperefreshlayout.widget.SwipeRefreshLayout
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import com.google.android.material.bottomsheet.BottomSheetBehavior
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.abs
import kotlin.math.roundToInt

@RunWith(AndroidJUnit4::class)
class NativeNavigationTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private var initialButtonNavigationSurface: Int? = null
    private var navigationSystemAppearance = "unchanged"

    @Test
    fun compactTabLabelsEllipsizeWithoutLosingTheirAccessibleTitles() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(NativeViewTestActivity::class.java)
        try {
            scenario.onActivity { activity ->
                for (scale in listOf(1f, 1.3f, 2f)) {
                    val config = Configuration(activity.resources.configuration).apply { fontScale = scale }
                    val context = activity.createConfigurationContext(config)
                    for (title in listOf("Bestellungen", "Bestellingen")) {
                        val tabs = listOf("Home", "Discover", "Saved", title, "Account").mapIndexed { index, label ->
                            CraftNativeTab("/tab-$index", label, "house")
                        }
                        val chrome = CraftNativeChrome(context, tabs)
                        activity.setContentView(chrome)
                        chrome.selectTab(3)
                        for (widthDp in listOf(320, 360, 480)) {
                            val width = (widthDp * context.resources.displayMetrics.density).roundToInt()
                            val height = (640 * context.resources.displayMetrics.density).roundToInt()
                            chrome.measure(View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
                                View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY))
                            chrome.layout(0, 0, width, height)
                            val cell = find(chrome, "craft-tab-/tab-3") as LinearLayout
                            val label = cell.getChildAt(1) as TextView
                            assertEquals("tab titles need an explicit truncation policy", android.text.TextUtils.TruncateAt.END, label.ellipsize)
                            assertTrue(label.width <= cell.width)
                            assertTrue("$title exceeds the tab height at font scale $scale", label.top >= 0 && label.bottom <= cell.height)
                            if (label.paint.measureText(title) > label.width - label.compoundPaddingLeft - label.compoundPaddingRight) {
                                assertTrue("$title clips without an ellipsis at $widthDp dp / $scale", label.layout.getEllipsisCount(0) > 0)
                            }
                            assertEquals(title, cell.contentDescription.toString())
                            assertTrue(cell.isSelected)
                            assertEquals(5, (cell.parent as ViewGroup).childCount)
                        }
                    }
                }
            }
        } finally { scenario.close() }
    }

    @Test
    fun fallbackTabSymbolsDrawOnlyTheirSelectedOrInactiveTint() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(NativeViewTestActivity::class.java)
        try {
            scenario.onActivity { activity ->
                val symbols = listOf("heart.fill", "bag.fill", "person.crop.circle.fill", "house", "magnifyingglass")
                val tabs = symbols.mapIndexed { index, symbol -> CraftNativeTab("/icon-$index", "Tab $index", symbol) }
                val chrome = CraftNativeChrome(activity, tabs, tintColor = Color.rgb(19, 123, 195))
                activity.setContentView(chrome)
                val width = (360 * activity.resources.displayMetrics.density).roundToInt()
                val height = (640 * activity.resources.displayMetrics.density).roundToInt()
                for (selected in symbols.indices) {
                    chrome.selectTab(selected)
                    chrome.measure(View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
                        View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY))
                    chrome.layout(0, 0, width, height)
                    for ((index, symbol) in symbols.withIndex()) {
                        val cell = find(chrome, "craft-tab-/icon-$index") as LinearLayout
                        val icon = cell.getChildAt(0) as TextView
                        val bitmap = Bitmap.createBitmap(icon.width, icon.height, Bitmap.Config.ARGB_8888)
                        icon.draw(Canvas(bitmap))
                        val tint = icon.currentTextColor
                        var ink = 0
                        for (y in 0 until bitmap.height) for (x in 0 until bitmap.width) {
                            val pixel = bitmap.getPixel(x, y)
                            if (Color.alpha(pixel) < 192) continue
                            ink++
                            assertTrue("$symbol ignored its tint (selected=${index == selected}) at $x,$y",
                                abs(Color.red(pixel) - Color.red(tint)) <= 2 &&
                                abs(Color.green(pixel) - Color.green(tint)) <= 2 &&
                                abs(Color.blue(pixel) - Color.blue(tint)) <= 2)
                        }
                        bitmap.recycle()
                        assertTrue("$symbol drew no visible ink", ink > 0)
                        assertEquals("Tab $index", cell.contentDescription.toString())
                        assertEquals(index == selected, cell.isSelected)
                    }
                }
                chrome.apply(JSONObject().put("tabItem", JSONObject().put("id", "/icon-0").put("iconText", "123")), 0, "Tab 0")
                chrome.measure(View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
                    View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY))
                chrome.layout(0, 0, width, height)
                val reading = (find(chrome, "craft-tab-/icon-0") as LinearLayout).getChildAt(0) as TextView
                assertNull(reading.foreground)
                assertEquals("123", reading.text.toString())
                assertTrue("live icon text must retain room for its digits", reading.width >= reading.paint.measureText("123"))
            }
        } finally { scenario.close() }
    }

    @Test
    fun appIconVectorsTakePrecedenceOverBuiltInSymbols() {
        val context = instrumentation.targetContext
        val tint = Color.rgb(19, 123, 195)
        for ((name, symbol) in listOf("i-lucide-fixture-custom" to "heart.fill", null to "house", null to "message")) {
            val drawable = CraftNativeIcons.drawable(context, name, symbol, tint, fallbackSymbols = true)
            assertTrue("Missing app vector for $name / $symbol", drawable != null)
            val bitmap = Bitmap.createBitmap(24, 24, Bitmap.Config.ARGB_8888)
            drawable!!.setBounds(0, 0, 24, 24)
            drawable.draw(Canvas(bitmap))
            // The fixture's app assets deliberately occupy only this corner.
            assertEquals(tint, bitmap.getPixel(3, 3))
            assertEquals(Color.TRANSPARENT, bitmap.getPixel(12, 12))
            bitmap.recycle()
        }
        assertNull(CraftNativeIcons.drawable(context, "missing-icon", null, tint))
        assertNull("non-tab callers retain their existing text fallback", CraftNativeIcons.drawable(context, null, "sun.max", tint))
        assertTrue(CraftNativeIcons.drawable(context, null, "sun.max", tint, fallbackSymbols = true) != null)
    }

    @Test
    fun rowSwipeWinsOverTabNavigationAndDoesNotTap() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            val row = awaitView(activity, "native-swipe-row")
            instrumentation.runOnMainSync {
                row.requestRectangleOnScreen(android.graphics.Rect(0, 0, row.width, row.height), true)
            }
            instrumentation.waitForIdleSync()
            val bounds = android.graphics.Rect()
            instrumentation.runOnMainSync { assertTrue(row.getGlobalVisibleRect(bounds)) }
            fun swipe(left: Boolean) {
                val start = if (left) 0.8f else 0.2f
                val end = 1f - start
                val x = bounds.left + bounds.width() * start
                val delta = bounds.width() * (end - start)
                val y = bounds.exactCenterY()
                val down = SystemClock.uptimeMillis()
                for (step in 0..10) {
                    val action = when (step) {
                        0 -> MotionEvent.ACTION_DOWN
                        10 -> MotionEvent.ACTION_UP
                        else -> MotionEvent.ACTION_MOVE
                    }
                    val event = MotionEvent.obtain(down, SystemClock.uptimeMillis(), action, x + delta * step / 10f, y, 0)
                    try { instrumentation.sendPointerSync(event) } finally { event.recycle() }
                }
            }
            swipe(left = true)
            awaitText(activity, "native-swipe-state", "Open: 1 swipes, 0 taps")
            swipe(left = false)
            awaitText(activity, "native-swipe-state", "Closed: 2 swipes, 0 taps")
            click(activity, "native-swipe-row")
            awaitText(activity, "native-swipe-state", "Closed: 2 swipes, 1 taps")
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
        }
    }

    /**
     * An isolated server-sent event endpoint for #614. It answers a request
     * that carries the synthetic header with one frame, chunked, and then holds
     * the response open until the app closes the connection; anything else
     * gets a 403. It counts what it saw.
     */
    private class EventStreamServer : AutoCloseable {
        val socket = java.net.ServerSocket(0, 8, java.net.InetAddress.getByName("127.0.0.1"))
        val requests = java.util.concurrent.CopyOnWriteArrayList<Map<String, String>>()
        val open = java.util.concurrent.atomic.AtomicInteger()
        val closed = java.util.concurrent.atomic.AtomicInteger()
        val url: String get() = "http://127.0.0.1:${socket.localPort}/orders/42/events"

        init {
            kotlin.concurrent.thread(isDaemon = true) {
                while (!socket.isClosed) {
                    val client = runCatching { socket.accept() }.getOrNull() ?: break
                    kotlin.concurrent.thread(isDaemon = true) { serve(client) }
                }
            }
        }

        private fun serve(client: java.net.Socket): Unit = client.use {
            val input = client.getInputStream()
            val head = StringBuilder()
            while (!head.endsWith("\r\n\r\n")) {
                val byte = input.read()
                if (byte < 0) return
                head.append(byte.toChar())
            }
            val lines = head.trim().split("\r\n")
            val headers = lines.drop(1).associate { line -> line.substringBefore(':').trim().lowercase() to line.substringAfter(':').trim() } +
                ("request-line" to lines.first())
            requests += headers
            val output = client.getOutputStream()
            if (headers["x-craft-stream-test"] != "synthetic") {
                output.write("HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".toByteArray())
                output.flush()
                return
            }
            val frame = "data: first\n\n".toByteArray()
            output.write("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\nTransfer-Encoding: chunked\r\n\r\n".toByteArray())
            output.write("${Integer.toHexString(frame.size)}\r\n".toByteArray() + frame + "\r\n".toByteArray())
            output.flush()
            open.incrementAndGet()
            // Held open until the app goes: a read ends when it closes the socket.
            runCatching { while (input.read() >= 0) Unit }
            open.decrementAndGet()
            closed.incrementAndGet()
        }

        override fun close() = socket.close()
    }

    /**
     * #614: the compiled STX screen's own `fetch` with `Accept:
     * text/event-stream` gets a frame while the response is still open, with
     * the request's headers sent as given. Cancelling the reader closes the
     * connection, an error status comes back as the head, and closing the
     * screen closes a stream it left open.
     */
    @Test
    fun aStreamingFetchDeliversFramesWhileOpenAndClosesOnCancelAndTeardown() {
        val server = EventStreamServer()
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        var scenarioClosed = false
        try {
            lateinit var activity: MainActivity
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            fun field(name: String): Any? = MainActivity::class.java.getDeclaredField(name).apply { isAccessible = true }.get(activity)
            fun member(target: Any, name: String): Any? = target.javaClass.getDeclaredField(name).apply { isAccessible = true }.get(target)
            val screen = requireNotNull(field("visibleScreen"))
            val streams = member(screen, "streams") as CraftNativeEventStreams
            val isolate = member(screen, "isolate") as androidx.javascriptengine.JavaScriptIsolate
            fun evaluate(javascript: String): String = isolate.evaluateJavaScriptAsync(javascript).get(5, java.util.concurrent.TimeUnit.SECONDS)
            fun await(message: String, ready: () -> Boolean) {
                val deadline = SystemClock.uptimeMillis() + 15_000
                while (!ready()) {
                    if (SystemClock.uptimeMillis() > deadline) throw AssertionError("$message; server open ${server.open.get()} closed ${server.closed.get()}, " +
                        "streams ${streams.openCount}, page ${runCatching { evaluate("JSON.stringify(globalThis.__sse)") }.getOrNull()}")
                    SystemClock.sleep(100)
                }
            }
            var names: JSONArray? = null
            scenario.onActivity { names = (field("capabilities") as CraftNativeCapabilities).names() }
            assertTrue("eventStream is advertised: $names", names.toString().contains("\"eventStream\""))
            await("the screen's fetch is installed") { evaluate("typeof globalThis.fetch") == "function" }

            fun open(name: String, synthetic: Boolean) = evaluate("""
                globalThis.__sse = globalThis.__sse || {};
                globalThis.__sse.$name = { frames: '', status: 0, done: false, error: null };
                fetch(${JSONObject.quote(server.url)}, { headers: { Accept: 'text/event-stream'${if (synthetic) ", 'X-Craft-Stream-Test': 'synthetic'" else ""} } })
                  .then(function(response) {
                    var state = globalThis.__sse.$name;
                    state.status = response.status;
                    var reader = response.body.getReader();
                    state.reader = reader;
                    function pump() {
                      return reader.read().then(function(result) {
                        if (result.done) { state.done = true; return; }
                        state.frames += String.fromCharCode.apply(null, Array.prototype.slice.call(result.value));
                        return pump();
                      });
                    }
                    return pump();
                  })
                  .catch(function(error) { globalThis.__sse.$name.error = String(error && error.message || error); });
                'started'
            """.trimIndent())
            fun state(name: String) = JSONObject(evaluate("JSON.stringify({ frames: __sse.$name.frames, status: __sse.$name.status, done: __sse.$name.done, error: __sse.$name.error })"))

            // A frame arrives while the response is still open.
            open("live", synthetic = true)
            await("a frame arrives while the response is open") { state("live").getString("frames").contains("data: first") }
            assertEquals(200, state("live").getInt("status"))
            assertFalse("the response has not ended", state("live").getBoolean("done"))
            assertEquals("the server is still holding it open", 1, server.open.get())
            assertEquals(1, streams.openCount)
            val sent = server.requests.single()
            assertEquals("GET /orders/42/events HTTP/1.1", sent["request-line"])
            assertEquals("text/event-stream", sent["accept"])
            assertEquals("the request's own headers are sent", "synthetic", sent["x-craft-stream-test"])

            // Cancelling the reader closes the native connection.
            evaluate("__sse.live.reader.cancel(); 'cancelled'")
            await("cancelling closes the connection") { server.closed.get() == 1 && server.open.get() == 0 && streams.openCount == 0 }

            // Without the header the server refuses; the status is the head and the body ends.
            open("refused", synthetic = false)
            await("a refused stream answers with its status and ends") { state("refused").let { it.getInt("status") == 403 && it.getBoolean("done") } }
            await("a finished stream is forgotten") { streams.openCount == 0 }

            // Closing the screen closes a stream it left open.
            open("left", synthetic = true)
            await("the second live stream is open") { state("left").getString("frames").contains("data: first") && server.open.get() == 1 }
            scenario.close()
            scenarioClosed = true
            await("closing the screen closes its stream") { server.closed.get() == 2 && server.open.get() == 0 }
        } finally {
            if (!scenarioClosed) scenario.close()
            server.close()
        }
    }

    /**
     * #611: a permission prompt is a translucent activity. It pauses the app
     * without stopping it, and closing it resumes the app without onStart.
     * The screens heard "inactive" and never "active" again, and
     * Lifecycle.getState stayed "inactive". Going home and coming back still
     * says inactive, background and active, once each.
     */
    @Test
    fun closingAPermissionPromptMakesTheAppActiveAgain() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        try {
            lateinit var activity: MainActivity
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            val screen = requireNotNull(MainActivity::class.java.getDeclaredField("visibleScreen").apply { isAccessible = true }.get(activity))
            val isolate = screen.javaClass.getDeclaredField("isolate").apply { isAccessible = true }.get(screen) as androidx.javascriptengine.JavaScriptIsolate
            fun evaluate(javascript: String): String = isolate.evaluateJavaScriptAsync(javascript).get(5, java.util.concurrent.TimeUnit.SECONDS)
            // What Lifecycle.getState answers.
            fun appState(): String {
                var state = ""
                scenario.onActivity { state = it.nativeAppState }
                return state
            }
            fun heard(): String = evaluate("__appStates.join('|')")
            fun await(message: String, ready: () -> Boolean) {
                val deadline = SystemClock.uptimeMillis() + 10_000
                while (!ready()) {
                    if (SystemClock.uptimeMillis() > deadline) throw AssertionError("$message; native ${appState()}, heard ${heard()}")
                    SystemClock.sleep(100)
                }
            }
            evaluate("globalThis.__appStates = []; const prior = globalThis.__stxNativeCallback; " +
                "globalThis.__stxNativeCallback = json => { const m = JSON.parse(json); if (m.type === 'APP_STATE') __appStates.push(m.payload.state); return prior && prior(json); }; 'ready'")
            assertEquals("active", appState())

            // No other test asks for this one. Dismissed rather than granted,
            // so nothing is left granted; the flags cleared so an earlier
            // dismissal cannot stop the prompt from showing.
            val permission = android.Manifest.permission.ACTIVITY_RECOGNITION
            instrumentation.uiAutomation.executeShellCommand("pm clear-permission-flags ${activity.packageName} $permission user-set user-fixed").close()
            assertEquals(android.content.pm.PackageManager.PERMISSION_DENIED, activity.checkSelfPermission(permission))
            scenario.onActivity { it.requestPermissions(arrayOf(permission), 611) }
            await("the prompt pauses the app") { appState() == "inactive" }
            await("the prompt is in front") {
                instrumentation.uiAutomation.rootInActiveWindow?.packageName?.toString().let { it != null && it != activity.packageName }
            }
            assertEquals("a prompt pauses the app and does not stop it", androidx.lifecycle.Lifecycle.State.STARTED, scenario.state)
            instrumentation.uiAutomation.performGlobalAction(android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_BACK)
            await("closing the prompt makes the app active again") { appState() == "active" && heard() == "inactive|active" }
            assertEquals(androidx.lifecycle.Lifecycle.State.RESUMED, scenario.state)

            // Home and back: onStart says active, and onResume does not say it twice.
            scenario.moveToState(androidx.lifecycle.Lifecycle.State.CREATED)
            await("going home puts the app in the background") { appState() == "background" }
            scenario.moveToState(androidx.lifecycle.Lifecycle.State.RESUMED)
            await("coming back makes the app active") { appState() == "active" && heard().split('|').size >= 5 }
            instrumentation.waitForIdleSync()
            SystemClock.sleep(300)
            assertEquals("inactive|active|inactive|background|active", heard())
        } finally {
            scenario.close()
        }
    }

    @Test
    fun contextMenuUsesNativePopupAndDispatchesOnlyTheSelectedItem() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        var menu: CraftNativeContextMenu? = null
        val selected = java.util.concurrent.atomic.AtomicReference<String?>(null)
        try {
            awaitText(activity, "navigation-home-state", "Home state: Ada/0")
            instrumentation.runOnMainSync {
                val anchor = requireNotNull(find(activity.window.decorView, "navigation-home-state"))
                menu = CraftNativeContextMenu(anchor).also { host ->
                    host.update(listOf(CraftNativeMenuItem("copy", "Copy fixture message"),
                        CraftNativeMenuItem("disabled", "Unavailable fixture action", disabled = true))) { selected.set(it) }
                    assertTrue(host.show { _, _ -> })
                }
            }
            var chosen: android.view.accessibility.AccessibilityNodeInfo? = null
            val deadline = SystemClock.uptimeMillis() + 5000
            while (chosen == null && SystemClock.uptimeMillis() < deadline) {
                chosen = instrumentation.uiAutomation.rootInActiveWindow
                    ?.findAccessibilityNodeInfosByText("Copy fixture message")?.firstOrNull()
                if (chosen == null) SystemClock.sleep(50)
            }
            var target = requireNotNull(chosen) { "Anchored native menu did not appear" }
            while (!target.isClickable) {
                val parent = target.parent ?: break
                target = parent
            }
            assertTrue(target.performAction(AccessibilityNodeInfo.ACTION_CLICK))
            instrumentation.waitForIdleSync()
            assertEquals("copy", selected.get())
        } finally {
            instrumentation.runOnMainSync { menu?.clear(); activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun announcementEmitsSpeechWithoutMovingInputFocus() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitText(activity, "navigation-home-state", "Home state: Ada/0")
            var focus: View? = null
            instrumentation.runOnMainSync { focus = activity.currentFocus }
            @Suppress("DEPRECATION")
            val event = instrumentation.uiAutomation.executeAndWaitForEvent({
                instrumentation.runOnMainSync {
                    val result = activity.performImmediateCapability("Accessibility", "announce", JSONArray().put("Message sent").put(JSONObject().put("polite", true)))
                    assertEquals(true, result.data)
                    assertSame(focus, activity.currentFocus)
                }
            }, { it.eventType == android.view.accessibility.AccessibilityEvent.TYPE_ANNOUNCEMENT && it.text.contains("Message sent") }, 5000)
            assertEquals("Message sent", event.text.first().toString())
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun spokenLanguageUpdatesNativeTextAndItsAccessibilityDescription() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitText(activity, "navigation-home-state", "Home state: Ada/0")
            instrumentation.runOnMainSync {
                val screens = MainActivity::class.java.getDeclaredField("screens").apply { isAccessible = true }.get(activity) as List<*>
                val screen = requireNotNull(screens.last())
                val text = TextView(activity).apply { this.text = "Guten Morgen" }
                // View skips base accessibility metadata while detached. Use
                // the real activity window, as the renderer does at runtime.
                activity.addContentView(text, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
                assertTrue("Speech fixture must be attached to the native window", text.isAttachedToWindow)
                val apply = MainActivity::class.java.getDeclaredMethod(
                    "applyAccessibility", screen.javaClass, View::class.java, JSONObject::class.java, String::class.java, String::class.java,
                ).apply { isAccessible = true }
                for (language in listOf("de-DE", "en-GB", null)) {
                    val props = JSONObject().put("accessibilityLabel", "Greeting").put("accessibilityHint", "Read")
                    if (language != null) props.put("accessibilityLanguage", language)
                    apply.invoke(activity, screen, text, props, "Text", "greeting")
                    assertEquals("Greeting", text.contentDescription?.toString())
                    val info = text.createAccessibilityNodeInfo()
                    for ((field, spoken) in listOf("text" to info.text, "contentDescription" to info.contentDescription, "hintText" to info.hintText)) {
                        assertEquals(when (field) { "text" -> "Guten Morgen"; "contentDescription" -> "Greeting"; else -> "Read" }, spoken?.toString())
                        val spans = (spoken as? Spanned)?.let { it.getSpans(0, it.length, android.text.style.LocaleSpan::class.java) }
                        val diagnostic = "$field language=$language text=$spoken type=${spoken?.javaClass?.name} spans=${spans?.map { it.locales.toLanguageTags() }}"
                        if (language == null) assertTrue("Removed language left a stale speech span: $diagnostic", spans.isNullOrEmpty())
                        else assertEquals(diagnostic, language, spans?.singleOrNull()?.locale?.toLanguageTag())
                    }
                    assertEquals(language ?: activity.resources.configuration.locales[0].toLanguageTag(), text.textLocales[0].toLanguageTag())
                }
            }
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    private fun find(view: View, id: String): View? {
        if (view.tag?.toString() == id || view.contentDescription?.toString() == id) return view
        if (view is ViewGroup) {
            for (index in 0 until view.childCount) {
                find(view.getChildAt(index), id)?.let { return it }
            }
        }
        return null
    }

    private fun findAll(view: View, id: String, matches: MutableList<View>) {
        if (view.tag?.toString() == id || view.contentDescription?.toString() == id) matches += view
        if (view is ViewGroup) {
            for (index in 0 until view.childCount) findAll(view.getChildAt(index), id, matches)
        }
    }

    private fun screenTop(view: View): Int {
        val location = IntArray(2)
        view.getLocationOnScreen(location)
        return location[1]
    }

    private fun containsType(view: View, type: Class<out View>): Boolean {
        if (type.isInstance(view)) return true
        if (view is ViewGroup) {
            for (index in 0 until view.childCount) {
                if (containsType(view.getChildAt(index), type)) return true
            }
        }
        return false
    }

    private fun <T : View> findType(view: View, type: Class<T>): T? {
        if (type.isInstance(view)) return type.cast(view)
        if (view is ViewGroup) {
            for (index in 0 until view.childCount) {
                findType(view.getChildAt(index), type)?.let { return it }
            }
        }
        return null
    }

    private fun awaitHorizontalScroller(activity: MainActivity, id: String): android.widget.HorizontalScrollView {
        repeat(75) {
            var matching: android.widget.HorizontalScrollView? = null
            instrumentation.runOnMainSync {
                val host = find(activity.window.decorView, id)
                val scroller = host?.let { findType(it, android.widget.HorizontalScrollView::class.java) }
                val child = scroller?.getChildAt(0)
                if (scroller != null && child != null && scroller.width > 0 && scroller.height > 0 && child.width > 0) {
                    matching = scroller
                }
            }
            if (matching != null) return matching!!
            SystemClock.sleep(100)
        }
        val host = awaitView(activity, id)
        val scroller = findType(host, android.widget.HorizontalScrollView::class.java)
            ?: throw AssertionError("$id did not contain an Android HorizontalScrollView")
        val child = scroller.getChildAt(0)
        throw AssertionError(
            "$id horizontal scroller did not lay out " +
                "(viewport=${scroller.width}x${scroller.height}, " +
                "content=${child?.width ?: 0}x${child?.height ?: 0})"
        )
    }

    private fun containsWebView(view: View): Boolean {
        if (view is WebView) return true
        if (view is ViewGroup) {
            for (index in 0 until view.childCount) {
                if (containsWebView(view.getChildAt(index))) return true
            }
        }
        return false
    }

    private fun awaitView(activity: MainActivity, id: String, matches: (View) -> Boolean = { true }): View {
        repeat(75) {
            var found: View? = null
            instrumentation.runOnMainSync { found = find(activity.window.decorView, id)?.takeIf(matches) }
            if (found != null) return found!!
            SystemClock.sleep(200)
        }
        var tree = ""
        instrumentation.runOnMainSync { tree = describe(activity.window.decorView) }
        throw AssertionError("Timed out waiting for native control $id. View tree: $tree")
    }

    private fun describe(view: View): String {
        val own = "${view.javaClass.simpleName}[${view.contentDescription}]" +
            if (view is TextView) "=${view.text}" else ""
        if (view !is ViewGroup) return own
        return own + (0 until view.childCount).joinToString(prefix = "(", postfix = ")") {
            describe(view.getChildAt(it))
        }
    }

    private fun click(activity: MainActivity, id: String) {
        val view = awaitView(activity, id)
        assertTrue("$id is not an Android Button", view is Button)
        instrumentation.runOnMainSync { view.performClick() }
    }

    private fun pullToRefresh(host: SwipeRefreshLayout) {
        var ready = false
        for (attempt in 0 until 75) {
            instrumentation.runOnMainSync { ready = host.isLaidOut && host.width > 0 && host.height > 0 }
            if (ready) break
            SystemClock.sleep(100)
        }
        assertTrue("pull-to-refresh host did not lay out", ready)
        instrumentation.runOnMainSync {
            val downTime = SystemClock.uptimeMillis()
            val x = host.width / 2f
            val startY = 2f
            val endY = (host.height * 0.9f).coerceAtLeast(240f * host.resources.displayMetrics.density)
            val down = MotionEvent.obtain(downTime, downTime, MotionEvent.ACTION_DOWN, x, startY, 0)
            host.dispatchTouchEvent(down)
            down.recycle()
            for (step in 1..8) {
                val y = startY + (endY - startY) * step / 8f
                val move = MotionEvent.obtain(downTime, downTime + step * 16, MotionEvent.ACTION_MOVE, x, y, 0)
                host.dispatchTouchEvent(move)
                move.recycle()
            }
            val up = MotionEvent.obtain(downTime, downTime + 144, MotionEvent.ACTION_UP, x, endY, 0)
            host.dispatchTouchEvent(up)
            up.recycle()
        }
    }

    private fun swipeTab(activity: MainActivity, left: Boolean) {
        val chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
            ?: throw AssertionError("native chrome did not mount")
        // The hosted emulator cannot inject a window-targeted touchscreen
        // sequence reliably. Drive the same public callbacks that the shell's
        // touch interceptor invokes, retaining the real interactive transition
        // and leaving touch ownership covered by the source contract.
        val y = chrome.content.top + chrome.content.height * 0.85f
        val startX = if (left) chrome.width * 0.8f else chrome.width * 0.2f
        val endX = if (left) chrome.width * 0.2f else chrome.width * 0.8f
        val deltaX = endX - startX
        instrumentation.runOnMainSync {
            val started = chrome.onTabSwipeStart?.invoke(deltaX, startX, y) == true
            assertTrue("native tab swipe did not start", started)
            if (left) {
                val roots = mutableListOf<View>()
                findAll(chrome.content, "root", roots)
                val incoming = roots.maxByOrNull { kotlin.math.abs((it.parent as? View)?.translationX ?: 0f) }
                assertTrue(
                    "incoming SafeAreaView did not receive window insets before tab swipe movement",
                    incoming != null && incoming.paddingTop >= (16 * activity.resources.displayMetrics.density).toInt(),
                )
            }
            listOf(0.25f, 0.5f, 0.75f, 1f).forEach { fraction ->
                chrome.onTabSwipeMove?.invoke(deltaX * fraction)
            }
            chrome.onTabSwipeEnd?.invoke(deltaX, false)
        }
    }

    private fun awaitText(activity: MainActivity, id: String, expected: String): TextView {
        var actual = "<missing>"
        repeat(75) {
            var matching: TextView? = null
            instrumentation.runOnMainSync {
                val view = find(activity.window.decorView, id)
                actual = (view as? TextView)?.text?.toString() ?: "<missing>"
                if (view is TextView && view.text.toString() == expected) matching = view
            }
            if (matching != null) return matching!!
            SystemClock.sleep(100)
        }
        throw AssertionError("Timed out waiting for $id to read $expected (actual: $actual)")
    }

    private fun awaitLayoutWidth(activity: MainActivity, id: String, expected: Double): Double {
        val density = activity.resources.displayMetrics.density.toDouble()
        var actual = ""
        repeat(75) {
            var reported: Double? = null
            instrumentation.runOnMainSync {
                actual = (find(activity.window.decorView, id) as? TextView)?.text?.toString().orEmpty()
                reported = actual.substringAfterLast(": ").toDoubleOrNull()
            }
            // Native layout uses whole physical pixels. At fractional display
            // densities, a logical 180dp need not report the integer 180.
            if (reported != null && kotlin.math.abs(reported!! - expected) < 1.0 / density) return reported!!
            SystemClock.sleep(100)
        }
        throw AssertionError("Timed out waiting for $id near $expected dp; got '$actual' at density $density")
    }

    private fun awaitProgressBar(
        activity: MainActivity,
        id: String,
        expected: String,
        predicate: (ProgressBar) -> Boolean,
    ): ProgressBar {
        repeat(75) {
            var matching: ProgressBar? = null
            instrumentation.runOnMainSync {
                val view = find(activity.window.decorView, id)
                if (view is ProgressBar && predicate(view)) matching = view
            }
            if (matching != null) return matching!!
            SystemClock.sleep(100)
        }
        throw AssertionError("Timed out waiting for $id to be $expected")
    }

    private fun awaitImageTintCleared(activity: MainActivity, id: String): ImageView {
        repeat(75) {
            var matching: ImageView? = null
            instrumentation.runOnMainSync {
                val view = find(activity.window.decorView, id)
                if (view is ImageView && view.colorFilter == null) matching = view
            }
            if (matching != null) return matching!!
            SystemClock.sleep(100)
        }
        throw AssertionError("Timed out waiting for $id tint to clear")
    }

    private fun awaitLayoutIncrease(activity: MainActivity, id: String, baseline: Int): TextView {
        repeat(75) {
            var matching: TextView? = null
            instrumentation.runOnMainSync {
                val view = find(activity.window.decorView, id)
                if (view is TextView && view.text.toString().substringAfterLast(": ").toIntOrNull()?.let { it > baseline } == true) {
                    matching = view
                }
            }
            if (matching != null) return matching!!
            SystemClock.sleep(100)
        }
        throw AssertionError("Timed out waiting for $id layout count to exceed $baseline")
    }

    private fun awaitWidthDecrease(view: View, from: Int, amount: Int, density: Float) {
        repeat(75) {
            var settled = false
            instrumentation.runOnMainSync {
                settled = view.width < from - (amount * density).toInt()
            }
            if (settled) return
            SystemClock.sleep(100)
        }
        throw AssertionError("width did not settle below ${from - (amount * density).toInt()}, was ${view.width}")
    }

    private fun backgroundColor(view: View): Int? = when (val background = view.background) {
        is GradientDrawable -> background.color?.defaultColor
        is ColorDrawable -> background.color
        else -> null
    }

    private fun awaitReferenceWindowReturn(activity: MainActivity) {
        // finish() precedes WindowManager's focus callback. Complete this
        // test-only reference teardown before the next real screen check.
        repeat(30) {
            var focused = false
            instrumentation.runOnMainSync {
                focused = activity.hasWindowFocus() && activity.window.decorView.isShown
            }
            if (focused) return
            SystemClock.sleep(100)
        }
        throw AssertionError("Native reference did not return focus to the original screen")
    }

    @Suppress("DEPRECATION")
    private fun assertSystemInsetBackground(activity: MainActivity, color: Int?, message: String) {
        instrumentation.runOnMainSync {
            assertTrue("system bar evidence requires the focused visible native screen",
                activity.hasWindowFocus() && activity.window.decorView.isShown)
        }
        assertEquals(message, color, backgroundColor(activity.findViewById<View>(R.id.native_root)))
        if (android.os.Build.VERSION.SDK_INT < 35) {
            assertEquals("$message (legacy status bar)", color, activity.window.statusBarColor)
            assertEquals("$message (legacy navigation bar)", color, activity.window.navigationBarColor)
        } else {
            // Appearance flags alone cannot establish contrast on Android 15.
            // Check the actual protected surface and every native button.
            val authored = color ?: throw AssertionError("missing screen background")
            // Finding a protocol view and receiving window focus both precede
            // the first inset dispatch after an activity or appearance change.
            // Wait for that actual system measurement before taking pixels.
            var measured: androidx.core.view.WindowInsetsCompat? = null
            for (attempt in 0 until 50) {
                instrumentation.runOnMainSync {
                    val next = ViewCompat.getRootWindowInsets(activity.window.decorView)
                    if (activity.hasWindowFocus() && next?.getInsets(
                            androidx.core.view.WindowInsetsCompat.Type.navigationBars())?.bottom?.let { it > 0 } == true) {
                        measured = next
                    }
                }
                if (measured != null) break
                SystemClock.sleep(100)
            }
            if (measured == null) {
                // Retain the failed geometry too: without it, a missing bar,
                // side inset, or lost focus all produced the same blind failure.
                val output = InstrumentationRegistry.getArguments().getString("additionalTestOutputDir")
                    ?: throw AssertionError("Gradle system-bar evidence directory unavailable")
                val directory = java.io.File(output, "native-navigation-bars").apply { mkdirs() }
                val name = (navigationSystemAppearance + "-" + message + "-missing-insets")
                    .replace(Regex("[^A-Za-z0-9_-]"), "_")
                var metadata = ""
                instrumentation.runOnMainSync {
                    val decor = activity.window.decorView
                    val current = ViewCompat.getRootWindowInsets(decor)
                    val type = androidx.core.view.WindowInsetsCompat.Type.navigationBars()
                    metadata = "navigation=${current?.getInsets(type)} ignoringVisibility=${current?.getInsetsIgnoringVisibility(type)} " +
                        "visible=${current?.isVisible(type)} focused=${activity.hasWindowFocus()} shown=${decor.isShown} " +
                        "size=${decor.width}x${decor.height} rotation=${decor.display?.rotation} " +
                        "orientation=${activity.resources.configuration.orientation} flags=${activity.window.attributes.flags} " +
                        "navigationMode=${Settings.Secure.getString(activity.contentResolver, "navigation_mode")}\n"
                }
                java.io.File(directory, "$name.txt").writeText(metadata)
                android.util.Log.e("CraftNativeBarProbe", metadata)
                instrumentation.uiAutomation.takeScreenshot()?.let { image ->
                    java.io.File(directory, "$name.png").outputStream().use {
                        image.compress(Bitmap.CompressFormat.PNG, 100, it)
                    }
                    image.recycle()
                }
                throw AssertionError("navigation-bar screenshot coverage requires a visible system bar after window layout: $metadata")
            }
            val insets = measured!!
            val tappable = insets.getInsets(androidx.core.view.WindowInsetsCompat.Type.tappableElement()).bottom
            val buttonNavigation = tappable > 0
            var expected = authored
            val inset = insets.getInsets(androidx.core.view.WindowInsetsCompat.Type.navigationBars()).bottom
            assertTrue("navigation-bar screenshot coverage requires a visible system bar", inset > 0)
            var actual: Int? = null
            var glyphContrast = 1.0
            var glyphColor = 0
            var glyphX = 0
            var glyphY = 0
            for (attempt in 0 until 30) {
                val image = instrumentation.uiAutomation.takeScreenshot()
                    ?: throw AssertionError("system screenshot unavailable")
                actual = image.getPixel(image.width / 2, image.height - 2)
                if (buttonNavigation) {
                    // Device-themed buttons need a stable protected surface
                    // even when the app changes its own local appearance.
                    expected = initialButtonNavigationSurface ?: actual!!
                }
                glyphColor = expected
                val backgroundLuminance = Color.luminance(actual!!)
                val buttonContrasts = MutableList(if (buttonNavigation) 3 else 1) { 1.0 }
                // Exclude divider/border pixels; inspect the area occupied
                // by the native buttons or gesture handle themselves.
                for (y in image.height - inset * 3 / 4 until image.height - inset / 4 step 2) {
                    for (x in 2 until image.width - 2 step 2) {
                        val luminance = Color.luminance(image.getPixel(x, y))
                        val contrast = (maxOf(luminance, backgroundLuminance) + 0.05) /
                            (minOf(luminance, backgroundLuminance) + 0.05)
                        val region = if (buttonNavigation) (x * 3 / image.width).coerceAtMost(2) else 0
                        if (contrast > buttonContrasts[region]) {
                            buttonContrasts[region] = contrast
                            glyphColor = image.getPixel(x, y)
                            glyphX = x
                            glyphY = y
                        }
                    }
                }
                glyphContrast = buttonContrasts.minOrNull() ?: 1.0
                if (buttonNavigation && initialButtonNavigationSurface == null && glyphContrast >= 3.0) {
                    initialButtonNavigationSurface = actual
                }
                if ((actual == expected && glyphContrast >= 3.0) || attempt == 29) {
                    val output = InstrumentationRegistry.getArguments().getString("additionalTestOutputDir")
                        ?: throw AssertionError("Gradle system-bar evidence directory unavailable")
                    val directory = java.io.File(output, "native-navigation-bars")
                    directory.mkdirs()
                    val name = (navigationSystemAppearance + "-" + message).replace(Regex("[^A-Za-z0-9_-]"), "_")
                    java.io.File(directory, "$name.png").outputStream().use {
                        image.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)
                    }
                    val appearance = androidx.core.view.WindowCompat
                        .getInsetsController(activity.window, activity.window.decorView)
                    val metadata = "size=${image.width}x${image.height} inset=$inset background=$actual expected=$expected authored=$authored " +
                            "glyph=$glyphColor at=$glyphX,$glyphY contrast=$glyphContrast eachButton=$buttonContrasts navigationLight=${appearance.isAppearanceLightNavigationBars} " +
                            "windowBackground=${backgroundColor(activity.window.decorView)} nativeAppearance=${activity.window.insetsController?.systemBarsAppearance} " +
                            "brightness=${activity.window.attributes.screenBrightness} flags=${activity.window.attributes.flags} format=${activity.window.attributes.format} " +
                            "navigationMode=${Settings.Secure.getString(activity.contentResolver, "navigation_mode")} focused=${activity.hasWindowFocus()}\n"
                    java.io.File(directory, "$name.txt").writeText(metadata)
                    android.util.Log.i("CraftNativeBarProbe", metadata)
                    if (actual != expected || glyphContrast < 3.0) {
                        // Preserve the original failure, then compare the same
                        // display/sampling with literal native Android windows.
                        val observedBar = IntArray(image.width * inset)
                        image.getPixels(observedBar, 0, image.width, 0, image.height - inset, image.width, inset)
                        var matchingNativeBars = 0
                        for ((stockTheme, opaqueNav) in listOf(false to false, false to true, true to false, true to true)) {
                            val reference = instrumentation.startActivitySync(
                                Intent(activity, NativeSystemBarsReferenceActivity::class.java)
                                    .putExtra("background", expected)
                                    .putExtra("stockTheme", stockTheme)
                                    .putExtra("opaqueNav", opaqueNav)
                                    .putExtra("brightness", activity.window.attributes.screenBrightness)
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            ) as NativeSystemBarsReferenceActivity
                            try {
                                SystemClock.sleep(500)
                                instrumentation.runOnMainSync {
                                    assertTrue("system bar reference must be focused and visible",
                                        reference.hasWindowFocus() && reference.window.decorView.isShown)
                                }
                                val comparison = instrumentation.uiAutomation.takeScreenshot()
                                    ?: throw AssertionError("native reference screenshot unavailable")
                                java.io.File(directory, "$name-reference-$stockTheme-opaque-$opaqueNav.png").outputStream().use {
                                    comparison.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)
                                }
                                val attributes = reference.window.attributes
                                java.io.File(directory, "$name-reference-$stockTheme-opaque-$opaqueNav.txt").writeText(
                                    "background=${backgroundColor(reference.window.decorView)} " +
                                        "appearance=${reference.window.insetsController?.systemBarsAppearance} " +
                                        "brightness=${attributes.screenBrightness} flags=${attributes.flags} format=${attributes.format} focused=${reference.hasWindowFocus()}\n"
                                )
                                // Stock parity is diagnostic only. A matching
                                // low-contrast native bar still fails this test.
                                if (comparison.width == image.width && comparison.height == image.height) {
                                    val nativeBar = IntArray(observedBar.size)
                                    comparison.getPixels(nativeBar, 0, image.width, 0, image.height - inset, image.width, inset)
                                    if (observedBar.contentEquals(nativeBar)) matchingNativeBars++
                                }
                                comparison.recycle()
                            } finally {
                                instrumentation.runOnMainSync { reference.finish() }
                            }
                        }
                        awaitReferenceWindowReturn(activity)
                        val parity = "contrast=$glyphContrast target=3.0 exactNativeBars=$matchingNativeBars/4\n"
                        java.io.File(directory, "$name-native-parity.txt").writeText(parity)
                        android.util.Log.i("CraftNativeBarProbe", parity)
                    }
                }
                image.recycle()
                if (actual == expected && glyphContrast >= 3.0) break
                if (attempt < 29) SystemClock.sleep(100)
            }
            assertEquals("$message (composed bottom system bar)", expected, actual)
            val statusImage = instrumentation.uiAutomation.takeScreenshot()
                ?: throw AssertionError("status screenshot unavailable")
            try {
                assertEquals("navigation protection must not recolour the authored status inset", authored,
                    statusImage.getPixel(statusImage.width / 2, 2))
            } finally { statusImage.recycle() }
            assertTrue("navigation glyphs must remain readable even when the stock platform has low contrast: $glyphContrast",
                glyphContrast >= 3.0)
            assertEquals("Android 15 navigation surface must be transparent",
                Color.TRANSPARENT, activity.window.navigationBarColor)
            assertFalse("Android 15 must not add a second contrast scrim",
                activity.window.isNavigationBarContrastEnforced)
        }
    }

    private fun chromeBackgroundColor(activity: MainActivity, childIndex: Int): Int? =
        findType(activity.window.decorView, CraftNativeChrome::class.java)
            ?.getChildAt(childIndex)
            ?.let(::backgroundColor)

    private fun awaitBackgroundColor(view: View, previous: Int?): Int {
        repeat(75) {
            var current: Int? = null
            instrumentation.runOnMainSync { current = backgroundColor(view) }
            if (current != null && current != previous) return current!!
            SystemClock.sleep(100)
        }
        throw AssertionError("native theme probe did not change background")
    }

    private fun assertNoWebView(activity: MainActivity) {
        var present = false
        instrumentation.runOnMainSync { present = containsWebView(activity.window.decorView) }
        assertFalse("Native STX route created a WebView instance", present)
    }

    private fun assertScrolls(scroll: ScrollView) {
        var viewportHeight = 0
        var contentHeight = 0
        repeat(50) {
            var moved = false
            instrumentation.runOnMainSync {
                viewportHeight = scroll.height
                contentHeight = scroll.getChildAt(0)?.height ?: 0
                if (contentHeight > viewportHeight) {
                    scroll.scrollTo(0, contentHeight - viewportHeight)
                    moved = scroll.scrollY > 0
                }
            }
            if (moved) return
            SystemClock.sleep(100)
        }
        throw AssertionError(
            "native ScrollView did not move through overflow content " +
                "(viewport=$viewportHeight, content=$contentHeight, offset=${scroll.scrollY})"
        )
    }

    private fun assertTabTapInterruptsSettlingSwipe(index: Int, id: String, expected: String) {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        val previousScale = Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f)
        fun animatorScale(value: Float) {
            android.os.ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(
                "settings put global animator_duration_scale $value",
            )).use { it.readBytes() }
        }
        try {
            animatorScale(1f)
            awaitText(activity, "navigation-home-state", "Home state: Ada/0")
            click(activity, "navigation-increment")
            awaitText(activity, "navigation-home-state", "Home state: Ada/1")
            assertTrue("interruption coverage requires real animator timing", Settings.Global.getFloat(
                context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f,
            ) > 0f)
            val chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                ?: throw AssertionError("native chrome did not mount")
            instrumentation.runOnMainSync {
                val dx = -chrome.content.width * 0.65f
                assertTrue("native swipe did not start", chrome.onTabSwipeStart?.invoke(
                    dx, chrome.width * 0.85f, chrome.content.top + chrome.content.height * 0.85f,
                ) == true)
                chrome.onTabSwipeMove?.invoke(dx)
                chrome.onTabSwipeEnd?.invoke(dx, false)
                // Same UI turn, before the 180ms completion callback runs.
                chrome.onTab?.invoke(index)
            }
            SystemClock.sleep(500)
            awaitText(activity, id, expected)
            instrumentation.runOnMainSync {
                assertEquals("an interrupted preview remained attached", 1, chrome.content.childCount)
                assertEquals(0f, chrome.content.getChildAt(0).translationX, 0.01f)
                val title = if (index == 0) "Home" else "Summary"
                assertTrue("the owning tab lacks native selected accessibility state", find(activity.window.decorView, title)?.isSelected == true)
            }
            instrumentation.runOnMainSync {
                val dx = chrome.content.width * if (index == 0) -0.1f else 0.1f
                assertTrue("an interrupted swipe blocked the next gesture", chrome.onTabSwipeStart?.invoke(
                    dx, chrome.width * 0.5f, chrome.content.top + chrome.content.height * 0.85f,
                ) == true)
                chrome.onTabSwipeMove?.invoke(dx)
                chrome.onTabSwipeEnd?.invoke(dx, true)
            }
            SystemClock.sleep(400)
            awaitText(activity, id, expected)
            assertNoWebView(activity)
        } finally {
            animatorScale(previousScale)
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun nativeParameterConstraintsKeepReservedWebsiteNamesOutsideProfiles() {
        val table = JSONObject().put("/:username", "Profile").put("/me", "Account")
        val rule = JSONObject().put("pattern", "[a-z0-9]+(?:-[a-z0-9]+)*")
            .put("exclude", JSONArray().put("terms").put("Privacy").put("health-safety")).put("normalize", "lowercase")
        fun configured(value: Any): CraftNativeRoutes = CraftNativeRoutes(JSONObject().put("nativeScreens", table)
            .put("nativeScreenConstraints", JSONObject().put("/:username", JSONObject().put("username", value))))
        val routes = configured(rule)
        for (path in listOf("/terms", "/TERMS?username=ava", "/%74erms", "/privacy", "/health-safety", "/-invalid", "/ava%2Fsmith", "/ava%0A", "/ava_smith", "/ſ", "/ß", "/İ", "/ı")) {
            assertEquals("Reserved or invalid path $path became a profile", null, routes.match(path))
        }
        assertEquals("Profile", routes.match("/ava-smith")?.screen)
        assertEquals("k", routes.match("/K")?.params?.getString("username"))
        val query = routes.match("/AVA?username=terms&view=week")!!
        assertEquals("ava", query.params.getString("username"))
        assertEquals("week", query.params.getString("view"))
        assertEquals("Account", routes.match("/me")?.screen)
        for (invalid in listOf(JSONObject().put("pattern", "["), JSONObject().put("normalize", "uppercase"), JSONObject().put("normalize", true), JSONObject().put("normalize", JSONObject.NULL), JSONObject().put("ignoreCase", true), JSONObject().put("unknown", true), JSONObject().put("exclude", JSONArray().put(1)), JSONArray())) {
            assertEquals(null, configured(invalid).match("/ava"))
        }
        assertEquals(null, CraftNativeRoutes(JSONObject().put("nativeScreens", table).put("nativeScreenConstraints", JSONArray())).match("/ava"))
        assertEquals("Profile", CraftNativeRoutes(JSONObject().put("nativeScreens", table)).match("/terms")?.screen)
    }

    @Test
    fun firstInterceptedMoveAdvancesTabBeforeAnotherTouchArrives() {
        instrumentation.runOnMainSync {
            val chrome = CraftNativeChrome(instrumentation.targetContext, listOf(
                CraftNativeTab("/", "Home", "house"),
                CraftNativeTab("/details", "Details", "doc.text"),
            ))
            chrome.content.addView(Button(instrumentation.targetContext), ViewGroup.LayoutParams(-1, -1))
            chrome.measure(
                View.MeasureSpec.makeMeasureSpec(1000, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(2000, View.MeasureSpec.EXACTLY),
            )
            chrome.layout(0, 0, 1000, 2000)
            val moved = mutableListOf<Float>()
            var starts = 0
            var cancelled = false
            chrome.onTabSwipeStart = { _, _, _ -> starts++; true }
            chrome.onTabSwipeMove = { moved += it }
            chrome.onTabSwipeEnd = { _, wasCancelled -> cancelled = wasCancelled }
            val downTime = SystemClock.uptimeMillis()
            fun touch(action: Int, x: Float, offset: Long) {
                val event = MotionEvent.obtain(downTime, downTime + offset, action, x, 500f, 0)
                try { chrome.dispatchTouchEvent(event) } finally { event.recycle() }
            }
            touch(MotionEvent.ACTION_DOWN, 800f, 0)
            touch(MotionEvent.ACTION_MOVE, 400f, 16)
            assertEquals("one move should acquire the native tab gesture", 1, starts)
            assertEquals("interception must apply the distance already travelled", listOf(-400f), moved)
            touch(MotionEvent.ACTION_MOVE, 300f, 32)
            assertEquals(listOf(-400f, -500f), moved)
            touch(MotionEvent.ACTION_CANCEL, 300f, 48)
            assertTrue("cancel must still finish the acquired gesture", cancelled)
        }
    }

    @Test
    fun selectedTabIconPolicyFollowsNativeSelectionAndSurvivesLiveReadingCleanup() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        val previousScale = Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f)
        fun animatorScale(value: Float) {
            android.os.ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(
                "settings put global animator_duration_scale $value",
            )).use { it.readBytes() }
        }
        try {
            animatorScale(1f)
            awaitView(activity, "navigation-home-state")
            var ready = false
            repeat(30) {
                if (!ready) {
                    instrumentation.runOnMainSync {
                        ready = activity.hasWindowFocus() && android.animation.ValueAnimator.areAnimatorsEnabled()
                    }
                    if (!ready) SystemClock.sleep(100)
                }
            }
            assertTrue("pulse coverage requires the focused native window and enabled animations", ready)
            instrumentation.runOnMainSync {
                val chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                    ?: throw AssertionError("native chrome did not mount")
                val configured = CraftNativeRoutes(org.json.JSONObject().put("tabs", org.json.JSONArray().put(
                    org.json.JSONObject().put("id", "/health").put("title", "Health").put("symbol", "heart")
                        .put("selectedSymbol", "heart.fill").put("selectedIconTint", "#ff3b30").put("selectedIconPulse", false),
                ))).tabs.single()
                val configuredChrome = CraftNativeChrome(activity, listOf(configured))
                assertEquals(CraftTabIconAppearance("heart.fill", Color.parseColor("#ff3b30"), false), configuredChrome.tabIconAppearance(0, true))
                // `tintColor` is the chrome's accent where the app set one: Back is drawn in it, where
                // the system blue was. A value that is no colour keeps the blue.
                val tint = Color.parseColor("#dd0f15")
                assertEquals(tint, CraftNativeRoutes(org.json.JSONObject().put("tintColor", "#dd0f15")).tintColor)
                assertEquals(null, CraftNativeRoutes(org.json.JSONObject().put("tintColor", "not a colour")).tintColor)
                assertEquals(null, CraftNativeRoutes(org.json.JSONObject()).tintColor)
                val backField = CraftNativeChrome::class.java.getDeclaredField("backButton").apply { isAccessible = true }
                val tintedChrome = CraftNativeChrome(activity, listOf(configured), tintColor = tint)
                tintedChrome.apply(org.json.JSONObject().put("title", "Inbox"), 1, "Inbox")
                assertEquals(tint, (backField.get(tintedChrome) as ImageView).imageTintList?.defaultColor)
                configuredChrome.apply(org.json.JSONObject().put("title", "Inbox"), 1, "Inbox")
                val systemBlue = (backField.get(configuredChrome) as ImageView).imageTintList?.defaultColor
                assertTrue("an app without a tint keeps the system blue", systemBlue == Color.parseColor("#0A84FF") || systemBlue == Color.parseColor("#007AFF"))
                val blankChrome = CraftNativeChrome(activity, listOf(configured.copy(selectedSymbol = " \n ")))
                assertEquals("heart", blankChrome.tabIconAppearance(0, true).symbol)
                fun patch(item: org.json.JSONObject) {
                    chrome.apply(org.json.JSONObject().put("tabItem", item.put("id", "/")), 0, "Home")
                }
                patch(org.json.JSONObject().put("selectedSymbol", "heart.fill").put("selectedIconTint", "#ff3b30").put("selectedIconPulse", true))
                chrome.selectTab(0)
                val cell = find(chrome, "craft-tab-/") as LinearLayout
                val icon = cell.getChildAt(0) as TextView
                assertEquals(CraftTabIconAppearance("heart.fill", Color.parseColor("#ff3b30"), true), chrome.tabIconAppearance(0, true))
                assertEquals(Color.parseColor("#ff3b30"), icon.currentTextColor)
                assertTrue("selected filled icon was not rendered", icon.foreground != null || icon.text.toString() == "♥")
                assertTrue("the selected native icon never started its pulse", icon.animation is android.view.animation.AlphaAnimation)
                assertFalse("reduced motion must suppress animation", chrome.tabIconAppearance(0, false).pulse)
                chrome.selectTab(1)
                assertFalse("inactive tab kept its selection pulse", chrome.tabIconAppearance(0, true).pulse)
                assertTrue("inactive tab kept its selected symbol", chrome.tabIconAppearance(0, true).symbol != "heart.fill")
                assertTrue("inactive tab retained its animation", icon.animation == null)
                chrome.selectTab(0)
                val resumedPulse = icon.animation
                assertTrue("returning to the owning tab did not resume its pulse", resumedPulse is android.view.animation.AlphaAnimation)
                patch(org.json.JSONObject().put("selectedSymbol", " \n "))
                assertTrue("blank overrides must restore the base symbol", chrome.tabIconAppearance(0, true).symbol != "heart.fill")
                patch(org.json.JSONObject().put("selectedSymbol", " heart.fill "))
                assertEquals("heart.fill", chrome.tabIconAppearance(0, true).symbol)
                patch(org.json.JSONObject().put("title", "145 bpm").put("iconTint", "#ff3b30").put("iconPulse", true))
                assertSame("a live caption restarted the native pulse", resumedPulse, icon.animation)
                patch(org.json.JSONObject().put("title", org.json.JSONObject.NULL).put("iconTint", org.json.JSONObject.NULL).put("iconPulse", false))
                assertSame("caption cleanup interrupted the selected pulse", resumedPulse, icon.animation)
                assertEquals("Home", (cell.getChildAt(1) as TextView).text.toString())
                assertEquals(CraftTabIconAppearance("heart.fill", Color.parseColor("#ff3b30"), true), chrome.tabIconAppearance(0, true))
                assertTrue("caption cleanup changed the owning native tab", cell.isSelected)
                patch(org.json.JSONObject().put("iconPulse", true).put("selectedIconPulse", false))
                assertFalse("explicit false must override legacy pulse", chrome.tabIconAppearance(0, true).pulse)
                assertTrue(icon.animation == null)
                patch(org.json.JSONObject().put("selectedSymbol", org.json.JSONObject.NULL).put("selectedIconTint", "invalid").put("selectedIconPulse", org.json.JSONObject.NULL))
                assertTrue("null must restore the legacy pulse", chrome.tabIconAppearance(0, true).pulse)
                assertTrue(chrome.tabIconAppearance(0, true).symbol != "heart.fill")
                assertTrue(chrome.tabIconAppearance(0, true).tint == null)
            }
        } finally {
            animatorScale(previousScale)
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun keptPrivateImageLoadsOfflineWithoutEnteringPublicCache() {
        val context = instrumentation.targetContext
        val address = "https://kept-image.invalid/${java.util.UUID.randomUUID()}.png"
        val kept = CraftNativeMedia.file(context, address)
        kept.parentFile!!.mkdirs()
        val pixels = Bitmap.createBitmap(7, 5, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.RED) }
        kept.outputStream().use { assertTrue(pixels.compress(Bitmap.CompressFormat.PNG, 100, it)) }
        pixels.recycle()
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        var resumeScreenMessages: (() -> Unit)? = null
        try {
            awaitView(activity, "selectable-native-text")
            // Exercise the actual renderer on the mounted screen, without a
            // public test-only host API or a fake ImageView implementation.
            // This test owns the protocol document directly. Home's runtime
            // must not keep sending mutations for its replaced document: a
            // revision mismatch makes STX redraw Home over the test image.
            instrumentation.runOnMainSync {
                val screens = MainActivity::class.java.getDeclaredField("screens").apply { isAccessible = true }
                    .get(activity) as List<*>
                val screen = requireNotNull(screens.last())
                val active = screen.javaClass.getDeclaredField("active").apply { isAccessible = true }
                val wasActive = active.getBoolean(screen)
                active.setBoolean(screen, false)
                resumeScreenMessages = { active.setBoolean(screen, wasActive) }
            }
            var revision = 0
            fun render(uri: String) {
                val screens = MainActivity::class.java.getDeclaredField("screens").apply { isAccessible = true }
                    .get(activity) as List<*>
                val screen = requireNotNull(screens.last())
                val source = org.json.JSONObject().put("uri", uri)
                    .put("headers", org.json.JSONObject().put("Authorization", "Bearer private-fixture"))
                if (revision == 0) {
                    val method = MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, org.json.JSONObject::class.java)
                        .apply { isAccessible = true }
                    method.invoke(activity, screen, org.json.JSONObject().put("id", "kept-image").put("type", "Image")
                        .put("props", org.json.JSONObject().put("key", "kept").put("testID", "kept").put("source", source)))
                } else {
                    // Update the mounted protocol node, as a bound src does.
                    // Replacing the whole fixture document and inspecting a
                    // retained reference cannot establish which view is live.
                    val method = MainActivity::class.java.getDeclaredMethod("applyMutation", screen.javaClass, org.json.JSONObject::class.java)
                        .apply { isAccessible = true }
                    method.invoke(activity, screen, org.json.JSONObject()
                        .put("version", 1).put("batchId", "kept-$revision")
                        .put("baseRevision", revision - 1).put("revision", revision)
                        .put("operations", JSONArray().put(org.json.JSONObject()
                            .put("op", "updateNode").put("id", "kept-image")
                            .put("patch", org.json.JSONObject().put("props", org.json.JSONObject().put("source", source))))))
                }
                revision++
            }
            instrumentation.runOnMainSync { render(address) }
            val image = awaitView(activity, "kept") { it is ImageView && it.drawable != null } as ImageView
            instrumentation.runOnMainSync {
                val bitmap = (image.drawable as android.graphics.drawable.BitmapDrawable).bitmap
                assertEquals(7, bitmap.width)
                assertEquals(5, bitmap.height)
                assertEquals(Color.RED, bitmap.getPixel(3, 2))
                assertTrue(CraftNativeImageCache(java.io.File(context.cacheDir, "craft-native-images")).read(address) == null)
                render(kept.toURI().toString())
                assertSame("source updates must retain the mounted image", image, find(activity.window.decorView, "kept"))
                assertTrue("kept bytes must not allow arbitrary file URLs", image.drawable == null)
                assertTrue(image.contentDescription.toString().contains("Unsupported image source"))
                render(address)
                render("data:image/png;base64,invalid")
            }
            SystemClock.sleep(200)
            instrumentation.runOnMainSync {
                assertTrue("late local pixels replaced the new source", image.drawable == null)
                assertSame(image, find(activity.window.decorView, "kept"))
                kept.writeBytes(byteArrayOf(1, 2, 3))
                render(address)
            }
            awaitView(activity, "kept") { it.contentDescription?.contains("Image download failed") == true }
            instrumentation.runOnMainSync { assertTrue("corrupt kept file reused decoded pixels", image.drawable == null) }
        } finally {
            kept.delete()
            instrumentation.runOnMainSync {
                // Restore the lifecycle flag before ordinary teardown so the
                // host still cancels Home's pending capabilities and timers.
                resumeScreenMessages?.invoke()
                activity.finishAndRemoveTask()
            }
            instrumentation.waitForIdleSync()
        }
    }

    /**
     * A family set on a screen's root reaches every text control below it,
     * as the web's cascade does: through containers, into FlatList rows drawn
     * later, and across a targeted update of one subtree. A control's own
     * family wins; with no family anywhere the platform font stays.
     */
    @Test
    fun fontFamilyIsInheritedFromAncestorsThroughListsAndTargetedUpdates() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        var resumeScreenMessages: (() -> Unit)? = null
        fun monospaced(id: String): Boolean {
            val view = requireNotNull(find(activity.window.decorView, id) as? TextView) { id }
            return abs(view.paint.measureText("iii") - view.paint.measureText("WWW")) < 0.1f
        }
        fun screen(): Any {
            val screens = MainActivity::class.java.getDeclaredField("screens").apply { isAccessible = true }
                .get(activity) as List<*>
            return requireNotNull(screens.last())
        }
        fun render(rootFamily: String?) {
            val screen = screen()
            fun text(id: String, style: org.json.JSONObject = org.json.JSONObject()) = org.json.JSONObject()
                .put("id", id).put("type", "Text").put("props", org.json.JSONObject().put("testID", id))
                .put("style", style).put("children", JSONArray().put("iii WWW"))
            val rootStyle = org.json.JSONObject().put("flex", 1)
            if (rootFamily != null) rootStyle.put("fontFamily", rootFamily)
            val document = org.json.JSONObject().put("id", "font-root").put("type", "View").put("style", rootStyle)
                .put("children", JSONArray()
                    .put(org.json.JSONObject().put("id", "font-box").put("type", "View").put("children", JSONArray()
                        .put(org.json.JSONObject().put("id", "font-inner").put("type", "View").put("children", JSONArray()
                            .put(text("font-deep"))
                            .put(org.json.JSONObject().put("id", "font-button").put("type", "Button")
                                .put("props", org.json.JSONObject().put("testID", "font-button").put("title", "iii WWW")))
                            .put(org.json.JSONObject().put("id", "font-input").put("type", "TextInput")
                                .put("props", org.json.JSONObject().put("testID", "font-input").put("value", "iii WWW")))))
                        .put(text("font-own", org.json.JSONObject().put("fontFamily", "serif")))))
                    .put(org.json.JSONObject().put("id", "font-list").put("type", "FlatList")
                        .put("props", org.json.JSONObject().put("testID", "font-list"))
                        .put("style", org.json.JSONObject().put("height", 120))
                        .put("children", JSONArray().put(org.json.JSONObject().put("id", "font-row").put("type", "View")
                            .put("props", org.json.JSONObject().put("key", "font-row"))
                            .put("children", JSONArray().put(text("font-row-text")))))))
            MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, org.json.JSONObject::class.java)
                .apply { isAccessible = true }
                .invoke(activity, screen, document)
        }
        try {
            awaitView(activity, "selectable-native-text")
            // This test owns the protocol document: Home's runtime must not
            // redraw over it (see keptPrivateImageLoadsOfflineWithoutEnteringPublicCache).
            instrumentation.runOnMainSync {
                val screen = screen()
                val active = screen.javaClass.getDeclaredField("active").apply { isAccessible = true }
                val wasActive = active.getBoolean(screen)
                active.setBoolean(screen, false)
                resumeScreenMessages = { active.setBoolean(screen, wasActive) }
                render("'Missing Brand', monospace")
            }
            awaitView(activity, "font-row-text")
            instrumentation.runOnMainSync {
                assertTrue("from a grandparent container", monospaced("font-deep"))
                assertTrue("a button's title", monospaced("font-button"))
                assertTrue("an input", monospaced("font-input"))
                assertTrue("a FlatList row drawn later", monospaced("font-row-text"))
                assertFalse("an explicit family wins", monospaced("font-own"))

                // A targeted update redraws one subtree without its ancestors.
                val deep = find(activity.window.decorView, "font-deep")
                val screen = screen()
                val result = MainActivity::class.java.getDeclaredMethod("applyMutation", screen.javaClass, org.json.JSONObject::class.java)
                    .apply { isAccessible = true }
                    .invoke(activity, screen, org.json.JSONObject()
                        .put("version", 1).put("batchId", "font-1").put("baseRevision", 0).put("revision", 1)
                        .put("operations", JSONArray().put(org.json.JSONObject()
                            .put("op", "updateNode").put("id", "font-deep")
                            .put("patch", org.json.JSONObject().put("style", org.json.JSONObject().put("fontSize", 20))))))
                assertFalse("a targeted update", (result as CraftNativeMutationResult).requiresFullRender)
                assertSame(deep, find(activity.window.decorView, "font-deep"))
                assertTrue("a subtree update keeps the inherited family", monospaced("font-deep"))

                // The same views without a family anywhere: the platform font.
                render(null)
                assertFalse(monospaced("font-deep"))
                assertFalse(monospaced("font-input"))
            }
            // Rows rebind when only an ancestor's family changes.
            awaitView(activity, "font-row-text") { view ->
                view is TextView && abs(view.paint.measureText("iii") - view.paint.measureText("WWW")) >= 0.1f
            }
        } finally {
            instrumentation.runOnMainSync {
                resumeScreenMessages?.invoke()
                activity.finishAndRemoveTask()
            }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun selectableTextUsesNativeTextSelection() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            val text = awaitView(activity, "selectable-native-text") as TextView
            instrumentation.runOnMainSync {
                assertTrue("selectable Text must expose Android's selection model", text.isTextSelectable)
                assertTrue("selectable Text must be focusable for the copy menu", text.isFocusable)
            }
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun navigationTitleColorsBelongToTheCurrentScreenAndCanReset() {
        val activity = instrumentation.startActivitySync(
            Intent(instrumentation.targetContext, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "navigation-home-state")
            instrumentation.runOnMainSync {
                val chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                    ?: throw AssertionError("native chrome did not mount")
                fun labels(view: View): List<TextView> =
                    (if (view is TextView && view.text.toString() == "Branded") listOf(view) else emptyList()) +
                        (if (view is ViewGroup) (0 until view.childCount).flatMap { labels(view.getChildAt(it)) } else emptyList())
                val options = org.json.JSONObject().put("title", "Branded")
                chrome.apply(options, 0, "Branded")
                val baseline = labels(chrome).first().currentTextColor
                options.put("titleColor", "#e5f4e8").put("backgroundColor", "#0b1b16")
                for (large in listOf(true, false)) {
                    chrome.apply(options.put("largeTitle", large), 0, "Branded")
                    assertTrue("native title labels did not mount", labels(chrome).isNotEmpty())
                    for (label in labels(chrome)) assertEquals(Color.parseColor("#e5f4e8"), label.currentTextColor)
                }
                options.put("titleColor", org.json.JSONObject.NULL).put("backgroundColor", org.json.JSONObject.NULL)
                chrome.apply(options, 0, "Branded")
                for (label in labels(chrome)) assertEquals(baseline, label.currentTextColor)
                chrome.apply(org.json.JSONObject().put("title", "Branded"), 0, "Branded")
                for (label in labels(chrome)) assertEquals(baseline, label.currentTextColor)
            }
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    /**
     * `backButton`: a screen's own symbol where Back is (#527).
     *
     * `leftButtons` sit beside Back, so a screen that closes rather than goes
     * back could not put an X in the arrow's place. Read off the real chrome:
     * the same view, at the same depths, with the same tap.
     */
    @Test
    fun aScreenCanDrawItsBackAsACloseButton() {
        val activity = instrumentation.startActivitySync(
            Intent(instrumentation.targetContext, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "navigation-home-state")
            instrumentation.runOnMainSync {
                val chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                    ?: throw AssertionError("native chrome did not mount")
                val back = CraftNativeChrome::class.java.getDeclaredField("backButton").apply { isAccessible = true }.get(chrome) as ImageView
                fun options(backButton: Any?) = org.json.JSONObject().put("title", "Inbox").apply {
                    if (backButton != null) put("backButton", backButton)
                }
                fun spec(symbol: String, label: String? = null) = org.json.JSONObject().put("symbol", symbol).apply {
                    if (label != null) put("accessibilityLabel", label)
                }
                /** What the button draws, as pixels: a tinted drawable is its own object each time. */
                fun picture(): Bitmap {
                    val bitmap = Bitmap.createBitmap(48, 48, Bitmap.Config.ARGB_8888)
                    val drawable = back.drawable
                    val bounds = android.graphics.Rect(drawable.bounds)
                    drawable.setBounds(0, 0, 48, 48)
                    drawable.draw(android.graphics.Canvas(bitmap))
                    drawable.bounds = bounds
                    return bitmap
                }
                chrome.apply(options(null), 1, "Inbox")
                assertEquals(View.VISIBLE, back.visibility)
                assertEquals("Back", back.contentDescription)
                val arrow = picture()

                chrome.apply(options(spec("xmark", "Close messages")), 1, "Inbox")
                assertEquals(View.VISIBLE, back.visibility)
                assertEquals("Close messages", back.contentDescription)
                assertFalse("the arrow gives way to the screen's own symbol", picture().sameAs(arrow))
                val close = back.drawable

                // The same options again keep the same picture, and the tap is Back's.
                chrome.apply(options(spec("xmark", "Close messages")), 1, "Inbox")
                assertSame(close, back.drawable)
                val previous = chrome.onBack
                var went = 0
                chrome.onBack = { went++ }
                back.performClick()
                chrome.onBack = previous
                assertEquals("the screen's own symbol is still the back button", 1, went)

                // Its label defaults by what it is.
                chrome.apply(options(spec("xmark")), 1, "Inbox")
                assertEquals("Close", back.contentDescription)

                // Its colour is the bars' accent unless it says otherwise, as a
                // header button's is (#545): neutral, and a colour wins.
                val accent = back.imageTintList!!.defaultColor
                val accented = picture()
                chrome.apply(options(spec("xmark").put("variant", "neutral")), 1, "Inbox")
                val neutral = back.imageTintList!!.defaultColor
                assertTrue("neutral is not the accent", neutral != accent)
                assertTrue("neutral is black or white, by the bar", Color.red(neutral) == Color.green(neutral) || neutral == Color.parseColor("#1C1C1E"))
                assertFalse("and the symbol is drawn in it", picture().sameAs(accented))
                chrome.apply(options(spec("xmark").put("variant", "neutral").put("color", "#ff0000")), 1, "Inbox")
                assertEquals(Color.parseColor("#ff0000"), back.imageTintList!!.defaultColor)
                chrome.apply(options(spec("xmark")), 1, "Inbox")
                assertEquals(accent, back.imageTintList!!.defaultColor)
                assertTrue("back in the accent", picture().sameAs(accented))

                // The first screen of a stack has no back button to draw.
                chrome.apply(options(spec("xmark")), 0, "Inbox")
                assertEquals(View.GONE, back.visibility)

                // A symbol the host has nothing for leaves the arrow, and so
                // does a screen that asks for nothing: the next screen's bar
                // is its own.
                chrome.apply(options(spec("craft.no.such.symbol", "Close")), 1, "Inbox")
                assertEquals("Back", back.contentDescription)
                assertTrue("an unknown symbol leaves the arrow", picture().sameAs(arrow))
                chrome.apply(options(spec("xmark")), 1, "Inbox")
                assertFalse(picture().sameAs(arrow))
                chrome.apply(options(org.json.JSONObject.NULL), 1, "Details")
                assertEquals("Back", back.contentDescription)
                assertTrue("null restores the arrow", picture().sameAs(arrow))
                chrome.apply(options(spec("xmark")), 1, "Inbox")
                chrome.apply(options(null), 1, "Details")
                assertEquals("Back", back.contentDescription)
                assertTrue("a screen that asks for nothing has the arrow", picture().sameAs(arrow))
            }
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    /**
     * `tabBarHiddenWhenPushed` on the real chrome, at real depths (#493).
     *
     * The option was honoured here and nowhere else in Craft until UIKit was
     * given the same depth gate, so this is the host half of that: the
     * generated-source contract test proves both hosts read the key, and this
     * proves the view actually moves.
     *
     * Four states, because the interesting ones are the two that must *not*
     * happen: a root screen that asks for it keeps the bar, and a pushed
     * screen that never asked keeps it too. Without those the test would pass
     * on a chrome that simply hid the bar whenever anything was pushed.
     */
    @Test
    fun tabBarHidesOncePushedOnlyWhenTheScreenAsksForIt() {
        val activity = instrumentation.startActivitySync(
            Intent(instrumentation.targetContext, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "navigation-home-state")
            fun chrome(): CraftNativeChrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                ?: throw AssertionError("native chrome did not mount")
            // The chrome keeps the row private, so it is reached through a tab
            // cell and up to the chrome's own child. How deeply the cell sits
            // inside the row is the chrome's business, not this test's.
            fun tabRow(): View {
                var row: View? = null
                instrumentation.runOnMainSync {
                    val host = chrome()
                    var candidate: View = find(host, "craft-tab-/") ?: throw AssertionError("the tab bar did not mount")
                    while (candidate.parent !== host) {
                        candidate = candidate.parent as? View ?: throw AssertionError("a tab cell was not inside the chrome")
                    }
                    row = candidate
                }
                return row!!
            }
            fun applyOptions(depth: Int, asksToHideOnPush: Boolean) {
                instrumentation.runOnMainSync {
                    val options = org.json.JSONObject().put("title", "Home")
                    if (asksToHideOnPush) options.put("tabBarHiddenWhenPushed", true)
                    chrome().apply(options, depth, "Home")
                }
            }
            // The bar animates away and only becomes GONE in the animation's
            // end action, so the end state is waited for rather than read in
            // the same main-thread pass that asked for it.
            fun awaitVisibility(expected: Int, why: String) {
                val row = tabRow()
                var actual = -1
                repeat(50) {
                    instrumentation.runOnMainSync { actual = row.visibility }
                    if (actual == expected) return
                    SystemClock.sleep(100)
                }
                throw AssertionError("$why: expected visibility $expected, saw $actual")
            }

            applyOptions(depth = 0, asksToHideOnPush = true)
            awaitVisibility(View.VISIBLE, "a stack root that asks to hide the bar on push must keep it")

            applyOptions(depth = 1, asksToHideOnPush = true)
            awaitVisibility(View.GONE, "a pushed screen that asked for it must lose the bar")

            applyOptions(depth = 0, asksToHideOnPush = true)
            awaitVisibility(View.VISIBLE, "returning to the stack root must bring the bar back")

            applyOptions(depth = 1, asksToHideOnPush = false)
            awaitVisibility(View.VISIBLE, "a pushed screen that never asked must keep the bar")
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    /**
     * lastsoulultra#46: `contentUnderBar` lets a screen's content run up behind
     * the status bar and the bar, which stays below the status bar and is drawn
     * transparent on top; the page hears the bar inset once, in dp.
     */
    @Test
    fun contentUnderBarRunsTheContentBehindATransparentBar() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "navigation-home-state")
            val updateSafeArea = MainActivity::class.java.getDeclaredMethod("updateSafeAreaViews").apply { isAccessible = true }
            lateinit var chrome: CraftNativeChrome
            val insets = mutableListOf<Int>()
            var statusTop = 0
            instrumentation.runOnMainSync {
                chrome = findType(activity.window.decorView, CraftNativeChrome::class.java) ?: throw AssertionError("native chrome did not mount")
                statusTop = (chrome.parent as View).paddingTop
                chrome.onBarInset = { insets += it }
                chrome.apply(org.json.JSONObject().put("title", "Backyard").put("contentUnderBar", true), 0, "Home")
                updateSafeArea.invoke(activity)
            }
            instrumentation.waitForIdleSync()
            instrumentation.runOnMainSync {
                val root = chrome.parent as View
                assertEquals("the root no longer pads for the status bar", 0, root.paddingTop)
                // Measured from the root, not the window: before API 35 the
                // activity is not edge to edge, so the system keeps the whole
                // root below the status bar and statusTop is 0.
                val rootAt = IntArray(2).also { root.getLocationInWindow(it) }
                val body = chrome.getChildAt(chrome.childCount - 2)
                val bodyAt = IntArray(2).also { body.getLocationInWindow(it) }
                assertEquals("the content starts at the top of the root", rootAt[1], bodyAt[1])
                val bar = chrome.getChildAt(0)
                val barAt = IntArray(2).also { bar.getLocationInWindow(it) }
                assertEquals("the bar stays below the status bar", rootAt[1] + statusTop, barAt[1])
                assertTrue("the bar is drawn over the content", bar.translationZ > body.translationZ)
                val density = activity.resources.displayMetrics.density
                assertEquals(listOf(kotlin.math.round((statusTop + 56 * density) / density).toInt()), insets)
                chrome.apply(org.json.JSONObject().put("title", "Home"), 0, "Home")
                updateSafeArea.invoke(activity)
                assertEquals("off again, the root pads for the status bar", statusTop, root.paddingTop)
            }
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    /**
     * lastsoulultra#38, option A: `layout: 'beside'` keeps the primary action
     * alone in the tab row, round and as tall as the pill, and the pill
     * narrows by exactly the room it takes.
     */
    @Test
    fun besideAccessoryStandsAloneInTheTabRowAndThePillNarrowsForIt() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "navigation-home-state")
            lateinit var chrome: CraftNativeChrome
            var pillAlone = 0
            instrumentation.runOnMainSync {
                chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                    ?: throw AssertionError("native chrome did not mount")
                pillAlone = (find(chrome, "craft-tab-/")?.parent as View).width
                chrome.apply(org.json.JSONObject().put("tabAccessory", org.json.JSONObject(
                    """{"path":"/m/add","layout":"beside","title":"Hinzufügen","symbol":"plus","badge":"2","companions":[{"path":"/m/messages","title":"Nachrichten","symbol":"message"}]}"""
                )), 0, "Home")
            }
            instrumentation.waitForIdleSync()
            instrumentation.runOnMainSync {
                val add = find(chrome, "Hinzufügen, 2") ?: throw AssertionError("the Add button did not mount")
                val pill = find(chrome, "craft-tab-/")?.parent as View
                val row = pill.parent as ViewGroup
                assertTrue("the button sits in the pill's own row", generateSequence(add.parent) { it.parent }.any { it === row })
                assertEquals("round", add.width, add.height)
                assertEquals("as tall as the pill", pill.height, add.height)
                val pillAt = IntArray(2).also { pill.getLocationOnScreen(it) }
                val addAt = IntArray(2).also { add.getLocationOnScreen(it) }
                assertEquals("in the pill's row", (pillAt[1] + pill.height / 2).toDouble(), (addAt[1] + add.height / 2).toDouble(), 1.0)
                assertTrue("beside the pill, at its trailing end", addAt[0] >= pillAt[0] + pill.width)
                val taken = add.width + (add.layoutParams as ViewGroup.MarginLayoutParams).marginStart
                assertEquals("the pill gives up exactly the button's room", (pillAlone - taken).toDouble(), pill.width.toDouble(), 2.0)
                assertNull("beside, the companions are not drawn", find(chrome, "Nachrichten")?.takeIf { it.isShown })
                chrome.apply(org.json.JSONObject().put("tabAccessory", org.json.JSONObject.NULL), 0, "Home")
            }
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    /**
     * HQ's Add button (lastsoulultra#38): a primary accessory with a menu
     * opens it on a tap instead of its path. Each choice shows its badge after
     * its title, gives TalkBack its own label, and opens with its own
     * presentation.
     */
    @Test
    fun primaryAccessoryMenuOpensOnATapAndEachChoiceKeepsItsBadgeLabelAndCover() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "navigation-home-state")
            instrumentation.runOnMainSync {
                val chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                    ?: throw AssertionError("native chrome did not mount")
                val opened = mutableListOf<Pair<String, String?>>()
                val previousOpen = chrome.onOpen
                chrome.onOpen = { path, presentation -> opened += path to presentation }
                try {
                    val spec = org.json.JSONObject("""{"path":"/m/add","title":"Hinzufügen","symbol":"plus","accessibilityLabel":"Hinzufügen","badge":"2",
                        "menu":[{"path":"/m/workouts/library?create=1","title":"Workout schreiben","symbol":"square.and.pencil"},
                                {"path":"//elsewhere","title":"Refused"},
                                {"path":"/m/messages","title":"Chat","symbol":"message","accessibilityLabel":"Chat, 2 ungelesen","badge":"2","presentation":"cover"}]}""")
                    chrome.apply(org.json.JSONObject().put("tabAccessory", spec), 0, "Home")
                    val add = find(chrome, "Hinzufügen, 2") ?: throw AssertionError("the Add button did not mount")
                    add.performClick()
                    assertTrue("a tap with a menu opens the menu, not the path", opened.isEmpty())
                    val menu = chrome.shownAccessoryMenu?.menu ?: throw AssertionError("the menu did not open")
                    assertEquals(2, menu.size())
                    assertEquals("Workout schreiben", menu.getItem(0).title.toString())
                    assertEquals("Chat  2", menu.getItem(1).title.toString())
                    if (android.os.Build.VERSION.SDK_INT >= 26) assertEquals("Chat, 2 ungelesen", menu.getItem(1).contentDescription?.toString())
                    menu.performIdentifierAction(menu.getItem(1).itemId, 0)
                    assertEquals(listOf("/m/messages" to "cover"), opened)
                    chrome.shownAccessoryMenu?.dismiss()

                    // Without a menu the same button opens its path again.
                    spec.remove("menu")
                    chrome.apply(org.json.JSONObject().put("tabAccessory", spec), 0, "Home")
                    opened.clear()
                    add.performClick()
                    assertEquals(listOf("/m/add" to null), opened)

                    // A label that already says the count reads it once.
                    spec.put("badge", "3").put("accessibilityLabel", "Hinzufügen, 3 ungelesene Nachrichten").put("accessibilityValue", "")
                    chrome.apply(org.json.JSONObject().put("tabAccessory", spec), 0, "Home")
                    assertEquals("Hinzufügen, 3 ungelesene Nachrichten", add.contentDescription?.toString())
                    spec.put("accessibilityLabel", "Hinzufügen").put("accessibilityValue", "3 neu")
                    chrome.apply(org.json.JSONObject().put("tabAccessory", spec), 0, "Home")
                    assertEquals("Hinzufügen, 3 neu", add.contentDescription?.toString())
                    spec.remove("accessibilityValue")
                    chrome.apply(org.json.JSONObject().put("tabAccessory", spec), 0, "Home")
                    assertEquals("without one, the badge is read", "Hinzufügen, 3", add.contentDescription?.toString())
                } finally {
                    chrome.onOpen = previousOpen
                    chrome.apply(org.json.JSONObject().put("tabAccessory", org.json.JSONObject.NULL), 0, "Home")
                }
            }
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun groupedAccessoryRetainsSeparateActionsAndSwitchesLayoutWithoutShrinkingTabs() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "navigation-home-state")
            instrumentation.runOnMainSync {
                val chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                    ?: throw AssertionError("native chrome did not mount")
                val spec = org.json.JSONObject("""{"path":"/capabilities","title":"Messages","symbol":"message","layout":"vertical","badge":"3","companions":[{"path":"/add","title":"Add","symbol":"plus","menu":[{"path":"/details","title":"Workout"}]}]}""")
                val options = org.json.JSONObject().put("tabAccessory", spec)
                chrome.apply(options, 0, "Home")
                val group = find(chrome, "craft-tab-accessory-group") as LinearLayout
                val companions = group.getChildAt(0) as LinearLayout
                val add = companions.getChildAt(0)
                fun primaryAction(): View = (0 until group.childCount)
                    .map(group::getChildAt)
                    .single { it.isClickable && it.visibility == View.VISIBLE }
                val messages = primaryAction()
                assertEquals(LinearLayout.VERTICAL, group.orientation)
                assertEquals("Add", add.contentDescription)
                assertEquals("Messages, 3", messages.contentDescription)
                assertEquals(add.layoutParams.height, messages.layoutParams.height)
                assertTrue(group.parent !== find(chrome, "craft-tab-/")?.parent)
                spec.put("layout", "horizontal")
                chrome.apply(options, 0, "Home")
                assertSame(group, find(chrome, "craft-tab-accessory-group"))
                assertSame(add, companions.getChildAt(0))
                assertSame(messages, primaryAction())
                assertEquals(LinearLayout.HORIZONTAL, group.orientation)
                chrome.apply(org.json.JSONObject().put("tabAccessory", org.json.JSONObject.NULL), 0, "Home")
                assertEquals(View.GONE, group.visibility)
            }
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    /**
     * #551: before anyone signs in an app has only the phone to ask for a
     * language. Device info said nothing of it here (no locale, languages
     * or time zone at all).
     */
    @Test
    fun deviceInfoListsThePhonesPreferredLanguages() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        try {
            lateinit var info: JSONObject
            lateinit var preferred: android.os.LocaleList
            scenario.onActivity { activity ->
                info = activity.performImmediateCapability("Device", "getInfo", JSONArray()).data as JSONObject
                preferred = activity.resources.configuration.locales
                val german = android.content.res.Configuration(activity.resources.configuration).apply {
                    setLocales(android.os.LocaleList.forLanguageTags("de-DE,en-US"))
                }
                val configured = activity.createConfigurationContext(german)
                val choices = CraftNativePrelude.preferredLanguages(configured)
                assertEquals("de-DE", choices.getString(0))
                assertEquals("en-US", choices.getString(1))
            }
            val languages = info.getJSONArray("languages")
            assertTrue("the phone has at least one language", languages.length() > 0)
            assertEquals("the phone's own list, in its order",
                (0 until preferred.size()).map { preferred.get(it).toLanguageTag() },
                (0 until languages.length()).map { languages.getString(it) })
            assertFalse("BCP 47 tags, not Java locale names", languages.getString(0).contains("_"))
            assertEquals(java.util.Locale.getDefault().toLanguageTag(), info.getString("locale"))
            assertEquals(java.util.TimeZone.getDefault().id, info.getString("timezone"))
        } finally {
            scenario.close()
        }
    }

    /**
     * #526: a path opened as a cover comes up over the bars, the tab row and
     * the floating actions, with bars and a stack of its own, and closes
     * back to the screen underneath as it was left. Until then a path could
     * only be pushed onto the visible tab.
     */
    /**
     * `preventRemove` (#594): a screen mid-upload, which leaving would cancel,
     * stays whichever way it is asked to go, hears what was tried, and can
     * carry the latest attempt through.
     */
    @Test
    fun aScreenThatPreventsRemovalStaysUntilItProceeds() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        lateinit var activity: MainActivity
        fun <T> onMain(read: () -> T): T {
            var value: T? = null
            scenario.onActivity { value = read() }
            @Suppress("UNCHECKED_CAST")
            return value as T
        }
        fun field(name: String): Any? = MainActivity::class.java.getDeclaredField(name).apply { isAccessible = true }.get(activity)
        fun member(target: Any, name: String): Any? = target.javaClass.getDeclaredField(name).apply { isAccessible = true }.get(target)
        fun open(path: String, presentation: String? = null) {
            scenario.onActivity {
                MainActivity::class.java.getDeclaredMethod("navigateOpen", String::class.java, Boolean::class.javaPrimitiveType,
                    Boolean::class.javaPrimitiveType, JSONObject::class.java, String::class.java)
                    .apply { isAccessible = true }.invoke(activity, path, false, false, JSONObject(), presentation)
            }
            InstrumentationRegistry.getInstrumentation().waitForIdleSync()
        }
        fun stack(): List<*> = onMain { (field("screens") as List<*>).toList() }
        fun coverPath(): String? = onMain { field("cover")?.let { member(it, "path") as String } }
        fun visiblePath(): String? = onMain { field("visibleScreen")?.let { member(it, "path") as String? } }
        fun await(message: String, ready: () -> Boolean) {
            repeat(60) {
                if (ready()) return
                SystemClock.sleep(100)
            }
            throw AssertionError("$message; cover ${coverPath()}, visible ${visiblePath()}, stack ${stack().size}")
        }
        fun systemBack() {
            scenario.onActivity { activity.onBackPressedDispatcher.onBackPressed() }
            InstrumentationRegistry.getInstrumentation().waitForIdleSync()
        }
        fun visible(): Any = requireNotNull(onMain { field("visibleScreen") })
        fun evaluate(screen: Any, source: String): String =
            (member(screen, "isolate") as androidx.javascriptengine.JavaScriptIsolate).evaluateJavaScriptAsync(source).get(5, java.util.concurrent.TimeUnit.SECONDS)
        fun preventing(screen: Any): Boolean = onMain { (member(screen, "options") as JSONObject).optBoolean("preventRemove") }
        fun setOptions(screen: Any, json: String) {
            await("the screen's script is up") { evaluate(screen, "typeof globalThis.craft?.navigation?.setOptions") == "function" }
            evaluate(screen, "craft.navigation.setOptions($json); 'ok'")
        }
        // What the screen hears: every REMOVE_BLOCKED, beside what it handled before.
        fun listen(screen: Any) {
            await("the screen's script is up") { evaluate(screen, "typeof globalThis.craft?.navigation?.setOptions") == "function" }
            evaluate(screen, "globalThis.__removals = []; const prior = globalThis.__stxNativeCallback; " +
                "globalThis.__stxNativeCallback = json => { const m = JSON.parse(json); if (m.type === 'REMOVE_BLOCKED') __removals.push(m.payload); return prior && prior(json); }; 'ready'")
        }
        fun removals(screen: Any) = org.json.JSONArray(evaluate(screen, "JSON.stringify(__removals)"))
        fun refused(screen: Any, action: String, count: Int): String {
            await("$action is refused") { removals(screen).length() == count }
            val last = removals(screen).getJSONObject(count - 1)
            assertEquals(action, last.getString("action"))
            return last.getString("id")
        }
        fun proceed(screen: Any, id: String) {
            scenario.onActivity {
                MainActivity::class.java.getDeclaredMethod("receive", screen.javaClass, String::class.java).apply { isAccessible = true }
                    .invoke(activity, screen, JSONObject().put("type", "NAVIGATE_PROCEED").put("payload", JSONObject().put("id", id)).toString())
            }
            InstrumentationRegistry.getInstrumentation().waitForIdleSync()
        }
        try {
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            open("/linked-details")
            await("the busy screen is pushed") { stack().size == 2 && visiblePath() == "/linked-details" }
            val busy = visible()
            listen(busy)
            setOptions(busy, "{preventRemove:true}")
            await("the option reaches the host") { preventing(busy) }
            fun stays(what: String) {
                assertEquals("$what: nothing was removed", 2, stack().size)
                assertSame(busy, visible())
            }

            // System Back (the button and the gesture are one callback), and the screen's own back().
            systemBack()
            val back = refused(busy, "back", 1)
            stays("system Back")
            evaluate(busy, "craft.navigation.back(); 'ok'")
            refused(busy, "back", 2)
            stays("navigation.back()")
            // The tab tapped again goes to its root: refused as a re-tap.
            scenario.onActivity {
                MainActivity::class.java.getDeclaredMethod("popToRoot", String::class.java).apply { isAccessible = true }.invoke(activity, "tabReselect")
            }
            refused(busy, "tabReselect", 3)
            stays("tab re-tap")
            // A link to the tab's own path.
            open("/")
            val link = refused(busy, "open", 4)
            stays("a link to the tab")

            // Only the latest refusal is carried through.
            proceed(busy, back)
            SystemClock.sleep(300)
            stays("a stale proceed")
            proceed(busy, link)
            await("the agreed removal happens") { stack().size == 1 && visiblePath() != "/linked-details" }

            // A cover whose screen is busy stays up, through its own Back and a link under it.
            open("/capabilities", "cover")
            await("the cover is up") { coverPath() == "/capabilities" && visiblePath() == "/capabilities" }
            val covered = visible()
            listen(covered)
            setOptions(covered, "{preventRemove:true}")
            await("the cover's option reaches the host") { preventing(covered) }
            systemBack()
            refused(covered, "closeCover", 1)
            assertEquals("its Back does not close it", "/capabilities", coverPath())
            open("/summary")
            val under = refused(covered, "open", 2)
            assertEquals("nor does a link to a tab under it", "/capabilities", coverPath())
            proceed(covered, under)
            await("the agreed link closes the cover") { coverPath() == null && visiblePath() == "/summary" }

            // With the option cleared, Back is ordinary again.
            open("/linked-details")
            await("pushed again") { visiblePath() == "/linked-details" }
            val again = visible()
            setOptions(again, "{preventRemove:true}")
            await("busy again") { preventing(again) }
            setOptions(again, "{preventRemove:false}")
            await("no longer busy") { !preventing(again) }
            systemBack()
            await("an ordinary Back") { visiblePath() != "/linked-details" }
        } finally {
            scenario.close()
        }
    }

    @Test
    fun aPathOpenedAsACoverGetsItsOwnStackOverTheBars() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        lateinit var activity: MainActivity
        fun <T> onMain(read: () -> T): T {
            var value: T? = null
            scenario.onActivity { value = read() }
            @Suppress("UNCHECKED_CAST")
            return value as T
        }
        fun field(name: String): Any? = MainActivity::class.java.getDeclaredField(name).apply { isAccessible = true }.get(activity)
        fun member(target: Any, name: String): Any? = target.javaClass.getDeclaredField(name).apply { isAccessible = true }.get(target)
        fun open(path: String, presentation: String? = null) {
            scenario.onActivity {
                MainActivity::class.java.getDeclaredMethod("navigateOpen", String::class.java, Boolean::class.javaPrimitiveType,
                    Boolean::class.javaPrimitiveType, JSONObject::class.java, String::class.java)
                    .apply { isAccessible = true }.invoke(activity, path, false, false, JSONObject(), presentation)
            }
            InstrumentationRegistry.getInstrumentation().waitForIdleSync()
        }
        fun stack(): List<*> = onMain { (field("screens") as List<*>).toList() }
        fun tabStack(index: Int): List<*> = onMain { ((field("tabStacks") as List<*>)[index] as List<*>).toList() }
        fun coverPath(): String? = onMain { field("cover")?.let { member(it, "path") as String } }
        fun visiblePath(): String? = onMain { field("visibleScreen")?.let { member(it, "path") as String? } }
        fun bars(): List<CraftNativeChrome> = onMain {
            val found = mutableListOf<CraftNativeChrome>()
            fun collect(view: View) {
                if (view is CraftNativeChrome) found.add(view)
                else if (view is ViewGroup) for (index in 0 until view.childCount) collect(view.getChildAt(index))
            }
            collect(activity.window.decorView)
            found
        }
        fun await(message: String, ready: () -> Boolean) {
            repeat(60) {
                if (ready()) return
                SystemClock.sleep(100)
            }
            throw AssertionError("$message; cover ${coverPath()}, visible ${visiblePath()}, stack ${stack().size}, bars ${bars().size}")
        }
        fun backLabel(chrome: CraftNativeChrome): String? = onMain {
            var label: String? = null
            fun visit(view: View) {
                if (view is ImageView && view.isShown && (view.contentDescription == "Close" || view.contentDescription == "Back")) label = view.contentDescription.toString()
                else if (view is ViewGroup) for (index in 0 until view.childCount) visit(view.getChildAt(index))
            }
            visit(chrome)
            label
        }
        fun systemBack() {
            scenario.onActivity { activity.onBackPressedDispatcher.onBackPressed() }
            InstrumentationRegistry.getInstrumentation().waitForIdleSync()
        }
        try {
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            val base = bars().single()
            val under = visiblePath()
            assertEquals(1, tabStack(0).size)

            open("/capabilities", "cover")
            await("the path comes up as a cover") { coverPath() == "/capabilities" && visiblePath() == "/capabilities" && bars().size == 2 }
            val cover = bars().last()
            assertTrue("the cover's bars are drawn above the app's", onMain { (cover.parent as ViewGroup).indexOfChild(cover) > (base.parent as ViewGroup).indexOfChild(base) })
            assertEquals("a screen reader stays in the cover", View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS, onMain { base.importantForAccessibility })
            assertEquals("its own stack", 1, stack().size)
            assertEquals("nothing was pushed in the tab", 1, tabStack(0).size)
            await("its first screen has a close button where Back would be") { backLabel(cover) == "Close" }

            // Asked for again while it is up: the same cover, not a second one.
            open("/capabilities", "cover")
            assertEquals(2, bars().size)
            assertEquals(1, stack().size)

            // A path opened from here pushes inside the cover, and Back there is Back.
            open("/linked-details")
            await("a path opened from the cover pushes inside it") { stack().size == 2 && visiblePath() == "/linked-details" }
            assertEquals(1, tabStack(0).size)
            await("a pushed screen has the usual Back") { backLabel(cover) == "Back" }
            systemBack()
            await("Back inside the cover pops inside it") { stack().size == 1 && visiblePath() == "/capabilities" && coverPath() != null }

            // Back at its first screen closes it; underneath is as it was left.
            systemBack()
            await("Back at the cover's first screen closes it") { coverPath() == null && bars().size == 1 && visiblePath() == under }
            assertEquals("and reaches the app again", View.IMPORTANT_FOR_ACCESSIBILITY_AUTO, onMain { base.importantForAccessibility })
            assertSame(base, bars().single())
            assertEquals(1, tabStack(0).size)

            // The close button does the same.
            open("/capabilities", "cover")
            await("the cover is up again") { coverPath() == "/capabilities" && bars().size == 2 && backLabel(bars().last()) == "Close" }
            onMain {
                fun close(view: View): Boolean {
                    if (view is ImageView && view.isShown && view.contentDescription == "Close") return view.performClick()
                    if (view is ViewGroup) for (index in 0 until view.childCount) if (close(view.getChildAt(index))) return true
                    return false
                }
                assertTrue("the close button takes a tap", close(bars().last()))
            }
            await("the close button closes the cover") { coverPath() == null && bars().size == 1 && visiblePath() == under }

            // Its own script can leave and go on in one step: what a finished form does.
            open("/capabilities", "cover")
            await("the cover is up for its script") { coverPath() == "/capabilities" && visiblePath() == "/capabilities" }
            val form = requireNotNull(onMain { field("visibleScreen") })
            val isolate = member(form, "isolate") as androidx.javascriptengine.JavaScriptIsolate
            fun evaluate(source: String): String = isolate.evaluateJavaScriptAsync(source).get(5, java.util.concurrent.TimeUnit.SECONDS)
            await("the cover's script is up") { evaluate("typeof globalThis.craft?.navigation?.open") == "function" }
            evaluate("craft.navigation.back(); craft.navigation.open('/linked-details'); 'ok'")
            await("the cover closes and the next screen is pushed under it") {
                coverPath() == null && bars().size == 1 && tabStack(0).size == 2 && visiblePath() == "/linked-details"
            }
            // The same from a pushed screen.
            val pushed = member(requireNotNull(onMain { field("visibleScreen") }), "isolate") as androidx.javascriptengine.JavaScriptIsolate
            await("the pushed screen's script is up") {
                pushed.evaluateJavaScriptAsync("typeof globalThis.craft?.navigation?.open").get(5, java.util.concurrent.TimeUnit.SECONDS) == "function"
            }
            pushed.evaluateJavaScriptAsync("craft.navigation.back(); craft.navigation.open('/capabilities'); 'ok'")
            await("the pushed screen gives way to the next one") { tabStack(0).size == 2 && visiblePath() == "/capabilities" }
            systemBack()
            await("Back from there is the screen the cover was over") { tabStack(0).size == 1 && visiblePath() == under }

            // A tab is under the cover: opening one closes it and shows the tab.
            open("/capabilities", "cover")
            await("the cover is up a third time") { coverPath() == "/capabilities" && bars().size == 2 }
            open("/summary")
            await("opening a tab closes the cover and shows the tab") { coverPath() == null && bars().size == 1 && visiblePath() == "/summary" }
            open("/")
            await("back on the first tab") { visiblePath() == under }

            // The floating actions can ask for it.
            onMain {
                base.apply(org.json.JSONObject().put("tabAccessory", org.json.JSONObject(
                    """{"path":"/capabilities","title":"Messages","symbol":"message","presentation":"cover"}"""
                )), 0, "Home")
            }
            val accessory = onMain {
                var found: View? = null
                fun visit(view: View) {
                    if (view.isShown && view.contentDescription == "Messages") found = view
                    else if (view is ViewGroup) for (index in 0 until view.childCount) visit(view.getChildAt(index))
                }
                visit(base)
                found
            }
            assertTrue("the accessory is drawn", accessory != null)
            onMain { accessory!!.performClick() }
            await("the accessory's path comes up as a cover") { coverPath() == "/capabilities" && bars().size == 2 }
            assertEquals(1, tabStack(0).size)
        } finally {
            scenario.close()
        }
    }

    /**
     * #541: a Modal here is a view inside the screen, between the bars, and
     * its scrim covered only the screen. Around an open blocking sheet the
     * tab row and the bar stayed bright and live (a tab could be tapped or
     * swiped to under it), the grouped actions were drawn over the sheet's
     * corner, and the sheet's own scroll view was given room for them.
     */
    @Test
    fun aBlockingModalPutsTheBarsAndTheFloatingActionsBehindIt() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        lateinit var activity: MainActivity
        lateinit var screen: Any
        lateinit var chrome: CraftNativeChrome
        fun render(modal: String) {
            scenario.onActivity {
                val document = JSONObject("""{"id":"root","type":"View","style":{"flex":1},"children":[
                    {"id":"own","type":"ScrollView","props":{"testID":"own-scroll"},"style":{"flex":1},"children":[{"id":"own-rows","type":"View","style":{"height":3000}}]},
                    {"id":"sheet","type":"Modal","props":{"testID":"sheet","animationType":"none","presentationStyle":"pageSheet","sheetDetents":["large"],$modal},"children":[
                        {"id":"sheet-scroll","type":"ScrollView","props":{"testID":"sheet-scroll"},"style":{"flex":1},"children":[{"id":"sheet-rows","type":"View","style":{"height":3000}}]}]}]}""")
                MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, JSONObject::class.java)
                    .apply { isAccessible = true }.invoke(activity, screen, document)
            }
            InstrumentationRegistry.getInstrumentation().waitForIdleSync()
        }
        fun <T> onMain(read: () -> T): T {
            var value: T? = null
            scenario.onActivity { value = read() }
            @Suppress("UNCHECKED_CAST")
            return value as T
        }
        fun room(id: String): Int {
            val scroll = awaitView(activity, id)
            return onMain { requireNotNull(findType(scroll, android.widget.ScrollView::class.java)) { "$id has no vertical scroller" }.paddingBottom }
        }
        /** Waits until the screen's scroll view has, or has not, been given room for the actions. */
        fun awaitRoom(id: String, wanted: (Int) -> Boolean, message: String): Int {
            var found = -1
            repeat(50) {
                found = room(id)
                if (wanted(found)) return found
                SystemClock.sleep(100)
            }
            throw AssertionError("$message; room $found, reach ${onMain { chrome.floatingActionsReach() }}")
        }
        fun touch(x: Float, y: Float, vararg moves: Pair<Float, Float>) {
            scenario.onActivity {
                val began = SystemClock.uptimeMillis()
                fun send(action: Int, atX: Float, atY: Float) {
                    val event = MotionEvent.obtain(began, SystemClock.uptimeMillis(), action, atX, atY, 0)
                    try { chrome.dispatchTouchEvent(event) } finally { event.recycle() }
                }
                send(MotionEvent.ACTION_DOWN, x, y)
                for ((moveX, moveY) in moves) send(MotionEvent.ACTION_MOVE, moveX, moveY)
                val (endX, endY) = moves.lastOrNull() ?: (x to y)
                send(MotionEvent.ACTION_UP, endX, endY)
            }
            InstrumentationRegistry.getInstrumentation().waitForIdleSync()
        }
        try {
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            scenario.onActivity {
                screen = requireNotNull((MainActivity::class.java.getDeclaredField("screens")
                    .apply { isAccessible = true }.get(activity) as List<*>).last())
                chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                    ?: throw AssertionError("native chrome did not mount")
            }
            // What the bars would do, counted instead of done.
            var tabTaps = 0
            var swipes = 0
            scenario.onActivity {
                chrome.onTab = { tabTaps += 1 }
                chrome.onTabSwipeStart = { _, _, _ -> swipes += 1; false }
                chrome.apply(org.json.JSONObject().put("tabAccessory", org.json.JSONObject(
                    """{"path":"/capabilities","title":"Messages","symbol":"message","layout":"vertical","companions":[{"path":"/add","title":"Add","symbol":"plus"}]}"""
                )), 0, "Home")
            }
            val tabRow = onMain { chrome.getChildAt(chrome.childCount - 1) as ViewGroup }
            val cell = onMain { (tabRow.getChildAt(0) as ViewGroup).getChildAt(1) }
            fun centre(view: View): Pair<Float, Float> = onMain {
                val at = IntArray(2); val origin = IntArray(2)
                view.getLocationOnScreen(at); chrome.getLocationOnScreen(origin)
                (at[0] - origin[0] + view.width / 2f) to (at[1] - origin[1] + view.height / 2f)
            }
            val body = onMain { chrome.content.parent as View }
            val (midX, midY) = centre(body)

            // No Modal up: the actions float, the screen's scroll view has
            // room for them, and the bars answer.
            render(""""visible":false""")
            val ownRoom = awaitRoom("own-scroll", { it > 0 }, "the screen's scroll view is given room for the actions")
            val group = onMain { requireNotNull(find(chrome, "craft-tab-accessory-group")) }
            assertEquals(View.VISIBLE, onMain { group.visibility })
            assertFalse(onMain { chrome.blockedByModal })
            val (cellX, cellY) = centre(cell)
            touch(cellX, cellY)
            assertEquals("a tab takes a tap", 1, tabTaps)
            touch(midX + 150f, midY, (midX - 150f) to midY)
            assertEquals("a sideways drag on the screen starts a tab swipe", 1, swipes)

            // A blocking sheet: the bars are behind it.
            render(""""visible":true""")
            assertTrue(onMain { chrome.blockedByModal })
            assertTrue("dimmed as the screen is", onMain { chrome.dimmedByModal })
            assertEquals("the actions are not drawn over the sheet", View.INVISIBLE, onMain { group.visibility })
            assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS, onMain { tabRow.importantForAccessibility })
            touch(cellX, cellY)
            assertEquals("a tab behind the sheet takes nothing", 1, tabTaps)
            touch(midX + 150f, midY, (midX - 150f) to midY)
            assertEquals("and no tab is swiped to under it", 1, swipes)
            // The sheet runs down to where the actions were, and is under nothing.
            val sheetScroll = awaitView(activity, "sheet-scroll")
            val (sheetEnd, actionsTop) = onMain {
                val at = IntArray(2)
                sheetScroll.getLocationOnScreen(at)
                val end = at[1] + sheetScroll.height
                group.getLocationOnScreen(at)
                end to at[1]
            }
            assertTrue("the sheet must reach past where the actions float ($sheetEnd, $actionsTop)", sheetEnd > actionsTop)
            awaitRoom("sheet-scroll", { it == 0 }, "a sheet in front of the actions is given no room for them")
            SystemClock.sleep(300)
            assertEquals(0, room("sheet-scroll"))
            assertEquals("the screen behind keeps its room, and does not move under the scrim", ownRoom, room("own-scroll"))

            // A transparent Modal blocks without dimming; a non-modal one does neither.
            render(""""visible":true,"transparent":true""")
            assertTrue(onMain { chrome.blockedByModal })
            assertFalse(onMain { chrome.dimmedByModal })
            render(""""visible":true,"nonModal":true""")
            assertFalse(onMain { chrome.blockedByModal })
            assertEquals(View.VISIBLE, onMain { group.visibility })

            // Closed: everything is back.
            render(""""visible":true""")
            assertTrue(onMain { chrome.blockedByModal })
            render(""""visible":false""")
            assertFalse(onMain { chrome.blockedByModal })
            assertFalse(onMain { chrome.dimmedByModal })
            assertEquals(View.VISIBLE, onMain { group.visibility })
            assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_AUTO, onMain { tabRow.importantForAccessibility })
            touch(cellX, cellY)
            assertEquals(2, tabTaps)
            assertEquals(ownRoom, awaitRoom("own-scroll", { it == ownRoom }, "the room is as it was"))

            // The same when only the Modal is redrawn, as a binding does.
            var revision = 0
            fun show(visible: Boolean) {
                revision++
                scenario.onActivity {
                    MainActivity::class.java.getDeclaredMethod("applyMutation", screen.javaClass, JSONObject::class.java)
                        .apply { isAccessible = true }.invoke(activity, screen, JSONObject("""{
                          "version":1,"batchId":"sheet-$revision","baseRevision":${revision - 1},"revision":$revision,
                          "operations":[{"op":"updateNode","id":"sheet","patch":{"props":{"visible":$visible}}}]
                        }"""))
                }
                InstrumentationRegistry.getInstrumentation().waitForIdleSync()
            }
            show(true)
            assertTrue(onMain { chrome.blockedByModal })
            assertEquals(View.INVISIBLE, onMain { group.visibility })
            touch(cellX, cellY)
            assertEquals(2, tabTaps)
            show(false)
            assertFalse(onMain { chrome.blockedByModal })
            assertEquals(View.VISIBLE, onMain { group.visibility })
        } finally {
            scenario.close()
        }
    }

    /**
     * #523: grouped actions float over the trailing end of whatever scrolls
     * behind them, and nothing was reserved, so the end of a screen could
     * not be brought out from under them.
     */
    @Test
    fun groupedActionsGiveTheScrollViewBehindThemRoomAtItsEnd() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "navigation-home-state")
            lateinit var chrome: CraftNativeChrome
            lateinit var scroll: CraftNativeScrollView
            lateinit var inner: android.widget.ScrollView
            instrumentation.runOnMainSync {
                chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                    ?: throw AssertionError("native chrome did not mount")
                scroll = find(chrome.content, "native-root-scroll") as CraftNativeScrollView
                inner = findType(scroll, android.widget.ScrollView::class.java)
                    ?: throw AssertionError("the root scroll view has no vertical scroller")
            }
            fun apply(accessory: Any) {
                instrumentation.runOnMainSync { chrome.apply(org.json.JSONObject().put("tabAccessory", accessory), 0, "Home") }
            }
            fun group(layout: String) = org.json.JSONObject(
                """{"path":"/capabilities","title":"Messages","symbol":"message","layout":"$layout","companions":[{"path":"/add","title":"Add","symbol":"plus"}]}"""
            )
            /** Where the content ends on screen, scrolled as far as it goes, and where the scroll view does. */
            fun ends(): Pair<Int, Int> {
                var result = 0 to 0
                instrumentation.runOnMainSync {
                    inner.scrollTo(0, Int.MAX_VALUE / 2)
                    val at = IntArray(2)
                    scroll.content.getLocationOnScreen(at)
                    val content = at[1] + scroll.content.height
                    scroll.getLocationOnScreen(at)
                    result = content to at[1] + scroll.height
                }
                return result
            }
            fun top(view: View): Int {
                var y = 0
                instrumentation.runOnMainSync { val at = IntArray(2); view.getLocationOnScreen(at); y = at[1] }
                return y
            }
            /**
             * Waits for the actions to reach as far as `expected` allows, and
             * for the scroll view to have exactly the room that reach takes
             * out of it: the part of it below the top of the actions.
             */
            fun awaitReach(expected: (Int) -> Boolean, message: String): Int {
                var found = ""
                repeat(50) {
                    var reach = -1
                    var settled = false
                    instrumentation.runOnMainSync {
                        reach = chrome.floatingActionsReach()
                        val at = IntArray(2)
                        scroll.getLocationOnScreen(at)
                        val end = at[1] + scroll.height
                        val group = find(chrome, "craft-tab-accessory-group")
                        val wanted = if (reach <= 0 || group == null) 0 else {
                            group.getLocationOnScreen(at)
                            (end - at[1]).coerceIn(0, reach)
                        }
                        settled = inner.paddingBottom == wanted
                        found = "reach $reach, room ${inner.paddingBottom}, wanted $wanted"
                    }
                    if (expected(reach) && settled) return reach
                    SystemClock.sleep(100)
                }
                throw AssertionError("$message; $found")
            }
            val density = context.resources.displayMetrics.density
            fun dp(value: Int) = (value * density + 0.5f).toInt()

            // Nothing floats: the content ends where the scroll view does.
            assertEquals(0, awaitReach({ it == 0 }, "no actions, no room"))
            val viewport = ends().second
            assertEquals(viewport, ends().first)

            // A vertical group of two: two 48dp actions and 2dp of padding
            // each side, 8dp above the tab bar.
            apply(group("vertical"))
            val vertical = awaitReach({ it > 0 }, "a vertical group gives the scroll view room")
            assertEquals(dp(48) * 2 + dp(2) * 2 + dp(8), vertical)
            lateinit var capsule: View
            var room = 0
            instrumentation.runOnMainSync { capsule = find(chrome, "craft-tab-accessory-group")!!; room = inner.paddingBottom }
            assertTrue("the actions reach into this scroll view, so it must have been given room", room > 0)
            val (cleared, sameViewport) = ends()
            assertEquals("the last content must come out from under the actions, and no further", top(capsule), cleared)
            assertEquals("the page still scrolls behind the actions, in the viewport it had", viewport, sameViewport)
            // A screen's script hears where they float, in dp of its box (#523).
            var detail: org.json.JSONObject? = null
            var expectedTop = 0
            instrumentation.runOnMainSync {
                detail = chrome.floatingActionsDetail
                val box = IntArray(2).also { chrome.content.getLocationInWindow(it) }
                val group = IntArray(2).also { capsule.getLocationInWindow(it) }
                expectedTop = Math.round((group[1] - box[1]) / density)
            }
            val frame = detail?.optJSONObject("frame") ?: throw AssertionError("no floating actions frame: $detail")
            assertEquals(expectedTop, frame.getInt("y"))
            assertEquals(Math.round(capsule.height / density), frame.getInt("height"))
            assertTrue("the reach counts from the bottom of the screen", detail!!.getInt("height") >= frame.getInt("height"))

            // A horizontal group reaches less far up, and the room follows it.
            apply(group("horizontal"))
            val horizontal = awaitReach({ it in 1 until vertical }, "a horizontal group gives less room")
            assertEquals(dp(48) + dp(2) * 2 + dp(8), horizontal)

            // Actions that sit in the tab row float over nothing.
            apply(org.json.JSONObject("""{"path":"/capabilities","title":"Messages","symbol":"message"}"""))
            assertEquals(0, awaitReach({ it == 0 }, "actions in the tab row leave the scroll view alone"))

            // Back to a group, then nothing: the room goes with the actions.
            apply(group("vertical"))
            assertEquals(vertical, awaitReach({ it == vertical }, "the room returns with the group"))
            apply(org.json.JSONObject.NULL)
            assertEquals(0, awaitReach({ it == 0 }, "the room goes with the actions"))
            var gone: org.json.JSONObject? = null
            instrumentation.runOnMainSync { gone = chrome.floatingActionsDetail }
            assertEquals("nothing floats: height 0", 0, gone?.getInt("height"))
            assertTrue("nothing floats: no frame", gone?.isNull("frame") == true)
            assertEquals(viewport, ends().first)
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    /**
     * The room is the outer scroll view's. In 0.0.500 a scroll view or list
     * inside it was measured where it sat in the page, below the fold, and
     * given the whole reach as well: a short list scrolled inside its own box
     * into blank space.
     */
    @Test
    fun aScrollViewOrListInsideTheScreensScrollViewLeavesTheRoomToIt() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "navigation-home-state")
            lateinit var chrome: CraftNativeChrome
            lateinit var outer: android.widget.ScrollView
            lateinit var nested: CraftNativeScrollView
            lateinit var nestedScroller: android.widget.ScrollView
            lateinit var list: CraftNativeFlatList
            val listCover = CraftNativeFlatList::class.java.getDeclaredField("floatingCover").apply { isAccessible = true }
            instrumentation.runOnMainSync {
                chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                    ?: throw AssertionError("native chrome did not mount")
                val scroll = find(chrome.content, "native-root-scroll") as CraftNativeScrollView
                outer = findType(scroll, android.widget.ScrollView::class.java)
                    ?: throw AssertionError("the root scroll view has no vertical scroller")
                // Below the fold of the page: a spacer, then a scroll view and
                // a list, each in a box of its own.
                scroll.content.addView(View(activity), ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 4000))
                nested = CraftNativeScrollView(activity).apply {
                    content.addView(View(activity), ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 900))
                }
                scroll.content.addView(nested, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 300))
                list = CraftNativeFlatList(activity)
                scroll.content.addView(list, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 300))
                nestedScroller = findType(nested, android.widget.ScrollView::class.java)
                    ?: throw AssertionError("the nested scroll view has no vertical scroller")
            }
            instrumentation.runOnMainSync {
                chrome.apply(org.json.JSONObject().put("tabAccessory", org.json.JSONObject(
                    """{"path":"/capabilities","title":"Messages","symbol":"message","layout":"vertical","companions":[{"path":"/add","title":"Add","symbol":"plus"}]}"""
                )), 0, "Home")
            }
            var found = ""
            var settled = false
            repeat(50) {
                if (settled) return@repeat
                instrumentation.runOnMainSync {
                    val at = IntArray(2)
                    nested.getLocationOnScreen(at)
                    val below = at[1] > activity.window.decorView.height
                    settled = chrome.floatingActionsReach() > 0 && outer.paddingBottom > 0 && below
                    found = "reach ${chrome.floatingActionsReach()}, outer room ${outer.paddingBottom}, nested at ${at[1]}"
                }
                if (!settled) SystemClock.sleep(100)
            }
            assertTrue("the outer scroll view must be given room, with the nested ones below the fold; $found", settled)
            instrumentation.waitForIdleSync()
            instrumentation.runOnMainSync {
                assertEquals("a scroll view inside the screen's scroll view is brought clear by it", 0, nestedScroller.paddingBottom)
                assertEquals("a list inside the screen's scroll view is brought clear by it", 0, listCover.getInt(list))
            }
            // Scrolled to the end, where both sit beside the actions, and laid
            // out again: still none of their own.
            instrumentation.runOnMainSync { outer.scrollTo(0, Int.MAX_VALUE / 2); chrome.requestLayout() }
            instrumentation.waitForIdleSync()
            SystemClock.sleep(300)
            instrumentation.runOnMainSync {
                assertTrue("the outer scroll view keeps its room", outer.paddingBottom > 0)
                assertEquals(0, nestedScroller.paddingBottom)
                assertEquals(0, listCover.getInt(list))
            }
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun liveTabUpdatesRetainToolbarViewsAndActionsUntilTheirSpecsChange() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "navigation-home-state")
            instrumentation.runOnMainSync {
                val chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                    ?: throw AssertionError("native chrome did not mount")
                val options = org.json.JSONObject().put("title", "Home")
                    .put("leftButtons", org.json.JSONArray().put(org.json.JSONObject()
                        .put("id", "perf-leading").put("title", "Lead").put("accessibilityLabel", "Perf leading")))
                    .put("rightButtons", org.json.JSONArray().put(org.json.JSONObject()
                        .put("id", "perf-action").put("title", "Save").put("accessibilityLabel", "Perf action")))
                chrome.apply(options, 0, "Home")
                val leading = find(chrome, "Perf leading") ?: throw AssertionError("missing leading action")
                val action = find(chrome, "Perf action") ?: throw AssertionError("missing trailing action")
                for (beat in 1..120) {
                    options.put("tabItem", org.json.JSONObject().put("id", "/").put("title", "$beat bpm"))
                    chrome.apply(options, 0, "Home")
                    assertSame("a live tab update recreated the leading toolbar", leading, find(chrome, "Perf leading"))
                    assertSame("a live tab update recreated the trailing toolbar", action, find(chrome, "Perf action"))
                }
                var pressed = ""
                val previous = chrome.onButton
                try {
                    chrome.onButton = { pressed = it }
                    action.performClick()
                    assertEquals("perf-action", pressed)
                } finally { chrome.onButton = previous }
                options.put("rightButtons", org.json.JSONArray())
                chrome.apply(options, 0, "Home")
                assertTrue("an explicit clear retained a stale action", find(chrome, "Perf action") == null)
            }
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun liveTabCaptionKeepsItsSymbolAndResetsWithoutChangingSelection() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "navigation-home-state")
            instrumentation.runOnMainSync {
                val chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                    ?: throw AssertionError("native chrome did not mount")
                chrome.apply(org.json.JSONObject().put("tabItem", org.json.JSONObject()
                    .put("id", "/").put("title", "123 bpm").put("iconText", org.json.JSONObject.NULL)
                    .put("iconTint", "#ff3b30").put("iconPulse", true).put("accessibilityLabel", "Live reading, 123 bpm")), 0, "Home")
                val cell = find(chrome, "Live reading, 123 bpm") as LinearLayout
                val icon = cell.getChildAt(0) as TextView
                val label = cell.getChildAt(1) as TextView
                assertSame("a live caption lost its stable tab identity", cell, find(chrome, "craft-tab-/"))
                assertEquals("123 bpm", label.text.toString())
                assertEquals(Color.parseColor("#ff3b30"), icon.currentTextColor)
                assertTrue("updating a caption changed tab selection", cell.isSelected)
                chrome.apply(org.json.JSONObject().put("tabItem", org.json.JSONObject()
                    .put("id", "/").put("title", org.json.JSONObject.NULL).put("iconTint", org.json.JSONObject.NULL)
                    .put("iconPulse", false).put("accessibilityLabel", org.json.JSONObject.NULL)), 0, "Home")
                assertEquals("Home", label.text.toString())
                assertEquals("Home", cell.contentDescription.toString())
                assertTrue("the pulse was not stopped", icon.animation == null)
                assertTrue("resetting a caption changed tab selection", cell.isSelected)
            }
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun nativeTestIdsRemainQueryableWithoutReplacingVisibleLabels() {
        val automation = instrumentation.uiAutomation
        val previousServiceInfo = automation.serviceInfo
        automation.serviceInfo = automation.serviceInfo.apply {
            flags = flags or android.accessibilityservice.AccessibilityServiceInfo.FLAG_REPORT_VIEW_IDS
        }
        val activity = instrumentation.startActivitySync(
            Intent(instrumentation.targetContext, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        fun matching(root: AccessibilityNodeInfo, id: String): AccessibilityNodeInfo? {
            if (root.viewIdResourceName == id) return root
            for (index in 0 until root.childCount) {
                val child = root.getChild(index) ?: continue
                matching(child, id)?.let { return it }
            }
            return null
        }
        fun node(id: String): AccessibilityNodeInfo {
            repeat(100) {
                // Native automation consumes node metadata. Android's direct
                // find-by-view-ID RPC instead resolves an AAPT resource ID,
                // which authored STX identities deliberately do not allocate.
                automation.rootInActiveWindow?.let { matching(it, id) }?.let { return it }
                SystemClock.sleep(100)
            }
            throw AssertionError("The native accessibility tree did not expose STX testID $id")
        }
        try {
            awaitView(activity, "home-title")
            val homeTab = node("craft-tab-/")
            assertEquals("Home", homeTab.contentDescription.toString())
            assertEquals(Button::class.java.name, homeTab.className.toString())
            assertTrue(homeTab.isSelected)
            val detailsTab = node("craft-tab-/details")
            assertEquals("Details", detailsTab.contentDescription.toString())
            assertFalse(detailsTab.isSelected)
            assertTrue("The native tab did not accept its accessibility click",
                detailsTab.performAction(AccessibilityNodeInfo.ACTION_CLICK))
            awaitView(activity, "details-title")
            assertTrue(node("craft-tab-/details").isSelected)
            assertTrue(node("craft-tab-/").performAction(AccessibilityNodeInfo.ACTION_CLICK))
            awaitView(activity, "home-title")
            val title = node("home-title")
            assertEquals("Home", title.text.toString())
            assertEquals("The test identity must not become a spoken label", null, title.contentDescription)
            val input = awaitView(activity, "name-input") as EditText
            val password = awaitView(activity, "password-input") as EditText
            instrumentation.runOnMainSync {
                val originalText = input.text.toString()
                try {
                    input.setText("")
                    val empty = input.createAccessibilityNodeInfo()
                    assertEquals("A custom text field must retain the platform accessibility class", EditText::class.java.name, empty.className.toString())
                    assertEquals("An absent accessibility hint must not clear the placeholder", "Your name", empty.hintText.toString())
                    assertTrue("An empty field must report its native hint", empty.isShowingHintText)
                    assertTrue("A text field must remain editable to accessibility services", empty.isEditable)
                    assertEquals("name-input", empty.viewIdResourceName)
                    input.setText("Ada")
                    val entered = input.createAccessibilityNodeInfo()
                    assertEquals("Ada", entered.text.toString())
                    assertEquals("Your name", entered.hintText.toString())
                    assertFalse("Entered text must not be announced as a placeholder", entered.isShowingHintText)
                    val secure = password.createAccessibilityNodeInfo()
                    assertEquals(EditText::class.java.name, secure.className.toString())
                    assertTrue("Secure input must retain its native password semantics", secure.isPassword)
                    val hinted = (find(activity.window.decorView, "native-link") ?: throw AssertionError("Missing hinted link")).createAccessibilityNodeInfo()
                    assertEquals("An authored accessibility hint must still be exposed", "Opens status", hinted.hintText.toString())
                } finally {
                    input.setText(originalText)
                }
            }
            val toggle = node("toggle-safe-area")
            assertEquals("Toggle safe edges", toggle.text.toString())
            assertEquals("link", node("native-linked-pressable").extras
                .getCharSequence("AccessibilityNodeInfo.roleDescription")?.toString())
            assertEquals("button", node("native-raw-pressable").extras
                .getCharSequence("AccessibilityNodeInfo.roleDescription")?.toString())
            assertTrue("The identified native button did not accept its accessibility click",
                toggle.performAction(AccessibilityNodeInfo.ACTION_CLICK))
            awaitText(activity, "safe-area-status", "Safe edges: bottom")
            assertEquals("The identity disappeared after native reconciliation", "Toggle safe edges",
                node("toggle-safe-area").text.toString())
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            automation.serviceInfo = previousServiceInfo
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun repeatedTestIdsKeepDistinctProtocolViewsAcrossReorders() {
        val activity = instrumentation.startActivitySync(
            Intent(instrumentation.targetContext, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        fun rows(): List<View> {
            val list = awaitView(activity, "identity-list") { candidate ->
                val rendered = mutableListOf<View>()
                findAll(candidate, "identity-row", rendered)
                rendered.size == 2
            }
            val matches = mutableListOf<View>()
            instrumentation.runOnMainSync {
                findAll(list, "identity-row", matches)
            }
            assertEquals("Repeated test selectors must identify two separate rows", 2, matches.size)
            return matches
        }
        try {
            click(activity, "open-identity")
            awaitView(activity, "identity-title")
            val original = rows()
            val alpha = original[0]
            val beta = original[1]
            val alphaInput = find(alpha, "identity-input") as EditText
            val betaInput = find(beta, "identity-input") as EditText
            assertTrue("Repeated selectors aliased separate inputs", alphaInput !== betaInput)
            instrumentation.runOnMainSync {
                betaInput.requestFocus()
                betaInput.setText("Beta private draft")
            }
            instrumentation.waitForIdleSync()
            click(activity, "identity-reverse")
            awaitView(activity, "identity-list") { list ->
                find(list, "identity-row")?.let { find(it, "identity-label-beta") != null } == true
            }
            instrumentation.waitForIdleSync()
            val reversed = rows()
            assertSame("Reordered Beta row lost its protocol identity", beta, reversed[0])
            assertSame("Reordered Alpha row lost its protocol identity", alpha, reversed[1])
            assertSame("Reordering replaced the focused native input", betaInput, find(reversed[0], "identity-input"))
            assertEquals("Beta private draft", betaInput.text.toString())
            assertEquals("The second row received another row's draft", "", alphaInput.text.toString())
            assertTrue("Reordering dropped native focus", betaInput.isFocused)
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun outgoingTabTapWinsOverSettlingSwipe() {
        assertTabTapInterruptsSettlingSwipe(0, "navigation-home-state", "Home state: Ada/1")
    }

    @Test
    fun thirdTabTapWinsOverSettlingSwipe() {
        assertTabTapInterruptsSettlingSwipe(2, "summary-title", "Summary for ")
    }

    private fun assertRetainedTabVisibleAfterSwipe(cancelledPreview: Boolean) {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        val previousScale = Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f)
        fun animatorScale(value: Float) {
            android.os.ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(
                "settings put global animator_duration_scale $value",
            )).use { it.readBytes() }
        }
        try {
            animatorScale(1f)
            awaitText(activity, "navigation-home-state", "Home state: Ada/0")
            val chrome = findType(activity.window.decorView, CraftNativeChrome::class.java)
                ?: throw AssertionError("native chrome did not mount")
            fun swipe(left: Boolean, cancelled: Boolean) {
                instrumentation.runOnMainSync {
                    val dx = chrome.content.width * if (left) -0.65f else 0.65f
                    assertTrue("retained-tab swipe did not start", chrome.onTabSwipeStart?.invoke(
                        dx, chrome.width * if (left) 0.85f else 0.15f,
                        chrome.content.top + chrome.content.height * 0.85f,
                    ) == true)
                    chrome.onTabSwipeMove?.invoke(dx)
                    chrome.onTabSwipeEnd?.invoke(dx, cancelled)
                }
                // Keep real animator completions in the reproduction: these
                // can write a final offset after removing the retained view.
                SystemClock.sleep(400)
            }
            fun assertVisibleViewport() {
                instrumentation.runOnMainSync {
                    val screen = chrome.content.getChildAt(0)
                        ?: throw AssertionError("selected tab did not attach its native screen")
                    val bounds = android.graphics.Rect()
                    assertTrue("selected retained tab is outside the visible viewport", screen.getGlobalVisibleRect(bounds))
                    assertEquals("selected retained tab is horizontally displaced", 0f, screen.translationX, 0.01f)
                    assertEquals("retained tab does not fill the visible viewport", chrome.content.width, bounds.width())
                    assertTrue("retained tab has no visible content height", bounds.height() > 0)
                }
            }
            if (cancelledPreview) {
                swipe(left = true, cancelled = true)
                awaitText(activity, "navigation-home-state", "Home state: Ada/0")
            } else {
                swipe(left = true, cancelled = false)
                awaitText(activity, "details-title", "Details for ")
                assertVisibleViewport()
                swipe(left = false, cancelled = false)
                awaitText(activity, "navigation-home-state", "Home state: Ada/0")
            }
            assertVisibleViewport()
            instrumentation.runOnMainSync { chrome.onTab?.invoke(1) }
            awaitText(activity, "details-title", "Details for ")
            assertVisibleViewport()
            instrumentation.runOnMainSync { chrome.onTab?.invoke(0) }
            awaitText(activity, "navigation-home-state", "Home state: Ada/0")
            assertVisibleViewport()
            assertNoWebView(activity)
        } finally {
            animatorScale(previousScale)
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun cancelledSwipeTargetIsVisibleWhenSelectedLater() {
        assertRetainedTabVisibleAfterSwipe(cancelledPreview = true)
    }

    @Test
    fun completedReverseSwipeKeepsRetainedTabVisible() {
        assertRetainedTabVisibleAfterSwipe(cancelledPreview = false)
    }

    @Test
    fun nativeTeardownRecordsSynchronousStorageBeforeReturning() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            val retained = awaitText(activity, "navigation-home-state", "Home state: Ada/0")
            for (increments in 1..2) {
                click(activity, "navigation-open-details")
                awaitText(activity, "details-count", "Count: 0")
                repeat(increments) { click(activity, "details-increment") }
                awaitText(activity, "details-count", "Count: $increments")
                if (increments == 1) click(activity, "details-back")
                else instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
                assertSame(retained, awaitText(activity, "navigation-home-state", "Home state: Ada/0"))
                click(activity, "navigation-check-lifecycle")
                awaitText(activity, "navigation-lifecycle", "Disposed Ada/$increments")
                assertNoWebView(activity)
            }
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun compiledBundleRendersNavigatesAndRetainsNativeControls() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            val homeState = awaitText(activity, "navigation-home-state", "Home state: Ada/0")
            click(activity, "navigation-increment")
            awaitText(activity, "navigation-home-state", "Home state: Ada/1")
            click(activity, "navigation-open-details")
            awaitText(activity, "details-title", "Details for Ada")
            click(activity, "details-back")
            awaitText(activity, "navigation-home-state", "Home state: Ada/1")
            assertEquals("Home state: Ada/1", homeState.text.toString())

            val carousel = awaitHorizontalScroller(activity, "tab-swipe-carousel")
            val carouselContent = carousel.getChildAt(0)
                ?: throw AssertionError("carousel did not mount a content child")
            assertTrue(
                "carousel content was not wider than its viewport (content=${carouselContent.width}, viewport=${carousel.width})",
                carouselContent.width > carousel.width,
            )
            assertTrue(
                "carousel should be able to consume a left swipe before the tab shell",
                carousel.canScrollHorizontally(1),
            )
            // Instrumentation cannot inject a targeted touchscreen event into
            // the app window on the hosted emulator. Exercise the same native
            // scroll range deterministically; the shell's gesture ownership is
            // covered by the source contract and the real device path.
            carousel.scrollTo(carousel.width, 0)
            assertTrue("carousel content did not scroll within its native range", carousel.scrollX > 0)
            swipeTab(activity, left = true)
            awaitText(activity, "details-title", "Details for ")
            swipeTab(activity, left = false)
            val name = awaitView(activity, "name-input")
            val root = awaitView(activity, "root")
            assertTrue("View did not render as LinearLayout", root is LinearLayout)
            val authoredRootPadding = (16 * activity.resources.displayMetrics.density).roundToInt()
            val initialRootTop = root.paddingTop
            val initialRootBottom = root.paddingBottom
            assertTrue("SafeAreaView did not retain its authored top padding", initialRootTop >= authoredRootPadding)
            click(activity, "toggle-safe-area")
            awaitText(activity, "safe-area-status", "Safe edges: bottom")
            assertSame("SafeAreaView edge updates replaced the root", root, awaitView(activity, "root"))
            assertEquals("Removing the top edge did not remove the window inset", authoredRootPadding, root.paddingTop)
            assertTrue("Removing the top edge changed the bottom inset", root.paddingBottom >= initialRootBottom)
            click(activity, "toggle-safe-area")
            awaitText(activity, "safe-area-status", "Safe edges: top,bottom")
            assertEquals("Restoring the top edge changed the original native safe-area padding", initialRootTop, root.paddingTop)
            val retained = awaitView(activity, "retained-safe-area")
            val retainedAuthoredPadding = (4 * activity.resources.displayMetrics.density).roundToInt()
            val plainRetainedPadding = retained.paddingTop
            assertEquals("plain retained container did not keep its authored padding", retainedAuthoredPadding, plainRetainedPadding)
            click(activity, "toggle-retained-safe-area")
            awaitText(activity, "retained-safe-area-status", "Retained: safe")
            assertSame("type-switched retained container was replaced", retained, awaitView(activity, "retained-safe-area"))
            // The outer SafeAreaView already protects this nested container.
            assertEquals("Nested SafeAreaView duplicated its parent's consumed inset", plainRetainedPadding, retained.paddingTop)
            click(activity, "toggle-retained-safe-area")
            awaitText(activity, "retained-safe-area-status", "Retained: plain")
            assertSame("retained container changed identity on the way back", retained, awaitView(activity, "retained-safe-area"))
            assertEquals("View type switch retained a stale window inset", plainRetainedPadding, retained.paddingTop)
            val rootHost = awaitView(activity, "native-root-scroll")
            val rootScroll = findType(rootHost, ScrollView::class.java)
                ?: throw AssertionError("native-root-scroll did not contain an Android ScrollView")
            val rootOverlay = awaitView(activity, "native-root-overlay")
            val overlayTopBeforeScroll = rootOverlay.top
            val overlayRightBeforeScroll = rootOverlay.right
            assertScrolls(rootScroll)
            assertEquals("root absolute sibling moved with ScrollView content", overlayTopBeforeScroll, rootOverlay.top)
            assertEquals("root absolute sibling changed horizontal position", overlayRightBeforeScroll, rootOverlay.right)
            instrumentation.runOnMainSync { rootScroll.scrollTo(0, 0) }
            val bubble = awaitView(activity, "max-content-bubble") as ViewGroup
            val bubbleText = awaitView(activity, "max-content-bubble-text") as TextView
            assertEquals("text took min-content width and wrapped unexpectedly", 1, bubbleText.lineCount)
            assertTrue("bubble did not retain its authored horizontal padding", bubble.width > bubbleText.width)
            assertTrue(name is EditText)
            val nameInput = name as EditText
            assertEquals("email keyboard must retain the text input class", InputType.TYPE_CLASS_TEXT, nameInput.inputType and InputType.TYPE_MASK_CLASS)
            assertEquals(Color.rgb(0x94, 0xa3, 0xb8), nameInput.hintTextColors.defaultColor)
            assertEquals(Color.rgb(0x22, 0xc5, 0x5e), nameInput.highlightColor)
            assertTrue(nameInput.filters.any { it is InputFilter.LengthFilter })
            assertEquals(
                InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS,
                nameInput.inputType and InputType.TYPE_MASK_VARIATION,
            )
            assertEquals(EditorInfo.IME_ACTION_DONE, nameInput.imeOptions and EditorInfo.IME_MASK_ACTION)
            click(activity, "toggle-input-colors")
            awaitText(activity, "input-style-status", "input colors off")
            assertSame("Removing input colors replaced the native field", nameInput, awaitView(activity, "name-input"))
            val defaultHintColor = nameInput.hintTextColors.defaultColor
            val night = activity.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
            val hintGray = if (night) 166 else 102
            assertEquals("Removing the hint override should use readable ink for the current appearance",
                Color.rgb(hintGray, hintGray, hintGray), defaultHintColor)
            val defaultHighlightColor = nameInput.highlightColor
            click(activity, "toggle-input-colors")
            awaitText(activity, "input-style-status", "input colors on")
            assertSame("Restoring input colors replaced the native field", nameInput, awaitView(activity, "name-input"))
            click(activity, "toggle-invalid-input-colors")
            awaitText(activity, "invalid-input-style-status", "invalid input colors on")
            assertEquals("Invalid placeholder color should retain the native default", defaultHintColor, nameInput.hintTextColors.defaultColor)
            assertEquals("Invalid selection color should retain the native default", defaultHighlightColor, nameInput.highlightColor)
            click(activity, "toggle-invalid-input-colors")
            awaitText(activity, "invalid-input-style-status", "invalid input colors off")
            assertEquals(Color.rgb(0x94, 0xa3, 0xb8), nameInput.hintTextColors.defaultColor)
            assertEquals(Color.rgb(0x22, 0xc5, 0x5e), nameInput.highlightColor)
            val notes = awaitView(activity, "notes-input")
            assertTrue("multiline TextInput should be an EditText", notes is EditText)
            assertFalse("multiline TextInput should not be single line", (notes as EditText).isSingleLine)
            assertEquals(3, notes.maxLines)
            assertEquals("Draft", (notes as EditText).text.toString())
            assertEquals("Notes", notes.hint.toString())
            assertEquals(Color.rgb(0x22, 0xc5, 0x5e), notes.highlightColor)
            val booleanMaxLength = awaitView(activity, "boolean-max-length") as EditText
            instrumentation.runOnMainSync { booleanMaxLength.setText("AB") }
            assertEquals("Boolean maxLength was treated as numeric", "AB", booleanMaxLength.text.toString())
            val booleanInputLines = awaitView(activity, "boolean-input-lines") as EditText
            assertEquals("Boolean TextInput numberOfLines was treated as numeric", Int.MAX_VALUE, booleanInputLines.maxLines)
            val readonly = awaitView(activity, "readonly-input") as EditText
            assertTrue("editable=false should disable the native input", !readonly.isEnabled)
            assertEquals("Read only", readonly.text.toString())
            val password = awaitView(activity, "password-input") as EditText
            assertEquals(InputType.TYPE_TEXT_VARIATION_PASSWORD, password.inputType and InputType.TYPE_MASK_VARIATION)
            val title = awaitView(activity, "home-title")
            assertTrue(title is TextView)
            assertEquals(Color.WHITE, (title as TextView).currentTextColor)
            assertEquals("Text accessibility should use visible content, not its test identity", null, title.contentDescription)
            click(activity, "native-audio-context")
            awaitText(activity, "audio-context-status", "AudioContext ready")
            val disabled = awaitView(activity, "disabled-button") as Button
            assertFalse(disabled.isEnabled)
            val styled = awaitView(activity, "styled-row") as LinearLayout
            val styledFirst = awaitView(activity, "styled-first") as TextView
            val styledSecond = awaitView(activity, "styled-second") as TextView
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.P) {
                assertTrue("explicit shadow offset did not install an outline", styled.outlineProvider !== ViewOutlineProvider.BACKGROUND)
            }
            val density = activity.resources.displayMetrics.density
            assertEquals(LinearLayout.HORIZONTAL, styled.orientation)
            assertTrue(styled.indexOfChild(styledSecond) < styled.indexOfChild(styledFirst))
            assertEquals((10 * density).roundToInt(), styled.paddingLeft)
            assertEquals((5 * density).roundToInt(), styled.paddingTop)
            assertEquals(0.75f, styled.alpha)
            assertEquals("transform translateX was not applied", (4 * density), styled.translationX, 1f)
            assertEquals("transform scaleX was not applied", 0.9f, styled.scaleX, 0.01f)
            assertEquals("transform rotate was not applied", 2f, styled.rotation, 0.1f)
            assertTrue("styled row should have laid out before skew drawing", styled.width > 0 && styled.height > 0)
            assertEquals("FIRST", styledFirst.text.toString())
            assertEquals(Color.rgb(0xfe, 0xdc, 0xba), styledFirst.currentTextColor)
            assertEquals(21f, styledFirst.textSize / density)
            assertTrue(styledFirst.typeface.style and Typeface.BOLD != 0)
            assertTrue(styledFirst.typeface.style and Typeface.ITALIC != 0)
            val decorations = (styledFirst.text as? Spanned)?.getSpans(0, styledFirst.text.length, ReplacementSpan::class.java).orEmpty()
            assertTrue("text decoration span was not applied", decorations.isNotEmpty())
            assertEquals((70 * density).toInt(), styledFirst.layoutParams.width)
            val gradient = awaitView(activity, "gradient-box")
            val gradientBackground = gradient.background as? GradientDrawable
            assertTrue("gradient fixture did not use a GradientDrawable", gradientBackground != null)
            assertEquals(GradientDrawable.Orientation.TL_BR, gradientBackground?.orientation)
            assertEquals(3, gradientBackground?.colors?.size)
            awaitView(activity, "grid-wrap")
            val gridFirst = awaitView(activity, "grid-first")
            val gridSecond = awaitView(activity, "grid-second")
            val gridThird = awaitView(activity, "grid-third")
            assertEquals(gridFirst.top, gridSecond.top)
            assertTrue("grid columns did not lay out side by side", gridSecond.left > gridFirst.left)
            assertTrue("grid rows did not advance after the first track", gridThird.top > gridFirst.top)
            awaitView(activity, "grid-template-rows")
            val templateFirst = awaitView(activity, "grid-template-rows-first")
            val templateThird = awaitView(activity, "grid-template-rows-third")
            assertEquals(templateFirst.height, templateThird.height)
            assertEquals("explicit grid rows did not fill the definite height", 44.0 * density, (templateThird.top - templateFirst.top).toDouble(), 1.0)
            val fractionalGrid = awaitView(activity, "grid-fractional-wrap")
            val fractionalFirst = awaitView(activity, "grid-fractional-first")
            val fractionalSecond = awaitView(activity, "grid-fractional-second")
            val fractionalThird = awaitView(activity, "grid-fractional-third")
            assertEquals(fractionalFirst.width, fractionalSecond.width)
            assertTrue("fractional grid columns overlapped", fractionalSecond.left > fractionalFirst.right)
            assertTrue("fractional grid overflowed its container", fractionalThird.right <= fractionalGrid.right)
            // A child's top and left are in its container's coordinates.
            val gridAlign = awaitView(activity, "grid-align-wrap")
            val gridAlignFirst = awaitView(activity, "grid-align-first")
            val gridAlignThird = awaitView(activity, "grid-align-third")
            assertTrue("grid alignContent did not center its rows", gridAlignFirst.top > (20 * density).toInt())
            val gridAspect = awaitView(activity, "grid-aspect-ratio-box")
            assertEquals((80 * density).toInt(), gridAspect.width)
            assertEquals((40 * density).toInt(), gridAspect.height)
            val gridPercentHeight = awaitView(activity, "grid-percent-height")
            assertEquals((40 * density).toInt(), gridPercentHeight.height)
            val gridEvenly = awaitView(activity, "grid-align-evenly-wrap")
            val gridEvenlyFirst = awaitView(activity, "grid-evenly-first")
            val gridEvenlyThird = awaitView(activity, "grid-evenly-third")
            assertTrue("grid space-evenly missed the leading slot", gridEvenlyFirst.top > (10 * density).toInt())
            assertTrue("grid space-evenly missed the inter-row slot", gridEvenlyThird.top - gridEvenlyFirst.top > (35 * density).toInt())
            val aspectRatioBox = awaitView(activity, "aspect-ratio-box")
            // 100 points is 262.5 pixels at 2.625: a pixel either way is rounding.
            assertEquals("aspectRatio width", 100.0 * density, aspectRatioBox.width.toDouble(), 1.0)
            assertEquals("aspectRatio height", 50.0 * density, aspectRatioBox.height.toDouble(), 1.0)
            val alignFirst = awaitView(activity, "align-content-first")
            val alignThird = awaitView(activity, "align-content-third")
            assertTrue("alignContent did not distribute wrapped lines", alignThird.top - alignFirst.top > (50 * density).toInt())
            awaitView(activity, "align-content-stretch-wrap")
            val stretchFirst = awaitView(activity, "align-stretch-first")
            val stretchThird = awaitView(activity, "align-stretch-third")
            assertTrue("alignContent stretch did not expand the first line", stretchFirst.height > (35 * density).toInt())
            assertTrue("alignContent stretch did not expand the line height", stretchThird.top - stretchFirst.top > (35 * density).toInt())
            val evenly = awaitView(activity, "align-content-evenly-wrap")
            val evenlyFirst = awaitView(activity, "align-evenly-first")
            val evenlyThird = awaitView(activity, "align-evenly-third")
            assertTrue("alignContent space-evenly missed the leading slot", evenlyFirst.top > (10 * density).toInt())
            assertTrue("alignContent space-evenly missed the inter-line slot", evenlyThird.top - evenlyFirst.top > (35 * density).toInt())
            val growFirst = awaitView(activity, "flex-grow-first")
            val growSecond = awaitView(activity, "flex-grow-second")
            assertTrue("flexGrow did not consume remaining main-axis space", growFirst.width > growSecond.width)
            val capped = awaitView(activity, "flex-bound-first")
            val redistributed = awaitView(activity, "flex-bound-second")
            assertEquals("maxWidth did not freeze the capped flex item", 64.0 * density, capped.width.toDouble(), 2.0 * density)
            assertTrue("remaining flex space was not redistributed", redistributed.width > capped.width + (40 * density).toInt())
            val justifyCenter = awaitView(activity, "justify-center-wrap")
            val justifyCenterFirst = awaitView(activity, "justify-center-first")
            val justifyCenterSecond = awaitView(activity, "justify-center-second")
            assertTrue("shared justify-center position was not applied", justifyCenterFirst.left > (20 * density).toInt())
            assertTrue("shared justify-center gap was not applied", justifyCenterSecond.left > justifyCenterFirst.right)
            val justifyBetween = awaitView(activity, "justify-between-wrap")
            val justifyBetweenFirst = awaitView(activity, "justify-between-first")
            val justifyBetweenSecond = awaitView(activity, "justify-between-second")
            assertTrue("shared space-between leading position was not applied", justifyBetweenFirst.left <= (20 * density).toInt())
            assertTrue("shared space-between trailing position was not applied", justifyBetweenSecond.right >= justifyBetween.width - (20 * density).toInt())
            val crossAxis = awaitView(activity, "cross-axis-wrap")
            val crossCenter = awaitView(activity, "cross-axis-center")
            val crossEnd = awaitView(activity, "cross-axis-end")
            assertTrue("alignItems center did not center the child", abs(crossCenter.top + crossCenter.height / 2 - crossAxis.height / 2) <= (3 * density).toInt())
            assertTrue("alignSelf flex-end did not move the child to the line end", crossEnd.top > crossCenter.top)
            val baseline = awaitView(activity, "baseline-wrap")
            val baselineLarge = awaitView(activity, "baseline-large")
            val baselineSmall = awaitView(activity, "baseline-small")
            assertTrue("baseline alignment did not lower the smaller label", baselineLarge.top < baselineSmall.top)
            val reverseColumn = awaitView(activity, "reverse-column") as LinearLayout
            val reverseColumnFirst = awaitView(activity, "reverse-column-first")
            val reverseColumnSecond = awaitView(activity, "reverse-column-second")
            assertEquals(LinearLayout.VERTICAL, reverseColumn.orientation)
            assertTrue("column-reverse did not invert the main axis", reverseColumnFirst.top > reverseColumnSecond.top)
            val reverseWrap = awaitView(activity, "reverse-wrap")
            val reverseWrapFirst = awaitView(activity, "reverse-wrap-first")
            val reverseWrapSecond = awaitView(activity, "reverse-wrap-second")
            val reverseWrapThird = awaitView(activity, "reverse-wrap-third")
            val reverseWrapFourth = awaitView(activity, "reverse-wrap-fourth")
            assertTrue("row-reverse did not reverse the first wrapped line", reverseWrapFirst.left > reverseWrapSecond.left)
            assertTrue("row-reverse did not reverse the second wrapped line", reverseWrapThird.left > reverseWrapFourth.left)
            assertTrue("row-reverse reversed wrapped line order", reverseWrapThird.top > reverseWrapFirst.top)
            assertTrue("row-reverse wrapped line escaped its container", reverseWrapFourth.bottom <= reverseWrap.bottom)
            val link = awaitView(activity, "native-link")
            assertTrue("native link should be a TextView", link is TextView)
            assertEquals("Open native link", (link as TextView).text.toString())
            assertTrue(link.contentDescription.toString().contains("ready"))
            assertEquals("Opens status", link.tooltipText)
            instrumentation.runOnMainSync { link.performClick() }
            awaitText(activity, "native-link-status", "link pressed")
            click(activity, "toggle-link-accessibility")
            awaitText(activity, "native-link-status", "link accessibility disabled")
            assertTrue("accessibilityState.disabled should disable the link", !link.isEnabled)
            click(activity, "toggle-link-accessibility")
            awaitText(activity, "native-link-status", "link accessibility enabled")
            assertTrue("clearing accessibilityState.disabled should restore the link", link.isEnabled)
            instrumentation.runOnMainSync { link.performClick() }
            awaitText(activity, "native-link-status", "link pressed")
            val panel = awaitView(activity, "native-panel")
            instrumentation.runOnMainSync { panel.performClick() }
            awaitText(activity, "native-link-status", "panel pressed")
            click(activity, "toggle-panel-accessibility")
            awaitText(activity, "native-link-status", "panel accessibility disabled")
            assertFalse("accessibilityState.disabled should disable a generic pressable", panel.isEnabled)
            click(activity, "toggle-panel-accessibility")
            awaitText(activity, "native-link-status", "panel accessibility enabled")
            assertTrue("clearing accessibilityState.disabled should restore a generic pressable", panel.isEnabled)
            instrumentation.runOnMainSync { panel.performClick() }
            awaitText(activity, "native-link-status", "panel pressed")
            val pressable = awaitView(activity, "native-pressable")
            assertTrue("native Pressable should be a container", pressable is ViewGroup)
            instrumentation.runOnMainSync { pressable.performClick() }
            awaitText(activity, "native-link-status", "pressable pressed")
            val rawPressable = awaitView(activity, "native-raw-pressable") as ViewGroup
            val rawLabel = (0 until rawPressable.childCount)
                .map { rawPressable.getChildAt(it) }
                .filterIsInstance<TextView>()
                .firstOrNull { it.text.toString() == "RAW PRESSABLE" }
            assertTrue("raw native text child was not created", rawLabel != null)
            assertEquals("raw native text did not inherit its parent colour", Color.rgb(0xef, 0x44, 0x44), rawLabel!!.currentTextColor)
            assertEquals("raw native text did not inherit its parent font size", 18f, rawLabel.textSize / activity.resources.displayMetrics.scaledDensity, 0.1f)
            instrumentation.runOnMainSync {
                val downTime = SystemClock.uptimeMillis()
                val x = pressable.width / 2f
                val y = pressable.height / 2f
                val down = MotionEvent.obtain(downTime, downTime, MotionEvent.ACTION_DOWN, x, y, 0)
                val up = MotionEvent.obtain(downTime, downTime + 32, MotionEvent.ACTION_UP, x, y, 0)
                pressable.dispatchTouchEvent(down)
                pressable.dispatchTouchEvent(up)
                down.recycle()
                up.recycle()
            }
            awaitText(activity, "pressable-lifecycle", "Press lifecycle: 1/1")
            val disabledPressable = awaitView(activity, "disabled-pressable")
            assertFalse("disabled Pressable should be disabled", disabledPressable.isEnabled)
            instrumentation.runOnMainSync { disabledPressable.performClick() }
            awaitText(activity, "native-link-status", "pressable pressed")
            val longPressPanel = awaitView(activity, "long-press-panel")
            assertTrue("generic onLongPress view was not long-clickable", longPressPanel.performLongClick())
            awaitText(activity, "long-press-status", "panel long pressed")
            click(activity, "toggle-long-press-accessibility")
            awaitText(activity, "long-press-status", "long press disabled")
            assertTrue("disabled long-press view remained enabled", !longPressPanel.isEnabled)
            assertTrue("disabled long-press view still accepted a click", !longPressPanel.performLongClick())
            click(activity, "toggle-long-press-accessibility")
            awaitText(activity, "long-press-status", "long press enabled")
            assertTrue("re-enabled long-press view did not accept a click", longPressPanel.performLongClick())
            awaitText(activity, "long-press-status", "panel long pressed")
            val initiallyTintedBackground = awaitView(activity, "native-image-background") as ViewGroup
            assertTrue("initial ImageBackground tint was not applied", (initiallyTintedBackground.getChildAt(0) as ImageView).colorFilter != null)
            click(activity, "toggle-image-tint")
            awaitText(activity, "image-tint-status", "image tint off")
            awaitImageTintCleared(activity, "native-image")
            val dynamicResizeImage = awaitView(activity, "dynamic-resize-image") as ImageView
            assertEquals("dynamic image should start in cover mode", ImageView.ScaleType.CENTER_CROP, dynamicResizeImage.scaleType)
            click(activity, "toggle-image-resize-mode")
            awaitText(activity, "image-resize-mode-status", "contain")
            assertEquals("dynamic image resize mode was not reconciled", ImageView.ScaleType.CENTER_INSIDE, dynamicResizeImage.scaleType)
            click(activity, "toggle-image-resize-mode")
            awaitText(activity, "image-resize-mode-status", "cover")
            assertEquals("dynamic image resize mode did not restore cover", ImageView.ScaleType.CENTER_CROP, dynamicResizeImage.scaleType)
            val clearedBackgroundImage = (awaitView(activity, "native-image-background") as ViewGroup).getChildAt(0) as ImageView
            assertTrue("ImageBackground tint was not cleared", clearedBackgroundImage.colorFilter == null)
            val tintedUnsupported = awaitView(activity, "unsupported-image") as ImageView
            assertEquals(1, tintedUnsupported.contentDescription.toString().split("Unsupported image source").size - 1)
            val paddingButton = awaitView(activity, "toggle-button-padding") as Button
            val initialButtonPadding = paddingButton.paddingLeft
            click(activity, "toggle-button-padding")
            repeat(75) {
                if (paddingButton.paddingLeft > initialButtonPadding) return@repeat
                SystemClock.sleep(100)
            }
            assertTrue("button padding style was not applied", paddingButton.paddingLeft > initialButtonPadding)
            click(activity, "toggle-button-padding")
            repeat(75) {
                if (paddingButton.paddingLeft == initialButtonPadding) return@repeat
                SystemClock.sleep(100)
            }
            assertEquals("removed button padding style was retained", initialButtonPadding, paddingButton.paddingLeft)
            val paddedNameInput = awaitView(activity, "name-input") as EditText
            val initialInputPadding = paddedNameInput.paddingLeft
            click(activity, "toggle-input-padding")
            repeat(75) {
                if (paddedNameInput.paddingLeft > initialInputPadding) return@repeat
                SystemClock.sleep(100)
            }
            assertTrue("input padding style was not applied", paddedNameInput.paddingLeft > initialInputPadding)
            click(activity, "toggle-input-padding")
            repeat(75) {
                if (paddedNameInput.paddingLeft == initialInputPadding) return@repeat
                SystemClock.sleep(100)
            }
            assertEquals("removed input padding style was retained", initialInputPadding, paddedNameInput.paddingLeft)
            val styleToggle = awaitView(activity, "toggle-button-style") as Button
            var styleInfo: AccessibilityNodeInfo? = null
            instrumentation.runOnMainSync { styleInfo = styleToggle.createAccessibilityNodeInfo() }
            assertTrue("selected accessibility state should start clear", styleInfo?.isSelected == false)
            click(activity, "toggle-button-style")
            awaitText(activity, "native-link-status", "button style accented")
            val accentedButton = awaitView(activity, "toggle-button-style") as Button
            assertEquals(Color.rgb(0xef, 0x44, 0x44), accentedButton.currentTextColor)
            instrumentation.runOnMainSync { styleInfo = accentedButton.createAccessibilityNodeInfo() }
            assertTrue("selected accessibility state was not exposed", styleInfo?.isSelected == true)
            click(activity, "toggle-button-style")
            awaitText(activity, "native-link-status", "button style default")
            val restoredButton = awaitView(activity, "toggle-button-style") as Button
            assertEquals("removing the authored button color did not restore the theme color", Color.rgb(0x22, 0xc5, 0x5e), restoredButton.currentTextColor)
            instrumentation.runOnMainSync { styleInfo = restoredButton.createAccessibilityNodeInfo() }
            assertTrue("clearing the selected state was not exposed", styleInfo?.isSelected == false)
            val propColorToggle = awaitView(activity, "toggle-button-prop-color") as Button
            val defaultPropColor = propColorToggle.currentTextColor
            click(activity, "toggle-button-prop-color")
            awaitText(activity, "native-link-status", "button prop accented")
            assertEquals(Color.rgb(0xef, 0x44, 0x44), propColorToggle.currentTextColor)
            click(activity, "toggle-button-prop-color")
            awaitText(activity, "native-link-status", "button prop default")
            assertEquals("removing the direct button color did not restore the baseline", defaultPropColor, propColorToggle.currentTextColor)
            val dynamicStyleBox = awaitView(activity, "dynamic-style-box")
            assertTrue("custom panel style should use a GradientDrawable", dynamicStyleBox.background is GradientDrawable)
            click(activity, "toggle-panel-style")
            awaitText(activity, "panel-style-status", "panel style off")
            assertTrue("removing panel style should restore the default background", dynamicStyleBox.background == null)
            click(activity, "toggle-panel-style")
            awaitText(activity, "panel-style-status", "panel style on")
            assertTrue("restoring panel style should recreate its drawable", dynamicStyleBox.background is GradientDrawable)
            val dynamicShadowBox = awaitView(activity, "dynamic-shadow-box")
            click(activity, "toggle-shadow-style")
            awaitText(activity, "shadow-style-status", "shadow style off")
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.P) {
                assertEquals("removed shadow style retained ambient color", Color.BLACK, dynamicShadowBox.outlineAmbientShadowColor)
                assertEquals("removed shadow style retained spot color", Color.BLACK, dynamicShadowBox.outlineSpotShadowColor)
                assertEquals("removed shadow style retained elevation", 0f, dynamicShadowBox.elevation)
            }
            click(activity, "toggle-shadow-style")
            awaitText(activity, "shadow-style-status", "shadow style on")
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.P) {
                assertTrue("restoring shadow style did not apply a custom ambient color", dynamicShadowBox.outlineAmbientShadowColor != Color.BLACK)
                assertTrue("restoring shadow style did not install an outline", dynamicShadowBox.outlineProvider !== ViewOutlineProvider.BACKGROUND)
            }
            val nullWidthText = awaitView(activity, "null-width-text")
            val explicitTextWidth = nullWidthText.width
            assertTrue("explicit text width was not applied", explicitTextWidth > (150 * density).toInt())
            click(activity, "toggle-null-width")
            awaitWidthDecrease(nullWidthText, explicitTextWidth, 20, density)
            val percentWidth = awaitView(activity, "percent-width")
            assertEquals((120 * density).toInt(), percentWidth.width)
            val percentBasisFirst = awaitView(activity, "percent-basis-first")
            val percentBasisSecond = awaitView(activity, "percent-basis-second")
            assertEquals((120 * density).toInt(), percentBasisFirst.width)
            assertEquals((120 * density).toInt(), percentBasisSecond.width)
            val independentGapFirst = awaitView(activity, "independent-gap-first")
            val independentGapSecond = awaitView(activity, "independent-gap-second")
            val independentGapThird = awaitView(activity, "independent-gap-third")
            assertEquals(
                "column gap was not shared through the native layout ABI",
                50.0 * density,
                (independentGapSecond.left - independentGapFirst.left).toDouble(),
                1.0,
            )
            assertEquals(
                "row gap was not shared through the native layout ABI",
                22.0 * density,
                (independentGapThird.top - independentGapFirst.top).toDouble(),
                1.0,
            )
            val nestedSharedColumn = awaitView(activity, "nested-shared-column")
            val nestedSharedFirst = awaitView(activity, "nested-shared-first")
            val nestedSharedSecond = awaitView(activity, "nested-shared-second")
            val nestedSharedSibling = awaitView(activity, "nested-shared-sibling")
            assertEquals(
                "nested column gap was not preserved",
                18.0 * density,
                (nestedSharedSecond.top - nestedSharedFirst.top).toDouble(),
                1.0,
            )
            assertEquals(
                "nested row gap was not preserved",
                80.0 * density,
                (nestedSharedSibling.left - nestedSharedColumn.left).toDouble(),
                1.0,
            )
            val nestedPercentParent = awaitView(activity, "nested-percent-parent")
            val nestedPercentChild = awaitView(activity, "nested-percent-child")
            assertEquals((80 * density).toInt(), nestedPercentParent.width)
            assertEquals(
                "nested percentage width used the outer parent",
                36.0 * density,
                nestedPercentChild.width.toDouble(),
                1.0,
            )
            assertEquals(
                "nested percentage height used the outer parent",
                26.0 * density,
                nestedPercentChild.height.toDouble(),
                1.0,
            )
            val booleanWidthText = awaitView(activity, "boolean-width-text")
            assertTrue(
                "boolean width was treated as a numeric layout length",
                booleanWidthText.width > 20.0 * density,
            )
            val booleanFontSizeText = awaitView(activity, "boolean-font-size-text") as TextView
            assertTrue(
                "boolean font size was treated as a numeric style",
                booleanFontSizeText.textSize > 10.0f * density,
            )
            val booleanNumberLines = awaitView(activity, "boolean-number-lines") as TextView
            assertTrue(
                "boolean numberOfLines was treated as numeric",
                booleanNumberLines.height > 24.0 * density,
            )
            val nestedShrinkRowText = awaitView(activity, "nested-shrink-row-text")
            val nestedShrinkColumnText = awaitView(activity, "nested-shrink-column-text")
            assertEquals(
                "nested horizontal text did not use its parent flex-shrink default",
                60.0 * density,
                nestedShrinkRowText.width.toDouble(),
                1.0,
            )
            assertEquals(
                "nested vertical text incorrectly used a horizontal flex-shrink default",
                80.0 * density,
                nestedShrinkColumnText.height.toDouble(),
                1.0,
            )
            val nestedGrid = awaitView(activity, "nested-grid")
            val nestedGridFirst = awaitView(activity, "nested-grid-first")
            val nestedGridSecond = awaitView(activity, "nested-grid-second")
            val nestedGridThird = awaitView(activity, "nested-grid-third")
            val nestedGridSibling = awaitView(activity, "nested-grid-sibling")
            assertEquals(
                "nested grid columns were not shared through the tree ABI",
                52.0 * density,
                (nestedGridSecond.left - nestedGridFirst.left).toDouble(),
                1.0,
            )
            assertEquals(
                "nested grid rows were not shared through the tree ABI",
                26.0 * density,
                (nestedGridThird.top - nestedGridFirst.top).toDouble(),
                1.0,
            )
            assertEquals(
                "nested grid parent placement was not preserved",
                110.0 * density,
                (nestedGridSibling.left - nestedGrid.left).toDouble(),
                1.0,
            )
            val nestedReverse = awaitView(activity, "nested-reverse")
            val nestedReverseFirst = awaitView(activity, "nested-reverse-first")
            val nestedReverseSecond = awaitView(activity, "nested-reverse-second")
            val nestedReverseSibling = awaitView(activity, "nested-reverse-sibling")
            assertTrue("nested reverse flow did not use the shared v2 tree ABI", nestedReverseFirst.top > nestedReverseSecond.top)
            assertEquals("nested reverse parent placement was not preserved", (56 * density).toInt(), nestedReverseSibling.left - nestedReverse.left)
            val nestedWrapReverse = awaitView(activity, "nested-wrap-reverse")
            val nestedWrapReverseFirst = awaitView(activity, "nested-wrap-reverse-first")
            val nestedWrapReverseSecond = awaitView(activity, "nested-wrap-reverse-second")
            val nestedWrapReverseSibling = awaitView(activity, "nested-wrap-reverse-sibling")
            assertTrue("nested wrap-reverse flow did not use the shared v3 tree ABI", nestedWrapReverseFirst.top > nestedWrapReverseSecond.top)
            assertEquals("nested wrap-reverse parent placement was not preserved", (56 * density).toInt(), nestedWrapReverseSibling.left - nestedWrapReverse.left)
            val toggle = awaitView(activity, "native-switch")
            assertTrue("native switch should be an Android Switch", toggle is Switch)
            val nativeSwitch = toggle as Switch
            assertTrue("native switch should start off", !nativeSwitch.isChecked)
            assertTrue("native switch should apply track tint", nativeSwitch.trackTintList != null)
            assertTrue("native switch should apply thumb tint", nativeSwitch.thumbTintList != null)
            val uncontrolledSwitch = awaitView(activity, "uncontrolled-switch") as Switch
            assertTrue("uncontrolled switch should start off", !uncontrolledSwitch.isChecked)
            instrumentation.runOnMainSync { uncontrolledSwitch.performClick() }
            assertTrue("uncontrolled switch should keep its native toggle", uncontrolledSwitch.isChecked)
            val nullableSwitch = awaitView(activity, "nullable-switch") as Switch
            assertTrue("null switch value should fall back to checked", nullableSwitch.isChecked)
            val precedenceSwitch = awaitView(activity, "switch-value-precedence") as Switch
            assertTrue("non-null switch value should take precedence over checked", !precedenceSwitch.isChecked)
            var nullableSwitchInfo: AccessibilityNodeInfo? = null
            instrumentation.runOnMainSync { nullableSwitchInfo = nullableSwitch.createAccessibilityNodeInfo() }
            assertTrue("native checked state should remain accessible without accessibilityState", nullableSwitchInfo?.isChecked == true)
            click(activity, "toggle-invalid-switch-colors")
            awaitText(activity, "invalid-control-style-status", "invalid switch colors on")
            assertTrue("uncontrolled switch should survive reconciliation", uncontrolledSwitch.isChecked)
            assertTrue("Invalid switch track colors should restore the native default", nativeSwitch.trackTintList == null)
            assertTrue("Invalid switch thumb color should restore the native default", nativeSwitch.thumbTintList == null)
            click(activity, "toggle-invalid-switch-colors")
            awaitText(activity, "invalid-control-style-status", "invalid switch colors off")
            assertTrue("Restored switch track colors should be applied", nativeSwitch.trackTintList != null)
            assertTrue("Restored switch thumb color should be applied", nativeSwitch.thumbTintList != null)
            val picker = awaitView(activity, "native-picker")
            assertTrue("native picker should be an Android Spinner", picker is Spinner)
            // Spinner finishes adapter initialization on the UI queue. Drain
            // that work before simulating a choice, as a real picker tap does.
            instrumentation.waitForIdleSync()
            awaitText(activity, "picker-value", "one")
            assertEquals("initial picker selection must not emit onChange", "button prop default", (awaitView(activity, "native-link-status") as TextView).text.toString())
            instrumentation.runOnMainSync { (picker as Spinner).setSelection(1) }
            awaitText(activity, "picker-value", "two")
            awaitText(activity, "native-link-status", "picker two")
            val itemsPicker = awaitView(activity, "native-items-picker")
            assertTrue("items picker should be an Android Spinner", itemsPicker is Spinner)
            instrumentation.waitForIdleSync()
            awaitText(activity, "items-picker-value", "one")
            assertEquals("reconciling another picker must not emit onChange", "picker two", (awaitView(activity, "native-link-status") as TextView).text.toString())
            assertEquals("selectedValue should take precedence over value", 0, (itemsPicker as Spinner).selectedItemPosition)
            instrumentation.runOnMainSync { (itemsPicker as Spinner).setSelection(1) }
            // Numeric IDs keep their original string representation.
            awaitText(activity, "items-picker-value", "2")
            awaitText(activity, "native-link-status", "items picker 2")
            instrumentation.runOnMainSync { (itemsPicker as Spinner).setSelection(2) }
            awaitText(activity, "items-picker-value", "")
            awaitText(activity, "native-link-status", "items picker ")
            val dateRoot = awaitView(activity, "native-date-picker")
            val nativeDatePicker = findType(dateRoot, DatePicker::class.java)
            assertTrue("native date picker should contain an Android DatePicker", nativeDatePicker != null)
            assertEquals("date picker minimum bound", "2026-10-01", java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US).format(java.util.Date(nativeDatePicker!!.minDate)))
            assertEquals("date picker maximum bound", "2026-12-31", java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US).format(java.util.Date(nativeDatePicker.maxDate)))
            instrumentation.runOnMainSync { nativeDatePicker.updateDate(2026, 10, 15) }
            awaitText(activity, "date-value", "2026-11-15")
            awaitText(activity, "date-event-status", "2026-11-15|event complete")
            val timeRoot = awaitView(activity, "native-time-picker")
            val nativeTimePicker = findType(timeRoot, TimePicker::class.java)
            assertTrue("native time picker should contain an Android TimePicker", nativeTimePicker != null)
            assertEquals(7, nativeTimePicker!!.hour)
            assertEquals(30, nativeTimePicker.minute)
            instrumentation.runOnMainSync { nativeTimePicker.minute = 33 }
            awaitText(activity, "time-value", "07:35")
            awaitText(activity, "date-event-status", "07:35|event complete")
            val countdownRoot = awaitView(activity, "native-countdown")
            val nativeCountdown = findType(countdownRoot, TimePicker::class.java)
            assertTrue("native countdown should contain an Android TimePicker", nativeCountdown != null)
            assertEquals(1, nativeCountdown!!.hour)
            assertEquals(30, nativeCountdown.minute)
            instrumentation.runOnMainSync { nativeCountdown.minute = 31 }
            awaitText(activity, "countdown-value", "01:31:45")
            awaitText(activity, "date-event-status", "01:31:45|duration complete")
            val checkbox = awaitView(activity, "native-checkbox")
            assertTrue("native checkbox should be an Android CheckBox", checkbox is CheckBox)
            assertFalse("native checkbox should start unchecked", (checkbox as CheckBox).isChecked)
            instrumentation.runOnMainSync { checkbox.performClick() }
            awaitText(activity, "checkbox-status", "checkbox on")
            var checkboxInfo: AccessibilityNodeInfo? = null
            instrumentation.runOnMainSync { checkboxInfo = checkbox.createAccessibilityNodeInfo() }
            assertTrue("native checkbox checked state should remain accessible without accessibilityState", checkboxInfo?.isChecked == true)
            // Prop updates must retain the dedicated change handler too.
            instrumentation.runOnMainSync { checkbox.performClick() }
            awaitText(activity, "checkbox-status", "checkbox off")
            instrumentation.runOnMainSync { checkbox.performClick() }
            awaitText(activity, "checkbox-status", "checkbox on")
            val indeterminateCheckbox = awaitView(activity, "native-checkbox-indeterminate") as CheckBox
            assertFalse("indeterminate checkbox should not report checked", indeterminateCheckbox.isChecked)
            assertTrue("indeterminate checkbox should retain its mixed state", indeterminateCheckbox.isActivated)
            assertEquals("mixed", ViewCompat.getStateDescription(indeterminateCheckbox))
            instrumentation.runOnMainSync { indeterminateCheckbox.performClick() }
            assertTrue("indeterminate checkbox should become checked on first toggle", indeterminateCheckbox.isChecked)
            val precedenceCheckbox = awaitView(activity, "checkbox-checked-precedence") as CheckBox
            assertTrue("checked should take precedence over value", !precedenceCheckbox.isChecked)
            val styledIndicator = awaitView(activity, "native-indicator") as ProgressBar
            assertTrue("authored activity-indicator color should be applied", styledIndicator.indeterminateTintList != null)
            click(activity, "toggle-invalid-control-colors")
            awaitText(activity, "invalid-control-style-status", "invalid control colors on")
            assertTrue("Invalid checkbox color should restore the native default", (checkbox as CheckBox).buttonTintList == null)
            assertTrue("Invalid activity-indicator color should restore the native default", styledIndicator.indeterminateTintList == null)
            click(activity, "toggle-invalid-control-colors")
            awaitText(activity, "invalid-control-style-status", "invalid control colors off")
            assertTrue("Restored checkbox color should be applied", (checkbox as CheckBox).buttonTintList != null)
            assertTrue("Restored activity-indicator color should be applied", styledIndicator.indeterminateTintList != null)
            val modal = awaitView(activity, "native-modal")
            assertTrue("native modal should be a container", modal is ViewGroup)
            assertEquals("modal should start hidden", View.GONE, modal.visibility)
            click(activity, "toggle-modal")
            repeat(20) {
                if (modal.visibility == View.VISIBLE) return@repeat
                SystemClock.sleep(100)
            }
            assertEquals("modal should become visible", View.VISIBLE, modal.visibility)
            assertEquals("TalkBack must not reach the page behind a modal", View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                awaitView(activity, "root").importantForAccessibility)
            assertTrue("The modal itself must remain accessible", modal.importantForAccessibility != View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS)
            awaitText(activity, "modal-content", "Modal content")
            // onShow is delivered after native reconciliation returns to the queue.
            awaitText(activity, "modal-status", "modal shown")
            awaitText(activity, "modal-opacity", "1")
            click(activity, "toggle-modal-opacity")
            awaitText(activity, "modal-opacity", "0.45")
            assertEquals("visible modal opacity should update in place", 0.45f, modal.alpha, 0.01f)
            click(activity, "toggle-modal")
            awaitText(activity, "modal-status", "modal dismissed")
            awaitView(activity, "root") { it.importantForAccessibility != View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS }
            click(activity, "toggle-modal")
            awaitText(activity, "modal-status", "modal shown")
            instrumentation.runOnMainSync { activity.onBackPressed() }
            awaitText(activity, "modal-request-status", "modal requested back")
            awaitText(activity, "modal-status", "modal dismissed")
            click(activity, "toggle-modal")
            awaitText(activity, "modal-status", "modal shown")
            click(activity, "toggle-nested-popup")
            val popupDensity = activity.resources.displayMetrics.density
            val nestedPopup = awaitView(activity, "nested-popup") {
                it.width == (160 * popupDensity).roundToInt() && it.height == (64 * popupDensity).roundToInt()
                    && it.left == (48 * popupDensity).roundToInt() && it.top == (72 * popupDensity).roundToInt()
            }
            awaitText(activity, "nested-popup-content", "Nested popup")
            // Modal overlays are promoted beside the authored root. Dispatch
            // through their actual screen viewport, as real touch input does.
            val popupRoot = nestedPopup.parent as ViewGroup
            assertSame("nested popup should share its modal's screen viewport", modal.parent, popupRoot)
            assertSame("authored root should remain inside that viewport", awaitView(activity, "root").parent, popupRoot)
            assertTrue("nested popup should remain above its parent modal (popup=${popupRoot.indexOfChild(nestedPopup)}, modal=${popupRoot.indexOfChild(modal)})", popupRoot.indexOfChild(nestedPopup) > popupRoot.indexOfChild(modal))
            instrumentation.runOnMainSync {
                val downTime = SystemClock.uptimeMillis()
                val x = (popupRoot.width - 20).toFloat()
                val y = (popupRoot.height - 20).toFloat()
                val down = MotionEvent.obtain(downTime, downTime, MotionEvent.ACTION_DOWN, x, y, 0)
                popupRoot.dispatchTouchEvent(down)
                down.recycle()
                val up = MotionEvent.obtain(downTime, downTime + 32, MotionEvent.ACTION_UP, x, y, 0)
                popupRoot.dispatchTouchEvent(up)
                up.recycle()
            }
            awaitText(activity, "nested-popup-request-status", "nested popup requested backdrop")
            var nestedPopupRemoved = false
            repeat(25) {
                instrumentation.runOnMainSync { nestedPopupRemoved = find(activity.window.decorView, "nested-popup") == null }
                if (nestedPopupRemoved) return@repeat
                SystemClock.sleep(100)
            }
            assertTrue("dismissed nested popup should be removed", nestedPopupRemoved || nestedPopup.visibility != View.VISIBLE)
            assertEquals("dismissing a nested popup should retain its parent modal", View.VISIBLE, modal.visibility)
            // Close the parent before the independent popup test. Otherwise
            // the later reopen can incorrectly pass on a stale onShow label.
            click(activity, "toggle-modal")
            awaitText(activity, "modal-status", "modal dismissed")
            click(activity, "toggle-popup")
            val popup = awaitView(activity, "native-popup") {
                it.width == (180 * popupDensity).roundToInt() && it.height == (72 * popupDensity).roundToInt()
                    && it.left == (24 * popupDensity).roundToInt() && it.top == (36 * popupDensity).roundToInt()
            }
            awaitText(activity, "popup-content", "Popup content")
            assertEquals(
                "non-modal top should use the screenViewport origin, not a second safe-area offset",
                (36 * popupDensity).roundToInt(), popup.top,
            )
            instrumentation.runOnMainSync {
                val downTime = SystemClock.uptimeMillis()
                val x = (popupRoot.width - 20).toFloat()
                val y = (popupRoot.height - 20).toFloat()
                val down = MotionEvent.obtain(downTime, downTime, MotionEvent.ACTION_DOWN, x, y, 0)
                popupRoot.dispatchTouchEvent(down)
                down.recycle()
                val up = MotionEvent.obtain(downTime, downTime + 32, MotionEvent.ACTION_UP, x, y, 0)
                popupRoot.dispatchTouchEvent(up)
                up.recycle()
            }
            awaitText(activity, "popup-request-status", "popup requested backdrop")
            var popupRemoved = false
            repeat(25) {
                instrumentation.runOnMainSync { popupRemoved = find(activity.window.decorView, "native-popup") == null }
                if (popupRemoved) return@repeat
                SystemClock.sleep(100)
            }
            assertTrue("dismissed non-modal popup should be removed", popupRemoved || popup.visibility != View.VISIBLE)
            click(activity, "toggle-modal")
            awaitText(activity, "modal-status", "modal shown")
            click(activity, "remove-modal")
            var removed = false
            repeat(25) {
                instrumentation.runOnMainSync { removed = find(activity.window.decorView, "native-modal") == null }
                if (removed) return@repeat
                SystemClock.sleep(100)
            }
            assertTrue("unmounted modal should be removed from the screen overlay", removed)
            val justifiedText = awaitView(activity, "justified-text") as TextView
            assertEquals("justified text should use the Android inter-word mode", Layout.JUSTIFICATION_MODE_INTER_WORD, justifiedText.justificationMode)
            instrumentation.runOnMainSync { nativeSwitch.performClick() }
            awaitText(activity, "native-link-status", "switch on")
            var switchInfo: AccessibilityNodeInfo? = null
            instrumentation.runOnMainSync { switchInfo = nativeSwitch.createAccessibilityNodeInfo() }
            assertTrue("checked accessibility state was not exposed", switchInfo?.isChecked == true)
            val slider = awaitView(activity, "native-slider")
            assertTrue("native slider should be a SeekBar", slider is SeekBar)
            // One native position represents each authored 0.1 step.
            assertEquals("stepped slider should expose ten positions", 10, (slider as SeekBar).max)
            instrumentation.runOnMainSync { slider.progress = 8 }
            awaitText(activity, "native-link-status", "slider moved")
            awaitText(activity, "slider-value", "0.8")
            val nativeSlider = slider as SeekBar
            assertEquals("slider thumb should retain its selected step", 8, nativeSlider.progress)
            assertEquals("slider minimum tint was not applied", Color.rgb(0x22, 0xc5, 0x5e), nativeSlider.progressTintList?.getColorForState(intArrayOf(), Color.TRANSPARENT))
            assertEquals("slider maximum tint was not applied", Color.rgb(0x64, 0x74, 0x8b), nativeSlider.progressBackgroundTintList?.getColorForState(intArrayOf(), Color.TRANSPARENT))
            assertEquals("slider thumb tint was not applied", Color.rgb(0x16, 0xa3, 0x4a), nativeSlider.thumbTintList?.getColorForState(intArrayOf(), Color.TRANSPARENT))
            val booleanSlider = awaitView(activity, "boolean-slider") as SeekBar
            assertEquals("Boolean slider minimum was treated as numeric", 500, booleanSlider.progress)
            click(activity, "toggle-invalid-slider-colors")
            awaitText(activity, "invalid-slider-style-status", "invalid slider colors on")
            assertTrue("Invalid minimum slider tint should restore the native default", nativeSlider.progressTintList == null)
            assertTrue("Invalid maximum slider tint should restore the native default", nativeSlider.progressBackgroundTintList == null)
            assertTrue("Invalid thumb slider tint should restore the native default", nativeSlider.thumbTintList == null)
            click(activity, "toggle-invalid-slider-colors")
            awaitText(activity, "invalid-slider-style-status", "invalid slider colors off")
            assertEquals(Color.rgb(0x22, 0xc5, 0x5e), nativeSlider.progressTintList?.getColorForState(intArrayOf(), Color.TRANSPARENT))
            assertEquals(Color.rgb(0x64, 0x74, 0x8b), nativeSlider.progressBackgroundTintList?.getColorForState(intArrayOf(), Color.TRANSPARENT))
            assertEquals(Color.rgb(0x16, 0xa3, 0x4a), nativeSlider.thumbTintList?.getColorForState(intArrayOf(), Color.TRANSPARENT))
            instrumentation.runOnMainSync {
                val downTime = SystemClock.uptimeMillis()
                val y = nativeSlider.height / 2f
                val end = nativeSlider.width.toFloat().coerceAtLeast(1f) * 0.8f
                val down = MotionEvent.obtain(downTime, downTime, MotionEvent.ACTION_DOWN, 0f, y, 0)
                val move = MotionEvent.obtain(downTime, downTime + 16, MotionEvent.ACTION_MOVE, end, y, 0)
                val up = MotionEvent.obtain(downTime, downTime + 32, MotionEvent.ACTION_UP, end, y, 0)
                try {
                    nativeSlider.dispatchTouchEvent(down)
                    nativeSlider.dispatchTouchEvent(move)
                    nativeSlider.dispatchTouchEvent(up)
                } finally {
                    down.recycle()
                    move.recycle()
                    up.recycle()
                }
            }
            awaitText(activity, "slider-completions", "Slider completions: 1")
            assertTrue("native indicator should be a ProgressBar", awaitView(activity, "native-indicator") is ProgressBar)
            val nativeIndicator = awaitView(activity, "native-indicator") as ProgressBar
            assertEquals("authored activity-indicator color was not applied", Color.rgb(0x22, 0xc5, 0x5e), nativeIndicator.indeterminateTintList?.getColorForState(intArrayOf(), Color.TRANSPARENT))
            val booleanIndicator = awaitProgressBar(activity, "boolean-indicator", "Boolean size fallback") { it.isShown }
            assertEquals("Boolean ActivityIndicator size was treated as numeric", 1f, booleanIndicator.scaleX)
            assertEquals(1f, booleanIndicator.scaleY)
            val stoppedIndicator = awaitProgressBar(activity, "stopped-indicator", "visible and stopped") {
                it.isShown && !it.isIndeterminate
            }
            assertTrue("stopped indicator should stay visible when requested", stoppedIndicator.isShown)
            assertTrue("stopped indicator should not animate", !stoppedIndicator.isIndeterminate)
            assertEquals(0.75f, stoppedIndicator.scaleX)
            assertEquals(0.75f, stoppedIndicator.scaleY)
            click(activity, "toggle-indicator-hide")
            awaitProgressBar(activity, "stopped-indicator", "hidden after dynamic prop change") { it.visibility == View.GONE }
            click(activity, "toggle-indicator-hide")
            awaitProgressBar(activity, "stopped-indicator", "visible after clearing hide prop") { it.isShown && !it.isIndeterminate }
            click(activity, "toggle-indicator-size")
            val enlargedIndicator = awaitProgressBar(activity, "stopped-indicator", "large size") { it.scaleX == 1.35f }
            assertEquals(1.35f, enlargedIndicator.scaleY)
            click(activity, "toggle-indicator-size")
            val resizedIndicator = awaitProgressBar(activity, "stopped-indicator", "small size restored") { it.scaleX == 0.75f }
            assertEquals(0.75f, resizedIndicator.scaleY)
            val scaledIndicator = awaitProgressBar(activity, "scaled-indicator", "numeric size with authored transform") { it.isShown }
            assertEquals(1f, scaledIndicator.scaleX)
            assertEquals(1f, scaledIndicator.scaleY)
            val hiddenIndicator = awaitProgressBar(activity, "hidden-indicator", "hidden") { it.visibility == View.GONE }
            assertEquals("hidesWhenStopped should hide a stopped indicator", View.GONE, hiddenIndicator.visibility)
            val displayNoneIndicator = awaitProgressBar(activity, "display-none-indicator", "hidden") { it.visibility == View.GONE }
            assertEquals("display:none should hide an activity indicator", View.GONE, displayNoneIndicator.visibility)
            val wrapped = awaitView(activity, "layout-wrap") as LinearLayout
            awaitLayoutWidth(activity, "layout-status", 240.0)
            click(activity, "toggle-layout-width")
            val reportedWidth = awaitLayoutWidth(activity, "layout-status", 180.0)
            assertEquals("layout event must describe the actual native frame", wrapped.width.toDouble() / density.toDouble(), reportedWidth, 0.000001)
            assertEquals("native frame must resize within one physical pixel", 180.0 * density.toDouble(), wrapped.width.toDouble(), 1.0)
            awaitLayoutWidth(activity, "layout-transform-status", 100.0)
            awaitText(activity, "hidden-layout-status", "Hidden layout events: 0")
            val bounded = awaitView(activity, "layout-min")
            val absolute = awaitView(activity, "layout-absolute")
            val absoluteRatio = awaitView(activity, "layout-absolute-ratio")
            val absoluteHeightRatio = awaitView(activity, "layout-absolute-height-ratio")
            assertEquals("constrained width should snap to the nearest physical pixel", 140.0 * density.toDouble(), bounded.width.toDouble(), 0.500001)
            assertTrue(
                "absolute child ignored its trailing insets",
                absolute.right <= wrapped.width - (8 * density).toInt() && absolute.bottom <= wrapped.height - (8 * density).toInt()
            )
            assertEquals("absolute aspect ratio should resolve from anchored width", 156.0 * density, absoluteRatio.width.toDouble(), 1.0)
            assertEquals("absolute aspect ratio should remeasure from anchored width", 39.0 * density, absoluteRatio.height.toDouble(), 1.0)
            assertEquals("absolute aspect ratio should derive width from authored height", 40.0 * density, absoluteHeightRatio.width.toDouble(), 1.0)
            assertEquals("absolute authored height should remain fixed", 20.0 * density, absoluteHeightRatio.height.toDouble(), 1.0)
            assertTrue("wrapped child did not wrap", bounded.top < awaitView(activity, "layout-stretch").top)
            val scroll = awaitView(activity, "native-scroll")
            val image = awaitView(activity, "native-image")
            assertTrue("Intrinsic image did not mount", awaitView(activity, "intrinsic-image") is ImageView)
            awaitText(activity, "intrinsic-image-status", "intrinsic image ready")
            click(activity, "toggle-intrinsic-image")
            awaitText(activity, "intrinsic-image-status", "intrinsic image resized")
            val imageBackground = awaitView(activity, "native-image-background")
            val unsupportedBackground = awaitView(activity, "unsupported-image-background")
            val keyboardAvoiding = awaitView(activity, "native-keyboard-avoiding")
            val svg = awaitView(activity, "native-svg")
            val icon = awaitView(activity, "native-icon")
            val video = awaitView(activity, "native-video")
            val sectionList = awaitView(activity, "native-section-list")
            assertTrue("ScrollView did not render an Android ScrollView", containsType(scroll, ScrollView::class.java))
            val nativeScroller = findType(scroll, ScrollView::class.java)!!
            assertTrue("ScrollView contentContainerStyle did not add top padding", image.top >= nativeScroller.top + (12 * density).toInt())
            assertScrolls(nativeScroller)
            assertTrue("Image did not render as ImageView", image is ImageView)
            assertTrue("Image borderRadius must clip its pixels without overflow:hidden", image.clipToOutline)
            assertEquals("CraftNativeImageBackgroundView", imageBackground.javaClass.simpleName)
            assertTrue("ImageBackground child did not reconcile", awaitView(activity, "native-image-background-label") is TextView)
            assertTrue("ImageBackground image did not decode", (imageBackground as ViewGroup).getChildAt(0) is ImageView)
            val backgroundImage = imageBackground.getChildAt(0) as ImageView
            assertEquals("ImageBackground resizeMode prop did not select cover", ImageView.ScaleType.CENTER_CROP, backgroundImage.scaleType)
            assertTrue("ImageBackground image is empty", backgroundImage.drawable != null)
            assertTrue("ImageBackground lost its cleared tint state", backgroundImage.colorFilter == null)
            awaitText(activity, "image-background-error-status", "background failed")
            assertTrue("ImageBackground accessibility label was lost on failure", unsupportedBackground.contentDescription.toString().contains("Unsupported background"))
            assertTrue("ImageBackground error did not reach accessibility metadata", unsupportedBackground.contentDescription.toString().contains("Unsupported image source"))
            assertEquals("CraftNativeKeyboardAvoidingView", keyboardAvoiding.javaClass.simpleName)
            assertTrue("KeyboardAvoidingView child did not reconcile", awaitView(activity, "native-keyboard-avoiding-input") is EditText)
            assertEquals("CraftNativeSvgView", svg.javaClass.simpleName)
            assertEquals("SVG accessibility metadata did not survive native mounting", "Native vector", svg.contentDescription?.toString())
            assertTrue("SVG fixture did not receive a laid-out native surface", svg.width > 0 && svg.height > 0)
            val svgBitmap = Bitmap.createBitmap(svg.width, svg.height, Bitmap.Config.ARGB_8888)
            try {
                instrumentation.runOnMainSync { svg.draw(Canvas(svgBitmap)) }
                var bluePixels = 0
                var darkPixels = 0
                for (x in 0 until svgBitmap.width) {
                    for (y in 0 until svgBitmap.height) {
                        val pixel = svgBitmap.getPixel(x, y)
                        if (Color.alpha(pixel) > 20 && Color.blue(pixel) > Color.red(pixel) + 20) bluePixels++
                        if (Color.alpha(pixel) > 20 && Color.red(pixel) < 80 && Color.green(pixel) < 100 && Color.blue(pixel) < 160) darkPixels++
                    }
                }
                assertTrue("SVG group did not draw its inherited blue stroke", bluePixels > 5)
                assertTrue("SVG text did not draw its authored dark fill", darkPixels > 5)
            } finally {
                svgBitmap.recycle()
            }
            assertEquals("CraftNativeIconView", icon.javaClass.simpleName)
            assertEquals("Native icon", icon.contentDescription?.toString())
            assertTrue("Icon fixture should expose a visible glyph", (icon as TextView).text.isNotBlank())
            var iconInfo: AccessibilityNodeInfo? = null
            instrumentation.runOnMainSync { iconInfo = icon.createAccessibilityNodeInfo() }
            assertEquals(ImageView::class.java.name, iconInfo?.className?.toString())
            val implicitIconMinimum = icon.minimumWidth
            assertTrue("unsized icon did not receive its implicit box", implicitIconMinimum > 0)
            click(activity, "toggle-icon-size")
            repeat(75) {
                if (icon.minimumWidth == 0) return@repeat
                SystemClock.sleep(100)
            }
            assertEquals("explicit icon size retained the implicit minimum", 0, icon.minimumWidth)
            click(activity, "toggle-icon-size")
            repeat(75) {
                if (icon.minimumWidth == implicitIconMinimum) return@repeat
                SystemClock.sleep(100)
            }
            assertEquals("removing explicit icon size did not restore the implicit minimum", implicitIconMinimum, icon.minimumWidth)
            assertTrue("SectionList did not render an Android ScrollView", containsType(sectionList, ScrollView::class.java))
            assertTrue("SectionList header did not reconcile", awaitView(activity, "native-section-header") is TextView)
            assertTrue("SectionList row did not reconcile", awaitView(activity, "native-section-row") is TextView)
            assertTrue("SectionList overflow content did not reconcile", awaitView(activity, "native-section-footer") is TextView)
            assertScrolls(findType(sectionList, ScrollView::class.java)!!)
            awaitText(activity, "section-scroll-status", "Section scrolls: 1")
            assertEquals("CraftNativeVideoView", video.javaClass.simpleName)
            assertTrue("Image data did not decode", (image as ImageView).drawable != null)
            assertEquals("Native pixel", image.contentDescription.toString())
            awaitText(activity, "image-status", "image loaded")
            awaitText(activity, "image-load-end-status", "image load ended")
            var imageInfo: AccessibilityNodeInfo? = null
            instrumentation.runOnMainSync { imageInfo = image.createAccessibilityNodeInfo() }
            assertEquals(ImageView::class.java.name, imageInfo?.className?.toString())
            instrumentation.runOnMainSync { image.performClick() }
            awaitText(activity, "native-caption", "Image taps: 1")
            val unsupported = awaitView(activity, "unsupported-image") as ImageView
            assertTrue(unsupported.drawable == null)
            assertTrue("image accessibility label was lost on failure", unsupported.contentDescription.toString().contains("Unsupported image"))
            assertTrue(unsupported.contentDescription.toString().contains("Unsupported image source"))
            awaitText(activity, "image-error-status", "image failed")
            click(activity, "toggle-image-source")
            awaitText(activity, "image-recovery-status", "image recovered")
            assertTrue("image source recovery did not decode", unsupported.drawable != null)
            assertEquals("image error metadata was not cleared on recovery", "Unsupported image", unsupported.contentDescription.toString())
            click(activity, "clear-image-source")
            awaitText(activity, "image-error-count", "2")
            click(activity, "toggle-image-tint")
            awaitText(activity, "image-tint-status", "image tint on")
            assertTrue("ImageBackground tint was not restored", backgroundImage.colorFilter != null)
            click(activity, "toggle-invalid-image-tint")
            awaitView(activity, "native-image-background") { container ->
                val child = (container as? ViewGroup)?.getChildAt(0) as? ImageView
                child != null && child.colorFilter == null
            }
            assertTrue("invalid ImageBackground tint should clear its color filter", backgroundImage.colorFilter == null)
            click(activity, "toggle-invalid-image-tint")
            awaitView(activity, "native-image-background") { container ->
                val child = (container as? ViewGroup)?.getChildAt(0) as? ImageView
                child != null && child.colorFilter != null
            }
            assertTrue("valid ImageBackground tint was not restored after invalid input", backgroundImage.colorFilter != null)
            assertEquals("missing image errors should be deduplicated", "2", (awaitView(activity, "image-error-count") as TextView).text.toString())
            assertNoWebView(activity)

            instrumentation.runOnMainSync {
                name.requestFocus()
                (name as EditText).setText("Ada")
            }
            awaitText(activity, "name-focuses", "Focuses: 1")
            awaitText(activity, "greeting", "Hello Ada")
            assertTrue("TextInput lost focus after typing", name.isFocused)
            click(activity, "toggle-name-mode")
            val multilineName = awaitView(activity, "name-input") { it is EditText && !it.isSingleLine } as EditText
            assertSame("multiline mode replaced the retained input", name, multilineName)
            assertFalse("multiline mode was not applied", multilineName.isSingleLine)
            assertTrue("email keyboard lost its multiline flag", multilineName.inputType and InputType.TYPE_TEXT_FLAG_MULTI_LINE != 0)
            assertEquals(InputType.TYPE_CLASS_TEXT, multilineName.inputType and InputType.TYPE_MASK_CLASS)
            assertEquals(InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS, multilineName.inputType and InputType.TYPE_MASK_VARIATION)
            assertEquals("Ada", multilineName.text.toString())
            awaitText(activity, "name-mode", "multiline")
            click(activity, "toggle-name-mode")
            val singleLineName = awaitView(activity, "name-input") { it is EditText && it.isSingleLine } as EditText
            assertSame("single-line mode replaced the retained input", name, singleLineName)
            assertTrue("single-line mode did not restore the input", singleLineName.isSingleLine)
            assertEquals("Ada", singleLineName.text.toString())
            // The field's dashed underline, on what was typed (an empty field has nothing to underline).
            val inputDecorations = (singleLineName.text as? Spanned)?.getSpans(0, singleLineName.text.length, ReplacementSpan::class.java).orEmpty()
            assertTrue("TextInput decoration span was not applied", inputDecorations.isNotEmpty())
            awaitText(activity, "name-mode", "single-line")
            instrumentation.runOnMainSync { singleLineName.onEditorAction(EditorInfo.IME_ACTION_DONE) }
            awaitText(activity, "name-submits", "Submits: 1")
            instrumentation.runOnMainSync {
                notes.requestFocus()
            }
            awaitText(activity, "notes-focus-text", "Notes focus: Draft")
            awaitText(activity, "name-blurs", "Blurs: 1")
            awaitText(activity, "name-end-editings", "End edits: 1")
            instrumentation.runOnMainSync {
                (notes as EditText).setText("Note")
                (notes as EditText).onEditorAction(EditorInfo.IME_ACTION_DONE)
            }
            awaitText(activity, "name-submits", "Submits: 2")
            assertSame("View container was replaced after typing", root, awaitView(activity, "root"))
            assertSame("TextInput was replaced after typing", singleLineName, awaitView(activity, "name-input"))
            assertSame("multiline TextInput was replaced after typing", notes, awaitView(activity, "notes-input"))
            assertTrue("multiline TextInput lost focus after typing", notes.isFocused)
            assertFalse("blurred TextInput regained focus while typing in notes", singleLineName.isFocused)
            instrumentation.runOnMainSync {
                notes.requestFocus()
                notes.clearFocus()
            }
            awaitText(activity, "notes-blurs", "Notes blurs: 1")
            awaitText(activity, "notes-end-editings", "Notes end edits: 1")

            click(activity, "increment")
            click(activity, "increment")
            awaitText(activity, "count", "Count: 2")

            click(activity, "open-details")
            awaitText(activity, "details-title", "Details for Ada")
            awaitText(activity, "details-count", "Count: 2")
            click(activity, "details-increment")
            awaitText(activity, "details-count", "Count: 3")
            val peopleHost = awaitView(activity, "people-list") as SwipeRefreshLayout
            val people = findType(peopleHost, ScrollView::class.java)!!
            assertTrue("ScrollView refresh host did not enable pull-to-refresh", peopleHost.isEnabled)
            pullToRefresh(peopleHost)
            awaitText(activity, "people-count", "People: 40; events: 1")
            val peopleHeader = awaitView(activity, "people-header") as TextView
            assertTrue("ScrollView contentContainerStyle did not add top padding", peopleHeader.top >= people.top + (8 * density).toInt())
            val peopleContent = people.getChildAt(0)
            assertTrue("people ScrollView did not lay out overflowing content", peopleContent != null && peopleContent.height > people.height)
            instrumentation.runOnMainSync {
                people.scrollTo(0, (peopleContent?.height ?: 0) - people.height)
            }
            SystemClock.sleep(150)
            instrumentation.runOnMainSync {
                // Sticky headers stay at the native host's effective viewport
                // edge, including its authored content inset.
                val headerTop = screenTop(peopleHeader)
                val viewportTop = screenTop(people) + peopleContent.paddingTop
                val firstChild = (peopleContent as? ViewGroup)?.getChildAt(0)
                val layout = "scrollY=${people.scrollY} headerTop=${peopleHeader.top} translationY=${peopleHeader.translationY} contentHeight=${peopleContent.height} viewportHeight=${people.height} firstChild=${firstChild?.tag} firstTranslation=${firstChild?.translationY} headerIsDirectChild=${peopleHeader.parent === peopleContent} focus=${activity.currentFocus?.tag} refreshing=${peopleHost.isRefreshing}"
                assertTrue("ScrollView did not retain the requested scroll: $layout", people.scrollY > 0)
                assertTrue(
                    "ScrollView sticky header did not remain pinned: header=$headerTop viewport=$viewportTop $layout",
                    kotlin.math.abs(headerTop - viewportTop) <= 1,
                )
            }
            val peopleLayouts = awaitView(activity, "people-layout-status") as TextView
            val initialRowLayouts = peopleLayouts.text.toString().substringAfterLast(": ").toInt()
            assertTrue("ScrollView rows did not report layout", initialRowLayouts > 0)
            var peopleHeaderInfo: AccessibilityNodeInfo? = null
            instrumentation.runOnMainSync { peopleHeaderInfo = peopleHeader.createAccessibilityNodeInfo() }
            assertTrue("FlatList header did not expose heading semantics", peopleHeaderInfo?.isHeading == true)
            val personZero = awaitView(activity, "person-label-person-0") as TextView
            val personInput = awaitView(activity, "person-input-person-0") as EditText
            instrumentation.runOnMainSync {
                personInput.requestFocus()
                personInput.setText("draft")
            }
            click(activity, "shuffle-people")
            awaitText(activity, "person-label-person-0", "1: Person zero updated")
            assertSame("keyed list update replaced a visible row", personZero, awaitView(activity, "person-label-person-0"))
            assertSame("keyed list update replaced a focused input", personInput, awaitView(activity, "person-input-person-0"))
            assertEquals("draft", personInput.text.toString())
            assertTrue("keyed list update dropped input focus", personInput.isFocused)
            click(activity, "load-more-people")
            awaitText(activity, "people-count", "People: 41; events: 3")
            awaitLayoutIncrease(activity, "people-layout-status", initialRowLayouts)
            click(activity, "clear-people")
            awaitText(activity, "people-empty", "Nobody here")
            awaitText(activity, "people-footer", "End of people")
            awaitText(activity, "people-count", "People: 0; events: 4")
            assertNoWebView(activity)

            instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
            assertSame("Returning rebuilt the home input", name, awaitView(activity, "name-input"))
            assertEquals("Ada", (name as EditText).text.toString())
            awaitText(activity, "count", "Count: 2")
            click(activity, "navigation-check-lifecycle")
            awaitText(activity, "navigation-lifecycle", "Disposed Ada/3")

            click(activity, "open-details")
            awaitView(activity, "details-title")
            awaitText(activity, "details-count", "Count: 2")
            click(activity, "details-back")
            assertSame(name, awaitView(activity, "name-input"))

            click(activity, "open-details")
            awaitView(activity, "details-title")
            click(activity, "open-summary")
            awaitText(activity, "summary-title", "Summary for Ada")
            assertNoWebView(activity)
            instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
            assertSame("Replace kept details on the stack", name, awaitView(activity, "name-input"))
            click(activity, "navigation-check-lifecycle")
            awaitText(activity, "navigation-lifecycle", "Disposed Ada/2")
        }
        finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun nativePullToRefreshSurvivesViewReattachment() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            click(activity, "navigation-open-details")
            val host = awaitView(activity, "people-list") { it.width > 0 && it.height > 0 } as SwipeRefreshLayout
            assertTrue("default refresh travel collapsed", host.progressViewEndOffset > host.progressViewStartOffset)
            assertTrue("native refresh indicator was detached", findType(host, ImageView::class.java) != null)
            instrumentation.runOnMainSync {
                val parent = host.parent as ViewGroup
                val index = parent.indexOfChild(host)
                parent.removeView(host)
                parent.addView(host, index)
            }
            pullToRefresh(host)
            awaitText(activity, "people-count", "People: 40; events: 1")
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun linkedPressHandlersOwnNavigationAcrossNativeClicksTouchesAndMutations() {
        for (type in listOf("Link", "Pressable", "TouchableOpacity", "TouchableHighlight")) {
            for (targetKey in listOf("href", "to")) {
                val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
                lateinit var activity: MainActivity
                lateinit var screen: Any
                lateinit var isolate: androidx.javascriptengine.JavaScriptIsolate
                lateinit var control: View
                var revision = 0
                fun screens(): List<*> = MainActivity::class.java.getDeclaredField("screens")
                    .apply { isAccessible = true }.get(activity) as List<*>
                fun evaluate(source: String): String = isolate.evaluateJavaScriptAsync(source)
                    .get(5, java.util.concurrent.TimeUnit.SECONDS)
                fun patch(body: String) {
                    revision++
                    MainActivity::class.java.getDeclaredMethod("applyMutation", screen.javaClass, JSONObject::class.java)
                        .apply { isAccessible = true }.invoke(activity, screen, JSONObject("""{
                          "version":1,"batchId":"linked-$revision","baseRevision":${revision - 1},"revision":$revision,
                          "operations":[{"op":"updateNode","id":"linked","patch":$body}]
                        }"""))
                    assertSame("Mutation replaced the linked control", control, find(activity.window.decorView, "linked-action"))
                }
                fun tap() {
                    val now = SystemClock.uptimeMillis()
                    for (action in listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP)) {
                        val event = MotionEvent.obtain(now, now + if (action == MotionEvent.ACTION_UP) 50 else 0,
                            action, control.width / 2f, control.height / 2f, 0)
                        try { control.dispatchTouchEvent(event) } finally { event.recycle() }
                    }
                }
                fun expectPresses(expected: String) {
                    val deadline = SystemClock.uptimeMillis() + 3000
                    var actual = evaluate("__linkedPresses.join(',')")
                    while (actual != expected && SystemClock.uptimeMillis() < deadline) {
                        SystemClock.sleep(20)
                        actual = evaluate("__linkedPresses.join(',')")
                    }
                    assertEquals("$type/$targetKey lost or duplicated a handler", expected, actual)
                    scenario.onActivity { assertSame("Handler must own navigation", screen, screens().last()) }
                }
                try {
                    scenario.onActivity { activity = it }
                    awaitView(activity, "navigation-home-state")
                    scenario.onActivity {
                        screen = requireNotNull(screens().last())
                        isolate = screen.javaClass.getDeclaredField("isolate").apply { isAccessible = true }.get(screen) as androidx.javascriptengine.JavaScriptIsolate
                    }
                    // Observe the real native bridge transport. Keep lifecycle
                    // messages flowing, but do not let fixture handlers rerender.
                    evaluate("""(function() {
                      globalThis.__linkedPresses = [];
                      const port = globalThis.__craftPort;
                      const previous = port ? port.onmessage : globalThis.__stxNativeCallback;
                      function receive(value) {
                        const message = JSON.parse(value);
                        if (message.type === 'EVENT') __linkedPresses.push(message.payload.handlerName);
                        else if (previous) previous(port ? {data:value} : value);
                      }
                      if (port) port.onmessage = function(event) { receive(event.data); };
                      else globalThis.__stxNativeCallback = receive;
                    })(); 'ready'""")
                    scenario.onActivity {
                        val document = JSONObject("""{"id":"linked","type":"$type",
                          "props":{"testID":"linked-action","title":"Document","$targetKey":"/linked-details"},
                          "style":{"width":200,"height":60},"events":{"onPress":"first"}}
                        """)
                        MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, JSONObject::class.java)
                            .apply { isAccessible = true }.invoke(activity, screen, document)
                    }
                    control = awaitView(activity, "linked-action") { it.width > 0 && it.height > 0 }
                    scenario.onActivity { control.performClick() }
                    expectPresses("first")
                    scenario.onActivity { tap() }
                    expectPresses("first,first")
                    scenario.onActivity { patch("""{"events":{"onPress":null,"onClick":"second"}}"""); control.performClick() }
                    expectPresses("first,first,second")
                    scenario.onActivity { patch("""{"props":{"$targetKey":null}}"""); tap() }
                    expectPresses("first,first,second,second")
                    scenario.onActivity { patch("""{"props":{"$targetKey":"/linked-details","disabled":true}}"""); tap(); control.performClick() }
                    instrumentation.waitForIdleSync()
                    expectPresses("first,first,second,second")
                    scenario.onActivity {
                        patch("""{"props":{"disabled":false},"events":{"onClick":null}}""")
                        control.performClick()
                    }
                    awaitText(activity, "details-title", "Details for ")
                } finally { scenario.close() }
            }
        }
    }

    /**
     * A finger held on a control that also has a press handler is a long
     * press, and not a press (#529).
     *
     * A pressable with `onPress` owns its touch through a listener that
     * answers every event itself. The platform times a long click in
     * `View.onTouchEvent`, which a consuming listener keeps from running, so
     * `onLongPress` was never sent for a finger, and lifting it sent the
     * press: holding a conversation row opened it instead of selecting it.
     * `performLongClick()` reaches the handler without a touch, which is why
     * nothing here had seen it.
     */
    @Test
    fun aHeldPressableSendsItsLongPressAndNoPress() {
        val timeout = android.view.ViewConfiguration.getLongPressTimeout().toLong()
        for (type in listOf("Pressable", "TouchableOpacity", "TouchableHighlight")) {
            val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
            lateinit var activity: MainActivity
            lateinit var screen: Any
            lateinit var isolate: androidx.javascriptengine.JavaScriptIsolate
            lateinit var control: View
            fun evaluate(source: String): String = isolate.evaluateJavaScriptAsync(source)
                .get(5, java.util.concurrent.TimeUnit.SECONDS)
            // Straight onto the main thread: scenario.onActivity waits for
            // it to go idle first, and with a highlight animating on a slow
            // emulator that wait alone outlasted the long-press timeout, so
            // a 40 ms tap arrived as a hold.
            fun touch(action: Int, x: Float, y: Float, began: Long? = null): Long {
                var deliveredAt = 0L
                instrumentation.runOnMainSync {
                    deliveredAt = SystemClock.uptimeMillis()
                    val event = MotionEvent.obtain(began ?: deliveredAt, deliveredAt, action, x, y, 0)
                    try { control.dispatchTouchEvent(event) } finally { event.recycle() }
                }
                return deliveredAt
            }
            /** A finger down in the middle, kept there for `held` ms, then lifted. */
            fun press(held: Long, drift: Float = 0f, deliverMove: Boolean = true) {
                val x = control.width / 2f
                val y = control.height / 2f
                val requestedDown = SystemClock.uptimeMillis()
                val down = touch(MotionEvent.ACTION_DOWN, x, y)
                if (drift != 0f && deliverMove) touch(MotionEvent.ACTION_MOVE, x + drift, y, down)
                SystemClock.sleep(held)
                val requestedUp = SystemClock.uptimeMillis()
                val up = touch(MotionEvent.ACTION_UP, x + drift, y, down)
                val deliveredHold = up - down
                if (held < timeout) {
                    assertTrue(
                        "$type: requested ${held} ms, delivered ${deliveredHold} ms (timeout ${timeout} ms; " +
                            "DOWN queued ${down - requestedDown} ms, UP queued ${up - requestedUp} ms)",
                        deliveredHold < timeout,
                    )
                }
            }
            fun expectEvents(expected: String, message: String) {
                val deadline = SystemClock.uptimeMillis() + 3000
                var actual = evaluate("__heldEvents.join(',')")
                while (actual != expected && SystemClock.uptimeMillis() < deadline) {
                    SystemClock.sleep(20)
                    actual = evaluate("__heldEvents.join(',')")
                }
                // Nothing late: a press sent after the hold would arrive now.
                SystemClock.sleep(150)
                assertEquals("$type: $message", expected, evaluate("__heldEvents.join(',')"))
            }
            fun render(events: String) {
                scenario.onActivity {
                    val document = JSONObject("""{"id":"held","type":"$type","props":{"testID":"held-action"},
                      "style":{"width":200,"height":60},"events":$events}""")
                    MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, JSONObject::class.java)
                        .apply { isAccessible = true }.invoke(activity, screen, document)
                }
                control = awaitView(activity, "held-action") { it.width > 0 && it.height > 0 }
            }
            try {
                scenario.onActivity { activity = it }
                awaitView(activity, "navigation-home-state")
                scenario.onActivity {
                    screen = requireNotNull((MainActivity::class.java.getDeclaredField("screens")
                        .apply { isAccessible = true }.get(activity) as List<*>).last())
                    isolate = screen.javaClass.getDeclaredField("isolate").apply { isAccessible = true }.get(screen) as androidx.javascriptengine.JavaScriptIsolate
                }
                evaluate("""(function() {
                  globalThis.__heldEvents = [];
                  const port = globalThis.__craftPort;
                  const previous = port ? port.onmessage : globalThis.__stxNativeCallback;
                  function receive(value) {
                    const message = JSON.parse(value);
                    if (message.type === 'EVENT') __heldEvents.push(message.payload.handlerName);
                    else if (previous) previous(port ? {data:value} : value);
                  }
                  if (port) port.onmessage = function(event) { receive(event.data); };
                  else globalThis.__stxNativeCallback = receive;
                })(); 'ready'""")

                // Both handlers: the case that never sent the long press.
                render("""{"onPress":"pressed","onLongPress":"held"}""")
                press(held = timeout + 300)
                expectEvents("held", "a held finger is a long press, and lifting it is not a press")
                // A tap is still a press.
                press(held = 40)
                expectEvents("held,pressed", "a tap is a press")
                // A finger that slid off before the hold was up is not holding,
                // and lifted off the control it is not a press either.
                press(held = timeout + 300, drift = 400f)
                expectEvents("held,pressed", "a finger that moved away neither held nor pressed")
                // The first point outside the control can be the release itself.
                press(held = 40, drift = control.width.toFloat(), deliverMove = false)
                expectEvents("held,pressed", "a release outside the control without an intermediate move is not a press")
                // Lifted just before the time: a press, and no long press after.
                press(held = timeout / 3)
                SystemClock.sleep(timeout)
                expectEvents("held,pressed,pressed", "a hold given up early is a press, with nothing sent later")

                // A long press with nothing to take it is still a press on lift.
                render("""{"onPress":"pressed"}""")
                press(held = timeout + 300)
                expectEvents("held,pressed,pressed,pressed", "with no long-press handler a slow press is a press")

                // The long press alone was always timed by the platform.
                render("""{"onLongPress":"held"}""")
                press(held = timeout + 300)
                expectEvents("held,pressed,pressed,pressed,held", "a long press alone")
            } finally { scenario.close() }
        }
    }

    /**
     * Nothing could tell a DatePicker the app's language, so it wrote its
     * dates in the device's: "Mon, Mar 16" on a German account's screen.
     * `locale` is a BCP 47 tag. The widget takes its language when it is
     * made (the grid from its context, the header from the default locale
     * until a configuration change), so the test reads what is written, and
     * checks that the device's own configuration arriving later does not put
     * the header back.
     */
    @Test
    fun aDatePickerWritesItsDatesInTheLocaleItIsGiven() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        lateinit var activity: MainActivity
        lateinit var screen: Any
        fun render(props: String) {
            scenario.onActivity {
                val document = JSONObject("""{"id":"root","type":"View","style":{"width":360,"height":1200},"children":[
                    {"id":"day","type":"DatePicker","props":{"testID":"day","value":"2026-03-16"$props}},
                    {"id":"device","type":"DatePicker","props":{"testID":"device","value":"2026-03-16"}}]}""")
                MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, JSONObject::class.java)
                    .apply { isAccessible = true }.invoke(activity, screen, document)
            }
            InstrumentationRegistry.getInstrumentation().waitForIdleSync()
        }
        fun texts(view: View): List<String> = when (view) {
            is TextView -> listOf(view.text.toString())
            is ViewGroup -> (0 until view.childCount).flatMap { texts(view.getChildAt(it)) }
            else -> emptyList()
        }
        fun written(id: String): String {
            val root = awaitView(activity, id)
            var out = ""
            scenario.onActivity { out = texts(root).joinToString(" | ") }
            return out
        }
        fun picker(id: String): DatePicker = requireNotNull(findType(awaitView(activity, id), DatePicker::class.java)) { "$id has no DatePicker" }
        try {
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            scenario.onActivity {
                screen = requireNotNull((MainActivity::class.java.getDeclaredField("screens")
                    .apply { isAccessible = true }.get(activity) as List<*>).last())
            }
            render(""","locale":"de-DE"""")
            val device = written("device")
            assertTrue("the emulator writes English dates: $device", device.contains("Mar"))
            val german = written("day")
            assertTrue("a German picker names March in German: $german", german.contains("M\u00e4r"))
            assertFalse("and not in the device's language: $german", german.contains("Mar "))
            assertEquals(java.util.Calendar.MONDAY, picker("day").firstDayOfWeek)
            assertEquals("the day shown is the same day", listOf(2026, 2, 16), picker("day").let { listOf(it.year, it.month, it.dayOfMonth) })

            // The device's configuration arriving again (a turn of the
            // screen, dark mode) must not put the header back.
            val germanPicker = picker("day")
            scenario.onActivity { germanPicker.dispatchConfigurationChanged(activity.resources.configuration) }
            assertTrue(written("day").contains("M\u00e4r"))

            // Another language is another widget, showing the same day.
            render(""","locale":"fr-FR"""")
            val french = written("day")
            assertTrue("a French picker names March in French: $french", french.contains("mars"))
            assertEquals(listOf(2026, 2, 16), picker("day").let { listOf(it.year, it.month, it.dayOfMonth) })

            // Taken away, or not a tag: the device's again.
            for (absent in listOf("", ""","locale":"  """", ""","locale":7""")) {
                render(""","locale":"de-DE"""")
                render(absent)
                assertEquals("after $absent", device, written("day"))
            }
        } finally {
            scenario.close()
        }
    }

    /**
     * A view that can be pressed shows the touch (#538).
     *
     * A press handler alone used to get a click listener and nothing else: a
     * tappable row was silent under the finger. It now carries the
     * platform's pressed highlight, drawn by the view's own pressed state,
     * so a real touch lights it and lifting clears it. The three touchables
     * keep what they do (they dim, or show an underlay) and get none.
     */
    @Test
    fun aViewThatCanBePressedShowsThePlatformsHighlightUnderTheFinger() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        lateinit var activity: MainActivity
        lateinit var screen: Any
        fun render(rows: String) {
            scenario.onActivity {
                val document = JSONObject("""{"id":"root","type":"View","style":{"width":300,"height":500},"children":[$rows]}""")
                MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, JSONObject::class.java)
                    .apply { isAccessible = true }.invoke(activity, screen, document)
            }
        }
        fun row(id: String, type: String = "View", props: String = "", events: String = """{"onPress":"pressed"}""", style: String = """{"height":60}""") =
            """{"id":"$id","type":"$type","props":{"testID":"$id"$props},"style":$style,"events":$events}"""
        fun touch(view: View, action: Int, began: Long) {
            scenario.onActivity {
                val event = MotionEvent.obtain(began, SystemClock.uptimeMillis(), action, view.width / 2f, view.height / 2f, 0)
                try { view.dispatchTouchEvent(event) } finally { event.recycle() }
            }
        }
        fun awaitPressed(view: View, expected: Boolean): Boolean {
            val deadline = SystemClock.uptimeMillis() + 2000
            var pressed = !expected
            while (pressed != expected && SystemClock.uptimeMillis() < deadline) {
                scenario.onActivity { pressed = view.isPressed }
                if (pressed != expected) SystemClock.sleep(20)
            }
            return pressed
        }
        try {
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            scenario.onActivity {
                screen = requireNotNull((MainActivity::class.java.getDeclaredField("screens")
                    .apply { isAccessible = true }.get(activity) as List<*>).last())
            }
            render(listOf(
                row("row", style = """{"height":60,"borderRadius":12}"""),
                row("quiet", props = ""","pressFeedback":false"""),
                row("lowercased", props = ""","pressfeedback":"none""""),
                row("plain", events = "{}"),
                row("pressable", type = "Pressable"),
                row("dim", type = "Pressable", props = ""","activeOpacity":0.6"""),
                row("opacity", type = "TouchableOpacity"),
                row("label", type = "Text"),
            ).joinToString(","))
            val row = awaitView(activity, "row") { it.width > 0 && it.height > 0 }
            scenario.onActivity {
                val highlight = row.foreground
                assertTrue("a press handler alone carries the pressed highlight, found $highlight", highlight is CraftNativePressHighlight)
                highlight as CraftNativePressHighlight
                assertEquals("in the view's own corners", 12 * activity.resources.displayMetrics.density, highlight.radius, 1f)
                assertEquals("faint enough to read the row through", 31, Color.alpha(highlight.color))
                assertNull("opted out", find(activity.window.decorView, "quiet")!!.foreground)
                assertNull("opted out, as STX's parser spells it", find(activity.window.decorView, "lowercased")!!.foreground)
                assertNull("nothing to press, nothing to show", find(activity.window.decorView, "plain")!!.foreground)
                // As in React Native, a Pressable does not dim unless asked to.
                assertTrue("a Pressable shows the highlight", find(activity.window.decorView, "pressable")!!.foreground is CraftNativePressHighlight)
                assertNull("a Pressable given an activeOpacity dims instead", find(activity.window.decorView, "dim")!!.foreground)
                assertNull("a TouchableOpacity dims instead", find(activity.window.decorView, "opacity")!!.foreground)
                assertTrue("a pressable Text is highlighted too", find(activity.window.decorView, "label")!!.foreground is CraftNativePressHighlight)
            }

            // A real touch: the platform presses the view, which is what
            // draws the highlight, and lifting releases it.
            val began = SystemClock.uptimeMillis()
            touch(row, MotionEvent.ACTION_DOWN, began)
            assertTrue("the view is pressed while the finger is on it", awaitPressed(row, true))
            scenario.onActivity {
                assertTrue("and its highlight is in the pressed state",
                    row.foreground.state.contains(android.R.attr.state_pressed))
            }
            touch(row, MotionEvent.ACTION_UP, began)
            assertFalse("lifting releases it", awaitPressed(row, false))

            // The same render again keeps the drawable it has: a ripple under
            // a finger must not be restarted by an update.
            val before = row.foreground
            render(listOf(row("row", style = """{"height":60,"borderRadius":12}""")).joinToString(","))
            scenario.onActivity { assertSame(before, row.foreground) }
            // Its handler goes, and the highlight with it.
            render(listOf(row("row", events = "{}", style = """{"height":60,"borderRadius":12}""")).joinToString(","))
            scenario.onActivity { assertNull(find(activity.window.decorView, "row")!!.foreground) }
        } finally { scenario.close() }
    }

    /**
     * What is broadcast while a new screen is still being set up reaches it,
     * in order, on both bridges.
     *
     * A screen registers with the hub when it is opened, and its prelude is
     * built and run later, from a listener on the main thread. A store
     * update broadcast in between used to be sent to an isolate that had
     * nothing to hear it with. Opening the screen and broadcasting in one
     * main-thread turn is that window exactly: the listener cannot run
     * until the turn ends. The keys exist nowhere but in these messages, so
     * a value the screen reads can only have come from them.
     */
    @Test
    fun aBroadcastBeforeANewScreensPreludeRunsReachesIt() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        try {
            lateinit var activity: MainActivity
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            fun member(name: String) = MainActivity::class.java.getDeclaredField(name).apply { isAccessible = true }
            val engine = member("sandbox").get(activity) as androidx.javascriptengine.JavaScriptSandbox
            val bridges = buildList {
                if (engine.isFeatureSupported(androidx.javascriptengine.JavaScriptSandbox.JS_FEATURE_MESSAGE_PORTS)) add(true)
                if (engine.isFeatureSupported(androidx.javascriptengine.JavaScriptSandbox.JS_FEATURE_CONSOLE_MESSAGING)) add(false)
            }
            assertTrue("The sandbox offers neither bridge", bridges.isNotEmpty())
            val open = MainActivity::class.java.declaredMethods.single { it.name == "openScreen" }.apply { isAccessible = true }
            fun update(key: String, value: String) = CraftNativeHub.broadcast("SYNC_UPDATE",
                JSONObject().put("store", "storage").put("key", key).put("value", JSONObject.quote(value)))
            val failures = mutableListOf<String>()
            for (ports in bridges) {
                val bridge = if (ports) "message ports" else "console callback"
                val replaced = "window-replaced-${java.util.UUID.randomUUID()}"
                val once = "window-once-${java.util.UUID.randomUUID()}"
                lateinit var isolate: androidx.javascriptengine.JavaScriptIsolate
                scenario.onActivity {
                    member("useMessagePorts").setBoolean(activity, ports)
                    val screen = requireNotNull(open.invoke(activity, "summary", JSONObject().put("name", bridge).put("count", 1), JSONObject(), false, true))
                    isolate = screen.javaClass.getDeclaredField("isolate").apply { isAccessible = true }.get(screen) as androidx.javascriptengine.JavaScriptIsolate
                    update(replaced, "first")
                    update(once, "kept")
                    update(replaced, "second")
                }
                fun read(): String = isolate.evaluateJavaScriptAsync(
                    "globalThis.craft && craft.storage && craft.storage.getSync ? JSON.stringify([craft.storage.getSync(${JSONObject.quote(replaced)}), craft.storage.getSync(${JSONObject.quote(once)})]) : 'no bridge yet'"
                ).get(5, java.util.concurrent.TimeUnit.SECONDS)
                fun expectRead(expected: String, what: String) {
                    val deadline = SystemClock.uptimeMillis() + 10_000
                    var actual = read()
                    while (actual != expected && SystemClock.uptimeMillis() < deadline) {
                        SystemClock.sleep(50)
                        actual = read()
                    }
                    // Both bridges are tried before either is reported.
                    if (actual != expected) failures.add("$bridge: $what; it read $actual, not $expected")
                }
                expectRead("""["second","kept"]""", "a new screen did not hear, in order, what was broadcast before its prelude ran")
                // And it goes on hearing once it is set up.
                scenario.onActivity { update(replaced, "live") }
                expectRead("""["live","kept"]""", "a screen did not hear a broadcast made after it was set up")
            }
            assertEquals(emptyList<String>(), failures)
        } finally { scenario.close() }
    }

    @Test
    fun nativeLinkOpensRoute() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            click(activity, "navigation-increment")
            awaitText(activity, "navigation-home-state", "Home state: Ada/1")
            val link = awaitView(activity, "native-route-link")
            instrumentation.runOnMainSync { link.performClick() }
            awaitText(activity, "details-title", "Details for ")
            click(activity, "details-back")
            awaitView(activity, "native-route-link")
        } finally {
            instrumentation.runOnMainSync { activity.finish() }
        }
    }

    @Test
    fun nativeDatePickerKeepsFollowingControlsMounted() {
        val activity = instrumentation.startActivitySync(
            Intent(instrumentation.targetContext, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        ) as MainActivity
        try {
            val picker = awaitView(activity, "native-date-picker")
            assertTrue("native date picker was not mounted", findType(picker, DatePicker::class.java) != null)
            assertTrue("date picker removed its following input", awaitView(activity, "name-input") is EditText)
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
        }
    }

    @Test
    fun nativePickerCanBeDisposedWithoutAdapterViewClickCrash() {
        val activity = instrumentation.startActivitySync(
            Intent(instrumentation.targetContext, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        ) as MainActivity
        try {
            assertTrue("native picker was not mounted", awaitView(activity, "native-picker") is Spinner)
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun floatingCompanionMenuDismissesWithoutNavigationAndOpensOnlyItsChoice() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        ) as MainActivity
        fun menuChoice(label: String): AccessibilityNodeInfo {
            val deadline = SystemClock.uptimeMillis() + 5000
            while (SystemClock.uptimeMillis() < deadline) {
                instrumentation.uiAutomation.rootInActiveWindow?.findAccessibilityNodeInfosByText(label)?.firstOrNull()?.let { return it }
                SystemClock.sleep(50)
            }
            throw AssertionError("Popup choice missing: $label")
        }
        try {
            click(activity, "navigation-open-details")
            val details = awaitText(activity, "details-title", "Details for Ada")
            click(activity, "details-add-menu")
            val add = awaitView(activity, "Add")
            instrumentation.runOnMainSync { add.performClick() }
            menuChoice("Habit")
            menuChoice("Nutrition")
            menuChoice("Workout")
            assertSame(details, awaitText(activity, "details-title", "Details for Ada"))
            instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
            instrumentation.waitForIdleSync()
            assertSame(details, awaitText(activity, "details-title", "Details for Ada"))
            instrumentation.runOnMainSync { add.performClick() }
            var choice = menuChoice("Nutrition")
            while (!choice.isClickable && choice.parent != null) choice = choice.parent
            assertTrue("Nutrition menu row did not accept the tap", choice.performAction(AccessibilityNodeInfo.ACTION_CLICK))
            awaitView(activity, "capabilities-title")
            instrumentation.runOnMainSync { activity.onBackPressedDispatcher.onBackPressed() }
            assertSame(details, awaitText(activity, "details-title", "Details for Ada"))
        } finally {
            activity.finishAndRemoveTask()
        }
    }

    @Test
    fun pushedScreenTabAccessoryOpensNativeRouteAndClearsOnBack() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        ) as MainActivity
        try {
            click(activity, "navigation-open-details")
            val details = awaitText(activity, "details-title", "Details for Ada")
            val accessory = awaitView(activity, "Open capabilities")
            instrumentation.runOnMainSync { accessory.performClick() }
            awaitView(activity, "capabilities-title")
            // The shell retains its accessory view and hides it with GONE.
            awaitView(activity, "Open capabilities") { !it.isShown }
            instrumentation.runOnMainSync { activity.onBackPressedDispatcher.onBackPressed() }
            assertFalse("system Back finished the native activity", activity.isFinishing)
            assertSame("system Back replaced the retained screen", details, awaitText(activity, "details-title", "Details for Ada"))
            awaitView(activity, "Open capabilities")
            click(activity, "details-back")
            awaitView(activity, "home-title")
            awaitView(activity, "Open capabilities") { !it.isShown }
        } finally {
            activity.finishAndRemoveTask()
        }
    }

    @Test
    fun systemBackDismissesPushedDetailsModalBeforeRoutePop() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        ) as MainActivity
        try {
            click(activity, "navigation-open-details")
            val details = awaitText(activity, "details-title", "Details for Ada")
            click(activity, "toggle-details-modal")
            awaitView(activity, "details-modal") { it.isShown }

            instrumentation.runOnMainSync { activity.onBackPressedDispatcher.onBackPressed() }
            awaitText(activity, "details-modal-request-status", "details modal requested back")
            assertFalse("system Back finished the native activity", activity.isFinishing)
            assertSame("system Back popped the route instead of dismissing its modal", details, awaitText(activity, "details-title", "Details for Ada"))
        } finally {
            activity.finishAndRemoveTask()
        }
    }

    /**
     * HQ Habits' swipe-to-remove (`swipeReveal`), on the row views themselves:
     * the content follows the drag, settles open with one report, the open
     * tray takes its tap through the row although it lies past the content's
     * bounds, a tap on the content closes it, and `swipeOpen` from the page
     * animates without a report. (Rendered into the fixture's live page, the
     * fixture navigated away under the test.)
     */
    @Test
    fun interactiveRowSwipeFollowsTheDragAndTheOpenTrayTakesItsTap() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        try {
            lateinit var activity: MainActivity
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            val density = activity.resources.displayMetrics.density
            val width = (300 * density).toInt()
            val height = (64 * density).toInt()
            val tray = (88 * density).toInt()
            lateinit var row: CraftNativeFlexLayout
            lateinit var content: CraftNativeFlexLayout
            lateinit var remove: View
            val settles = mutableListOf<Boolean>()
            var removed = 0
            instrumentation.runOnMainSync {
                row = CraftNativeFlexLayout(activity)
                content = CraftNativeFlexLayout(activity)
                remove = View(activity).apply { setOnClickListener { removed++ } }
                content.addView(remove)
                row.addView(content)
                val host = android.widget.FrameLayout(activity)
                host.addView(row, android.widget.FrameLayout.LayoutParams(width, height))
                (activity.window.decorView as ViewGroup).addView(host, ViewGroup.LayoutParams(width, height * 3))
                content.configureReveal(88f, false) { settles += it }
            }
            instrumentation.waitForIdleSync()
            // The tray rides just past the content's trailing edge, as stx lays it out.
            fun place() {
                row.layout(0, height, width, height * 2)
                content.layout(0, 0, width, height)
                remove.layout(width, 0, width + tray, height)
            }
            fun touch(target: View, x: Float, y: Float) {
                val down = android.os.SystemClock.uptimeMillis()
                listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP).forEach { action ->
                    val event = MotionEvent.obtain(down, down + 10, action, x, y, 0)
                    target.dispatchTouchEvent(event)
                    event.recycle()
                }
            }
            instrumentation.runOnMainSync {
                place()
                assertEquals(0f, content.translationX, 0.5f)
                content.trackReveal(MotionEvent.ACTION_DOWN, 0f)
                content.trackReveal(MotionEvent.ACTION_MOVE, -40 * density)
                assertEquals("the content follows the drag", -40 * density, content.translationX, 1f)
                content.trackReveal(MotionEvent.ACTION_MOVE, 30 * density)
                assertEquals("nothing past closed", 0f, content.translationX, 0.5f)
                content.trackReveal(MotionEvent.ACTION_MOVE, -200 * density)
                assertTrue("resistance past the actions", content.translationX < -88 * density && content.translationX > -140 * density)
                content.trackReveal(MotionEvent.ACTION_MOVE, -60 * density)
                content.trackReveal(MotionEvent.ACTION_UP, -60 * density, -50f)
            }
            fun settled(open: Boolean) {
                val target = if (open) -88 * density else 0f
                val deadline = android.os.SystemClock.uptimeMillis() + 3000
                while (android.os.SystemClock.uptimeMillis() < deadline) {
                    var done = false
                    instrumentation.runOnMainSync { done = content.revealOpen == open && kotlin.math.abs(content.translationX - target) < 1f }
                    if (done) return
                    android.os.SystemClock.sleep(20)
                }
                throw AssertionError("the row did not settle ${if (open) "open" else "closed"}: translationX=${content.translationX} revealOpen=${content.revealOpen}")
            }
            settled(true)
            assertEquals("one report for the user's open", listOf(true), settles)

            // The tray, in the row's coordinates: past the content, slid in by
            // the reveal. A view runs its click after the touch, from the looper.
            instrumentation.runOnMainSync { touch(row, width - tray / 2f, height / 2f) }
            instrumentation.waitForIdleSync()
            assertEquals("the open tray takes its tap through the row", 1, removed)
            // A tap on the content closes the row instead of reaching it.
            instrumentation.runOnMainSync { touch(row, 40 * density, height / 2f) }
            settled(false)
            assertEquals(listOf(true, false), settles)
            assertEquals("the content tap did not reach the tray", 1, removed)

            // The page's own change animates and is not reported.
            instrumentation.runOnMainSync { content.configureReveal(88f, true) { settles += it } }
            settled(true)
            instrumentation.runOnMainSync { content.configureReveal(88f, false) { settles += it } }
            settled(false)
            assertEquals(listOf(true, false), settles)

            // Turned off, the row goes back to where its style put it.
            instrumentation.runOnMainSync {
                content.configureReveal(88f, true) { settles += it }
                content.configureReveal(null, false, null)
                assertEquals(0f, content.translationX, 0.5f)
                assertFalse(content.revealOpen)
            }
        } finally {
            scenario.close()
        }
    }

    @Test
    fun backAndDismissalUseTheRenderedOverlayOrder() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        try {
            lateinit var activity: MainActivity
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            val screen = requireNotNull(MainActivity::class.java.getDeclaredField("visibleScreen").apply { isAccessible = true }.get(activity))
            val isolate = screen.javaClass.getDeclaredField("isolate").apply { isAccessible = true }.get(screen) as androidx.javascriptengine.JavaScriptIsolate
            fun evaluate(javascript: String) = isolate.evaluateJavaScriptAsync(javascript).get(5, java.util.concurrent.TimeUnit.SECONDS)
            evaluate("globalThis.modalEvents = []; globalThis.__stxNativeCallback = json => { const m = JSON.parse(json); if (m.type === 'EVENT' && /^(request|dismiss|complete)-(front|back)$/.test(m.payload.handlerName)) modalEvents.push(m.payload.handlerName); }; 'ready'")
            val render = MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, JSONObject::class.java).apply { isAccessible = true }
            fun draw(front: Boolean, passThrough: Boolean = false) {
                scenario.onActivity {
                    val document = JSONObject("""{"id":"root","type":"View","style":{"flex":1},"children":[
                        {"id":"front","type":"Modal","props":{"testID":"front-modal","visible":$front,"animationType":"slide"},"events":{"onRequestClose":"request-front","onDismiss":"dismiss-front","onDismissComplete":"complete-front"}},
                        {"id":"back","type":"Modal","props":{"testID":"back-modal","visible":true,"animationType":"none"},"events":{"onRequestClose":"request-back"}},
                        {"id":"pass","type":"Modal","props":{"testID":"pass-modal","nonModal":true,"visible":$passThrough,"animationType":"none"},"style":{"position":"absolute","height":60,"width":60}}
                    ]}""")
                    render.invoke(activity, screen, document)
                }
            }
            fun awaitEvents(expected: String) {
                val deadline = SystemClock.uptimeMillis() + 5_000
                var events = evaluate("modalEvents.join('|')")
                while (events != expected && SystemClock.uptimeMillis() < deadline) {
                    SystemClock.sleep(30)
                    events = evaluate("modalEvents.join('|')")
                }
                assertEquals(expected, events)
            }
            draw(false)
            val back = awaitView(activity, "back-modal")
            draw(true)
            val front = awaitView(activity, "front-modal")
            scenario.onActivity {
                val viewport = front.parent as ViewGroup
                assertTrue(viewport.indexOfChild(front) > viewport.indexOfChild(back))
                assertTrue(front.z > back.z)
                assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS, back.importantForAccessibility)
                activity.onBackPressedDispatcher.onBackPressed()
                activity.onBackPressedDispatcher.onBackPressed()
            }
            awaitEvents("request-front")
            draw(false)
            awaitEvents("request-front|dismiss-front|complete-front")
            scenario.onActivity {
                assertEquals(View.GONE, front.visibility)
                assertTrue(back.importantForAccessibility != View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS)
            }
            draw(false, passThrough = true)
            awaitView(activity, "pass-modal")
            scenario.onActivity { activity.onBackPressedDispatcher.onBackPressed() }
            awaitEvents("request-front|dismiss-front|complete-front|request-back")
        } finally { scenario.close() }
    }

    /**
     * #576: Back, touch and accessibility agree on the top layer for a modal
     * nested inside another, through repeated openings; the keyboard takes
     * Back first; and a blocking modal with no close handler owns Back.
     */
    @Test
    fun backTouchAndAccessibilityAgreeOnTheTopLayerOfNestedModals() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        try {
            lateinit var activity: MainActivity
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            val screen = requireNotNull(MainActivity::class.java.getDeclaredField("visibleScreen").apply { isAccessible = true }.get(activity))
            val isolate = screen.javaClass.getDeclaredField("isolate").apply { isAccessible = true }.get(screen) as androidx.javascriptengine.JavaScriptIsolate
            fun evaluate(javascript: String) = isolate.evaluateJavaScriptAsync(javascript).get(5, java.util.concurrent.TimeUnit.SECONDS)
            evaluate("globalThis.layerEvents = []; globalThis.__stxNativeCallback = json => { const m = JSON.parse(json); if (m.type === 'EVENT' && /^(request|pressed)-/.test(m.payload.handlerName)) layerEvents.push(m.payload.handlerName); }; 'ready'")
            val render = MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, JSONObject::class.java).apply { isAccessible = true }
            // The outer sheet holds a button and, declared inside it, a
            // smaller modal over that button. `blocker` has no close handler.
            fun draw(inner: Boolean, blocker: Boolean = false) {
                scenario.onActivity {
                    val document = JSONObject("""{"id":"root","type":"View","style":{"flex":1},"children":[
                        {"id":"outer","type":"Modal","props":{"testID":"outer-modal","visible":true,"animationType":"none"},"events":{"onRequestClose":"request-outer"},"children":[
                            {"id":"under","type":"Pressable","props":{"testID":"under-button"},"style":{"width":240,"height":240},"events":{"onPress":"pressed-under"}},
                            {"id":"field","type":"TextInput","props":{"testID":"outer-field"},"style":{"width":240,"height":48}},
                            {"id":"inner","type":"Modal","props":{"testID":"inner-modal","visible":$inner,"animationType":"none"},"events":{"onRequestClose":"request-inner"},"children":[
                                {"id":"inner-body","type":"View","style":{"flex":1}}
                            ]}
                        ]},
                        {"id":"blocker","type":"Modal","props":{"testID":"blocker-modal","visible":$blocker,"animationType":"none"}}
                    ]}""")
                    render.invoke(activity, screen, document)
                }
            }
            fun events() = evaluate("layerEvents.join('|')")
            fun awaitEvents(expected: String) {
                val deadline = SystemClock.uptimeMillis() + 5_000
                while (events() != expected && SystemClock.uptimeMillis() < deadline) SystemClock.sleep(30)
                assertEquals(expected, events())
            }
            fun tapOnScreen(view: View) {
                val location = IntArray(2)
                instrumentation.runOnMainSync { view.getLocationOnScreen(location) }
                val x = location[0] + view.width / 2f
                val y = location[1] + view.height / 2f
                val down = SystemClock.uptimeMillis()
                for (action in listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP)) {
                    val event = MotionEvent.obtain(down, SystemClock.uptimeMillis(), action, x, y, 0)
                    try { instrumentation.sendPointerSync(event) } finally { event.recycle() }
                }
                instrumentation.waitForIdleSync()
            }
            fun back() = scenario.onActivity { activity.onBackPressedDispatcher.onBackPressed() }

            draw(inner = false)
            val outer = awaitView(activity, "outer-modal")
            val under = awaitView(activity, "under-button")
            tapOnScreen(under)
            awaitEvents("pressed-under")
            var expected = "pressed-under"
            repeat(3) { round ->
                // Opening and closing again: the nested modal is above its
                // parent every time, for drawing, touch, Back and TalkBack.
                draw(inner = true)
                val inner = awaitView(activity, "inner-modal") { it.visibility == View.VISIBLE }
                scenario.onActivity {
                    val viewport = inner.parent as ViewGroup
                    assertSame("round $round: both modals are promoted to the screen", viewport, outer.parent)
                    assertTrue("round $round: the nested modal is drawn above its parent", viewport.indexOfChild(inner) > viewport.indexOfChild(outer))
                    assertTrue(inner.z > outer.z)
                    assertEquals("round $round: TalkBack skips the covered parent",
                        View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS, outer.importantForAccessibility)
                }
                back()
                expected += "|request-inner"
                awaitEvents(expected)
                // Still up while the screen decides: a tap over the covered
                // button lands on the nested modal (its backdrop, already
                // asked to close), never on the button underneath.
                tapOnScreen(under)
                SystemClock.sleep(200)
                assertEquals("round $round: the covered button is not touched", expected, events())
                draw(inner = false)
                awaitView(activity, "inner-modal") { it.visibility != View.VISIBLE }
                scenario.onActivity {
                    assertTrue(outer.importantForAccessibility != View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS)
                }
                tapOnScreen(under)
                expected += "|pressed-under"
                awaitEvents(expected)
            }

            // A blocking modal with no close handler owns Back: nothing below
            // it is asked to close, and the screen stays.
            draw(inner = false, blocker = true)
            val blocker = awaitView(activity, "blocker-modal") { it.visibility == View.VISIBLE }
            scenario.onActivity { assertTrue(blocker.z > outer.z) }
            back()
            back()
            SystemClock.sleep(300)
            assertEquals(expected, events())
            assertSame("Back did not leave the screen", screen, MainActivity::class.java.getDeclaredField("visibleScreen").apply { isAccessible = true }.get(activity))
            tapOnScreen(under)
            SystemClock.sleep(200)
            assertEquals("the blocker takes touches too", expected, events())
            draw(inner = false, blocker = false)
            awaitView(activity, "blocker-modal") { it.visibility != View.VISIBLE }

            // The keyboard takes Back before the modal it is typing in (#576, #655).
            // Capture insets, IME animations, focus, and Back delivery on the same
            // monotonic clock so any transient visibility read is self-diagnosing,
            // and verify both the Activity back dispatcher and a real system
            // KEYCODE_BACK event.
            val field = awaitView(activity, "outer-field")
            val traceStart = SystemClock.uptimeMillis()
            val imeTrace = java.util.concurrent.CopyOnWriteArrayList<String>()
            val activeImeAnimations = java.util.Collections.synchronizedSet(mutableSetOf<androidx.core.view.WindowInsetsAnimationCompat>())
            fun recordImeTrace(event: String) {
                val entry = "t+${SystemClock.uptimeMillis() - traceStart}ms $event"
                imeTrace.add(entry)
                android.util.Log.i("CraftImeTrace", entry)
            }
            fun traceSummary(): String = imeTrace.takeLast(24).joinToString(" | ")
            class ImeSnapshot(
                val uptimeMs: Long,
                val fieldVisible: Boolean,
                val fieldBottom: Int,
                val rootVisible: Boolean,
                val rootBottom: Int,
                val animating: Boolean,
                val focused: String,
            ) {
                fun describe(): String =
                    "t+${uptimeMs - traceStart}ms field=(vis=$fieldVisible,bot=$fieldBottom) root=(vis=$rootVisible,bot=$rootBottom) anim=$animating focus=$focused"
            }
            fun readImeState(): ImeSnapshot {
                lateinit var snapshot: ImeSnapshot
                instrumentation.runOnMainSync {
                    val fieldInsets = ViewCompat.getRootWindowInsets(field)
                    val rootInsets = ViewCompat.getRootWindowInsets(activity.window.decorView)
                    val fieldVis = fieldInsets?.isVisible(androidx.core.view.WindowInsetsCompat.Type.ime()) == true
                    val fieldBot = if (fieldVis) fieldInsets?.getInsets(androidx.core.view.WindowInsetsCompat.Type.ime())?.bottom ?: 0 else 0
                    val rootVis = rootInsets?.isVisible(androidx.core.view.WindowInsetsCompat.Type.ime()) == true
                    val rootBot = if (rootVis) rootInsets?.getInsets(androidx.core.view.WindowInsetsCompat.Type.ime())?.bottom ?: 0 else 0
                    val focusView = activity.currentFocus
                    val focusLabel = focusView?.contentDescription?.toString()?.takeIf { it.isNotEmpty() }
                        ?: focusView?.javaClass?.simpleName
                        ?: "none"
                    snapshot = ImeSnapshot(
                        uptimeMs = SystemClock.uptimeMillis(),
                        fieldVisible = fieldVis,
                        fieldBottom = fieldBot,
                        rootVisible = rootVis,
                        rootBottom = rootBot,
                        animating = activeImeAnimations.isNotEmpty(),
                        focused = focusLabel,
                    )
                }
                return snapshot
            }
            var lastObservedInsets = ""
            scenario.onActivity {
                ViewCompat.setOnApplyWindowInsetsListener(field) { _, insets ->
                    val vis = insets.isVisible(androidx.core.view.WindowInsetsCompat.Type.ime())
                    val bot = if (vis) insets.getInsets(androidx.core.view.WindowInsetsCompat.Type.ime()).bottom else 0
                    val next = "vis=$vis,bot=$bot"
                    if (next != lastObservedInsets) {
                        lastObservedInsets = next
                        recordImeTrace("insets($next)")
                    }
                    insets
                }
                ViewCompat.setWindowInsetsAnimationCallback(
                    activity.window.decorView,
                    object : androidx.core.view.WindowInsetsAnimationCompat.Callback(DISPATCH_MODE_CONTINUE_ON_SUBTREE) {
                        override fun onPrepare(animation: androidx.core.view.WindowInsetsAnimationCompat) {
                            if ((animation.typeMask and androidx.core.view.WindowInsetsCompat.Type.ime()) != 0)
                                recordImeTrace("ime-anim-prepare")
                        }
                        override fun onStart(
                            animation: androidx.core.view.WindowInsetsAnimationCompat,
                            bounds: androidx.core.view.WindowInsetsAnimationCompat.BoundsCompat,
                        ): androidx.core.view.WindowInsetsAnimationCompat.BoundsCompat {
                            if ((animation.typeMask and androidx.core.view.WindowInsetsCompat.Type.ime()) != 0) {
                                activeImeAnimations.add(animation)
                                recordImeTrace("ime-anim-start(${bounds.lowerBound.bottom}..${bounds.upperBound.bottom})")
                            }
                            return bounds
                        }
                        override fun onProgress(
                            insets: androidx.core.view.WindowInsetsCompat,
                            runningAnimations: MutableList<androidx.core.view.WindowInsetsAnimationCompat>,
                        ): androidx.core.view.WindowInsetsCompat = insets
                        override fun onEnd(animation: androidx.core.view.WindowInsetsAnimationCompat) {
                            if ((animation.typeMask and androidx.core.view.WindowInsetsCompat.Type.ime()) != 0) {
                                activeImeAnimations.remove(animation)
                                recordImeTrace("ime-anim-end")
                            }
                        }
                    },
                )
            }
            try {
                fun verifyKeyboardBackThenModal(label: String, assumeSoftKeyboard: Boolean, deliverBack: () -> Unit) {
                    scenario.onActivity {
                        field.requestFocus()
                        WindowCompat.getInsetsController(activity.window, field).show(androidx.core.view.WindowInsetsCompat.Type.ime())
                    }
                    recordImeTrace("$label:show-requested")
                    val shown = SystemClock.uptimeMillis() + 5_000
                    var state = readImeState()
                    while (!state.fieldVisible && SystemClock.uptimeMillis() < shown) {
                        SystemClock.sleep(50)
                        state = readImeState()
                    }
                    recordImeTrace("$label:after-show-wait ${state.describe()}")
                    if (assumeSoftKeyboard) org.junit.Assume.assumeTrue("this device shows no soft keyboard", state.fieldVisible)
                    else assertTrue("$label: soft keyboard reopened (${traceSummary()})", state.fieldVisible)

                    // Back is for a keyboard that is up, not one still arriving. The
                    // insets say "visible" as soon as the show is asked for, while a
                    // show animation or second show request may still be in flight;
                    // a hide in that window can be undone when it lands.
                    val steady = SystemClock.uptimeMillis() + 5_000
                    var lastHeight = state.fieldBottom
                    var lastAnimating = state.animating
                    var steadySince = SystemClock.uptimeMillis()
                    while (SystemClock.uptimeMillis() < steady) {
                        SystemClock.sleep(50)
                        state = readImeState()
                        lastAnimating = state.animating
                        if (state.fieldBottom == 0 || state.fieldBottom != lastHeight || state.animating) {
                            lastHeight = state.fieldBottom
                            steadySince = SystemClock.uptimeMillis()
                        } else if (SystemClock.uptimeMillis() - steadySince >= 300) break
                    }
                    recordImeTrace("$label:before-back ${state.describe()}")
                    assertTrue(
                        "$label: the keyboard settled before Back (${traceSummary()})",
                        lastHeight > 0 && !lastAnimating && SystemClock.uptimeMillis() - steadySince >= 300,
                    )

                    deliverBack()
                    recordImeTrace("$label:back-delivered ${readImeState().describe()}")
                    val hidden = SystemClock.uptimeMillis() + 5_000
                    var hideState = readImeState()
                    while ((hideState.fieldVisible || hideState.animating) && SystemClock.uptimeMillis() < hidden) {
                        SystemClock.sleep(50)
                        hideState = readImeState()
                    }
                    recordImeTrace("$label:hide-loop-exit ${hideState.describe()}")
                    val postHide = readImeState()
                    recordImeTrace("$label:post-hide-read ${postHide.describe()}")
                    assertFalse("$label: Back closed the keyboard (${traceSummary()})", postHide.fieldVisible)
                    // If it comes back anyway, say so, rather than failing later as
                    // a missing close request.
                    instrumentation.waitForIdleSync()
                    val settled = SystemClock.uptimeMillis() + 500
                    while (SystemClock.uptimeMillis() < settled) {
                        val check = readImeState()
                        if (check.fieldVisible) recordImeTrace("$label:reappeared ${check.describe()}")
                        assertFalse("$label: the keyboard stayed hidden after Back (${traceSummary()})", check.fieldVisible)
                        SystemClock.sleep(50)
                    }
                    assertEquals("$label: and asked no modal to close (${traceSummary()})", expected, events())
                    recordImeTrace("$label:second-back-for-modal ${readImeState().describe()}")
                    deliverBack()
                    expected += "|request-outer"
                    val modalDeadline = SystemClock.uptimeMillis() + 5_000
                    while (events() != expected && SystemClock.uptimeMillis() < modalDeadline) SystemClock.sleep(30)
                    assertEquals("$label: second Back asked modal to close (${traceSummary()})", expected, events())
                }

                verifyKeyboardBackThenModal("dispatcher-back", assumeSoftKeyboard = true) { back() }
                // Re-render the modal open to acknowledge the first onRequestClose and
                // clear CraftNativeModalView.closeRequested before the KEYCODE_BACK pass (#655).
                draw(inner = false)
                verifyKeyboardBackThenModal("system-keycode-back", assumeSoftKeyboard = false) {
                    instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
                }
            } finally {
                runCatching {
                    scenario.onActivity {
                        ViewCompat.setOnApplyWindowInsetsListener(field, null)
                        ViewCompat.setWindowInsetsAnimationCallback(activity.window.decorView, null)
                    }
                }
            }
        } finally { scenario.close() }
    }

    @Test
    fun aNonTabStartIsTheFirstScreenAndExplicitTabNavigationReplacesIt() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        try {
            lateinit var activity: MainActivity
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            val type = MainActivity::class.java
            val routes = type.getDeclaredField("routes").apply { isAccessible = true }.get(activity) as CraftNativeRoutes
            val tabStacks = type.getDeclaredField("tabStacks").apply { isAccessible = true }
            val select = type.getDeclaredMethod("selectTab", Int::class.javaPrimitiveType, CraftNativeRouteMatch::class.java,
                Boolean::class.javaPrimitiveType, JSONObject::class.java)
                .apply { isAccessible = true }
            val path = type.getDeclaredField("visibleScreen").apply { isAccessible = true }
            lateinit var start: Any
            scenario.onActivity {
                select.invoke(activity, 1, requireNotNull(routes.match("/identity")), false, JSONObject())
                start = requireNotNull(path.get(activity))
                assertEquals("/identity", start.javaClass.getDeclaredField("path").apply { isAccessible = true }.get(start))
                assertEquals(listOf(start), (tabStacks.get(activity) as List<*>)[1])
                type.getDeclaredMethod("navigateOpen", String::class.java, Boolean::class.javaPrimitiveType,
                    Boolean::class.javaPrimitiveType, JSONObject::class.java, String::class.java)
                    .apply { isAccessible = true }.invoke(activity, "/details", false, false, JSONObject(), null)
            }
            awaitView(activity, "details-title")
            scenario.onActivity {
                val tabRoot = requireNotNull(path.get(activity))
                assertNotSame(start, tabRoot)
                assertEquals(listOf(tabRoot), (tabStacks.get(activity) as List<*>)[1])
                select.invoke(activity, 2, requireNotNull(routes.match("/identity")), false, JSONObject())
            }
            awaitView(activity, "identity-title")
            scenario.onActivity {
                val chrome = requireNotNull(findType(activity.window.decorView, CraftNativeChrome::class.java))
                requireNotNull(chrome.onTab).invoke(2)
            }
            awaitView(activity, "summary-title")
        } finally { scenario.close() }
    }

    @Test
    fun materialSheetKeepsItsDetentOnCancellationAndRequestsOneSwipeClose() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(NativeViewTestActivity::class.java)
        try {
            lateinit var modal: CraftNativeModalView
            lateinit var panel: android.widget.FrameLayout
            lateinit var behavior: BottomSheetBehavior<android.widget.FrameLayout>
            val requests = java.util.concurrent.LinkedBlockingQueue<String>()
            scenario.onActivity { activity ->
                modal = CraftNativeModalView(activity)
                modal.onRequestClose = { requests.add(it) }
                modal.configureSheet(setOf("medium", "large"), "medium", grabber = true, dismissible = true)
                modal.setVisible(true, 1f, "none")
                activity.setContentView(modal)
                val layout = requireNotNull(findType(modal, CoordinatorLayout::class.java))
                panel = layout.getChildAt(0) as android.widget.FrameLayout
                behavior = BottomSheetBehavior.from(panel)
            }
            fun waitForState(expected: Int) {
                val deadline = SystemClock.uptimeMillis() + 5_000
                var settled = false
                while (!settled && SystemClock.uptimeMillis() < deadline) {
                    scenario.onActivity { settled = behavior.state == expected && panel.height > 0 }
                    if (!settled) SystemClock.sleep(20)
                }
                assertTrue("Material sheet did not reach state $expected", settled)
            }
            fun drag(end: Int) {
                scenario.onActivity {
                    val x = panel.width / 2f
                    val startY = panel.top + 10f
                    val distance = (modal.height - startY) * 0.8f
                    val begin = SystemClock.uptimeMillis()
                    for (step in 0..6) {
                        val action = when (step) {
                            0 -> MotionEvent.ACTION_DOWN
                            6 -> end
                            else -> MotionEvent.ACTION_MOVE
                        }
                        val event = MotionEvent.obtain(begin, begin + step * 16, action, x, startY + step * distance / 6, 0)
                        try { modal.dispatchTouchEvent(event) } finally { event.recycle() }
                    }
                }
            }
            waitForState(BottomSheetBehavior.STATE_HALF_EXPANDED)
            scenario.onActivity {
                assertEquals(View.VISIBLE, panel.getChildAt(1).visibility)
                assertTrue(modal.content.height < panel.height)
            }
            drag(MotionEvent.ACTION_CANCEL)
            waitForState(BottomSheetBehavior.STATE_HALF_EXPANDED)
            assertTrue("cancelling a drag must not ask the owner to close", requests.isEmpty())
            drag(MotionEvent.ACTION_UP)
            waitForState(BottomSheetBehavior.STATE_HIDDEN)
            assertEquals("swipe", requests.poll(1, java.util.concurrent.TimeUnit.SECONDS))
            assertTrue(requests.isEmpty())
            scenario.onActivity {
                modal.setVisible(false, 1f, "none")
                assertEquals(View.GONE, modal.visibility)
                modal.configureSheet(setOf("large"), "large", grabber = false, dismissible = true)
                modal.setVisible(true, 1f, "none")
            }
            waitForState(BottomSheetBehavior.STATE_EXPANDED)
            scenario.onActivity {
                assertEquals(View.GONE, panel.getChildAt(1).visibility)
                assertEquals(panel.height, modal.content.height)
            }
        } finally { scenario.close() }
    }

    /**
     * #577 beyond detents and the swipe close: a page sheet's own list scrolls
     * without moving the sheet, a short drag settles back, Back asks to close,
     * the keyboard leaves the focused field visible, a sheet with no close
     * handler cannot be swiped away, reduced motion settles without a slide,
     * and full-screen and non-modal Modals stay as they were.
     */
    @Test
    fun aPageSheetScrollsItsContentHoldsBelowTheThresholdAndKeepsTheKeyboardsFieldVisible() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        val animatorScale = android.provider.Settings.Global.getFloat(instrumentation.targetContext.contentResolver, android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 1f)
        fun shell(command: String) = instrumentation.uiAutomation.executeShellCommand(command).use { java.io.FileInputStream(it.fileDescriptor).use { stream -> stream.readBytes() } }
        try {
            lateinit var activity: MainActivity
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            val screen = requireNotNull(MainActivity::class.java.getDeclaredField("visibleScreen").apply { isAccessible = true }.get(activity))
            val isolate = screen.javaClass.getDeclaredField("isolate").apply { isAccessible = true }.get(screen) as androidx.javascriptengine.JavaScriptIsolate
            fun evaluate(javascript: String) = isolate.evaluateJavaScriptAsync(javascript).get(5, java.util.concurrent.TimeUnit.SECONDS)
            evaluate("globalThis.sheetEvents = []; globalThis.__stxNativeCallback = json => { const m = JSON.parse(json); if (m.type === 'EVENT' && /^request-/.test(m.payload.handlerName)) sheetEvents.push(m.payload.handlerName); }; 'ready'")
            val render = MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, JSONObject::class.java).apply { isAccessible = true }
            fun draw(visible: Boolean = true, style: String = "pageSheet", closable: Boolean = true, nonModal: Boolean = false, animation: String = "none") {
                val events = if (closable) ""","events":{"onRequestClose":"request-sheet"}""" else ""
                scenario.onActivity {
                    render.invoke(activity, screen, JSONObject("""{"id":"root","type":"View","style":{"flex":1},"children":[
                        {"id":"sheet","type":"Modal","props":{"testID":"page-sheet","visible":$visible,"animationType":"$animation","presentationStyle":"$style","sheetDetents":["large"],"selectedDetent":"large","nonModal":$nonModal}$events,"children":[
                            {"id":"sheet-scroll","type":"ScrollView","props":{"testID":"sheet-scroll"},"style":{"flex":1},"children":[
                                {"id":"tall","type":"View","style":{"height":3000}}
                            ]},
                            {"id":"sheet-field","type":"TextInput","props":{"testID":"sheet-field"},"style":{"height":48}}
                        ]}
                    ]}"""))
                }
            }
            fun events() = evaluate("sheetEvents.join('|')")
            fun behavior(modal: View): BottomSheetBehavior<android.widget.FrameLayout>? {
                var found: BottomSheetBehavior<android.widget.FrameLayout>? = null
                instrumentation.runOnMainSync {
                    val layout = findType(modal, CoordinatorLayout::class.java)
                    found = (layout?.getChildAt(0) as? android.widget.FrameLayout)?.let { BottomSheetBehavior.from(it) }
                }
                return found
            }
            fun waitForState(sheet: BottomSheetBehavior<*>, expected: Int) {
                val deadline = SystemClock.uptimeMillis() + 5_000
                var state = -1
                while (SystemClock.uptimeMillis() < deadline) {
                    instrumentation.runOnMainSync { state = sheet.state }
                    if (state == expected) return
                    SystemClock.sleep(20)
                }
                assertEquals("the sheet did not settle", expected, state)
            }
            fun drag(view: View, fromFraction: Float, distanceFraction: Float, stepMs: Long = 40L) {
                val location = IntArray(2)
                instrumentation.runOnMainSync { view.getLocationOnScreen(location) }
                val x = location[0] + view.width / 2f
                val startY = location[1] + view.height * fromFraction
                val distance = view.height * distanceFraction
                val down = SystemClock.uptimeMillis()
                for (step in 0..12) {
                    val action = when (step) { 0 -> MotionEvent.ACTION_DOWN; 12 -> MotionEvent.ACTION_UP; else -> MotionEvent.ACTION_MOVE }
                    // Slow enough that Material settles by position, not by fling.
                    val event = MotionEvent.obtain(down, down + step * stepMs, action, x, startY + distance * step / 12f, 0)
                    try { instrumentation.sendPointerSync(event) } finally { event.recycle() }
                }
                instrumentation.waitForIdleSync()
            }

            // Control: the same drag scrolls a ScrollView that is not in a sheet.
            scenario.onActivity {
                render.invoke(activity, screen, JSONObject("""{"id":"root","type":"View","style":{"flex":1},"children":[
                    {"id":"plain-scroll","type":"ScrollView","props":{"testID":"plain-scroll"},"style":{"flex":1},"children":[{"id":"plain-tall","type":"View","style":{"height":3000}}]}
                ]}"""))
            }
            val plain = requireNotNull(findType(awaitView(activity, "plain-scroll"), android.widget.ScrollView::class.java))
            instrumentation.runOnMainSync { plain.scrollTo(0, 1200) }
            drag(plain, 0.3f, 0.4f)
            var plainScrolled = 0
            instrumentation.runOnMainSync { plainScrolled = plain.scrollY }
            assertTrue("control: the drag did not scroll a plain ScrollView ($plainScrolled)", plainScrolled < 1200)

            draw()
            val modal = awaitView(activity, "page-sheet") { it.visibility == View.VISIBLE }
            val sheet = requireNotNull(behavior(modal)) { "a page sheet is a Material bottom sheet" }
            waitForState(sheet, BottomSheetBehavior.STATE_EXPANDED)
            val scroll = awaitView(activity, "sheet-scroll")
            val list = requireNotNull(findType(scroll, android.widget.ScrollView::class.java))
            var panelView: View? = null
            instrumentation.runOnMainSync { panelView = findType(modal, CoordinatorLayout::class.java)?.getChildAt(0) }
            val panel = requireNotNull(panelView)

            // The sheet's own content scrolls first: a downward drag inside a
            // scrolled list moves the list, not the sheet.
            instrumentation.runOnMainSync { list.scrollTo(0, 1200) }
            drag(list, 0.3f, 0.4f)
            var scrolled = 0
            var during = ""
            instrumentation.runOnMainSync { scrolled = list.scrollY; during = "sheet state ${sheet.state}, panel top ${panel.top}, list ${list.width}x${list.height} enabled ${list.isEnabled}" }
            assertTrue("the list did not scroll back: $scrolled ($during)", scrolled < 1200)
            waitForState(sheet, BottomSheetBehavior.STATE_EXPANDED)
            assertEquals("", events())

            // A short drag from the top is under the dismiss threshold.
            instrumentation.runOnMainSync { list.scrollTo(0, 0) }
            val transitions = java.util.Collections.synchronizedList(mutableListOf<String>())
            val watch = object : BottomSheetBehavior.BottomSheetCallback() {
                override fun onStateChanged(bottomSheet: View, newState: Int) { transitions.add("state $newState top ${bottomSheet.top}") }
                override fun onSlide(bottomSheet: View, slideOffset: Float) = Unit
            }
            var before = ""
            instrumentation.runOnMainSync { sheet.addBottomSheetCallback(watch); before = "top ${panel.top} of ${(panel.parent as View).height}, expandedOffset ${sheet.expandedOffset}, hideable ${sheet.isHideable}, skipCollapsed ${sheet.skipCollapsed}" }
            drag(panel, 0.01f, 0.08f)
            SystemClock.sleep(600)
            instrumentation.runOnMainSync { sheet.removeBottomSheetCallback(watch) }
            android.util.Log.i("NativeNavigationTest", "short drag: $before -> $transitions")
            assertEquals("a short drag settles back ($before -> $transitions)", BottomSheetBehavior.STATE_EXPANDED, sheet.state)
            assertEquals("a short drag must not close the sheet", "", events())

            // A real flick (about 3,700 dp/s here) is a deliberate dismissal.
            drag(panel, 0.01f, 0.15f, stepMs = 2L)
            waitForState(sheet, BottomSheetBehavior.STATE_HIDDEN)
            val flicked = SystemClock.uptimeMillis() + 5_000
            while (events() != "request-sheet" && SystemClock.uptimeMillis() < flicked) SystemClock.sleep(30)
            assertEquals("a flick asks to close once", "request-sheet", events())
            draw(visible = false)
            awaitView(activity, "page-sheet") { it.visibility != View.VISIBLE }
            draw()
            awaitView(activity, "page-sheet") { it.visibility == View.VISIBLE }
            waitForState(sheet, BottomSheetBehavior.STATE_EXPANDED)

            // System Back asks the sheet to close.
            scenario.onActivity { activity.onBackPressedDispatcher.onBackPressed() }
            val asked = SystemClock.uptimeMillis() + 5_000
            while (events() != "request-sheet|request-sheet" && SystemClock.uptimeMillis() < asked) SystemClock.sleep(30)
            assertEquals("Back asks to close", "request-sheet|request-sheet", events())
            draw(visible = false)
            awaitView(activity, "page-sheet") { it.visibility != View.VISIBLE }
            draw()
            awaitView(activity, "page-sheet") { it.visibility == View.VISIBLE }
            waitForState(sheet, BottomSheetBehavior.STATE_EXPANDED)

            // The keyboard leaves the focused field above it.
            val field = awaitView(activity, "sheet-field")
            scenario.onActivity {
                field.requestFocus()
                androidx.core.view.WindowCompat.getInsetsController(activity.window, field).show(androidx.core.view.WindowInsetsCompat.Type.ime())
            }
            fun imeTop(): Int? {
                var top: Int? = null
                instrumentation.runOnMainSync {
                    val insets = androidx.core.view.ViewCompat.getRootWindowInsets(field)
                    if (insets?.isVisible(androidx.core.view.WindowInsetsCompat.Type.ime()) == true) {
                        top = activity.window.decorView.height - insets.getInsets(androidx.core.view.WindowInsetsCompat.Type.ime()).bottom
                    }
                }
                return top
            }
            val shown = SystemClock.uptimeMillis() + 5_000
            while (imeTop() == null && SystemClock.uptimeMillis() < shown) SystemClock.sleep(50)
            val keyboardTop = imeTop()
            if (keyboardTop != null) {
                SystemClock.sleep(500)
                instrumentation.waitForIdleSync()
                val location = IntArray(2)
                instrumentation.runOnMainSync { field.getLocationOnScreen(location) }
                assertTrue("the focused field (bottom ${location[1] + field.height}) is under the keyboard (top $keyboardTop)", location[1] + field.height <= keyboardTop)
                scenario.onActivity { androidx.core.view.WindowCompat.getInsetsController(activity.window, field).hide(androidx.core.view.WindowInsetsCompat.Type.ime()) }
                val hidden = SystemClock.uptimeMillis() + 5_000
                while (imeTop() != null && SystemClock.uptimeMillis() < hidden) SystemClock.sleep(50)
            } else android.util.Log.i("NativeNavigationTest", "no soft keyboard on this device; the keyboard inset was not checked")

            // With no close handler the sheet cannot be swiped away.
            draw(closable = false)
            waitForState(sheet, BottomSheetBehavior.STATE_EXPANDED)
            instrumentation.runOnMainSync { list.scrollTo(0, 0) }
            drag(panel, 0.01f, 0.7f)
            waitForState(sheet, BottomSheetBehavior.STATE_EXPANDED)
            assertEquals("a sheet with no close handler is not swiped away", "request-sheet|request-sheet", events())

            // Reduced motion: the sheet comes and goes without a slide.
            shell("settings put global animator_duration_scale 0")
            draw(visible = false, animation = "slide")
            scenario.onActivity { assertEquals("closing under reduced motion is immediate", View.GONE, modal.visibility) }
            draw(animation = "slide")
            scenario.onActivity {
                assertEquals(View.VISIBLE, modal.visibility)
                assertEquals("opening under reduced motion does not slide", 0f, (findType(modal, CoordinatorLayout::class.java) as View).translationY)
            }
            shell("settings put global animator_duration_scale $animatorScale")

            // Full-screen and non-modal Modals are not sheets.
            draw(style = "fullScreen")
            awaitView(activity, "page-sheet") { it.visibility == View.VISIBLE }
            assertNull("a full-screen Modal became a sheet", behavior(modal))
            draw(nonModal = true)
            assertNull("a non-modal Modal became a sheet", behavior(modal))
        } finally {
            shell("settings put global animator_duration_scale $animatorScale")
            scenario.close()
        }
    }

    @Test
    fun nativeAppearanceReconcilesTraitDefaults() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            val themeProbe = awaitView(activity, "theme-probe")
            val initialThemeColor = backgroundColor(themeProbe)
            assertTrue("theme probe did not receive a native background", initialThemeColor != null)
            // The way light and dark change for real: through AppCompat, which
            // owns the activity's night mode (a configuration set by hand is
            // put back by it). The manifest handles uiMode, so the activity
            // hears onConfigurationChanged rather than being recreated.
            val currentNight = activity.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
            instrumentation.runOnMainSync {
                activity.delegate.localNightMode = if (currentNight == Configuration.UI_MODE_NIGHT_YES) {
                    androidx.appcompat.app.AppCompatDelegate.MODE_NIGHT_NO
                } else {
                    androidx.appcompat.app.AppCompatDelegate.MODE_NIGHT_YES
                }
            }
            awaitBackgroundColor(themeProbe, initialThemeColor)
            assertTrue("theme probe label disappeared during trait refresh", awaitView(activity, "theme-probe-label") is TextView)
        }
        finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }

    @Test
    fun componentScopesKeepOverlaysOutOfFlowAcrossRootStyleMutations() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        lateinit var activity: MainActivity
        lateinit var screen: Any
        lateinit var originalPill: View
        try {
            scenario.onActivity { activity = it }
            awaitView(activity, "navigation-home-state")
            scenario.onActivity { current ->
                activity = current
                val screens = MainActivity::class.java.getDeclaredField("screens").apply { isAccessible = true }.get(activity) as List<*>
                screen = requireNotNull(screens.last())
                screen.javaClass.getDeclaredField("active").apply { isAccessible = true }.setBoolean(screen, false)
                val document = JSONObject("""{"id":"scope-root","type":"View","props":{"testID":"scope-root"},"style":{"flex":1},"children":[
                  {"id":"scope-content","type":"ScrollView","props":{"testID":"scope-content"},"style":{"flex":1},"children":[
                    {"id":"scope-row","type":"View","props":{"testID":"scope-row"},"style":{"height":80},"children":[{"id":"scope-label","type":"Text","children":["Health content"]}]}
                  ]},
                  {"id":"scope-outer","type":"View","props":{"data-stx-component-wrapper":""},"children":[
                    {"id":"scope-inner","type":"View","props":{"data-stx-component-wrapper":""},"children":[
                      {"id":"scope-pill","type":"View","props":{"testID":"scope-pill"},"style":{"position":"absolute","right":16,"bottom":16,"width":120,"height":44},"children":[{"id":"scope-pill-label","type":"Text","children":["Resume workout"]}]}
                    ]}
                  ]}
                ]}""")
                MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, JSONObject::class.java)
                    .apply { isAccessible = true }.invoke(activity, screen, document)
            }
            instrumentation.waitForIdleSync()
            fun verify(width: Int, bottom: Int) {
                val root = requireNotNull(find(activity.window.decorView, "scope-root"))
                val content = requireNotNull(find(root, "scope-content"))
                val pill = requireNotNull(find(root, "scope-pill"))
                val density = activity.resources.displayMetrics.density
                assertEquals("An overlay consumed the scrolling screen's height", root.height, content.height)
                assertEquals("The component scope changed its root's width", (width * density).roundToInt(), pill.width)
                assertEquals("The component scope stretched its root's height", (44 * density).roundToInt(), pill.height)
                val a = IntArray(2); val b = IntArray(2)
                root.getLocationOnScreen(a); pill.getLocationOnScreen(b)
                assertEquals("The scoped overlay lost its bottom anchor", (bottom * density).roundToInt(), a[1] + root.height - b[1] - pill.height)
                assertEquals("The scoped overlay lost its right anchor", (16 * density).roundToInt(), a[0] + root.width - b[0] - pill.width)
            }
            scenario.onActivity {
                verify(120, 16)
                originalPill = requireNotNull(find(activity.window.decorView, "scope-pill"))
                MainActivity::class.java.getDeclaredMethod("applyMutation", screen.javaClass, JSONObject::class.java)
                    .apply { isAccessible = true }.invoke(activity, screen, JSONObject("""{
                      "version":1,"batchId":"scope-anchor","baseRevision":0,"revision":1,
                      "operations":[{"op":"updateNode","id":"scope-pill","patch":{"style":{"width":160,"bottom":32}}}]
                    }"""))
            }
            instrumentation.waitForIdleSync()
            scenario.onActivity {
                verify(160, 32)
                assertSame("A style update replaced the component's native root", originalPill, find(activity.window.decorView, "scope-pill"))
            }
        } finally { scenario.close() }
    }

    @Test
    fun safeAreaInsetsPreserveAuthoredPaddingWhenRetained() {
        lateinit var layout: CraftNativeFlexLayout
        instrumentation.runOnMainSync {
            layout = CraftNativeFlexLayout(instrumentation.targetContext)
            layout.setPadding(3, 5, 7, 11)
            layout.setSafeAreaEdges(JSONArray().put("top").put("bottom"))
            layout.setWindowSafeInsets(13, 17, 19, 23)
        }
        assertEquals("left edge should keep authored padding", 3, layout.paddingLeft)
        assertEquals("top edge should add the current window inset", 22, layout.paddingTop)
        assertEquals("right edge should keep authored padding", 7, layout.paddingRight)
        assertEquals("bottom edge should add the current window inset", 34, layout.paddingBottom)
        instrumentation.runOnMainSync { layout.setSafeAreaEdges(JSONArray().put("bottom")) }
        assertEquals("removing an edge must not wait for another inset dispatch", 5, layout.paddingTop)
        assertEquals(34, layout.paddingBottom)
        instrumentation.runOnMainSync { layout.setSafeAreaEdges(null) }
        assertEquals("restoring edges must reuse the last platform insets", 22, layout.paddingTop)
        assertEquals(16, layout.paddingLeft)
        assertEquals(26, layout.paddingRight)
        instrumentation.runOnMainSync { repeat(3) { layout.setPadding(3, 5, 7, 11) } }
        assertEquals("reconciliation must not accumulate safe-area padding", 22, layout.paddingTop)
        instrumentation.runOnMainSync { layout.setWindowSafeInsets(0, 0, 0, 0) }
        assertEquals(5, layout.paddingTop)
        assertEquals(11, layout.paddingBottom)
    }

    private fun systemCommand(command: String): String =
        android.os.ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(command))
            .bufferedReader().use { it.readText().trim() }

    @Test
    fun nativeStatusBarTracksLiveDeviceAppearance() {
        val original = Regex("Night mode: (\\w+)").find(systemCommand("cmd uimode night"))?.groupValues?.get(1)
            ?: throw AssertionError("Cannot read the original device appearance")
        assertTrue(original in setOf("no", "yes", "auto", "custom_schedule", "custom_bedtime"))
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "toggle-status-bar-content")
            instrumentation.runOnMainSync {
                activity.delegate.localNightMode = androidx.appcompat.app.AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM
            }
            for ((iteration, dark) in listOf(false, true, false).withIndex()) {
                systemCommand("cmd uimode night ${if (dark) "yes" else "no"}")
                var matching = false
                var lastSnapshot = ""
                val deadline = SystemClock.uptimeMillis() + 5000
                while (SystemClock.uptimeMillis() < deadline) {
                    instrumentation.runOnMainSync {
                        val uiMode = activity.resources.configuration.uiMode
                        val appDark = uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
                        val appContextDark = activity.applicationContext.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
                        val isAppearanceLightStatusBars = WindowCompat.getInsetsController(activity.window, activity.window.decorView).isAppearanceLightStatusBars
                        val lightIcons = !isAppearanceLightStatusBars
                        matching = appDark == dark && lightIcons == dark
                        lastSnapshot = "iteration=$iteration, appDark=$appDark, uiMode=0x${uiMode.toString(16)}, appContextDark=$appContextDark, lightIcons=$lightIcons, isAppearanceLightStatusBars=$isAppearanceLightStatusBars, hasWindowFocus=${activity.hasWindowFocus()}, localNightMode=${activity.delegate.localNightMode}, defaultNightMode=${androidx.appcompat.app.AppCompatDelegate.getDefaultNightMode()}, finishing=${activity.isFinishing}, destroyed=${activity.isDestroyed}"
                    }
                    if (matching) break
                    SystemClock.sleep(50)
                }
                val systemNight = if (matching) "" else ", systemNight=${systemCommand("cmd uimode night").replace("\n", " ")}"
                assertTrue("Live device appearance must preserve readable status icons (dark=$dark; $lastSnapshot$systemNight)", matching)
            }
        } finally {
            instrumentation.runOnMainSync { activity.finish() }
            systemCommand("cmd uimode night $original")
        }
    }

    @Test
    fun nativeStatusBarPropsUpdateWithoutNavigation() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            awaitView(activity, "toggle-status-bar-content")
            for (expectedLightAppearance in listOf(false, true, false)) {
                click(activity, "toggle-status-bar-content")
                var actual: Boolean? = null
                val deadline = SystemClock.uptimeMillis() + 5000
                while (SystemClock.uptimeMillis() < deadline) {
                    instrumentation.runOnMainSync {
                        actual = WindowCompat.getInsetsController(activity.window, activity.window.decorView)
                            .isAppearanceLightStatusBars
                    }
                    if (actual == expectedLightAppearance) break
                    SystemClock.sleep(50)
                }
                assertEquals("Live StatusBar props must update the visible window without navigation",
                    expectedLightAppearance, actual)
            }
        } finally { instrumentation.runOnMainSync { activity.finish() } }
    }

    @Test
    fun nativeScreenBackgroundOptionAppliesAndResets() {
        // Only this owned emulator fixture changes device appearance, and it
        // restores the original setting even when a strict pixel assertion fails.
        val original = Regex("Night mode: (\\w+)").find(systemCommand("cmd uimode night"))?.groupValues?.get(1)
            ?: throw AssertionError("Cannot read the original device appearance")
        assertTrue("Only a known device appearance may be changed",
            original in setOf("no", "yes", "auto", "custom_schedule", "custom_bedtime"))
        try {
            for ((mode, night) in listOf("no" to Configuration.UI_MODE_NIGHT_NO, "yes" to Configuration.UI_MODE_NIGHT_YES)) {
                systemCommand("cmd uimode night $mode")
                val deadline = SystemClock.uptimeMillis() + 5000
                while (android.content.res.Resources.getSystem().configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK != night
                    && SystemClock.uptimeMillis() < deadline) SystemClock.sleep(100)
                assertEquals("device appearance must actually change", night,
                    android.content.res.Resources.getSystem().configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK)
                navigationSystemAppearance = if (mode == "yes") "system-dark" else "system-light"
                initialButtonNavigationSurface = null
                exerciseScreenBackgroundOption()
            }
        } finally {
            systemCommand("cmd uimode night $original")
            assertTrue("The original device appearance must be restored",
                systemCommand("cmd uimode night").contains("Night mode: $original"))
        }
    }

    private fun exerciseScreenBackgroundOption() {
        val context = instrumentation.targetContext
        val activity = instrumentation.startActivitySync(
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        ) as MainActivity
        try {
            val root = awaitView(activity, "root")
            val screen = root.parent as? View
                ?: throw AssertionError("native root is not attached to a screen host")
            val initial = backgroundColor(screen)
            val themeProbe = awaitView(activity, "theme-probe")
            val initialTraitBackground = backgroundColor(themeProbe)
            assertTrue("screen host did not receive a dynamic background", initial != null)
            assertEquals(initial, chromeBackgroundColor(activity, 0))
            assertSystemInsetBackground(activity, initial, "initial system inset background")

            click(activity, "toggle-screen-background")
            repeat(75) {
                if (backgroundColor(screen) == Color.rgb(0x12, 0x34, 0x56)
                    && chromeBackgroundColor(activity, 0) == Color.rgb(0x12, 0x34, 0x56)
                    && chromeBackgroundColor(activity, 1) == Color.rgb(0x12, 0x34, 0x56)
                ) return@repeat
                SystemClock.sleep(100)
            }
            assertEquals(Color.rgb(0x12, 0x34, 0x56), backgroundColor(screen))
            assertEquals(Color.rgb(0x12, 0x34, 0x56), chromeBackgroundColor(activity, 0))
            assertEquals(Color.rgb(0x12, 0x34, 0x56), chromeBackgroundColor(activity, 1))
            assertSystemInsetBackground(activity, Color.rgb(0x12, 0x34, 0x56),
                "system inset surface ignored the active screen background")

            click(activity, "black-screen-background")
            awaitBackgroundColor(screen, Color.rgb(0x12, 0x34, 0x56))
            assertEquals("the focus screen must stay black", Color.BLACK, backgroundColor(screen))
            assertSystemInsetBackground(activity, Color.BLACK, "black focus timer navigation")

            // A retained screen can still receive timer/state updates. Its
            // authored colour must not leak into the screen pushed above it.
            click(activity, "background-open-details")
            awaitText(activity, "details-title", "Details for Ada")
            awaitBackgroundColor(screen, Color.BLACK)
            assertEquals(Color.rgb(0x65, 0x43, 0x21), backgroundColor(screen))
            assertSystemInsetBackground(activity, initial,
                "offscreen options recoloured the visible system insets")

            val currentNight = activity.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
            instrumentation.runOnMainSync {
                activity.delegate.localNightMode = if (currentNight == Configuration.UI_MODE_NIGHT_YES) {
                    androidx.appcompat.app.AppCompatDelegate.MODE_NIGHT_NO
                } else {
                    androidx.appcompat.app.AppCompatDelegate.MODE_NIGHT_YES
                }
            }
            // An app may configure the same background in both appearances.
            // Wait for an actual trait-driven view change, then compare the
            // inset surface with the current configured system fallback.
            awaitBackgroundColor(themeProbe, initialTraitBackground)
            val themedDefault = androidx.core.content.ContextCompat.getColor(activity, R.color.background)
            assertSystemInsetBackground(activity, themedDefault,
                "theme refresh used a retained screen's authored colour")
            click(activity, "details-back")
            awaitView(activity, "home-title")
            assertSystemInsetBackground(activity, Color.rgb(0x65, 0x43, 0x21),
                "pop did not restore the retained screen's inset background")

            click(activity, "toggle-screen-background")
            awaitBackgroundColor(screen, Color.rgb(0x65, 0x43, 0x21))
            assertEquals(themedDefault, backgroundColor(screen))
            assertEquals(themedDefault, chromeBackgroundColor(activity, 0))
            assertEquals(themedDefault, chromeBackgroundColor(activity, 1))
            assertSystemInsetBackground(activity, themedDefault,
                "clearing the option did not restore dynamic system insets")
        } finally {
            instrumentation.runOnMainSync { activity.finishAndRemoveTask() }
            instrumentation.waitForIdleSync()
        }
    }
}

@RunWith(AndroidJUnit4::class)
class NativePointerEventsTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private fun policy(view: View, mode: String?, container: Boolean = false, style: String? = null) {
        CraftNativePointers.configure(view, JSONObject().put("pointerEvents", mode ?: JSONObject.NULL),
            JSONObject().put("pointerEvents", style ?: JSONObject.NULL), container)
    }
    private fun tap(root: View, x: Float, y: Float) {
        val now = SystemClock.uptimeMillis()
        for (action in listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP)) {
            val event = MotionEvent.obtain(now, now + if (action == MotionEvent.ACTION_UP) 50 else 0, action, x, y, 0)
            try { root.dispatchTouchEvent(event) } finally { event.recycle() }
        }
    }
    private fun layout(view: View) {
        view.measure(View.MeasureSpec.makeMeasureSpec(300, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(300, View.MeasureSpec.EXACTLY))
        view.layout(0, 0, 300, 300)
    }

    @Test fun overlayModesRouteActualTouchStreamsWithoutChangingDisabledState() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(NativeViewTestActivity::class.java)
        lateinit var root: android.widget.FrameLayout
        lateinit var overlay: CraftNativeFlexLayout
        lateinit var child: CraftNativePointerButton
        var last = ""
        try {
            scenario.onActivity { activity ->
                root = android.widget.FrameLayout(activity)
                val under = CraftNativePointerButton(activity).apply { stateListAnimator = null; elevation = 0f; translationZ = 0f; setOnClickListener { last = "under" } }
                policy(under, "auto")
                root.addView(under, ViewGroup.LayoutParams(300, 300))
                overlay = CraftNativeFlexLayout(activity)
                overlay.setOnClickListener { last = "overlay" }
                child = CraftNativePointerButton(activity).apply { setOnClickListener { last = "child" } }
                policy(child, "auto")
                overlay.addView(child, ViewGroup.LayoutParams(80, 44))
                overlay.setChildStyle(child, JSONObject().put("width", 80).put("height", 44), 1f)
                root.addView(overlay, ViewGroup.LayoutParams(200, 180))
                activity.setContentView(root)
                layout(root)
            }
            for (mode in listOf("auto", "none", "box-none", "box-only")) {
                scenario.onActivity { policy(overlay, mode, true); last = ""; tap(root, 20f, 20f) }
                instrumentation.waitForIdleSync()
                scenario.onActivity { assertEquals(mode, if (mode == "none") "under" else if (mode == "box-only") "overlay" else "child", last) }
                scenario.onActivity { last = ""; tap(root, 150f, 120f) }
                instrumentation.waitForIdleSync()
                scenario.onActivity { assertEquals(mode, if (mode in listOf("none", "box-none")) "under" else "overlay", last) }
            }
            scenario.onActivity { child.isEnabled = false }
            for (mode in listOf("none", "box-none", "box-only", "auto")) {
                scenario.onActivity { policy(overlay, mode, true); tap(root, 20f, 20f); assertFalse(child.isEnabled) }
            }
        } finally { scenario.close() }
    }

    @Test fun reactivePolicyCancelsTrackingAndNeverTurnsALateUpIntoAClick() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(NativeViewTestActivity::class.java)
        lateinit var root: android.widget.FrameLayout
        lateinit var child: CraftNativePointerButton
        var clicks = 0
        val events = mutableListOf<Int>()
        try {
            scenario.onActivity { activity ->
                root = android.widget.FrameLayout(activity)
                child = CraftNativePointerButton(activity).apply {
                    setOnClickListener { clicks++ }
                    setOnTouchListener { _, event -> events.add(event.actionMasked); false }
                }
                policy(child, "auto", style = "none")
                root.addView(child, ViewGroup.LayoutParams(200, 180))
                activity.setContentView(root)
                layout(root)
                val down = MotionEvent.obtain(0, 0, MotionEvent.ACTION_DOWN, 20f, 20f, 0)
                root.dispatchTouchEvent(down); down.recycle()
                policy(child, null, style = "none")
                val up = MotionEvent.obtain(0, 50, MotionEvent.ACTION_UP, 20f, 20f, 0)
                root.dispatchTouchEvent(up); up.recycle()
            }
            instrumentation.waitForIdleSync()
            scenario.onActivity {
                assertEquals(listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_CANCEL), events)
                assertEquals(0, clicks)
                assertTrue(child.isEnabled)
                policy(child, null)
                tap(root, 20f, 20f)
            }
            instrumentation.waitForIdleSync()
            scenario.onActivity { assertEquals(1, clicks) }
        } finally { scenario.close() }
    }

    @Test fun scrollContainerAllowsItsChildButNotItsEmptyBoxInBoxNoneMode() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(NativeViewTestActivity::class.java)
        lateinit var root: android.widget.FrameLayout
        lateinit var scroll: CraftNativeScrollView
        var last = ""
        try {
            scenario.onActivity { activity ->
                root = android.widget.FrameLayout(activity)
                val under = CraftNativePointerButton(activity).apply { stateListAnimator = null; elevation = 0f; translationZ = 0f; setOnClickListener { last = "under" } }
                policy(under, "auto")
                root.addView(under, ViewGroup.LayoutParams(300, 300))
                scroll = CraftNativeScrollView(activity)
                scroll.setHorizontal(false)
                val child = CraftNativePointerButton(activity).apply { setOnClickListener { last = "child" } }
                policy(child, "auto")
                scroll.content.addView(child, ViewGroup.LayoutParams(80, 44))
                root.addView(scroll, ViewGroup.LayoutParams(200, 180))
                activity.setContentView(root)
                layout(root)
                policy(scroll, "box-none", true)
                tap(root, 20f, 20f)
            }
            instrumentation.waitForIdleSync()
            scenario.onActivity { assertEquals("child", last); last = ""; tap(root, 150f, 140f) }
            instrumentation.waitForIdleSync()
            scenario.onActivity { assertEquals("under", last); last = ""; policy(scroll, "none", true); tap(root, 20f, 20f) }
            instrumentation.waitForIdleSync()
            scenario.onActivity { assertEquals("under", last) }
        } finally { scenario.close() }
    }
    @Test fun overflowingChildrenRespectClippingAndSiblingZOrder() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(NativeViewTestActivity::class.java)
        lateinit var root: CraftNativeFlexLayout
        lateinit var overlay: CraftNativeFlexLayout
        lateinit var child: CraftNativePointerButton
        lateinit var under: CraftNativePointerButton
        var last = ""
        try {
            scenario.onActivity { activity ->
                root = CraftNativeFlexLayout(activity)
                under = CraftNativePointerButton(activity).apply { stateListAnimator = null; elevation = 0f; translationZ = 0f; setOnClickListener { last = "under" } }
                child = CraftNativePointerButton(activity).apply { setOnClickListener { last = "child" } }
                overlay = CraftNativeFlexLayout(activity)
                policy(root, "auto", true); policy(under, "auto"); policy(child, "auto"); policy(overlay, "box-none", true)
                root.addView(under, ViewGroup.LayoutParams(300, 300))
                overlay.addView(child, ViewGroup.LayoutParams(80, 44))
                overlay.setChildStyle(child, JSONObject().put("width", 80).put("height", 44), 1f)
                root.addView(overlay, ViewGroup.LayoutParams(200, 0))
                activity.setContentView(root)
                layout(root)
            }
            // Keep a real, intentionally overflowing layout for each event stream.
            fun frames() { under.layout(0, 0, 300, 300); overlay.layout(0, 0, 200, 0); child.layout(10, 20, 90, 64) }
            scenario.onActivity { frames(); overlay.clipChildren = false; last = ""; tap(root, 30f, 40f) }
            instrumentation.waitForIdleSync()
            scenario.onActivity { assertEquals("child", last); frames(); overlay.clipChildren = true; last = ""; tap(root, 30f, 40f) }
            instrumentation.waitForIdleSync()
            scenario.onActivity { assertEquals("under", last); frames(); overlay.clipChildren = false; under.translationZ = 10f; last = ""; tap(root, 30f, 40f) }
            instrumentation.waitForIdleSync()
            scenario.onActivity { assertEquals("under", last) }
        } finally { scenario.close() }
    }

    @Test fun rendererMutationsResolvePropsAndStylesOnRetainedNestedListControls() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        lateinit var activity: MainActivity
        lateinit var screen: Any
        lateinit var root: View
        lateinit var child: View
        var last = ""
        fun find(view: View, id: String): View? {
            if (view.tag?.toString() == id) return view
            if (view is ViewGroup) for (index in 0 until view.childCount) find(view.getChildAt(index), id)?.let { return it }
            return null
        }
        fun patch(revision: Int, body: String) {
            MainActivity::class.java.getDeclaredMethod("applyMutation", screen.javaClass, JSONObject::class.java)
                .apply { isAccessible = true }.invoke(activity, screen, JSONObject("""{
                  "version":1,"batchId":"pointer-$revision","baseRevision":${revision - 1},"revision":$revision,
                  "operations":[{"op":"updateNode","id":"list","patch":$body}]
                }"""))
        }
        try {
            instrumentation.waitForIdleSync()
            scenario.onActivity { current ->
                activity = current
                val screens = MainActivity::class.java.getDeclaredField("screens").apply { isAccessible = true }.get(activity) as List<*>
                screen = requireNotNull(screens.last())
                screen.javaClass.getDeclaredField("active").apply { isAccessible = true }.setBoolean(screen, false)
                val document = JSONObject("""{"id":"root","type":"View","props":{"testID":"pointer-root"},"style":{"width":300,"height":300},"children":[
                  {"id":"under","type":"Button","props":{"testID":"pointer-under","title":"Under"},"style":{"position":"absolute","width":300,"height":300}},
                  {"id":"list","type":"FlatList","props":{"testID":"pointer-list","pointerEvents":"auto"},"style":{"position":"absolute","width":200,"height":180,"pointerEvents":"none"},"children":[
                    {"id":"row","type":"View","children":[{"id":"child","type":"Button","props":{"testID":"pointer-child","title":"Child"},"style":{"height":44,"width":80}}]}
                  ]}
                ]}""")
                MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, JSONObject::class.java).apply { isAccessible = true }.invoke(activity, screen, document)
            }
            instrumentation.waitForIdleSync()
            scenario.onActivity {
                root = requireNotNull(find(activity.window.decorView, "pointer-root"))
                root.requestLayout()
            }
            instrumentation.waitForIdleSync()
            fun clickChild() {
                val a = IntArray(2); val b = IntArray(2)
                child.getLocationOnScreen(a); root.getLocationOnScreen(b)
                tap(root, (a[0] - b[0] + 10).toFloat(), (a[1] - b[1] + 10).toFloat())
            }
            scenario.onActivity {
                child = requireNotNull(find(root, "pointer-child"))
                child.setOnClickListener { last = "child" }
                requireNotNull(find(root, "pointer-under")).apply { stateListAnimator = null; elevation = 0f; translationZ = 0f; setOnClickListener { last = "under" } }
                clickChild()
            }
            instrumentation.waitForIdleSync()
            scenario.onActivity { assertEquals("child", last); patch(1, """{"props":{"pointerEvents":null}}"""); last = ""; clickChild() }
            instrumentation.waitForIdleSync()
            scenario.onActivity { assertEquals("under", last); patch(2, """{"style":{"pointerEvents":null}}"""); child.setOnClickListener { last = "child" }; last = ""; clickChild() }
            instrumentation.waitForIdleSync()
            scenario.onActivity { assertEquals("child", last); assertTrue(child === find(root, "pointer-child")) }
        } finally { scenario.close() }
    }

    @Test fun leafControlsHonorAllModesAndKeepAuthoredDisabledAndHiddenState() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(NativeViewTestActivity::class.java)
        val factories: List<(android.content.Context) -> View> = listOf(
            { CraftNativePointerButton(it) }, { CraftNativePointerTextView(it) }, { context -> Class.forName("dev.craft.navigationtest.CraftNativeTextField").getDeclaredConstructor(android.content.Context::class.java).apply { isAccessible = true }.newInstance(context) as View },
            { CraftNativePointerCheckBox(it) }, { CraftNativePointerSwitch(it) }, { CraftNativePointerSeekBar(it) },
            { CraftNativePointerSpinner(it) }, { CraftNativePointerImageView(it) }, { CraftNativePointerRadioGroup(it) },
        )
        try {
            for (factory in factories) {
                lateinit var root: android.widget.FrameLayout
                lateinit var leaf: View
                var downs = 0
                var underClicks = 0
                scenario.onActivity { activity ->
                    root = android.widget.FrameLayout(activity)
                    val under = CraftNativePointerButton(activity).apply {
                        stateListAnimator = null; elevation = 0f
                        setOnClickListener { underClicks++ }
                    }
                    policy(under, "auto")
                    root.addView(under, ViewGroup.LayoutParams(200, 120))
                    leaf = factory(activity)
                    leaf.setOnTouchListener { _, event -> if (event.actionMasked == MotionEvent.ACTION_DOWN) downs++; true }
                    root.addView(leaf, ViewGroup.LayoutParams(200, 120))
                    activity.setContentView(root)
                }
                instrumentation.waitForIdleSync()
                for (mode in listOf("none", "box-none", "box-only", "auto", null)) {
                    scenario.onActivity { policy(leaf, mode); downs = 0; underClicks = 0; tap(root, 20f, 20f) }
                    instrumentation.waitForIdleSync()
                    scenario.onActivity {
                        val passThrough = mode == "none" || mode == "box-none"
                        assertEquals(leaf.javaClass.simpleName + mode, if (passThrough) 0 else 1, downs)
                        assertEquals(leaf.javaClass.simpleName + mode, if (passThrough) 1 else 0, underClicks)
                        assertTrue(leaf.isEnabled)
                    }
                }
                scenario.onActivity { leaf.isEnabled = false; policy(leaf, "none"); policy(leaf, null); downs = 0; tap(root, 20f, 20f) }
                instrumentation.waitForIdleSync()
                scenario.onActivity {
                    assertFalse(leaf.isEnabled); assertEquals(0, downs)
                    leaf.visibility = View.GONE; underClicks = 0; tap(root, 20f, 20f)
                }
                instrumentation.waitForIdleSync()
                scenario.onActivity { assertEquals(1, underClicks); assertEquals(View.GONE, leaf.visibility) }
            }
        } finally { scenario.close() }
    }

    @Test
    fun animationNextSurfaceTransitionInterpolatesCornerRadiusAlphaAndSolidFill() {
        instrumentation.runOnMainSync {
            val container = android.widget.FrameLayout(instrumentation.targetContext)
            val pill = View(instrumentation.targetContext).apply {
                alpha = 1f
                clipToOutline = true
                background = GradientDrawable().apply {
                    setColor(Color.rgb(0, 0, 0))
                    cornerRadius = 12f
                }
            }
            container.addView(pill)

            val transition = CraftNativeSurfaceTransition()
            fun valuesFor(view: View): android.transition.TransitionValues =
                if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
                    android.transition.TransitionValues(view)
                } else {
                    @Suppress("DEPRECATION")
                    android.transition.TransitionValues().apply { this.view = view }
                }

            val startValues = valuesFor(pill)
            transition.captureStartValues(startValues)

            pill.alpha = 0.25f
            pill.background = GradientDrawable().apply {
                setColor(Color.rgb(200, 100, 50))
                cornerRadius = 36f
            }
            val endValues = valuesFor(pill)
            transition.captureEndValues(endValues)

            val animator = transition.createAnimator(container, startValues, endValues)
            assertTrue("surface transition creates an AnimatorSet for alpha, cornerRadius, and fill", animator is android.animation.AnimatorSet)
            val children = (animator as android.animation.AnimatorSet).childAnimations.map { it as android.animation.ValueAnimator }
            assertEquals(3, children.size)
            // Initial frame starts at old values, not snapped to end values.
            assertEquals(1f, pill.alpha, 0.001f)
            assertEquals(12f, CraftNativeSurfaceTransition.extractCornerRadii(pill.background)!![0], 0.1f)
            assertEquals(Color.rgb(0, 0, 0), CraftNativeSurfaceTransition.solidFillColor(pill.background))
            // Midpoint interpolates smoothly.
            children.forEach { it.setCurrentFraction(0.5f) }
            assertEquals(0.625f, pill.alpha, 0.02f)
            assertEquals(24f, CraftNativeSurfaceTransition.extractCornerRadii(pill.background)!![0], 0.5f)
            val midColor = CraftNativeSurfaceTransition.solidFillColor(pill.background)!!
            assertTrue("midpoint fill color interpolates between start and end", midColor != Color.rgb(0, 0, 0) && midColor != Color.rgb(200, 100, 50))
            // Completion restores exact final values.
            children.forEach { it.end() }
            assertEquals(0.25f, pill.alpha, 0.001f)
            assertEquals(36f, CraftNativeSurfaceTransition.extractCornerRadii(pill.background)!![0], 0.1f)
            assertEquals(Color.rgb(200, 100, 50), CraftNativeSurfaceTransition.solidFillColor(pill.background))

            // Visibility transitions stay owned by Fade() rather than double-fading alpha.
            val hiddenStart = valuesFor(pill)
            transition.captureStartValues(hiddenStart)
            pill.visibility = View.GONE
            pill.alpha = 1f
            val hiddenEnd = valuesFor(pill)
            transition.captureEndValues(hiddenEnd)
            assertNull("visibility change must not spawn a duplicate alpha animator", transition.createAnimator(container, hiddenStart, hiddenEnd))
        }
    }

    @Test
    fun svgStrokeDashoffsetAndMultiStageKeyframesAnimateSmoothly() {
        instrumentation.runOnMainSync {
            val ctx = instrumentation.targetContext
            val container = android.widget.FrameLayout(ctx)
            val svg = CraftNativeSvgView(ctx)
            fun svgDoc(dashArray: Any = "120 120", dashOffset: Float = 120f): JSONObject = JSONObject().apply {
                put("type", "Svg")
                put("props", JSONObject().apply { put("viewBox", JSONArray(listOf(0, 0, 48, 48))) })
                put("children", JSONArray().put(JSONObject().apply {
                    put("id", "ring")
                    put("type", "Path")
                    put("props", JSONObject().apply {
                        put("geometry", JSONArray(listOf(0, 4, 24, 1, 44, 24)))
                        put("fill", "none")
                        put("stroke", "#2563eb")
                        put("strokeWidth", 4)
                        put("strokeDasharray", dashArray)
                        put("strokeDashoffset", dashOffset.toDouble())
                    })
                }))
            }
            container.addView(svg)
            svg.drawing = svgDoc("120 120", 120f)
            assertEquals(120f, svg.currentStrokeDashoffsets()["ring"] ?: -1f, 0.01f)

            // CraftNativeSurfaceTransition animates staying SVG strokeDashoffset smoothly.
            val transition = CraftNativeSurfaceTransition()
            fun valuesFor(view: View): android.transition.TransitionValues =
                if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
                    android.transition.TransitionValues(view)
                } else {
                    @Suppress("DEPRECATION")
                    android.transition.TransitionValues().apply { this.view = view }
                }
            val startValues = valuesFor(svg)
            transition.captureStartValues(startValues)
            svg.drawing = svgDoc("120 120", 0f)
            val endValues = valuesFor(svg)
            transition.captureEndValues(endValues)
            val strokeAnim = transition.createAnimator(container, startValues, endValues) as? android.animation.ValueAnimator
            assertTrue("surface transition creates a ValueAnimator for changed SVG strokeDashoffset", strokeAnim != null)
            strokeAnim!!.setCurrentFraction(0.5f)
            assertEquals(60f, svg.effectiveStrokeDashoffset("ring", 0f), 0.5f)
            strokeAnim.end()
            assertNull("transition completion clears temporary strokeDashoffset map", svg.transitionFromDashoffsets)

            // Targeted multi-stage keyframes animate scale, alpha, cornerRadius, and SVG strokeDashoffset.
            val pill = View(ctx).apply {
                background = android.graphics.drawable.GradientDrawable().apply {
                    setColor(Color.BLACK)
                    cornerRadius = 8f
                }
            }
            val pillSpec = CraftNativeAnimationSpec.parse(JSONObject().apply {
                put("duration", 0.45)
                put("curve", "easeInOut")
                put("target", "heart")
                put("keyframes", JSONArray()
                    .put(JSONObject().apply { put("offset", 0.0); put("scale", 0.72); put("opacity", 0.5); put("cornerRadius", 8) })
                    .put(JSONObject().apply { put("offset", 0.5); put("scale", 1.24); put("opacity", 1.0); put("cornerRadius", 20) })
                    .put(JSONObject().apply { put("offset", 1.0); put("scale", 1.0); put("opacity", 1.0); put("cornerRadius", 16) }))
            })
            val pillAnim = CraftNativeSurfaceTransition.createKeyframeAnimator(pill, pillSpec, 1f)
            assertTrue("multi-stage keyframes create an AnimatorSet for transform/alpha/cornerRadius", pillAnim is android.animation.AnimatorSet)
            val subAnims = (pillAnim as android.animation.AnimatorSet).childAnimations.map { it as android.animation.ValueAnimator }
            subAnims.forEach { it.setCurrentFraction(0.5f) }
            assertEquals(1.24f, pill.scaleX, 0.05f)
            assertEquals(1.24f, pill.scaleY, 0.05f)
            assertEquals(20f, CraftNativeSurfaceTransition.extractCornerRadii(pill.background)!![0], 0.5f)
            subAnims.forEach { it.end() }

            val svgSpec = CraftNativeAnimationSpec.parse(JSONObject().apply {
                put("duration", 0.4)
                put("curve", "linear")
                put("target", "ring")
                put("keyframes", JSONArray()
                    .put(JSONObject().apply { put("offset", 0.0); put("strokeDashoffset", 100) })
                    .put(JSONObject().apply { put("offset", 0.5); put("strokeDashoffset", 20) })
                    .put(JSONObject().apply { put("offset", 1.0); put("strokeDashoffset", 0) }))
            })
            val svgKeyAnim = CraftNativeSurfaceTransition.createKeyframeAnimator(svg, svgSpec, 1f) as? android.animation.ValueAnimator
            assertTrue("multi-stage SVG keyframes create a ValueAnimator", svgKeyAnim != null)
            svgKeyAnim!!.setCurrentFraction(0.5f)
            assertEquals(20f, svg.effectiveStrokeDashoffset("ring", 0f), 0.5f)
            svgKeyAnim.setCurrentFraction(0.75f)
            assertEquals(10f, svg.effectiveStrokeDashoffset("ring", 0f), 0.5f)
            svgKeyAnim.end()
            assertNull("SVG keyframe completion clears temporary keyframe list", svg.transitionKeyframeDashoffsets)
        }
    }

    @Test
    fun transformOriginUpdatesPivotAcrossLayoutsAndPerspectiveScalesCameraDistance() {
        instrumentation.runOnMainSync {
            val view = View(instrumentation.targetContext)
            val density = view.resources.displayMetrics.density
            view.layout(0, 0, 200, 80)

            // Keyword swap ("top right" -> X=100%, Y=0%) resolves against laid-out bounds.
            CraftNativeTransformOrigins.apply(view, CraftNativeTransformOrigin.parse("top right"))
            assertEquals(200f, view.pivotX, 0.5f)
            assertEquals(0f, view.pivotY, 0.5f)

            // Layout resize re-syncs pivot automatically via OnLayoutChangeListener.
            view.layout(0, 0, 300, 120)
            assertEquals(300f, view.pivotX, 0.5f)
            assertEquals(0f, view.pivotY, 0.5f)

            // Percentage and dp/px offsets plus tuple syntax resolve accurately.
            CraftNativeTransformOrigins.apply(view, CraftNativeTransformOrigin.parse("25% 75%"))
            assertEquals(75f, view.pivotX, 0.5f)
            assertEquals(90f, view.pivotY, 0.5f)

            CraftNativeTransformOrigins.apply(view, CraftNativeTransformOrigin.parse("20px 10px"))
            assertEquals(20f * density, view.pivotX, 0.5f)
            assertEquals(10f * density, view.pivotY, 0.5f)

            CraftNativeTransformOrigins.apply(view, CraftNativeTransformOrigin.parse(org.json.JSONArray().put(16).put("bottom")))
            assertEquals(16f * density, view.pivotX, 0.5f)
            assertEquals(120f, view.pivotY, 0.5f)

            // Removing transformOrigin restores center pivot and detaches custom listener.
            CraftNativeTransformOrigins.apply(view, CraftNativeTransformOrigin.parse(null))
            assertEquals(150f, view.pivotX, 0.5f)
            assertEquals(60f, view.pivotY, 0.5f)

            // Perspective maps to density-scaled cameraDistance; inline transform entry overrides top-level.
            CraftNativeTransformOrigins.applyPerspective(view, org.json.JSONObject().put("perspective", 800))
            assertEquals(800f * density, view.cameraDistance, 1f)

            val inline = org.json.JSONObject()
                .put("perspective", 800)
                .put("transform", org.json.JSONArray().put(org.json.JSONObject().put("perspective", 500)))
            CraftNativeTransformOrigins.applyPerspective(view, inline)
            assertEquals(500f * density, view.cameraDistance, 1f)

            // Invalid/non-positive perspective restores Android's default cameraDistance (1280 * density).
            CraftNativeTransformOrigins.applyPerspective(view, org.json.JSONObject().put("perspective", -100))
            assertEquals(1280f * density, view.cameraDistance, 1f)
        }
    }

    @Test
    fun polishControlsSupportSolidSwitchSquashGradientShimmerAndHoldToConfirm() {
        instrumentation.runOnMainSync {
            val ctx = instrumentation.targetContext

            // 1. Solid switch thumb squash & underdamped spring parity (#667).
            val toggle = CraftNativeSolidSwitch(ctx)
            toggle.measure(
                View.MeasureSpec.makeMeasureSpec(200, View.MeasureSpec.AT_MOST),
                View.MeasureSpec.makeMeasureSpec(100, View.MeasureSpec.AT_MOST),
            )
            toggle.layout(0, 0, toggle.measuredWidth, toggle.measuredHeight)
            val restingOff = toggle.computedThumbRect(position = 0f, squash = 0f)
            val squashedOff = toggle.computedThumbRect(position = 0f, squash = 1f)
            assertTrue("thumb widens while pressed (off)", squashedOff.width() > restingOff.width() * 1.15f)
            assertEquals(restingOff.left, squashedOff.left, 0.5f)
            val restingOn = toggle.computedThumbRect(position = 1f, squash = 0f)
            val squashedOn = toggle.computedThumbRect(position = 1f, squash = 1f)
            assertTrue("thumb widens toward destination while pressed (on)", squashedOn.width() > restingOn.width() * 1.15f)
            assertEquals(restingOn.right, squashedOn.right, 0.5f)
            assertTrue("spring overshoots slightly before settling at 1.0", CraftNativeSolidSwitch.spring(0.32) > 1.0)
            assertEquals(1.0, CraftNativeSolidSwitch.spring(1.0), 0.0001)
            var toggledTo: Boolean? = null
            toggle.onCheckedChangeListener = { toggledTo = it }
            toggle.performClick()
            assertEquals(true, toggle.isChecked)
            assertEquals(true, toggledTo)

            // 2. Gradient skeleton shimmer drawable respects Reduce Motion flag (#667).
            val skeleton = View(ctx).apply {
                background = GradientDrawable().apply { cornerRadius = 12f }
                layout(0, 0, 200, 32)
            }
            val shimmer = CraftNativeShimmerDrawable(skeleton)
            shimmer.attach()
            shimmer.syncRunning(animatorsEnabled = false)
            assertFalse("shimmer must pause when animators are disabled", shimmer.isRunning())
            shimmer.detach()

            // 3. Hold-to-confirm advances progress, cancels outside touch slop, and confirms at 100% (#667).
            val holdButton = View(ctx).apply { layout(0, 0, 160, 48) }
            var completed = 0
            var cancelled = 0
            val hold = CraftNativeHoldConfirmController(holdButton)
            hold.configure(
                radial = false,
                durationMs = 400L,
                tintColor = Color.argb(80, 34, 197, 94),
                haptic = false,
                onComplete = { completed += 1 },
                onCancel = { cancelled += 1 },
            )
            hold.beginHold(80f, 24f)
            hold.advanceFractionForTest(0.5f)
            assertEquals(0.5f, hold.progress, 0.05f)
            // Drag outside bounds + touch slop cancels hold and notifies onCancel.
            hold.moveHold(80f, 300f)
            assertEquals(1, cancelled)
            assertEquals(0, completed)

            // Completing the hold fires onComplete once and suppresses click.
            hold.beginHold(80f, 24f)
            hold.advanceFractionForTest(1.0f)
            assertEquals(1, completed)
            assertTrue(hold.confirmed)
            hold.endHold()
            assertEquals(1, cancelled)
            hold.detach()
        }
    }

}

@RunWith(AndroidJUnit4::class)
class NativeImageGeometryTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    private fun rect(image: ImageView): android.graphics.RectF {
        val result = android.graphics.RectF(0f, 0f, image.drawable.intrinsicWidth.toFloat(), image.drawable.intrinsicHeight.toFloat())
        image.imageMatrix.mapRect(result)
        return result
    }

    @Test fun explicitFitUsesIntrinsicSizeAndRecomputesOnLoadAndLayout() {
        instrumentation.runOnMainSync {
            val image = CraftNativePointerImageView(instrumentation.targetContext)
            image.layout(0, 0, 100, 100)
            image.configureObjectGeometry(JSONObject().put("objectFit", "scale-down").put("objectPosition", "right bottom"), JSONObject())
            val bitmap = Bitmap.createBitmap(20, 10, Bitmap.Config.ARGB_8888).apply { density = Bitmap.DENSITY_NONE; eraseColor(Color.RED) }
            image.setImageBitmap(bitmap)
            assertEquals(android.graphics.RectF(80f, 90f, 100f, 100f), rect(image))
            val drawable = image.drawable
            image.configureObjectGeometry(JSONObject().put("objectFit", "contain").put("objectPosition", "top left"), JSONObject())
            assertEquals(android.graphics.RectF(0f, 0f, 100f, 50f), rect(image))
            assertTrue(drawable === image.drawable)
            image.configureObjectGeometry(JSONObject().put("objectFit", "scale-down").put("objectPosition", "25% 75%"), JSONObject())
            assertEquals(android.graphics.RectF(20f, 67.5f, 40f, 77.5f), rect(image))
            image.layout(0, 0, 10, 10)
            assertEquals(android.graphics.RectF(0f, 3.75f, 10f, 8.75f), rect(image))
            assertTrue(image.cropToPadding)
        }
    }

    /**
     * A position does not choose a fit (#532). `object-cover` reaches the
     * host as `resizeMode: "cover"` with no objectFit; with a position beside
     * it the image was drawn as "fill", squashed into its box.
     */
    @Test fun aPositionAloneKeepsTheFitTheResizeModeAskedFor() {
        instrumentation.runOnMainSync {
            val image = CraftNativePointerImageView(instrumentation.targetContext)
            image.layout(0, 0, 100, 100)
            // Twice as tall as its box is wide: cover fills the width and crops the height.
            image.setImageBitmap(Bitmap.createBitmap(100, 200, Bitmap.Config.ARGB_8888).apply { density = Bitmap.DENSITY_NONE })
            fun position(value: String) = JSONObject().put("objectPosition", value)
            fun mode(value: String) = JSONObject().put("resizeMode", value)
            // A quarter, which a Float holds exactly.
            image.configureObjectGeometry(position("center 25%"), mode("cover"))
            assertEquals("cover, cropped a quarter of the way down", android.graphics.RectF(0f, -25f, 100f, 175f), rect(image))
            // The mode may be a prop, and the position a style.
            image.configureObjectGeometry(mode("cover"), position("center 25%"))
            assertEquals(android.graphics.RectF(0f, -25f, 100f, 175f), rect(image))
            image.configureObjectGeometry(position("right top"), mode("contain"))
            assertEquals("contain, at the right", android.graphics.RectF(50f, 0f, 100f, 100f), rect(image))
            image.configureObjectGeometry(position("left top"), mode("center"))
            assertEquals("center keeps the intrinsic size", android.graphics.RectF(0f, 0f, 100f, 200f), rect(image))
            image.configureObjectGeometry(position("left top"), mode("stretch"))
            assertEquals("stretch fills", android.graphics.RectF(0f, 0f, 100f, 100f), rect(image))
            // No mode at all: fill, as it was.
            image.configureObjectGeometry(position("left top"), JSONObject())
            assertEquals(android.graphics.RectF(0f, 0f, 100f, 100f), rect(image))
            // An objectFit still decides, whatever the mode.
            image.configureObjectGeometry(position("left top").put("objectFit", "contain"), mode("cover"))
            assertEquals(android.graphics.RectF(0f, 0f, 50f, 100f), rect(image))
        }
    }

    @Test fun coverAndPositionRespectCroppingPrecedenceAndReset() {
        instrumentation.runOnMainSync {
            val image = CraftNativePointerImageView(instrumentation.targetContext)
            image.layout(0, 0, 100, 100)
            image.setImageBitmap(Bitmap.createBitmap(200, 100, Bitmap.Config.ARGB_8888).apply { density = Bitmap.DENSITY_NONE })
            val style = JSONObject().put("objectFit", "contain").put("objectPosition", "bottom")
            image.configureObjectGeometry(JSONObject().put("objectFit", "cover").put("objectPosition", "right top"), style)
            assertEquals(android.graphics.RectF(-100f, 0f, 100f, 100f), rect(image))
            image.configureObjectGeometry(JSONObject().put("objectFit", JSONObject.NULL).put("objectPosition", JSONObject.NULL), style)
            assertEquals(android.graphics.RectF(0f, 50f, 100f, 100f), rect(image))
            image.configureObjectGeometry(JSONObject().put("objectFit", "scale-down").put("objectPosition", "invalid"), JSONObject())
            assertEquals(android.graphics.RectF(0f, 25f, 100f, 75f), rect(image))
            image.configureObjectGeometry(JSONObject().put("objectFit", "invalid"), JSONObject())
            assertEquals(android.graphics.RectF(0f, 0f, 100f, 100f), rect(image))
            // The renderer restores the legacy mode before applying the optional contract.
            image.scaleType = ImageView.ScaleType.CENTER_INSIDE
            image.configureObjectGeometry(JSONObject(), JSONObject())
            assertEquals(ImageView.ScaleType.CENTER_INSIDE, image.scaleType)
            assertFalse(image.cropToPadding)
        }
    }

    @Test fun rendererRetainsImageAndBackgroundDuringLiveFitAndSourceChanges() {
        val scenario = androidx.test.core.app.ActivityScenario.launch(MainActivity::class.java)
        fun find(view: View, id: String): View? {
            if (view.tag?.toString() == id) return view
            if (view is ViewGroup) for (index in 0 until view.childCount) find(view.getChildAt(index), id)?.let { return it }
            return null
        }
        fun source(width: Int, height: Int): String {
            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.BLUE) }
            val bytes = java.io.ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, bytes); bitmap.recycle()
            return "data:image/png;base64," + android.util.Base64.encodeToString(bytes.toByteArray(), android.util.Base64.NO_WRAP)
        }
        try {
            instrumentation.waitForIdleSync()
            scenario.onActivity { activity ->
                val screens = MainActivity::class.java.getDeclaredField("screens").apply { isAccessible = true }.get(activity) as List<*>
                val screen = requireNotNull(screens.last())
                screen.javaClass.getDeclaredField("active").apply { isAccessible = true }.setBoolean(screen, false)
                val render = MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, JSONObject::class.java).apply { isAccessible = true }
                val mutate = MainActivity::class.java.getDeclaredMethod("applyMutation", screen.javaClass, JSONObject::class.java).apply { isAccessible = true }
                for (type in listOf("Image", "ImageBackground")) {
                    val initial = source(20, 10)
                    val document = JSONObject().put("id", "photo").put("type", type)
                        .put("props", JSONObject().put("testID", "image-geometry").put("source", initial).put("objectFit", "scale-down"))
                        .put("style", JSONObject().put("width", 100).put("height", 100))
                    render.invoke(activity, screen, document)
                    val root = requireNotNull(find(activity.window.decorView, "image-geometry"))
                    val image = if (root is ImageView) root else (root as ViewGroup).getChildAt(0) as ImageView
                    image.layout(0, 0, 100, 100)
                    val drawable = image.drawable
                    val bitmap = (drawable as android.graphics.drawable.BitmapDrawable).bitmap
                    var revision = 0
                    fun patch(props: JSONObject) {
                        val next = revision + 1
                        mutate.invoke(activity, screen, JSONObject().put("version", 1).put("batchId", "$type-$next")
                            .put("baseRevision", revision).put("revision", next).put("operations", JSONArray().put(JSONObject()
                                .put("op", "updateNode").put("id", "photo").put("patch", JSONObject().put("props", props)))))
                        revision = next
                        image.layout(0, 0, 100, 100)
                    }
                    patch(JSONObject().put("objectFit", "cover").put("objectPosition", "right"))
                    assertTrue(root === find(activity.window.decorView, "image-geometry"))
                    assertTrue(drawable === image.drawable)
                    assertTrue(bitmap === (image.drawable as android.graphics.drawable.BitmapDrawable).bitmap)
                    assertEquals(android.graphics.RectF(-100f, 0f, 100f, 100f), rect(image))
                    patch(JSONObject().put("source", source(10, 20)).put("objectFit", "contain"))
                    assertEquals(android.graphics.RectF(50f, 0f, 100f, 100f), rect(image))
                    patch(JSONObject().put("objectFit", JSONObject.NULL).put("objectPosition", JSONObject.NULL))
                    assertEquals(ImageView.ScaleType.CENTER_INSIDE, image.scaleType)
                    render.invoke(activity, screen, JSONObject().put("id", "empty").put("type", "View"))
                    render.invoke(activity, screen, document)
                    val remounted = requireNotNull(find(activity.window.decorView, "image-geometry"))
                    assertFalse(root === remounted)
                    val remountedImage = if (remounted is ImageView) remounted else (remounted as ViewGroup).getChildAt(0) as ImageView
                    remountedImage.layout(0, 0, 100, 100)
                    assertEquals(ImageView.ScaleType.MATRIX, remountedImage.scaleType)
                    assertTrue(rect(remountedImage).width() <= 100f)
                    assertEquals(2f, rect(remountedImage).width() / rect(remountedImage).height(), 0.001f)
                }
            }
        } finally { scenario.close() }
    }

    @Test
    fun panAndPointerMoveTrackTranslationVelocityCoordinatesAndAxisCoexistence() {
        instrumentation.runOnMainSync {
            val ctx = instrumentation.targetContext
            val density = ctx.resources.displayMetrics.density
            val card = CraftNativeFlexLayout(ctx)
            val widthPx = (200 * density).roundToInt()
            val heightPx = (100 * density).roundToInt()
            card.measure(
                View.MeasureSpec.makeMeasureSpec(widthPx, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(heightPx, View.MeasureSpec.EXACTLY),
            )
            card.layout(0, 0, widthPx, heightPx)

            // 1. Horizontal pan axis rejects vertical drags and emits began/changed/ended with velocity on horizontal drags (#666).
            val panEvents = mutableListOf<JSONObject>()
            val pan = CraftNativePans.getOrCreate(card)
            pan.configure("horizontal") { panEvents.add(it) }
            assertTrue(CraftNativePans.acceptsHorizontal(card))

            val t0 = SystemClock.uptimeMillis()
            fun touch(downTime: Long, eventTime: Long, action: Int, xDp: Float, yDp: Float): MotionEvent =
                MotionEvent.obtain(downTime, eventTime, action, xDp * density, yDp * density, 0)

            // Vertical drag is ignored when panAxis == "horizontal".
            listOf(
                touch(t0, t0, MotionEvent.ACTION_DOWN, 50f, 20f),
                touch(t0, t0 + 20, MotionEvent.ACTION_MOVE, 52f, 80f),
                touch(t0, t0 + 40, MotionEvent.ACTION_UP, 52f, 80f),
            ).forEach { ev ->
                try { pan.onTouch(ev) } finally { ev.recycle() }
            }
            assertTrue("horizontal panAxis must ignore vertical drags", panEvents.isEmpty())

            // Horizontal drag emits began -> changed -> ended with positive dp translation and velocity.
            val t1 = t0 + 200
            listOf(
                touch(t1, t1, MotionEvent.ACTION_DOWN, 40f, 50f),
                touch(t1, t1 + 20, MotionEvent.ACTION_MOVE, 80f, 52f),
                touch(t1, t1 + 40, MotionEvent.ACTION_MOVE, 130f, 54f),
                touch(t1, t1 + 60, MotionEvent.ACTION_UP, 150f, 54f),
            ).forEach { ev ->
                try { pan.onTouch(ev) } finally { ev.recycle() }
            }
            assertEquals(3, panEvents.size)
            assertEquals("began", panEvents[0].getString("state"))
            assertEquals("changed", panEvents[1].getString("state"))
            assertEquals("ended", panEvents[2].getString("state"))
            assertEquals(90.0, panEvents[1].getDouble("translationX"), 2.0)
            assertTrue("expected positive horizontal velocity", panEvents[1].getDouble("velocityX") > 100.0)
            assertEquals(0.65, panEvents[1].getDouble("normalizedX"), 0.05)

            // 2. Hover enter/move/exit and continuous touch pointer-move report local + normalized coordinates (#666).
            val hoverChanges = mutableListOf<JSONObject>()
            val hoverMoves = mutableListOf<JSONObject>()
            val pointerMoves = mutableListOf<JSONObject>()
            val tracker = CraftNativePointerTrackers.getOrCreate(card)
            tracker.onHoverChange = { hoverChanges.add(it) }
            tracker.onHoverMove = { hoverMoves.add(it) }
            tracker.onPointerMove = { pointerMoves.add(it) }
            tracker.attach()

            val t2 = t1 + 200
            listOf(
                touch(t2, t2, MotionEvent.ACTION_HOVER_ENTER, 50f, 25f),
                touch(t2, t2 + 16, MotionEvent.ACTION_HOVER_MOVE, 150f, 75f),
                touch(t2, t2 + 32, MotionEvent.ACTION_HOVER_EXIT, 200f, 100f),
            ).forEach { ev ->
                try { tracker.handleHover(ev) } finally { ev.recycle() }
            }
            assertEquals(2, hoverChanges.size)
            assertTrue(hoverChanges[0].getBoolean("hovered"))
            assertFalse(hoverChanges[1].getBoolean("hovered"))
            assertEquals(0.25, hoverChanges[0].getDouble("normalizedX"), 0.02)
            assertEquals(3, hoverMoves.size)
            assertEquals("changed", hoverMoves[1].getString("state"))
            assertEquals(150.0, hoverMoves[1].getDouble("x"), 1.0)
            assertEquals(75.0, hoverMoves[1].getDouble("y"), 1.0)
            assertEquals(0.75, hoverMoves[1].getDouble("normalizedX"), 0.02)
            assertEquals(0.75, hoverMoves[1].getDouble("normalizedY"), 0.02)

            pointerMoves.clear()
            val t3 = t2 + 100
            listOf(
                touch(t3, t3, MotionEvent.ACTION_DOWN, 100f, 50f),
                touch(t3, t3 + 16, MotionEvent.ACTION_MOVE, 140f, 25f),
                touch(t3, t3 + 32, MotionEvent.ACTION_UP, 140f, 25f),
            ).forEach { ev ->
                try { tracker.observeTouch(ev) } finally { ev.recycle() }
            }
            assertEquals(3, pointerMoves.size)
            assertEquals("began", pointerMoves[0].getString("state"))
            assertEquals(0.5, pointerMoves[0].getDouble("normalizedX"), 0.02)
            assertEquals("changed", pointerMoves[1].getString("state"))
            assertEquals("ended", pointerMoves[2].getString("state"))

            CraftNativePans.remove(card)
            CraftNativePointerTrackers.remove(card)
            assertNull(CraftNativePans.get(card))
            assertNull(CraftNativePointerTrackers.get(card))
        }
    }
}
