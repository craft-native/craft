package dev.craft.navigationtest

import android.os.Build
import android.os.SystemClock
import android.text.Spanned
import android.text.TextPaint
import android.text.method.LinkMovementMethod
import android.text.style.CharacterStyle
import android.text.style.URLSpan
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** One `Text` drawn in several styles, by the activity's own renderer. */
@RunWith(AndroidJUnit4::class)
class NativeTextSpansTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    private fun find(view: View, id: String): View? {
        if (view.tag?.toString() == id) return view
        if (view is ViewGroup) for (index in 0 until view.childCount) find(view.getChildAt(index), id)?.let { return it }
        return null
    }

    private fun document(props: String) = JSONObject("""
        {"type":"View","style":{"width":320,"height":480},"children":[
          {"type":"Text","props":{"key":"subject"$props},"style":{"fontSize":16,"color":"#112233"},"children":["Plain words"]}
        ]}
    """)

    /** What the text at `word` is painted with. */
    private fun paint(view: TextView, word: String): TextPaint {
        val text = view.text as Spanned
        val at = text.indexOf(word)
        assertTrue("no $word in $text", at >= 0)
        return TextPaint(view.paint).also { paint ->
            paint.color = view.currentTextColor
            text.getSpans(at, at + word.length, CharacterStyle::class.java).forEach { it.updateDrawState(paint) }
        }
    }

    @Test
    fun drawsEachSpanInItsOwnStyleAndReturnsToPlainText() {
        val scenario = ActivityScenario.launch(MainActivity::class.java)
        try {
            lateinit var activity: MainActivity
            scenario.onActivity { activity = it }
            val deadline = SystemClock.uptimeMillis() + 15_000
            var ready = false
            while (!ready && SystemClock.uptimeMillis() < deadline) {
                instrumentation.runOnMainSync { ready = find(activity.window.decorView, "navigation-home-state") != null }
                if (!ready) SystemClock.sleep(100)
            }
            check(ready) { "the fixture's home screen did not mount" }
            instrumentation.runOnMainSync {
                val screen = requireNotNull((MainActivity::class.java.getDeclaredField("screens")
                    .apply { isAccessible = true }.get(activity) as List<*>).last())
                val render = MainActivity::class.java.getDeclaredMethod("render", screen.javaClass, JSONObject::class.java)
                    .apply { isAccessible = true }
                val draw = { props: String ->
                    render.invoke(activity, screen, document(props))
                    find(activity.window.decorView, "subject") as TextView
                }

                val spans = ""","spans":[{"text":"Run "},{"text":"loud","fontWeight":"700"},{"text":" and "},{"text":"code","fontFamily":"monospace","color":"#ff0000"},
                    {"text":" then "},{"text":"gone","textDecorationLine":"line-through"},{"text":" "},{"text":"docs","href":"https://example.com/a"},{"text":" "},{"text":"bad","href":"file:///etc/hosts"}]"""
                val view = draw(spans + ""","selectable":true""")
                assertEquals("Run loud and code then gone docs bad", view.text.toString())
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    assertEquals(400, paint(view, "Run").typeface.weight)
                    assertEquals(700, paint(view, "loud").typeface.weight)
                }
                assertEquals(0xFF112233.toInt(), paint(view, "loud").color)
                assertEquals(0xFFFF0000.toInt(), paint(view, "code").color)
                assertTrue(paint(view, "code").typeface != paint(view, "Run").typeface)
                assertTrue(paint(view, "gone").isStrikeThruText)
                assertFalse(paint(view, "Run").isStrikeThruText)
                val text = view.text as Spanned
                assertEquals(listOf("https://example.com/a"), text.getSpans(0, text.length, URLSpan::class.java).map { it.url })
                assertTrue(view.movementMethod is LinkMovementMethod)
                assertTrue(view.isTextSelectable)

                assertEquals("a null b", draw(""","spans":[{"text":"a"},{"text":" "},{"text":"null","fontFamily":"monospace"},{"text":" b"},{"text":null}]""").text.toString())

                val plain = draw(""","selectable":true""")
                assertEquals("Plain words", plain.text.toString())
                assertFalse(plain.movementMethod is LinkMovementMethod)
                assertTrue(plain.isTextSelectable)
                assertEquals("Plain words", draw(""","spans":[]""").text.toString())
                assertEquals("Plain words", draw(""","spans":"nonsense"""").text.toString())
            }
        }
        finally { scenario.close() }
    }
}
