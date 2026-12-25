package io.magicmobile.android.core

import org.junit.Assert.assertEquals
import org.junit.Test

/** Values from Node 22 (the web's seededRandom, Math.log2 and localeCompare), so the draft and builder sort as on the web. */
class WebParityTest {
    @Test fun mulberry32MatchesTheWeb() {
        val expected = mapOf(
            7L to listOf(0.011704753153026104, 0.06195825757458806, 0.97690763277933),
            42L to listOf(0.6011037519201636, 0.44829055899754167, 0.8524657934904099),
            20261203L to listOf(0.20602223579771817, 0.9349047744181007, 0.4197239582426846),
        )
        for ((seed, values) in expected) {
            val random = WebParity.seededRandom(seed)
            assertEquals(values, List(3) { random() })
        }
    }

    @Test fun log2MatchesV8BitForBit() {
        val inputs = listOf(3.0, 5.0, 6.0, 7.0, 11.0, 13.0, 100.0, 1000.0)
        val v8 = listOf(1.584962500721156, 2.321928094887362, 2.584962500721156, 2.807354922057604, 3.4594316186372973,
            3.700439718141092, 6.643856189774724, 9.965784284662087)
        assertEquals(v8, inputs.map(WebParity::log2))
        assertEquals(0.0, WebParity.log2(1.0), 0.0)
        assertEquals(10.0, WebParity.log2(1024.0), 0.0)
    }

    @Test fun localeCompareSortsLikeNode() {
        val node = listOf("_____", "\"Ach! Hans, Run!\"", "+2 Mace", "1996 World Champion", "Aether Hub", "Æther Vial",
            "Borrowing 100,000 Arrows", "Éowyn", "Eowyn, Fearless Knight", "Lim-Dul the Necromancer", "Lim-Dûl's Vault",
            "Ral's Outburst", "Rals Outburst", "Sol Ring", "Sol-Ring", "Sol, Ring", "W Spell 10", "w spell 2", "W Spell 2")
        assertEquals(node, node.reversed().sortedWith(WebParity.localeOrder))
        assertEquals(node, node.shuffled(kotlin.random.Random(3)).sortedWith(WebParity.localeOrder))
    }
}
