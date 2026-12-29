package com.example.finance_management

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * Writes down «такси 200» while the app is closed. The words are understood by
 * the same Dart code as in the app, in an engine without a window. The records
 * wait in the queue of the bank payments, the open app takes them at once. The
 * same code tells the category of a payment of a bank.
 */
object PhraseRecorder {
    const val CHANNEL = "com.example.finance_management/phrase"
    const val LIBRARY = "package:finance_management/quick_entry.dart"
    private const val TAG = "PhraseRecorder"
    private const val PATIENCE_MS = 8_000L

    /** The next phrase often follows the first one. */
    private const val IDLE_MS = 30_000L

    /** [told] is ready to be shown; without [ids] nothing was recorded. */
    class Answer(val told: String, val ids: List<String>)

    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var isReady = false
    private val recent = mutableMapOf<String, JSONObject>()
    private val waiting = ArrayDeque<() -> Unit>()
    private val release = Runnable { stop() }

    /** Calls [then] on the main thread, always and once. The words were said [at] that moment. */
    fun record(
        context: Context,
        text: String,
        at: Long = System.currentTimeMillis(),
        then: (Answer) -> Unit
    ) = ask(context, "read", mapOf("text" to text, "at" to at)) { result ->
        val app = context.applicationContext
        val map = result as? Map<*, *>
        val events = map?.get("events") as? String
        then(
            if (events == null) Answer(app.tr("Не получилось записать. Откройте приложение"), emptyList())
            else Answer(map["told"] as? String ?: "", save(app, events))
        )
    }

    /** What the app thinks of the category of a payment and what else it may be. */
    fun categoryOf(context: Context, event: JSONObject, then: (JSONObject?) -> Unit) =
        ask(context, "category", event.toString()) { then((it as? String)?.let(::JSONObject)) }

    /** Remembers the category the person has chosen for a shop. */
    fun learn(context: Context, shop: String, category: String, then: () -> Unit) =
        ask(context, "learn", mapOf("shop" to shop, "category" to category)) { then() }

    /** Asks the Dart side. Null is told when it did not answer in time. */
    private fun ask(context: Context, method: String, arguments: Any, then: (Any?) -> Unit) = main.post {
        var isAnswered = false
        fun answer(value: Any?) {
            // Too late: the person was told that it did not work.
            if (isAnswered) return
            isAnswered = true
            main.postDelayed(release, IDLE_MS)
            then(value)
        }
        main.removeCallbacks(release)
        main.postDelayed({ answer(null) }, PATIENCE_MS)
        try {
            start(context.applicationContext)
        } catch (t: Throwable) {
            Log.e(TAG, "The engine did not start", t)
            stop()
            return@post answer(null)
        }
        val call: () -> Unit = {
            channel?.invokeMethod(method, arguments, object : MethodChannel.Result {
                override fun success(result: Any?) = answer(result)
                override fun error(code: String, message: String?, details: Any?) = answer(null)
                override fun notImplemented() = answer(null)
            })
        }
        if (isReady) call() else waiting.add(call)
    }

    /** Puts the records into the queue and returns their ids. */
    fun save(context: Context, events: String): List<String> {
        val list = JSONArray(events)
        val queue = TransactionDeduplicationManager.getInstance(context)
        val ids = (0 until list.length()).map { i ->
            val event = list.getJSONObject(i)
            queue.enqueue(event)
            val id = event.getString("eventId")
            recent[id] = event
            WidgetStore.count(context, event)
            id
        }
        showOutside(context)
        return ids
    }

    /** Takes the records back, also those the app has already got. */
    fun undo(context: Context, ids: List<String>) {
        val queue = TransactionDeduplicationManager.getInstance(context)
        for (id in ids) {
            queue.enqueue(JSONObject().put("eventId", "undo_$id").put("source", "undo").put("target", id))
            recent.remove(id)?.let { WidgetStore.count(context, it, times = -1) }
        }
        showOutside(context)
    }

    /** The widgets and the watch show the new sums before the app is opened. */
    private fun showOutside(context: Context) {
        WidgetStore.updateAll(context)
        WatchLink.push(context)
    }

    private fun start(app: Context) {
        if (engine != null) return
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationComplete(app, null)
        val created = FlutterEngine(app)
        engine = created
        channel = MethodChannel(created.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method != "ready") return@setMethodCallHandler result.notImplemented()
                isReady = true
                result.success(null)
                while (waiting.isNotEmpty()) waiting.removeFirst()()
            }
        }
        created.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), LIBRARY, "phraseReader")
        )
    }

    private fun stop() {
        engine?.destroy()
        engine = null
        channel = null
        isReady = false
        waiting.clear()
    }
}
