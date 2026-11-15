#!/usr/bin/env python3
"""Run deterministic JVM tests against the real Kotlin sampling bridge.

Uses a JDK and Kotlin jars already in the Gradle cache; no downloads are made.
Android, Flutter messaging, and SDK registration are replaced with small fakes.
This checks bridge scheduling and state isolation, not native SDK integration.

Usage: python3 scripts/verify_android_replay_sample_state.py [--source FILE]
"""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


STUBS = {
    "Context.kt": "package android.content\nclass Context\n",
    "Handler.kt": """package android.os
class Handler {
    private val queue = java.util.concurrent.ConcurrentLinkedQueue<Runnable>()
    fun post(task: Runnable): Boolean { queue.add(task); return true }
    fun drain() { while (true) { val task = queue.poll() ?: break; task.run() } }
}
""",
    "Feature.kt": """package com.ft.sdk.feature
interface Feature {
    fun getName(): String
    fun onInitialize(context: android.content.Context?)
    fun onStop()
    companion object { const val SESSION_REPLAY_FEATURE_NAME = "session-replay" }
}
fun interface FeatureContextUpdateReceiver {
    fun onContextUpdate(source: String, context: Map<String, Any>)
}
""",
    "Consent.kt": """package com.ft.sdk.sessionreplay.internal.persistence
enum class TrackingConsent { GRANTED, SAMPLED_ON_ERROR_SESSION, NOT_GRANTED }
""",
    "LogUtils.kt": """package com.ft.sdk.garble.utils
object LogUtils { fun w(tag: String, message: String) {} }
""",
    "Channel.kt": """package io.flutter.plugin.common
interface BinaryMessenger
class MethodChannel(messenger: BinaryMessenger, name: String) {
    companion object { val calls = mutableListOf<Map<String, Any?>>() }
    fun invokeMethod(method: String, args: Map<String, Any?>) { calls.add(args) }
}
""",
    "Manager.kt": """package com.ft.sdk
import com.ft.sdk.feature.*
import com.ft.sdk.sessionreplay.internal.persistence.TrackingConsent
class SessionReplayManager {
    val features = mutableMapOf<String, Feature>()
    val receivers = mutableMapOf<String, FeatureContextUpdateReceiver>()
    var consent: () -> TrackingConsent = { TrackingConsent.GRANTED }
    companion object { private val instance = SessionReplayManager(); fun get() = instance }
    fun getFeature(name: String) = features[name]
    fun registerFeature(feature: Feature) { features[feature.getName()] = feature }
    fun setContextUpdateReceiver(name: String, receiver: FeatureContextUpdateReceiver) {
        receivers[name] = receiver
    }
    fun removeContextUpdateReceiver(name: String, receiver: FeatureContextUpdateReceiver) {
        if (receivers[name] === receiver) receivers.remove(name)
    }
    fun getConsentProvider() = consent()
    fun stop() { features.clear(); receivers.clear() }
}
""",
}

