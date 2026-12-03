package io.magicmobile.xmage;

import io.magicmobile.core.*;
import io.magicmobile.generated.GeneratedCardFactory;
import mage.cards.*;
import mage.cards.decks.Deck;
import mage.abilities.common.CanBeYourCommanderAbility;
import mage.constants.CardType;
import mage.deck.Commander;
import mage.filter.FilterMana;
import mage.util.ManaUtil;
import java.util.*;

/** Resolve printings only from the bundled XMage set catalogue, never caller-supplied Java classes. */
public final class DeckLoader {
    private DeckLoader() {}
    public static Deck load(Map<String,Object> config) {
        Json.onlyKeys(config,Set.of("name","main","commanders","companions","format"));
        String format=Json.optionalString(config,"format","commander");
        if(!format.equals("commander") && !format.equals("draft")) throw new BridgeException("invalid_deck","Unknown deck format");
        Deck d=new Deck();d.setName(Json.optionalString(config,"name","Mobile Commander"));
        loadCards(Json.array(config.get("main")),d.getCards());
        loadCards(Json.array(config.get("commanders")),d.getSideboard());
        if(config.containsKey("companions")) loadCards(Json.array(config.get("companions")),d.getSideboard());
        if(d.getCards().size()+d.getSideboard().size()>2000)
            throw new BridgeException("invalid_deck","Deck exceeds mobile resource limit");
        if(format.equals("draft")) { validateDraft(d); return d; }
        // Upstream handles 100-card/companion/Rulebreaker sizes. Do not duplicate those rules.
        Commander validator=new Commander();
        if(!validator.validate(d)) {
            List<Object> issues=new ArrayList<>();
            for(mage.cards.decks.DeckValidatorError issue:validator.getErrorsList()) {
                issues.add(Json.map("type",issue.getErrorType().name(),"group",issue.getGroup(),
                    "message",issue.getMessage(),"cardName",issue.getCardName()));
            }
            throw new BridgeException("invalid_deck","Deck failed the pinned XMage Commander validator",
                Json.map("validator","Commander","issues",issues));
        }
        return d;
    }
    /**
     * Commander Draft (Commander Legends' limited rules): one commander and at least 59 drafted cards, copies allowed, all
     * within the commander's colour identity. Upstream has no such validator (its Commander checks are fixed at 100 and
     * singleton), so this one keeps to those three rules and reports issues in the Commander validator's shape.
     */
    static void validateDraft(Deck d) {
        List<Object> issues=new ArrayList<>();
        Set<Card> commanders=d.getSideboard();
        if(commanders.size()!=1) issues.add(issue("PRIMARY","Commander","A draft deck has one commander",null));
        FilterMana identity=new FilterMana();
        for(Card commander:commanders) {
            identity.addAll(commander.getColorIdentity());
            boolean eligible=commander.getAbilities().contains(CanBeYourCommanderAbility.getInstance())
                || commander.isLegendary() && commander.hasCardTypeForDeckbuilding(CardType.CREATURE);
            if(!eligible) issues.add(issue("PRIMARY",commander.getName(),"A commander must be a legendary creature",commander.getName()));
        }
        if(d.getCards().size()<59) issues.add(issue("DECK_SIZE","Deck","Must contain at least 60 cards: has "+(d.getCards().size()+commanders.size())+" cards",null));
        Set<String> reported=new HashSet<>();
        for(Card card:d.getCards()) {
            if(!ManaUtil.isColorIdentityCompatible(identity,card.getColorIdentity()) && reported.add(card.getName()))
                issues.add(issue("OTHER",card.getName(),"Outside the commander's colors",card.getName()));
        }
        if(!issues.isEmpty()) throw new BridgeException("invalid_deck","Deck failed the Commander Draft rules",
            Json.map("validator","CommanderDraft","issues",issues));
    }
    private static Map<String,Object> issue(String type,String group,String message,String cardName) {
        return Json.map("type",type,"group",group,"message",message,"cardName",cardName);
    }
    private static void loadCards(List<Object> rows,Set<Card> cards) {
        int total=0;
        for(Object value:rows) {
            Map<String,Object> r=Json.object(value);
            Json.onlyKeys(r,Set.of("count","setCode","collectorNumber","name"));
            long countLong=Json.integer(r.get("count"));
            if(countLong<1 || countLong>2000 || (total+=(int)countLong)>2000)
                throw new BridgeException("invalid_deck","Invalid card count");
            String code=Json.requiredString(r,"setCode"),number=Json.requiredString(r,"collectorNumber");
            List<MobileExpansionSet.Printing> printings=printings(code,number);
            if(printings==null) throw new BridgeException("unknown_printing","Set is not in the compiled catalogue");
            if(printings.size()>1) throw new BridgeException("ambiguous_printing","Collector number is not unique in this set");
            if(printings.isEmpty()) throw new BridgeException("unknown_printing","Collector number is not in the compiled catalogue");
            MobileExpansionSet.Printing selected=printings.get(0);
            if(r.containsKey("name") && !Json.string(r.get("name")).equals(selected.getName()))
                throw new BridgeException("printing_name_mismatch","Requested name does not match the compiled printing");
            CardSetInfo info=selected.setInfo(code);
            for(int i=0;i<(int)countLong;i++) {
                Card c=GeneratedCardFactory.create(selected.getClassName(),info);
                if(c==null) throw new BridgeException("unsupported_card","Compiled printing has no working factory");
                cards.add(c);
            }
        }
    }
    /** A set's printings with this collector number (as its set class lists them), or null for an unknown set. */
    static List<MobileExpansionSet.Printing> printings(String code,String number) {
        ExpansionSet set=Sets.getInstance().get(code);
        return set==null ? null : ((MobileExpansionSet)set).printings(number);
    }
}
