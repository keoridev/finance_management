package com.example.finance_management

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The texts are what Tesseract, with the models of the app, read from drawn receipts. */
class ShareReadingTest {

    private val qr = """
МВАМК
Оплата прошла успешно
1 250,50 сом
Получатель Народный
Дата 25.12.2026 14:32
Комиссия 0,00 сом
Номер квитанции 884213
"""

    private val dark = """
Simbank
Перевод выполнен
- 500 сом
Получатель Айбек А.
Списано с ** 4521
Дата 25.12.2026 09:10
"""

    private val columns = """
Бакай Банк
Чек операции
Сумма 3 400.00 KGS
Получатель ОсОО Глобус
Статус Успешно
Дата 24.12.2026 18:05
"""

    @Test
    fun aQrReceiptIsRead() {
        val reading = ShareReading.describe(qr)
        assertEquals(1250.5, reading["amount"])
        assertEquals("Народный", reading["merchant"])
        assertEquals(false, reading["isIncome"])
        assert((reading["text"] as String).startsWith("MBank"))
    }

    @Test
    fun aDarkReceiptNamesTheCard() {
        val reading = ShareReading.describe(dark)
        assertEquals(500.0, reading["amount"])
        assertEquals("4521", reading["cardDigits"])
    }

    @Test
    fun aReceiptWithColumnsIsRead() {
        assertEquals(3400.0, ShareReading.describe(columns)["amount"])
    }

    @Test
    fun aSumWithoutCurrencyIsOfferedNotChosen() {
        val reading = ShareReading.describe("Квитанция\n4 500,00\n120,00")
        assertNull(reading["amount"])
        assertEquals(listOf(4500.0, 120.0), reading["candidates"])
    }
}
