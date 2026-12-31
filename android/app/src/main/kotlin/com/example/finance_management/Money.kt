package com.example.finance_management

import java.util.Locale

/** A sum of money found in a text. */
data class Money(
    val amount: Double,
    val currency: String,
    /** 1 for «+500 с», -1 for «−500 с», 0 without a sign. */
    val sign: Int,
    val start: Int,
    val end: Int
) {
    /** The words right before the sum, up to the previous number or sentence. */
    fun labelIn(text: String): String {
        val before = clean(text).substring(0, start).lowercase(Locale.ROOT)
        val from = LABEL_BREAK.findAll(before).lastOrNull()?.range?.last?.plus(1) ?: 0
        return before.substring(from)
    }

    companion object {
        private val LABEL_BREAK = Regex("[;\\n•]|[.!?](?=\\s)|\\d\\s*(?:сом|kgs|⃀|[сc])(?![a-zа-яё])")
        private const val NUMBER =
            "(\\d{1,3}(?:,\\d{3})+(?:\\.\\d{1,2})?(?!\\d)|\\d{1,3}(?: \\d{3})+(?:[.,]\\d{1,2})?(?!\\d)|\\d+(?:[.,]\\d{1,2})?(?!\\d))"
        private const val CURRENCY =
            "(сом(?:ов|а|дон)?|kgs|som|⃀|usd|\\$|eur|€|rub|руб(?:лей|ля|\\.)?|₽|kzt|тенге|₸|[сc])(?![a-zа-яёa-z])"
        private const val PREFIX = "(?<![a-zа-яё])(kgs|usd|eur|rub|kzt|\\$|€|₽|₸)"
        /** «500 сом» or, as in Google Wallet, «KGS 500.00». */
        private val PATTERN = Regex(
            "(?<![\\d*•.,:])([+\\-−–]?)\\s?(?:$NUMBER\\s*$CURRENCY|$PREFIX\\s?$NUMBER)",
            RegexOption.IGNORE_CASE
        )
        private val PHONE = Regex("\\+?\\s?996[\\s\\-()]*\\d{3}[\\s\\-()]*\\d{2,3}[\\s\\-]*\\d{2,3}[\\s\\-]*\\d{0,2}(?!\\d)")
        private val PLAIN_NUMBER = Regex("^[+\\-−–]?\\s?$NUMBER$")

        /** Same length as [text], so the positions stay valid. */
        fun clean(text: String): String {
            val spaced = text.map { if (it.isWhitespace() || it in "\u00A0\u202F\u2007\u2009\u200A") (if (it == '\n') '\n' else ' ') else it }
                .joinToString("")
            return PHONE.replace(spaced) { " ".repeat(it.value.length) }
        }

        fun findAll(text: String): List<Money> = PATTERN.findAll(clean(text)).mapNotNull { match ->
            val amount = number(match.groupValues[2].ifEmpty { match.groupValues[5] }) ?: return@mapNotNull null
            Money(
                amount = amount,
                currency = currencyCode(match.groupValues[3].ifEmpty { match.groupValues[4] }),
                sign = when (match.groupValues[1]) {
                    "+" -> 1
                    "" -> 0
                    else -> -1
                },
                start = match.range.first,
                end = match.range.last + 1
            )
        }.toList()

        private val CODE_FIRST = Regex("$PREFIX\\s?$NUMBER(?=\\s|$)", RegexOption.IGNORE_CASE)

        /** «ASIA 45-2 KGS 159.98»: the number of the shop before the currency is not the sum. */
        fun codeFirst(text: String): Money? = CODE_FIRST.find(clean(text))?.let { match ->
            number(match.groupValues[2])?.let { Money(it, currencyCode(match.groupValues[1]), 0, match.range.first, match.range.last + 1) }
        }

        /** The whole text is a number, as in the field for the sum. */
        fun plainNumber(text: String): Double? =
            PLAIN_NUMBER.find(clean(text).trim())?.let { number(it.groupValues[1]) }

        private fun number(raw: String): Double? {
            val isEnglish = Regex("\\d{1,3}(?:,\\d{3})+(?:\\.\\d+)?").matches(raw)
            val plain = if (isEnglish) raw.replace(",", "") else raw.replace(" ", "").replace(',', '.')
            return plain.toDoubleOrNull()?.takeIf { it < 100_000_000 }
        }

        private fun currencyCode(raw: String): String {
            val lower = raw.lowercase(Locale.ROOT)
            return when {
                lower == "usd" || lower == "$" -> "USD"
                lower == "eur" || lower == "€" -> "EUR"
                lower.startsWith("ru") || lower.startsWith("ру") || lower == "₽" -> "RUB"
                lower == "kzt" || lower == "тенге" || lower == "₸" -> "KZT"
                else -> "KGS"
            }
        }
    }
}
