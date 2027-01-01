package io.magicmobile.android.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import io.magicmobile.android.game.AppConfig
import io.magicmobile.android.game.AppConfigState

/**
 * The phone's copy of the server's settings (iOS AppConfigStore; mm_app_config): kept in the app's preferences so it applies
 * offline, published to [AppConfigState] for the rules that read it, and the menu's notice as Compose state.
 */
object AppConfigStore {
    private const val KEY = "magicmobile.appConfig"
    /** The notice the player closed, by id: it doesn't come back. */
    private const val DISMISSED_KEY = "magicmobile.appConfig.dismissedNotice"

    /** The notice to show on the main menu, unless the player closed it. */
    var shownNotice by mutableStateOf<AppConfig.Notice?>(null); private set

    /** Once AppPreferences is ready: the last copy. */
    fun load() {
        AppConfigState.current = AppConfig.parse(AppPreferences.raw()?.getString(KEY, null) ?: "") ?: AppConfig()
        refreshNotice()
    }

    /** Keeps a reply from the server; anything else is ignored and the last copy stays. */
    fun store(text: String) {
        val parsed = AppConfig.parse(text) ?: return
        AppConfigState.current = parsed
        AppPreferences.raw()?.edit()?.putString(KEY, text)?.apply()
        refreshNotice()
    }

    /**
     * What a deck leans on, kept so the card catalogue is only opened for a deck that is new or changed (iOS DeckStyleStore).
     * One preference holds them all, newest last.
     */
    private const val STYLES_KEY = "magicmobile.deckStyles"
    private fun styleName(deck: io.magicmobile.android.core.Deck) =
        deck.entries.map { "${it.quantity} ${it.name} ${it.section}" }.sorted().joinToString("\n").let { "${it.hashCode().toUInt()}-${it.length}" }

    fun keptStyle(deck: io.magicmobile.android.core.Deck): io.magicmobile.android.game.DeckStyle? {
        val name = styleName(deck)
        val row = AppPreferences.raw()?.getString(STYLES_KEY, null).orEmpty().lines().lastOrNull { it.substringBefore(' ') == name } ?: return null
        val n = row.split(' ').drop(1).mapNotNull(String::toIntOrNull)
        return if (n.size == 5) io.magicmobile.android.game.DeckStyle(n[0], n[1], n[2], n[3], n[4]) else null
    }

    suspend fun style(deck: io.magicmobile.android.core.Deck, catalogue: suspend () -> io.magicmobile.android.core.Catalogue): io.magicmobile.android.game.DeckStyle? {
        keptStyle(deck)?.let { return it }
        val cards = try { catalogue() } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) { return null }
        val style = io.magicmobile.android.game.DeckStyle.of(deck, cards::find)
        val rows = AppPreferences.raw()?.getString(STYLES_KEY, null).orEmpty().lines().filter { it.isNotBlank() }
        AppPreferences.raw()?.edit()?.putString(STYLES_KEY, (rows + "${styleName(deck)} ${style.counts.joinToString(" ") { it.second.toString() }}").takeLast(60).joinToString("\n"))?.apply()
        return style
    }

    fun dismissNotice(notice: AppConfig.Notice) {
        AppPreferences.raw()?.edit()?.putString(DISMISSED_KEY, notice.id)?.apply()
        refreshNotice()
    }

    private fun refreshNotice() {
        val notice = AppConfigState.current.notice
        shownNotice = notice?.takeIf { AppPreferences.raw()?.getString(DISMISSED_KEY, null) != it.id }
    }
}
