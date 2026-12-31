#!/usr/bin/env python3
"""Narrow, checked source transformations. Never translates or reimplements MTG rules."""
from __future__ import annotations
import argparse, hashlib, json, re, subprocess
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]

def java_mask(text: str) -> str:
    """Preserve positions, masking comments and string/char literals for brace matching."""
    chars=list(text);i=0
    while i<len(text):
        if text.startswith('//',i):
            end=text.find('\n',i);end=len(text) if end<0 else end
        elif text.startswith('/*',i):
            close=text.find('*/',i+2)
            if close<0: raise ValueError('Unclosed comment')
            end=close+2
        elif text[i] in ('"',"'"):
            quote=text[i];end=i+1
            while end<len(text):
                if text[end]=='\\':end+=2;continue
                if text[end]==quote:end+=1;break
                end+=1
            else:raise ValueError('Unclosed Java literal')
        else:i+=1;continue
        for j in range(i,min(end,len(chars))):
            if chars[j]!='\n':chars[j]=' '
        i=end
    return ''.join(chars)

def replace_body(text: str, signature: str, body: str) -> str:
    masked=java_mask(text)
    matches=list(re.finditer(re.escape(signature),masked))
    if len(matches)!=1:raise ValueError(f'Expected exactly one method: {signature}')
    start=masked.find('{',matches[0].end())
    if start<0:raise ValueError('Missing body')
    depth=1;end=start+1
    while end<len(masked) and depth:
        depth += (masked[end]=='{')-(masked[end]=='}');end+=1
    if depth:raise ValueError('Unbalanced braces')
    return text[:start+1]+'\n'+body+'\n    '+text[end-1:]

def patch_card(text: str) -> str:
    text=replace_body(text,'public static Card createCard(String name, CardSetInfo setInfo)',
        '        return MobileCardFactories.create(name, setInfo); // MOBILE_NATIVE_FACTORY')
    text=replace_body(text,'public static Card createCard(Class<?> clazz, CardSetInfo setInfo, List<String> errorList)',
        '        try {\n            return MobileCardFactories.create(clazz.getName(), setInfo);\n'
        '        } catch (RuntimeException e) {\n            if (errorList != null) errorList.add("Mobile card construction failed: " + clazz.getName());\n'
        '            throw e;\n        }')
    return text

def exact(text: str, old: str, new: str, what: str) -> str:
    if text.count(old)!=1:raise ValueError(what+' changed')
    return text.replace(old,new)

def patch_human(text: str) -> str:
    # Assignable, so a player read from a checkpoint gets a new response object
    # (Java deserialization leaves upstream's final transient field null).
    return exact(text,'private final transient PlayerResponse response;',
        'private void readObject(java.io.ObjectInputStream in) throws java.io.IOException, ClassNotFoundException {'
        ' in.defaultReadObject(); responseOpenedForAnswer = false; response = new PlayerResponse(); } // MOBILE_CHECKPOINT\n'
        '    protected transient PlayerResponse response; // MOBILE_RESPONSE_HOOK','HumanPlayer response field')

# Save/resume checkpoints (docs/PROTOCOL.md). Each change completes Java deserialization of
# existing state in a new process; none changes a rule, a choice or a live game.
def patch_exile(text: str) -> str:
    # A random static key differs per process, so a restored game could not find its main exile.
    return exact(text,'private static final UUID PERMANENT = UUID.randomUUID();',
        'private static final UUID PERMANENT = UUID.fromString("c276a832-6671-479c-af2d-841c8d22a391");'
        ' // MOBILE_CHECKPOINT: same main exile key in every process','Exile main zone key')

def patch_game(text: str) -> str:
    text=exact(text,'private transient final LinkedList<UUID> stackObjectsCheck = new LinkedList<>();',
        'private transient LinkedList<UUID> stackObjectsCheck = new LinkedList<>(); // MOBILE_CHECKPOINT: recreated by readObject',
        'GameImpl stack loop check')
    text=exact(text,'private transient final Deque<TriggeredAbility> triggeredManaAbilitiesQueue = new ArrayDeque<>();',
        'private transient Deque<TriggeredAbility> triggeredManaAbilitiesQueue = new ArrayDeque<>(); // MOBILE_CHECKPOINT: recreated by readObject;',
        'GameImpl triggered mana queue')
    return exact(text,'        playerQueryEventSource = new PlayerQueryEventSource();\n        gameStates = new GameStates();\n    }',
        '        playerQueryEventSource = new PlayerQueryEventSource();\n        gameStates = new GameStates();\n'
        '        // MOBILE_CHECKPOINT: the remaining transients a live (not replay) game uses.\n'
        '        gameStatesRollBack = new HashMap<>();\n        stackObjectsCheck = new LinkedList<>();\n        triggeredManaAbilitiesQueue = new ArrayDeque<>();\n    }',
        'GameImpl.readObject')

def patch_random(text: str) -> str:
    text=exact(text,'private static final Random random = new Random(); // thread safe with seed support',
        'private static volatile Random random = new Random(); // thread safe with seed support;'
        ' MOBILE_CHECKPOINT: replaced only by restoreRandom','RandomUtil generator')
    return exact(text,'    public static void setSeed(long newSeed) {',
        '    /** MOBILE_CHECKPOINT: continue exactly from a generator state saved with a game. */\n'
        '    public static void restoreRandom(Random state) {\n        random = java.util.Objects.requireNonNull(state);\n    }\n\n'
        '    public static void setSeed(long newSeed) {','RandomUtil.setSeed')

def patch_computer(text: str) -> str:
    # Upstream dropped the draft fields pickedCards and chosenColors (3094d37 rates picks from the deck instead).
    return exact(text,'private final transient Map<UUID, ManaCost> lastUnpaidMana = new LinkedHashMap<>();',
        'private transient Map<UUID, ManaCost> lastUnpaidMana = new LinkedHashMap<>(); // MOBILE_CHECKPOINT\n\n'
        '    private void readObject(java.io.ObjectInputStream in) throws java.io.IOException, ClassNotFoundException {\n'
        '        in.defaultReadObject(); // MOBILE_CHECKPOINT: upstream leaves this working collection null\n'
        '        lastUnpaidMana = new LinkedHashMap<>();\n    }',
        'ComputerPlayer lastUnpaidMana')

# AI search memory (docs/LIGHTER_ENGINE_PLAN.md, step 3). Neither changes a rule or a choice: a copy of
# an AI simulation hands out the same card states as a deep copy, and the library search searches the
# same targets in the same order with the same alpha-beta. Each keeps a static switch that restores
# upstream's way for the equivalence checks (RealSearchMemoryTests, tools/ai-calibration/SearchEquivalence).
# The Modes patch (every ability copy) computes the same fields with less work.
def patch_lazy_cards(text: str) -> str:
    """Copies of an AI simulation share the source's card objects; each game copies a card on first use."""
    text=exact(text,'    protected Map<UUID, Card> gameCards = new HashMap<>();\n',
        '    protected Map<UUID, Card> gameCards = new HashMap<>();\n'
        '    // MOBILE_LAZY_CARDS: a copy of an AI simulation starts with its source\'s card objects, and from then on\n'
        '    // each of the two games copies a shared card the first time it hands it out (getCard, getCards), so the\n'
        '    // cards a simulation never touches, most of both libraries, are never copied. Null when this game owns\n'
        '    // every card in gameCards (always for the live game: only simulations are copied this way).\n'
        '    private transient Set<UUID> ownedCards;\n'
        '    // MOBILE_LAZY_CARDS: an AI handling a trigger with options copies the game in the middle of rules\n'
        '    // processing, which then goes on; those copies take their own cards, as upstream.\n'
        '    private transient int mobileTriggering;\n'
        '    /** MOBILE_LAZY_CARDS: false only in equivalence checks (every copy deep-copies its cards, as upstream). */\n'
        '    public static volatile boolean mobileLazyCards = true;\n\n'
        '    /** MOBILE_LAZY_CARDS: true when this game holds its own copy of every card (a deep copy, or all handed out). */\n'
        '    public boolean mobileOwnsAllCards() {\n'
        '        return ownedCards == null;\n'
        '    }\n','GameImpl.gameCards')
    text=exact(text,'        this.gameCards = CardUtil.deepCopyObject(game.gameCards);\n',
        '        if (mobileLazyCards && game.simulation && game.mobileTriggering == 0) {\n'
        '            // MOBILE_LAZY_CARDS: the deep copy\'s map and iteration order, with the source\'s card objects for now\n'
        '            this.gameCards = new HashMap<>(game.gameCards.size());\n'
        '            for (Entry<UUID, Card> entry : game.gameCards.entrySet()) {\n'
        '                this.gameCards.put(entry.getKey(), entry.getValue());\n'
        '            }\n'
        '            this.ownedCards = new HashSet<>();\n'
        '            if (game.ownedCards == null) {\n'
        '                game.ownedCards = new HashSet<>(); // the source shares them from now on as well\n'
        '            } else {\n'
        '                game.ownedCards.clear();\n'
        '            }\n'
        '        } else {\n'
        '            this.gameCards = CardUtil.deepCopyObject(game.gameCards);\n'
        '        }\n','GameImpl copy of gameCards')
    text=exact(text,'        gameCards.put(card.getId(), card);\n',
        '        gameCards.put(card.getId(), card);\n'
        '        if (ownedCards != null) {\n            ownedCards.add(card.getId()); // MOBILE_LAZY_CARDS\n        }\n',
        'GameImpl.addCardToState')
    text=exact(text,'        return gameCards.values();\n',
        '        if (ownedCards != null) {\n'
        '            // MOBILE_LAZY_CARDS: the caller reads every card, so this game takes its own copy of each first\n'
        '            for (Entry<UUID, Card> entry : gameCards.entrySet()) {\n'
        '                if (ownedCards.add(entry.getKey())) {\n'
        '                    entry.setValue(entry.getValue().copy());\n'
        '                }\n'
        '            }\n'
        '            ownedCards = null;\n'
        '        }\n'
        '        return gameCards.values();\n','GameImpl.getCards')
    text=exact(text,'        Card card = gameCards.get(cardId);\n',
        '        Card card = gameCards.get(cardId);\n'
        '        if (card != null && ownedCards != null && ownedCards.add(cardId)) {\n'
        '            card = card.copy(); // MOBILE_LAZY_CARDS: the first use of a shared card in this game\n'
        '            gameCards.put(cardId, card);\n'
        '        }\n','GameImpl.getCard')
    if text.count('player.triggerAbility(')!=4:raise ValueError('GameImpl trigger calls changed')
    text=text.replace('player.triggerAbility(','mobileTriggerAbility(player, ')
    return exact(text,'    @Override\n    public Integer getGameIndex() {',
        '    /** MOBILE_LAZY_CARDS: copies made while a player handles a trigger take their own cards. */\n'
        '    private boolean mobileTriggerAbility(Player player, TriggeredAbility ability, Game game) {\n'
        '        mobileTriggering++;\n'
        '        try {\n            return player.triggerAbility(ability, game);\n'
        '        } finally {\n            mobileTriggering--;\n        }\n    }\n\n'
        '    @Override\n    public Integer getGameIndex() {','GameImpl.getGameIndex')

