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
data class Choice(
    val id: String,
    val name: String,
    val icon: Int,
    val color: Int,
    /** Bills of this kind friends pay together. */
    val isShared: Boolean = false,
    /** Said when little is left of the limit of the category. */
    val limit: String = ""
) {
    fun toJson(): JSONObject = JSONObject().put("id", id).put("name", name).put("icon", icon).put("color", color)
        .put("isShared", isShared).put("limit", limit)

    companion object {
        fun of(json: JSONObject) = Choice(
            json.getString("id"), json.getString("name"), json.optInt("icon"), json.optLong("color").toInt(),
            json.optBoolean("isShared"), json.optString("limit")
        )
    }
}

/** What else can be done with a payment: «Это долг», «На троих». The words come from the app. */
data class Offer(
    val id: String,
    /** Zero when the whole sum is lent. */
    val people: Int,
    val name: String,
    val part: String,
    val icon: Int,
    /** What to say when it is done. */
    val told: String,
    val detail: String
) {
    fun toJson(): JSONObject = JSONObject().put("id", id).put("people", people).put("name", name).put("part", part)
        .put("icon", icon).put("told", told).put("detail", detail)

    companion object {
        fun of(json: JSONObject) = Offer(
            json.getString("id"), json.optInt("people"), json.getString("name"), json.optString("part"),
            json.optInt("icon"), json.getString("told"), json.optString("detail")
        )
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
    /** «Сегодня можно ещё 640 сом». */
    val hint: String = "",
    val debt: Offer? = null,
    val splits: List<Offer> = emptyList(),
    /** The bill is being divided: the notification shows for how many. */
    val isSplitting: Boolean = false,
    /** What was written into the debts. */
    val settled: Offer? = null,
    /** The choices do not fit into a notification at once. */
    val page: Int = 0
) {
    val isSample get() = eventId.isEmpty()

    /** Something was answered: there is only the confirmation to see. */
    val isAnswered get() = isChosen || settled != null

    private val canSplit get() = category?.isShared == true && splits.isNotEmpty()

    /** The limit of the category is more important than the day. */
    private val left get() = category?.limit?.ifEmpty { null } ?: hint.ifEmpty { null }

    fun toJson(): JSONObject = JSONObject()
        .put("id", id).put("eventId", eventId).put("sum", sum).put("title", title).put("bank", bank)
        .put("isIncome", isIncome).put("category", category?.toJson())
        .put("choices", JSONArray(choices.map { it.toJson() }))
        .put("isAsked", isAsked).put("isChosen", isChosen).put("shop", shop).put("page", page)
        .put("hint", hint).put("debt", debt?.toJson()).put("splits", JSONArray(splits.map { it.toJson() }))
        .put("isSplitting", isSplitting).put("settled", settled?.toJson())

    /** With what the app has understood. */
    fun understood(answer: JSONObject, mayAsk: Boolean): PaymentNote {
        val category = answer.optJSONObject("category")?.let { Choice.of(it) }
        val told = copy(title = answer.optString("title").ifEmpty { title }, hint = answer.optString("hint"))
        if (category == null && !mayAsk) return told
        return told.copy(
            shop = answer.optString("shop"),
            category = category,
            choices = all(answer.optJSONArray("choices")) { Choice.of(it) },
            isAsked = category == null,
            debt = answer.optJSONObject("debt")?.let { Offer.of(it) },
            splits = all(answer.optJSONArray("splits")) { Offer.of(it) }
        )
    }

    fun forIsland(context: Context) = IslandNote(
        sum = sum,
        title = title,
        detail = detail(context),
        undoIds = if (isSample) emptyList() else listOf(eventId),
        category = category,
        choices = choices,
        isAsked = isAsked,
        debt = debt,
        splits = if (canSplit) splits else emptyList(),
        settled = settled
    )

    private fun detail(context: Context): String = when {
        settled != null -> settled.detail
        isAsked -> context.tr("На что ушли деньги?")
        isSample -> context.tr("Пример, ничего не записано")
        isChosen -> left?.let { "${context.tr("Записано")}. $it" }
            ?: context.tr(if (shop.isEmpty()) "Категория записана" else "Записано и запомнено")
        else -> left ?: listOfNotNull(
            context.tr(if (isIncome) "Доход записан" else "Расход записан"),
            bank.takeIf { it != title }
        ).joinToString(", ")
    }

    fun notification(context: Context): NotificationCompat.Builder {
        val place = listOfNotNull(title, bank.takeIf { it != title }).joinToString(", ")
        val text = when {
            isAsked -> listOf(place, context.tr("На что ушли деньги?"))
            isSample -> listOf(place, settled?.told ?: context.tr("Пример, ничего не записано"))
            settled != null -> listOf(place, settled.told)
            isSplitting -> listOf(place, context.tr("Разделить счёт"))
            else -> listOfNotNull(place, category?.name, left)
        }.joinToString(". ")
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
        // A notification has room for three buttons.
        fun more(name: String, next: PaymentNote) = button(context, context.tr(name), "", next)
        when {
            settled != null -> {
                undo?.let { note.addAction(it) }
                note.addAction(button(context, context.tr("Убрать из долгов"), TAKE_BACK))
            }
            isAsked -> {
                val pages = (listOfNotNull(debt?.let { it.name to it.id }) + choices.map { it.name to it.id }).chunked(2)
                pages[page.coerceIn(pages.indices)].forEach { (name, id) -> note.addAction(button(context, name, id)) }
                if (page < pages.size - 1) note.addAction(more("Ещё", copy(page = page + 1)))
                else undo?.let { note.addAction(it) }
            }
            isSplitting -> splits.take(3).forEach { note.addAction(button(context, it.name, it.id)) }
            else -> {
                undo?.let { note.addAction(it) }
                if (category != null) note.addAction(more("Другая категория", copy(isAsked = true, page = 0)))
                if (debt != null) note.addAction(button(context, debt.name, debt.id))
                else if (canSplit) note.addAction(more("Разделить", copy(isSplitting = true)))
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
                    .setData(Uri.parse("arc:payment/$id/${next.page}/${Uri.encode(name)}/${Uri.encode(choice)}"))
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
                answer?.let { Island.update(context, understood(it, mayAsk(context))) }
            }
        }, GROWN_MS)
    }

    /** The choice goes to the app, now or at its next start. */
    fun choose(context: Context, choice: Choice, then: () -> Unit = {}) {
        Island.update(context, copy(category = choice, isAsked = false, isChosen = true, page = 0))
        if (isSample) return then()
        send(context, "category") { put("categoryId", choice.id) }
        // The next payment there may come before the app is opened.
        if (shop.isEmpty()) then() else PhraseRecorder.learn(context, shop, choice.id, then)
    }

    /** Written into the debts: the whole sum or the parts of the friends. */
    fun settle(context: Context, offer: Offer) {
        Island.update(context, copy(settled = offer, isSplitting = false))
        if (!isSample) send(context, "debt") { put("people", offer.people) }
    }

    /** The debt is taken back, the payment stays. */
    fun takeBack(context: Context) {
        Island.update(context, copy(settled = null))
        if (!isSample) send(context, "debt") { put("isUndone", true) }
    }

    private fun send(context: Context, source: String, more: JSONObject.() -> Unit) {
        TransactionDeduplicationManager.getInstance(context).enqueue(
            JSONObject()
                .put("eventId", "${source}_${eventId}_${System.currentTimeMillis()}")
                .put("source", source)
                .put("target", eventId)
                .apply(more)
        )
    }

    companion object {
        /** Among the choices: the debt is taken back. */
        const val TAKE_BACK = "-"

        private const val KEY_ASK = "flutter.arc_ask_category"
        private const val SAMPLE_MS = 30_000L

        /** The start of the reader must not disturb the island while it grows. */
        private const val GROWN_MS = 480L

        fun mayAsk(context: Context) =
            context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE).all[KEY_ASK] != false

        private fun <T> all(list: JSONArray?, read: (JSONObject) -> T): List<T> =
            if (list == null) emptyList() else (0 until list.length()).map { read(list.getJSONObject(it)) }

        fun of(json: JSONObject) = PaymentNote(
            id = json.getInt("id"),
            eventId = json.getString("eventId"),
            sum = json.getString("sum"),
            title = json.getString("title"),
            bank = json.optString("bank").ifEmpty { null },
            isIncome = json.getBoolean("isIncome"),
            category = json.optJSONObject("category")?.let { Choice.of(it) },
            choices = all(json.optJSONArray("choices")) { Choice.of(it) },
            isAsked = json.getBoolean("isAsked"),
            isChosen = json.getBoolean("isChosen"),
            shop = json.getString("shop"),
            page = json.getInt("page"),
            hint = json.getString("hint"),
            debt = json.optJSONObject("debt")?.let { Offer.of(it) },
            splits = all(json.optJSONArray("splits")) { Offer.of(it) },
            isSplitting = json.getBoolean("isSplitting"),
            settled = json.optJSONObject("settled")?.let { Offer.of(it) }
        )
    }
}

/** The buttons of a notification: the categories, the debt, the parts of a bill. */
class CategoryReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val payment = PaymentNote.of(JSONObject(intent.getStringExtra(EXTRA_PAYMENT) ?: return))
        val chosen = intent.getStringExtra(EXTRA_CHOICE)
        if (chosen == PaymentNote.TAKE_BACK) return payment.takeBack(context)
        (listOfNotNull(payment.debt) + payment.splits).firstOrNull { it.id == chosen }
            ?.let { return payment.settle(context, it) }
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
