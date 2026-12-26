package com.example.finance_management

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TransactionMatcherTest {
    private fun push(bank: String? = "MBank", pkg: String = "mbank", text: String = "Оплата 500", at: Long = 0, isIncome: Boolean = false) =
        StoredTransaction(
            bank = bank, packageName = pkg, amount = 500.0, currency = "KGS", isIncome = isIncome, merchant = null,
            cardDigits = null, balanceAfter = null, sourceType = "PUSH", status = "CONFIRMED_PUSH", rawText = text, createdAt = at
        )
    private fun receipt(merchant: String?, bank: String = "MBank") = push(bank).copy(sourceType = "UI", merchant = merchant)

    @Test
    fun `transfer between own banks is two operations`() {
        assertFalse(TransactionMatcher.isSamePaymentPossible(push("Simbank", isIncome = true), push("MBank")))
        assertFalse(TransactionMatcher.isSamePaymentPossible(push("Simbank"), push("Bakai")))
        assertTrue(TransactionMatcher.isSamePaymentPossible(push("Simbank"), push("Simbank")))
        assertTrue(TransactionMatcher.isSamePaymentPossible(push(null), push("MBank")))
    }

    @Test
    fun `push and sms about one payment are one`() {
        assertTrue(TransactionMatcher.isRepeatedPush(push(pkg = "sms", at = 90_000), listOf(push())))
        assertTrue(TransactionMatcher.isRepeatedPush(push(at = 5_000), listOf(push())))
        assertFalse(TransactionMatcher.isRepeatedPush(push(at = 90_000), listOf(push())))
        assertFalse(TransactionMatcher.isRepeatedPush(push(text = "Другая оплата", at = 5_000), listOf(push())))
    }

    @Test
    fun `receipt is confirmed by a push once`() {
        val open = receipt("Айбек")
        assertEquals(open, TransactionMatcher.screenCaptureOf(listOf(open)))
        assertNull(TransactionMatcher.screenCaptureOf(listOf(open.copy(isVerified = true))))
        assertTrue(TransactionMatcher.isKnownOnScreen(receipt("Айбек Б."), listOf(open)))
        assertFalse(TransactionMatcher.isKnownOnScreen(receipt("Нурлан"), listOf(open)))
    }

    @Test
    fun `cash from an ATM is money out, cash put in is money in`() {
        for (text in listOf("Снятие наличных 5 000 сом", "Выдача наличных: 5 000 сом", "ATM 5000 KGS *1234", "Банкомат 5000 KGS")) {
            assertFalse(text, BankPatternConfig.isNotAPayment(text))
            assertFalse(text, BankPatternConfig.isIncome(text))
        }
        assertTrue(BankPatternConfig.isIncome("Внесение наличных. Внесено 5 000 сом"))
    }
}
