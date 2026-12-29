package com.example.finance_management

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.RemoteInput

/** Notifications that can be answered with a phrase: «такси 200». */
object QuickNote {
    const val ACTION_REPLY = "com.example.finance_management.PHRASE_REPLY"
    const val ACTION_UNDO = "com.example.finance_management.PHRASE_UNDO"
    const val KEY_TEXT = "phrase"
    const val EXTRA_ID = "note"
    const val EXTRA_IDS = "ids"

    /** The line that stays in the shade. */
    private const val LINE_ID = 7400

    private const val CHANNEL_ID = "arc_quick_line"
    private const val KEY_LINE = "flutter.arc_quick_line"

    private fun prefs(context: Context) =
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    fun isLineOn(context: Context) = prefs(context).all[KEY_LINE] == true

    fun setLine(context: Context, isOn: Boolean) {
        prefs(context).edit().putBoolean(KEY_LINE, isOn).apply()
        if (isOn) showLine(context) else manager(context).cancel(LINE_ID)
    }

    /** After a restart of the phone or of the app. */
    fun restoreLine(context: Context) {
        if (isLineOn(context)) showLine(context)
    }

    private fun showLine(context: Context, answer: PhraseRecorder.Answer? = null) {
        val note = builder(context, LINE_ID)
            .setContentTitle(answer?.title(context) ?: context.tr("На что потратили?"))
            .setContentText(answer?.told ?: context.tr("Например: такси 200"))
            .setOngoing(true)
        if (answer != null && answer.ids.isNotEmpty()) note.addAction(undo(context, LINE_ID, answer.ids))
        show(context, LINE_ID, note)
    }

    private fun PhraseRecorder.Answer.title(context: Context) =
        context.tr(if (ids.isEmpty()) "Не записано" else "Записано")

    private fun builder(context: Context, id: Int) = NotificationCompat.Builder(context, CHANNEL_ID)
        .setSmallIcon(R.drawable.ic_stat_capybara)
        .setPriority(NotificationCompat.PRIORITY_LOW)
        .setOnlyAlertOnce(true)
        .setShowWhen(false)
        .setContentIntent(QuickRecordActivity.pending(context))
        .addAction(reply(context, id))
        .addAction(speak(context))

    /** «Написать»: the field opens in the notification itself. */
    fun reply(context: Context, id: Int): NotificationCompat.Action {
        val intent = Intent(context, PhraseReceiver::class.java).setAction(ACTION_REPLY).putExtra(EXTRA_ID, id)
        // The system puts the words into the intent, so it has to be mutable.
        val mutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        return NotificationCompat.Action.Builder(
            0,
            context.tr("Написать"),
            PendingIntent.getBroadcast(context, id, intent, PendingIntent.FLAG_UPDATE_CURRENT or mutable)
        )
            .addRemoteInput(RemoteInput.Builder(KEY_TEXT).setLabel(context.tr("такси 200")).build())
            .setAllowGeneratedReplies(false)
            .build()
    }

    fun speak(context: Context): NotificationCompat.Action =
        NotificationCompat.Action.Builder(0, context.tr("Сказать"), QuickRecordActivity.pending(context)).build()

    fun undo(context: Context, id: Int, ids: List<String>): NotificationCompat.Action {
        val intent = Intent(context, PhraseReceiver::class.java).setAction(ACTION_UNDO)
            .putExtra(EXTRA_ID, id).putExtra(EXTRA_IDS, ids.toTypedArray())
        return NotificationCompat.Action.Builder(
            0,
            context.tr("Отменить"),
            PendingIntent.getBroadcast(
                context, id + 1, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        ).build()
    }

    /** The answer takes the place of the question. */
    fun showAnswer(context: Context, id: Int, answer: PhraseRecorder.Answer) {
        if (id == LINE_ID) return showLine(context, answer)
        val note = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_capybara)
            .setContentTitle(answer.title(context))
            .setContentText(answer.told)
            .setStyle(NotificationCompat.BigTextStyle().bigText(answer.told))
            .setOnlyAlertOnce(true)
            .setAutoCancel(true)
            .setTimeoutAfter(60_000)
            .setContentIntent(WidgetStore.openApp(context, id))
        if (answer.ids.isEmpty()) note.addAction(reply(context, id)) else note.addAction(undo(context, id, answer.ids))
        show(context, id, note)
    }

    fun showUndone(context: Context, id: Int) {
        if (id == LINE_ID) showLine(context) else manager(context).cancel(id)
    }

    private fun show(context: Context, id: Int, note: NotificationCompat.Builder) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // Quiet: the person has just written it.
            manager(context).createNotificationChannel(
                NotificationChannel(CHANNEL_ID, context.tr("Быстрая запись"), NotificationManager.IMPORTANCE_LOW)
                    .apply { setShowBadge(false) }
            )
        }
        manager(context).notify(id, note.build())
    }

    private fun manager(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
}

/** Takes what was written in a notification. */
class PhraseReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(QuickNote.EXTRA_ID, 0)
        when (intent.action) {
            QuickNote.ACTION_REPLY -> {
                val text = RemoteInput.getResultsFromIntent(intent)?.getCharSequence(QuickNote.KEY_TEXT)?.toString()
                if (text.isNullOrBlank()) return QuickNote.showUndone(context, id)
                val pending = goAsync()
                PhraseRecorder.record(context, text) {
                    QuickNote.showAnswer(context, id, it)
                    pending.finish()
                }
            }
            QuickNote.ACTION_UNDO -> {
                PhraseRecorder.undo(context, intent.getStringArrayExtra(QuickNote.EXTRA_IDS)?.toList().orEmpty())
                QuickNote.showUndone(context, id)
                Island.dropped(id)
            }
        }
    }
}
