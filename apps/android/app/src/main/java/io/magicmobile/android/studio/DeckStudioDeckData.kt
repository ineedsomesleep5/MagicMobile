package io.magicmobile.android.studio

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import io.magicmobile.android.core.CardInfo
import io.magicmobile.android.core.Deck
import io.magicmobile.android.menus.ArenaCaps
import io.magicmobile.android.menus.ArenaMenuStyle
import io.magicmobile.android.ui.GameAudio
import io.magicmobile.android.ui.GameSound
import io.magicmobile.android.ui.SfWeight
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** The builder's offline files (deck-combos.json, card-prices.json, deck-recommendations.json's text); each is null when it didn't load. */
data class DeckStudioData(val combos: ComboIndex? = null, val prices: CardPrices? = null, val recommendations: String? = null)

/** Reads the files from the app's assets once, off the main thread (2 MB of JSON), and keeps them for every deck. */
object DeckStudioDataFiles {
    private val lock = Mutex()
    @Volatile private var loaded: DeckStudioData? = null

    val cached: DeckStudioData? get() = loaded

    suspend fun load(context: Context): DeckStudioData = loaded ?: lock.withLock {
        loaded ?: withContext(Dispatchers.IO) {
            fun text(name: String) = runCatching { context.assets.open(name).bufferedReader().use { it.readText() } }.getOrNull()
            DeckStudioData(text("deck-combos.json")?.let { runCatching { ComboIndex(it) }.getOrNull() },
                text("card-prices.json")?.let { runCatching { CardPrices(it) }.getOrNull() }, text("deck-recommendations.json"))
        }.also { loaded = it }
    }
}

/** The files, empty until they load; the builder works the same without them. */
@Composable
fun rememberDeckStudioData(): DeckStudioData {
    val context = LocalContext.current.applicationContext
    val data by produceState(DeckStudioDataFiles.cached ?: DeckStudioData()) { value = DeckStudioDataFiles.load(context) }
    return data
}

/** The recommendations against the catalogue, built off the main thread once both are in; null until then. */
@Composable
fun rememberDeckRecommender(data: DeckStudioData, metadata: NativeDeckMetadataCatalogue?): DeckRecommender? {
    val engine by produceState<DeckRecommender?>(null, data, metadata) {
        val text = data.recommendations; val combos = data.combos
        value = if (text == null || combos == null || metadata == null) null
            else withContext(Dispatchers.Default) { runCatching { DeckRecommender(text, { metadata.card(it) }, combos) }.getOrNull() }
    }
    return engine
}

/** "✦ 2 combos". */
fun comboCountText(count: Int): String = "✦ $count ${if (count == 1) "combo" else "combos"}"

/** Under the deck's name: "About $412" and "✦ 2 combos", which opens Analysis. Nothing when there's neither. */
@Composable
fun DeckStudioFactsLine(facts: DeckStudioDeckFacts, openCombos: () -> Unit, modifier: Modifier = Modifier) {
    val price = facts.priceCents
    if (price == null && facts.combos.isEmpty()) return
    Row(modifier.testTag("deckStudio.facts"), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        price?.let { Text("About ${DeckDataText.dollars(it)}", color = DeckStudioPalette.secondaryInk, style = StudioText.caption, maxLines = 1) }
        if (facts.combos.isNotEmpty()) Text(comboCountText(facts.combos.size),
            Modifier.clip(CircleShape).clickable(role = Role.Button) { openCombos() }.testTag("deckStudio.combos")
                .background(Color.White.copy(alpha = 0.06f), CircleShape).border(0.8.dp, binderHairline(0.6f), CircleShape)
                .padding(horizontal = 8.dp, vertical = 2.dp),
            color = ArenaMenuStyle.gold, style = StudioText.caption.weight(SfWeight.bold), maxLines = 1)
    }
}

/** "From Commander Spellbook", which opens its site. */
@Composable
fun SpellbookCredit(modifier: Modifier = Modifier) {
    val context = LocalContext.current
    Text("From Commander Spellbook", modifier.defaultMinSize(minHeight = 32.dp).clickable(role = Role.Button) { openExternal(context, "https://commanderspellbook.com") }
        .padding(vertical = 6.dp), color = DeckStudioPalette.secondaryInk, style = StudioText.caption2)
}