def patch_search(text: str) -> str:
    """ComputerPlayer6: a library search's targets one at a time; each node's best line stays reachable."""
    text=exact(text,'                if (!game.getStack().isEmpty()) {\n                    resolve(node, depth, game);\n',
        '                if (!game.getStack().isEmpty()) {\n'
        '                    // MOBILE_SEARCH_MEMORY: this AI\'s own library search tries its targets one at a time\n'
        '                    List<UUID> searchTargets = mobileSearchMemory ? librarySearchTargets(game) : null;\n'
        '                    if (searchTargets == null) {\n'
        '                        resolve(node, depth, game);\n'
        '                    } else if (!searchTargets.isEmpty()) {\n'
        '                        val = searchTargetsOneAtATime(node, depth - 1, alpha, beta, game, searchTargets);\n'
        '                        node.setScore(val);\n'
        '                        return val;\n'
        '                    } // no target: as resolve(), the search stays on the stack and the node simulates priority\n',
        'ComputerPlayer6.addActions resolve')
    text=exact(text,'    protected void resolve(SimulationNode2 node, int depth, Game game) {',
        '    /** MOBILE_SEARCH_MEMORY: false only in equivalence checks (upstream\'s eager library search). */\n'
        '    public static volatile boolean mobileSearchMemory = true;\n\n'
        '    /**\n'
        '     * MOBILE_SEARCH_MEMORY: the targets resolve() would make one child copy each for, in its order (this AI\'s\n'
        '     * library search on top of the stack, targets not yet chosen); null when resolve() would resolve it.\n'
        '     */\n'
        '    private List<UUID> librarySearchTargets(Game game) {\n'
        '        StackObject stackObject = game.getStack().getFirstOrNull();\n'
        '        if (!(stackObject instanceof StackAbility)) {\n            return null;\n        }\n'
        '        SearchEffect effect = getSearchEffect((StackAbility) stackObject);\n'
        '        if (effect == null || !stackObject.getControllerId().equals(playerId)) {\n            return null;\n        }\n'
        '        Target target = effect.getTarget();\n'
        '        if (target.isChoiceCompleted(getId(), (StackAbility) stackObject, game, null)) {\n            return null;\n        }\n'
        '        return new ArrayList<>(target.possibleTargets(stackObject.getControllerId(), stackObject.getStackAbility(), game));\n'
        '    }\n\n'
        '    /**\n'
        '     * MOBILE_SEARCH_MEMORY: resolve()\'s children with minimaxAB() over them, but each target\'s copy is made just\n'
        '     * before it is searched and dropped unless it is the best so far, so one branch is alive at a time instead\n'
        '     * of one per eligible card. Same order, node count, alpha-beta and result as upstream, except that an\n'
        '     * interrupted search (out of time or at its copy cap) makes no more copies.\n'
        '     */\n'
        '    private int searchTargetsOneAtATime(SimulationNode2 node, int depth, int alpha, int beta, Game game, List<UUID> targetIds) {\n'
        '        StackObject stackObject = game.getStack().getFirstOrNull();\n'
        '        UUID currentPlayerId = game.getPlayerList().get();\n'
        '        SimulationNode2 bestChild = null;\n'
        '        SimulationNode2.nodeCount += targetIds.size(); // upstream creates every child before searching one\n'
        '        for (UUID targetId : targetIds) {\n'
        '            if (alpha >= beta) {\n                break;\n            }\n'
        '            if (SimulationNode2.nodeCount > MAX_SIMULATED_NODES_PER_ERROR) {\n'
        '                throw new IllegalStateException("AI ERROR: too much nodes (possible actions)");\n            }\n'
        '            if (SimulationNode2.nodeCount > maxNodes\n'
        '                    || (!COMPUTER_DISABLE_TIMEOUT_IN_GAME_SIMULATIONS && Thread.currentThread().isInterrupted())) {\n'
        '                break;\n            }\n'
        '            Game sim = game.createSimulationForAI();\n'
        '            StackAbility newAbility = (StackAbility) stackObject.copy();\n'
        '            SearchEffect newEffect = getSearchEffect(newAbility);\n'
        '            newEffect.getTarget().addTarget(targetId, newAbility, sim);\n'
        '            sim.getStack().push(sim, newAbility);\n'
        '            SimulationNode2 child = new SimulationNode2(node, sim, depth + 1, stackObject.getControllerId());\n'
        '            SimulationNode2.nodeCount--; // counted above\n'
        '            child.getTargets().add(targetId);\n'
        '            node.children.add(child);\n'
        '            Combat _combat = child.getCombat();\n'
        '            int val = addActions(child, depth - 1, alpha, beta);\n'
        '            boolean best;\n'
        '            if (!currentPlayerId.equals(playerId)) {\n'
        '                best = val < beta;\n                if (best) {\n                    beta = val;\n                }\n'
        '            } else {\n'
        '                best = val > alpha;\n                if (best) {\n                    alpha = val;\n                }\n'
        '            }\n'
        '            if (best) {\n'
        '                if (bestChild != null) {\n                    node.children.remove(bestChild);\n                }\n'
        '                bestChild = child;\n'
        '                if (node.getCombat() == null) {\n'
        '                    node.setCombat(_combat);\n                    bestChild.setCombat(_combat);\n'
        '                }\n'
        '            } else {\n'
        '                node.children.remove(child);\n'
        '            }\n'
        '            if (currentPlayerId.equals(playerId) ? val == GameStateEvaluator2.WIN_GAME_SCORE : val == GameStateEvaluator2.LOSE_GAME_SCORE) {\n'
        '                break;\n            }\n'
        '        }\n'
        '        node.children.clear();\n'
        '        if (bestChild != null) {\n            node.children.add(bestChild);\n        }\n'
        '        return currentPlayerId.equals(playerId) ? alpha : beta;\n'
        '    }\n\n'
        '    protected void resolve(SimulationNode2 node, int depth, Game game) {','ComputerPlayer6.resolve')
    # The best line so far (bestNode) stays in node.children at every depth, as upstream already keeps it at the
    # root, so the copy cap counts it; simulatePriority ends with exactly that child either way.
    keep=('\n                        } else if (mobileSearchMemory) {\n'
          '                            node.children.clear(); // MOBILE_SEARCH_MEMORY\n'
          '                            node.children.add(bestNode);\n')
    text=exact(text,'                            node.children.clear();\n                            node.children.add(bestNode);\n'
        '                            node.setScore(bestNode.getScore());\n                        }\n',
        '                            node.children.clear();\n                            node.children.add(bestNode);\n'
        '                            node.setScore(bestNode.getScore());'+keep+'                        }\n',
        'ComputerPlayer6.simulatePriority best line')
    return exact(text,'                        if (!newNode.getChildren().isEmpty()) {\n'
        '                            bestNode.setCombat(newNode.getChildren().get(0).getCombat());\n                        }\n                    }\n',
        '                        if (!newNode.getChildren().isEmpty()) {\n'
        '                            bestNode.setCombat(newNode.getChildren().get(0).getCombat());\n                        }\n'
        '                        if (mobileSearchMemory) {\n'
        '                            node.children.clear(); // MOBILE_SEARCH_MEMORY\n'
        '                            node.children.add(bestNode);\n                        }\n                    }\n',
        'ComputerPlayer6.simulatePriority opponent best line')

def patch_modes(text: str) -> str:
    """Modes' copy (in every ability copy): selected modes listed once, and a table sized for its modes."""
    text=exact(text,'    protected Modes(final Modes modes) {\n',
        '    protected Modes(final Modes modes) {\n'
        '        super(modes.size() * 4 / 3 + 1); // MOBILE_SEARCH_MEMORY: sized for its modes, not 16 (same insertion order)\n',
        'Modes copy constructor')
    return exact(text,'        this.selectedModes.addAll(modes.getSelectedModes()); // TODO: bugged - can lost multi selects here?\n'
        '        if (modes.getSelectedModes().isEmpty()) {\n',
        '        List<UUID> selected = modes.getSelectedModes(); // MOBILE_SEARCH_MEMORY: listed once, not twice\n'
        '        this.selectedModes.addAll(selected); // TODO: bugged - can lost multi selects here?\n'
        '        if (selected.isEmpty()) {\n','Modes copy of the selected modes')

# MOBILE_FAST_SEARCH: the AI's search does the same work in less time. It makes the same move for the same score from the same
# position (tools/ai-calibration/SearchSpeed.java, RealSearchMemoryTests), each search step costing about a third:
#  - isInUseableZone() and the effect lists ask for the source's zone first, so a card in a library or hand is neither found
#    nor copied to learn that its ability doesn't work from there; the lists keep that answer until a card changes zones;
#  - an action tried in a copy of the game saves no states to go back to; if a step of it fails, it starts again saving them;
#  - copies share what is only read (a permanent's card, mana options, the last list of effects) and make no throwaway
#    objects; ids on the search threads come from a fast generator;
#  - options that differ only in which of some identical objects they use are tried once (mobileDropRepeats).
# GameImpl.mobileFastSearch and mobileSkipRepeats switch the parts that could change a choice back to upstream's way.
ENGINE='Mage/src/main/java/mage/'

