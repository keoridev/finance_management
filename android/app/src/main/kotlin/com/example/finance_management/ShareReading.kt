package com.example.finance_management

/**
 * What a receipt or a screenshot shared into the app says. The same rules as
 * for a bank screen, so a shared picture and a read screen agree.
 * Knows nothing about Android.
 */
object ShareReading {

    /** Recognition writes «сом» with Latin look-alikes. */
    private val LOOKALIKE_SOM = Regex("(?<=\\d)(\\s?)(?:[cс][oо0][mм])(?![\\p{L}\\d])", RegexOption.IGNORE_CASE)

    /** The logo «MBANK» is often read as «МВАМК». */
    private val LOOKALIKE_MBANK = Regex("(?<![\\p{L}\\d])[мm][вb][аa][мnн][кk](?![\\p{L}\\d])", RegexOption.IGNORE_CASE)

    /** «1 250,00»: a sum is often printed without a currency. */
    private val DECIMAL_SUM = Regex("(?<![\\d.,])(?:\\d{1,3}(?: \\d{3})+|\\d+)[.,]\\d{2}(?![\\d.,])")

    /** A picture gives «Получатель Народный» as one line, a screen gives two. */
    private val LABELLED = Regex(
        "^(получатель|кому|отправитель|от кого|торговая точка|магазин|списано с|со сч[её]та|с карты|откуда|куда|на карту|сумма|дата)" +
            "(?::\\s*|\\s+)(\\S.*)$",
        RegexOption.IGNORE_CASE
    )

    fun linesOf(text: String): List<String> =
        BankScreenParser.linesOf(LOOKALIKE_MBANK.replace(LOOKALIKE_SOM.replace(text, "$1сом"), "MBank"))
            .flatMap { line ->
                LABELLED.matchEntire(line.trim())?.destructured?.let { (label, value) -> listOf(label, value) }
                    ?: listOf(line)
            }

    fun describe(text: String): Map<String, Any?> {
        val lines = linesOf(text)
        val accounts = BankScreenParser.accounts(lines)
        val screen = BankScreenParser.screenOf(lines)
        val receipt = if (screen == BankScreen.ACCOUNTS) null else BankScreenParser.receipt(lines)
        return mapOf(
            "text" to lines.joinToString("\n"),
            "isBalance" to (screen == BankScreen.ACCOUNTS && accounts.isNotEmpty()),
            "balances" to accounts.map { mapOf("digits" to it.digits, "balance" to it.balance) },
            "amount" to receipt?.amount?.amount,
            "currency" to receipt?.amount?.currency,
            "isIncome" to (receipt?.isIncome ?: false),
            "merchant" to receipt?.merchant,
            "cardDigits" to receipt?.cardDigits,
            "balanceAfter" to receipt?.balanceAfter,
            "candidates" to candidates(lines)
        )
    }

    /** Sums the person can choose from when none was recognised for sure. */
    private fun candidates(lines: List<String>): List<Double> = lines
        .flatMap { line ->
            Money.findAll(line).map { it.amount } +
                DECIMAL_SUM.findAll(line).mapNotNull { Money.plainNumber(it.value) }
        }
        .filter { it > 0 }
        .distinct()
        .take(8)
}
