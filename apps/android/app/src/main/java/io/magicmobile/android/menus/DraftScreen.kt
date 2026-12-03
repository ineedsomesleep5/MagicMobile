package io.magicmobile.android.menus

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import io.magicmobile.android.core.CardInfo
import io.magicmobile.android.core.Deck
import io.magicmobile.android.draft.CommanderDraft
import io.magicmobile.android.ranked.TavernScreenHeader
import io.magicmobile.android.studio.DeckStudioCardImage
import io.magicmobile.android.studio.NativeDeckMetadataCatalogue
import io.magicmobile.android.studio.colorIdentity
import io.magicmobile.android.ui.AppPreferences
import io.magicmobile.android.ui.GameAudio
import io.magicmobile.android.ui.GameSound
import io.magicmobile.android.ui.SfWeight
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** One drafter's deck ready for the table: its name, commander and colours (the shell's AIDeck for a draft game). */
data class DraftTableDeck(val name: String, val commander: String, val colors: List<String>, val deck: Deck)

/**
 * Commander Draft (core CommanderDraft; web DraftScreen.tsx): the pack and two picks a turn, your picks beside it; after the third
 * pack the same page builds the deck (commander, drafted cards, basics) and picks which AI drafter to play. The draft is kept as
 * its seed and your picks (CommanderDraft.Saved), so leaving and coming back replays it. [curated] are the app's decks the packs
 * come from; [play] starts the game with your deck and the AI drafter's, both in the engine's "draft" format.
 */
@Composable
fun DraftScreen(curated: List<Deck>, loadMetadata: suspend () -> NativeDeckMetadataCatalogue?, close: () -> Unit,
                play: (mine: DraftTableDeck, opponent: DraftTableDeck) -> Unit) {
    BackHandler { close() }
    // (loaded, catalogue): the catalogue loads once, off the main thread; null after loading means it failed.
    val loaded by produceState<Pair<Boolean, NativeDeckMetadataCatalogue?>>(false to null) { value = true to loadMetadata() }
    val catalogue = loaded.second
    val card: (String) -> CardInfo? = remember(catalogue) { { name: String -> catalogue?.card(name) } }
    val pool by produceState<CommanderDraft.Pool?>(null, catalogue, curated) {
        value = catalogue?.let { withContext(Dispatchers.Default) { CommanderDraft.pool(curated, card) } }
    }
    var savedText by AppPreferences.string(CommanderDraft.Saved.KEY, "")
    // The draft itself: replayed once from what was saved, then one pick at a time.
    var state by remember { mutableStateOf<CommanderDraft.State?>(null) }
    var replayed by remember { mutableStateOf(false) }
    LaunchedEffect(pool) {
        val source = pool ?: return@LaunchedEffect
        val saved = CommanderDraft.Saved.decode(savedText)
        state = saved?.let { withContext(Dispatchers.Default) { CommanderDraft.replay(it.seed, it.turns, source, card) } }
        // A pick that no longer fits (new cards since) starts again.
        if (saved != null && state == null) savedText = ""
        replayed = true
    }

    Column(Modifier.fillMaxSize().testTag("draft.screen")) {
        Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 6.dp)) {
            TavernScreenHeader("Commander Draft", back = close, backTitle = "Main menu")
        }
        val current = state
        val source = pool
        when {
            loaded.first && catalogue == null -> DraftMessage("The cards didn't load.")
            source == null || !replayed -> DraftMessage("Loading cards…")
            current == null -> DraftStart(close) {
                GameAudio.play(GameSound.SHUFFLE)
                val seed = kotlin.random.Random.nextLong(0, 1L shl 31)
                state = CommanderDraft.start(source, seed)
                savedText = CommanderDraft.Saved(seed, emptyList()).encode()
            }
            current.over -> DraftBuild(current, source, card, restart = { state = null; savedText = "" }, close = close, play = play)
            else -> DraftPicks(current, card) { two ->
                GameAudio.play(GameSound.UI_TAP)
                val next = runCatching { CommanderDraft.pick(current, two, source, card) }.getOrNull() ?: return@DraftPicks
                val saved = CommanderDraft.Saved.decode(savedText) ?: CommanderDraft.Saved(current.seed, emptyList())
                state = next
                savedText = CommanderDraft.Saved(saved.seed, saved.turns + listOf(two)).encode()
            }
        }
    }
}

@Composable
private fun ColumnScope.DraftMessage(text: String) {
    Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
        Text(text, color = ArenaMenuStyle.dim, style = ArenaMenuStyle.font(15f, SfWeight.semibold))
    }
}