def fast_game(t):
    t=exact(t,"    /** MOBILE_LAZY_CARDS: true when this game holds its own copy",
"""    /** MOBILE_FAST_SEARCH: false only in equivalence checks (the AI's search does all of upstream's work). */
    public static boolean mobileFastSearch = true;
    /** MOBILE_FAST_SEARCH: the same, for skipping options that repeat another (SimulatedPlayer2.mobileDropRepeats). */
    public static boolean mobileSkipRepeats = true;

    /** MOBILE_FAST_SEARCH: a simulated action failed part-way and upstream would go back to a state nobody saved. */
    public static final class BookmarkNeeded extends Error {
        /** Which bookmark, counted from 1: the first in a fresh copy is the action's own. */
        public final int bookmark;

        BookmarkNeeded(int bookmark) {
            super(null, null, false, false);
            this.bookmark = bookmark;
        }
    }

    // MOBILE_FAST_SEARCH: bookmarks keep their place but no state (see mobileSkipBookmarks)
    private transient boolean mobileEmptyBookmarks;

    /**
     * MOBILE_FAST_SEARCH: an action tried in a copy of the game bookmarks the whole state before each of its steps (the
     * spell, every mana), only to go back when a step fails, which almost never happens. While this is on nothing is
     * saved, and going back throws BookmarkNeeded: the caller then tries the action again in a fresh copy, saving.
     */
    public void mobileSkipBookmarks(boolean skip) {
        mobileEmptyBookmarks = skip;
    }

    /**
     * MOBILE_FAST_SEARCH: getObject() for a caller that only looks and keeps nothing. A card this simulation still
     * shares isn't copied for it.
     */
    public MageObject mobileLookAt(UUID objectId) {
        if (mobileFastSearch && ownedCards != null && objectId != null && !ownedCards.contains(objectId)) {
            Card shared = gameCards.get(objectId);
            // what getObject() finds before a card
            if (shared != null && !state.getBattlefield().containsPermanent(objectId)
                    && !getPermanentsEntering().containsKey(objectId)
                    && state.getStack().isEmpty() && !mobileIsCommandObject(objectId)) {
                return shared;
            }
        }
        return getObject(objectId);
    }

    private transient boolean mobileListing;

    /** MOBILE_FAST_SEARCH: this copy is only for listing what a player can do: the playable calculation runs on it. */
    public void mobileSetListing(boolean listing) {
        mobileListing = listing;
        checkPlayableState = listing;
    }

    public boolean mobileIsListing() {
        return mobileListing;
    }

    /** MOBILE_FAST_SEARCH: getObject() would find the source, or there is none, and nobody has left the game. */
    public boolean mobileHasSource(UUID sourceId) {
        if (!mobileFastSearch || !(sourceId == null || gameCards.containsKey(sourceId) || state.getBattlefield().containsPermanent(sourceId))) {
            return false;
        }
        for (Player player : state.getPlayers().values()) {
            if (!player.isInGame()) {
                return false;
            }
        }
        return true;
    }

    private boolean mobileIsCommandObject(UUID objectId) {
        for (CommandObject commandObject : state.getCommand()) {
            if (commandObject.getId().equals(objectId)) {
                return true;
            }
        }
        return false;
    }

    /** MOBILE_LAZY_CARDS: true when this game holds its own copy""",'GameImpl switch')
    t=exact(t,"            bookmarkStates.save(state);\n","            if (mobileEmptyBookmarks) {\n                bookmarkStates.saveNothing(); // MOBILE_FAST_SEARCH\n            } else {\n                bookmarkStates.save(state);\n            }\n",'saveState')
    return exact(t,"                    GameState restore = bookmarkStates.get(bookmark - 1);\n","                    GameState restore = bookmarkStates.get(bookmark - 1);\n                    if (restore == null && mobileEmptyBookmarks) {\n                        throw new BookmarkNeeded(bookmark); // MOBILE_FAST_SEARCH\n                    }\n",'restoreState')
def fast_states(t):
    return exact(t,"    public int getSize() {\n","    /** MOBILE_FAST_SEARCH: a place in the list without a state (GameImpl.mobileSkipBookmarks). */\n    public void saveNothing() {\n        states.add(null);\n    }\n\n    public int getSize() {\n",'GameStates')
def fast_state(t):
    t=exact(t,"    private Map<UUID, Zone> zones = new HashMap<>();\n","    private Map<UUID, Zone> zones = new HashMap<>();\n    private transient int mobileZoneChanges; // MOBILE_FAST_SEARCH: grows whenever zones changes (ContinuousEffectsList.mobileInPlace)\n",'zones')
    t=exact(t,"        zones.clear();\n","        zones.clear();\n        mobileZoneChanges++;\n",'zones clear')
    t=exact(t,"        this.zones = state.zones;\n","        this.zones = state.zones;\n        this.mobileZoneChanges++;\n",'zones restore')
    t=exact(t,"""    public Zone getZone(UUID id) {
        if (id != null && zones.containsKey(id)) {
            return zones.get(id);
        }
        return null;
    }
""","""    public Zone getZone(UUID id) {
        return id == null ? null : zones.get(id);
    }

    public int getMobileZoneChanges() {
        return mobileZoneChanges;
    }
""",'getZone')
    t=exact(t,"    public void setZone(UUID id, Zone zone) {\n","    public void setZone(UUID id, Zone zone) {\n        mobileZoneChanges++;\n",'setZone')
    return exact(t,"        cardState.putIfAbsent(cardId, new CardState());\n        return cardState.get(cardId);\n",
"""        // MOBILE_FAST_SEARCH: made only when it's missing, not for every look
        CardState known = cardState.get(cardId);
        if (known == null) {
            known = new CardState();
            cardState.put(cardId, known);
        }
        return known;
""",'getCardState')
def fast_cardstate(t):
    t=exact(t,"    protected Map<String, String> info = new LinkedHashMap<>(); // additional info for card's rules\n","    protected Map<String, String> info; // additional info for card's rules; MOBILE_FAST_SEARCH: null while there is none\n",'info')
    t=exact(t,"        this.info.putAll(state.info);\n","        if (state.info != null && !state.info.isEmpty()) {\n            this.info = new LinkedHashMap<>(state.info);\n        }\n",'info copy')
    t=exact(t,"            info = new HashMap<>();\n","            info = new LinkedHashMap<>();\n",'addInfo')
    return exact(t,"        info.clear();\n","        info = null;\n",'clear')
def fast_card(t):
    t=exact(t,"        if (!this.getId().equals(this.getMainCard().getId())) {\n            CardState mainCardState = game.getState().getCardState(this.getMainCard().getId());\n","        if (!this.getId().equals(this.mobileMainCardId())) {\n            CardState mainCardState = game.getState().getCardState(this.mobileMainCardId());\n",'getAbilities main')
    t=exact(t,"    @Override\n    public boolean hasAbility(Ability ability, Game game) {\n","    /** MOBILE_FAST_SEARCH: getMainCard().getId() */\n    protected UUID mobileMainCardId() {\n        return getMainCard().getId();\n    }\n\n    @Override\n    public boolean hasAbility(Ability ability, Game game) {\n",'main id')
    t=exact(t,"        // getAbilities(game) searches all abilities from base and dynamic lists (other)\n",
"""        // MOBILE_FAST_SEARCH: looks through the lists getAbilities(game) joins without joining them
        if (GameImpl.mobileFastSearch && game != null
                && !(this instanceof SplitCard || this instanceof CardWithSpellOption)) {
            CardState cardState = game.getState().getCardState(this.getId());
            if ((!cardState.hasLostAllAbilities() && abilities.contains(ability)) || cardState.getAbilities().contains(ability)) {
                return true;
            }
            if (this.getId().equals(this.mobileMainCardId())) {
                return false;
            }
        }
        // getAbilities(game) searches all abilities from base and dynamic lists (other)
""",'hasAbility')
    return t
def fast_ability(t):
    t=exact(t,"    private List<Watcher> watchers = new ArrayList<>(); //","    private List<Watcher> watchers; //",'watchers')
    t=exact(t,"    private List<Hint> hints = new ArrayList<>();\n    protected List<CardIcon> icons = new ArrayList<>();\n","    private List<Hint> hints; // MOBILE_FAST_SEARCH: made by the constructors, so a copy makes each list once\n    protected List<CardIcon> icons;\n",'hints')
    t=exact(t,"        this.costs = new CostsImpl<>();\n        this.modes = new Modes();\n","        this.costs = new CostsImpl<>();\n        this.modes = new Modes();\n        this.watchers = new ArrayList<>();\n        this.hints = new ArrayList<>();\n        this.icons = new ArrayList<>();\n",'ctor')
    n=t.count('UUID.randomUUID()'); assert n==3,n
    t=t.replace('UUID.randomUUID()','RandomUtil.newId()')
    t=exact(t,"import mage.util.GameLog;\n","import mage.util.GameLog;\nimport mage.util.RandomUtil;\n",'import')
    t=exact(t,"import mage.game.Game;\n","import mage.game.Game;\nimport mage.game.GameImpl;\n",'import game')
    return exact(t,"""    @Override
    public boolean isInUseableZone(Game game, MageObject sourceObject, GameEvent event) {
""","""    /**
     * MOBILE_FAST_SEARCH: isInUseableZone() without an event (nothing to look back from) is false for the source's zone
     * alone, as for most abilities: those of the cards in both libraries and hands.
     */
    public final boolean mobileIsElsewhere(UUID sourceObjectId, Game game) {
        if (sourceObjectId == null || zone == Zone.COMMAND) {
            return false; // works without a source, or from the command zone
        }
        Zone sourceZone = game.getState().getZone(sourceObjectId);
        return ((sourceZone == Zone.OUTSIDE && zone != Zone.OUTSIDE) || !zone.match(sourceZone))
                && !(zone.match(Zone.BATTLEFIELD) && game.getPermanentEntering(sourceObjectId) != null);
    }

    @Override
    public boolean isInUseableZone(Game game, MageObject sourceObject, GameEvent event) {
        // MOBILE_FAST_SEARCH: asked first, it saves finding (and copying) the card
        if (GameImpl.mobileFastSearch && event == null && mobileIsElsewhere(getRealSourceObjectId(this, sourceObject), game)) {
            return false;
        }
""",'isInUseableZone')
def fast_rnd(t):
    return exact(t,"    public static Color nextColor() {\n","""    // MOBILE_FAST_SEARCH: the id generator of a thread in an AI search: its state (SplitMix64)
    private static final ThreadLocal<long[]> searchIds = new ThreadLocal<>();

    /**
     * MOBILE_FAST_SEARCH: until leaveSearch, the calling thread only plays games that are thrown away: their ids needn't be
     * unguessable, and their permanents share cards. False when it already does; leaveSearch takes the answer.
     */
    public static boolean enterSearch() {
        if (searchIds.get() != null) {
            return false;
        }
        searchIds.set(new long[]{UUID.randomUUID().getLeastSignificantBits()});
        return true;
    }

    public static void leaveSearch(boolean entered) {
        if (entered) {
            searchIds.remove();
        }
    }

    /** MOBILE_FAST_SEARCH: for equivalence checks, whose two searches have to make the same ids; null for random ones. */
    public static void seedSearchIds(Long seed) {
        searchIds.set(seed == null ? null : new long[]{seed});
    }

    /** MOBILE_FAST_SEARCH: whether this thread is in an AI search. */
    public static boolean isSearching() {
        return searchIds.get() != null;
    }

    /** MOBILE_FAST_SEARCH: a new random id: the system's secure generator, except in an AI search. */
    public static UUID newId() {
        long[] ids = searchIds.get();
        if (ids == null) {
            return UUID.randomUUID();
        }
        return new UUID(nextId(ids) & 0xFFFFFFFFFFFF0FFFL | 0x4000L, nextId(ids) & 0x3FFFFFFFFFFFFFFFL | 0x8000000000000000L);
    }

    private static long nextId(long[] state) {
        long z = state[0] += 0x9E3779B97F4A7C15L;
        z = (z ^ (z >>> 30)) * 0xBF58476D1CE4E5B9L;
        z = (z ^ (z >>> 27)) * 0x94D049BB133111EBL;
        return z ^ (z >>> 31);
    }

    public static Color nextColor() {
""",'RandomUtil')
def fast_ids(count,imp):
    def f(t):
        assert t.count('UUID.randomUUID()')==count,t.count('UUID.randomUUID()')
        t=t.replace('UUID.randomUUID()','RandomUtil.newId()')
        return exact(t,imp,imp+'import mage.util.RandomUtil;\n','import RandomUtil') if imp else t
    return f