AUDIT = """package com.ft.sdk.flutter.sessionreplay
import android.os.Handler
import com.ft.sdk.SessionReplayManager
import com.ft.sdk.sessionreplay.internal.persistence.TrackingConsent
import io.flutter.plugin.common.*
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

private const val NAME = "flutter-session-replay"
private fun state(sampled: Boolean): Map<String, Any> = mapOf(
    "session_replay_is_enabled" to sampled, "session_replay_is_enabled_on_error" to false)
private fun payload(id: Int, sampled: Boolean): Map<String, Any?> = mapOf(
    "runtimeId" to id, "sampled" to sampled, "sampledForErrorReplay" to false)
private fun fixture(): Pair<FlutterSessionReplaySampleStateBridge, Handler> {
    SessionReplayManager.get().stop()
    SessionReplayManager.get().consent = { TrackingConsent.GRANTED }
    MethodChannel.calls.clear()
    val handler = Handler()
    return FlutterSessionReplaySampleStateBridge(object: BinaryMessenger {}, handler, "test") to handler
}
private fun receiver() = SessionReplayManager.get().receivers.getValue(NAME)
private fun awaitSignal(signal: CountDownLatch) = check(signal.await(5, TimeUnit.SECONDS))
private class Worker(action: () -> Unit) {
    private val failure = AtomicReference<Throwable?>()
    private val thread = Thread { try { action() } catch (error: Throwable) { failure.set(error) } }
    init { thread.isDaemon = true; thread.start() }
    fun finish() {
        thread.join(5000)
        check(!thread.isAlive) { "Controlled callback did not finish" }
        failure.get()?.let { throw it }
    }
}
private class BlockingMap(val entered: CountDownLatch, val release: CountDownLatch):
    Map<String, Any> by state(false) {
    override fun containsKey(key: String): Boolean {
        if (key == "session_replay_is_enabled") {
            entered.countDown()
            awaitSignal(release)
        }
        return state(false).containsKey(key)
    }
}

fun main() {
    var failures = 0
    fun test(name: String, action: () -> Unit) {
        try { action(); println("PASS: " + name) }
        catch (error: Throwable) { failures++; println("FAIL: " + name + " -- " + error.message) }
    }
    test("sample deduplication preserves forced current-state delivery") {
        val (bridge, handler) = fixture()
        bridge.setRuntimeId(1); bridge.register()
        receiver().onContextUpdate("session-replay", state(true))
        receiver().onContextUpdate("session-replay", state(true))
        bridge.notifyCurrentState(); handler.drain()
        check(MethodChannel.calls == listOf(payload(1, true), payload(1, true)))
    }
    test("receiver is rebound after native feature registration is cleared") {
        val (bridge, handler) = fixture()
        bridge.setRuntimeId(1); bridge.register(); val old = receiver()
        SessionReplayManager.get().stop()
        bridge.setRuntimeId(2); bridge.register()
        check(receiver() !== old)
        receiver().onContextUpdate("session-replay", state(true)); handler.drain()
        check(MethodChannel.calls == listOf(payload(2, true)))
    }
    test("queued old-runtime notification is discarded") {
        val (bridge, handler) = fixture()
        bridge.setRuntimeId(1); bridge.register()
        receiver().onContextUpdate("session-replay", state(false))
        bridge.setRuntimeId(2); bridge.register(); handler.drain()
        check(MethodChannel.calls.isEmpty())
    }
    test("in-flight old receiver cannot relabel data or poison the new dedup cache") {
        val (bridge, handler) = fixture()
        bridge.setRuntimeId(1); bridge.register(); val old = receiver()
        val entered = CountDownLatch(1); val release = CountDownLatch(1)
        val worker = Worker { old.onContextUpdate("session-replay", BlockingMap(entered, release)) }
        try {
            awaitSignal(entered)
            bridge.setRuntimeId(2); bridge.register()
            receiver().onContextUpdate("session-replay", state(true)); handler.drain()
        } finally { release.countDown(); worker.finish() }
        handler.drain()
        check(MethodChannel.calls == listOf(payload(2, true))) { MethodChannel.calls.toString() }
        receiver().onContextUpdate("session-replay", state(false)); handler.drain()
        check(MethodChannel.calls == listOf(payload(2, true), payload(2, false)))
    }
    test("consent read started before reconfiguration cannot label a new-runtime notification") {
        val (bridge, handler) = fixture()
        bridge.setRuntimeId(1); bridge.register()
        val entered = CountDownLatch(1); val release = CountDownLatch(1)
        SessionReplayManager.get().consent = {
            entered.countDown(); awaitSignal(release); TrackingConsent.GRANTED
        }
        val worker = Worker { bridge.notifyCurrentState() }
        try { awaitSignal(entered); bridge.setRuntimeId(2); bridge.register() }
        finally { release.countDown(); worker.finish() }
        handler.drain()
        check(MethodChannel.calls.isEmpty()) { MethodChannel.calls.toString() }
    }
    test("dispose invalidates queued current-state notifications even without a receiver") {
        val (bridge, handler) = fixture()
        bridge.setRuntimeId(1); bridge.notifyCurrentState()
        bridge.dispose(); handler.drain()
        check(MethodChannel.calls.isEmpty())
    }
    test("rebinding the same runtime ID still invalidates the old registration") {
        val (bridge, handler) = fixture()
        bridge.setRuntimeId(1); bridge.register()
        receiver().onContextUpdate("session-replay", state(true))
        bridge.setRuntimeId(1); bridge.register(); handler.drain()
        check(MethodChannel.calls.isEmpty())
        receiver().onContextUpdate("session-replay", state(true)); handler.drain()
        check(MethodChannel.calls == listOf(payload(1, true)))
    }
    check(failures == 0) { "$failures sampling bridge regression test(s) failed" }
}
"""