@Composable
private fun ColumnScope.DraftStart(close: () -> Unit, start: () -> Unit) {
    Box(Modifier.weight(1f).fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
        Column(Modifier.widthIn(max = 420.dp).arenaCard(20.dp), horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("Three packs · two picks a turn · seven AI drafters", color = ArenaMenuStyle.dim, style = ArenaMenuStyle.font(13f, SfWeight.medium))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                ArenaButton(close, kind = ArenaButtonKind.SECONDARY, compact = true) { ArenaButtonText("Back") }
                ArenaButton(start, identifier = "draft.start") { ArenaButtonText("Start Draft") }
            }
        }
    }
}

/** How many cards fit across a pane of this width, at least 100 dp each. */
private fun columnsFor(width: Float): Int = maxOf(3, ((width - 24f + 10f) / 110f).toInt())

/** The page's two panes: the cards on the left (above, upright), the list on the right (below) with its foot. */
@Composable
private fun ColumnScope.DraftFrame(cards: LazyListScope.(columns: Int) -> Unit, side: @Composable ColumnScope.() -> Unit, foot: @Composable () -> Unit) {
    BoxWithConstraints(Modifier.weight(1f).fillMaxWidth().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))) {
        val wide = maxWidth > maxHeight
        val paneWidth = maxWidth.value
        if (wide) Row(Modifier.fillMaxSize().padding(horizontal = 12.dp).padding(bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            val left = paneWidth - 330f - 34f
            LazyColumn(Modifier.weight(1f).fillMaxHeight().arenaCard(0.dp).arenaScrollFade(), contentPadding = PaddingValues(vertical = 10.dp)) {
                cards(columnsFor(left))
            }
            Column(Modifier.width(330.dp).fillMaxHeight().arenaCard(0.dp)) {
                Column(Modifier.weight(1f).fillMaxWidth().arenaScrollFade(28.dp).verticalScroll(rememberScrollState()).padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp), content = side)
                foot()
            }
        } else Column(Modifier.fillMaxSize().padding(horizontal = 10.dp).padding(bottom = 6.dp)) {
            LazyColumn(Modifier.weight(1f).fillMaxWidth().arenaCard(0.dp).arenaScrollFade(), contentPadding = PaddingValues(vertical = 10.dp)) {
                cards(columnsFor(paneWidth - 20f))
                item(key = "side") { Column(Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp), content = side) }
            }
            foot()
        }
    }
}

/** A card in a pack or pool: lit when chosen, dimmed when it can't be played, with how many of its copies are in. */
@Composable
private fun DraftCard(name: String, card: CardInfo?, chosen: Boolean, modifier: Modifier, label: String, dim: Boolean = false, count: String? = null,
                      tap: () -> Unit) {
    val shape = RoundedCornerShape(6.dp)
    Box(modifier.alpha(if (dim) 0.4f else 1f).clickable(role = Role.Button) { tap() }
        .semantics(mergeDescendants = true) { contentDescription = label; selected = chosen }) {
        DeckStudioCardImage(name, card, Modifier.fillMaxWidth())
        if (chosen) Box(Modifier.matchParentSize().border(3.dp, ArenaMenuStyle.gold, shape))
        count?.let {
            Text(it, Modifier.align(Alignment.BottomEnd).padding(4.dp).background(Color.Black.copy(alpha = 0.75f), CircleShape).padding(horizontal = 7.dp, vertical = 1.dp),
                color = ArenaMenuStyle.text, style = ArenaMenuStyle.font(12f, SfWeight.heavy).copy(fontFeatureSettings = "tnum"))
        }
    }
}

