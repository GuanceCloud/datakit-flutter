package com.ft.sdk.flutter.sessionreplay

import android.content.Context
import android.os.Handler
import com.ft.sdk.SessionReplayManager
import com.ft.sdk.feature.Feature
import com.ft.sdk.feature.FeatureContextUpdateReceiver
import com.ft.sdk.garble.utils.LogUtils
import com.ft.sdk.sessionreplay.internal.persistence.TrackingConsent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal class FlutterSessionReplaySampleStateBridge(
    binaryMessenger: BinaryMessenger,
    private val handler: Handler,
    private val logTag: String
) {
    private val channel = MethodChannel(binaryMessenger, SESSION_REPLAY_STATE_CHANNEL)
    private val sampleStateLock = Any()
    private var contextReceiver: FeatureContextUpdateReceiver? = null
    private var runtimeId: Number? = null
    private var notificationEpoch = 0
    private var lastSampled: Boolean? = null
    private var lastSampledForErrorReplay: Boolean? = null

    fun setRuntimeId(value: Number?) {
        // Core shutdown removes native receivers; rebind for the next runtime.
        resetRegistration(value)
    }

    fun register() {
        try {
            val manager = SessionReplayManager.get()
            registerFlutterSessionReplayFeature(manager)
            if (contextReceiver == null) {
                val registeredEpoch = synchronized(sampleStateLock) { notificationEpoch }
                val receiver = FeatureContextUpdateReceiver { source, context ->
                    if (source != Feature.SESSION_REPLAY_FEATURE_NAME && source != FEATURE_SESSION_REPLAY) {
                        return@FeatureContextUpdateReceiver
                    }
                    if (!context.containsKey(KEY_SESSION_REPLAY_IS_ENABLED) &&
                        !context.containsKey(KEY_SESSION_REPLAY_IS_ENABLED_ON_ERROR)
                    ) {
                        return@FeatureContextUpdateReceiver
                    }
                    val sampled = booleanValue(context[KEY_SESSION_REPLAY_IS_ENABLED]) ?: false
                    val sampledForErrorReplay =
                        booleanValue(context[KEY_SESSION_REPLAY_IS_ENABLED_ON_ERROR]) ?: false
                    notify(
                        sampled,
                        sampledForErrorReplay,
                        force = false,
                        expectedEpoch = registeredEpoch
                    )
                }
                contextReceiver = receiver
                manager.setContextUpdateReceiver(FEATURE_FLUTTER_SESSION_REPLAY, receiver)
            }
        } catch (e: Throwable) {
            LogUtils.w(
                logTag,
                "[FlutterSRBridge] register sample state receiver failed: ${e.javaClass.simpleName}: ${e.message}"
            )
        }
    }

    fun notifyCurrentState() {
        val expectedEpoch = synchronized(sampleStateLock) { notificationEpoch }
        val consent = try {
            SessionReplayManager.get().getConsentProvider()
        } catch (e: Throwable) {
            LogUtils.w(
                logTag,
                "[FlutterSRBridge] read current sample state failed: ${e.javaClass.simpleName}: ${e.message}"
            )
            null
        }
        when (consent) {
            TrackingConsent.GRANTED -> notify(
                sampled = true,
                sampledForErrorReplay = false,
                force = true,
                expectedEpoch = expectedEpoch
            )

            TrackingConsent.SAMPLED_ON_ERROR_SESSION -> notify(
                sampled = true,
                sampledForErrorReplay = true,
                force = true,
                expectedEpoch = expectedEpoch
            )

            else -> {}
        }
    }

    private fun notify(
        sampled: Boolean,
        sampledForErrorReplay: Boolean,
        force: Boolean,
        expectedEpoch: Int
    ) {
        val id = synchronized(sampleStateLock) {
            // Validate origin before changing deduplication state or reading the runtime ID.
            if (expectedEpoch != notificationEpoch) return
            val changed = lastSampled != sampled ||
                lastSampledForErrorReplay != sampledForErrorReplay
            if (!force && !changed) return
            lastSampled = sampled
            lastSampledForErrorReplay = sampledForErrorReplay
            runtimeId
        }
        handler.post {
            if (synchronized(sampleStateLock) { expectedEpoch != notificationEpoch }) return@post
            channel.invokeMethod(
                METHOD_SESSION_REPLAY_SAMPLE_STATE_CHANGED,
                mapOf(
                    "runtimeId" to id,
                    "sampled" to sampled,
                    "sampledForErrorReplay" to sampledForErrorReplay
                )
            )
        }
    }

    fun dispose() {
        resetRegistration(null)
    }

    private fun resetRegistration(value: Number?) {
        val receiver = synchronized(sampleStateLock) {
            val previous = contextReceiver
            contextReceiver = null
            runtimeId = value
            notificationEpoch++
            lastSampled = null
            lastSampledForErrorReplay = null
            previous
        } ?: return
        try {
            SessionReplayManager.get().removeContextUpdateReceiver(
                FEATURE_FLUTTER_SESSION_REPLAY,
                receiver
            )
        } catch (e: Throwable) {
            LogUtils.w(
                logTag,
                "[FlutterSRBridge] unregister sample state receiver failed: ${e.javaClass.simpleName}: ${e.message}"
            )
        }
    }

    private fun registerFlutterSessionReplayFeature(manager: SessionReplayManager) {
        if (manager.getFeature(FEATURE_FLUTTER_SESSION_REPLAY) != null) {
            return
        }
        manager.registerFeature(object : Feature {
            override fun getName(): String = FEATURE_FLUTTER_SESSION_REPLAY

            override fun onInitialize(context: Context?) {}

            override fun onStop() {}
        })
    }

    private fun booleanValue(value: Any?): Boolean? {
        return when (value) {
            is Boolean -> value
            is Number -> value.toInt() != 0
            is String -> when {
                value.equals("true", ignoreCase = true) -> true
                value.equals("false", ignoreCase = true) -> false
                else -> null
            }

            else -> null
        }
    }

    private companion object {
        const val METHOD_SESSION_REPLAY_SAMPLE_STATE_CHANGED = "ftSessionReplaySampleStateChanged"
        const val SESSION_REPLAY_STATE_CHANNEL = "ft_session_replay_flutter/session_replay"
        const val FEATURE_FLUTTER_SESSION_REPLAY = "flutter-session-replay"
        const val FEATURE_SESSION_REPLAY = "session-replay"
        const val KEY_SESSION_REPLAY_IS_ENABLED = "session_replay_is_enabled"
        const val KEY_SESSION_REPLAY_IS_ENABLED_ON_ERROR = "session_replay_is_enabled_on_error"
    }
}
