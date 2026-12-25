package com.example.finance_management

import java.util.Calendar
import java.util.Locale

/** An account shown on the main screen of a bank. */
data class ScreenAccount(val digits: String?, val balance: Double)

/** A completed payment shown by a bank. */
data class ScreenReceipt(
    val amount: Money,
    /** The shop, the recipient or the sender, or null when not shown. */
    val merchant: String?,
    val isIncome: Boolean,
    val isQr: Boolean,
    val balanceAfter: Double?,
    /** The last digits of the person's own card. */
    val cardDigits: String?
)

enum class BankScreen { ACCOUNTS, RECEIPT, PAYMENT_FORM, ERROR, OTHER }

/**
 * Reads the texts of a bank screen in the order they stand there.
 * Knows nothing about Android, so it is covered by plain unit tests.
 */
object BankScreenParser {

    // --- Texts of the views -------------------------------------------------

    /** Zero-width characters, text direction marks and the line under «с». */
    private val INVISIBLE = Regex("[\\u200B-\\u200F\\u202A-\\u202E\\u2060-\\u2069\\uFEFF\\u0332\\u0331\\u00AD]")

    /** Some apps describe a whole card or tab in one text of several lines. */
    fun linesOf(text: CharSequence?): List<String> =
        if (text == null) emptyList()
        else INVISIBLE.replace(text, "").split('\n').map { it.trim() }.filter { it.isNotEmpty() }

    // --- What kind of screen this is ----------------------------------------

    private val SUCCESS = Regex(
        "(?:перевод|плат[её]ж|операция|транзакция|оплата|покупка)[а-яё ]{0,20} (?:выполнен|отправлен|успеш|соверш[её]н|провед[её]н|прош[её]?л|заверш[её]н|принят)|" +
            "успешн[а-я]+ (?:оплат|перевод|плат[её]ж|операц)|успешно (?:оплачен|отправлен|перевед|выполнен|провед)|" +
            "деньги отправлены|чек операции|электронный чек|квитанция (?:об|по)|" +
            "(?:поделиться|сохранить|скачать|отправить) (?:чек|квитанц)|акча которулду|төлөм аткарылды|төлөм ийгиликтүү"
    )
    private val ERROR = Regex("ошибка|недостаточно средств|отклон[её]н|не удалось|повторите попытку|лимит исчерпан|не выполнен")
    private val ACCOUNTS_TITLE = Regex(
        "мо[ий] (?:карты|счета|продукты|банк)|счета и карты|карты и счета|карт-сч[её]т|общий баланс|менин карталарым"
    )
    private val HISTORY_TITLE = Regex("^(?:история(?: (?:операций|платежей|переводов))?|выписка|все операции|операции|тарых)$")
    private val TABS = setOf(
        "главная", "главный", "башкы", "башкы бет", "платежи", "переводы", "история", "сервисы", "карты", "профиль",
        "меню", "ещё", "еще", "чат", "маркет", "mmarket", "витрина", "продукты", "банк", "төлөмдөр", "которуулар"
    )
    /** «Главная, вкладка 1 из 5» is the tab «Главная». */
    private val TAB_SUFFIX = Regex("[,.]?\\s*(?:\\(?(?:вкладка|tab|выбрано|selected).*|\\d+ из \\d+.*)$")
    private fun isTab(line: String) = line in TABS || line.replace(TAB_SUFFIX, "").trimEnd(',', ' ') in TABS

    /** Words that stand only next to the money on an account. */
    private val BALANCE_WORD = Regex("баланс|доступно|остаток|калдык")

    private val FORM = Regex(
        "введите сумму|сумма перевода|сумма плат|сумма к |к оплате|подтвердит|подтверждение|перевести|оплатить|оформить заказ"
    )

    private val SUM_FIELD = Regex("введите сумму|сумма перевода|сумма плат[её]жа|подтвердите (?:перевод|плат[её]ж|оплату)")
    private val RECEIPT_FIELDS = setOf(
        "получатель", "отправитель", "комиссия", "сумма", "итого", "дата", "дата и время", "статус", "торговая точка",
        "со счета", "со счёта", "откуда", "куда", "номер операции", "номер квитанции", "номер чека"
    )
    private val RECEIPT_BUTTONS = Regex("(?:поделиться|сохранить|скачать|отправить) (?:чек|квитанц)|чек операции|электронный чек")

