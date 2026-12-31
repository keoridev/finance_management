package com.example.finance_management

import java.util.Locale

/** What a notification of a bank, a wallet or an SMS says. */
data class BankNote(
    val verdict: Verdict,
    /** The words the operation is read from, kept as its source. */
    val message: String,
    val bank: String?,
    /** The shop, when the notification names it in a place of its own. */
    val merchant: String?,
    val digits: String?,
    val balance: Double?,
    val sum: Money?,
    val isIncome: Boolean
) {
    enum class Verdict {
        PAYMENT,
        /** Only the balance is told. */
        BALANCE,
        /** There is a sum, but not a word on what happened to it. */
        UNCLEAR,
        NOTHING
    }

    companion object {
        /** Money came: Simbank writes «🤑 5 с» and the name of the sender, without a word or a sign. */
        private val CAME = Regex("🤑|💰|📥|➕")
        private val REFUND = Regex("возврат|refund|returned")
        /** A line that names the card or the wallet, not the shop. */
        private val CARD_WORDS = Regex(
            "(?<![a-zа-яё])(?:visa|mastercard|elcart|элкарт|карт[аыоуй]{1,2}|card|debit|credit|(?:google |samsung |huawei |honor )?(?:pay|wallet)|" +
                "кошел[её]к|оплат[аыо]|оплачено|плат[её]ж|покупка|payment|purchase|paid|spent)(?![a-zа-яё])"
        )
        private val EDGES = Regex("^[\\s\"'«:,.;\\-–−]+|[\\s\"'»:,.;\\-–−]+$")

        /** Null when the app is neither a bank, nor a wallet, nor an SMS of a bank. */
        fun read(pkg: String, title: String, text: String, bigText: String): BankNote? {
            val body = if (bigText.contains(text)) bigText else listOf(text, bigText).filter { it.isNotEmpty() }.joinToString(". ")
            if (BankPatternConfig.isWallet(pkg)) return ofWallet(pkg, title, body)
            // Any app may name a bank in its title, so only SMS are trusted by sender.
            val bank = BankPatternConfig.bankByPackage(pkg)
                ?: (if (BankPatternConfig.isSmsApp(pkg)) BankPatternConfig.bankBySender(title) else null)
                ?: return null
            return ofBank(bank.name, title, body)
        }

        private fun ofBank(bank: String, title: String, body: String): BankNote {
            // The title may hold the sum («−500 с») or the shop, not only the name of the bank.
            val isNamed = title.isEmpty() || title in body || BankPatternConfig.bankBySender(title) != null
            val message = if (isNamed) body else "$title. $body"
            val sum = BankPatternConfig.extractTransactionAmount(message)
            val hasCome = isBareSum(title) && CAME.containsMatchIn(title)
            val verdict = when {
                BankPatternConfig.isSecretOrDeclined(message) -> Verdict.NOTHING
                hasCome && !BankPatternConfig.isAdvert(message) -> Verdict.PAYMENT
                !BankPatternConfig.isNotAPayment(message) -> if (sum == null) Verdict.NOTHING else Verdict.PAYMENT
                BankPatternConfig.isBalanceMessage(message) -> Verdict.BALANCE
                sum != null && !BankPatternConfig.isAdvert(message) -> Verdict.UNCLEAR
                else -> Verdict.NOTHING
            }
            return BankNote(
                verdict, message, bank, null, BankScreenParser.maskOf(message), BankPatternConfig.balanceIn(message), sum,
                hasCome || BankPatternConfig.isIncome(message, sum)
            )
        }

        /** Nothing but a sum: «🤑 5 с». */
        fun isBareSum(title: String): Boolean {
            val sum = Money.findAll(title).singleOrNull() ?: return false
            return title.removeRange(sum.start, sum.end).none { it.isLetterOrDigit() }
        }

        /**
         * A wallet names the card, and the bank only in the name of the card.
         * Google writes the shop in the title and «159,98 KGS с карты Simbank ••3570»
         * in the text; Samsung the card in the title and «ASIA 45-2 KGS 159.98» in the text.
         */
        private fun ofWallet(pkg: String, title: String, body: String): BankNote {
            val message = listOf(title, body).filter { it.isNotEmpty() }.joinToString(". ")
            val inBody = BankPatternConfig.extractTransactionAmount(body)?.let { sum ->
                if (body.take(sum.start).isBlank()) sum else Money.codeFirst(body) ?: sum
            }
            val sum = inBody ?: BankPatternConfig.extractTransactionAmount(message)
            val digits = BankScreenParser.maskOf(message)

            val before = inBody?.let { body.substring(0, it.start).trimEnd().substringAfterLast('\n').replace(EDGES, "") }.orEmpty()
            val after = inBody?.let { body.substring(it.end) }.orEmpty()
            // A shop may be called like a bank: with the sum first the title is not the card.
            val isSumFirst = inBody != null && body.take(inBody.start).isBlank()
            val isShopInTitle = title.isNotEmpty() && Money.findAll(title).isEmpty() && !isCardName(title, mayBeBank = !isSumFirst)
            val merchant = when {
                isShopInTitle -> title
                before.count { it.isLetter() } > 1 && !isCardName(before) -> before
                else -> null
            }
            val bank = BankPatternConfig.bankBySender(if (isShopInTitle) body else "$title $after")?.name

            // Not every sum is a payment: «Get $5 back», «100 KGS off».
            val isTold = digits != null || bank != null ||
                BankPatternConfig.isTrustedWallet(pkg) && inBody != null && (before.isEmpty() || after.isBlank())
            val isPayment = sum != null && isTold && !BankPatternConfig.isSecretOrDeclined(message) &&
                !(BankPatternConfig.isAdvert(message) && digits == null)
            return BankNote(
                if (isPayment) Verdict.PAYMENT else Verdict.NOTHING, if (isShopInTitle) body else message,
                bank, merchant, digits, null, sum, REFUND.containsMatchIn(message.lowercase(Locale.ROOT))
            )
        }

        private fun isCardName(line: String, mayBeBank: Boolean = true): Boolean =
            BankScreenParser.maskOf(line) != null || CARD_WORDS.containsMatchIn(line.lowercase(Locale.ROOT)) ||
                mayBeBank && BankPatternConfig.bankBySender(line) != null
    }
}