private fun LazyListScope.cardRows(names: List<String>, columns: Int, key: String, cell: @Composable (String, Modifier) -> Unit) {
    items(names.chunked(columns), key = { "$key/${it.first()}" }) { chunk ->
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 5.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            for (name in chunk) cell(name, Modifier.weight(1f))
            repeat(columns - chunk.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

@Composable
private fun DraftHeading(title: String, count: Int? = null) {
    Row(Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 2.dp), verticalAlignment = Alignment.CenterVertically) {
        ArenaCaps(title, 9.5f)
        Spacer(Modifier.weight(1f))
        count?.let { Text("$it", color = ArenaMenuStyle.dim, style = ArenaMenuStyle.font(11f, SfWeight.bold).copy(fontFeatureSettings = "tnum")) }
    }
}

@Composable
private fun DraftLine(count: Int, name: String, trailing: @Composable () -> Unit = {}) {
    Row(Modifier.fillMaxWidth().defaultMinSize(minHeight = 30.dp).background(Color.White.copy(alpha = 0.05f), RoundedCornerShape(5.dp)).padding(horizontal = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text("$count", Modifier.width(22.dp), color = ArenaMenuStyle.gold, style = ArenaMenuStyle.font(12f, SfWeight.bold).copy(fontFeatureSettings = "tnum"))
        Text(name, Modifier.weight(1f), color = ArenaMenuStyle.text, style = ArenaMenuStyle.font(12.5f, SfWeight.semibold), maxLines = 1, overflow = TextOverflow.Ellipsis)
        trailing()
    }
}

/** A row of choices as chips (a commander, an opponent). */
@Composable
private fun DraftChips(options: List<String>, chosen: String?, choose: (String) -> Unit) {
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        for (option in options) {
            Box(Modifier.defaultMinSize(minHeight = 44.dp).clickable(role = Role.Button) { GameAudio.play(GameSound.UI_TICK); choose(option) }
                .semantics { selected = option == chosen }, contentAlignment = Alignment.Center) {
                io.magicmobile.android.studio.BinderChip(option, chosen = option == chosen)
            }
        }
    }
}

@Composable
private fun DraftFoot(content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit) {
    Row(Modifier.fillMaxWidth().background(Color.Black.copy(alpha = 0.35f)).padding(horizontal = 12.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically, content = content)
}

@Composable
private fun ColumnScope.DraftPicks(state: CommanderDraft.State, card: (String) -> CardInfo?, take: (List<String>) -> Unit) {
    var chosen by remember(state) { mutableStateOf(emptyList<String>()) }
    val need = state.need
    fun toggle(name: String) {
        chosen = when {
            name in chosen -> chosen - name
            chosen.size < need -> chosen + name
            else -> (listOf(chosen.getOrElse(1) { chosen[0] }, name)).takeLast(need)
        }
    }
    val picks = state.picks[0]
    DraftFrame(cards = { columns ->
        item(key = "packHead") {
            Box(Modifier.padding(horizontal = 14.dp, vertical = 4.dp)) { ArenaCaps("Pack ${state.packNumber} · Pick ${state.pickNumber}", 12f) }
        }
        cardRows(state.packs[0], columns, "pack") { name, modifier ->
            DraftCard(name, card(name), name in chosen, modifier, name) { toggle(name) }
        }
    }, side = {
        DraftHeading("Your picks · ${picks.size}")
        if (picks.isEmpty()) Text("No picks yet", color = ArenaMenuStyle.dim, style = ArenaMenuStyle.font(12f, SfWeight.medium))
        for ((group, rows) in pickGroups(picks, card)) {
            DraftHeading(group, rows.sumOf { it.second })
            for ((name, count) in rows) DraftLine(count, name)
        }
    }) {
        DraftFoot {
            Spacer(Modifier.weight(1f))
            ArenaPlayButton(if (chosen.size == need) "Take ${if (need == 1) "it" else "both"}" else "Choose ${need - chosen.size}",
                { take(chosen) }, Modifier.width(200.dp).height(46.dp), fontSize = 18f, enabled = chosen.size == need, identifier = "draft.pick")
        }
    }
}

/** Your picks so far: commanders first, then by colour, with copies (web PicksColumn). */
private fun pickGroups(picks: List<String>, card: (String) -> CardInfo?): List<Pair<String, List<Pair<String, Int>>>> {
    val counts = LinkedHashMap<String, Int>()
    for (name in picks) counts[name] = (counts[name] ?: 0) + 1
    val colorNames = mapOf("W" to "White", "U" to "Blue", "B" to "Black", "R" to "Red", "G" to "Green")
    fun label(name: String): String {
        val info = card(name)
        if (CommanderDraft.commanderOptions(listOf(name), card).isNotEmpty()) return "Commanders"
        if (info?.types?.contains("LAND") == true) return "Lands"
        val identity = info?.colorIdentity ?: emptyList()
        return if (identity.isEmpty()) "Colorless" else if (identity.size > 1) "Multicolor" else colorNames[identity[0]] ?: "Colorless"
    }
    val order = listOf("Commanders", "White", "Blue", "Black", "Red", "Green", "Multicolor", "Colorless", "Lands")
    val grouped = counts.entries.groupBy({ label(it.key) }, { it.key to it.value })
    return order.mapNotNull { key -> grouped[key]?.let { key to it } }
}

@Composable
private fun ColumnScope.DraftBuild(state: CommanderDraft.State, pool: CommanderDraft.Pool, card: (String) -> CardInfo?, restart: () -> Unit, close: () -> Unit,
                                   play: (DraftTableDeck, DraftTableDeck) -> Unit) {
    // A drafter that took no commander gets one nobody drafted.
    val picks = remember(state, pool) {
        val mine = state.picks[0]
        val spare = if (CommanderDraft.commanderOptions(mine, card).isEmpty()) CommanderDraft.spareCommander(state, pool) else null
        if (spare != null) mine + spare else mine
    }
    var deck by remember(state.seed) { mutableStateOf(CommanderDraft.build(picks, pool, card)) }
    val rivals = remember(state, pool) {
        state.picks.drop(1).mapIndexedNotNull { i, list ->
            val built = CommanderDraft.build(list, pool, card) ?: CommanderDraft.build(list + (CommanderDraft.spareCommander(state, pool) ?: ""), pool, card)
            built?.let { tableDeck(it, "Drafter ${i + 2}", card) }
        }
    }
    var rival by remember(state.seed) { mutableStateOf(0) }
    val current = deck
    if (current == null) { DraftMessage("No commander"); return }
    val identity = card(current.commander)?.colorIdentity ?: emptyList()
    fun inDeck(name: String) = current.cards.count { it == name }
    fun owned(name: String) = picks.count { it == name }
    fun fits(name: String) = (card(name)?.colorIdentity ?: listOf("?")).all { it in identity }
    val shown = picks.distinct().filter { it != current.commander }
        .sortedWith(compareByDescending<String> { fits(it) }.then(io.magicmobile.android.core.WebParity.localeOrder))
    val problems = CommanderDraft.problems(current, card)
    fun toggle(name: String) {
        if (!fits(name)) return
        deck = current.copy(cards = if (inDeck(name) < owned(name)) current.cards + name else current.cards.filter { it != name })
    }
    fun setBasic(basic: String, delta: Int) { deck = current.copy(basics = current.basics + (basic to maxOf(0, (current.basics[basic] ?: 0) + delta))) }
    val basics = CommanderDraft.BASICS.filterKeys { it in identity }.values.toList().ifEmpty { listOf("Wastes") }
    DraftFrame(cards = { columns ->
        item(key = "poolHead") {
            Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                ArenaCaps("Your pool", 12f)
                Spacer(Modifier.weight(1f))
                ArenaButton({ deck = CommanderDraft.build(picks, pool, card, current.commander) ?: current }, kind = ArenaButtonKind.SECONDARY, compact = true) {
                    ArenaButtonText("Auto-build")
                }
            }
        }
        cardRows(shown, columns, "pool") { name, modifier ->
            DraftCard(name, card(name), inDeck(name) > 0, modifier, "$name, ${inDeck(name)} of ${owned(name)} in deck", dim = !fits(name),
                count = if (owned(name) > 1) "${inDeck(name)}/${owned(name)}" else null) { toggle(name) }
        }
    }, side = {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            ArenaCaps("Deck · ${current.size}/60", 11f)
            Spacer(Modifier.weight(1f))
            ArenaButton(restart, kind = ArenaButtonKind.SECONDARY, compact = true) { ArenaButtonText("New draft") }
        }
        DraftHeading("Commander")
        DraftChips((listOf(current.commander) + CommanderDraft.commanderOptions(picks, card)).distinct().take(6), current.commander) { name ->
            deck = CommanderDraft.build(picks, pool, card, name) ?: current
        }
        DraftHeading("Basic lands", current.basics.values.sum())
        for (basic in basics) DraftLine(current.basics[basic] ?: 0, basic) {
            for ((symbol, step, label) in listOf(Triple("−", -1, "Remove one $basic"), Triple("+", 1, "Add one $basic"))) {
                Box(Modifier.size(32.dp).clickable(role = Role.Button) { GameAudio.play(GameSound.UI_TICK); setBasic(basic, step) }
                    .semantics { contentDescription = label }, contentAlignment = Alignment.Center) {
                    Text(symbol, color = ArenaMenuStyle.gold, style = ArenaMenuStyle.font(16f, SfWeight.bold))
                }
            }
        }
        if (current.size != 60) ArenaButton({ deck = current.copy(basics = CommanderDraft.splitBasics(CommanderDraft.DECK_MAIN - current.cards.size, identity, current.cards, card)) },
            kind = ArenaButtonKind.SECONDARY, compact = true) { ArenaButtonText("Basics to 60") }
        for (problem in problems) Text(problem, color = ArenaMenuStyle.ember, style = ArenaMenuStyle.font(12f, SfWeight.semibold))
        DraftHeading("Opponent")
        DraftChips(rivals.map { it.commander }, rivals.getOrNull(rival)?.commander) { name -> rival = rivals.indexOfFirst { it.commander == name }.coerceAtLeast(0) }
    }) {
        DraftFoot {
            ArenaButton(close, kind = ArenaButtonKind.SECONDARY, compact = true) { ArenaButtonText("Done") }
            ArenaPlayButton("Play", { rivals.getOrNull(rival)?.let { play(tableDeck(current, "Draft · ${current.commander}", card), it) } },
                Modifier.weight(1f).height(46.dp), fontSize = 18f, enabled = problems.isEmpty() && rivals.getOrNull(rival) != null, identifier = "draft.play")
        }
    }
}

private fun tableDeck(deck: CommanderDraft.DraftDeck, name: String, card: (String) -> CardInfo?): DraftTableDeck =
    DraftTableDeck(name, deck.commander, card(deck.commander)?.colorIdentity ?: emptyList(), CommanderDraft.deck(deck, name))
