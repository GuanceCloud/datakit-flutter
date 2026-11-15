package com.ft.sdk.flutter.tests

import com.ft.sdk.FTRUMConfigManager
import com.ft.sdk.FTSdk
import com.ft.sdk.flutter.FTMobileAgentFlutter
import com.ft.sdk.garble.FTHttpConfigManager
import com.ft.sdk.garble.bean.RemoteConfigBean
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

class NativeAdaptationTest {
    private val plugin = FTMobileAgentFlutter()

    @Before fun prepare() { FTSdk.shutDown() }
    @After fun cleanup() { FTSdk.shutDown() }

    private fun invoke(method: String, arguments: Map<String, Any?>) {
        var completed = false
        plugin.onMethodCall(MethodCall(method, arguments), object : MethodChannel.Result {
            override fun success(result: Any?) { completed = true }
            override fun error(code: String, message: String?, details: Any?) { fail("$code: $message") }
            override fun notImplemented() { fail("Not implemented: $method") }
        })
        assertTrue(completed)
    }

    @Test fun endpointlessInitializationAndBaseHostPrecedence() {
        invoke("ftConfig", mapOf("autoSync" to false, "allowWebViewHost" to emptyList<String>()))
        assertNotNull(FTSdk.get())
        assertArrayEquals(emptyArray<String>(), FTSdk.get().baseConfig.allowWebViewHost)
        invoke("ftRumConfig", mapOf("rumAppId" to "app", "allowWebViewHost" to listOf("legacy.example.com")))
        assertArrayEquals(emptyArray<String>(), FTSdk.get().baseConfig.allowWebViewHost)
        invoke("ftSetDatakitUrl", mapOf("datakitUrl" to "https://intake.example.com"))
        // Endpoint setters update the live HTTP configuration, not the initialization snapshot.
        assertEquals("https://intake.example.com", FTHttpConfigManager.get().datakitUrl)
    }

    @Test fun fractionalPercentagesAndDeviceMetricsBitmask() {
        invoke("ftConfig", mapOf("autoSync" to false))
        invoke("ftRumConfig", mapOf("rumAppId" to "app", "sampleRate" to 0.9,
            "sessionSamplingRate" to 12.5, "sessionOnErrorSampleRate" to 0.8,
            "sessionOnErrorSamplingRate" to 0.0, "deviceMetricsMonitorType" to 12))
        val config = FTRUMConfigManager.get().config
        assertEquals(12.5, config.sessionSamplingRate.toDouble(), 0.0)
        assertEquals(0.0, config.sessionOnErrorSamplingRate.toDouble(), 0.0)
        assertEquals(12, config.deviceMetricsMonitorType)
    }

    @Test fun deviceMetricsBitmasksUseNativeEnumSelection() {
        for (mask in listOf(2, 4, 8, 16, 12, 30, 0xFFFFFFFFL, 0)) {
            FTSdk.shutDown()
            invoke("ftConfig", mapOf("autoSync" to false))
            invoke("ftRumConfig", mapOf("rumAppId" to "app",
                "deviceMetricsMonitorType" to mask, "detectFrequency" to 2))
            val config = FTRUMConfigManager.get().config
            assertEquals(mask.toInt(), config.deviceMetricsMonitorType)
            assertEquals(2, config.deviceMetricsDetectFrequency.ordinal)
        }
    }

    @Test fun deviceMetricsDefaultAndOmittedSelection() {
        invoke("ftConfig", mapOf("autoSync" to false))
        invoke("ftRumConfig", mapOf("rumAppId" to "app"))
        assertEquals(0, FTRUMConfigManager.get().config.deviceMetricsMonitorType)
        assertEquals(0, FTRUMConfigManager.get().config.deviceMetricsDetectFrequency.ordinal)
        invoke("ftRumConfig", mapOf("rumAppId" to "app", "deviceMetricsMonitorType" to 12))
        assertEquals(12, FTRUMConfigManager.get().config.deviceMetricsMonitorType)
        assertEquals(0, FTRUMConfigManager.get().config.deviceMetricsDetectFrequency.ordinal)
    }

    @Test fun remoteOverridesRetainFractionalPercentagesAndZero() {
        val model = RemoteConfigBean.buildFromConfigJson("{}")
        plugin.applyRemoteConfigOverride(model, mapOf(
            "sessionSamplingRate" to 12.5, "sessionOnErrorSamplingRate" to 0,
            "traceSamplingRate" to 0.5, "logSamplingRate" to 25.5,
            "sessionReplaySamplingRate" to 12.5, "sessionReplayOnErrorSamplingRate" to 0,
            "logEnableWebViewLog" to true))
        assertEquals(12.5f, model.sessionSamplingRate)
        assertEquals(0.0f, model.sessionOnErrorSamplingRate)
        assertEquals(0.5f, model.traceSamplingRate)
        assertEquals(25.5f, model.logSamplingRate)
        assertEquals(12.5f, model.sessionReplaySamplingRate)
        assertEquals(0.0f, model.sessionReplayOnErrorSamplingRate)
        assertEquals(true, model.logEnableWebViewLog)
    }
}