def fast_effect(t):
    t=exact(t,"    private TargetPointer targetPointer = new FirstTargetPointer();\n","    private TargetPointer targetPointer; // MOBILE_FAST_SEARCH: made by the constructors, so a copy makes it once\n",'targetPointer')
    t=exact(t,"        this.id = UUID.randomUUID();\n        this.outcome = outcome;\n","        this.id = UUID.randomUUID();\n        this.targetPointer = new FirstTargetPointer();\n        this.outcome = outcome;\n",'ctor')
    return fast_ids(2,None)(t).replace('RandomUtil.newId()','mage.util.RandomUtil.newId()')
def fast_pointer(t):
    t=exact(t,"    private final Map<UUID, Integer> zoneChangeCounter = new HashMap<>();\n","    private Map<UUID, Integer> zoneChangeCounter; // MOBILE_FAST_SEARCH: null until there is a target to remember\n",'zcc')
    t=exact(t,"        this.zoneChangeCounter.putAll(nthTargetPointer.zoneChangeCounter);\n","        this.zoneChangeCounter = nthTargetPointer.zoneChangeCounter == null ? null : new HashMap<>(nthTargetPointer.zoneChangeCounter);\n",'zcc copy')
    t=exact(t,"                this.zoneChangeCounter.put(target, card.getZoneChangeCounter(game));\n","                if (this.zoneChangeCounter == null) {\n                    this.zoneChangeCounter = new HashMap<>();\n                }\n                this.zoneChangeCounter.put(target, card.getZoneChangeCounter(game));\n",'zcc put')
    t=exact(t,"        int needZcc = this.zoneChangeCounter.getOrDefault(targetId, 0);\n","        int needZcc = this.zoneChangeCounter == null ? 0 : this.zoneChangeCounter.getOrDefault(targetId, 0);\n",'zcc get')
    return exact(t,"        if (this.zoneChangeCounter.containsKey(targetId)) {\n","        if (this.zoneChangeCounter != null && this.zoneChangeCounter.containsKey(targetId)) {\n",'zcc contains')
def fast_manacost(t):
    t=exact(t,"        this.options = manaCost.options.copy();\n","        this.options = manaCost.options; // MOBILE_FAST_SEARCH: only read once made; the few changes take their own copy first\n        this.sharedOptions = true;\n        manaCost.sharedOptions = true;\n",'options')
    t=exact(t,"    protected boolean phyrexian = false;\n","    protected boolean phyrexian = false;\n    private boolean sharedOptions; // MOBILE_FAST_SEARCH: options also belongs to a copy\n",'flag')
    t=exact(t,"    protected void addColoredOption(ColoredManaSymbol symbol) {\n","    /** MOBILE_FAST_SEARCH: before a change to options. */\n    private void ownOptions() {\n        if (sharedOptions) {\n            options = options.copy();\n            sharedOptions = false;\n        }\n    }\n\n    protected void addColoredOption(ColoredManaSymbol symbol) {\n        ownOptions();\n",'colored')
    return exact(t,"        if (phyrexian) {\n            this.options.add(Mana.GenericMana(0));\n","        if (phyrexian) {\n            ownOptions();\n            this.options.add(Mana.GenericMana(0));\n",'phyrexian')
def fast_modes(t):
    t=exact(t,"    private final Map<UUID, Mode> selectedDuplicateModes = new LinkedHashMap<>(); //","    private Map<UUID, Mode> selectedDuplicateModes = Collections.emptyMap(); // MOBILE_FAST_SEARCH: a map of its own once used;",'dup')
    t=exact(t,"    private final Map<UUID, UUID> selectedDuplicateToOriginalModeRefs = new LinkedHashMap<>(); //","    private Map<UUID, UUID> selectedDuplicateToOriginalModeRefs = Collections.emptyMap(); //",'refs')
    t=exact(t,"        for (Map.Entry<UUID, Mode> entry : modes.selectedDuplicateModes.entrySet()) {\n            selectedDuplicateModes.put(entry.getKey(), entry.getValue().copy());\n        }\n        selectedDuplicateToOriginalModeRefs.putAll(modes.selectedDuplicateToOriginalModeRefs);\n",
"""        if (!modes.selectedDuplicateModes.isEmpty() || !modes.selectedDuplicateToOriginalModeRefs.isEmpty()) {
            ownDuplicates();
            for (Map.Entry<UUID, Mode> entry : modes.selectedDuplicateModes.entrySet()) {
                selectedDuplicateModes.put(entry.getKey(), entry.getValue().copy());
            }
            selectedDuplicateToOriginalModeRefs.putAll(modes.selectedDuplicateToOriginalModeRefs);
        }
""",'dup copy')
    t=exact(t,"    @Override\n    public Modes copy() {\n","    private void ownDuplicates() {\n        if (!(selectedDuplicateModes instanceof LinkedHashMap)) {\n            selectedDuplicateModes = new LinkedHashMap<>();\n            selectedDuplicateToOriginalModeRefs = new LinkedHashMap<>();\n        }\n    }\n\n    @Override\n    public Modes copy() {\n",'own')
    t=exact(t,"        this.selectedDuplicateModes.clear();\n        this.selectedDuplicateToOriginalModeRefs.clear();\n","        this.selectedDuplicateModes = Collections.emptyMap();\n        this.selectedDuplicateToOriginalModeRefs = Collections.emptyMap();\n",'clear')
    t=exact(t,"            selectedDuplicateModes.put(modeId, duplicateMode);\n","            ownDuplicates();\n            selectedDuplicateModes.put(modeId, duplicateMode);\n",'put')
    t=exact(t,"        this.selectedDuplicateModes.remove(modeId);\n        this.selectedDuplicateToOriginalModeRefs.remove(modeId);\n","        if (!this.selectedDuplicateModes.isEmpty()) {\n            this.selectedDuplicateModes.remove(modeId);\n            this.selectedDuplicateToOriginalModeRefs.remove(modeId);\n        }\n",'remove')
    t=exact(t,"    private final List<UUID> selectedModes = new ArrayList<>(); //","    private List<UUID> selectedModes; //",'selectedModes')
    t=exact(t,"        this.selectedModes.addAll(selected); //","        this.selectedModes = selected; // MOBILE_FAST_SEARCH: a list made for this copy;",'selected copy')
    t=exact(t,"        // add default mode\n","        this.selectedModes = new ArrayList<>();\n        // add default mode\n",'selected new')
    # the usual list: one mode, chosen
    return exact(t,"        // modes can be selected in any order by user, but execution must be in rule's order\n        List<UUID> res = new ArrayList<>(this.size());\n",
"""        // modes can be selected in any order by user, but execution must be in rule's order
        List<UUID> res = new ArrayList<>(this.size());
        if (this.selectedModes.size() == 1 && this.selectedDuplicateToOriginalModeRefs.isEmpty()) {
            // MOBILE_FAST_SEARCH: one mode chosen once, as in nearly every ability
            UUID only = this.selectedModes.get(0);
            if (super.get(only) != null && only.equals(super.get(only).getId())) {
                res.add(only);
            }
            return res;
        }
""",'selected')
def fast_players(t):
    t=exact(t,"""                if (canUse == null) {
                    canUse = permanent.canUseActivatedAbilities(game);
                }
                if (canUse && ability.canActivate(playerId, game).canActivate()
                        && !ability.getManaCosts().isEmpty()) {
""","""                if (ability.getManaCosts().isEmpty()) {
                    continue; // MOBILE_FAST_SEARCH: asked first, it rules out nearly all of them
                }
                if (canUse == null) {
                    canUse = permanent.canUseActivatedAbilities(game);
                }
                if (canUse && ability.canActivate(playerId, game).canActivate()) {
""",'producers with cost')
    return exact(t,"""        Game game = originalGame.createSimulationForPlayableCalc();
        ManaOptions availableMana = getManaAvailable(game); //""","""        // MOBILE_FAST_SEARCH: a copy the AI made only to list its options needs no copy of its own
        Game game = originalGame instanceof GameImpl && ((GameImpl) originalGame).mobileIsListing() ? originalGame : originalGame.createSimulationForPlayableCalc();
        ManaOptions availableMana = getManaAvailable(game); //""",'getPlayable')