/** A combo as one panel: its cards (the missing one marked), what it does, Add for the missing card, and How (its page). */
@Composable
fun DeckStudioComboRow(combo: DeckCombo, inspect: (String) -> Unit, modifier: Modifier = Modifier, missing: String? = null, add: (() -> Unit)? = null) {
    val context = LocalContext.current
    StudioPanel(modifier, spacing = 8.dp) {
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (name in combo.cards) {
                val isMissing = name == missing
                Column(Modifier.width(84.dp).clickable(role = Role.Button) { inspect(name) }.semantics(mergeDescendants = true) { contentDescription = "Inspect $name" },
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    val shape = RoundedCornerShape(5.dp)
                    Box(Modifier.size(84.dp, 62.dp).clip(shape).then(if (isMissing) Modifier.border(2.dp, ArenaMenuStyle.gold, shape) else Modifier)) {
                        DeckStudioArtwork(name, Modifier.fillMaxSize(), hero = true)
                    }
                    Text(name, color = if (isMissing) ArenaMenuStyle.gold else DeckStudioPalette.ink, style = StudioText.caption2, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        combo.results.firstOrNull()?.let { Text(it, color = DeckStudioPalette.ink, style = StudioText.subheadline.weight(SfWeight.semibold)) }
        if (combo.results.size > 1) Text(combo.results.drop(1).joinToString(" · "), color = DeckStudioPalette.secondaryInk, style = StudioText.caption, maxLines = 3,
            overflow = TextOverflow.Ellipsis)
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            if (add != null && missing != null) StudioButton("Add $missing", add, Modifier.weight(1f, fill = false), compactText = true)
            StudioPlainButton("How", { openExternal(context, ComboIndex.link(combo)) }, Modifier.semantics { contentDescription = "How it works, on Commander Spellbook" },
                icon = "arrow.up.right.square", color = DeckStudioPalette.link, style = StudioText.caption)
        }
    }
}

/** Analysis: the combos the deck holds. */
@Composable
fun DeckStudioCombosPanel(combos: List<DeckCombo>, inspect: (String) -> Unit) {
    Column(Modifier.testTag("deckStudio.combosList"), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        ArenaCaps("Combos in this deck · ${combos.size}", 10.5f)
        for (combo in combos) DeckStudioComboRow(combo, inspect)
        SpellbookCredit()
    }
}

/**
 * Ideas · Suggested (web DeckStudio.tsx Ideas): a deck with no commander picks one first (the commanders the app's decks lead
 * with, or All cards); a deck with one gets the need chips with its count against the template, the cards for the chosen need
 * (one tap adds a copy), and the combos it is one card away from.
 */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
fun LazyListScope.deckStudioSuggestedItems(
    draft: NativeDeckDraft, metadata: NativeDeckMetadataCatalogue?, curated: List<Deck>, cards: List<CardInfo>?, near: List<NearCombo>,
    columns: Int, readOnly: Boolean, need: DeckFill.Need?, setNeed: (DeckFill.Need?) -> Unit, query: String, setQuery: (String) -> Unit,
    count: (String) -> Int, add: (String) -> Unit, remove: (String) -> Unit, inspect: (String) -> Unit, choose: (String) -> Unit, searchAll: () -> Unit,
    minHeight: Dp, top: @Composable () -> Unit,
) {
    item(key = "suggested/top") { Column(Modifier.fillMaxWidth()) { top() } }
    val card: (String) -> CardInfo? = { metadata?.card(it) }
    if (DeckStudioDraftPresentation.commanders(draft).isEmpty()) {
        if (readOnly) return
        val leaders = DeckFill.leaders(curated, card).filter { it.contains(query.trim(), ignoreCase = true) }.take(48)
        item(key = "picker/head") {
            Row(Modifier.fillMaxWidth().padding(start = 14.dp, end = 12.dp, top = 12.dp, bottom = 6.dp).testTag("deckStudio.commanderPicker"),
                horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                ArenaCaps("Choose your commander", 10.5f, Modifier.weight(1f))
                BinderSearchField(query, setQuery, "Search", Modifier.width(140.dp), clearLabel = "Clear commander search")
                BinderPlaque(title = "All cards") { searchAll() }
            }
        }
        if (leaders.isEmpty()) item(key = "picker/none") {
            Text("No matching commanders", Modifier.fillMaxWidth().padding(24.dp), color = DeckStudioPalette.secondaryInk, style = StudioText.subheadline)
        }
        items(leaders.chunked(columns), key = { "picker/${it.first()}" }) { chunk ->
            BinderSleeveRow(chunk, columns) { name, modifier ->
                // The card is the button (Caleb, 2026-12-30: no Choose under each); held, it opens for reading.
                Box(modifier.combinedClickable(role = Role.Button, onClickLabel = "Choose", onLongClickLabel = "Read card",
                    onLongClick = { inspect(name) }) { GameAudio.play(GameSound.UI_CONFIRM); choose(name) }.semantics { contentDescription = "Choose $name" }) {
                    DeckStudioCardImage(name, card(name), Modifier.fillMaxWidth())
                }
            }
        }
        item(key = "picker/end") { Spacer(Modifier.heightIn(min = minHeight / 3)) }
        return
    }
    val needs = if (metadata != null) DeckFill.needs(draft, card) else emptyList()
    item(key = "suggested/head") {
        Column(Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 12.dp).testTag("deckStudio.suggestions"), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            ArenaCaps("Suggested", 10.5f)
            Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                NeedChip("Best", "Best", need == null) { setNeed(null) }
                for (entry in needs) {
                    val met = entry.have >= entry.target
                    NeedChip("${entry.need.label} ${entry.have}/${entry.target}", "${entry.need.label}, ${entry.have} of ${entry.target}", need == entry.need,
                        icon = if (met) "checkmark" else null) { setNeed(entry.need) }
                }
            }
        }
    }
    if (metadata == null || cards == null) item(key = "suggested/loading") {
        Text("Loading cards…", Modifier.fillMaxWidth().padding(24.dp), color = DeckStudioPalette.secondaryInk, style = StudioText.subheadline)
    } else if (cards.isEmpty()) item(key = "suggested/none") {
        Text("Nothing more to suggest here", Modifier.fillMaxWidth().padding(24.dp), color = DeckStudioPalette.secondaryInk, style = StudioText.subheadline)
    }
    items(cards.orEmpty().chunked(columns), key = { "suggested/${need?.key ?: "best"}/${it.first().name}" }) { chunk ->
        BinderSleeveRow(chunk, columns) { info, modifier ->
            BinderSleeve(info.name, count(info.name), info, modifier, canEdit = !readOnly, addLabel = "Add ${info.name} to deck",
                removeLabel = "Remove one ${info.name} from deck", tapLabel = "Inspect ${info.name}",
                add = { GameAudio.play(GameSound.UI_TICK); add(info.name) }, remove = { GameAudio.play(GameSound.UI_TICK); remove(info.name) },
                tap = { inspect(info.name) })
        }
    }
    if (near.isNotEmpty()) {
        item(key = "near/head") {
            Box(Modifier.padding(start = 14.dp, end = 14.dp, top = 18.dp, bottom = 4.dp).testTag("deckStudio.nearCombos")) { ArenaCaps("One card away", 10.5f) }
        }
        items(near, key = { "near/${it.combo.id}" }) { found ->
            DeckStudioComboRow(found.combo, inspect, Modifier.padding(horizontal = 14.dp, vertical = 4.dp), found.missing,
                if (readOnly) null else ({ add(found.missing) }))
        }
        item(key = "near/credit") { SpellbookCredit(Modifier.padding(horizontal = 14.dp)) }
    }
    item(key = "suggested/end") { Spacer(Modifier.heightIn(min = 24.dp)) }
}

@Composable
private fun NeedChip(title: String, label: String, chosen: Boolean, icon: String? = null, choose: () -> Unit) {
    Box(Modifier.defaultMinSize(minHeight = 44.dp).clickable(role = Role.Button) { GameAudio.play(GameSound.UI_TICK); choose() }
        .semantics(mergeDescendants = true) { contentDescription = label; selected = chosen }, contentAlignment = Alignment.Center) {
        BinderChip(title, icon = icon, chosen = chosen)
    }
}
