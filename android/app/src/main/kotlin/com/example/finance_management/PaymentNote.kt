package com.example.finance_management

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject

/** A category the person can choose without opening the app. */
data class Choice(val id: String, val name: String, val icon: Int, val color: Int) {
    fun toJson(): JSONObject = JSONObject().put("id", id).put("name", name).put("icon", icon).put("color", color)

    companion object {
        fun of(json: JSONObject) =
            Choice(json.getString("id"), json.getString("name"), json.optInt("icon"), json.optLong("color").toInt())
    }
}

/**
 * A recorded payment as it is told outside the app: in the island and in the
 * notification. The buttons of the notification carry it whole, because the
 * app may be closed by the time they are pressed.
 */
data class PaymentNote(
    val id: Int,
    /** Empty for a sample: nothing was recorded. */
    val eventId: String,
    val sum: String,
    val title: String,
    val bank: String? = null,
    val isIncome: Boolean = false,
    val category: Choice? = null,
    /** The likely ones first. */
    val choices: List<Choice> = emptyList(),
    /** The app could not tell the category. */
    val isAsked: Boolean = false,
    val isChosen: Boolean = false,
    /** The name the choice is remembered for; without it there is nothing to remember. */
    val shop: String = "",
    /** The choices do not fit into a notification at once. */
    val page: Int = 0
) {
    val isSample get() = eventId.isEmpty()

    fun toJson(): JSONObject = JSONObject()
        .put("id", id).put("eventId", eventId).put("sum", sum).put("title", title).put("bank", bank)
        .put("isIncome", isIncome).put("category", category?.toJson())
        .put("choices", JSONArray(choices.map { it.toJson() }))
        .put("isAsked", isAsked).put("isChosen", isChosen).put("shop", shop).put("page", page)

    /** With what the app has understood; null when there is nothing to add. */
    fun understood(answer: JSONObject, mayAsk: Boolean): PaymentNote? {
        val choices = choicesOf(answer.optJSONArray("choices"))
        val category = answer.optJSONObject("category")?.let { Choice.of(it) }
        if (choices.isEmpty() || category == null && !mayAsk) return null
        return copy(
            title = answer.optString("title").ifEmpty { title },
            shop = answer.optString("shop"),
            category = category,
            choices = choices,
            isAsked = category == null
        )
    }

    fun forIsland(context: Context) = IslandNote(
        sum = sum,
        title = title,
        detail = when {
            isAsked -> context.tr("На что ушли деньги?")
            isSample -> context.tr("Пример, ничего не записано")
            isChosen && shop.isNotEmpty() -> context.tr("Записано и запомнено")
            isChosen -> context.tr("Категория записана")
            else -> listOfNotNull(
                context.tr(if (isIncome) "Доход записан" else "Расход записан"),
                bank.takeIf { it != title }
            ).joinToString(", ")
        },
        undoIds = if (isSample) emptyList() else listOf(eventId),
        category = category,
        choices = choices,
        isAsked = isAsked
    )

    fun notification(context: Context): NotificationCompat.Builder {
        val place = listOfNotNull(title, bank.takeIf { it != title }).joinToString(", ")
        val text = when {
            isAsked -> "$place. ${context.tr("На что ушли деньги?")}"
            isSample -> "$place. ${context.tr("Пример, ничего не записано")}"
            category != null -> "$place. ${category.name}"
            else -> place
        }
        val note = NotificationCompat.Builder(context, TransactionDeduplicationManager.channel(context))
            .setSmallIcon(R.drawable.ic_stat_capybara)
            .setContentTitle(sum)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(WidgetStore.openApp(context, id))
        if (isSample) note.setTimeoutAfter(SAMPLE_MS)
        val undo = if (isSample) null else QuickNote.undo(context, id, listOf(eventId))
        if (isAsked) {
            // A notification has room for three buttons.
            val pages = choices.chunked(2)
            pages[page % pages.size].forEach { note.addAction(button(context, it.name, it.id)) }
            if (page < pages.size - 1) {
                note.addAction(button(context, context.tr("Ещё"), "", copy(page = page + 1)))
            } else if (undo != null) {
                note.addAction(undo)
            }
        } else {
            undo?.let { note.addAction(it) }
            if (category != null) {
                note.addAction(button(context, context.tr("Другая категория"), "", copy(isAsked = true, page = 0)))
            }
        }
        return note
    }

    private fun button(context: Context, name: String, choice: String, next: PaymentNote = this) =
        NotificationCompat.Action.Builder(
            0, name,
            PendingIntent.getBroadcast(
                context, id,
                Intent(context, CategoryReceiver::class.java)
                    // Without it all the buttons would be one and the same intent.
                    .setData(Uri.parse("arc:payment/$id/${next.page}/${Uri.encode(choice)}"))
                    .putExtra(CategoryReceiver.EXTRA_PAYMENT, next.toJson().toString())
                    .putExtra(CategoryReceiver.EXTRA_CHOICE, choice),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        ).build()

    /** Tells about the payment at once; the category is added when it is understood. */
    fun tell(context: Context, event: JSONObject) {
        Island.tell(context, this)
        // The open app shows the payment itself.
        if (isIncome || MainActivity.isInFront) return
        Handler(Looper.getMainLooper()).postDelayed({
            PhraseRecorder.categoryOf(context, event) { answer ->
                answer?.let { understood(it, mayAsk(context)) }?.let { Island.update(context, it) }
            }
        }, GROWN_MS)
    }

    /** The choice goes to the app, now or at its next start. */
    fun choose(context: Context, choice: Choice, then: () -> Unit = {}) {
        Island.update(context, copy(category = choice, isAsked = false, isChosen = true, page = 0))
        if (isSample) return then()
        TransactionDeduplicationManager.getInstance(context).enqueue(
            JSONObject()
                .put("eventId", "category_${eventId}_${System.currentTimeMillis()}")
                .put("source", "category")
                .put("target", eventId)
                .put("categoryId", choice.id)
        )
        // The next payment there may come before the app is opened.
        if (shop.isEmpty()) then() else PhraseRecorder.learn(context, shop, choice.id, then)
    }

    companion object {
        private const val KEY_ASK = "flutter.arc_ask_category"
        private const val SAMPLE_MS = 30_000L

        /** The start of the reader must not disturb the island while it grows. */
        private const val GROWN_MS = 480L

        fun mayAsk(context: Context) =
            context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE).all[KEY_ASK] != false

        private fun choicesOf(list: JSONArray?) =
            if (list == null) emptyList() else (0 until list.length()).map { Choice.of(list.getJSONObject(it)) }

        fun of(json: JSONObject) = PaymentNote(
            id = json.getInt("id"),
            eventId = json.getString("eventId"),
            sum = json.getString("sum"),
            title = json.getString("title"),
            bank = json.optString("bank").ifEmpty { null },
            isIncome = json.getBoolean("isIncome"),
            category = json.optJSONObject("category")?.let { Choice.of(it) },
            choices = choicesOf(json.optJSONArray("choices")),
            isAsked = json.getBoolean("isAsked"),
            isChosen = json.getBoolean("isChosen"),
            shop = json.getString("shop"),
            page = json.getInt("page")
        )
    }
}

/** The buttons with categories in a notification. */
class CategoryReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val payment = PaymentNote.of(JSONObject(intent.getStringExtra(EXTRA_PAYMENT) ?: return))
        val chosen = intent.getStringExtra(EXTRA_CHOICE)
        val choice = payment.choices.firstOrNull { it.id == chosen } ?: return Island.update(context, payment)
        val pending = goAsync()
        // Null when it is called by a test.
        payment.choose(context, choice) { pending?.finish() }
    }

    companion object {
        const val EXTRA_PAYMENT = "payment"
        const val EXTRA_CHOICE = "choice"
    }
}
