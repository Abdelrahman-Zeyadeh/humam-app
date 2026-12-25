package com.humam.humam_app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.goldenquran.tasmee.TasmeeChecker
import org.goldenquran.tasmee.TrackedAyah
import org.goldenquran.tasmee.TrackedSession
import java.util.concurrent.Executors

/**
 * جسر Flutter <-> `org.goldenquran:tasmee-engine:0.4.9` (أندرويد فقط).
 * يعتمد على `TasmeeChecker` الرسمي داخل الـ AAR (يقرأ `model.tsm` و`word_spans.json`
 * مباشرة من الـ APK بلا تنزيل إضافي أو نسخ ملفات).
 */
class TasmeeChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()

    private var eventSink: EventChannel.EventSink? = null
    private var checker: TasmeeChecker? = null

    private var lastSura: Int = 1
    private var lastFromAyah: Int = 1
    private var lastToAyah: Int = 1
    private var lastAyahWords: Map<Int, List<String>> = emptyMap()
    private var sessionToken: Int = 0

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(true)

            "loadSession" -> {
                val sura = call.argument<Int>("sura") ?: 1
                val fromAyah = call.argument<Int>("fromAyah") ?: 1
                val toAyah = call.argument<Int>("toAyah") ?: fromAyah
                val rawWords = call.argument<Map<String, List<String>>>("ayahWords") ?: emptyMap()
                val parsedWords = HashMap<Int, List<String>>(rawWords.size)
                for ((k, v) in rawWords) {
                    val ayahNum = k.toIntOrNull() ?: continue
                    parsedWords[ayahNum] = v
                }
                val startImmediately = call.argument<Boolean>("autoStart") ?: false

                lastSura = sura
                lastFromAyah = fromAyah
                lastToAyah = toAyah
                lastAyahWords = parsedWords

                buildAndAttachChecker(
                    sura = sura,
                    fromAyah = fromAyah,
                    toAyah = toAyah,
                    ayahWords = parsedWords,
                    autoStart = startImmediately,
                    result = result,
                )
            }

            "start" -> {
                val current = checker
                if (current == null) {
                    result.error("no_session", "لم يتم تجهيز جلسة التسميع بعد.", null)
                    return
                }
                if (!hasMicPermission()) {
                    emitEvent(mapOf("type" to "error", "message" to "permission_denied"))
                    result.success(false)
                    return
                }
                try {
                    current.start()
                    result.success(true)
                } catch (e: Exception) {
                    Log.e(TAG, "Tasmee start failed", e)
                    emitEvent(mapOf("type" to "error", "message" to (e.localizedMessage ?: "start_failed")))
                    result.success(false)
                }
            }

            "stop" -> {
                try {
                    checker?.stop()
                    result.success(true)
                } catch (e: Exception) {
                    Log.w(TAG, "Tasmee stop warning", e)
                    result.success(false)
                }
            }

            "reset" -> {
                buildAndAttachChecker(
                    sura = lastSura,
                    fromAyah = lastFromAyah,
                    toAyah = lastToAyah,
                    ayahWords = lastAyahWords,
                    autoStart = false,
                    result = result,
                )
            }

            "release" -> {
                releaseChecker()
                result.success(true)
            }

            else -> result.notImplemented()
        }
    }

    private fun buildAndAttachChecker(
        sura: Int,
        fromAyah: Int,
        toAyah: Int,
        ayahWords: Map<Int, List<String>>,
        autoStart: Boolean,
        result: MethodChannel.Result,
    ) {
        val myToken = ++sessionToken
        releaseCheckerInternal()

        val appCtx = context.applicationContext
        ioExecutor.execute {
            val loadedAyahs = try {
                TrackedSession.of(
                    appCtx,
                    sura = sura,
                    fromAyah = fromAyah,
                    toAyah = toAyah,
                    text = { ayah, wordIdx ->
                        ayahWords[ayah]?.getOrNull(wordIdx) ?: ""
                    },
                ).snapshot()
            } catch (e: Exception) {
                Log.e(TAG, "Failed to load TrackedSession", e)
                mainHandler.post {
                    if (myToken != sessionToken) return@post
                    result.error("load_failed", e.localizedMessage ?: "تعذر تحميل بيانات السورة.", null)
                }
                return@execute
            }

            mainHandler.post {
                if (myToken != sessionToken) return@post
                if (loadedAyahs.isEmpty()) {
                    result.error("empty_session", "لا توجد آيات مطابقة لهذا المقطع.", null)
                    return@post
                }

                val newChecker = TasmeeChecker(
                    appCtx,
                    sura = sura,
                    ayahs = loadedAyahs,
                    listener = object : TasmeeChecker.Listener {
                        override fun onProgress(ayahs: List<TrackedAyah>, currentAyah: Int) {
                            emitEvent(
                                mapOf(
                                    "type" to "progress",
                                    "currentAyah" to currentAyah,
                                    "ayahs" to serializeAyahs(ayahs),
                                ),
                            )
                        }

                        override fun onComplete(ayahs: List<TrackedAyah>) {
                            emitEvent(
                                mapOf(
                                    "type" to "complete",
                                    "ayahs" to serializeAyahs(ayahs),
                                ),
                            )
                        }

                        override fun onError(message: String) {
                            emitEvent(mapOf("type" to "error", "message" to message))
                        }

                        override fun onListening() {
                            emitEvent(mapOf("type" to "listening"))
                        }

                        override fun onLevel(level: Float, speech: Boolean) {
                            emitEvent(
                                mapOf(
                                    "type" to "level",
                                    "level" to level.toDouble(),
                                    "speech" to speech,
                                ),
                            )
                        }
                    },
                )
                checker = newChecker
                newChecker.prepare()

                val phonemeAvailable = try {
                    org.goldenquran.tasmee.TasmeePhonemeLane(appCtx).isAvailable
                } catch (_: Exception) {
                    false
                }
                emitEvent(
                    mapOf(
                        "type" to "capabilities",
                        "phonemeAvailable" to phonemeAvailable,
                    ),
                )

                val initialMap = serializeAyahs(loadedAyahs)
                emitEvent(
                    mapOf(
                        "type" to "progress",
                        "currentAyah" to 0,
                        "ayahs" to initialMap,
                    ),
                )

                if (autoStart) {
                    if (!hasMicPermission()) {
                        emitEvent(mapOf("type" to "error", "message" to "permission_denied"))
                        result.success(mapOf("ayahs" to initialMap, "started" to false))
                        return@post
                    }
                    try {
                        newChecker.start()
                        result.success(mapOf("ayahs" to initialMap, "started" to true))
                    } catch (e: Exception) {
                        emitEvent(mapOf("type" to "error", "message" to (e.message ?: "start_failed")))
                        result.success(mapOf("ayahs" to initialMap, "started" to false))
                    }
                } else {
                    result.success(mapOf("ayahs" to initialMap, "started" to false))
                }
            }
        }
    }

    private fun serializeAyahs(ayahs: List<TrackedAyah>): List<Map<String, Any>> {
        return ayahs.map { ayah ->
            mapOf(
                "number" to ayah.ayahNumber,
                "isComplete" to ayah.isComplete,
                "words" to ayah.words.map { w ->
                    mapOf(
                        "text" to w.text,
                        "spokenText" to w.spokenText,
                        "status" to w.status.name,
                        "reason" to w.reason.name,
                        "excluded" to w.excluded,
                    )
                },
            )
        }
    }

    private fun hasMicPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun emitEvent(payload: Map<String, Any>) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            eventSink?.success(payload)
        } else {
            mainHandler.post { eventSink?.success(payload) }
        }
    }

    private fun releaseCheckerInternal() {
        val old = checker
        checker = null
        try {
            old?.release()
        } catch (e: Exception) {
            Log.w(TAG, "Tasmee release warning", e)
        }
    }

    fun releaseChecker() {
        sessionToken++
        releaseCheckerInternal()
    }

    fun dispose() {
        releaseChecker()
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        ioExecutor.shutdownNow()
    }

    companion object {
        private const val TAG = "TasmeeChannel"
        const val METHOD_CHANNEL = "com.humam.humam_app/tasmee"
        const val EVENT_CHANNEL = "com.humam.humam_app/tasmee/events"
    }
}