    fun screenOf(texts: List<String>): BankScreen {
        val lines = texts.map { it.trim().lowercase(Locale.ROOT) }
        val all = lines.joinToString(" ")
        val tabs = lines.filter(::isTab).distinct().size
        val isHistory = lines.any { HISTORY_TITLE.matches(it) } && moneyIn(texts).size > 2

        // Some banks keep the tab bar under the receipt. The main screen with its
        // last operations has no fields of a receipt.
        val fields = lines.map { it.trimEnd(':', ' ') }.filter { it in RECEIPT_FIELDS }.distinct().size
        val isReceipt = tabs < 2 || fields >= 2 || RECEIPT_BUTTONS.containsMatchIn(all)

        return when {
            SUCCESS.containsMatchIn(all) && isReceipt && !isHistory -> BankScreen.RECEIPT
            ERROR.containsMatchIn(all) && tabs < 2 -> BankScreen.ERROR
            isHistory && tabs < 2 -> BankScreen.OTHER
            SUM_FIELD.containsMatchIn(all) || "сумма" in lines && FORM.containsMatchIn(all) -> BankScreen.PAYMENT_FORM
            tabs >= 2 || ACCOUNTS_TITLE.containsMatchIn(all) && !FORM.containsMatchIn(all) -> BankScreen.ACCOUNTS
            FORM.containsMatchIn(all) -> BankScreen.PAYMENT_FORM
            // The tabs may be pictures without names.
            !isHistory && fields == 0 && BALANCE_WORD.containsMatchIn(all) && accounts(texts).isNotEmpty() -> BankScreen.ACCOUNTS
            else -> BankScreen.OTHER
        }
    }

    // --- Accounts -----------------------------------------------------------

    /** «•• 1234», «*1234», «4169 58** **** 1234». */
    private val MASK = Regex("(?:[•*·●∙]\\s?|\\.{2,}\\s?|[xх]{2,})(\\d{4})(?!\\d)", RegexOption.IGNORE_CASE)

    fun maskOf(text: String): String? = MASK.find(text)?.groupValues?.get(1)

    /** Money that is not on the account: credit limits, spending, adverts. */
    private val NOT_A_BALANCE = Regex(
        "кредит|лимит|рассроч|долг|задолж|депозит|вклад|кэшбэк|кешбэк|cashback|бонус|балл|расход|трат|потрач|поступлен|" +
            "за (?:январ|феврал|март|апрел|ма[йя]|июн|июл|август|сентябр|октябр|ноябр|декабр|месяц|недел|сегодня)|" +
            "приз|акци|скидк|выигра|курс|покупк|продаж|плат[её]ж|перевод|оплат|цена|стоимость|комисси|(?:^|\\s)(?:до|от)\\s*$"
    )
    /** Adverts call to do something: «Закажите карту», «Откройте счёт». */
    private val ADVERT = Regex(
        "оформи|закаж|получи(?:те)?(?![а-яё])|открой|подключи|пригласи|успей|выгодн|бесплатн|подар|рефинанс|за[йё]м|" +
            "предложени|новинк|%|годовых"
    )
    private val ADVERT_BELOW = Regex("%|годовых|на срок|на любые|в месяц|без залога|без справок")

    private val TOTAL = Regex("общий|всего|итого|все счета|все карты|жалпы")
    private val ACCOUNT_LABEL = Regex("баланс|доступно|остаток|сч[её]т|карт|кошел|калдык|эсеп")
    private val HIDDEN_SUM = Regex("^[•*·●∙]{2,}\\s*(?:сом|kgs|⃀|[сc])?$|показать баланс")
    private const val MAX_DISTANCE = 5

    private class Line(val text: String, val money: Money?, val mask: String?) {
        val lower = text.lowercase(Locale.ROOT)
    }

    /** The person has hidden the sums in the bank itself. */
    fun isBalanceHidden(texts: List<String>): Boolean =
        texts.any { HIDDEN_SUM.containsMatchIn(it.trim().lowercase(Locale.ROOT)) }

    fun accounts(texts: List<String>): List<ScreenAccount> {
        val joined = joinSplitSums(texts)
        val named = accountsIn(joined.map { Line(it, Money.findAll(it).firstOrNull(), maskOf(it)) })
        if (named.isNotEmpty()) return named
        // The sign of the som may be a picture: «43 315,20» alone.
        return accountsIn(joined.map { Line(it, Money.findAll(it).firstOrNull() ?: bareSum(it), maskOf(it)) })
    }

