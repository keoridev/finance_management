package com.example.finance_management

import com.example.finance_management.BankNote.Verdict
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BankNoteTest {
    private val google = "com.google.android.apps.walletnfcrel"
    private val samsung = "com.samsung.android.spay"
    private val simbank = "com.doscredo.simbank"

    private fun read(pkg: String, title: String, text: String) = BankNote.read(pkg, title, text, "")!!

    @Test
    fun `money that came to Simbank is told by a sum and a name`() {
        for (sum in listOf("🤑 5 с\u0332", "🤑 5 ⃀", "🤑 1 250,50 c\u0332", "🤑5 сом")) {
            val note = read(simbank, sum, "Мамбеткулов О.А.\nELQR")
            assertEquals(sum, Verdict.PAYMENT, note.verdict)
            assertTrue(sum, note.isIncome)
        }
        assertEquals(5.0, read(simbank, "🤑 5 с\u0332", "Мамбеткулов О.А.\nELQR").sum!!.amount, 0.001)
        // A transfer by QR is still money that came.
        assertTrue(read(simbank, "🤑 5 с", "Айбек Б.\nELQR оплата").isIncome)
        assertFalse(read(simbank, "−500 с", "Globus").isIncome)
    }

    @Test
    fun `Google Wallet names the bank in the name of the card`() {
        val note = read(google, "ASIA 45-2", "159,98\u00A0KGS с карты Simbank ••3570")
        assertEquals(Verdict.PAYMENT, note.verdict)
        assertEquals("ASIA 45-2", note.merchant); assertEquals("Simbank", note.bank)
        assertEquals("3570", note.digits); assertEquals(159.98, note.sum!!.amount, 0.001)
        assertFalse(note.isIncome)
        assertNull(read(google, "Globus", "KGS 500.00 with Visa ••1234").bank)
        // A shop called like a bank is a shop.
        val shop = read(google, "Optima Sport", "500 KGS с карты MBANK ••1234")
        assertEquals("Optima Sport", shop.merchant); assertEquals("MBank", shop.bank)
        assertTrue(read(google, "Globus", "Возврат 500 KGS на карту Simbank ••3570").isIncome)
    }

    @Test
    fun `other wallets`() {
        val note = read(samsung, "Bakai Visa", "ASIA 45-2 KGS 159.98")
        assertEquals("ASIA 45-2", note.merchant); assertEquals("Bakai", note.bank); assertEquals(159.98, note.sum!!.amount, 0.001)
        assertEquals("Globus", read("com.google.android.gms", "Globus", "500 KGS с карты Simbank ••3570").merchant)
        assertEquals(Verdict.PAYMENT, read("com.hihonor.wallet", "Globus", "500 KGS ••3570").verdict)
        assertTrue(BankPatternConfig.isWallet("com.mipay.wallet.in"))
        assertNull(BankNote.read("com.wallet.crypto.trustapp", "Received", "50 USD", ""))
    }

    @Test
    fun `wallets also send what is not a payment`() {
        assertEquals(Verdict.NOTHING, read(google, "Google Wallet", "Получите 500 KGS за первую оплату").verdict)
        assertEquals(Verdict.NOTHING, read(google, "Globus", "Оплата отклонена. 500 KGS с карты Simbank ••3570").verdict)
        assertEquals(Verdict.NOTHING, read(google, "Air Manas", "Посадка в 14:20").verdict)
        assertEquals(Verdict.NOTHING, read("com.google.android.gms", "Google Play", "Подписка 500 KGS в месяц").verdict)
    }

    @Test
    fun `income of any bank`() {
        for (text in listOf(
            "Приход 500 KGS. Карта *1234", "Вам пришло 500 сом от Айбек Б.", "Получен перевод 500 сом", "Вы получили 500 KGS",
            "Перевод на вашу карту 500 сом", "Зачислено на карту *1234 500 сом", "Айбек Б. отправил вам 500 сом",
            "Your card *1234 was credited 500 KGS", "Возвращено 500 сом", "Счёт пополнен на 500 сом", "Поступление 500 сом"
        )) {
            val note = read("com.maanavan.mb_kyrgyzstan", "Банк", text)
            assertEquals(text, Verdict.PAYMENT, note.verdict); assertTrue(text, note.isIncome)
        }
        for (text in listOf(
            "Покупка: 5 KGS\nПеревод по QR", "Перевод 500 сом зачислен на счёт получателя", "Перевод 500 сом. Айбек Б.",
            "Card *1234 debited 500 KGS", "Оплата 300 сом. Начислен кэшбэк 6 сом"
        )) {
            val note = read("com.maanavan.mb_kyrgyzstan", "MBANK", text)
            assertEquals(text, Verdict.PAYMENT, note.verdict); assertFalse(text, note.isIncome)
        }
    }

    @Test
    fun `a sum without a word waits for the person, an advert and a code do not`() {
        fun verdict(title: String, text: String) = read(simbank, title, text).verdict
        assertEquals(Verdict.UNCLEAR, verdict("500 с", "Айбек Б."))
        assertEquals(Verdict.BALANCE, verdict("Simbank", "Ваш баланс 5 000 сом"))
        assertEquals(Verdict.NOTHING, verdict("Simbank", "Код подтверждения 4821 для 500 сом"))
        assertEquals(Verdict.NOTHING, verdict("🤑 5 000 с", "Пригласите друга и получите подарок"))
        assertEquals(Verdict.NOTHING, verdict("Simbank", "Оформите карту, 500 сом в подарок"))
    }
}
