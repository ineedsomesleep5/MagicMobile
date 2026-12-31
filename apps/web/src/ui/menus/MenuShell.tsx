/**
 * Every menu page under Arena's top bar over the tavern room, and the games they start (iOS OnDeviceRootView's Arena
 * menus): Home, the Play panel, the Custom Table, the pages behind the tabs and the panels (Options, Updates, Learn).
 * The engine starts loading when the menus open, so it is ready by the time a deck is chosen. A finished solo game is
 * recorded in this browser's player record (Ranked moves your rank), as the phones record theirs.
 */
import { useCallback, useEffect, useMemo, useRef, useState, useSyncExternalStore } from "react";
import { type GameFacts, GameWatch, deckStyles } from "../../core/gameFacts";
import { AIDeckPool, type AIDeck, type DeckStyle, deckStyle, officialDeckID, playerDeckID } from "../../core/aiDeckPool";
import { chosenPrintings } from "../../core/artChoices";
import { setChosenArt } from "../cardArt";
import { appConfig } from "../../core/appConfig";
import { homeEvent } from "../../core/homeEvent";
import type { HouseRule } from "../../core/draft/packDraft";
import type { TableListing, TableTerms } from "../../core/tableBrowser";
import { mergeMatches } from "../../core/remoteGames";
import { DeckLooks, nextReward, PASS_REWARDS, PASS_SLEEVE_KEY, type PassReward, PassRewards, passProgress } from "../../core/seasonPass";
import { CollectionPage, PassCeremony } from "./SeasonPassViews";
import type { PassBefore } from "../arena/GameResult";
import { BracketRules, type BracketRulesFile, CommanderBracket, DeckBracketPreference } from "../../core/brackets";
import { loadCatalogue } from "../../core/deckStudio/catalogue";
import { type CardPrices, loadPrices } from "../../core/deckStudio/deckData";
import { draftFromDeck, DraftPresentation } from "../../core/deckStudio/draft";
import { DeckLibrary, DeckLibraryRecord } from "../../core/deckStudio/library";
import { DeckSync, supabaseDeckSync, SyncState } from "../../core/deckStudio/sync";
import { CardArtSync, CardArtSyncState, supabaseCardArtSync } from "../../core/cardArtSync";
import { loadCustomArt, localCardArt, setCustomArtListeners } from "../customArt";
import type { DeckList, DeckResolver } from "../../core/deckResolver";
import { type MatchRecord, type PlayMode, PlayerRecordStore, rankNote, startingPlayerMode } from "../../core/playerRecord";
import { type RankChange, RankLadder, RankPosition, RankState, RankTier } from "../../core/rankLadder";
import { type LocalEngine, localEngine } from "../../engine/localEngine";
import type { FriendChallenge, RankedAITicket } from "../../core/account";
import { FriendChallengeRules } from "../../core/matchmaking";
import { SupabaseLite } from "../../core/supabaseLite";
import { GuestTable } from "../../table/guestTable";
import { HostTable, type HostKind } from "../../table/hostTable";
import { type AISeat, RELAY_ADAPTER_VERSION } from "../../table/lobby";
import { PreviewRelay } from "../../table/previewHost";
import { SoloTable, type SoloSetup } from "../../table/soloTable";
import { gameAudio } from "../audio";
import { GameScreen } from "../GameScreen";
import { storage } from "../storage";
import { cardImageURL } from "../cardArt";
import { AccountSignInCard, PrivacyCard } from "./AccountCards";
import { AwardCeremony } from "./AwardViews";
import { NameGate } from "./NameGate";
import { account, challenges, completeGoogleSignIn, connectRecord, funnel, rankedQueue, useAccount, useWatched } from "./accountSession";
import type { VoiceTokenSource } from "../../table/voiceRoom";

/** Voice chat tokens for the board (one function, so the board keeps its voice room across renders). */
const voiceToken: VoiceTokenSource = (channel, seat) => account.voiceToken(channel, seat);
import { ChallengeBanner } from "./ChallengeBanner";
import { GuestRoom } from "./GuestRoom";
import { SAMPLE_LOBBY } from "./sampleLobby";
import { Conversation } from "./Conversation";
import { ARENA_TABLES, RANDOM_TABLE } from "../arena/tables";
import { TABLE_PICK_KEY } from "./TableRow";
import { CustomTable, type AIDeckGroup } from "./CustomTable";
import { FriendsPanel } from "./FriendsPanel";
import { Leaderboard } from "./Leaderboard";
import { PublicProfile } from "./PublicProfile";
import type { DeckBoxModel } from "./DeckBox";
import { DecksPage, type ShelfDeck } from "./DecksPage";
import { DeckStudioScreen, type StudioRoute } from "./DeckStudio";
import { Home, type HomeContent } from "./Home";
import { MenuPanel, MetalDefs, PanelHeader, useMenuZoom } from "./kit";
import { LearnPanel } from "./Learn";
import { Options, type OptionsPage } from "./Options";
import { startPerformanceSample } from "./performanceLog";
import { type ArenaPlayMode, type DeckSection, PlayPanel, type PlayModel, type PlayTab, type RecentGame } from "./PlayPanel";
import { DraftHub, hasAnyDraft, readPackDraft } from "./draft/DraftHub";
import { personasFor } from "../../core/aiPersonas";
import { hasSavedDraft } from "./DraftScreen";
import type { J } from "../../core/json";
import { ProfilePage } from "./ProfilePage";
import { RankedPage } from "./RankedPage";
import { RoomBackdrop } from "./RoomBackdrop";
import { BracketPage } from "./showcase";
import { type MenuTab, TopBar } from "./TopBar";
import { UpdatesPanel } from "./Updates";
import "./menus.css";
import { LessonCatalog, type LessonInfo, LessonText } from "../../core/lessons";
import { LessonTable } from "../../table/lessonTable";

export interface MenuData { resolver: DeckResolver; precons: DeckList[]; pool: AIDeckPool;
  /** Wizards' Commander precons XMage can play (official-precons.json), newest first; players' decks only. */
  official?: AIDeck[] }

const read = (key: string, fallback: string) => storage.get(key) ?? fallback;
const readNumber = (key: string, fallback: number, min: number, max: number) => {
  const value = Number.parseInt(storage.get(key) ?? "", 10);
  return Number.isInteger(value) && value >= min && value <= max ? value : fallback;
};
/** A value kept in this browser like the phones' @AppStorage: read once, written on every change. */
function useStored<T extends string | number>(key: string, initial: () => T): [T, (value: T) => void] {
  const [value, setValue] = useState<T>(initial);
  return [value, useCallback((next: T) => { setValue(next); storage.set(key, String(next)); }, [key])];
}

const useEngine = (engine: LocalEngine) => {
  useSyncExternalStore((listener) => engine.subscribe(listener), () => engine.version);
  return engine.state;
};

/** A name the table accepts (OnDeviceSetupModel.playerName): 1–24 characters once trimmed. */
const validPlayerName = (name: string) => name.trim().length >= 1 && name.trim().length <= 24;

interface ActiveGame {
  table: SoloTable; key: number; mode: PlayMode; level?: string; aiMistakes?: number; deck: AIDeck; deckBracket: number; opponents: AIDeck[]; skill: number;
  /** A ranked game's server ticket: its result settles there with the game record. */
  ticket?: { id: string; seeded: boolean };
  /** The table Quick Match's Advanced or the Custom Table picked (TableRow); otherwise the game draws one. */
  pickedTable?: string;
  /** The deck's sleeve for this game (DeckLooks): a season, or null for none. */
  sleeveSeason: string | null;
  /** The AI seats' persona names (SoloSetup.aiNames). */
  aiNames?: string[];
  /** The season pass's XP when the game began: the result shows what it earned. */
  passBefore: number;
}

/** A relay table this browser joined or hosts, until it closes (the phones' activeMatch with their multiplayer setup). */
interface OnlineGame {
  table: GuestTable | HostTable;
  key: number;
  hosting: boolean;
  mode: PlayMode;
  deck: AIDeck;
  deckBracket: number;
  /** The ranked match both sides report to (ranked queue or a ranked challenge). */
  rankedMatchID?: string;
  /** A challenge sent from this table, waiting for the friend's answer. */
  waitingFor?: string;
  /** A Commander Draft table: the drafted deck, in the engine's "draft" format. */
  drafted?: boolean;
  /** The season pass's XP when the table opened. */
  passBefore: number;
  /** House rules: from the table browser's listing (a table joined from it), or chosen when hosting from it. */
  rules?: HouseRule[];
  /** The table's brackets and mood. */
  terms?: TableTerms;
  /** A table hosted from the table browser starts listed. */
  listPublic?: boolean;
}