def fast_simplayer(t):
    t=exact(t,"            for (Ability option : options) {\n                addAbilityNode(parent, option, depth, game);\n","            if (GameImpl.mobileSkipRepeats) {\n                mobileDropRepeats(options, game);\n            }\n            for (Ability option : options) {\n                addAbilityNode(parent, option, depth, game);\n",'trigger options')
    t=exact(t,"    protected void addAbilityNode(SimulationNode2 parent, Ability ability, int depth, Game game) {\n","""    /**
     * MOBILE_FAST_SEARCH: leaves the first of several options that are the same but for which of some identical objects they
     * use: one of five Elf tokens to give a counter, one of two Forests in hand to play. Trying the others gives the same
     * score again, and the search keeps the first of equal ones.
     */
    static void mobileDropRepeats(List<Ability> options, Game game) {
        if (options.size() < 2) {
            return;
        }
        Map<UUID, String> looks = new HashMap<>();
        Set<UUID> special = null;
        Set<String> seen = new HashSet<>();
        for (Iterator<Ability> it = options.iterator(); it.hasNext(); ) {
            Ability option = it.next();
            if (option instanceof PassAbility) {
                continue;
            }
            if (special == null) {
                special = mobileSpecialObjects(game);
            }
            if (!seen.add(mobileDescribe(option, game, looks, special))) {
                it.remove();
            }
        }
    }

    private static String mobileDescribe(Ability option, Game game, Map<UUID, String> looks, Set<UUID> special) {
        List<UUID> objects = new ArrayList<>(); // which of the option's objects are the same one
        StringBuilder sb = new StringBuilder(option.getClass().getName()).append(option.getRule());
        for (ManaCost cost : option.getManaCostsToPay()) {
            sb.append(cost.getText());
            if (cost instanceof VariableManaCost) {
                sb.append('=').append(((VariableManaCost) cost).getAmount());
            }
        }
        sb.append(" from ").append(mobileLooksOf(option.getSourceId(), game, objects, looks, special));
        List<UUID> modes = new ArrayList<>(option.getModes().keySet());
        for (UUID modeId : option.getModes().getSelectedModes()) {
            int place = modes.indexOf(modeId);
            sb.append(" mode ").append(place < 0 ? modeId.toString() : String.valueOf(place));
            mobileDescribe(option.getModes().get(modeId).getTargets(), sb, game, objects, looks, special);
        }
        sb.append(" costs");
        mobileDescribe(option.getCosts().getTargets(), sb, game, objects, looks, special);
        return sb.toString();
    }

    private static void mobileDescribe(List<Target> targets, StringBuilder sb, Game game, List<UUID> objects, Map<UUID, String> looks, Set<UUID> special) {
        for (Target target : targets) {
            sb.append(" target ").append(target.isSkipChoice());
            for (UUID id : target.getTargets()) {
                sb.append(target.getTargetAmount(id)).append('x').append(mobileLooksOf(id, game, objects, looks, special));
            }
        }
    }

    private static String mobileLooksOf(UUID id, Game game, List<UUID> objects, Map<UUID, String> looks, Set<UUID> special) {
        int place = objects.indexOf(id);
        if (place >= 0) {
            return "#" + place;
        }
        objects.add(id);
        return looks.computeIfAbsent(id, key -> {
            String found = null;
            if (!special.contains(key)) {
                Permanent permanent = game.getPermanent(key);
                if (permanent instanceof PermanentImpl) {
                    found = ((PermanentImpl) permanent).mobileLooks(game);
                } else if (permanent == null && game.getState().getZone(key) == Zone.HAND) {
                    found = mobileLooksOfCard(key, game);
                }
            }
            return found == null ? key.toString() : found;
        });
    }

    /** MOBILE_FAST_SEARCH: a card in a hand or library, by name; null when anything has marked this one. */
    private static String mobileLooksOfCard(UUID id, Game game) {
        Card card = game.getCard(id);
        CardState state = card == null ? null : game.getState().getCardState(id);
        if (state == null || state.isFaceDown() || state.hasLostAllAbilities() || !state.getCounters().isEmpty()
                || !state.getAbilities().isEmpty() || !state.getAttachments().isEmpty() || !state.getInfo().isEmpty()) {
            return null;
        }
        return "card" + card.getOwnerId() + card.getClass().getName() + card.getName();
    }

    /** MOBILE_FAST_SEARCH: of the cards a library search can find, the first of each: one Forest, not all of them. */
    static void mobileDropRepeatedCards(List<UUID> ids, Game game) {
        Set<String> seen = new HashSet<>();
        ids.removeIf(id -> {
            String looks = game.getState().getZone(id) == Zone.LIBRARY ? mobileLooksOfCard(id, game) : null;
            return looks != null && !seen.add(looks);
        });
    }

    /** MOBILE_FAST_SEARCH: objects that something temporary points at (until end of turn, delayed triggers, the stack). */
    private static Set<UUID> mobileSpecialObjects(Game game) {
        Set<UUID> special = new HashSet<>();
        for (ContinuousEffectsList<?> effects : game.getContinuousEffects().allEffectsLists) {
            for (ContinuousEffect effect : effects) {
                boolean lasting = effect.getDuration() == Duration.WhileOnBattlefield || effect.getDuration() == Duration.WhileInGraveyard;
                for (MageObjectReference affected : effect.getAffectedObjects()) {
                    special.add(affected.getSourceId());
                }
                for (Ability ability : effects.getAbility(effect.getId())) {
                    if (lasting && ability instanceof StaticAbility) {
                        continue;
                    }
                    special.add(ability.getSourceId());
                    mobileAddTargets(ability, special);
                    if (effect.getTargetPointer() != null && !(ability instanceof MageSingleton)) {
                        special.addAll(effect.getTargetPointer().getTargets(game, ability));
                    }
                }
            }
        }
        for (Ability delayed : game.getState().getDelayed()) {
            special.add(delayed.getSourceId());
            mobileAddTargets(delayed, special);
            for (Effect effect : delayed.getEffects()) {
                special.addAll(effect.getTargetPointer().getTargets(game, delayed));
            }
        }
        for (StackObject object : game.getStack()) {
            mobileAddTargets(object.getStackAbility(), special);
            special.add(object.getSourceId());
        }
        return special;
    }

    private static void mobileAddTargets(Ability ability, Set<UUID> special) {
        for (Target target : ability.getAllSelectedTargets()) {
            special.addAll(target.getTargets());
        }
    }

    protected void addAbilityNode(SimulationNode2 parent, Ability ability, int depth, Game game) {
""",'drop repeats')
    t=exact(t,"import mage.game.permanent.Permanent;\n","import mage.game.permanent.Permanent;\nimport mage.game.permanent.PermanentImpl;\nimport mage.game.stack.StackObject;\nimport mage.game.CardState;\nimport mage.MageObjectReference;\nimport mage.abilities.MageSingleton;\nimport mage.abilities.StaticAbility;\nimport mage.abilities.effects.ContinuousEffect;\nimport mage.abilities.effects.ContinuousEffectsList;\nimport mage.cards.Card;\nimport mage.constants.Duration;\nimport mage.constants.Zone;\n",'imports2')
    t=exact(t,"        List<ActivatedAbility> playables = game.getPlayer(playerId).getPlayable(game, isSimulatedPlayer);\n","""        List<ActivatedAbility> playables;
        boolean listing = GameImpl.mobileFastSearch && game instanceof GameImpl; // MOBILE_FAST_SEARCH: game is a copy made for this
        if (listing) {
            ((GameImpl) game).mobileSetListing(true);
        }
        try {
            playables = game.getPlayer(playerId).getPlayable(game, isSimulatedPlayer);
        } finally {
            if (listing) {
                ((GameImpl) game).mobileSetListing(false);
            }
        }
""",'simulateOptions')
    return exact(t,"import mage.game.Game;\n","import mage.game.Game;\nimport mage.game.GameImpl;\n",'import')
def fast_perm(t):
    return exact(t,"    @Override\n    public String getValue(GameState state) {\n","""    /**
     * MOBILE_FAST_SEARCH: everything the rules can tell about this permanent apart from which one it is, so that two with the
     * same text are interchangeable for an AI choosing between them; null when it is tied to something else (attachments,
     * pairs, exiled cards, damage sources), which makes it one of a kind.
     */
    public String mobileLooks(Game game) {
        if (!attachments.isEmpty() || attachedTo != null || pairedPermanent != null || !bandedCards.isEmpty()
                || !mutations.isEmpty() || topMutation != null || !blockingSet.isEmpty() || preparedSpellCopyId != null
                || protectorId != null || entersAttackingDefenders != null || dealtDamageByThisTurn != null && !dealtDamageByThisTurn.isEmpty()
                || markedDamage != null && !markedDamage.isEmpty()) {
            return null;
        }
        for (List<UUID> connected : connectedCards.values()) {
            if (!connected.isEmpty()) {
                return null;
            }
        }
        StringBuilder sb = new StringBuilder(400);
        sb.append(getClass().getName()).append(getName())
                .append('|').append(ownerId).append(controllerId).append(originalControllerId)
                .append('|').append(tapped).append(flipped).append(transformed).append(faceDown).append(phasedIn).append(indirectPhase)
                .append(manifested).append(cloaked).append(morphed).append(disguised).append(prototyped).append(canBeSacrificed)
                .append(monstrous).append(renowned).append(suspected).append(prepared).append(harnessed).append(solved).append(ringBearerFlag)
                .append(roomWasUnlockedOnCast).append(leftHalfUnlocked).append(rightHalfUnlocked).append(copy)
                .append(legendRuleApplies).append(zeroLoyaltyRuleApplies).append(controlledFromStartOfControllerTurn).append(deathtouched)
                .append('|').append(damage).append(',').append(turnsOnBattlefield).append(',').append(markedLifelink).append(',').append(classLevel)
                .append(',').append(maxBlocks).append(',').append(minBlockedBy).append(',').append(maxBlockedBy).append(',').append(blocking)
                .append(',').append(timesLoyaltyUsed).append(',').append(loyaltyActivationsAvailable).append(',').append(transformCount)
                .append('|').append(attacking).append(goadingPlayers).append(info)
                .append('|').append(cardType).append(subtype).append(supertype).append(color).append(manaCost.getText())
                .append('|').append(power.getValue()).append('/').append(toughness.getValue()).append(',').append(power.getBaseValue()).append('/').append(toughness.getBaseValue());
        for (Counter counter : getCounters(game).values()) {
            sb.append('|').append(counter.getName()).append(counter.getCount());
        }
        for (Ability ability : abilities) {
            sb.append('|').append(ability.getClass().getName()).append(ability.getRule());
        }
        return sb.toString();
    }

    @Override
    public String getValue(GameState state) {
""",'looks')
def fast_permcard(t):
    t=exact(t,"    protected Card card;\n","    protected Card card;\n    private transient boolean sharedCard; // MOBILE_FAST_SEARCH: card is also a copy's; whoever hands it out or changes it takes its own first\n",'card')
    t=exact(t,"        this.card = permanent.card.copy();\n","        if (GameImpl.mobileFastSearch && RandomUtil.isSearching()) {\n            this.card = permanent.card;\n            this.sharedCard = true;\n            permanent.sharedCard = true;\n        } else {\n            this.card = permanent.card.copy();\n        }\n",'card copy')
    t=exact(t,"    protected PermanentCard(final PermanentCard permanent) {\n","    private Card ownCard() {\n        if (sharedCard) {\n            card = card.copy();\n            sharedCard = false;\n        }\n        return card;\n    }\n\n    protected PermanentCard(final PermanentCard permanent) {\n",'own')
    n=t.count("        return card;\n    }\n"); assert n==3,n
    i=t.index("        return card;\n    }\n")+10
    t=t[:i]+t[i:].replace("        return card;\n    }\n","        return ownCard();\n    }\n")
    t=exact(t,"        card.updateZoneChangeCounter(game, event);\n","        ownCard().updateZoneChangeCounter(game, event);\n",'zcc')
    t=exact(t,"        card.setZoneChangeCounter(value, game);\n","        ownCard().setZoneChangeCounter(value, game);\n",'zcc set')
    t=exact(t,"        return card.getMainCard();\n    }\n","        return ownCard().getMainCard();\n    }\n\n    @Override\n    protected UUID mobileMainCardId() {\n        return card.getMainCard().getId(); // MOBILE_FAST_SEARCH: only looks\n    }\n",'main')
    return exact(t,"import mage.game.Game;\n","import mage.game.Game;\nimport mage.game.GameImpl;\nimport mage.util.RandomUtil;\n",'imports')