    /** The sum that begins in the text number [index]. */
    fun sumAt(texts: List<String>, index: Int): Double? {
        val line = joinSplitSums(texts.drop(index)).firstOrNull() ?: return null
        val money = Money.findAll(line).firstOrNull()
        return if (money != null) money.amount.takeIf { money.sign >= 0 && money.currency == "KGS" }
        else Money.plainNumber(line)?.takeIf { !line.startsWith("-") && !line.startsWith("−") }
    }

    private val BARE_SUM = Regex("^(?:\\d{1,3}(?:[ ,]\\d{3})+(?:[.,]\\d{1,2})?|\\d+[.,]\\d{2})$")

    private fun bareSum(text: String): Money? =
        if (!BARE_SUM.matches(text)) null else Money.plainNumber(text)?.let { Money(it, "KGS", 0, 0, text.length) }

    private fun accountsIn(lines: List<Line>): List<ScreenAccount> {
        val sums = lines.indices.filter { lines[it].money != null && !isForeignToAccounts(lines, it) }
        val masks = lines.indices.filter { lines[it].mask != null }

        val paired = pairCardsWithSums(lines, masks, sums)
        if (masks.isNotEmpty() && paired.isNotEmpty()) {
            return paired.mapNotNull { (mask, sum) ->
                val money = lines[sum].money!!
                val isCredit = (minOf(mask, sum) - 1..maxOf(mask, sum)).any {
                    it in lines.indices && Regex("кредит|рассроч|депозит|вклад").containsMatchIn(lines[it].lower)
                }
                if (isCredit || money.currency != "KGS" || money.sign < 0) null
                else ScreenAccount(lines[mask].mask, money.amount)
            }.distinctBy { it.digits }
        }

        // No card numbers: take the sum next to «Баланс», «Доступно», «Счёт».
        val som = sums.filter { lines[it].money!!.currency == "KGS" && lines[it].money!!.sign >= 0 }
        val labelled = som.filter { ACCOUNT_LABEL.containsMatchIn(contextOf(lines, it)) }
        // «Доступно» and «Баланс» say more than the word «карта» nearby.
        val own = labelled.firstOrNull { BALANCE_WORD.containsMatchIn(contextOf(lines, it)) && !TOTAL.containsMatchIn(contextOf(lines, it)) }
            ?: labelled.firstOrNull { !TOTAL.containsMatchIn(contextOf(lines, it)) } ?: labelled.firstOrNull()
            // The main screen often shows the sum alone, in large print. Below
            // the first line of the operations a sum is no longer the balance,
            // and several such sums are prices of a shop.
            ?: lines.indices.firstOrNull { HISTORY_TITLE.matches(lines[it].lower) && !isBottomTab(lines, it) }.let { end ->
                som.filter { i ->
                    val money = lines[i].money!!
                    money.sign == 0 && (end == null || i < end) &&
                        lines.getOrNull(i + 1)?.let { ADVERT_BELOW.containsMatchIn(it.lower) } != true &&
                        lines[i].text.length - (money.end - money.start) <= 1
                }.singleOrNull()
            }
        return listOfNotNull(own?.let { ScreenAccount(null, lines[it].money!!.amount) })
    }

    /** «История» is also the name of a tab, next to other tabs. */
    private fun isBottomTab(lines: List<Line>, i: Int): Boolean =
        listOf(i - 1, i + 1).any { n -> lines.getOrNull(n)?.let { isTab(it.lower) } == true }

    /** The text of the line before the sum and the line above it. */
    private fun contextOf(lines: List<Line>, i: Int): String {
        val own = lines[i].money!!.labelIn(lines[i].text)
        // The name of a tab, such as «Платежи», says nothing about the sum.
        val above = lines.getOrNull(i - 1)?.takeIf { it.money == null && !isTab(it.lower) }?.lower ?: ""
        return "$above $own"
    }

    private fun isForeignToAccounts(lines: List<Line>, i: Int): Boolean =
        NOT_A_BALANCE.containsMatchIn(contextOf(lines, i)) ||
            ADVERT.containsMatchIn(contextOf(lines, i)) ||
            NOT_A_BALANCE.containsMatchIn(lines[i].lower.substring(lines[i].money!!.end.coerceAtMost(lines[i].lower.length)))

