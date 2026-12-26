package com.example.finance_management

import org.junit.Assert.assertEquals
import org.junit.Test

class BackupFolderTest {
    @Test
    fun `the newest copies stay`() {
        val copies = listOf("2026-12-01", "2026-12-03", "2025-12-31", "2026-12-02").map {
            "arc-finance-$it-0900.json" to it
        }
        assertEquals(listOf("2026-12-01", "2025-12-31"), BackupFolder.surplus(copies, 2).map { it.second })
        assertEquals(3, BackupFolder.surplus(copies, 0).size)
    }
}
