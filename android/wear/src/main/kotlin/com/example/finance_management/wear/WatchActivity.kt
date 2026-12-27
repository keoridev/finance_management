package com.example.finance_management.wear

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.speech.RecognizerIntent

/** The sum for today, and a phrase or a tap that is written down by the phone. */
class WatchActivity : Activity() {
    private lateinit var screen: WatchScreen
    private lateinit var link: PhoneLink
    private val main = Handler(Looper.getMainLooper())
    private var ids = emptyList<String>()

    /** What is on the screen is the sum, not the answer about a record. */
    private var isHome = true

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        screen = WatchScreen(this)
        setContentView(screen)
        link = PhoneLink(this)
        link.onBudget = {
            if (isHome) goHome()
            PhoneLink.refresh(this)
        }
        link.onAnswer = ::answer
        screen.onSpeak = ::listen
        screen.onButton = { title, sum -> send("$title ${Budget.number(sum).replace("\u00A0", "")}") }
        screen.onUndo = {
            link.undo(ids)
            notice(budget().say("Отменено"))
        }
        goHome()
        if (savedInstanceState == null) onNewIntent(intent)
    }

    /** The tile opens the app to listen at once. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra(EXTRA_LISTEN, false)) listen()
    }

    override fun onResume() {
        super.onResume()
        link.start()
        if (isHome) goHome()
    }

    override fun onPause() {
        link.stop()
        super.onPause()
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    private fun budget() = Budget.load(this)

    private fun goHome() {
        isHome = true
        main.removeCallbacksAndMessages(null)
        screen.showBudget(budget())
    }

    private fun listen() {
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ru-RU")
            .putExtra(RecognizerIntent.EXTRA_PROMPT, budget().say("На что потратили?"))
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, LISTEN)
        } catch (_: ActivityNotFoundException) {
            notice(budget().say("Ввод голосом на этих часах недоступен"))
        }
    }

    @Deprecated("The replacement needs another library")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        val heard = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
        if (requestCode == LISTEN && resultCode == RESULT_OK && !heard.isNullOrBlank()) send(heard)
    }

    private fun send(text: String) {
        isHome = false
        main.removeCallbacksAndMessages(null)
        screen.showWaiting(budget(), text)
        link.send(text)
        main.postDelayed({ notice(budget().say("Запишется, когда телефон будет рядом")) }, PATIENCE_MS)
    }

    private fun answer(answer: PhoneLink.Answer) {
        main.removeCallbacksAndMessages(null)
        ids = answer.ids
        if (ids.isEmpty()) return notice(answer.told, budget().say("Не записано"))
        getSystemService(Vibrator::class.java)?.vibrate(VibrationEffect.createPredefined(VibrationEffect.EFFECT_CLICK))
        isHome = false
        screen.showDone(budget(), answer.told)
        main.postDelayed(::goHome, SHOWN_MS)
    }

    private fun notice(text: String, above: String = "") {
        isHome = false
        main.removeCallbacksAndMessages(null)
        screen.showNotice(text, above)
        main.postDelayed(::goHome, 3_500)
    }

    companion object {
        const val EXTRA_LISTEN = "listen"
        private const val LISTEN = 1

        /** The phone may have to start the app first. */
        private const val PATIENCE_MS = 12_000L
        private const val SHOWN_MS = 7_000L
    }
}
