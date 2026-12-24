package com.example.finance_management

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar

class BankScreenParserTest {
    private fun screen(vararg texts: String) = texts.toList()
    private fun screenOf(vararg texts: String) = BankScreenParser.screenOf(texts.toList())

    @Test
    fun `banks are known by their real packages`() {
        fun name(pkg: String) = BankPatternConfig.bankByPackage(pkg)?.name
        assertEquals("MBank", name("com.maanavan.mb_kyrgyzstan"))
        assertEquals("Bakai", name("kg.bta.mobilebank2"))
        assertEquals("Bakai", name("kg.bakai.mib"))
        assertEquals("Simbank", name("com.doscredo.simbank"))
        assertEquals("Optima", name("kz.optimabank.optima24"))
        assertNull(name("com.google.android.apps.messaging"))
        assertNull(name("com.norsk.weather"))
        assertEquals("Bakai", BankPatternConfig.bankBySender("BAKAI BANK")?.name)
        assertNull(BankPatternConfig.bankBySender("Мама"))
    }

    @Test
    fun `sums are read in every spelling`() {
        fun sum(text: String) = Money.findAll(text).single()
        assertEquals(1250.5, sum("1 250,50 сом").amount, 0.001)
        assertEquals(1250.5, sum("1\u00A0250.50 KGS").amount, 0.001)
        assertEquals(1250.0, sum("1,250.00 KGS").amount, 0.001)
        assertEquals(-1, sum("−350 с").sign)
        assertEquals("USD", sum("20 USD").currency)
        assertEquals(500.0, sum("Перевод +996 700 123 456 на 500 с").amount, 0.001)
        assertTrue(Money.findAll("карта *4820 в 15:30").isEmpty())
        assertTrue(Money.findAll("5 сообщений").isEmpty())
    }

    @Test
    fun `every card keeps its own balance`() {
        val cards = listOf(ScreenAccount("1234", 5190.66), ScreenAccount("5678", 300.0))
        val under = screen("Главная", "Общий баланс", "5 490,66 с", "Visa", "•• 1234", "5 190,66 с", "Элкарт", "•• 5678", "300 с", "Платежи")
        assertEquals(BankScreen.ACCOUNTS, BankScreenParser.screenOf(under))
        assertEquals(cards, BankScreenParser.accounts(under))

        val above = screen("Главная", "5 190,66 с", "Visa *1234", "300 с", "Элкарт *5678", "Платежи")
        assertEquals(cards, BankScreenParser.accounts(above))

        val split = screen("Главная", "•• 1234", "5 190,", "66", "с", "•• 5678", "300", "с")
        assertEquals(cards, BankScreenParser.accounts(split))
    }

    @Test
    fun `credit limits, spending and adverts are not balances`() {
        val texts = screen(
            "Главная", "Кредитная карта", "•• 9999", "200 000 с", "Visa", "•• 1234", "1 500 с",
            "Расходы за декабрь", "48 000 с", "Выиграйте 350 000 сом", "Платежи"
        )
        assertEquals(listOf(ScreenAccount("1234", 1500.0)), BankScreenParser.accounts(texts))
        assertTrue(BankScreenParser.accounts(screen("Главная", "Кредит до 300 000 сом", "Платежи")).isEmpty())
        assertEquals(
            listOf(ScreenAccount(null, 0.0)),
            BankScreenParser.accounts(screen("Главная", "Доступно", "0 с", "Платежи"))
        )
    }

    @Test
    fun `dollar card does not become som`() {
        val texts = screen("Мои карты", "•• 1234", "150 USD", "•• 5678", "900 с")
        assertEquals(listOf(ScreenAccount("5678", 900.0)), BankScreenParser.accounts(texts))
    }

    @Test
    fun `receipt gives the sum, the shop, the card and the balance`() {
        val texts = screen(
            "Оплата прошла успешно", "Торговая точка", "Кафе Фаиза", "Сумма", "650 с", "Комиссия", "0 с",
            "Кэшбэк", "13 с", "Со счета", "Visa *1234", "Остаток", "42 100,50 с", "На главную"
        )
        assertEquals(BankScreen.RECEIPT, BankScreenParser.screenOf(texts))
        val receipt = BankScreenParser.receipt(texts)!!
        assertEquals(650.0, receipt.amount.amount, 0.001)
        assertEquals("Кафе Фаиза", receipt.merchant)
        assertEquals("1234", receipt.cardDigits)
        assertEquals(42100.5, receipt.balanceAfter!!, 0.001)
        assertFalse(receipt.isIncome)
    }