export function MenuShell({ data, initialJoinCode = "" }: { data: MenuData; initialJoinCode?: string }) {
  const engine = localEngine();
  const engineState = useEngine(engine);
  const zoom = useMenuZoom();
  useEffect(() => { engine.start().catch(() => undefined); }, [engine]);
  const record = useMemo(() => new PlayerRecordStore(storage), []);
  const [recordVersion, setRecordVersion] = useState(0);
  useEffect(() => { record.refreshSeason(); setRecordVersion((v) => v + 1); }, [record]);
  // The player's account: a page coming back from Google finishes signing in and opens the profile; then the profile,
  // friends and rank load, and each refresh settles ranked results and sends finished games.
  const player = useAccount();
  const server = useMemo(() => connectRecord(record, () => setRecordVersion((v) => v + 1)), [record]);
  useEffect(() => {
    void completeGoogleSignIn().then((back) => {
      if (back.kind === "none") { if (account.state.phase === "idle") void account.start(); return; }
      setMenuTab("profile"); setPlayPanel(false); setCustom(false);
      setNotice(back.kind === "signedIn" ? (back.username ? `Signed in as ${back.username}` : "Signed in with Google") : back.message);
    });
    const visible = () => account.setForeground(document.visibilityState === "visible");
    visible();
    document.addEventListener("visibilitychange", visible);
    return () => document.removeEventListener("visibilitychange", visible);
  }, []);

  const { pool } = data;
  // Your own decks (DeckLibraryStore) and the bracket lists that rate them; both are read again when either changes.
  const library = useMemo(() => new DeckLibrary(storage), []);
  const [libraryVersion, setLibraryVersion] = useState(0);
  const libraryChanged = useCallback(() => setLibraryVersion((v) => v + 1), []);
  // Your decks on every phone and browser signed in to this profile (docs/DECK_SYNC.md).
  const deckSync = useMemo(() => new DeckSync(library, new SyncState(storage), supabaseDeckSync((fn, params) => account.api.rpc(fn, params))), [library]);
  const syncDecks = useCallback(async () => {
    if (account.state.phase !== "ready") return;
    const profile = await account.api.userID().catch(() => undefined);
    if (!profile) return;
    try { await deckSync.sync(profile); } catch { /* offline or refused: the next sync tries again */ }
    libraryChanged();
    // Decks from another device arrive without the colours this browser remembers; the catalogue knows them.
    if (library.decks.some((record) => record.commander && library.colors(record.id).length === 0)) {
      const catalogue = await loadCatalogue().catch(() => undefined);
      for (const record of library.decks) {
        const colors = catalogue && library.colors(record.id).length === 0 ? DraftPresentation.colors(draftFromDeck(record), catalogue) : undefined;
        if (colors) library.rememberColors(record.id, colors);
      }
      libraryChanged();
    }
  }, [deckSync, library, libraryChanged]);
  // Your own card pictures on every phone and browser signed in to this profile (docs/CARD_ART_SYNC.md).
  const cardArtSync = useMemo(() => new CardArtSync(localCardArt, new CardArtSyncState(storage),
    supabaseCardArtSync(account.api, () => account.api.userID())), []);
  const syncCardArt = useCallback(async () => {
    if (account.state.phase !== "ready") return;
    const profile = await account.api.userID().catch(() => undefined);
    if (!profile) return;
    await loadCustomArt();
    try { await cardArtSync.sync(profile); } catch { /* offline or refused: the next sync tries again */ }
  }, [cardArtSync]);
  useEffect(() => {
    let timer: number | undefined;
    // A picture set or removed here goes up a few seconds later.
    const soon = () => { window.clearTimeout(timer); timer = window.setTimeout(() => { void syncCardArt(); }, 3000); };
    setCustomArtListeners((cardKey) => { cardArtSync.noteRemoved(cardKey); soon(); }, soon);
    return () => { window.clearTimeout(timer); setCustomArtListeners(); };
  }, [cardArtSync, syncCardArt]);
  const accountReady = player.state.phase === "ready";
  // The server's settings for the web (appConfig): the menu's notice, name fixes, feature switches.
  // Awards need a profile (mm_require_profile): a visitor who hasn't chosen a name yet has none to show.
  const named = player.state.username !== undefined;
  useEffect(() => { if (accountReady) void player.refreshAppConfig(); }, [accountReady, player]);
  useEffect(() => { if (accountReady && named) void player.refreshAwards(); }, [accountReady, named, player]);
  // How far a new visitor gets (webFunnel.ts; sent only while the server's switch is on).
  useEffect(() => { if (accountReady) funnel.start(player.state.username !== undefined); }, [accountReady, player]);
  useEffect(() => { if (named) funnel.mark("named"); }, [named]);
  const newAward = player.state.awards.find((award) => !award.seen);
  const appNotice = useSyncExternalStore(appConfig.subscribe, () => appConfig.shownNotice());
  useEffect(() => {
    if (!accountReady) return;
    void syncDecks();
    void syncCardArt();
    const every = window.setInterval(() => { if (document.visibilityState === "visible") { void syncDecks(); void syncCardArt(); } }, 5 * 60_000);
    const back = () => { if (document.visibilityState === "visible") { void syncDecks(); void syncCardArt(); } };
    document.addEventListener("visibilitychange", back);
    return () => { window.clearInterval(every); document.removeEventListener("visibilitychange", back); };
  }, [accountReady, player.state.username, syncDecks, syncCardArt]);
  // A change here goes up a few seconds after the last one (only when something is waiting to go up).
  useEffect(() => {
    if (!accountReady || !(library.decks.some((record) => deckSync.isDirty(record)) || deckSync.record.tombstones.length > 0)) return;
    const timer = window.setTimeout(() => { void syncDecks(); }, 3000);
    return () => window.clearTimeout(timer);
  }, [libraryVersion, accountReady, syncDecks, deckSync, library]);
  const [bracketRules, setBracketRules] = useState(BracketRules.empty);
  useEffect(() => {
    fetch("/generated/commander-brackets.json").then((r) => (r.ok ? r.json() : Promise.reject(new Error(String(r.status)))))
      .then((file: BracketRulesFile) => setBracketRules(new BracketRules(file))).catch(() => undefined);
  }, []);
  /** A saved deck as the table plays it: rated by its list, raised by the player's own label (DeckBracketPreference). */
  const localDeck = useCallback((record: DeckLibraryRecord): AIDeck => {
    // Sideboard and maybeboard stay out of the game (DeckStudioPlayProjection); any other section reaches the resolver,
    // which names it.
    const full = DeckLibraryRecord.deckList(record);
    const deckList = { ...full, entries: full.entries.filter((entry) => !["sideboard", "maybeboard", "considering"].includes(entry.section.trim().toLowerCase())) };
    const bracket = DeckBracketPreference.effective(bracketRules.evaluateDeck(deckList).minimum, DeckBracketPreference.declared(DeckLibraryRecord.selectionID(record), storage));
    return { id: record.id, name: record.name, subtitle: CommanderBracket.name(bracket), colors: library.colors(record.id).join(""),
      commander: record.commander?.cardName ?? "", bracket, deckList };
  }, [bracketRules, library, libraryVersion]);
  // Every deck by its selection id: your decks, the precons, then the included decks (the phones' "local:…", "precon:…", "included:…").
  const deckFor = useCallback((id: string): AIDeck | undefined => {
    if (id.startsWith("local:")) { const record = library.bySelection(id); return record ? localDeck(record) : undefined; }
    if (id.startsWith("official:")) return data.official?.find((deck) => officialDeckID(deck) === id);
    return id.startsWith("precon:") ? pool.deck(id.slice(7)) : pool.playerDeck(id);
  }, [pool, library, localDeck, data.official]);
  const box = (id: string, deck: AIDeck): DeckBoxModel => ({ id, name: deck.name, commander: deck.commander || undefined, colors: [...deck.colors], subtitle: CommanderBracket.name(deck.bracket) });
  const sections: DeckSection[] = useMemo(() => [
    ...(library.decks.length > 0 ? [{ id: "mine", title: "My Decks", decks: library.decks.map((r) => box(DeckLibraryRecord.selectionID(r), localDeck(r))) }] : []),
    { id: "precons", title: "Precons", decks: pool.all.filter((d) => !d.id.startsWith("ai-")).map((d) => box(`precon:${d.id}`, d)) },
    ...CommanderBracket.all.map((bracket) => ({
      id: `included-${bracket}`, title: `Included · ${CommanderBracket.name(bracket)}`,
      decks: pool.bracketDecks.filter((d) => d.bracket === bracket).map((d) => box(playerDeckID(d), d)),
    })).filter((s) => s.decks.length > 0),
    // Wizards' precons by year, newest first (the subtitle ends with the year).
    ...[...new Set((data.official ?? []).map((d) => d.subtitle.slice(-4)))].map((year) => ({
      id: `official-${year}`, title: `Official precons · ${year}`,
      decks: (data.official ?? []).filter((d) => d.subtitle.endsWith(year)).map((d) => box(officialDeckID(d), d)),
    })),
  ], [pool, library, localDeck, data.official]);

  // Every deck the app ships, for Deck Studio's Fill to 100 (deckStudio/fill.ts).
  const curatedLists = useMemo(() => pool.all.map((d) => d.deckList), [pool]);
  const firstPreconID = `precon:${pool.all.filter((d) => !d.id.startsWith("ai-"))[0]?.id ?? pool.all[0].id}`;
  // A deck page on the website links here with `?deck=precon:…` or `?deck=included:…`: that deck is chosen, and Play now plays it.
  const [linkedDeck] = useState(() => {
    const id = new URLSearchParams(location.search).get("deck");
    return id && !id.startsWith("local:") && deckFor(id) ? id : undefined;
  });
  // Home pages the player closed ("New" cards), kept in this browser.
  const [homeDismissed, setHomeDismissed] = useState<string[]>(() => read("mm.web.home.dismissed", "").split(",").filter(Boolean));
  const dismissHome = (id: string) => setHomeDismissed((old) => { const next = [...new Set([...old, id])]; storage.set("mm.web.home.dismissed", next.join(",")); return next; });
  const [selectedDeckID, setSelectedDeckID] = useStored("mm.web.deck.selected", () => {
    if (linkedDeck) { storage.set("mm.web.deck.selected", linkedDeck); return linkedDeck; }
    const saved = storage.get("mm.web.deck.selected");
    return saved && deckFor(saved) ? saved : firstPreconID;
  });
  const deck = deckFor(selectedDeckID);
  // The board draws the art chosen in Deck Studio: the playing deck's first, then the other saved decks'.
  useEffect(() => {
    const playing = library.decks.find((r) => DeckLibraryRecord.selectionID(r) === selectedDeckID)?.id;
    setChosenArt(chosenPrintings(library.decks, playing));
  }, [library, libraryVersion, selectedDeckID]);
  const deckBracket = deck?.bracket;
  const [mode, setMode] = useStored<ArenaPlayMode>("mm.web.play.mode", () => (["quick", "ranked", "custom", "draft"].includes(read("mm.web.play.mode", "")) ? read("mm.web.play.mode", "") : "quick") as ArenaPlayMode);
  const [tab, setTab] = useState<PlayTab>("find");
  /** A public draft room picked in the table browser: the draft opens straight into it. */
  const [draftJoin, setDraftJoin] = useState<string>();
  const [quickBracket, setQuickBracket] = useStored("mm.web.quick.bracket", () => readNumber("mm.web.quick.bracket", 0, 0, 5));
  const [quickDeckID, setQuickDeckID] = useStored("mm.web.quick.deck", () => read("mm.web.quick.deck", ""));
  const [quickSkill, setQuickSkill] = useStored("mm.web.quick.skill", () => readNumber("mm.web.quick.skill", 3, 1, 10));
  // Easy, Medium or Hard pick the AI's deck by Power and set its skill; Advanced keeps the bracket, deck and skill controls.
  const [quickLevel, setQuickLevel] = useStored("mm.web.quick.level", () => read("mm.web.quick.level", "medium"));
  const [tablePick, setTablePick] = useStored(TABLE_PICK_KEY, () => read(TABLE_PICK_KEY, RANDOM_TABLE));
  const [starting, setStarting] = useStored<"roll" | "choose">("mm.web.solo.starting", () => (read("mm.web.solo.starting", "roll") === "choose" ? "choose" : "roll"));
  const [playerMode, setPlayerMode] = useStored<"ai" | "online">("mm.web.custom.players", () => (read("mm.web.custom.players", "ai") === "online" ? "online" : "ai"));
  /** How many people the table this browser hosts seats (RelayTablePanel's player count). */
  const [hostSeats, setHostSeatsRaw] = useStored("mm.web.custom.hostSeats", () => readNumber("mm.web.custom.hostSeats", 2, 2, 4));
  const setHostSeats = (seats: 2 | 3 | 4) => setHostSeatsRaw(seats);
  const [aiSkill, setAISkill] = useStored("mm.web.solo.aiSkill", () => readNumber("mm.web.solo.aiSkill", 2, 1, 10));
  const [seats, setSeatsRaw] = useState<string[]>(() => {
    const saved = read("mm.web.custom.seats", "").split(",").filter((id) => pool.deck(id));
    return saved.length >= 1 && saved.length <= 3 ? saved : [pool.all[1 % pool.all.length].id];
  });
  const setSeats = (next: string[]) => { setSeatsRaw(next); storage.set("mm.web.custom.seats", next.join(",")); };
  const [name, setNameRaw] = useState(() => storage.get("mm.web.name") ?? "");
  const setName = (value: string) => { setNameRaw(value); storage.set("mm.web.name", value.trim()); };
  const [joinCode, setJoinCode] = useState(initialJoinCode);

  const [menuTab, setMenuTab] = useState<MenuTab>("home");
  /** Deck Studio over the menus: a deck in the builder, a new deck, or the importer. */
  const [studio, setStudio] = useState<StudioRoute>();
  const [drafting, setDrafting] = useState(false);
  const [playPanel, setPlayPanel] = useState(false);
  // An invite link opens the Custom Table on Online with its code.
  const [custom, setCustom] = useState(initialJoinCode !== "");
  useEffect(() => { if (initialJoinCode) setPlayerMode("online"); }, [initialJoinCode, setPlayerMode]);
  const [panel, setPanel] = useState<"settings" | "updates" | "learn" | "bracket" | "friends">();
  const [settingsPage, setSettingsPage] = useState<OptionsPage>();
  /** A player's public profile or a conversation, over the menus (and over Friends when opened from it). */
  const [social, setSocial] = useState<{ kind: "profile" | "conversation"; username: string }>();
  const [leaderboard, setLeaderboard] = useState(false);
  useEffect(() => {
    const open = (event: Event) => setSocial({ kind: "profile", username: (event as CustomEvent<string>).detail });
    window.addEventListener("mm:open-profile", open);
    return () => window.removeEventListener("mm:open-profile", open);
  }, []);
  const [game, setGame] = useState<ActiveGame>();
  // The lessons (lessons.ts): their list, and the one on the table. A lesson is never recorded as a game.
  const [lessons, setLessons] = useState<LessonInfo[]>([]);
  const [lessonGame, setLessonGame] = useState<{ table: LessonTable; key: number }>();
  useEffect(() => {
    fetch("/generated/lessons/lessons.json").then((r) => (r.ok ? r.json() : Promise.reject(new Error(String(r.status)))))
      .then((value) => setLessons(LessonCatalog.parse(value))).catch(() => setLessons([]));
  }, []);
  // Your games from the phone too (mm_my_games), read each time the profile opens and after each game.
  const [remoteGames, setRemoteGames] = useState<readonly MatchRecord[]>([]);
  useEffect(() => {
    if ((menuTab !== "profile" && menuTab !== "ranked") || game || player.state.phase !== "ready" || !player.state.username) return;
    let live = true;
    void account.myGames().then((games) => { if (live && games) setRemoteGames(games); });
    return () => { live = false; };
  }, [menuTab, game, player.state.phase, player.state.username]);
  // The season pass (seasonPass.ts): this season's games from every device, weekend games twice while the switch is on.
  const passRewards = useMemo(() => new PassRewards(storage), []);
  const pass = useMemo(() => passProgress(mergeMatches(record.matches, remoteGames), Date.now(), appConfig.isOn("doubleWeekends", true)),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [record.matches.length, remoteGames, game]);
  // The tables the pass lets you pick (Volcano at 20 XP, Utopia at 35, all at 50); a pick you don't own draws one as usual.
  const ownedTables = useMemo(() => passRewards.tables(ARENA_TABLES, pass.reached), [passRewards, pass]);
  const ownedTable = (table: string | undefined) => (table && ownedTables.includes(table) ? table : undefined);
  /** What the last Ranked game did to your rank, for the result's rank strip, and why a win didn't count once the server says. */
  const [rankChange, setRankChange] = useState<{ key: number; change: RankChange; note?: string }>();
  /** Every game's key, never reused: a key seen again after the menu (the count began at 1 again) showed the earlier game's
   *  rank on the result and skipped recording the new game, so its ranked result never went up (Caleb, 2026-10-26). */
  const gameKey = useRef(0);
  const [error, setError] = useState<string>();

  useEffect(() => { if (!game) gameAudio.setScene("menu"); }, [game]);
  // Browsers start audio on the first press; the menu's music waits for it.
  useEffect(() => {
    const unlock = () => gameAudio.unlock();
    window.addEventListener("pointerdown", unlock, { capture: true });
    window.addEventListener("keydown", unlock, { capture: true });
    return () => { window.removeEventListener("pointerdown", unlock, { capture: true }); window.removeEventListener("keydown", unlock, { capture: true }); };
  }, []);

  const mismatch = engineState.manifest && (engineState.manifest.catalogueHash !== data.resolver.catalogueHash || engineState.manifest.upstream !== data.resolver.upstreamCommit);
  const engineReady = engineState.stage === "ready" && !mismatch;
  useEffect(() => { if (engineReady) funnel.mark("engine_ready"); }, [engineReady]);
  const engineStatus = mismatch ? "This page’s cards don’t match the engine. Reload the page."
    : engineState.stage === "downloading" ? `Downloading the engine… ${engineState.total > 0 ? Math.min(100, Math.floor((engineState.loaded / engineState.total) * 100)) : 0}%`
    : engineState.stage === "failed" ? `The engine could not start. ${engineState.error ?? ""}`
    : engineState.stage !== "ready" ? "Starting the engine…" : undefined;
  const mayStart = engineReady && validPlayerName(name || "Player") && deck !== undefined && !game;

  const rank = record.rank;
  const shownRank = RankState.shownPosition(rank);
  void recordVersion;

  // MARK: Starting and recording games

  /** A lesson; after the last one, the Play panel (the web has no guided game). */
  const startLesson = (id: string) => {
    const info = lessons.find((lesson) => lesson.id === id);
    if (!info) return;
    const next = LessonCatalog.next(id, lessons);
    const table = new LessonTable(info, next ? LessonText.next : "Play a Game", () => { setLessonGame(undefined); setPanel("learn"); },
      () => { setLessonGame(undefined); if (next) startLesson(next.id); else setPlayPanel(true); });
    setPanel(undefined);
    setLessonGame({ table, key: ++gameKey.current });
    void table.start();
  };

  /** `drafted`: a Commander Draft game, your drafted deck against an AI drafter's, both in the engine's "draft" format. */
  const begin = (gameMode: PlayMode, opponents: AIDeck[], skill: number, ticket?: RankedAITicket, pickedTable?: string, drafted?: AIDeck, level?: string) => {
    const playing = drafted ?? deck;
    const bracket = drafted ? drafted.bracket : deckBracket;
    if (!playing || bracket === undefined) return;
    const engineDeck = (list: AIDeck["deckList"]) => (drafted ? { ...(data.resolver.resolve(list) as Record<string, J>), format: "draft" } : data.resolver.resolve(list));
    // The deck's own look from the Decks page: its sleeve, and its table once the pass lets you choose one.
    const looks = new DeckLooks(storage);
    const ownTable = looks.get(selectedDeckID).table;
    const picked = ownedTable(ownTable) ?? (ownTable === RANDOM_TABLE && ownedTables.length > 0 ? undefined : pickedTable);
    const sleeveSeason = looks.sleeve(selectedDeckID, new PassRewards(storage).sleeves(), storage.get(PASS_SLEEVE_KEY)) ?? null;
    funnel.mark("play_pressed");
    setError(undefined);
    if (!drafted && appConfig.isOn("gameFacts", false)) void styleOf(playing);
    try {
      const setup: SoloSetup = {
        name: (player.state.username ?? (name.trim() || "Player")).slice(0, 24), deck: engineDeck(playing.deckList),
        aiDecks: opponents.map((o) => engineDeck(o.deckList)), aiSkill: skill,
        // The AI seats are people: a draft's rivals keep their drafters' names, other games meet personas from the seed.
        aiNames: drafted ? opponents.map((o) => o.name) : personasFor(Number((ticket?.seed ?? BigInt(Math.floor(Math.random() * 2 ** 31))) % 2147483647n), opponents.length).map((p) => p.name),
        startingPlayerMode: startingPlayerMode(gameMode, starting) as "roll" | "choose",
        ...(ticket ? { seed: ticket.seed } : {}),
        ...(ticket?.ai ? { aiMistakePercent: ticket.ai.mistakePercent } : {}),
      };
      // A rematch is a new game. A ranked one is the next match: a new ticket and seed from the server (startRankedAI), or
      // its result never reaches the ladder (Caleb, 2026-10-26: wins after New Game didn't move his rank).
      let first = true;
      const open = (key: number) => {
        const table: SoloTable = new SoloTable(engine, setup, () => setGame(undefined),
          gameMode === "ranked" ? () => startRankedAI() : () => open(++gameKey.current));
        const carried = first && ticket ? { id: ticket.id, seeded: true } : undefined;
        first = false;
        setGame({ table, key, mode: gameMode, level, aiMistakes: ticket?.ai?.mistakePercent, deck: playing, deckBracket: bracket, opponents, skill, ticket: carried, pickedTable: picked, sleeveSeason, aiNames: setup.aiNames, passBefore: pass.points });
        void table.start();
      };
      setPlayPanel(false); setCustom(false); setDrafting(false);
      open(++gameKey.current);
    } catch (failure) {
      setError(failure instanceof Error ? failure.message : String(failure));
    }
  };

  const startQuick = () => {
    if (!deck || deckBracket === undefined) return;
    const level = quickLevel === "advanced" ? undefined : appConfig.current.quickMatch?.[quickLevel] ?? pool.power?.quickMatch[quickLevel];
    if (level) {
      const opponent = pool.pickByPower({ target: level.power, avoidingCommander: deck.commander, recent: [...record.recentAIDecks] });
      if (opponent) { begin("quick", [opponent], level.skill, undefined, ownedTable(tablePick), undefined, quickLevel); return; }
    }
    const opponentBracket = quickBracket === 0 ? Math.min(4, deckBracket) : quickBracket;
    const chosen = quickDeckID ? pool.deck(quickDeckID) : undefined;
    // "Match my deck" at Battlecruiser or below meets a precon: the Battlecruiser AI decks are tuned tribal lists.
    const opponent = chosen ?? pool.pick({ bracket: opponentBracket, avoidingCommander: deck.commander, recent: [...record.recentAIDecks],
      preconsOnly: quickBracket === 0 && opponentBracket <= 2 });
    if (opponent) begin("quick", [opponent], Math.min(10, Math.max(1, quickSkill)), undefined, quickLevel === "advanced" ? tablePick : ownedTable(tablePick));
  };

  /**
   * Ranked: a person from the queue when one is searching near your rank (signed in), else an AI at your tier
   * (findRankedMatch).
   */
  const findRanked = () => {
    if (!deck || deckBracket === undefined || deckBracket > RankTier.maxDeckBracket(RankState.deckLimitTier(rank))) return;
    record.refreshSeason();
    if (player.state.phase === "ready" && player.state.username) {
      void rankedQueue.search(relayProtocol, RankPosition.step(rank.position), deckBracket).then((outcome) => {
        if (outcome.kind === "ai") startRankedAI();
        else if (outcome.kind === "human") void startRankedHuman(outcome.ticket.matchId!, outcome.ticket.role === "host", outcome.ticket.tableCode, outcome.ticket.opponent);
      });
    } else startRankedAI();
  };

  /** What a deck leans on; the card catalogue is only fetched for a deck that is new or changed. */
  const styleOf = async (of: AIDeck): Promise<DeckStyle | undefined> => {
    const kept = deckStyles.kept(of.deckList);
    if (kept) return kept;
    const catalogue = await loadCatalogue().catch(() => undefined);
    if (!catalogue) return undefined;
    const style = deckStyle(of.deckList, (name) => catalogue.card(name));
    deckStyles.keep(of.deckList, style);
    return style;
  };

  /** What a finished game says about how it plays; nothing while the server's switch is off. */
  const factsOf = (watch: GameWatch, snapshot: Parameters<GameWatch["facts"]>[0], outcome: "win" | "loss" | "draw", more: GameFacts, playing: AIDeck): { facts?: GameFacts } => {
    if (!appConfig.isOn("gameFacts", false)) return {};
    const style = deckStyles.kept(playing.deckList);
    return { facts: { ...watch.facts(snapshot, outcome), ...more, ...(style ? { style } : {}) } };
  };

  const startRankedAI = () => {
    if (!deck || deckBracket === undefined) return;
    const tier = rank.position.tier;
    // The deck nearest the Power target from the tier's bracket or lower (docs/DECK_POWER.md); by bracket if unrated. The
    // server's ticket sets the target, skill and mistakes (ranked_ai_tuning: tuned without a build); else the bundled bands.
    const pickOpponent = (power?: number, style?: DeckStyle) => {
      const target = power ?? (pool.power && AIDeckPool.rankedTarget(RankTier.index(tier), rank.position.division, pool.power.rankedTiers));
      return (target !== undefined && pool.power
        ? pool.pickByPower({ target, maxBracket: RankTier.maxDeckBracket(tier), avoidingCommander: deck.commander, recent: [...record.recentAIDecks],
            closest: pool.power && AIDeckPool.closest(pool.power, RankTier.index(tier)), style })
        : undefined) ?? pool.pick({ bracket: RankPosition.opponentBracket(rank.position), avoidingCommander: deck.commander, recent: [...record.recentAIDecks],
          preconsOnly: RankTier.preconOpponentsOnly(tier), onlyPrecons: RankTier.preconOpponentsOnly(tier) ? AIDeckPool.gentlestPrecons : undefined });
    };
    // Picked first, so no ticket is opened (and later abandoned as a loss) when there is no opponent to play.
    const opponent = pickOpponent();
    if (!opponent) return;
    // Signed in, the server issues the game's ticket and seed so the result counts there too (startRankedAIGame).
    if (player.state.phase === "ready" && player.state.username) {
      // A finished game's result goes up first, so the server never takes an unsent game for one left unfinished.
      const sent = record.pendingRankedResults.length > 0 ? Promise.resolve(account.afterRefresh?.()).catch(() => undefined) : Promise.resolve();
      void sent.then(() => account.startRankedAIGame(deckBracket)).then(async (ticket) => {
        // Winning very fast lately: the ticket asks for a deck that answers this one, read from the card catalogue.
        const tuned = ticket?.ai ? pickOpponent(ticket.ai.power, ticket.ai.counter ? await styleOf(deck) : undefined) ?? opponent : opponent;
        if (ticket?.forfeited) {
          leftGames.current = ticket.forfeited === 1 ? "Your last ranked game was left unfinished, so it counted as a loss."
            : `${ticket.forfeited} ranked games were left unfinished, so they counted as losses.`;
        }
        begin("ranked", [tuned], ticket?.ai?.skill ?? RankTier.aiSkill(tier), ticket ?? undefined, ownedTable(tablePick));
        if (ticket) void account.beginRankedAIGame(ticket.id);
      });
    } else begin("ranked", [opponent], RankTier.aiSkill(tier), undefined, ownedTable(tablePick));
  };

  // MARK: Tables with people (OnDeviceRootView's hostRelay / joinRelay, challenges and the ranked queue)

  const identity = useMemo(() => ({ upstreamCommit: data.resolver.upstreamCommit, catalogueHash: data.resolver.catalogueHash, adapterVersion: RELAY_ADAPTER_VERSION }), [data]);
  /** Phones share a table only with the same engine build (the ranked queue and challenges check it). */
  const relayProtocol = `${identity.upstreamCommit}/${identity.catalogueHash}/${identity.adapterVersion}`.slice(0, 200);
  const [online, setOnline] = useState<OnlineGame>();
  const onlineKey = useRef(0);
  const onlineNow = useRef<OnlineGame | undefined>(undefined);
  onlineNow.current = online;
  const [notice, setNotice] = useState<string>();
  // Said once the player is back in the menus: a ranked game they left earlier counted as a loss.
  const leftGames = useRef<string | undefined>(undefined);
  useEffect(() => { if (!notice) return; const timer = window.setTimeout(() => setNotice(undefined), 6000); return () => window.clearTimeout(timer); }, [notice]);
  useEffect(() => { if (!game && leftGames.current) { setNotice(leftGames.current); leftGames.current = undefined; } }, [game]);
  // A reward reached for the first time: its ceremony, once, back in the menus.
  const [passCeremony, setPassCeremony] = useState<PassReward>();
  useEffect(() => {
    if (game || !passRewards.keep(pass)) return;
    const newest = [...PASS_REWARDS].reverse().find((r) => pass.reached.includes(r.reward));
    if (newest) setPassCeremony(newest.reward);
  }, [pass, game, passRewards]);
  // The Collection (SeasonPassViews): what the pass gave you, opened from Ranked, Profile or a ceremony.
  const [collection, setCollection] = useState(false);
  const playerName = () => (player.state.username ?? (name.trim() || "Player")).slice(0, 24);
  useWatched(challenges);
  useWatched(rankedQueue);

  /** Joins a table by its code, or opens one this browser hosts (`seats` people), with the chosen deck. */
  /** `drafted`: a Commander Draft deck (engine format "draft") instead of the chosen deck; `aiSeats`: AI drafters at a hosted table. */
  const openOnline = async (options: { host?: { seats: 2 | 3 | 4; kind: HostKind }; code?: string; mode: PlayMode; rankedMatchID?: string; waitingFor?: string;
    drafted?: AIDeck; aiSeats?: AISeat[]; rules?: HouseRule[]; terms?: TableTerms; listPublic?: boolean }) => {
    const playing = options.drafted ?? deck;
    const bracket = options.drafted ? options.drafted.bracket : deckBracket;
    if (!playing || bracket === undefined) return undefined;
    let resolved;
    try {
      resolved = options.drafted ? { ...(data.resolver.resolve(playing.deckList) as Record<string, J>), format: "draft" } : data.resolver.resolve(playing.deckList);
    } catch (failure) { setNotice(failure instanceof Error ? failure.message : String(failure)); return undefined; }
    const preview = import.meta.env.DEV && new URLSearchParams(location.search).has("preview");
    const table = options.host ? new HostTable(identity, engine) : preview ? new GuestTable(identity, () => new PreviewRelay(identity) as never) : new GuestTable(identity);
    const game: OnlineGame = { table, key: ++onlineKey.current, hosting: options.host !== undefined, mode: options.mode, deck: playing, deckBracket: bracket, drafted: options.drafted !== undefined,
      rankedMatchID: options.rankedMatchID, waitingFor: options.waitingFor, passBefore: pass.points, rules: options.rules, terms: options.terms, listPublic: options.listPublic };
    setPlayPanel(false); setCustom(false); setPanel(undefined); setSocial(undefined); setDrafting(false);
    setOnline(game);
    if (table instanceof HostTable) {
      // Only a custom table is offered to friends; challenge and ranked tables are for one invited player.
      table.onOpenSeats = (code, openSeats) => account.setHosting(code ? { code, openSeats } : undefined);
      try { await table.host(playerName(), resolved, options.host!.seats, { kind: options.host!.kind, aiSeats: options.aiSeats }); } catch { /* the room shows the relay's answer */ }
    } else table.join(options.code ?? "", playerName(), resolved);
    return game;
  };

  const leaveOnline = (game: OnlineGame, message?: string) => {
    game.table.leave();
    account.setHosting(undefined);
    setOnline((current) => (current?.key === game.key ? undefined : current));
    if (message) setNotice(message);
  };

  /** A challenge or ranked table that never starts closes after 75 s; ranked then plays the AI (watchPersonTable). */
  const watchPersonTable = (game: OnlineGame, message: string, fallback?: () => void) => {
    window.setTimeout(() => {
      if (onlineNow.current?.key !== game.key || game.table.session || ["playing", "starting"].includes(game.table.state.stage)) return;
      leaveOnline(game, message);
      fallback?.();
    }, 75_000);
  };

  /** The host opens a two-seat table and shares its code; the guest joins it (startRankedHuman). */
  const startRankedHuman = async (matchID: string, host: boolean, code: string | undefined, opponent: string | undefined) => {
    const game = host ? await openOnline({ host: { seats: 2, kind: "ranked" }, mode: "ranked", rankedMatchID: matchID })
      : code ? await openOnline({ code, mode: "ranked", rankedMatchID: matchID }) : undefined;
    if (!game) { rankedQueue.finish(); startRankedAI(); return; }
    const tableCode = game.table.state.tableCode;
    if (host && tableCode) await rankedQueue.shareTable(matchID, tableCode);
    watchPersonTable(game, `${opponent ?? "Your opponent"} didn't connect. An AI took the seat.`, () => { rankedQueue.finish(); startRankedAI(); });
  };

  /** Challenges a friend: a two-seat table, its code sent, then the answer (challengeFriend). */
  const challengeFriend = async (friend: string, mode: "quick" | "ranked") => {
    if (!deck || deckBracket === undefined) return;
    record.refreshSeason();
    if (mode === "ranked" && deckBracket > RankTier.maxDeckBracket(RankState.deckLimitTier(rank))) {
      setNotice(`${CommanderBracket.title(deckBracket)} is above ${RankTier.name(RankState.deckLimitTier(rank))}'s limit. Choose another deck.`);
      return;
    }
    const game = await openOnline({ host: { seats: 2, kind: "challenge" }, mode, waitingFor: friend });
    if (!game) return;
    const code = game.table.state.tableCode;
    if (!code) return;
    const answer = await challenges.challenge(friend, mode, relayProtocol, RankPosition.step(rank.position), code);
    switch (answer.kind) {
      case "accepted":
        setOnline((current) => (current?.key === game.key ? { ...current, waitingFor: undefined, rankedMatchID: answer.challenge.matchId } : current));
        game.rankedMatchID = answer.challenge.matchId;
        watchPersonTable(game, `${friend} didn't connect. Try the challenge again.`);
        break;
      case "declined": leaveOnline(game, `${friend} declined your challenge.`); break;
      case "expired": leaveOnline(game, `${friend} didn't answer your challenge.`); break;
      case "cancelled": leaveOnline(game); break;
      case "failed": leaveOnline(game, FriendChallengeRules.message(answer.code)); break;
    }
  };

  /** Accepts a friend's challenge and joins their table (acceptChallenge). */
  const acceptChallenge = async (challenge: FriendChallenge) => {
    record.refreshSeason();
    const step = RankPosition.step(rank.position);
    const ranked = FriendChallengeRules.isRanked(challenge);
    if (ranked && !FriendChallengeRules.mayRank(step, challenge.challengerStep)) {
      setNotice(FriendChallengeRules.message("rank_mismatch"));
      void challenges.decline(challenge);
      return;
    }
    try {
      const accepted = await challenges.accept(challenge, relayProtocol, step);
      if (!accepted.tableCode) throw new Error("challenge_closed");
      const game = await openOnline({ code: accepted.tableCode, mode: ranked ? "ranked" : "quick", rankedMatchID: accepted.matchId });
      if (game) watchPersonTable(game, `${challenge.challenger ?? "Your friend"} didn't connect. Try the challenge again.`);
    } catch (failure) {
      setNotice(FriendChallengeRules.message(failure instanceof Error && failure.message === "challenge_closed" ? "challenge_closed" : SupabaseLite.code(failure)));
    }
  };

  // Challenges are watched while the menus show, for a player with a name and friends (watchesChallenges).
  const watching = player.state.phase === "ready" && player.state.username !== undefined && !game && !online
    && player.state.friends.some((friend) => friend.relation === "friend");
  useEffect(() => {
    if (!watching) return;
    return challenges.watch(() => (player.state.onlineFriendCount ?? 0) > 0);
  }, [watching]);

  // A table with people: the finished game goes in the record once, a ranked result goes to the server, and a table
  // that has closed (left, or the game over and left) returns to the menus.
  const recordedOnline = useRef<number | undefined>(undefined);
  useEffect(() => {
    if (!online) return;
    const { table } = online;
    let opened = table.state.stage !== "idle";
    // When the game itself began, for its length on the profile.
    let playingSince: number | undefined = table.state.stage === "playing" ? Date.now() : undefined;
    const watch = new GameWatch();
    const check = () => {
      const stage = table.state.stage;
      if (stage !== "idle") opened = true;
      if (stage === "playing" && playingSince === undefined) playingSince = Date.now();
      if (opened && (stage === "idle" || stage === "closed")) {
        account.setHosting(undefined);
        if (online.rankedMatchID) rankedQueue.finish();
        setOnline((current) => (current?.key === online.key ? undefined : current));
        return;
      }
      const snapshot = table.session?.state.snapshot;
      if (snapshot) { watch.see(snapshot); if (table.conceded) watch.conceded = true; }
      if (!snapshot || snapshot.gameStatus !== "completed" || recordedOnline.current === online.key) return;
      recordedOnline.current = online.key;
      const viewer = snapshot.viewerPlayerId;
      const winners = snapshot.winnerPlayerIds ?? [];
      const outcome = winners.length === 0 ? "draw" : viewer && winners.includes(viewer) ? "win" : "loss";
      record.record({
        mode: online.mode, outcome, opponents: table.state.tableSeats.filter((seat) => !seat.isLocal).map((seat) => ({ name: seat.name, commander: seat.commanders[0], isAI: false })),
        deckID: online.deck.id, deckName: online.deck.name, commander: online.deck.commander, colors: [...online.deck.colors], deckBracket: online.deckBracket, turns: snapshot.turn,
        ...(playingSince !== undefined ? { durationSeconds: (Date.now() - playingSince) / 1000 } : {}), ...factsOf(watch, snapshot, outcome, {}, online.deck),
      });
      void (async () => {
        if (online.rankedMatchID) await rankedQueue.report(online.rankedMatchID, outcome);
        await server.afterGame();
        setRecordVersion((v) => v + 1);
      })();
      setRecordVersion((v) => v + 1);
    };
    check();
    return table.subscribe(check);
  }, [online, record]);
  useEffect(() => {
    if (!online) return;
    const visibility = () => online.table.setForeground(document.visibilityState === "visible");
    const leaving = () => online.table.leave();
    document.addEventListener("visibilitychange", visibility);
    window.addEventListener("pagehide", leaving);
    return () => { document.removeEventListener("visibilitychange", visibility); window.removeEventListener("pagehide", leaving); };
  }, [online]);

  const startCustom = () => {
    const opponents = seats.map((id) => pool.deck(id)).filter((d): d is AIDeck => d !== undefined);
    if (opponents.length > 0) begin("casual", opponents, aiSkill, undefined, tablePick);
  };

  // The finished game goes in the record once, as the phones record theirs.
  const recorded = useRef<number | undefined>(undefined);
  const sample = useRef<ReturnType<typeof startPerformanceSample> | undefined>(undefined);
  useEffect(() => {
    if (!game) return;
    sample.current?.cancel();
    sample.current = startPerformanceSample(game.mode, game.skill);
    const startedAt = Date.now();
    const watch = new GameWatch();
    const check = () => {
      const snapshot = game.table.session?.state.snapshot;
      if (snapshot) { watch.see(snapshot); if (game.table.conceded) watch.conceded = true; }
      if (!snapshot || snapshot.gameStatus !== "completed" || recorded.current === game.key) return;
      recorded.current = game.key;
      const viewer = snapshot.viewerPlayerId;
      const winners = snapshot.winnerPlayerIds ?? [];
      const outcome = winners.length === 0 ? "draw" : viewer && winners.includes(viewer) ? "win" : "loss";
      const change = record.record({
        mode: game.mode, outcome, opponents: game.opponents.map((o) => ({ name: o.name, commander: o.commander, isAI: true })),
        opponentBracket: game.opponents[0]?.bracket, aiSkill: game.skill, deckID: game.deck.id, deckName: game.deck.name, commander: game.deck.commander,
        colors: [...game.deck.colors], deckBracket: game.deckBracket, turns: snapshot.turn, aiDeckID: game.opponents[0]?.id,
        ...(game.ticket ? { rankedTicket: game.ticket.id } : {}), durationSeconds: (Date.now() - startedAt) / 1000,
        ...factsOf(watch, snapshot, outcome, {
          ...(game.level ? { level: game.level } : {}), ...(game.aiMistakes !== undefined ? { aiMistakes: game.aiMistakes } : {}),
          ...(game.opponents.length === 1 && pool.deck(game.opponents[0].id)
            ? { aiDeck: game.opponents[0].id, ...(pool.revision !== undefined ? { deckFile: pool.revision } : {}), ...(game.opponents[0].power !== undefined ? { aiPower: game.opponents[0].power } : {}) } : {}),
        }, game.deck),
      });
      if (change) setRankChange({ key: game.key, change });
      const recordedID = game.ticket ? record.matches[0]?.id : undefined;
      sample.current?.finish(snapshot.turn);
      // A ranked ticket's result waits with the game's record until the server settles it; then everything goes up.
      void (async () => {
        if (game.ticket) record.addPendingRanked({ ticket: game.ticket.id, outcome, date: Date.now(), seeded: game.ticket.seeded }, await game.table.gameRecord());
        await server.afterGame();
        // The server's word replaces the browser's guess on the result screen still showing this game.
        const settled = recordedID !== undefined ? record.matches.find((m) => m.id === recordedID) : undefined;
        if (settled?.rankChange) {
          const settledChange = settled.rankChange, note = rankNote(settled);
          setRankChange((current) => (current?.key === game.key ? { key: game.key, change: settledChange, ...(note ? { note } : {}) } : current));
        }
        setRecordVersion((v) => v + 1);
      })();
      setRecordVersion((v) => v + 1);
    };
    const unsubscribe = game.table.subscribe(check);
    return () => { unsubscribe(); };
  }, [game, record]);

  // MARK: Pages

  const openPlay = (playMode?: ArenaPlayMode) => {
    if (playMode) { setMode(playMode); setTab("find"); }
    setCustom(false); setPlayPanel(true);
  };
  const selectTab = (next: MenuTab) => {
    if (next === "learn") { setPanel("learn"); return; }
    setMenuTab(next); setPlayPanel(false); setCustom(false); setLeaderboard(false); setCollection(false);
  };
  const joinTable = (code: string, rules?: HouseRule[], terms?: TableTerms) => { void openOnline({ code, mode: "casual", rules, terms }); };

  // Commander Draft needs the engine's "draft" deck format, which the dac400b engine doesn't have.
  // `?draft` shows it in development, to try the draft screens before such an engine is staged.
  const draftReady = (engineReady && engineState.manifest !== undefined && !engineState.manifest.upstream.startsWith("dac400b"))
    || (import.meta.env.DEV && new URLSearchParams(window.location.search).has("draft"));
  const event = homeEvent(Date.now(), appConfig.current.event, appConfig.isOn("doubleWeekends", true));
  // `?tables` fills the table browser with sample tables in development, to see it without a server.
  const lobby = player.state.lobby ?? (import.meta.env.DEV && new URLSearchParams(window.location.search).has("tables") ? SAMPLE_LOBBY : undefined);
  const homeContent: HomeContent = {
    features: [
      // New pages lead until closed (Caleb, 2026-12-03: "New · Commander Draft"), then the event with its countdown.
      ...(draftReady && !homeDismissed.includes("draft")
        ? [{ id: "draft", kicker: "New", title: "Commander Draft", art: { asset: "", focus: { x: 0.5, y: 0.3 }, url: cardImageURL("Kenrith, the Returned King", "art_crop") },
          action: () => openPlay("draft"), dismiss: () => dismissHome("draft") }]
        : []),
      ...(event ? [{ id: event.id, kicker: event.kicker, title: event.title, countdown: event.countdown,
        art: { asset: "home-art-yshtola", focus: { x: 0.5, y: 0.3 } },
        action: () => (event.play === "draft" && draftReady ? openPlay("draft") : event.play === "ranked" ? openPlay("ranked") : event.play === "custom" ? openPlay("custom") : openPlay("quick")) }] : []),
      // Live pages first (2026-12-02): the pass's next reward, a weekend's double progress, the newest official precons.
      ...(() => {
        const next = nextReward(pass.points);
        return [{ id: "pass", kicker: "Season pass", title: next ? `${next.left} XP to ${next.title}` : "Every reward is yours",
          art: { asset: "home-art-miirym", focus: { x: 0.55, y: 0.35 } }, action: () => { selectTab("ranked"); } }];
      })(),
      ...(data.official && data.official.length > 0
        ? [{ id: "precons", kicker: "New decks", title: `${data.official.length} official precons to play`,
          art: { asset: "", focus: { x: 0.5, y: 0.3 }, url: cardImageURL([...data.official].sort((a, b) => b.subtitle.slice(-4).localeCompare(a.subtitle.slice(-4)))[0].commander, "art_crop") }, action: () => selectTab("decks") }]
        : []),
      { id: "ranked", kicker: "Ranked season", title: `Ranked · ${RankLadder.seasonName(rank.season)}`, art: { asset: "home-art-ur-dragon", focus: { x: 0.62, y: 0.3 } }, action: () => selectTab("ranked") },
      { id: "board", kicker: "New", title: "The Arena board", art: { asset: "home-art-edgar-markov", focus: { x: 0.55, y: 0.22 } }, action: () => setPanel("updates") },
      { id: "support", kicker: "Support", title: "Enjoying MagicMobile?", art: { asset: "home-art-atraxa", focus: { x: 0.5, y: 0.2 } },
        action: () => window.open("https://magicmobile-downloads.vercel.app/support/", "_blank", "noopener") },
    ],
    tiles: [
      { id: "quick", title: "Quick Match", art: { asset: "home-art-krenko", focus: { x: 0.5, y: 0.38 } }, action: () => openPlay("quick") },
      { id: "ranked", title: "Ranked", art: { asset: "home-art-miirym", focus: { x: 0.55, y: 0.4 } }, action: () => openPlay("ranked") },
      { id: "learn", title: "How to Play", art: { asset: "home-art-giada", focus: { x: 0.6, y: 0.3 } }, action: () => setPanel("learn") },
    ],
    deck: deck ? box(selectedDeckID, deck) : undefined,
    rank: { tier: shownRank.tier, title: RankState.shownTitle(rank), pips: shownRank.pips, pipsPerDivision: RankPosition.pipsPerDivision, mythic: shownRank.tier === "mythic", placing: RankState.isPlacing(rank) },
    wins: rank.wins, losses: rank.losses,
    play: () => openPlay(), openDeck: () => openPlay(), openRank: () => selectTab("ranked"),
    friends: () => setPanel("friends"), friendsOnline: player.state.onlineFriendCount, online: lobby?.online,
    tables: () => { setTab("tables"); openPlay(); }, unread: player.state.incomingCount + player.state.unreadMessages > 0,
  };

  const quickResolvedBracket = quickBracket === 0 ? deckBracket ?? 2 : quickBracket;
  const recent: RecentGame[] = useMemo(() => {
    const seen = new Set<string>();
    return [...record.matches].sort((a, b) => b.date - a.date).flatMap((match) => {
      const key = `${match.mode}|${match.deckID}`;
      const id = deckFor(match.deckID) ? match.deckID : sections.flatMap((s) => s.decks).find((d) => d.id.endsWith(`:${match.deckID}`))?.id;
      if (!id || seen.has(key)) return [];
      seen.add(key);
      return [{ id: match.id, mode: match.mode, deckID: id, deckName: match.deckName, commander: match.commander, colors: match.colors,
        detail: `vs ${match.opponents[0]?.name ?? "the table"}`, won: match.outcome === "draw" ? undefined : match.outcome === "win" }];
    }).slice(0, 6);
  }, [record, recordVersion, deckFor, sections]);

  const playModel: PlayModel = {
    sections, selectedDeckID, selectDeck: setSelectedDeckID, deckBracket, mode: mode === "draft" && !draftReady ? "quick" : mode, setMode, tab, setTab,
    draftReady, draftSaved: hasAnyDraft(), openDraft: () => { setPlayPanel(false); setDrafting(true); },
    quickBracket, setQuickBracket, quickDeckID, setQuickDeckID, quickPool: pool.pool(quickResolvedBracket), quickResolvedBracket,
    quickSkill, setQuickSkill, quickLevel, setQuickLevel, tablePick, setTablePick, ownedTables, startingPlayer: starting, setStartingPlayer: setStarting, rank, playerMode, setPlayerMode,
    friendWays: player.state.username ? ["challenge", "host", "join"] : ["host", "join"], mayStart, status: error ?? engineStatus, recent,
    close: () => setPlayPanel(false), explainBracket: () => setPanel("bracket"),
    startQuick, findRanked, openCustom: () => { setPlayPanel(false); setCustom(true); },
    rankedHall: () => { setPlayPanel(false); setMenuTab("ranked"); setLeaderboard(false); }, leaderboard: () => { setPlayPanel(false); setMenuTab("ranked"); setLeaderboard(true); },
    friendWay: (way) => { if (way === "challenge") { setPlayPanel(false); setPanel("friends"); } else { setPlayerMode("online"); setPlayPanel(false); setCustom(true); } },
    search: rankedQueue.phase, cancelSearch: () => rankedQueue.cancel(), playAINow: () => rankedQueue.skipToAI(),
    chooseRecent: (g) => { setSelectedDeckID(g.deckID); setMode(g.mode === "quick" ? "quick" : g.mode === "ranked" ? "ranked" : "custom"); },
    lobby, refreshLobby: () => { void account.refreshLobby(); },
    joinPublic: (t) => {
      if (t.kind === "draft") { setDraftJoin(t.code); setPlayPanel(false); setDrafting(true); return; }
      joinTable(t.code, t.rules, { tags: t.tags, brackets: t.brackets });
    },
    hostTable: ({ seats, listed, rules, tags, brackets }) => { void openOnline({ host: { seats, kind: "custom" }, mode: "casual", rules, terms: { tags, brackets }, listPublic: listed }); },
    tableDeck: { bracket: deckBracket, isPrecon: /^(precon|official):/.test(selectedDeckID) },
  };

  // The Decks page: your decks and the precons (DeckStudioRootView.records), with their ⋯ actions and price estimate.
  const [prices, setPrices] = useState<CardPrices>();
  useEffect(() => { loadPrices().then(setPrices, () => undefined); }, []);
  const priceOf = (entries: readonly { name: string; quantity: number }[]) => (prices ? prices.deck(entries).cents : undefined);
  const shelfDecks: ShelfDeck[] = [
    ...library.decks.map((record) => {
      const deck = localDeck(record);
      return { box: box(DeckLibraryRecord.selectionID(record), deck), local: true, updatedAt: record.updatedAt, cardCount: DeckLibraryRecord.cardCount(record), bracket: deck.subtitle,
        priceCents: priceOf(deck.deckList.entries) };
    }),
    ...pool.all.filter((d) => !d.id.startsWith("ai-")).map((deck) => ({
      box: box(`precon:${deck.id}`, deck), local: false, cardCount: deck.deckList.entries.reduce((n, e) => n + e.quantity, 0), bracket: CommanderBracket.name(deck.bracket),
      priceCents: priceOf(deck.deckList.entries),
    })),
    // The official precons on the shelf too (2026-12-02), newest year first, so they can be found, opened and copied.
    ...[...(data.official ?? [])].sort((a, b) => b.subtitle.slice(-4).localeCompare(a.subtitle.slice(-4))).map((deck) => ({
      box: box(officialDeckID(deck), deck), local: false, official: true, year: deck.subtitle.slice(-4),
      cardCount: deck.deckList.entries.reduce((n, e) => n + e.quantity, 0), bracket: CommanderBracket.name(deck.bracket),
      priceCents: priceOf(deck.deckList.entries),
    })),
  ];
  void libraryVersion;
  const [favoritesVersion, setFavoritesVersion] = useState(0);
  void favoritesVersion;
  const [libraryError, setLibraryError] = useState<string>();
  const guarded = (run: () => void) => { try { run(); setLibraryError(undefined); } catch (failure) { setLibraryError(failure instanceof Error ? failure.message : String(failure)); } libraryChanged(); };
  const decksModel = {
    decks: shelfDecks, pricesAsOf: prices?.asOf, selectedDeckID, fallbackName: pool.deck(firstPreconID.slice(7))?.name ?? "The first precon",
    favorites: new Set(shelfDecks.map((d) => d.box.id).filter((id) => library.isFavorite(id))), notice: libraryError ?? library.notice,
    select: setSelectedDeckID,
    play: (id: string) => { setSelectedDeckID(id); openPlay(); },
    edit: (id: string) => setStudio({ kind: "deck", id }),
    create: () => setStudio({ kind: "new" }),
    importDecks: () => setStudio({ kind: "import" }),
    duplicate: (id: string) => guarded(() => {
      const record = library.bySelection(id);
      const included = record ? undefined : deckFor(id);
      const source = record ?? (included && DeckLibraryRecord.fromDeckList(included.deckList, id));
      if (!source) return;
      const copy = library.duplicate(source, `${source.name} — Copy`);
      if (!record) library.rememberColors(copy.id, [...(deckFor(id)?.colors ?? "")]);
      setStudio({ kind: "deck", id: DeckLibraryRecord.selectionID(copy) });
    }),
    remove: (id: string) => guarded(() => {
      const record = library.bySelection(id);
      if (!record) return;
      library.delete(record.id, record.revision);
      if (id === selectedDeckID) setSelectedDeckID(firstPreconID);
    }),
    toggleFavorite: (id: string) => { library.setFavorite(id, !library.isFavorite(id)); setFavoritesVersion((v) => v + 1); },
    pass, ownedTables,
  };

  const aiGroups: AIDeckGroup[] = [
    { title: "Precons", decks: pool.all.filter((d) => !d.id.startsWith("ai-")).map((d) => ({ id: d.id, name: d.name, commander: d.commander, colors: [...d.colors], bracket: d.bracket })) },
    ...CommanderBracket.all.map((bracket) => ({ title: CommanderBracket.name(bracket), decks: pool.bracketDecks.filter((d) => d.bracket === bracket)
      .map((d) => ({ id: d.id, name: d.name, commander: d.commander, colors: [...d.colors], bracket: d.bracket })) })).filter((g) => g.decks.length > 0),
  ];

  if (lessonGame) return <GameScreen key={lessonGame.key} table={lessonGame.table} />;
  if (game) {
    const versus = { you: { id: "you", name: player.state.username ?? (name.trim() || "You"), commander: game.deck.commander || undefined, tier: shownRank.tier },
      opponents: game.opponents.map((deck, index) => ({ id: `ai-${index}`, name: game.aiNames?.[index] ?? deck.name, commander: deck.commander || undefined })) };
    return <GameScreen key={game.key} table={game.table} versus={versus} voiceToken={voiceToken} rankChange={rankChange?.key === game.key ? rankChange.change : undefined}
      rankNote={rankChange?.key === game.key ? rankChange.note : undefined} pickedTable={game.pickedTable} sleeveSeason={game.sleeveSeason}
      pass={{ points: game.passBefore, doubleWeekends: appConfig.isOn("doubleWeekends", true) }} />;
  }
  if (online) return <OnlineScreen key={online.key} game={online} name={playerName()} tier={shownRank.tier} resolver={data.resolver} leave={() => leaveOnline(online)} cancelWait={() => challenges.cancelOutgoing()}
    pass={{ points: online.passBefore, doubleWeekends: appConfig.isOn("doubleWeekends", true) }} list={(listing) => account.setListing(listing)} />;

  const lit = panel === "settings" ? "settings" : panel === "updates" ? "updates" : panel === "friends" ? "messages" : undefined;
  const covered = panel !== undefined;
  const page = custom ? "custom" : menuTab;
  return (
    <div className="mroot" style={{ zoom }}>
      <MetalDefs />
      <NameGate playFirst={startQuick} mayPlay={mayStart} deckName={linkedDeck ? deck?.name : undefined}
        loading={engineReady || engineState.stage === "failed" || mismatch ? undefined : engineState.total > 0 ? Math.min(1, engineState.loaded / engineState.total) : 0} />
      {passCeremony && !newAward && <PassCeremony reward={passCeremony} season={pass.season} commander={deck?.commander}
        onClose={() => setPassCeremony(undefined)} openCollection={() => { selectTab("ranked"); setCollection(true); }} />}
      {newAward && <AwardCeremony key={newAward.id} award={newAward} isNew onClose={() => player.markAwardSeen(newAward)} />}
      <RoomBackdrop dim={studio ? 0.88 : playPanel ? 0 : page === "home" ? (covered ? 0.55 : 0) : page === "decks" ? 0.72 : 0.55} still={covered || playPanel} />
      <div className="mpage" style={{ opacity: playPanel || studio || drafting ? 0 : 1 }}>
        {page === "custom" && (
          <CustomTable model={{
            deck: deck ? box(selectedDeckID, deck) : undefined, bracket: deckBracket, name: player.state.username ?? name, setName,
            validName: validPlayerName(player.state.username ?? (name || "Player")), nameLocked: player.state.username !== undefined,
            playerMode, setPlayerMode, seats, setSeats, aiGroups, aiSkill, setAISkill, starting, setStarting, tablePick, setTablePick, joinCode, setJoinCode,
            status: error ?? engineStatus, mayStart, start: startCustom,
            join: () => joinTable(joinCode),
            hostSeats: hostSeats as 2 | 3 | 4, setHostSeats, host: () => { void openOnline({ host: { seats: hostSeats as 2 | 3 | 4, kind: "custom" }, mode: "casual" }); },
            changeDeck: () => openPlay("custom"), back: () => openPlay("custom"), explainBracket: () => setPanel("bracket"),
          }} />
        )}
        {page === "home" && <Home content={homeContent} still={covered} />}
        {page === "decks" && <DecksPage model={decksModel} />}
        {collection && (page === "ranked" || page === "profile") && <CollectionPage pass={pass} commander={deck?.commander} tablePick={tablePick}
          setTablePick={setTablePick} onBack={() => setCollection(false)} />}
        {page === "ranked" && !leaderboard && !collection && <RankedPage rank={rank} record={record} pass={pass} doubleWeekends={appConfig.isOn("doubleWeekends", true)} play={() => openPlay("ranked")}
          leaderboard={() => setLeaderboard(true)} profile={() => selectTab("profile")} commander={deck?.commander} openCollection={() => setCollection(true)} />}
        {page === "ranked" && leaderboard && <Leaderboard account={player} onBack={() => setLeaderboard(false)}
          openProfile={(username) => setSocial({ kind: "profile", username })} />}
        {page === "profile" && !collection && <ProfilePage openCollection={() => setCollection(true)} awards={player.state.awards} trophies={player.state.trophies} record={record} remote={remoteGames} playerName={player.state.username ?? (name.trim() || "Player")}
          deckCommanders={pool.all.map((d) => d.commander)} playingCommander={deck?.commander} onChange={() => { setRecordVersion((v) => v + 1); server.publish(); }}
          account={<><AccountSignInCard /><PrivacyCard /></>} />}
      </div>
      {playPanel && <PlayPanel model={playModel} />}
      {drafting && (
        <DraftHub curated={curatedLists} youName={playerName()} close={() => { setDrafting(false); setDraftJoin(undefined); }}
          joinCode={draftJoin} list={(listing) => account.setListing(listing)} resumeClassic={hasSavedDraft() && !readPackDraft()}
          play={(mine, opponents) => begin("casual", opponents, 6, undefined, ownedTable(tablePick), mine)}
          online={{
            host: async (mine, ai, people) => {
              const aiSeats = ai.map((d) => ({ deck: { ...(data.resolver.resolve(d.deckList) as Record<string, J>), format: "draft" } as J, skill: 6, name: d.name }));
              const game = await openOnline({ host: { seats: people as 2 | 3 | 4, kind: "challenge" }, mode: "casual", drafted: mine, aiSeats });
              return game?.table instanceof HostTable ? game.table.state.tableCode : undefined;
            },
            join: (code, mine) => { void openOnline({ code, mode: "casual", drafted: mine }); },
            solo: (mine, ai) => { setDrafting(false); begin("casual", ai, 6, undefined, ownedTable(tablePick), mine); },
          }} />
      )}
      {studio && (
        <DeckStudioScreen route={studio} library={library} deckFor={deckFor} resolver={data.resolver} bracketRules={bracketRules} curated={curatedLists}
          close={() => { setStudio(undefined); libraryChanged(); }} changed={libraryChanged}
          open={(next) => setStudio(next)}
          play={(id) => { setStudio(undefined); libraryChanged(); setSelectedDeckID(id); openPlay(); }} />
      )}
      <TopBar selected={covered && lit ? undefined : panel === "learn" ? "learn" : custom ? undefined : menuTab} select={selectTab} lit={lit}
        rank={{ tier: shownRank.tier, title: RankState.shownTitle(rank), placing: RankState.isPlacing(rank) }} openRank={() => selectTab("ranked")}
        updates={() => setPanel("updates")} settings={() => { setSettingsPage(undefined); setPanel("settings"); }}
        messages={() => setPanel("friends")} unread={player.state.incomingCount + player.state.unreadMessages > 0} />
      {challenges.incoming[0] && !challenges.isWaiting && (
        <ChallengeBanner challenge={challenges.incoming[0]} accept={() => { void acceptChallenge(challenges.incoming[0]); }} decline={() => { void challenges.decline(challenges.incoming[0]); }} />
      )}
      {notice && <button type="button" className="mtoast glass" role="status" onClick={() => setNotice(undefined)}>{notice}</button>}
      {/* The server's notice on the main menu (appConfig): it stays until closed, then never comes back. */}
      {!notice && appNotice && !game && !online && (
        <div className="mtoast glass mappnotice" role="status" data-id="menu.notice">
          <span>{appNotice.text}</span>
          <button type="button" aria-label="Dismiss notification" onClick={() => appConfig.dismiss(appNotice)}>✕</button>
        </div>
      )}
      <MenuPanel open={panel === "friends"} onClose={() => setPanel(undefined)} placement="leading" label="Friends">
        <FriendsPanel account={player} onClose={() => setPanel(undefined)} join={joinTable}
          challenge={(friend, mode) => { window.setTimeout(() => { void challengeFriend(friend, mode); }, 300); }} myRankStep={RankPosition.step(rank.position)}
          openProfile={(username) => setSocial({ kind: "profile", username })} openConversation={(username) => setSocial({ kind: "conversation", username })} />
      </MenuPanel>
      <MenuPanel open={social?.kind === "profile"} onClose={() => setSocial(undefined)} label="Player profile" maxWidth={760}>
        {social?.kind === "profile" && <PublicProfile account={player} username={social.username} onClose={() => setSocial(undefined)}
          message={(username) => setSocial({ kind: "conversation", username })}
          join={(code) => { setPanel(undefined); window.setTimeout(() => joinTable(code), 300); }} />}
      </MenuPanel>
      <MenuPanel open={social?.kind === "conversation"} onClose={() => setSocial(undefined)} label="Conversation" maxWidth={620}>
        {social?.kind === "conversation" && <Conversation account={player} username={social.username} onClose={() => setSocial(undefined)}
          openProfile={(username) => setSocial({ kind: "profile", username })} />}
      </MenuPanel>
      <MenuPanel open={panel === "settings"} onClose={() => setPanel(undefined)} label="Options" maxWidth={560} fits>
        <Options key={settingsPage ?? "root"} onClose={() => setPanel(undefined)} start={settingsPage} upstream={data.resolver.upstreamCommit}
          sendFeedback={(kind, message, contact) => player.sendFeedback(kind, message, contact)} />
      </MenuPanel>
      <MenuPanel open={panel === "updates"} onClose={() => setPanel(undefined)} placement="trailing" label="Updates">
        <UpdatesPanel onClose={() => setPanel(undefined)} onFeedback={() => { setSettingsPage("feedback"); setPanel("settings"); }} />
      </MenuPanel>
      <MenuPanel open={panel === "learn"} onClose={() => setPanel(undefined)} label="How to Play" maxWidth={680} fits>
        <LearnPanel onClose={() => setPanel(undefined)} lessons={lessons} playLesson={startLesson} />
      </MenuPanel>
      <MenuPanel open={panel === "bracket"} onClose={() => setPanel(undefined)} label="Bracket" maxWidth={820} fits>
        <PanelHeader title={deck?.name ?? "Bracket"} onClose={() => setPanel(undefined)} />
        {deckBracket !== undefined && (
          <BracketPage key={deck?.id} rules={bracketRules} report={bracketRules.evaluateDeck(deck!.deckList)} fixed={deckBracket} commanders={[deck!.commander]} close={() => setPanel(undefined)} />
        )}
      </MenuPanel>
    </div>
  );
}

/** A table with people: its room until the game starts, then the board (App's guest view, now for hosts too). */
function OnlineScreen({ game, name, tier, resolver, leave, cancelWait, pass, list }: {
  game: OnlineGame; name: string; tier: RankTier; resolver: DeckResolver; leave: () => void; cancelWait: () => void; pass: PassBefore;
  list: (listing: TableListing | undefined) => void;
}) {
  const table = game.table;
  useSyncExternalStore((listener) => table.subscribe(listener), () => table.version);
  const stage = table.state.stage;
  if (stage === "playing" || stage === "starting" || (stage === "failed" && table.session)) return <GameScreen table={table} versus={{ you: { id: "you", name, tier }, opponents: [] }} voiceToken={voiceToken} pass={pass} />;
  return <GuestRoom table={table} name={name} deck={game.deck.deckList} resolver={resolver} leave={leave} hosting={game.hosting}
    waitingFor={game.waitingFor} cancelWait={cancelWait} drafted={game.drafted} rules={game.rules} terms={game.terms} startPublic={game.listPublic}
    list={game.hosting && !game.drafted && !game.rankedMatchID && game.mode === "casual" ? list : undefined} bracket={game.deckBracket} commander={game.deck.commander || undefined} />;
}
