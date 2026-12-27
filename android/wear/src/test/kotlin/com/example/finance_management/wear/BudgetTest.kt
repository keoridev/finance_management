package com.example.finance_management.wear

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class BudgetTest {
    private fun budget(free: Long, until: Long, isHidden: Boolean = false, isKyrgyz: Boolean = false) =
        Budget(free, until, isToSalary = true, isHidden = isHidden, isKyrgyz = isKyrgyz, buttons = emptyList())

    @Test
    fun `the sum is counted from the date`() {
        val budget = budget(24_800, until = 119)
        assertEquals(1_240L, budget.perDay(today = 100))
        assertEquals("До зарплаты 20\u00A0дней", budget.untilWhen(today = 100))
        assertEquals(24_800L, budget.perDay(today = 119))
        assertEquals("Зарплата завтра", budget.untilWhen(today = 119))
        assertNull(budget.daysLeft(today = 120))
        assertEquals("ARC", budget.short(today = 120))
    }

    @Test
    fun `money that is not there is not offered`() = assertEquals(0L, budget(-500, 110).perDay(100))

    @Test
    fun `a small place gets a short sum`() {
        assertEquals("1\u00A0240", budget(1_240, 100).short(100))
        assertEquals("12,4к", budget(12_460, 100).short(100))
        assertEquals("12к", budget(12_000, 100).short(100))
        assertEquals("124к", budget(124_600, 100).short(100))
    }

    @Test
    fun `hidden sums are hidden on the watch too`() {
        assertEquals("***", budget(1_240, 100, isHidden = true).short(100))
        assertEquals("***\u00A0сом", budget(1_240, 100, isHidden = true).sum(10.0))
    }

    @Test
    fun `Kyrgyz`() = assertEquals("Айлыкка чейин 5\u00A0күн", budget(1, 104, isKyrgyz = true).untilWhen(100))
}