    @Test
    fun `sum with the fee wins over the sum without it`() {
        val texts = screen("Перевод выполнен", "Сумма", "1 000 с", "Комиссия", "10 с", "Итого", "1 010 с", "Получатель", "Айбек Б.")
        val receipt = BankScreenParser.receipt(texts)!!
        assertEquals(1010.0, receipt.amount.amount, 0.001)
        assertEquals("Айбек Б.", receipt.merchant)
    }

    @Test
    fun `incoming transfer is income and recipient of mine is not`() {
        val incoming = BankScreenParser.receipt(screen("Чек операции", "Входящий перевод", "+1 500 с", "Отправитель", "Айгуль К."))!!
        assertTrue(incoming.isIncome)
        assertEquals("Айгуль К.", incoming.merchant)
        assertFalse(BankScreenParser.receipt(screen("Перевод отправлен", "Средства зачислены получателю", "500 с"))!!.isIncome)
    }

    @Test
    fun `list of operations and main screen are not receipts`() {
        assertEquals(BankScreen.OTHER, screenOf("История операций", "Globus", "−500 с", "Такси", "−200 с", "Платёж выполнен", "−30 с"))
        assertEquals(BankScreen.ACCOUNTS, screenOf("Главная", "Платежи", "Перевод выполнен", "−30 с"))
        assertEquals(BankScreen.PAYMENT_FORM, screenOf("Перевод по номеру", "Сумма", "1500", "Перевести"))
        assertEquals(BankScreen.ERROR, screenOf("Недостаточно средств", "Сумма", "1 500 с"))
    }

    @Test
    fun `typed sum is read, the balance above it is not`() {
        val texts = screen("Откуда", "Visa *1234", "Доступно 9 000 с", "Сумма", "1500", "Перевести")
        assertEquals(1500.0, BankScreenParser.paymentAmount(texts)!!.amount, 0.001)
    }

    @Test
    fun `receipt opened from the history is old`() {
        val now = Calendar.getInstance().apply { clear(); set(2026, 11, 24, 15, 0) }.timeInMillis
        assertTrue(BankScreenParser.isOldReceipt(screen("Чек операции", "20.12.2026 14:55"), now))
        assertTrue(BankScreenParser.isOldReceipt(screen("Чек операции", "24 декабря 2026, 10:00"), now))
        assertFalse(BankScreenParser.isOldReceipt(screen("Чек операции", "24.12.2026", "14:58"), now))
        assertFalse(BankScreenParser.isOldReceipt(screen("Чек операции", "650 с"), now))
    }

    @Test
    fun `messages without a completed payment are skipped`() {
        for (text in listOf(
            "Код подтверждения 4821 для оплаты 500 сом. Никому не сообщайте",
            "Отказ. Недостаточно средств. Покупка 500 сом",
            "Оформите кредит до 300 000 сом за 5 минут",
            "Переводите без комиссии до 100 000 сом",
            "Ваш баланс 5 000 сом"
        )) assertTrue(text, BankPatternConfig.isNotAPayment(text))
        for (text in listOf(
            "Оплата 125 с. Баланс 469 с. Кафе Фаиза",
            "Вам перевели 1 500 сом от Айбек",
            "Покупка 500 сом. Карта *1234. Скидка по акции",
            "Karta *4820 popolnena na 30000.00 KGS"
        )) assertFalse(text, BankPatternConfig.isNotAPayment(text))
    }

    @Test
    fun `sum and direction of a message`() {
        fun sum(text: String) = BankPatternConfig.extractTransactionAmount(text)!!.amount
        assertEquals(250.0, sum("Баланс 90 000 сом. Оплата 250 сом в Кафе Фаиза"), 0.001)
        assertEquals(500.0, sum("Комиссия 5 сом. Перевод клиенту 500 сом"), 0.001)
        assertEquals(1750.0, sum("Покупка 20 USD, списано 1 750 сом"), 0.001)
        assertEquals(200.0, sum("Пополнение баланса MegaCom 200 сом"), 0.001)
        assertFalse(BankPatternConfig.isIncome("Пополнение баланса MegaCom 200 сом"))
        assertFalse(BankPatternConfig.isIncome("Оплата 300 сом. Начислен кэшбэк 6 сом"))
        assertTrue(BankPatternConfig.isIncome("Пополнение карты на 5 000 сом"))
        assertTrue(BankPatternConfig.isIncome("Возврат покупки 700 сом"))
    }

