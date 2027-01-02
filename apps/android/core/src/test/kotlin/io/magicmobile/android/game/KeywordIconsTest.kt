package io.magicmobile.android.game

import org.junit.Assert.assertEquals
import org.junit.Test

/** The same cases as apps/web/test/keywordIcons.test.ts. */
class KeywordIconsTest {
    private fun types(rules: String) = XmageCardIcon.keywordIcons(rules).map { it.iconType.removePrefix("ABILITY_") }

    @Test fun readsThroughTheRemindersMarkup() {
        assertEquals(listOf("TOXIC"), types("Toxic 1 <i>(Players dealt combat damage by this creature also get a poison counter.)</i>\nWhen {this} dies, draw a card."))
        assertEquals(listOf("TRAMPLE", "HASTE", "WARD", "TOXIC"), types("Trample, haste\nWard {4}\nToxic 4 <i>(reminder)</i>"))
    }

    @Test fun knowsProtectionAndCantBeBlocked() {
        assertEquals(listOf("FIRST_STRIKE", "PROTECTION"), types("First strike, protection from red"))
        assertEquals(listOf("INFECT", "EVASION"), types("Infect\n{this} can't be blocked."))
        assertEquals(listOf("FLYING"), types("Flying, menace"))
    }

    @Test fun leavesSentencesAboutOtherCreaturesAlone() {
        assertEquals(emptyList<String>(), types("Creatures you control have haste.\nTarget creature gains ward {2} until end of turn."))
    }
}