def fast_sized(old,new,what): return lambda t: exact(t,old,new,what)
def fast_clist(t):
    t=exact(t,"""    public ContinuousEffectsList(final ContinuousEffectsList<T> effects) {
        this.ensureCapacity(effects.size());
""","""    public ContinuousEffectsList(final ContinuousEffectsList<T> effects) {
        super(effects.size()); // MOBILE_FAST_SEARCH: sized once, as the sets below
""",'list ctor')
    t=exact(t,"            Set<Ability> newSet = new HashSet<>();\n            for (Ability ability : entry.getValue()) {\n","            Set<Ability> newSet = new HashSet<>(entry.getValue().size() * 4 / 3 + 1);\n            for (Ability ability : entry.getValue()) {\n",'set')
    t=exact(t,"    public ContinuousEffectsList<T> copy() {\n","    /** MOBILE_FAST_SEARCH: a list that is only asked which effects it holds (by id): the same effects, no abilities. */\n    ContinuousEffectsList<T> copyOfMembers() {\n        ContinuousEffectsList<T> members = new ContinuousEffectsList<>();\n        members.addAll(this);\n        return members;\n    }\n\n    public ContinuousEffectsList<T> copy() {\n",'members')
    t=exact(t,"    public ContinuousEffectsList<T> copy() {\n","""    // MOBILE_FAST_SEARCH: see mobileInPlace
    private transient List<T> inPlace;
    private transient GameState inPlaceState;
    private transient int inPlaceZoneChanges;
    private transient int inPlaceListChanges;

    /**
     * MOBILE_FAST_SEARCH: this list without the effects no ability of which can work from where its source is (static
     * abilities of cards in libraries and hands, for the most part): for them isInUseableZone() without an event is false.
     * Kept until a card changes zones or the list changes; the caller still asks isInUseableZone() for the rest.
     *
     * @param whileOnly only effects that last while their source is somewhere depend on it (getLayeredEffects)
     */
    List<T> mobileInPlace(Game game, boolean whileOnly) {
        GameState state = game.getState();
        if (!GameImpl.mobileFastSearch || !game.getPermanentsEntering().isEmpty()) {
            return this;
        }
        if (inPlace == null || inPlaceState != state || inPlaceListChanges != modCount
                || inPlaceZoneChanges != state.getMobileZoneChanges()) {
            List<T> found = new ArrayList<>();
            for (int i = 0; i < size(); i++) {
                T effect = get(i);
                if (whileOnly && !isWhile(effect.getDuration()) || !isElsewhere(effectAbilityMap.get(effect.getId()), game)) {
                    found.add(effect);
                }
            }
            inPlace = found;
            inPlaceState = state;
            inPlaceListChanges = modCount;
            inPlaceZoneChanges = state.getMobileZoneChanges();
        }
        return inPlace;
    }

    private static boolean isWhile(Duration duration) {
        return duration == Duration.WhileOnBattlefield || duration == Duration.WhileControlled
                || duration == Duration.WhileOnStack || duration == Duration.WhileInGraveyard;
    }

    private static boolean isElsewhere(Set<Ability> abilities, Game game) {
        if (abilities == null || abilities.isEmpty()) {
            return false;
        }
        for (Ability ability : abilities) {
            if (!(ability instanceof StaticAbility) || ability instanceof MageSingleton
                    || !((StaticAbility) ability).mobileIsElsewhere(ability.getSourceId(), game)) {
                return false;
            }
        }
        return true;
    }

    public ContinuousEffectsList<T> copy() {
""",'in place')
    t=exact(t,"            } else if (effect.isDiscarded()) {\n                it.remove();\n            } else {\n","            } else if (effect.isDiscarded()) {\n                it.remove();\n            } else if (mobileEndsWithSource(effect.getDuration()) && game instanceof GameImpl && ((GameImpl) game).mobileHasSource(ability.getSourceId())) {\n                continue; // MOBILE_FAST_SEARCH: its source is still in the game, as is its owner\n            } else {\n",'quick inactive')
    t=exact(t,"    private boolean isInactive(T effect, Game game) {\n","    private static boolean mobileEndsWithSource(Duration duration) {\n        switch (duration) {\n            case WhileOnBattlefield:\n            case WhileInGraveyard:\n            case WhileOnStack:\n            case EndOfStep:\n            case EndOfCombat:\n            case EndOfGame:\n                return true;\n            default:\n                return false;\n        }\n    }\n\n    private boolean isInactive(T effect, Game game) {\n",'ends')
    t=exact(t,"                MageObject object = game.getObject(ability.getSourceId());\n","                // MOBILE_FAST_SEARCH: only whether it exists and who owns it\n                MageObject object = game instanceof GameImpl ? ((GameImpl) game).mobileLookAt(ability.getSourceId()) : game.getObject(ability.getSourceId());\n",'look')
    return exact(t,"import mage.game.Game;\n","import mage.abilities.StaticAbility;\nimport mage.game.Game;\nimport mage.game.GameImpl;\nimport mage.game.GameState;\n",'import')
def fast_ceffects(t):
    t=exact(t,"        for (ContinuousEffect effect : layeredEffects) {\n            switch (effect.getDuration()) {\n","        for (ContinuousEffect effect : layeredEffects.mobileInPlace(game, true)) { // MOBILE_FAST_SEARCH\n            switch (effect.getDuration()) {\n",'layered in place')
    t=exact(t,"""        for (RestrictionEffect effect : restrictionEffects) {
            Set<Ability> abilities = restrictionEffects.getAbility(effect.getId());
            Set<Ability> applicableAbilities = new HashSet<>();
            for (Ability ability : abilities) {
                if (!(ability instanceof StaticAbility) || ability.isInUseableZone(game, ability instanceof MageSingleton ? permanent : null, null)) {
                    if (effect.applies(permanent, ability, game)) {
                        applicableAbilities.add(ability);
                    }
                }
            }
            if (!applicableAbilities.isEmpty()) {
                effects.put(effect, abilities);
            }
        }
""","""        for (RestrictionEffect effect : restrictionEffects.mobileInPlace(game, false)) { // MOBILE_FAST_SEARCH
            Set<Ability> abilities = restrictionEffects.getAbility(effect.getId());
            boolean applicable = false;
            for (Ability ability : abilities) {
                if (!(ability instanceof StaticAbility) || ability.isInUseableZone(game, ability instanceof MageSingleton ? permanent : null, null)) {
                    if (effect.applies(permanent, ability, game)) {
                        applicable = true;
                    }
                }
            }
            if (applicable) {
                effects.put(effect, abilities);
            }
        }
""",'restrictions')
    t=exact(t,"            lastEffectsListOnLayer.put(entry.getKey(), entry.getValue().copy());\n","            lastEffectsListOnLayer.put(entry.getKey(), GameImpl.mobileFastSearch ? entry.getValue().copyOfMembers() : entry.getValue().copy());\n",'last lists')
    t=exact(t,"""        for (ContinuousEffect continuousEffect : layerEffects) {
            // check if it's new, then set order
            if (!prevs.contains(continuousEffect)) {
                setOrder(continuousEffect);
            }
        }
""","""        for (int i = 0; i < layerEffects.size(); i++) {
            ContinuousEffect continuousEffect = layerEffects.get(i);
            // MOBILE_FAST_SEARCH: the list seldom changes, so the effect is usually where it was
            if (i < prevs.size() && prevs.get(i).getId().equals(continuousEffect.getId())) {
                continue;
            }
            // check if it's new, then set order
            if (!prevs.contains(continuousEffect)) {
                setOrder(continuousEffect);
            }
        }
""",'timestamps')
    t=exact(t,"""        return effects.stream()
                .filter(effect -> effect.hasLayer(layer))
                .collect(Collectors.toList());
""","""        List<ContinuousEffect> onLayer = new ArrayList<>(); // MOBILE_FAST_SEARCH: a plain loop
        for (ContinuousEffect effect : effects) {
            if (effect.hasLayer(layer)) {
                onLayer.add(effect);
            }
        }
        return onLayer;
""",'filter')
    return exact(t,"import mage.game.Game;\n","import mage.game.Game;\nimport mage.game.GameImpl;\n",'import')
