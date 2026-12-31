package com.example.finance_management

import java.util.Locale

/** A bank or wallet whose app and messages are read. */
data class Bank(
    /** Shown to the person. lib/models/bank.dart recognises the same names. */
    val name: String,
    /** Full package names, checked against Google Play. */
    val packages: Set<String> = emptySet(),
    /** Beginnings of a part of a package name, for apps not listed above. */
    val packageWords: List<String> = emptyList(),
    /** Beginnings of a word in the sender or the title of a message. */
    val senderWords: List<String> = emptyList(),
    /** Short numbers the bank sends SMS from. */
    val smsNumbers: Set<String> = emptySet()
)

/** Banks of Kyrgyzstan and the rules for reading their messages. */
object BankPatternConfig {

    /** A payment on the screen and the push about it arrive within this time. */
    const val DEFAULT_TTL_MS: Long = 15 * 60 * 1000L

    val BANKS = listOf(
        Bank(
            "MBank",
            packages = setOf("com.maanavan.mb_kyrgyzstan"),
            packageWords = listOf("mbank", "cbk"),
            senderWords = listOf("mbank", "мбанк"),
            smsNumbers = setOf("1444")
        ),
        Bank(
            "Bakai",
            packages = setOf("kg.bta.mobilebank2", "kg.bakai.mib", "kg.business.bakai"),
            packageWords = listOf("bakai"),
            senderWords = listOf("bakai", "бакай"),
            smsNumbers = setOf("2929")
        ),
        Bank(
            "Simbank",
            packages = setOf("com.doscredo.simbank"),
            packageWords = listOf("simbank", "doscredo"),
            senderWords = listOf("simbank", "симбанк", "doscredo", "дос-кредо", "доскредо")
        ),
        Bank(
            "Optima",
            packages = setOf("kz.optimabank.optima24", "kg.optima.business.android"),
            packageWords = listOf("optima"),
            senderWords = listOf("optima", "оптима"),
            smsNumbers = setOf("2424")
        ),
        Bank("Demir Bank", packageWords = listOf("demir"), senderWords = listOf("demir", "демир")),
        Bank("Eldik Bank", packageWords = listOf("eldik", "rsk"), senderWords = listOf("eldik", "элдик", "rsk", "рск")),
        Bank("Айыл Банк", packageWords = listOf("ayil", "aiyl"), senderWords = listOf("айыл", "ayil", "aiyl")),
        Bank("KICB", packageWords = listOf("kicb"), senderWords = listOf("kicb")),
        Bank("Компаньон", packageWords = listOf("kompanion"), senderWords = listOf("kompanion", "компаньон")),
        Bank("FINCA", packageWords = listOf("finca"), senderWords = listOf("finca", "финка")),
        Bank("Керемет Банк", packageWords = listOf("keremet"), senderWords = listOf("keremet", "керемет")),
        Bank("Halyk", packageWords = listOf("halyk"), senderWords = listOf("halyk", "халык")),
        Bank("О!Деньги", packages = setOf("kg.nurtelecom.myo"), packageWords = listOf("dengi"), senderWords = listOf("о!деньги", "о! деньги", "o!dengi")),
        Bank("MegaPay", packageWords = listOf("megapay"), senderWords = listOf("megapay", "мегапей"))
    )

    /**
     * Wallets that pay by touching the terminal. On most phones, those of Honor
     * among them, it is Google Wallet; its messages may come from Google Play services.
     */
    private val TRUSTED_WALLETS = setOf(
        "com.google.android.apps.walletnfcrel", "com.samsung.android.spay", "com.samsung.android.spaylite"
    )
    private const val PLAY_SERVICES = "com.google.android.gms"
    /** Wallets of the makers. «Wallet» alone is not enough: those of cryptocurrencies are called so too. */
    private val MAKER_WALLET = Regex("^com\\.(?:huawei|honor|hihonor|vivo|mipay|miui|xiaomi|coloros|heytap|finshell|oppo|oneplus)\\.(?:.*\\.)?wallet")

