package io.magicmobile.android.core

import java.text.Normalizer

/**
 * The three things the web's deck builder and Commander Draft lean on that the JVM does differently, so a seed and a
 * catalogue give the same answer on every platform (apps/web deckStudio/analysis.ts and draft/commanderDraft.ts):
 * - [seededRandom]: mulberry32, as `seededRandom` in analysis.ts.
 * - [log2]: V8's `Math.log2` (FreeBSD's e_log2.c), bit for bit; `ln(x) / ln(2)` misses by one ulp on a quarter of integers.
 * - [localeCompare]: `String.localeCompare` (ICU's root order): spaces, then punctuation, digits, letters without case or
 *   accents, then accents, then lower case before upper. java.text.Collator skips spaces and punctuation, so it can't stand in.
 * Checked against Node over every card name in card-prices.json (WebParityTest).
 */
object WebParity {
    /** mulberry32 (analysis.ts `seededRandom`): numbers in [0, 1). */
    fun seededRandom(seed: Long): () -> Double {
        var state = seed.toInt()
        return {
            state += 0x6d2b79f5
            var t = state
            t = (t xor (t ushr 15)) * (t or 1)
            t = t xor (t + (t xor (t ushr 7)) * (t or 61))
            ((t xor (t ushr 14)).toLong() and 0xffffffffL).toDouble() / 4294967296.0
        }
    }

    private const val TWO54 = 1.80143985094819840000e+16
    private const val IVLN2HI = 1.44269504072144627571e+00
    private const val IVLN2LO = 1.67517131648865118353e-10
    private const val LG1 = 6.666666666666735130e-01
    private const val LG2 = 3.999999999940941908e-01
    private const val LG3 = 2.857142874366239149e-01
    private const val LG4 = 2.222219843214978396e-01
    private const val LG5 = 1.818357216161805012e-01
    private const val LG6 = 1.531383769920937332e-01
    private const val LG7 = 1.479819860511658591e-01

    private fun kLog1p(f: Double): Double {
        val s = f / (2.0 + f); val z = s * s; val w = z * z
        val t1 = w * (LG2 + w * (LG4 + w * LG6))
        val t2 = z * (LG1 + w * (LG3 + w * (LG5 + w * LG7)))
        return s * (0.5 * f * f + (t2 + t1))
    }

    /** V8's Math.log2. */
    fun log2(value: Double): Double {
        var x = value
        var hx = (x.toRawBits() ushr 32).toInt()
        val lx = x.toRawBits().toInt()
        var k = 0
        if (hx < 0x00100000) {
            if (((hx and 0x7fffffff) or lx) == 0) return Double.NEGATIVE_INFINITY
            if (hx < 0) return Double.NaN
            k -= 54; x *= TWO54; hx = (x.toRawBits() ushr 32).toInt()
        }
        if (hx >= 0x7ff00000) return x + x
        if (hx == 0x3ff00000 && lx == 0) return 0.0
        k += (hx shr 20) - 1023
        hx = hx and 0x000fffff
        val i = (hx + 0x95f64) and 0x100000
        x = Double.fromBits(((hx or (i xor 0x3ff00000)).toLong() shl 32) or (x.toRawBits() and 0xffffffffL))
        k += i shr 20
        val y = k.toDouble()
        val f = x - 1.0
        val hfsq = 0.5 * f * f
        val r = kLog1p(f)
        val hi = Double.fromBits((f - hfsq).toRawBits() and -0x100000000L)
        val lo = (f - hi) - hfsq + r
        var valHi = hi * IVLN2HI
        var valLo = (lo + hi) * IVLN2LO + lo * IVLN2HI
        val w = y + valHi
        valLo += (y - w) + valHi
        valHi = w
        return valLo + valHi
    }

    private const val PUNCTUATION = "_-,;:!?.'\"()[]{}@*/\\&#%`^+<=>|~$"

    private fun primary(c: Char): Int = when {
        c.isWhitespace() -> 1
        PUNCTUATION.indexOf(c) >= 0 -> 10 + PUNCTUATION.indexOf(c)
        c in '0'..'9' -> 100 + (c - '0')
        c.isLetter() -> 200 + c.lowercaseChar().code
        else -> 100_000 + c.code
    }

    private class Key(val primary: IntArray, val secondary: IntArray, val tertiary: IntArray)

    private fun key(text: String): Key {
        val p = ArrayList<Int>(text.length); val s = ArrayList<Int>(text.length); val t = ArrayList<Int>(text.length)
        for (c in Normalizer.normalize(text, Normalizer.Form.NFD)) {
            if (Character.getType(c) == Character.NON_SPACING_MARK.toInt()) { s += c.code; continue }
            // Æ and Œ sort as the two letters, just after them.
            val expanded = when (c) { 'Æ', 'æ' -> "ae"; 'Œ', 'œ' -> "oe"; else -> null }
            if (expanded != null) for (letter in expanded) { p += primary(letter); s += 0; t += 2 }
            else { p += primary(c); s += 0; t += if (c.isUpperCase()) 1 else 0 }
        }
        return Key(p.toIntArray(), s.toIntArray(), t.toIntArray())
    }

    private fun compare(a: IntArray, b: IntArray): Int {
        for (i in 0 until minOf(a.size, b.size)) if (a[i] != b[i]) return a[i].compareTo(b[i])
        return a.size.compareTo(b.size)
    }

    /** `a.localeCompare(b)` in an English browser or Node: negative, zero or positive. */
    fun localeCompare(a: String, b: String): Int {
        if (a == b) return 0
        val x = key(a); val y = key(b)
        return compare(x.primary, y.primary).takeIf { it != 0 } ?: compare(x.secondary, y.secondary).takeIf { it != 0 }
            ?: compare(x.tertiary, y.tertiary).takeIf { it != 0 } ?: a.compareTo(b)
    }

    val localeOrder: Comparator<String> = Comparator(::localeCompare)
}
