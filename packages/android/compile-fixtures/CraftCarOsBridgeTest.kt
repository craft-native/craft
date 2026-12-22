package {{PACKAGE_NAME}}

import android.app.Activity
import android.content.Context
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CraftCarOsBridgeTest {
    @After
    fun tearDown() {
        CraftBridgeExtensionRegistry.clear()
    }

    @Test
    fun bridgeExtensionRegistrySupportsRegistrationLifecycle() {
        val events = mutableListOf<Pair<String, String>>()
        val host = object : CraftBridgeExtensionHost {
            override val activity: Activity
                get() = throw UnsupportedOperationException("Unit test host has no Activity")
            override val context: Context
                get() = throw UnsupportedOperationException("Unit test host has no Context")

            override fun emitEvent(eventName: String, payload: JSONObject) {
                emitEvent(eventName, payload.toString())
            }

            override fun emitEvent(eventName: String, payloadJson: String) {
                events.add(eventName to payloadJson)
            }
        }

        val module = object : CraftBridgeExtension {
            override val name: String = "unitTelemetry"
            var attached = false

            override fun onAttach(host: CraftBridgeExtensionHost) {
                attached = true
            }

            override fun handleAction(action: String, payload: JSONObject, host: CraftBridgeExtensionHost): String? {
                if (action == "ping") {
                    host.emitEvent("caros:ping", JSONObject().put("source", payload.optString("source", "test")))
                    return JSONObject().put("pong", true).toString()
                }
                return null
            }
        }

        CraftBridgeExtensionRegistry.register(module)
        assertEquals(listOf("unitTelemetry"), CraftBridgeExtensionRegistry.registeredNames())

        val snapshot = CraftBridgeExtensionRegistry.snapshot()
        assertEquals(1, snapshot.size)
        snapshot[0].onAttach(host)
        assertTrue(module.attached)

        val response = JSONObject(snapshot[0].handleAction("ping", JSONObject().put("source", "headunit"), host)!!)
        assertTrue(response.getBoolean("pong"))
        assertEquals(1, events.size)
        assertEquals("caros:ping", events[0].first)

        CraftBridgeExtensionRegistry.unregister("unitTelemetry")
        assertTrue(CraftBridgeExtensionRegistry.snapshot().isEmpty())
    }

    @Test
    fun generatedExtensionsExposeValidNonBlankModuleNames() {
        val generated = CraftBridgeExtensionsGenerated.create()
        for (extension in generated) {
            assertTrue("Extension name must not be blank", extension.name.isNotBlank())
        }
    }
}