    /**
     * Some banks put the sum under the card number, others above it. The layout
     * that gives a sum to more cards is the right one.
     */
    private fun pairCardsWithSums(lines: List<Line>, masks: List<Int>, sums: List<Int>): List<Pair<Int, Int>> {
        fun isTotal(i: Int) = TOTAL.containsMatchIn(contextOf(lines, i))
        val usable = sums.filterNot(::isTotal)
        val below = masks.mapIndexedNotNull { n, mask ->
            val next = masks.getOrElse(n + 1) { lines.size }
            usable.firstOrNull { (it > mask || it == mask) && it < next && it - mask <= MAX_DISTANCE }?.let { mask to it }
        }
        val above = masks.mapIndexedNotNull { n, mask ->
            val previous = if (n == 0) -1 else masks[n - 1]
            usable.lastOrNull { it <= mask && it > previous && mask - it <= MAX_DISTANCE }?.let { mask to it }
        }
        return if (above.size > below.size) above else below
    }

    // --- Payments -----------------------------------------------------------

    private val NOT_THE_PAYMENT = Regex(
        "баланс|остаток|доступно|калдык|кэшбэк|кешбэк|cashback|бонус|балл|лимит|курс|скидк|приз|акци|(?:^|\\s)до\\s*$"
    )
    private val FEE = Regex("комисси")
    private val WITH_FEE = Regex("(?:с|вкл[а-я.]*|уч[её]том) комисси")
    private val FULL_SUM = Regex("итого|списано|сумма списания|всего|к оплате")
    private val SUM = Regex("сумма|оплачено|переведено|отправлено|зачислено|суммасы")

    /** The sum that left or reached the account. */
    fun paymentAmount(texts: List<String>): Money? = rankedAmount(texts)?.first

    /** The sum on a form before the payment, where the account to pay from also stands. */
    fun typedAmount(texts: List<String>): Double? {
        val ranked = rankedAmount(texts)
        if (ranked != null && ranked.second <= 1) return ranked.first.amount
        val typed = texts.filter { it.trim().length <= 10 && !it.trim().startsWith("0") }
            .mapNotNull(Money::plainNumber).filter { it > 0 }.distinct()
        return typed.singleOrNull()
    }

    private fun rankedAmount(texts: List<String>): Pair<Money, Int>? {
        val lines = joinSplitSums(texts)
        var best: Money? = null
        var bestRank = Int.MAX_VALUE
        for (i in lines.indices) {
            val above = lines.getOrNull(i - 1)?.takeIf { Money.findAll(it).isEmpty() }?.lowercase(Locale.ROOT) ?: ""
            val found = Money.findAll(lines[i]).ifEmpty {
                // The field for the sum holds a bare number under its label.
                val number = Money.plainNumber(lines[i])
                if (number != null && Regex("сумма|итого|к оплате").containsMatchIn(above)) {
                    listOf(Money(number, "KGS", 0, 0, lines[i].length))
                } else emptyList()
            }
            for (money in found) {
                if (money.amount <= 0) continue
                val own = money.labelIn(lines[i])
                val label = if (own.isBlank()) above else own
                if (NOT_THE_PAYMENT.containsMatchIn(label)) continue
                if (FEE.containsMatchIn(label) && !WITH_FEE.containsMatchIn(label)) continue
                var rank = when {
                    FULL_SUM.containsMatchIn(label) || WITH_FEE.containsMatchIn(label) -> 0
                    SUM.containsMatchIn(label) -> 1
                    money.sign != 0 -> 2
                    else -> 3
                }
                if (money.currency != "KGS") rank += 4
                if (rank < bestRank) {
                    best = money
                    bestRank = rank
                }
            }
        }
        return best?.let { it to bestRank }
    }