    fun bankByPackage(pkg: String): Bank? {
        val lower = pkg.lowercase(Locale.ROOT)
        BANKS.firstOrNull { lower in it.packages }?.let { return it }
        val parts = lower.split('.', '_')
        return BANKS.firstOrNull { bank ->
            bank.packageWords.any { word -> parts.any { it.startsWith(word) } }
        }
    }

    /** The bank by the sender of an SMS or the title of a message. */
    fun bankBySender(sender: String): Bank? {
        val lower = sender.trim().lowercase(Locale.ROOT)
        if (lower.isEmpty()) return null
        return BANKS.firstOrNull { bank ->
            lower in bank.smsNumbers || bank.senderWords.any { startsAWord(lower, it) }
        }
    }

    private fun startsAWord(text: String, word: String): Boolean {
        var at = text.indexOf(word)
        while (at >= 0) {
            if (at == 0 || !text[at - 1].isLetterOrDigit()) return true
            at = text.indexOf(word, at + 1)
        }
        return false
    }

    fun isBankApp(pkg: String): Boolean = bankByPackage(pkg) != null

    fun isTrustedWallet(pkg: String): Boolean = pkg.lowercase(Locale.ROOT) in TRUSTED_WALLETS

    /** The rest are read only when they name the card. */
    fun isWallet(pkg: String): Boolean =
        isTrustedWallet(pkg) || pkg.lowercase(Locale.ROOT).let { it == PLAY_SERVICES || MAKER_WALLET.containsMatchIn(it) }

    fun isSmsApp(pkg: String): Boolean {
        val lower = pkg.lowercase(Locale.ROOT)
        return lower.contains("messaging") || lower.contains("mms") || lower.contains("sms")
    }

    /** Buttons that send the money. */
    val TRANSFER_ACTION_BUTTONS = listOf("перевести", "оплатить", "подтвердить", "отправить", "которуу", "төлөө")

    // --- Messages -----------------------------------------------------------

    private val ACTION = Regex(
        "оплат|оплачен|покупк|списан|перевод|перевел|перевёл|пополнен|зачислен|поступ|снятие|снят[оаы]|(?:выдач[аи]|выдан[оы]?) наличн|внесен|withdrawal|(?<![a-z])atm(?![a-z])|банкомат|возврат|" +
            "зарплат|заработн|төлөм|которул|толукталды|түштү|oplat|pokupk|spisan|perevod|popoln|zachisl|purchase|payment|paid|" +
            "(?<![а-яё])приход(?![а-яё])|пришл[иоа]|получен[оы]?(?![а-яё])|вы получили|отправил|возвращ[её]н|credited|debited|received|refund|charged|sent you"
    )
    private val SECRET_CODE = Regex(
        "код подтвержд|код для|код:|кодуңуз|одноразов|никому не (?:сообщ|говор|показ)|смс-код|sms-код|otp|parol|пароль|verification code"
    )
    private val DECLINED = Regex(
        "отклон[её]н|отказ|недостаточно средств|не удалось|не прошл|не выполнен|не провед[её]н|отмен[её]н|declined|insufficient|not completed|didn.t go through"
    )
    private val PROMO = Regex(
        "акци[яию]|скидк|розыгрыш|выигра|оформите|оформи |получите|получи |подключите|успейте|приглас|одобрен|предлага|" +
            "без комиссии до|новые возможности|доступно обновление|оцените|переводите|оплачивайте|платите"
    )

    /** True for messages that name a sum but report no completed payment. */
    fun isNotAPayment(text: String): Boolean {
        if (isSecretOrDeclined(text)) return true
        if (!ACTION.containsMatchIn(text.lowercase(Locale.ROOT)) && !Money.findAll(text).any { it.sign != 0 }) return true
        return isAdvert(text)
    }

