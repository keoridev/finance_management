package com.example.finance_management

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.speech.RecognizerIntent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * A window over whatever is open: listens at once and shows what was recorded.
 * It knows no balances, so the code of the app is not asked for.
 */
class QuickRecordActivity : FlutterActivity() {

    private val systemWindow = SystemWindow(this)

    /** The first words may be said before Flutter is ready to take them. */
    private var isHeard = false
    private var heard: String? = null
    private var asking: MethodChannel.Result? = null

    override fun getDartEntrypointFunctionName() = "quickMain"
    override fun getDartEntrypointLibraryUri() = PhraseRecorder.LIBRARY
    override fun getBackgroundMode() = BackgroundMode.transparent

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Turned to the keyboard or killed meanwhile: do not ask a second time.
        if (savedInstanceState != null || intent.getBooleanExtra(EXTRA_WRITE, false)) return hear(null)
        if (!listen(::hear)) hear(null)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PhraseRecorder.CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "heard" -> if (isHeard) result.success(heard) else asking = result
                    "listen" -> if (!listen { result.success(it) }) result.error("no_speech", null, null)
                    "save" -> {
                        PhraseRecorder.save(this, call.arguments as String)
                        result.success(null)
                    }
                    "undo" -> {
                        PhraseRecorder.undo(this, (call.arguments as List<*>).filterIsInstance<String>())
                        result.success(null)
                    }
                    "close" -> {
                        result.success(null)
                        finish()
                        @Suppress("DEPRECATION")
                        overridePendingTransition(0, android.R.anim.fade_out)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hear(text: String?) {
        isHeard = true
        heard = text
        asking?.success(text)
        asking = null
    }

    private fun listen(then: (String?) -> Unit): Boolean = systemWindow.ask(
        Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, if (isKyrgyz()) "ky-KG" else "ru-RU")
            .putExtra(RecognizerIntent.EXTRA_PROMPT, tr("Например: такси 200"))
    ) { then(it?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()) }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        if (!systemWindow.onResult(requestCode, resultCode, data)) super.onActivityResult(requestCode, resultCode, data)
    }

    companion object {
        /** Open the keyboard, not the microphone. */
        private const val EXTRA_WRITE = "write"

        fun intent(context: Context, isWriting: Boolean = false): Intent =
            Intent(context, QuickRecordActivity::class.java)
                .putExtra(EXTRA_WRITE, isWriting)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)

        fun pending(context: Context): PendingIntent = PendingIntent.getActivity(
            context, 7401, intent(context), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}
