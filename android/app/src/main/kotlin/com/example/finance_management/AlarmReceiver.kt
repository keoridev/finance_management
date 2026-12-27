package com.example.finance_management

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat

class AlarmReceiver : BroadcastReceiver() {
    companion object {
        const val NOTIFICATION_CHANNEL_ID = "arc_finance_channel"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val id = intent?.getIntExtra("id", 0) ?: return

        // One-shot alarms (debt reminders) carry their own text,
        // repeating reminders are stored in ReminderScheduler.
        var title = intent.getStringExtra("title")
        var body = intent.getStringExtra("body") ?: ""
        var quickAction = intent.getStringExtra("quick_action")
        var canReply = false
        if (title == null) {
            val reminder = ReminderScheduler.find(context, id) ?: return
            if (reminder.at == null) ReminderScheduler.arm(context, reminder) else ReminderScheduler.cancel(context, id)
            quickAction = reminder.action
            canReply = reminder.canReply
            if (reminder.skipIfWinterChecked && ReminderScheduler.isWinterCheckedToday(context)) return
            title = reminder.title
            body = reminder.body
        }

        val openAppIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            if (quickAction != null) {
                putExtra("quick_action", quickAction)
            }
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            id,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = NotificationCompat.Builder(context, NOTIFICATION_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_capybara)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)
        if (canReply) builder.addAction(QuickNote.reply(context, id)).addAction(QuickNote.speak(context))

        val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // After an update or a reboot the app may not have been opened yet
            notificationManager.createNotificationChannel(
                NotificationChannel(
                    NOTIFICATION_CHANNEL_ID,
                    context.tr("ARC Finance Уведомления"),
                    NotificationManager.IMPORTANCE_HIGH
                )
            )
        }
        notificationManager.notify(id, builder.build())
    }
}