    fun isSecretOrDeclined(text: String): Boolean {
        val lower = text.lowercase(Locale.ROOT)
        return SECRET_CODE.containsMatchIn(lower) || DECLINED.containsMatchIn(lower)
    }

    /** A real message names the card or the balance. An advert does not. */
    fun isAdvert(text: String): Boolean {
        val lower = text.lowercase(Locale.ROOT)
        val hasAccount = BankScreenParser.maskOf(text) != null || BALANCE.containsMatchIn(lower)
        return PROMO.containsMatchIn(lower) && !hasAccount
    }

    // «Пополнение баланса MegaCom 200 сом» is a payment.
    private val BALANCE = Regex("(?<!пополнени[ея] )баланс|остаток|доступно|калдык|жеткиликтүү|balans|ostatok|dostupno")
    private val NOT_THE_SUM = Regex("комисси|кэшбэк|кешбэк|cashback|бонус|лимит|(?:^|\\s)до\\s*$|курс")

    /** The sum of the payment: not the balance, the fee or the cashback. */
    fun extractTransactionAmount(text: String): Money? {
        val sums = Money.findAll(text).filter { it.amount > 0 && !isExcluded(it.labelIn(text)) }
        return sums.firstOrNull { it.currency == "KGS" } ?: sums.firstOrNull()
    }

    /** The balance named in a message. */
    fun balanceIn(text: String): Double? =
        Money.findAll(text).firstOrNull { it.currency == "KGS" && BALANCE.containsMatchIn(it.labelIn(text)) }?.amount

    /** «Ваш баланс 5 000 сом»: nothing was paid, but the balance is known. */
    fun isBalanceMessage(text: String): Boolean {
        val lower = text.lowercase(Locale.ROOT)
        return balanceIn(text) != null && extractTransactionAmount(text) == null && !PROMO.containsMatchIn(lower)
    }

    private fun isExcluded(label: String): Boolean =
        BALANCE.containsMatchIn(label) || NOT_THE_SUM.containsMatchIn(label)

    /**
     * Whether the money came in. A top-up of a phone is an expense, although
     * it is called the same as a top-up of the card.
     */
    fun isIncome(text: String, amount: Money? = extractTransactionAmount(text)): Boolean {
        val lower = text.lowercase(Locale.ROOT)
        if (INCOME.containsMatchIn(lower)) return true
        if (amount != null && amount.sign != 0) return amount.sign > 0
        if (EXPENSE.containsMatchIn(lower)) return false
        return TOP_UP.containsMatchIn(lower)
    }

    private val INCOME = Regex(
        "зарплат|заработн|(?:^|\\s)з/п|salary|аванс|вам перев|перевод от |перевели вам|входящ|возврат|vozvrat|" +
            "поступил|поступлен|perevod ot|postupil|түштү|(?<![а-яё])приход(?![а-яё])|(?:вам|к вам) приш|пришл[иоа] |вам отправ|отправил[аи]? вам|вы получили|получен[оы]?(?![а-яё])|" +
            "возвращ[её]н|на ваш[уае]? (?:карт|сч[её]т|кошел)|зачислен[а-я]* (?:вам|на (?:карт|сч[её]т)(?![а-я]* получател))|" +
            "credited|you received|you.ve received|refund|sent you"
    )
    private val EXPENSE = Regex(
        "оплат|покупк|списан|снятие|снят[оаы]|(?:выдач[аи]|выдан[оы]?) наличн|перевод клиент|перевод на |перевод отправлен|вы перевели|" +
            "пополнен[а-я]* (?:баланса|телефон|мобильн|номер|о!|megacom|мегаком|beeline|билайн)|" +
            "oplat|pokupk|spisan|төлөм|debited|charged|зачислен[а-я]* (?:на сч[её]т |на карту )?получател"
    )
    private val TOP_UP = Regex("пополнен|зачислен|начислен|внесен|popoln|zachisl|толукталды|которулган")
}