def fast_player6(t):
    t=exact(t,"        return new ArrayList<>(target.possibleTargets(stackObject.getControllerId(), stackObject.getStackAbility(), game));\n","""        List<UUID> targets = new ArrayList<>(target.possibleTargets(stackObject.getControllerId(), stackObject.getStackAbility(), game));
        if (GameImpl.mobileSkipRepeats) {
            SimulatedPlayer2.mobileDropRepeatedCards(targets, game); // MOBILE_FAST_SEARCH
        }
        return targets;
""",'library targets')
    t=exact(t,"        optimize(game, allActions);\n        int startedScore","        optimize(game, allActions);\n        if (GameImpl.mobileSkipRepeats && !(depth == maxDepth && mobileKeepsRepeats())) {\n            SimulatedPlayer2.mobileDropRepeats(allActions, game);\n        }\n        int startedScore",'drop')
    t=exact(t,"    protected int simulatePriority(SimulationNode2 node, Game game, int depth, int alpha, int beta) {\n","    /** MOBILE_FAST_SEARCH: whether the first actions stay as upstream lists them, repeats and all. */\n    protected boolean mobileKeepsRepeats() {\n        return false;\n    }\n\n    protected int simulatePriority(SimulationNode2 node, Game game, int depth, int alpha, int beta) {\n",'keeps')
    t=exact(t,"        int newVal = GameStateEvaluator2.evaluate(playerId, sim).getTotalScore();\n        SimulationNode2 test = node.getParent();\n","        Integer newVal = null; // MOBILE_FAST_SEARCH: scored only once the action turns out to be a repeat\n        SimulationNode2 test = node.getParent();\n",'newVal')
    t=exact(t,"                                int oldVal = GameStateEvaluator2.evaluate(playerId, prevGame).getTotalScore();\n","                                int oldVal = GameStateEvaluator2.evaluate(playerId, prevGame).getTotalScore();\n                                if (newVal == null) {\n                                    newVal = GameStateEvaluator2.evaluate(playerId, sim).getTotalScore();\n                                }\n",'oldVal')
    t=exact(t,"        int startedScore = GameStateEvaluator2.evaluate(this.getId(), node.getGame()).getTotalScore();\n","        int startedScore = logger.isInfoEnabled() || !GameImpl.mobileFastSearch // MOBILE_FAST_SEARCH: only logged\n                ? GameStateEvaluator2.evaluate(this.getId(), node.getGame()).getTotalScore() : 0;\n",'startedScore')
    t=exact(t,"import mage.game.Game;\n","import mage.abilities.PlayLandAbility;\nimport mage.abilities.common.PlayLandAsCommanderAbility;\nimport mage.game.Game;\nimport mage.game.GameImpl;\n",'CP6 import')
    t=exact(t,"""            Game sim = game.createSimulationForAI();
            if (!(action instanceof StaticAbility) //for MorphAbility, etc
                    && sim.getPlayer(currentPlayer.getId()).activateAbility((ActivatedAbility) action.copy(), sim)) {
""","""            Game sim = activateInCopy(game, currentPlayer.getId(), action); // MOBILE_FAST_SEARCH
            if (sim != null) {
""",'simulatePriority')
    return exact(t,"    protected int simulatePriority(SimulationNode2 node, Game game, int depth, int alpha, int beta) {\n","""    /**
     * MOBILE_FAST_SEARCH: the copy of the game in which the player activated the action, null when they can't. As upstream,
     * but the copy saves no states to go back to; in the rare case that a step of the action fails and it has to go back
     * (a mana ability that couldn't be used), the action starts again in a fresh copy that does.
     */
    private static Game activateInCopy(Game game, UUID currentPlayerId, Ability action) {
        Game sim = game.createSimulationForAI();
        if (action instanceof StaticAbility) { //for MorphAbility, etc
            return null;
        }
        if (GameImpl.mobileFastSearch && sim instanceof GameImpl) {
            ((GameImpl) sim).mobileSkipBookmarks(true);
            try {
                return sim.getPlayer(currentPlayerId).activateAbility((ActivatedAbility) action.copy(), sim) ? sim : null;
            } catch (GameImpl.BookmarkNeeded needed) {
                if (needed.bookmark == 1 && !(action instanceof PlayLandAbility) && !(action instanceof PlayLandAsCommanderAbility)) {
                    return null; // the action itself failed: it would go back, say no, and this copy would be dropped
                }
                sim = game.createSimulationForAI();
            } finally {
                ((GameImpl) sim).mobileSkipBookmarks(false);
            }
        }
        return sim.getPlayer(currentPlayerId).activateAbility((ActivatedAbility) action.copy(), sim) ? sim : null;
    }

    protected int simulatePriority(SimulationNode2 node, Game game, int depth, int alpha, int beta) {
""",'activateInCopy')
FAST_PATCHES={ENGINE+'game/GameImpl.java':fast_game,ENGINE+'game/GameStates.java':fast_states,ENGINE+'game/GameState.java':fast_state,ENGINE+'game/CardState.java':fast_cardstate,
 ENGINE+'cards/CardImpl.java':fast_card,ENGINE+'abilities/AbilityImpl.java':fast_ability,ENGINE+'util/RandomUtil.java':fast_rnd,
 ENGINE+'game/events/GameEvent.java':lambda t: fast_ids(1,None)(t).replace('RandomUtil.newId()','mage.util.RandomUtil.newId()'),
 ENGINE+'abilities/effects/EffectImpl.java':fast_effect,ENGINE+'target/targetpointer/NthTargetPointer.java':fast_pointer,
 ENGINE+'abilities/Mode.java':lambda t: fast_ids(2,None)(t).replace('RandomUtil.newId()','mage.util.RandomUtil.newId()'),
 ENGINE+'abilities/costs/CostImpl.java':lambda t: fast_ids(1,None)(t).replace('RandomUtil.newId()','mage.util.RandomUtil.newId()'),
 ENGINE+'abilities/costs/mana/ManaCostsImpl.java':lambda t: exact(fast_ids(2,None)(t).replace('RandomUtil.newId()','mage.util.RandomUtil.newId()'),"    protected ManaCostsImpl(final ManaCostsImpl<T> costs) {\n        this.id = costs.id;\n        this.text = costs.text;\n        this.ensureCapacity(costs.size());\n","    protected ManaCostsImpl(final ManaCostsImpl<T> costs) {\n        super(costs.size()); // MOBILE_FAST_SEARCH: sized for its costs, not 10\n        this.id = costs.id;\n        this.text = costs.text;\n",'ManaCostsImpl copy'),
 ENGINE+'abilities/costs/mana/ManaCostImpl.java':fast_manacost,ENGINE+'abilities/Modes.java':fast_modes,
 ENGINE+'abilities/effects/ContinuousEffectsList.java':fast_clist,ENGINE+'abilities/effects/ContinuousEffects.java':fast_ceffects,
 ENGINE+'util/CardUtil.java':fast_sized("        ArrayList<T> newList = new ArrayList<>(original.size());\n        for (T value : original) {\n","        ArrayList<T> newList = new ArrayList<>(original.size());\n        if (original.isEmpty()) {\n            return newList; // MOBILE_FAST_SEARCH: most of an ability's lists\n        }\n        for (T value : original) {\n",'deepCopyList'),
 ENGINE+'game/permanent/PermanentImpl.java':fast_perm,ENGINE+'players/PlayerImpl.java':fast_players,ENGINE+'game/permanent/PermanentCard.java':fast_permcard,
 'Mage.Server.Plugins/Mage.Player.AI.MAD/src/mage/player/ai/SimulatedPlayer2.java':fast_simplayer,
 ENGINE+'target/Targets.java':fast_sized("        this.ensureCapacity(targets.size());\n","        super(targets.size()); // MOBILE_FAST_SEARCH: sized for its targets, not 10\n",'Targets'),
 ENGINE+'abilities/costs/CostsImpl.java':fast_sized("        this.ensureCapacity(costs.size());\n","        super(costs.size()); // MOBILE_FAST_SEARCH: sized for its costs, not 10\n",'Costs'),
 ENGINE+'abilities/AbilitiesImpl.java':fast_sized("        this.ensureCapacity(abilities.size());\n","        super(abilities.size()); // MOBILE_FAST_SEARCH: sized for its abilities, not 10\n",'Abilities'),
 ENGINE+'abilities/effects/Effects.java':fast_sized("    protected Effects(final Effects effects) {\n","    protected Effects(final Effects effects) {\n        super(effects.size()); // MOBILE_FAST_SEARCH: sized for its effects, not 10\n",'Effects'),
 ENGINE+'abilities/mana/ManaOptions.java':fast_sized("    protected ManaOptions(final ManaOptions options) {\n","    protected ManaOptions(final ManaOptions options) {\n        super(options.size() * 4 / 3 + 1); // MOBILE_FAST_SEARCH: sized for its options, not 16 (same insertion order)\n",'ManaOptions'),
 'Mage.Server.Plugins/Mage.Player.AI.MAD/src/mage/player/ai/ComputerPlayer6.java':fast_player6}

# Checkpoints without serializable lambdas. The pinned GraalVM 22.1 native image fails the whole
# build when a class registered as a serialization lambdaCapturingType also creates any lambda
# without writeReplace, and a SerializedLambda is not a class the checkpoint filter should trust.
# Each Serializable Condition/Predicate lambda or method reference that upstream keeps in game
# state becomes a named enum singleton whose apply is the same upstream code (it calls the same
# static method or holds the same expression). NativeReflectionExporter fails if any remain.
CONDITION='mage.abilities.condition.Condition'
PREDICATE='mage.filter.predicate.Predicate'

def named(name: str, iface: str, params: str, body: str, indent: str, private: bool=False) -> str:
    """A nested singleton implementing a Serializable functional interface, without a lambda."""
    i=indent
    return (f'{i}/** MOBILE_CHECKPOINT: the upstream lambda as a named singleton (no SerializedLambda). */\n'
        f'{i}{"private " if private else ""}enum {name} implements {iface} {{\n{i}    instance;\n\n'
        f'{i}    @Override\n{i}    public boolean apply({params}) {{\n'
        + ''.join(f'{i}        {line}\n' for line in body.split('\n'))
        + f'{i}    }}\n{i}}}\n\n')

def lambda_free(what: str, *edits):
    """Exact (old, new) replacements; each old text must occur exactly once."""
    def patch(text: str) -> str:
        for old,new in edits: text=exact(text,old,new,what+' lambda')
        return text
    return patch

def delegate(name: str, iface: str, params: str, method: str, args: str='game, source') -> tuple:
    """Named singleton nested in a watcher, calling the watcher's existing static check."""
    return ('    static boolean '+method+'(',
        named(name,iface,params,f'return {method}({args});','    ')+'    static boolean '+method+'(')