def jars(cache, group, name, version="*"):
    return sorted(
        path for path in (cache / group / name).glob(f"{version}/*/*.jar")
        if not path.name.endswith(("-sources.jar", "-javadoc.jar"))
    )


def newest(paths):
    return max(paths, key=lambda path: tuple(
        int(part) for part in path.parent.parent.name.split(".") if part.isdigit()))


def main():
    repository = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=repository / (
        "packages/ft_session_replay_flutter/android/src/main/kotlin/"
        "com/ft/sdk/flutter/sessionreplay/FlutterSessionReplaySampleStateBridge.kt"
    ))
    args = parser.parse_args()
    cache = Path(os.environ.get("GRADLE_USER_HOME", Path.home() / ".gradle")) / "caches/modules-2/files-2.1"
    compilers = jars(cache, "org.jetbrains.kotlin", "kotlin-compiler-embeddable")
    compatible = [path for path in compilers if jars(
        cache, "org.jetbrains.kotlin", "kotlin-stdlib", path.parent.parent.name)]
    if not compatible:
        parser.error("No matching cached Kotlin compiler/stdlib; build the Android example first.")
    compiler = newest(compatible)
    stdlib = jars(cache, "org.jetbrains.kotlin", "kotlin-stdlib", compiler.parent.parent.name)[0]
    annotations = [newest(jars(cache, "org.jetbrains", "annotations"))]
    support = []
    for group, name in [
        ("org.jetbrains.kotlin", "kotlin-reflect"),
        ("org.jetbrains.kotlin", "kotlin-script-runtime"),
        ("org.jetbrains.intellij.deps", "trove4j"),
        ("org.jetbrains.kotlinx", "kotlinx-coroutines-core-jvm"),
    ]:
        candidates = jars(cache, group, name)
        if candidates:
            support.append(newest(candidates))
    java = shutil.which("java")
    if not java:
        parser.error("Java is not on PATH.")
    compiler_classpath = os.pathsep.join(map(str, [compiler, stdlib] + annotations + support))
    runtime_classpath = os.pathsep.join(map(str, [stdlib] + annotations))
    with tempfile.TemporaryDirectory(prefix="ft-replay-sampling-") as directory:
        work = Path(directory)
        for name, contents in {**STUBS, "Audit.kt": AUDIT}.items():
            (work / name).write_text(contents)
        shutil.copyfile(args.source, work / "FlutterSessionReplaySampleStateBridge.kt")
        compiled = subprocess.run([
            java, "-cp", compiler_classpath, "org.jetbrains.kotlin.cli.jvm.K2JVMCompiler",
            "-no-stdlib", "-no-reflect", "-jvm-target", "1.8", "-classpath", runtime_classpath,
            "-d", str(work / "classes"), *map(str, work.glob("*.kt")),
        ], capture_output=True, text=True)
        if compiled.returncode:
            print(compiled.stdout + compiled.stderr)
            return compiled.returncode
        return subprocess.run([
            java, "-cp", str(work / "classes") + os.pathsep + runtime_classpath,
            "com.ft.sdk.flutter.sessionreplay.AuditKt",
        ]).returncode


if __name__ == "__main__":
    raise SystemExit(main())