    private val SHOP_LABELS = listOf(
        "торговая точка", "магазин", "мерчант", "продавец", "заведение", "наименование", "поставщик", "услуга",
        "получатель платежа", "получатель", "имя получателя", "фио получателя", "кому", "клиент", "перевод клиенту",
        "алуучу", "оплата по qr", "назначение", "назначение платежа"
    )
    private val SENDER_LABELS = listOf("отправитель", "имя отправителя", "фио отправителя", "от кого", "жөнөтүүчү")
    private val OWN_ACCOUNT = Regex("^(?:списано со?(?![а-я])|откуда|со сч[её]та|с карты|сч[её]т списания|карта списания|списать с|источник)")
    private val OWN_ACCOUNT_IN = Regex("^(?:куда|на карту|на сч[её]т|сч[её]т зачисления|карта зачисления)")
    private val SERVICE_TEXT = Regex(
        "^(?:успешно|статус|дата|время|сумма|итого|комисси|чек|квитанц|номер|сч[её]т|карта|баланс|остаток|доступно|готово|" +
            "закрыть|назад|на главную|поделиться|сохранить|скачать|повторить|детали|операци|перевод|плат[её]ж|оплата|" +
            "покупка|получатель|отправитель|кому|от кого|куда|откуда|тип|код|банк|валюта|кэшбэк|бонус|в избранное|создать|показать|" +
            "төлөм|акча|спасибо|деньги)"
    )

    private fun isName(text: String): Boolean {
        val lower = text.trim().lowercase(Locale.ROOT)
        return lower.count { it.isLetter() } >= 3 && lower.length <= 60 && Money.findAll(text).isEmpty() &&
            maskOf(text) == null && dateIn(text, 2000) == null && !SERVICE_TEXT.containsMatchIn(lower)
    }

    private fun valueOf(labels: List<String>, texts: List<String>): String? {
        for (label in labels) {
            for (i in texts.indices) {
                val text = texts[i].trim()
                val lower = text.lowercase(Locale.ROOT)
                if (lower.trimEnd(':', ' ') == label) {
                    val value = texts.getOrNull(i + 1)?.trim() ?: continue
                    if (isName(value)) return value
                } else if (lower.startsWith("$label:")) {
                    val value = text.substring(label.length + 1).trim()
                    if (isName(value)) return value
                }
            }
        }
        return null
    }

    fun receipt(texts: List<String>, fallbackAmount: Double? = null): ScreenReceipt? {
        val amount = paymentAmount(texts) ?: fallbackAmount?.let { Money(it, "KGS", 0, 0, 0) } ?: return null
        val all = texts.joinToString("\n").lowercase(Locale.ROOT)
        val sender = valueOf(SENDER_LABELS, texts)
        val shop = valueOf(SHOP_LABELS, texts)
        val isIncome = when {
            amount.sign != 0 -> amount.sign > 0
            Regex("вам перев|входящий перевод|перевод от |перевод получен|зачисление зарплаты|возврат|пополнение (?:карты|сч[её]та)").containsMatchIn(all) -> true
            else -> false
        }
        return ScreenReceipt(
            amount = amount,
            merchant = (if (isIncome) sender else shop) ?: nameNextToSum(texts),
            isIncome = isIncome,
            isQr = Regex("(?:^|\\s)qr(?:\\s|$)").containsMatchIn(all),
            balanceAfter = balanceAfter(texts),
            cardDigits = ownCard(texts, isIncome)
        )
    }

    /** Without labels the name usually stands right above or below the sum. */
    private fun nameNextToSum(texts: List<String>): String? {
        val lines = joinSplitSums(texts)
        val at = lines.indexOfFirst { Money.findAll(it).isNotEmpty() }
        if (at < 0) return null
        return listOf(at - 1, at + 1).mapNotNull { lines.getOrNull(it)?.trim() }.firstOrNull(::isName)
    }

    private fun balanceAfter(texts: List<String>): Double? {
        val lines = joinSplitSums(texts)
        for (i in lines.indices) {
            for (money in Money.findAll(lines[i])) {
                val own = money.labelIn(lines[i])
                val label = if (own.isBlank()) lines.getOrNull(i - 1)?.lowercase(Locale.ROOT) ?: "" else own
                if (Regex("баланс|остаток|доступно|калдык").containsMatchIn(label) && money.currency == "KGS") return money.amount
            }
        }
        return null
    }

    private fun ownCard(texts: List<String>, isIncome: Boolean): String? {
        val label = if (isIncome) OWN_ACCOUNT_IN else OWN_ACCOUNT
        for (i in texts.indices) {
            if (!label.containsMatchIn(texts[i].trim().lowercase(Locale.ROOT))) continue
            for (offset in 0..2) texts.getOrNull(i + offset)?.let(::maskOf)?.let { return it }
        }
        return null
    }

    // --- Date of the receipt ------------------------------------------------