MOBILE='// MOBILE_CHECKPOINT: named singleton, not a serializable lambda'
LAMBDA_PATCHES={
    'Mage/src/main/java/mage/abilities/keyword/ReconfigureAbility.java':lambda_free('ReconfigureUnattachAbility',
        ('this.condition = ReconfigureUnattachAbility::checkForCreature;',
         'this.condition = AttachedToCreatureCondition.instance; '+MOBILE),
        ('    private static boolean checkForCreature(Game game, Ability source) {',
         named('AttachedToCreatureCondition',CONDITION,'Game game, Ability source','return checkForCreature(game, source);','    ',True)
         +'    private static boolean checkForCreature(Game game, Ability source) {')),
    'Mage.Sets/src/mage/cards/a/ArcaneBombardment.java':lambda_free('ArcaneBombardment',
        ('filter.add(ArcaneBombardmentWatcher::checkSpell);',
         'filter.add(ArcaneBombardmentWatcher.FirstSpellPredicate.instance); '+MOBILE),
        delegate('FirstSpellPredicate',PREDICATE+'<StackObject>','StackObject input, Game game','checkSpell','input, game')),
    'Mage.Sets/src/mage/cards/c/CaptainNghathrod.java':lambda_free('CaptainNghathrod',
        ('filter2.add(CaptainNghathrodWatcher::checkCard);',
         'filter2.add(CaptainNghathrodWatcher.MilledThisTurnPredicate.instance); '+MOBILE),
        delegate('MilledThisTurnPredicate',PREDICATE+'<Card>','Card card, Game game','checkCard','card, game')),
    'Mage.Sets/src/mage/cards/f/ForTheAncestors.java':lambda_free('ForTheAncestorsEffect',
        ('filter.add((Predicate<Card>) (input, game1) -> false);',
         'filter.add(NoCardPredicate.instance); '+MOBILE),
        ('    @Override\n    public boolean apply(Game game, Ability source) {\n        Player player',
         named('NoCardPredicate','Predicate<Card>','Card input, Game game','return false;','    ',True)
         +'    @Override\n    public boolean apply(Game game, Ability source) {\n        Player player')),
    'Mage.Sets/src/mage/cards/h/HotheadedGiant.java':lambda_free('HotheadedGiant',
        ('HotheadedGiantWatcher::checkSpell, null,',
         'HotheadedGiantWatcher.NoOtherRedSpellCondition.instance, null, '+MOBILE),
        delegate('NoOtherRedSpellCondition',CONDITION,'Game game, Ability source','checkSpell')),
    'Mage.Sets/src/mage/cards/l/LeylineImmersion.java':lambda_free('LeylineImmersionConditionalMana',
        # getManaText() is the class simple name: one stable, unique name per condition, as before.
        ('addCondition((game, source) -> source instanceof SpellAbility);\n    }\n',
         'addCondition(LeylineImmersionSpellCondition.instance); '+MOBILE+'\n    }\n\n'
         +named('LeylineImmersionSpellCondition',CONDITION,'mage.game.Game game, Ability source',
                'return source instanceof SpellAbility;','    ',True).rstrip('\n')+'\n')),
    'Mage.Sets/src/mage/cards/m/MaarikaBrutalGladiator.java':lambda_free('MaarikaBrutalGladiator',
        ('filter.add(MaarikaBrutalGladiatorWatcher::checkPermanent);',
         'filter.add(MaarikaBrutalGladiatorWatcher.ExcessDamagePredicate.instance); '+MOBILE),
        delegate('ExcessDamagePredicate',PREDICATE+'<Permanent>','Permanent input, Game game','checkPermanent','input, game')),
    'Mage.Sets/src/mage/cards/n/NeyaliSunsVanguard.java':lambda_free('NeyaliSunsVanguardEffect',
        ('source.getControllerId(), NeyaliSunsVanguardWatcher::checkPlayer',
         'source.getControllerId(), NeyaliSunsVanguardWatcher.AttackedWithTokenCondition.instance '+MOBILE),
        delegate('AttackedWithTokenCondition',CONDITION,'Game game, Ability source','checkPlayer')),
    'Mage.Sets/src/mage/cards/s/SailorsBane.java':lambda_free('SailorsBaneValue',
        ('                SailorsBaneValue::checkAdventure\n',
         '                AdventurePredicate.instance '+MOBILE+'\n'),
        ('    private static boolean checkAdventure(Card input, Game game) {',
         named('AdventurePredicate',PREDICATE+'<Card>','Card input, Game game','return checkAdventure(input, game);','    ',True)
         +'    private static boolean checkAdventure(Card input, Game game) {')),
    'Mage.Sets/src/mage/cards/s/ShaileDeanOfRadiance.java':lambda_free('ShaileDeanOfRadiance',
        ('shaileFilter.add((Predicate<Permanent>) (input, game) -> !input.checkControlChanged(game));',
         'shaileFilter.add(ControlNotChangedPredicate.instance); '+MOBILE),
        ('    private ShaileDeanOfRadiance(final ShaileDeanOfRadiance card) {',
         named('ControlNotChangedPredicate','Predicate<Permanent>','Permanent input, mage.game.Game game',
               'return !input.checkControlChanged(game);','    ',True)
         +'    private ShaileDeanOfRadiance(final ShaileDeanOfRadiance card) {')),
    'Mage.Sets/src/mage/cards/s/SurgeEngine.java':lambda_free('SurgeEngineAbility',
        ('    private static final Condition staticCondition = (game, source) -> Optional\n'
         '            .ofNullable(source.getSourcePermanentIfItStillExists(game))\n'
         '            .map(permanent -> permanent.getColor(game))\n'
         '            .map(ObjectColor::isBlue)\n'
         '            .orElse(false);\n',
         '    private static final Condition staticCondition = BlueSourceCondition.instance; '+MOBILE+'\n\n'
         +named('BlueSourceCondition','Condition','Game game, Ability source',
                'return Optional\n        .ofNullable(source.getSourcePermanentIfItStillExists(game))\n'
                '        .map(permanent -> permanent.getColor(game))\n        .map(ObjectColor::isBlue)\n'
                '        .orElse(false);','    ',True).rstrip('\n')+'\n')),
    'Mage.Sets/src/mage/cards/s/SwordswornCavalier.java':lambda_free('SwordswornCavalier',
        ('SwordswornCavalierWatcher::checkPermanent, "{this} has first strike as long as " +',
         'SwordswornCavalierWatcher.AnotherKnightEnteredCondition.instance, "{this} has first strike as long as " + '+MOBILE),
        delegate('AnotherKnightEnteredCondition',CONDITION,'Game game, Ability source','checkPermanent')),
    'Mage.Sets/src/mage/cards/t/TalarasBattalion.java':lambda_free('TalarasBattalion',
        ('                TalarasBattalionWatcher::checkSpell,\n',
         '                TalarasBattalionWatcher.CastAnotherGreenSpellCondition.instance, '+MOBILE+'\n'),
        delegate('CastAnotherGreenSpellCondition',CONDITION,'Game game, Ability source','checkSpell')),
}

def patch_sets(text: str) -> str:
    return replace_body(text,'private Sets()',
        '        // MOBILE_STATIC_SETS: populated by GeneratedSetRegistry, with direct getInstance calls.\n'
        '        // No classpath/plugin scanning in the phone runtime.')

FACTORY="""package mage.cards;
/** Installed by the mobile adapter before constructing any card. */
public final class MobileCardFactories {
    public interface Factory { Card create(String name, CardSetInfo info); }
    private static volatile Factory factory;
    private MobileCardFactories() {}
    public static synchronized void install(Factory f) { factory=java.util.Objects.requireNonNull(f); }
    public static Card create(String name,CardSetInfo info) {
        Factory f=factory;
        if(f==null) throw new IllegalStateException("Mobile card factory was not installed");
        return f.create(name,info);
    }
}
"""

def git_blob(data: bytes) -> str:
    return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()

FACTORY_PATH='Mage/src/main/java/mage/cards/MobileCardFactories.java'
# Reviewed upstream path -> transformation. upstream.lock.json lists exactly these paths.
PATCHES={
    'Mage/src/main/java/mage/cards/CardImpl.java':patch_card,
    'Mage/src/main/java/mage/cards/Sets.java':patch_sets,
    'Mage.Server.Plugins/Mage.Player.Human/src/mage/player/human/HumanPlayer.java':patch_human,
    'Mage/src/main/java/mage/game/Exile.java':patch_exile,
    'Mage/src/main/java/mage/game/GameImpl.java':lambda text:patch_lazy_cards(patch_game(text)),
    'Mage/src/main/java/mage/util/RandomUtil.java':patch_random,
    'Mage.Server.Plugins/Mage.Player.AI/src/mage/player/ai/ComputerPlayer.java':patch_computer,
    'Mage.Server.Plugins/Mage.Player.AI.MAD/src/mage/player/ai/ComputerPlayer6.java':patch_search,
    'Mage/src/main/java/mage/abilities/Modes.java':patch_modes,
    **LAMBDA_PATCHES,
}
for path,fast in FAST_PATCHES.items():
    PATCHES[path]=(lambda text,earlier=PATCHES.get(path),fast=fast:fast(earlier(text) if earlier else text))

def transform(sources: dict) -> dict:
    out={path:PATCHES[path](data.decode()).encode() for path,data in sources.items()}
    out[FACTORY_PATH]=FACTORY.encode()
    return out

def main() -> None:
    p=argparse.ArgumentParser();p.add_argument('checkout',type=Path);args=p.parse_args()
    checkout=args.checkout.resolve();lock=json.loads((ROOT/'upstream.lock.json').read_text())
    head=subprocess.check_output(['git','-C',str(checkout),'rev-parse','HEAD'],text=True).strip()
    if head!=lock['commit']:raise SystemExit('Wrong upstream revision; refusing to patch')
    if set(lock['sourceBlobs'])!=set(PATCHES):raise SystemExit('upstream.lock.json and the reviewed patch list differ')
    stamp=checkout/'.mobile-patch.json'
    if stamp.exists():
        recorded=json.loads(stamp.read_text())['outputs']
        pristine={path:subprocess.check_output(['git','-C',str(checkout),'show','HEAD:'+path]) for path in lock['sourceBlobs']}
        # A stamp from an older patch set must not hide missing or changed transformations.
        if recorded!={path:hashlib.sha256(data).hexdigest() for path,data in transform(pristine).items()}:
            raise SystemExit('The reviewed mobile patch set changed since this checkout was patched; '
                'remove '+str(checkout)+' and run bootstrap.sh again')
        for path,digest in recorded.items():
            if hashlib.sha256((checkout/path).read_bytes()).hexdigest()!=digest:raise SystemExit('Patched files changed; review before proceeding: '+path)
        print('Checked mobile patches already applied');return
    sources={}
    for path,expected in lock['sourceBlobs'].items():
        data=(checkout/path).read_bytes()
        if git_blob(data)!=expected:raise SystemExit('Upstream source differs from reviewed blob: '+path)
        sources[path]=data
    transformed=transform(sources)
    for path,data in transformed.items():(checkout/path).write_bytes(data)
    stamp.write_text(json.dumps({'commit':head,'outputs':{p:hashlib.sha256(b).hexdigest() for p,b in transformed.items()}},indent=2)+'\n')
    print('Applied checked mobile patches: card factory, set registry, human response hook, checkpoint restore, named checkpoint conditions, AI search memory, fast AI search')
if __name__=='__main__':main()