    @Test
    fun `main screen is known by described tabs and by its balance`() {
        val balance = listOf(ScreenAccount(null, 43315.2))
        val described = listOf("Главная\nВкладка 1 из 4", "Баланс\n43 315,20 с\u0332", "Платежи\nВкладка 2 из 4").flatMap(BankScreenParser::linesOf)
        assertEquals(BankScreen.ACCOUNTS, BankScreenParser.screenOf(described))
        assertEquals(balance, BankScreenParser.accounts(described))

        assertEquals(BankScreen.ACCOUNTS, screenOf("Главная, вкладка 1 из 4", "43 315,20 с", "Платежи, вкладка 2 из 4"))
        val pictures = screen("Добрый день, Айбек", "Доступно", "43 315,20", "Пополнить")
        assertEquals(BankScreen.ACCOUNTS, BankScreenParser.screenOf(pictures))
        assertEquals(balance, BankScreenParser.accounts(pictures))
    }

    @Test
    fun `lone sum on the main screen is the balance, prices are not`() {
        val balance = listOf(ScreenAccount(null, 43315.2))
        assertEquals(balance, BankScreenParser.accounts(screen("Айбек", "43 315,20 с", "Последние операции", "Globus", "−500 с", "Главная", "Платежи")))
        assertEquals(balance, BankScreenParser.accounts(screen("43 315,20 с", "История", "Такси", "200 с", "Главная", "Платежи")))
        assertTrue(BankScreenParser.accounts(screen("Маркет", "Чехол", "500 с", "Телефон", "9 000 с", "Главная", "Платежи")).isEmpty())
    }

    @Test
    fun `hidden sums are told from missing ones`() {
        assertTrue(BankScreenParser.isBalanceHidden(screen("Главная", "Баланс", "•••• с", "Платежи")))
        assertFalse(BankScreenParser.isBalanceHidden(screen("Главная", "Visa", "•• 1234", "Платежи")))
    }

    @Test
    fun `adverts never become the balance`() {
        fun balance(vararg texts: String) = BankScreenParser.accounts(texts.toList()).map { it.balance }
        val tabs = arrayOf("Главная", "Платежи")
        assertEquals(listOf(4350.0), balance(*tabs, "Закажите карту", "500 с", "Доступно", "4 350 с", "Откройте счёт", "1 000 с"))
        assertEquals(listOf(4350.0), balance(*tabs, "Карта с дизайном", "300 с", "Баланс", "4 350 с"))
        assertEquals(listOf(4350.0), balance(*tabs, "4 350 с", "Деньги на отпуск", "300 000 сом", "под 18% годовых"))
        assertTrue(balance(*tabs, "Рефинансируйте", "300 000 сом").isEmpty())
        assertTrue(balance(*tabs, "Деньги на отпуск", "300 000 сом", "на срок до 3 лет").isEmpty())
    }

    @Test
    fun `balance is read where the person pointed to it`() {
        val rule = BalanceRule("Айбек", "QR")
        assertEquals(5190.66, rule.find(screen("Айбек", "5 190,66 с", "QR", "Чехол", "300 с"))!!, 0.001)
        assertEquals(12.0, rule.find(screen("Айбек", "12", "QR"))!!, 0.001)
        assertNull(rule.find(screen("Маркет", "300 с", "QR")))
        assertNull(rule.find(screen("Айбек", "1 с", "QR", "Айбек", "2 с", "QR")))
        // The neighbours are kept without digits.
        assertEquals(700.0, BalanceRule("Visa *0000", "").find(screen("Visa *1234", "700 с"))!!, 0.001)
        assertEquals(listOf(ScreenAccount(null, 5190.66)), BankScreenParser.accounts(screen("Главная", "Платежи", "Баланс", "5 190", ",", "66", "с")))
    }
}