    private val MONTHS = listOf("янв", "фев", "мар", "апр", "ма", "июн", "июл", "авг", "сен", "окт", "ноя", "дек")
    private val NUMERIC_DATE = Regex("(?<!\\d)(\\d{1,2})[./](\\d{1,2})[./](\\d{4}|\\d{2})(?!\\d)")
    private val WORD_DATE = Regex("(?<!\\d)(\\d{1,2}) (янв|фев|мар|апр|ма[йя]|июн|июл|авг|сен|окт|ноя|дек)[а-я]*\\.?(?:,? (\\d{4}))?")
    private val TIME = Regex("(?<!\\d)([01]?\\d|2[0-3]):([0-5]\\d)")

    private fun dateIn(text: String, thisYear: Int): Triple<Int, Int, Int>? {
        val lower = Money.clean(text).lowercase(Locale.ROOT)
        NUMERIC_DATE.find(lower)?.let {
            val (day, month, year) = it.destructured
            if (month.toInt() in 1..12) return Triple(if (year.length == 2) 2000 + year.toInt() else year.toInt(), month.toInt() - 1, day.toInt())
        }
        WORD_DATE.find(lower)?.let {
            val (day, month, year) = it.destructured
            return Triple(year.toIntOrNull() ?: thisYear, MONTHS.indexOfFirst(month::startsWith), day.toInt())
        }
        return null
    }

    /** A receipt opened from the history must not be recorded as a new payment. */
    fun isOldReceipt(texts: List<String>, now: Long): Boolean {
        val today = Calendar.getInstance().apply { timeInMillis = now }
        val at = texts.indexOfFirst { dateIn(it, today.get(Calendar.YEAR)) != null }
        if (at < 0) return false
        val (year, month, day) = dateIn(texts[at], today.get(Calendar.YEAR))!!
        val time = listOf(at, at + 1).firstNotNullOfOrNull { i ->
            texts.getOrNull(i)?.let { TIME.find(it.replace(NUMERIC_DATE, " ")) }
        }
        if (time == null) {
            return year != today.get(Calendar.YEAR) || month != today.get(Calendar.MONTH) || day != today.get(Calendar.DAY_OF_MONTH)
        }
        val paidAt = Calendar.getInstance().apply {
            clear()
            set(year, month, day, time.groupValues[1].toInt(), time.groupValues[2].toInt())
        }.timeInMillis
        return now - paidAt > BankPatternConfig.DEFAULT_TTL_MS
    }

    // --- Sums split into several views --------------------------------------

    private val WHOLE_PART = Regex("^[+\\-−–]?\\s?\\d[\\d ]*[.,]?$")
    private val FRACTION = Regex("^[.,]?\\d{2}(?:\\s*(?:сом|kgs|⃀|[сc]))?$", RegexOption.IGNORE_CASE)
    private val ONLY_CURRENCY = Regex("^(?:сом|kgs|som|⃀|[сc]|\\$|usd|€|eur|₽|rub|₸|kzt)\\.?$", RegexOption.IGNORE_CASE)

    /** «5 190,» + «66» + «с» are separate views on some screens. */
    private fun joinSplitSums(texts: List<String>): List<String> {
        val lines = mutableListOf<String>()
        var i = 0
        while (i < texts.size) {
            var line = Money.clean(texts[i]).trim()
            if (WHOLE_PART.matches(line)) {
                val next = texts.getOrNull(i + 1)?.let { Money.clean(it).trim() }
                val isFraction = next != null && FRACTION.matches(next) &&
                    (line.last() in ".," || next.first() in ".,")
                if (isFraction) {
                    line += next
                    i++
                } else if (next == "," || next == ".") {
                    // «5 190» + «,» + «66»
                    val tyiyn = texts.getOrNull(i + 2)?.let { Money.clean(it).trim() }
                    if (tyiyn != null && FRACTION.matches(tyiyn) && tyiyn.first().isDigit()) {
                        line += next + tyiyn
                        i += 2
                    }
                }
                val currency = texts.getOrNull(i + 1)?.trim()
                if (currency != null && ONLY_CURRENCY.matches(currency)) {
                    line += " $currency"
                    i++
                }
            }
            lines += line
            i++
        }
        return lines
    }

    private fun moneyIn(texts: List<String>): List<Money> = joinSplitSums(texts).flatMap(Money::findAll)
}
