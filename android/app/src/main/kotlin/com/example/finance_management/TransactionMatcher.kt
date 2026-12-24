package com.example.finance_management

/** Decides whether a push and a receipt on the screen are about one payment. */
object TransactionMatcher {
    /** A bank may post the same message twice within this time. */
    private const val REPOST_WINDOW_MS = 60_000L

    /**
     * [known] has the same sum. A transfer between two own banks is two
     * operations: the bank and the direction differ.
     */
    fun isSamePaymentPossible(tx: StoredTransaction, known: StoredTransaction): Boolean =
        tx.isIncome == known.isIncome && tx.currency == known.currency &&
            (tx.bank == null || known.bank == null || tx.bank == known.bank)

    fun isKnownOnScreen(tx: StoredTransaction, known: List<StoredTransaction>): Boolean = known.any {
        val a = tx.merchant
        val b = it.merchant
        a == null || b == null || a.contains(b, ignoreCase = true) || b.contains(a, ignoreCase = true)
    }

    /**
     * The same message posted again, or the same payment reported by another
     * app (push and SMS). Otherwise it is a new payment of the same sum.
     */
    fun isRepeatedPush(tx: StoredTransaction, known: List<StoredTransaction>): Boolean = known.any {
        val hasPush = it.sourceType == "PUSH" || it.isVerified
        hasPush && (it.packageName != tx.packageName ||
            it.rawText == tx.rawText && tx.createdAt - it.createdAt < REPOST_WINDOW_MS)
    }

    /** The oldest receipt that no push has confirmed yet. [known] is newest first. */
    fun screenCaptureOf(known: List<StoredTransaction>): StoredTransaction? =
        known.lastOrNull { it.sourceType == "UI" && !it.isVerified }
}
