package com.example.finance_management.wear

import android.content.Context
import com.google.android.gms.wearable.DataMap
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.util.Locale
import java.util.TimeZone

/** What the phone last told the watch, corrected for the days that passed since. */
class Budget(
    private val free: Long,
    private val until: Long,
    private val isToSalary: Boolean,
    val isHidden: Boolean,
    val isKyrgyz: Boolean,
    /** Titles and sums of the frequent payments: «Маршрутка» to 25.0. */
    val buttons: List<Pair<String, Double>>
) {
    /** With today; null when the counted days are over or nothing is known. */
    fun daysLeft(today: Long = dayNumber()): Int? = (until - today + 1).takeIf { it in 1..MOST_DAYS }?.toInt()

    fun perDay(today: Long = dayNumber()): Long = daysLeft(today)?.let { free.coerceAtLeast(0) / it } ?: 0

    fun sum(value: Double): String = if (isHidden) "***${NBSP}сом" else "${number(value)}${NBSP}сом"

    /** «1 240», or «12,4к» where there is little room. */
    fun short(today: Long = dayNumber()): String {
        if (daysLeft(today) == null) return "ARC"
        if (isHidden) return "***"
        val value = perDay(today)
        if (value < 10_000) return number(value.toDouble())
        val tenths = value / 100
        return if (tenths < 1000 && tenths % 10 != 0L) "${tenths / 10},${tenths % 10}к" else "${tenths / 10}к"
    }

    fun untilWhen(today: Long = dayNumber()): String {
        val left = daysLeft(today) ?: return ""
        if (left == 1) return say(if (isToSalary) "Зарплата завтра" else "Последний день месяца")
        val days = if (isKyrgyz) "$left${NBSP}күн" else "$left$NBSP${daysWord(left)}"
        return say(if (isToSalary) "До зарплаты" else "До конца месяца") + " " + days
    }

    fun say(text: String): String = if (isKyrgyz) KYRGYZ[text] ?: text else text

    companion object {
        const val MOST_DAYS = 31
        private const val NBSP = "\u00A0"
        private const val PREFS = "budget"

        /** The number of the local calendar day, as in WidgetStore of the phone. */
        fun dayNumber(millis: Long = System.currentTimeMillis()): Long =
            Math.floorDiv(millis + TimeZone.getDefault().getOffset(millis), 24 * 60 * 60 * 1000L)

        fun daysWord(days: Int): String = when {
            days % 100 in 11..14 -> "дней"
            days % 10 == 1 -> "день"
            days % 10 in 2..4 -> "дня"
            else -> "дней"
        }

        fun number(value: Double): String {
            val symbols = DecimalFormatSymbols(Locale.ROOT).apply {
                groupingSeparator = '\u00A0'
                decimalSeparator = ','
            }
            return DecimalFormat(if (value % 1.0 == 0.0) "#,##0" else "#,##0.00", symbols).format(value)
        }

        fun load(context: Context): Budget {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            return Budget(
                free = p.getLong("free", 0),
                until = p.getLong("until", -1),
                isToSalary = p.getBoolean("toSalary", false),
                isHidden = p.getBoolean("isHidden", false),
                isKyrgyz = p.getBoolean("isKyrgyz", false),
                buttons = p.getString("buttons", "").orEmpty().split('\n').mapNotNull {
                    val (title, amount) = it.split('\t').takeIf { row -> row.size == 2 } ?: return@mapNotNull null
                    amount.toDoubleOrNull()?.let { sum -> title to sum }
                }
            )
        }

        fun save(context: Context, map: DataMap) {
            val titles = map.getStringArray("titles") ?: emptyArray()
            val sums = map.getStringArray("sums") ?: emptyArray()
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putLong("free", map.getLong("free"))
                .putLong("until", map.getLong("until", -1))
                .putBoolean("toSalary", map.getBoolean("toSalary"))
                .putBoolean("isHidden", map.getBoolean("isHidden"))
                .putBoolean("isKyrgyz", map.getBoolean("isKyrgyz"))
                .putString("buttons", titles.zip(sums).joinToString("\n") { "${it.first}\t${it.second}" })
                .apply()
        }

        private val KYRGYZ = mapOf(
            "Можно в день" to "Күнүнө болот",
            "До зарплаты" to "Айлыкка чейин",
            "До конца месяца" to "Айдын аягына чейин",
            "Зарплата завтра" to "Айлык эртең",
            "Последний день месяца" to "Айдын акыркы күнү",
            "Откройте ARC Finance на телефоне" to "Телефондо ARC Finance тиркемесин ачыңыз",
            "Свободных денег нет" to "Бош акча жок",
            "На что потратили?" to "Эмнеге короттуңуз?",
            "Сказать" to "Айтуу",
            "Записываю" to "Жазып жатам",
            "Записано" to "Жазылды",
            "Не записано" to "Жазылган жок",
            "Отменить" to "Жокко чыгаруу",
            "Отменено" to "Жокко чыгарылды",
            "Запишется, когда телефон будет рядом" to "Телефон жанда болгондо жазылат",
            "Ввод голосом на этих часах недоступен" to "Бул саатта үн менен киргизүү жок",
            "Частые траты" to "Көп кайталанган чыгашалар"
        )
    }
}
