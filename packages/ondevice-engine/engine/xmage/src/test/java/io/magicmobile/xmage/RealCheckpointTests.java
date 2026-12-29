package io.magicmobile.xmage;

import io.magicmobile.core.BridgeException;
import io.magicmobile.core.EngineDiagnostics;
import io.magicmobile.core.EngineService;
import io.magicmobile.core.Json;
import mage.abilities.Ability;
import mage.abilities.common.delayed.ReflexiveTriggeredAbility;
import mage.abilities.effects.Effect;
import mage.abilities.effects.common.CreateTokenCopyTargetEffect;
import mage.abilities.effects.common.CreateTokenEffect;
import mage.abilities.effects.common.GainLifeEffect;
import mage.abilities.effects.common.TargetPlayerGainControlTargetPermanentEffect;
import mage.cards.Card;
import mage.constants.Zone;
import mage.game.Game;
import mage.game.command.CommandObject;
import mage.game.events.TableEvent;
import mage.game.permanent.Permanent;
import mage.game.permanent.token.SoldierToken;
import mage.game.stack.StackObject;
import mage.players.Player;
import mage.target.targetpointer.FixedTarget;
import mage.util.RandomUtil;
import java.io.*;
import java.lang.reflect.Field;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.stream.Collectors;
import java.util.zip.GZIPOutputStream;

/**
 * Save/resume through the production engine API on the real JVM engine (not native, not a phone).
 * Every restore runs in a fresh child JVM, as after process death. Human answers come from a
 * simple fixture policy; AI seats are upstream MAD.
 *
 * RealCheckpointTests WORK_DIR TOKEN_TRIUMPH CHAOS_INCARNATE FIRST_FLIGHT ISAMARU YARGLE ADELINE FEATURES SERIALIZATION_CONFIG
 * (resolved deck JSON files and NativeReflectionExporter's serialization-config.json for these
 * classes; see scripts/test_real_engine.sh)
 */
public final class RealCheckpointTests {
    private static final String HUMAN="human";
    private static Path work;
    private static final List<Long> writeMillis=new ArrayList<>(), writeBytes=new ArrayList<>();
    /** Every class a checkpoint stream wrote or read in this process (Checkpoints.classObserver). */
    private static final Set<String> streamClasses=ConcurrentHashMap.newKeySet();

    public static void main(String[] args) throws Exception {
        Checkpoints.classObserver=type->streamClasses.add(type.getName());
        if(args.length>0 && args[0].equals("child")) { child(args); return; }
        work=Path.of(args[0]).toAbsolutePath();Files.createDirectories(work);
        Map<String,Object> tokens=deck(args[1]),chaos=deck(args[2]),flight=deck(args[3]);
        Map<String,Object> isamaru=deck(args[4]),yargle=deck(args[5]),adeline=deck(args[6]),features=deck(args[7]);
        Path serializationConfig=Path.of(args[8]);
        check(Files.isRegularFile(serializationConfig),"serialization-config.json from NativeReflectionExporter: "+serializationConfig);
        long start=System.nanoTime();
        rejections(isamaru,yargle);
        onDemand(isamaru,yargle);
        randomContinuity(isamaru,yargle);
        // One AI: bundled precons (Token Triumph human vs Chaos Incarnate MAD) at several turns.
        scenario("solo-1ai-precons",tokens,List.of(chaos),new int[]{3,5,7},Set.of(),0,true,18);
        // Three AIs: four seats, every library order and hidden hand in one checkpoint.
        scenario("solo-3ai",flight,List.of(isamaru,yargle,adeline),new int[]{2,5},Set.of(),0,true,30);
        // Three precon AIs (tokens, Path/Swords/Banishing Light exile, Hate Mirage copies, stolen
        // creatures) against cheap token/exile/copy/control fixture spells: checkpoints are also
        // taken the first time each of these is on the board. Whatever play has not produced by
        // turn 10 is put on the board through upstream rules code (see place), so every run
        // restores all of them.
        scenario("solo-3ai-precons-features",features,List.of(chaos,flight,tokens),new int[]{3},
            Set.of("tokens","exile","copies","controlChanged","stack"),10,true,30);
        System.out.println("ELAPSED total "+TimeUnit.NANOSECONDS.toSeconds(System.nanoTime()-start)+"s");
        System.out.println("CHECKPOINT-WRITES count="+writeMillis.size()+" "+stats("writeMs",writeMillis)+" "+stats("bytes",writeBytes));
        nativeMetadataCoversStreams(serializationConfig);
        System.out.println("PASS real-JVM save/resume: fresh-process restores, rejections and RNG continuity (not native, not iOS)");
    }

    // ---- Native metadata -------------------------------------------------------------------

    private static final java.util.regex.Pattern CONFIG_NAME=java.util.regex.Pattern.compile("\"name\"\\s*:\\s*\"([^\"]+)\"");
    private static final Set<String> PRIMITIVES=Set.of("boolean","byte","char","short","int","long","float","double","void");

    /**
     * A native image reads a stream class only through Class.forName, which knows just the classes
     * CheckpointSerializationFeature registers from serialization-config.json; JVM runs never see
     * a missing one (the device self-test first failed on [Ljava.lang.Enum; from EnumSet's proxy).
     * So every class this run's checkpoints wrote or read (the self-test, the named conditions,
     * all scenarios and their fresh-process restores, which save again on request) must be listed:
     * superclass, array, enum and Class-object descriptors, JDK serialization proxies and
     * readResolve results. Only primitives, which ObjectInputStream resolves itself, are exempt.
     * The file is read the way the feature reads it.
     */
    private static void nativeMetadataCoversStreams(Path config) throws IOException {
        String json=Files.readString(config);
        check(json.matches("(?s).*\"lambdaCapturingTypes\"\\s*:\\s*\\[\\s*\\].*"),"exporter file has no lambda capturing types");
        Set<String> listed=new HashSet<>();
        java.util.regex.Matcher matcher=CONFIG_NAME.matcher(json);
        while(matcher.find()) listed.add(matcher.group(1));
        Set<String> used=new TreeSet<>(streamClasses);
        used.removeAll(PRIMITIVES);
        // Guards against a vacuous pass: the observer saw real game streams and the self-test.
        check(used.size()>500 && used.contains(Checkpoints.Payload.class.getName()) && used.contains("[Ljava.lang.Enum;")
            && used.contains("java.util.EnumSet$SerializationProxy") && used.contains("java.util.RegularEnumSet"),
            "stream class observer saw the checkpoints: "+used.size()+" classes");
        Set<String> missing=new TreeSet<>(used);missing.removeAll(listed);
        List<String> arrays=used.stream().filter(n->n.startsWith("[")).collect(Collectors.toList());
        List<String> jdk=used.stream().filter(n->n.startsWith("java.")).collect(Collectors.toList());
        System.out.println("NATIVE-METADATA stream classes="+used.size()+" listed="+listed.size()+" arrays="+arrays+" jdk="+jdk);
        check(missing.isEmpty(),"serialization-config.json lacks "+missing.size()+" classes that checkpoints write or read"
            +" (a native image could not resolve them): "+missing);
        System.out.println("PASS native checkpoint metadata: all "+used.size()+" classes written or read by every checkpoint stream"
            +" in this run, and its restore processes, are in serialization-config.json");
    }

    // ---- Rejections ------------------------------------------------------------------------

    private static void rejections(Map<String,Object> humanDeck,Map<String,Object> aiDeck) throws Exception {
        XmageEngine engine=new XmageEngine("jvm-checkpoint-test");
        try {
            check(Boolean.TRUE.equals(engine.capabilities().get("saveResume")),"JVM build reports saveResume");
            check(Boolean.FALSE.equals(engine.capabilities().get("hostMigration")),"host migration unchanged");
            Path dir=Files.createDirectories(work.resolve("rejections"));
            Path file=dir.resolve("game.ckpt");
            Map<String,Object> two=Json.map("seats",List.of(seat("h1","human",humanDeck,null),seat("h2","human",aiDeck,null),
                seat("ai","ai",aiDeck,1)),"checkpoint",Json.map("path",file.toString()));
            expect("invalid_configuration",()->engine.create(two));
            expect("invalid_configuration",()->engine.create(solo(humanDeck,aiDeck,"relative/game.ckpt")));
            expect("invalid_configuration",()->engine.create(solo(humanDeck,aiDeck,dir.resolve("missing/game.ckpt").toString())));
            Map<String,Object> extra=solo(humanDeck,aiDeck,file.toString());
            Json.object(extra.get("checkpoint")).put("keep",true);
            expect("invalid_configuration",()->engine.create(extra));
            expect("invalid_request",()->engine.restore(Json.map("path","relative.ckpt")));
            expect("checkpoint_corrupt",()->engine.restore(Json.map("path",dir.resolve("absent.ckpt").toString())));
            check(threads("GAME mobile-")==0,"rejected configurations start no game");

            // A real checkpoint, saved on request, then every damaged variant of it.
            String id=Json.requiredString(engine.create(solo(humanDeck,aiDeck,file.toString())),"matchId");
            expect("invalid_request",()->engine.checkpoint(id,1001));
            expect("invalid_request",()->engine.checkpoint(id,-1));
            expect("unknown_match",()->engine.checkpoint("missing",0));
            expect("unknown_match",()->engine.cancelCheckpoint("missing"));
            Driver driver=new Driver(engine,id,false);
            Map<String,Object> saved=driver.untilSaved(1,60);
            check(!Json.write(saved).contains(file.toString()),"polls never carry the checkpoint path or payload");
            check(Json.object(saved.get("checkpoint")).keySet().equals(Set.of("sequence","savedAtMillis","turn","bytes","writeMillis")),
                "poll checkpoint info is metadata only");
            byte[] valid=Files.readAllBytes(file);
            expect("match_limit",()->engine.restore(Json.map("path",file.toString())));
            // A failed write never ends or blocks the game, and is the request's answer.
            Path moved=dir.resolveSibling("rejections-away");
            Files.move(dir,moved);
            driver.answer(saved);
            Driver.Request attempt=driver.requestAtPriority(0,60);
            check("failed".equals(attempt.result()) && "checkpoint_write_failed".equals(Json.object(attempt.reply.get("checkpointFailure")).get("code")),
                "a failed write answers the request: "+attempt.reply);
            Map<String,Object> failed=attempt.state;
            check(Json.object(failed.get("checkpointFailure")).equals(Json.object(attempt.reply.get("checkpointFailure"))),"write failure reported in polls");
            check(String.valueOf(EngineDiagnostics.read().get("report")).contains("checkpoint-write"),"write failure kept in diagnostics");
            check("running".equals(failed.get("phase")) && failed.get("prompt")!=null,"game continues after a failed write");
            Files.move(moved,dir);
            long before=Json.integer(Json.object(failed.get("checkpoint")).get("sequence"));
            driver.answer(failed);
            Map<String,Object> recovered=driver.untilSaved(0,60);
            check(!recovered.containsKey("checkpointFailure"),"a successful write clears the failure");
            check(Json.integer(Json.object(recovered.get("checkpoint")).get("sequence"))==before+1,"the next requested save writes again");
            engine.destroy(id);
            expect("unknown_match",()->engine.checkpoint(id,0));
            EngineDiagnostics.clear();

            Path good=dir.resolve("good.ckpt");Files.write(good,valid);
            Map<String,Object> header=header(valid);
            for(Map.Entry<String,Object> change:List.<Map.Entry<String,Object>>of(Map.entry("upstream","0000000000000000000000000000000000000000"),
                    Map.entry("catalogueHash","0".repeat(64)),Map.entry("engineBuild","sha256:"+"0".repeat(64)),
                    Map.entry("protocol",(Object)2L),Map.entry("format",(Object)2L))) {
                Map<String,Object> changed=new LinkedHashMap<>(header);changed.put(change.getKey(),change.getValue());
                Path bad=dir.resolve("header-"+change.getKey()+".ckpt");Files.write(bad,withHeader(valid,changed,payload(valid)));
                expect("checkpoint_incompatible",()->engine.restore(Json.map("path",bad.toString())));
            }
            byte[] format=valid.clone();format[8]=0;format[9]=2;
            expect("checkpoint_incompatible",()->restore(engine,dir,"format.ckpt",format));
            byte[] flipped=valid.clone();flipped[flipped.length-40]^=0x5a;
            expect("checkpoint_corrupt",()->restore(engine,dir,"sha.ckpt",flipped));
            expect("checkpoint_corrupt",()->restore(engine,dir,"truncated.ckpt",Arrays.copyOf(valid,valid.length*3/5)));
            expect("checkpoint_corrupt",()->restore(engine,dir,"header-cut.ckpt",Arrays.copyOf(valid,20)));
            expect("checkpoint_corrupt",()->restore(engine,dir,"empty.ckpt",new byte[0]));
            byte[] longer=Arrays.copyOf(valid,valid.length+1);
            expect("checkpoint_corrupt",()->restore(engine,dir,"trailing.ckpt",longer));
            // Filter: a class outside the allowlist is refused before it is constructed.
            byte[] file0=gzipSerialized(new java.io.File("/etc/hosts"));
            expect("checkpoint_corrupt",()->restore(engine,dir,"filter.ckpt",withHeader(valid,header,file0)));
            check(String.valueOf(EngineDiagnostics.read().get("report")).contains("filter"),"filter rejection is the recorded cause");
            byte[] map0=gzipSerialized(new HashMap<>(Map.of("a",1)));
            expect("checkpoint_corrupt",()->restore(engine,dir,"wrong-root.ckpt",withHeader(valid,header,map0)));
            try { Checkpoints.serialize(new java.io.File("x"));throw new AssertionError("writer must refuse a disallowed class"); }
            catch(InvalidClassException expected) { check("java.io.File".equals(expected.classname),"writer names the refused class: "+expected); }
            namedConditions();
            // No serializable lambda is written or read, even one the engine could resolve.
            mage.abilities.condition.Condition lambda=(g,s)->true; // Condition is Serializable
            try { Checkpoints.serialize(lambda);throw new AssertionError("writer must refuse a serializable lambda"); }
            catch(InvalidClassException expected) {
                check("java.lang.invoke.SerializedLambda".equals(expected.classname),"lambda refused as SerializedLambda: "+expected);
            }
            byte[] lambda0=gzipSerialized(lambda);
            expect("checkpoint_corrupt",()->restore(engine,dir,"lambda.ckpt",withHeader(valid,header,lambda0)));
            check(threads("GAME mobile-")==0 && threads("CALL mobile-")==0,"failed restores leave no running threads");
            // No partial match remains: a valid restore is still accepted.
            Map<String,Object> restored=engine.restore(Json.map("path",good.toString()));
            check(restored.keySet().containsAll(Set.of("matchId","seats","engine","restored")),"restore returns the create shape plus restored");
            check(restored.get("matchId").equals(id),"restored match keeps its identity");
            engine.destroy(Json.requiredString(restored,"matchId"));
            EngineDiagnostics.clear();
            System.out.println("PASS checkpoint rejections: one-human rule, paths, header identity, format, SHA-256, truncation,"
                +" filter, serializable lambda (both ways), wrong root, wait bounds, failed write answers the request and keeps playing,"
                +" no partial match or threads");
        } finally { engine.close(); }
        // Core boundary: the operation is reachable through the JSON API.
        try(EngineService service=new EngineService(new XmageEngine("jvm-checkpoint-service"))) {
            String reply=service.request("{\"protocol\":1,\"op\":\"restore\",\"checkpoint\":{\"path\":\""+work.resolve("none.ckpt")+"\"}}");
            check(reply.contains("checkpoint_corrupt"),"restore op through EngineService: "+reply);
        }
    }
    /**
     * Upstream classes that kept Serializable Condition/Predicate lambdas (listed by
     * NativeReflectionExporter at 4825513) and the named singleton prepare_upstream.py gives each.
     * Cards whose abilities, filters or targets hold one round-trip through the production writer,
     * which refuses SerializedLambda, and keep the same condition object.
     */
    @SuppressWarnings({"unchecked","rawtypes"})
    private static void namedConditions() throws Exception {
        String[][] named={
            {"mage.abilities.keyword.ReconfigureUnattachAbility","AttachedToCreatureCondition"},
            {"mage.cards.a.ArcaneBombardment","mage.cards.a.ArcaneBombardmentWatcher$FirstSpellPredicate"},
            {"mage.cards.c.CaptainNghathrod","mage.cards.c.CaptainNghathrodWatcher$MilledThisTurnPredicate"},
            {"mage.cards.f.ForTheAncestorsEffect","NoCardPredicate"},
            {"mage.cards.h.HotheadedGiant","mage.cards.h.HotheadedGiantWatcher$NoOtherRedSpellCondition"},
            {"mage.cards.l.LeylineImmersionConditionalMana","LeylineImmersionSpellCondition"},
            {"mage.cards.m.MaarikaBrutalGladiator","mage.cards.m.MaarikaBrutalGladiatorWatcher$ExcessDamagePredicate"},
            {"mage.cards.n.NeyaliSunsVanguardEffect","mage.cards.n.NeyaliSunsVanguardWatcher$AttackedWithTokenCondition"},
            {"mage.cards.s.SailorsBaneValue","AdventurePredicate"},
            {"mage.cards.s.ShaileDeanOfRadiance","ControlNotChangedPredicate"},
            {"mage.cards.s.SurgeEngineAbility","BlueSourceCondition"},
            {"mage.cards.s.SwordswornCavalier","mage.cards.s.SwordswornCavalierWatcher$AnotherKnightEnteredCondition"},
            {"mage.cards.t.TalarasBattalion","mage.cards.t.TalarasBattalionWatcher$CastAnotherGreenSpellCondition"}};
        for(String[] pair:named) {
            Class<?> host=Class.forName(pair[0]);
            for(java.lang.reflect.Method m:host.getDeclaredMethods())
                check(!m.getName().equals("$deserializeLambda$"),host.getName()+" still has a serializable lambda");
            Object instance=Enum.valueOf((Class)Class.forName(pair[1].contains(".")?pair[1]:pair[0]+"$"+pair[1]),"instance");
            check(instance instanceof mage.abilities.condition.Condition || instance instanceof mage.filter.predicate.Predicate,
                "named singleton implements the upstream interface: "+instance.getClass().getName());
            check(Checkpoints.deserialize(Checkpoints.serialize(instance))==instance,"named singleton restores itself: "+pair[1]);
        }
        // Cards built by upstream constructors, holding the named conditions in abilities, filters and targets.
        Map<Class<?>,String> cards=new LinkedHashMap<>();
        cards.put(mage.cards.c.ChainflailCentipede.class,"Chainflail Centipede");cards.put(mage.cards.a.ArcaneBombardment.class,"Arcane Bombardment");
        cards.put(mage.cards.c.CaptainNghathrod.class,"Captain N'ghathrod");cards.put(mage.cards.h.HotheadedGiant.class,"Hotheaded Giant");
        cards.put(mage.cards.m.MaarikaBrutalGladiator.class,"Maarika, Brutal Gladiator");cards.put(mage.cards.s.SailorsBane.class,"Sailor's Bane");
        cards.put(mage.cards.s.ShaileDeanOfRadiance.class,"Shaile, Dean of Radiance");cards.put(mage.cards.s.SurgeEngine.class,"Surge Engine");
        cards.put(mage.cards.s.SwordswornCavalier.class,"Swordsworn Cavalier");cards.put(mage.cards.t.TalarasBattalion.class,"Talara's Battalion");
        cards.put(mage.cards.n.NeyaliSunsVanguard.class,"Neyali, Suns' Vanguard");cards.put(mage.cards.l.LeylineImmersion.class,"Leyline Immersion");
        cards.put(mage.cards.f.ForTheAncestors.class,"For the Ancestors");
        for(Map.Entry<Class<?>,String> entry:cards.entrySet()) {
            Card card=(Card)entry.getKey().getConstructor(UUID.class,mage.cards.CardSetInfo.class).newInstance(UUID.randomUUID(),
                new mage.cards.CardSetInfo(entry.getValue(),"TST","1",mage.constants.Rarity.RARE));
            Card read=(Card)Checkpoints.deserialize(Checkpoints.serialize(card));
            check(read.getId().equals(card.getId()) && read.getAbilities().size()==card.getAbilities().size()
                && read.getRules().equals(card.getRules()),"card with named conditions round-trips: "+entry.getValue());
        }
        Card centipede=(Card)Checkpoints.deserialize(Checkpoints.serialize(new mage.cards.c.ChainflailCentipede(UUID.randomUUID(),
            new mage.cards.CardSetInfo("Chainflail Centipede","NEO","135",mage.constants.Rarity.COMMON))));
        Field condition=mage.abilities.ActivatedAbilityImpl.class.getDeclaredField("condition");
        condition.setAccessible(true);
        boolean unattach=false;
        for(Ability ability:centipede.getAbilities())
            if(ability.getClass().getName().equals("mage.abilities.keyword.ReconfigureUnattachAbility"))
                unattach=condition.get(ability)==Enum.valueOf((Class)Class.forName(
                    "mage.abilities.keyword.ReconfigureUnattachAbility$AttachedToCreatureCondition"),"instance");
        check(unattach,"Reconfigure's unattach condition is the named singleton after a restore");
        // Leyline Immersion's conditional mana is made when the mana ability resolves.
        java.lang.reflect.Constructor<?> leyline=Class.forName("mage.cards.l.LeylineImmersionConditionalMana").getConstructor(mage.Mana.class);
        leyline.setAccessible(true);
        mage.ConditionalMana mana=(mage.ConditionalMana)leyline.newInstance(mage.Mana.GreenMana(5));
        mage.ConditionalMana manaRead=(mage.ConditionalMana)Checkpoints.deserialize(Checkpoints.serialize(mana));
        check(manaRead.equals(mana) && manaRead.getConditionString().equals("[{LeylineImmersionSpellCondition}]"),
            "Leyline Immersion mana keeps its condition: "+manaRead.getConditionString());
        System.out.println("PASS named checkpoint conditions: "+named.length+" upstream classes without serializable lambdas, "
            +cards.size()+" cards round-trip through the writer that refuses SerializedLambda");
    }
    private static Object restore(XmageEngine engine,Path dir,String name,byte[] bytes) {
        try { Path path=dir.resolve(name);Files.write(path,bytes);return engine.restore(Json.map("path",path.toString())); }
        catch(IOException e) { throw new UncheckedIOException(e); }
    }

    // ---- Saves on request ------------------------------------------------------------------

    /**
     * The engine writes only when asked (docs/PROTOCOL.md): nothing while playing; a request at a
     * parked priority decision saves it once; a request at a question that is not a priority
     * decision waits for the player; a request made while the engine works on the AI's turn is
     * written at the human's next priority decision; cancel clears a request; ended matches and
     * matches without a checkpoint path say so; and both ops work through the JSON API. The human
     * only passes, so every priority decision is the first question of its priority() call.
     */
    private static void onDemand(Map<String,Object> humanDeck,Map<String,Object> aiDeck) throws Exception {
        Path dir=Files.createDirectories(work.resolve("on-demand"));
        Path file=dir.resolve("game.ckpt"),temporary=dir.resolve("game.ckpt.tmp");
        XmageEngine engine=new XmageEngine("jvm-checkpoint-on-demand");
        String waitingFor;
        try {
            check(Boolean.TRUE.equals(engine.capabilities().get("checkpointOnDemand")),"JVM build reports checkpointOnDemand");
            String id=Json.requiredString(engine.create(solo(humanDeck,aiDeck,file.toString())),"matchId");
            Driver driver=new Driver(engine,id,false);
            // The opening question (mulligan or starting player) is not a priority decision: a request
            // waits for the player's answer for the whole wait, and cancel clears it.
            Map<String,Object> opening=driver.untilPrompt(60);
            check(!Driver.isPriority(Json.object(opening.get("prompt"))),"the game opens with a setup question: "+Json.object(opening.get("prompt")).get("kind"));
            long started=System.nanoTime();
            Map<String,Object> waiting=driver.save(1000);
            long waited=TimeUnit.NANOSECONDS.toMillis(System.nanoTime()-started);
            check(waiting.equals(Map.of("state","pending","waitingFor","player")),"a setup question waits for the player: "+waiting);
            check(waited>=900,"a pending request waits up to waitMillis: "+waited+" ms");
            driver.cancel();
            // No write without a request (the Driver fails on any write it did not ask for).
            int decisions=0;Set<Boolean> turnsSeen=new HashSet<>();
            Map<String,Object> parked;
            while(true) {
                Map<String,Object> state=driver.untilPrompt(120);
                check("running".equals(state.get("phase")),"game running before turn 3: "+state.get("phase"));
                if(Driver.isPriority(Json.object(state.get("prompt")))) {
                    decisions++;turnsSeen.add(aiTurn(state));
                    if(Driver.turn(state)>=3) {parked=state;break;}
                }
                driver.answer(state);
            }
            check(decisions>=4,"several priority decisions before turn 3: "+decisions);
            System.out.println("ON-DEMAND no write through "+decisions+" priority decisions (on the AI's turn: "+turnsSeen.contains(true)+")");
            check(parked.get("checkpoint")==null && !Files.exists(file) && !Files.exists(temporary),
                "no checkpoint written without a request after "+decisions+" priority decisions");
            // A request at the parked priority decision is written by the GAME thread while it waits.
            Map<String,Object> reply=driver.save(1000);
            check("saved".equals(reply.get("state")),"a parked priority decision is saved: "+reply);
            Map<String,Object> info=Json.object(reply.get("checkpoint"));
            check(Json.integer(info.get("sequence"))==1 && Json.integer(info.get("turn"))==Driver.turn(parked)
                && Json.integer(info.get("bytes"))==Files.size(file) && !Files.exists(temporary),"saved file matches the reply: "+info);
            check(Json.integer(header(Files.readAllBytes(file)).get("sequence"))==1,"file header sequence 1");
            check(Json.object(driver.poll().get("checkpoint")).equals(info),"polls report the saved checkpoint");
            // The same safe point is never rewritten: a second request answers at once.
            byte[] bytes=Files.readAllBytes(file);
            java.nio.file.attribute.FileTime modified=Files.getLastModifiedTime(file);
            started=System.nanoTime();
            check(driver.save(1000).equals(reply),"a saved safe point answers saved again without writing");
            check(TimeUnit.NANOSECONDS.toMillis(System.nanoTime()-started)<500,"an already saved decision answers at once");
            check(Arrays.equals(bytes,Files.readAllBytes(file)) && modified.equals(Files.getLastModifiedTime(file)),"the file was not rewritten");
            driver.cancel(); // harmless with nothing armed
            // A request made while the engine works on the AI's turn (no human question open) stays
            // armed and is written at the human's next priority decision, before it is published.
            driver.answer(parked);
            long deadline=System.nanoTime()+TimeUnit.SECONDS.toNanos(180);
            waitingFor=null;
            while(waitingFor==null) {
                check(System.nanoTime()<deadline,"the engine never worked on the AI's turn without a human question"+driver.diagnostics());
                Map<String,Object> state=driver.poll();
                check("running".equals(state.get("phase")),"game running: "+state.get("phase"));
                Map<String,Object> prompt=state.get("prompt")==null?null:Json.object(state.get("prompt"));
                // No question at all: the last answer was consumed and the next is not published yet.
                if(prompt==null && aiTurn(state)) {
                    Map<String,Object> armed=driver.save(0);
                    check("pending".equals(armed.get("state")),"a request while the engine works is pending: "+armed);
                    if("engine".equals(armed.get("waitingFor"))) waitingFor="engine";
                    else driver.cancel(); // a setup-style question was published in between: try again later
                } else if(prompt!=null && !Boolean.TRUE.equals(prompt.get("submitted"))) driver.answer(state);
                else Thread.sleep(2);
            }
            Map<String,Object> next;
            while(true) {
                next=driver.untilPrompt(120);
                check("running".equals(next.get("phase")),"game running: "+next.get("phase"));
                Map<String,Object> prompt=Json.object(next.get("prompt"));
                if(Driver.isPriority(prompt)) {
                    // Written before this decision is published, or (armed just as it was being
                    // published) by the GAME thread while it waits: either way at this decision.
                    for(long until=System.nanoTime()+TimeUnit.SECONDS.toNanos(2);driver.armed && System.nanoTime()<until;Thread.sleep(5)) next=driver.poll();
                    check(!driver.armed && driver.lastSequence==2 && prompt.get("promptId").equals(Json.object(next.get("prompt")).get("promptId")),
                        "the armed request is written at the human's next priority decision: sequence "+driver.lastSequence);
                    break;
                }
                check(driver.lastSequence==1,"nothing is written at a question that is not a priority decision");
                driver.answer(next);
            }
            check(Json.integer(header(Files.readAllBytes(file)).get("sequence"))==2,"file header sequence 2");
            check(driver.save(0).get("state").equals("saved"),"that decision is saved");
            // An ended match answers over; cancel stays harmless.
            engine.concede(id,HUMAN);
            Map<String,Object> ended=driver.untilFinished(120);
            check("ended".equals(ended.get("phase")),"conceding ends a one-on-one game: "+ended.get("phase"));
            check(driver.save(1000).equals(Map.of("state","over")),"an ended match answers over");
            driver.cancel();
            check(Json.integer(header(Files.readAllBytes(file)).get("sequence"))==2,"nothing written after the end");
            engine.destroy(id);
            // A match without a checkpoint path cannot save.
            String table=Json.requiredString(engine.create(Json.map("seats",List.of(seat(HUMAN,"Human",humanDeck,null),seat("ai","AI",aiDeck,1)))),"matchId");
            expect("checkpoint_unavailable",()->engine.checkpoint(table,0));
            check(engine.cancelCheckpoint(table).equals(Map.of("cancelled",true)),"cancel is harmless without a checkpoint path");
            engine.destroy(table);
        } finally { engine.close(); }
        // The JSON API: capability, both ops, bounds, and a destroyed match.
        try(EngineService service=new EngineService(new XmageEngine("jvm-checkpoint-service"))) {
            Map<String,Object> capabilities=Json.object(Json.parseObject(service.request("{\"protocol\":1,\"op\":\"capabilities\"}")).get("result"));
            check(Boolean.TRUE.equals(capabilities.get("checkpointOnDemand")) && Boolean.TRUE.equals(capabilities.get("saveResume")),"capabilities advertise checkpointOnDemand");
            Path served=dir.resolve("service.ckpt");
            Map<String,Object> created=Json.parseObject(service.request(Json.write(Json.map("protocol",1L,"op","create",
                "configuration",solo(humanDeck,aiDeck,served.toString())))));
            check(Boolean.TRUE.equals(created.get("ok")),"create through EngineService: "+created);
            String id=Json.requiredString(Json.object(created.get("result")),"matchId");
            String request="{\"protocol\":1,\"op\":\"checkpoint\",\"matchId\":\""+id+"\",\"waitMillis\":";
            Map<String,Object> reply=Json.parseObject(service.request(request+"0}"));
            check(Boolean.TRUE.equals(reply.get("ok")) && "pending".equals(Json.object(reply.get("result")).get("state")),"checkpoint op through EngineService: "+reply);
            check(service.request(request+"1001}").contains("invalid_request"),"waitMillis above 1000 is refused");
            check(service.request("{\"protocol\":1,\"op\":\"cancelCheckpoint\",\"matchId\":\""+id+"\"}").contains("\"cancelled\":true"),
                "cancelCheckpoint op through EngineService");
            check(service.request("{\"protocol\":1,\"op\":\"destroy\",\"matchId\":\""+id+"\"}").contains("\"ok\":true"),"destroy");
            check(service.request(request+"0}").contains("unknown_match"),"a destroyed match is unknown");
            check(!Files.exists(served),"nothing was written for the cancelled request");
        }
        System.out.println("PASS saves on request: none without a request, parked priority decision saved once, setup question"
            +" pending(player) for the whole wait, request during the AI's turn pending("+waitingFor+") and written at the"
            +" human's next priority decision, cancel, over after the end, checkpoint_unavailable without a path, JSON ops");
    }
    private static boolean aiTurn(Map<String,Object> state) {
        Map<String,Object> snapshot=state.get("snapshot")==null?Map.of():Json.object(state.get("snapshot"));
        Map<String,Object> view=snapshot.isEmpty()?Map.of():Json.object(snapshot.get("gameView"));
        return view.get("activePlayerId")!=null && !view.get("activePlayerId").equals(snapshot.get("enginePlayerId"));
    }

    // ---- RNG continuity --------------------------------------------------------------------

    private static void randomContinuity(Map<String,Object> humanDeck,Map<String,Object> aiDeck) throws Exception {
        Path dir=Files.createDirectories(work.resolve("rng"));
        Path file=dir.resolve("game.ckpt"),copy=dir.resolve("saved.ckpt");
        XmageEngine engine=new XmageEngine("jvm-checkpoint-rng");
        List<Long> drawn=new ArrayList<>();
        try {
            String id=Json.requiredString(engine.create(solo(humanDeck,aiDeck,file.toString())),"matchId");
            // The human goes first, so no AI search has started: only the waiting GAME thread owns the RNG.
            new Driver(engine,id,false).untilSaved(1,60);
            Files.copy(file,copy);
            // The match's seeded stream (GameRandom) serves only its GAME thread, parked here at the
            // human's question; lend it to this thread to read the next draws.
            ((GameRandom)RandomUtil.getRandom()).bind(Thread.currentThread(),null);
            for(int i=0;i<64;i++) drawn.add(RandomUtil.nextInt()&0xffffffffL);
            engine.destroy(id);
        } finally { engine.close(); }
        Path expected=dir.resolve("expected-draws.txt");
        Files.writeString(expected,drawn.stream().map(String::valueOf).collect(Collectors.joining(",")));
        Map<String,Object> result=runChild("rng",copy,expected,"rng",0);
        check(Boolean.TRUE.equals(result.get("drawsMatch")),"restored RNG continues exactly: "+result);
        System.out.println("PASS RNG continuity: 64 draws after restore in a fresh JVM equal the saved process's next draws");
    }

    // ---- Games -----------------------------------------------------------------------------

    /**
     * Checkpoints at the first fresh priority decision at or after each turn, then (for each wanted
     * board feature) at the first one where it is present; each is restored in a fresh JVM. From
     * turn placeFromTurn on (0: never), features play has not produced are placed on the live
     * game at a checkpointed decision, and the re-asked decision (the next checkpoint) is saved.
     */
    private static void scenario(String name,Map<String,Object> humanDeck,List<Map<String,Object>> aiDecks,int[] turns,
                                 Set<String> wanted,int placeFromTurn,boolean active,int promptsAfterRestore) throws Exception {
        long started=System.nanoTime();
        Path dir=Files.createDirectories(work.resolve(name));
        Path file=dir.resolve("game.ckpt");
        List<Object> seats=new ArrayList<>();seats.add(seat(HUMAN,"Human",humanDeck,null));
        for(int i=0;i<aiDecks.size();i++) seats.add(seat("ai"+(i+1),"AI "+(i+1),aiDecks.get(i),1));
        List<Path> saved=new ArrayList<>();List<Map<String,Object>> savedInfo=new ArrayList<>();
        List<Integer> targets=new ArrayList<>();for(int turn:turns) targets.add(turn);
        Set<String> missing=new TreeSet<>(wanted),natural=new TreeSet<>(),placed=new TreeSet<>();
        long deadline=System.nanoTime()+TimeUnit.SECONDS.toNanos(600);
        // A game that ends before the turn targets (or before placement) is replaced by a new one
        // (at most three). Every checkpoint taken is restored and checked either way.
        for(int attempt=1;attempt<=3 && (!targets.isEmpty() || !missing.isEmpty());attempt++) {
        XmageEngine engine=new XmageEngine("jvm-checkpoint-"+name);
        try {
            String id=Json.requiredString(engine.create(Json.map("seats",seats,"checkpoint",Json.map("path",file.toString()))),"matchId");
            Game game=game(engine,id);
            AtomicInteger errors=new AtomicInteger();
            game.addTableEventListener(e->{if(e.getEventType()==TableEvent.EventType.ERROR)errors.incrementAndGet();});
            Driver driver=new Driver(engine,id,active);
            Set<String> placing=Set.of(); // placed at the previous decision, so on this checkpoint
            long placedAt=-1;int placements=0;
            while(!targets.isEmpty() || !missing.isEmpty()) {
                check(System.nanoTime()<deadline,name+": features never on the board at a checkpoint: "+missing+driver.diagnostics());
                Map<String,Object> state=driver.untilSaved(targets.isEmpty()?0:targets.get(0),240);
                if(!"running".equals(state.get("phase"))) {
                    check(targets.isEmpty(),name+": game ended before turns "+targets+driver.diagnostics());
                    System.out.println("GAME-ENDED "+name+" attempt "+attempt+" at turn "+game.getTurnNum()+"; still missing "+missing);
                    break;
                }
                Map<String,Object> info=Json.object(state.get("checkpoint"));
                long turn=Json.integer(info.get("turn"));
                // A placement is saved by the re-asked decision itself, never by a later one.
                check(placing.isEmpty() || Json.integer(info.get("sequence"))==placedAt+1,
                    name+": placed "+placing+" but the next checkpoint was not the re-asked decision: "+info+driver.diagnostics());
                Map<String,Object> board=features(game);
                Set<String> present=new TreeSet<>();
                for(String feature:missing) if(Json.integer(board.get(feature))>0) present.add(feature);
                Set<String> placedHere=new TreeSet<>(present),naturalHere=new TreeSet<>(present);
                placedHere.retainAll(placing);naturalHere.removeAll(placing);
                placing=Set.of();
                boolean target=!targets.isEmpty();
                if(target) targets.remove(0);
                if(target || !present.isEmpty()) {
                    missing.removeAll(present);natural.addAll(naturalHere);placed.addAll(placedHere);
                    int index=saved.size();
                    Path copy=dir.resolve("saved-"+index+".ckpt");Files.copy(file,copy,StandardCopyOption.REPLACE_EXISTING);
                    Map<String,Object> prompt=Json.object(state.get("prompt"));
                    Map<String,Object> expected=Json.map("fingerprint",fingerprint(game),"kind",prompt.get("kind"),
                        "message",Json.object(prompt.get("payload")).get("message"),"selectMode",Json.object(prompt.get("payload")).get("selectMode"),
                        "features",board,"sequence",info.get("sequence"),"turn",info.get("turn"),
                        // Placed features change the live game outside any decision, so its record cannot replay.
                        "placedBefore",placements>0);
                    Files.writeString(dir.resolve("expected-"+index+".json"),Json.write(expected));
                    saved.add(copy);savedInfo.add(expected);
                    System.out.println("CHECKPOINT "+name+" #"+index+" turn="+info.get("turn")+" seq="+info.get("sequence")
                        +" bytes="+info.get("bytes")+" writeMs="+info.get("writeMillis")+" features="+board
                        +(wanted.isEmpty()?"":" natural="+naturalHere+" placed="+placedHere));
                }
                if(!missing.isEmpty() && placeFromTurn>0 && turn>=placeFromTurn) {
                    check(++placements<=3,name+": placed features "+missing+" left the board before the next checkpoint"+driver.diagnostics());
                    placing=place(game,missing,name,turn,Json.integer(info.get("sequence")));
                    placedAt=Json.integer(info.get("sequence"));
                    driver.reask(state);
                } else if(!targets.isEmpty() || !missing.isEmpty()) driver.answer(state); // else destroyed while parked
            }
            check(errors.get()==0 && game.getTotalErrorsCount()==0,"original game had no errors");
            engine.destroy(id);
            writeMillis.addAll(driver.writeMillis);writeBytes.addAll(driver.writeBytes);
            System.out.println("WRITES "+name+" count="+driver.writeMillis.size()+" requests="+driver.requests+" pendingAtPriority="+driver.pendingAtPriority
                +" "+stats("writeMs",driver.writeMillis)+" "+stats("bytes",driver.writeBytes)+" humanActions="+driver.actions);
        } finally { engine.close(); }
        }
        check(targets.isEmpty() && missing.isEmpty(),name+": three games ended before board features "+missing+" were checkpointed");
        if(!wanted.isEmpty()) System.out.println("FEATURES "+name+" natural="+natural+" placed="+placed);
        Map<String,Integer> covered=new TreeMap<>();
        for(int i=0;i<saved.size();i++) {
            Map<String,Object> result=runChild(name,saved.get(i),work.resolve(name).resolve("expected-"+i+".json"),active?"active":"passive",promptsAfterRestore);
            check(Boolean.TRUE.equals(result.get("fingerprintMatches")),"restored fingerprint equals checkpoint: "+result);
            check(Boolean.TRUE.equals(result.get("samePrompt")),"restored game re-asks the same priority decision: "+result);
            check(Boolean.TRUE.equals(result.get("legalEnd")) && Json.integer(result.get("errors"))==0,"restored game plays to a legal end: "+result);
            check(Boolean.TRUE.equals(result.get("noWriteAfterRestore")),"a restored game writes nothing until asked: "+result);
            check(Boolean.TRUE.equals(result.get("savesAgainOnRequest")),"a restored game saves again on request: "+result);
            check(Boolean.TRUE.equals(result.get("recordReplays")) && (Json.integer(result.get("recordResumes"))>=1 || Boolean.TRUE.equals(result.get("recordPlacedBefore"))),
                "the restored game's record replays from the start through its resume: "+result);
            Json.object(savedInfo.get(i).get("features")).forEach((k,v)->covered.merge(k,(int)Json.integer(v)>0?1:0,Integer::sum));
            System.out.println("RESTORED "+name+" #"+i+" "+Json.write(result));
        }
        for(String feature:wanted) check(covered.getOrDefault(feature,0)>0,name+": no restored checkpoint had "+feature);
        System.out.println("PASS "+name+": "+saved.size()+" fresh-process restores matched turn, step, life, hands, full libraries,"
            +" battlefield, graveyards, exile and stack; restored checkpoints with features "+covered
            +(wanted.isEmpty()?"":" (natural "+natural+", placed "+placed+")")
            +" ("+TimeUnit.NANOSECONDS.toSeconds(System.nanoTime()-started)+"s)");
    }

    /** Fresh JVM: restore, compare, keep playing to a legal end. Prints one RESULT line. */
    private static void child(String[] args) throws Exception {
        Path checkpoint=Path.of(args[1]),expectedFile=Path.of(args[2]);String mode=args[3];int prompts=Integer.parseInt(args[4]);
        XmageEngine engine=new XmageEngine("jvm-checkpoint-child");
        Map<String,Object> result=new LinkedHashMap<>();
        try {
            long start=System.nanoTime();
            Map<String,Object> restored=engine.restore(Json.map("path",checkpoint.toString()));
            result.put("restoreMillis",TimeUnit.NANOSECONDS.toMillis(System.nanoTime()-start));
            long[] peak=Checkpoints.lastRead;
            result.put("readDepth",peak[0]);result.put("readReferences",peak[1]);result.put("readStreamBytes",peak[2]);
            String id=Json.requiredString(restored,"matchId");
            Game game=game(engine,id);
            transientsRebuilt(game);
            AtomicInteger errors=new AtomicInteger();
            game.addTableEventListener(e->{if(e.getEventType()==TableEvent.EventType.ERROR)errors.incrementAndGet();});
            Map<String,Object> restoredInfo=Json.object(restored.get("restored"));
            long restoredSequence=Json.integer(restoredInfo.get("sequence"));
            Driver driver=new Driver(engine,id,mode.equals("active"),restoredSequence);
            Map<String,Object> first=driver.untilPrompt(90);
            if(mode.equals("rng")) {
                List<Long> draws=new ArrayList<>();
                ((GameRandom)RandomUtil.getRandom()).bind(Thread.currentThread(),null);
                for(int i=0;i<64;i++) draws.add(RandomUtil.nextInt()&0xffffffffL);
                String expected=Files.readString(expectedFile);
                result.put("drawsMatch",expected.equals(draws.stream().map(String::valueOf).collect(Collectors.joining(","))));
                engine.destroy(id);
            } else {
                Map<String,Object> expected=Json.parseObject(Files.readString(expectedFile));
                Map<String,Object> prompt=Json.object(first.get("prompt"));
                String actual=fingerprint(game);
                result.put("fingerprintMatches",expected.get("fingerprint").equals(actual));
                if(!expected.get("fingerprint").equals(actual)) result.put("diff",diff((String)expected.get("fingerprint"),actual));
                result.put("samePrompt",expected.get("kind").equals(prompt.get("kind"))
                    && Objects.equals(expected.get("message"),Json.object(prompt.get("payload")).get("message"))
                    && Objects.equals(expected.get("selectMode"),Json.object(prompt.get("payload")).get("selectMode"))
                    && Json.integer(restoredInfo.get("turn"))==Json.integer(expected.get("turn")));
                // Until asked, polls describe the file just read and nothing is written.
                long savedSequence=Json.integer(expected.get("sequence"));
                Map<String,Object> seeded=first.get("checkpoint")==null?Map.of():Json.object(first.get("checkpoint"));
                result.put("noWriteAfterRestore",restoredSequence==savedSequence && seeded.get("sequence")!=null
                    && Json.integer(seeded.get("sequence"))==savedSequence && Json.integer(seeded.get("writeMillis"))==0
                    && Checkpoints.read(checkpoint).sequence()==savedSequence);
                // The re-asked decision is a safe point: a request writes the same path with the next sequence.
                Map<String,Object> again=driver.save(1000);
                result.put("savesAgainOnRequest","saved".equals(again.get("state"))
                    && Json.integer(Json.object(again.get("checkpoint")).get("sequence"))==savedSequence+1
                    && Checkpoints.read(checkpoint).sequence()==savedSequence+1);
                result.put("turnRestored",game.getTurnNum());
                driver.answer(first);
                Map<String,Object> last=driver.play(prompts,120);
                result.put("promptsAnswered",driver.answered);
                String phase=(String)last.get("phase");
                if(!"ended".equals(phase)) {
                    // Concede is XMage's own legal loss for the seat. With AI seats left, they play on
                    // to a win or a two-turn cap (upstream stopOnTurn), since only AI time remains.
                    game.getOptions().stopOnTurn=game.getTurnNum()+2;
                    engine.concede(id,HUMAN);
                    last=driver.untilFinished(240);
                    phase=(String)last.get("phase");
                }
                Map<?,?> failure=(Map<?,?>)last.get("failure");
                boolean capped=failure!=null && "engine_stopped".equals(failure.get("code")) && game.getTurnNum()>=game.getOptions().stopOnTurn;
                result.put("end","ended".equals(phase)?"win":capped?"turn-cap":String.valueOf(failure));
                result.put("legalEnd","ended".equals(phase) || capped);
                result.put("finalTurn",game.getTurnNum());
                result.put("errors",(long)errors.get()+game.getTotalErrorsCount());
                result.put("checkpointFailures",driver.failures);
                Object report=EngineDiagnostics.read().get("report");
                if(report!=null) result.put("diagnostics",String.valueOf(report).lines().limit(3).collect(Collectors.joining(" | ")));
                // The game record spans the saving process and this one; replayed from its start it must
                // save and resume at the same point and reach the same end (docs/cloud/game-record.md).
                Map<String,Object> record=engine.record(id);
                engine.destroy(id);
                Map<String,Object> replay=GameReplay.replay(record,false,TimeUnit.MINUTES.toMillis(5));
                boolean everyEntry=Json.integer(replay.get("entriesUsed"))==Json.integer(replay.get("entries"));
                result.put("recordReplay",replay.get("outcome"));
                result.put("recordResumes",replay.get("resumes"));
                result.put("recordEntries",replay.get("entries"));
                // A natural end must match exactly; a turn-capped game (capped only in this test) must replay
                // every entry without a difference and then run out of record.
                result.put("recordPlacedBefore",Boolean.TRUE.equals(expected.get("placedBefore")));
                result.put("recordReplays",Boolean.TRUE.equals(expected.get("placedBefore"))?Boolean.TRUE:"win".equals(result.get("end"))?Boolean.TRUE.equals(replay.get("matches"))
                    :everyEntry && "exhausted".equals(replay.get("outcome")));
                if(!Boolean.TRUE.equals(result.get("recordReplays"))) result.put("recordReplayDetail",replay.get("message"));
            }
        } finally { engine.close(); }
        Files.write(Path.of(args[5]),new TreeSet<>(streamClasses)); // the parent checks them against native metadata
        System.out.println("RESULT "+Json.write(result));
        System.exit(0);
    }
    private static Map<String,Object> runChild(String name,Path checkpoint,Path expected,String mode,int prompts) throws Exception {
        String java=ProcessHandle.current().info().command().orElse(Path.of(System.getProperty("java.home"),"bin","java").toString());
        Path log=checkpoint.resolveSibling(checkpoint.getFileName()+".child.log");
        Path classes=checkpoint.resolveSibling(checkpoint.getFileName()+".stream-classes.txt");
        Path restoreCopy=checkpoint.resolveSibling(checkpoint.getFileName()+".restore");
        Files.copy(checkpoint,restoreCopy,StandardCopyOption.REPLACE_EXISTING); // the restored game keeps writing to its path
        Process process=new ProcessBuilder(java,"-Xmx1g","-Djava.awt.headless=true","-cp",System.getProperty("java.class.path"),
            RealCheckpointTests.class.getName(),"child",restoreCopy.toString(),expected.toString(),mode,Integer.toString(prompts),classes.toString())
            .redirectErrorStream(true).redirectOutput(log.toFile()).start();
        if(!process.waitFor(420,TimeUnit.SECONDS)) { process.destroyForcibly();throw new AssertionError("restore child timed out: "+log); }
        String output=Files.readString(log);
        String line=output.lines().filter(l->l.startsWith("RESULT ")).findFirst().orElse(null);
        if(process.exitValue()!=0 || line==null) throw new AssertionError("restore child failed ("+process.exitValue()+"): "
            +output.lines().filter(l->!l.contains("FATAL") && !l.startsWith("\t")).limit(60).collect(Collectors.joining("\n")));
        streamClasses.addAll(Files.readAllLines(classes));
        return Json.parseObject(line.substring(7));
    }

    // ---- Fixture human policy --------------------------------------------------------------

    /** Human answers through the production API only. Active: lands, spells, attacks; passive: pass. */
    static final class Driver {
        final XmageEngine engine; final String match; final boolean active;
        final Set<String> seen=new HashSet<>(), tried=new HashSet<>(), picked=new HashSet<>();
        final List<Long> writeMillis=new ArrayList<>(), writeBytes=new ArrayList<>();
        final Map<Long,Integer> perTurn=new HashMap<>();
        final Map<String,Integer> actions=new TreeMap<>();
        final ArrayDeque<String> recent=new ArrayDeque<>();
        String lastDialog="";
        long failures;int answered,requests,pendingAtPriority;
        /** Latest checkpoint sequence seen (0 before the first write; the file's after a restore). */
        long lastSequence;
        /** True while a save this driver asked for may still be written; any other write fails the test. */
        boolean armed;
        /** Recent questions and the GAME thread's stack, for a stalled-game failure. */
        String diagnostics() {
            String stack=Thread.getAllStackTraces().entrySet().stream().filter(e->e.getKey().getName().startsWith("GAME mobile-"))
                .map(e->Arrays.stream(e.getValue()).limit(25).map(String::valueOf).collect(Collectors.joining("\n    ")))
                .collect(Collectors.joining("\n  ---\n    "));
            return "\n recent prompts:\n  "+String.join("\n  ",recent)+"\n GAME thread:\n    "+stack;
        }
        Driver(XmageEngine engine,String match,boolean active) { this(engine,match,active,0); }
        Driver(XmageEngine engine,String match,boolean active,long restoredSequence) { this(engine,match,active,restoredSequence,HUMAN); }
        /** The seat this driver answers for (RealGameRecordTests drives two human seats). */
        final String seat;
        Driver(XmageEngine engine,String match,boolean active,long restoredSequence,String seat) {
            this.engine=engine;this.match=match;this.active=active;lastSequence=restoredSequence;this.seat=seat;
        }
        Map<String,Object> poll() {
            Map<String,Object> state=engine.poll(match,seat,0);
            if(state.containsKey("checkpointFailure")) failures++;
            if(state.get("checkpoint")!=null) observe(Json.object(state.get("checkpoint")));
            if("failed".equals(state.get("phase")) && !Json.write(state.get("failure")).contains("engine_stopped"))
                throw new AssertionError("engine failed: "+state.get("failure"));
            return state;
        }
        /** The engine writes only when asked: every new sequence answers this driver's request. */
        private void observe(Map<String,Object> info) {
            long sequence=Json.integer(info.get("sequence"));
            if(sequence==lastSequence) return;
            check(armed,"the engine wrote checkpoint "+sequence+" that nobody asked for (last "+lastSequence+")"+diagnostics());
            check(sequence==lastSequence+1,"checkpoint sequence continues: "+lastSequence+" -> "+sequence);
            armed=false;lastSequence=sequence;
            writeMillis.add(Json.integer(info.get("writeMillis")));writeBytes.add(Json.integer(info.get("bytes")));
        }
        /** The checkpoint op, as the app sends it when the player leaves. */
        Map<String,Object> save(long waitMillis) {
            armed=true;requests++;
            Map<String,Object> reply=engine.checkpoint(match,waitMillis);
            String result=(String)reply.get("state");
            if("saved".equals(result)) {
                check(reply.keySet().equals(Set.of("state","checkpoint")),"saved reply shape: "+reply);
                observe(Json.object(reply.get("checkpoint")));
            } else if("pending".equals(result)) {
                check(reply.keySet().equals(Set.of("state","waitingFor")) && Set.of("engine","player").contains(reply.get("waitingFor")),"pending reply shape: "+reply);
            } else if("failed".equals(result)) {
                check(reply.keySet().equals(Set.of("state","checkpointFailure")),"failed reply shape: "+reply);
            } else check(reply.equals(Map.of("state","over")),"checkpoint reply: "+reply);
            if(!"pending".equals(result)) armed=false; // saved, failed or over: nothing stays armed
            return reply;
        }
        void cancel() {
            check(engine.cancelCheckpoint(match).equals(Map.of("cancelled",true)),"cancelCheckpoint reply");
            armed=false;
        }
        /** Next unanswered prompt, without answering it. */
        Map<String,Object> untilPrompt(int seconds) throws InterruptedException {
            long deadline=System.nanoTime()+TimeUnit.SECONDS.toNanos(seconds);
            while(System.nanoTime()<deadline) {
                Map<String,Object> state=poll();
                Map<String,Object> prompt=state.get("prompt")==null?null:Json.object(state.get("prompt"));
                if(prompt!=null && !Boolean.TRUE.equals(prompt.get("submitted")) && !seen.contains((String)prompt.get("promptId"))) return state;
                if(!"running".equals(state.get("phase")) && !"starting".equals(state.get("phase"))) return state;
                Thread.sleep(5);
            }
            throw new AssertionError("no prompt within "+seconds+"s"+diagnostics());
        }
        /** A save request and the poll right after it, at the decision it settled on. */
        static final class Request {
            final Map<String,Object> state,reply;
            Request(Map<String,Object> state,Map<String,Object> reply) { this.state=state;this.reply=reply; }
            String result() { return (String)reply.get("state"); }
        }
        /**
         * Answers prompts until a priority decision at or after the turn, then asks the engine to save
         * there (waiting up to a second) and returns once the request settles as saved or failed. A
         * later question of the same priority() call (after an action attempt) is not a safe point:
         * the engine answers pending(player), the request stays armed and the next safe point writes it.
         */
        Request requestAtPriority(int turn,int seconds) throws InterruptedException {
            long deadline=System.nanoTime()+TimeUnit.SECONDS.toNanos(seconds);
            while(System.nanoTime()<deadline) {
                Map<String,Object> state=untilPrompt(seconds);
                if(!"running".equals(state.get("phase"))) return new Request(state,null); // callers decide whether an end is expected
                Map<String,Object> prompt=Json.object(state.get("prompt"));
                if(isPriority(prompt) && turn(state)>=turn) {
                    Map<String,Object> reply=save(1000);
                    if(!"pending".equals(reply.get("state"))) {
                        Map<String,Object> after=poll();
                        Map<String,Object> open=after.get("prompt")==null?Map.of():Json.object(after.get("prompt"));
                        check(prompt.get("promptId").equals(open.get("promptId")),"the save settled at the decision it was asked at");
                        if("saved".equals(reply.get("state")))
                            check(Json.object(reply.get("checkpoint")).equals(Json.object(after.get("checkpoint"))),"poll and reply name the same checkpoint");
                        return new Request(after,reply);
                    }
                    check("player".equals(reply.get("waitingFor")),"a priority decision saves or waits for the player's answer: "+reply);
                    pendingAtPriority++;
                }
                answer(state);
            }
            throw new AssertionError("no save at turn "+turn+" within "+seconds+"s"+diagnostics());
        }
        /** Answers prompts until a priority decision at or after the turn is saved on request. */
        Map<String,Object> untilSaved(int turn,int seconds) throws InterruptedException {
            Request request=requestAtPriority(turn,seconds);
            if(request.reply!=null) check("saved".equals(request.result()),"requested save: "+request.reply);
            return request.state;
        }
        Map<String,Object> play(int prompts,int seconds) throws InterruptedException {
            long deadline=System.nanoTime()+TimeUnit.SECONDS.toNanos(seconds);
            Map<String,Object> state=poll();
            for(int i=0;i<prompts && System.nanoTime()<deadline;i++) {
                state=untilPrompt(seconds);
                if(!"running".equals(state.get("phase"))) return state;
                answer(state);
            }
            return poll();
        }
        Map<String,Object> untilFinished(int seconds) throws InterruptedException {
            long deadline=System.nanoTime()+TimeUnit.SECONDS.toNanos(seconds);
            while(System.nanoTime()<deadline) {
                Map<String,Object> state=poll();
                if(!"running".equals(state.get("phase"))) return state;
                Thread.sleep(20);
            }
            throw new AssertionError("game did not finish within "+seconds+"s"+diagnostics());
        }
        static boolean isPriority(Map<String,Object> prompt) {
            return "SELECT".equals(prompt.get("kind")) && "priority".equals(Json.object(prompt.get("payload")).get("selectMode"));
        }
        static long turn(Map<String,Object> state) {
            Map<String,Object> snapshot=state.get("snapshot")==null?Map.of():Json.object(state.get("snapshot"));
            Map<String,Object> view=snapshot.isEmpty()?Map.of():Json.object(snapshot.get("gameView"));
            return view.containsKey("turn")?Json.integer(view.get("turn")):0;
        }
        void answer(Map<String,Object> state) {
            Map<String,Object> prompt=Json.object(state.get("prompt"));
            String id=(String)prompt.get("promptId");
            if(!seen.add(id)) return;
            Map<String,Object> value=choose(state,prompt);
            try { respond(prompt,value); }
            catch(BridgeException invalid) {
                if(!"invalid_response".equals(invalid.code())) throw invalid;
                respond(prompt,Json.map("kind","boolean","value",false));
            }
            answered++;
        }
        /**
         * A click on no object: upstream HumanPlayer.priority returns without passing, so
         * GameImpl.playPriority applies state-based actions, triggers and effects and asks the same
         * player again. That new priority() call is the next safe point, in the same step.
         */
        void reask(Map<String,Object> state) {
            Map<String,Object> prompt=Json.object(state.get("prompt"));
            check(seen.add((String)prompt.get("promptId")),"re-ask of an answered prompt");
            respond(prompt,uuid(UUID.randomUUID()));
            actions.merge("reasks",1,Integer::sum);
        }
        private void respond(Map<String,Object> prompt,Map<String,Object> answer) {
            engine.respond(match,seat,Json.map("requestId",UUID.randomUUID().toString(),"promptId",prompt.get("promptId"),
                "promptRevision",prompt.get("revision"),"answer",answer));
        }
        private Map<String,Object> choose(Map<String,Object> state,Map<String,Object> prompt) {
            String kind=(String)prompt.get("kind");
            Map<String,Object> payload=Json.object(prompt.get("payload"));
            String message=String.valueOf(payload.get("message")).toLowerCase(Locale.ROOT);
            Map<String,Object> snapshot=state.get("snapshot")==null?Map.of():Json.object(state.get("snapshot"));
            Map<String,Object> view=snapshot.isEmpty()?Map.of():Json.object(snapshot.get("gameView"));
            long turn=view.containsKey("turn")?Json.integer(view.get("turn")):0;
            List<?> types=Json.array(prompt.get("responseTypes"));
            // XMage re-asks until an answer is usable; a fixture that repeats itself would loop.
            // Past a per-turn budget, decline whatever can be declined.
            int count=perTurn.merge(turn,1,Integer::sum);
            recent.addLast(turn+" "+kind+" "+payload.get("selectMode")+" "+message);
            while(recent.size()>16) recent.removeFirst();
            // Leftover mana after a cancelled cast: pass anyway, or the pass would be asked forever.
            if(kind.equals("ASK") && message.contains("mana pool")) return Json.map("kind","boolean","value",true);
            // Clone-style "enter as a copy" choices are optional; take them so copies reach the board.
            if(active && kind.equals("ASK") && message.contains("copy")) return Json.map("kind","boolean","value",true);
            if(count>60 && types.contains("boolean") && !message.contains("starting player")) { actions.merge("budgetDeclines",1,Integer::sum);return Json.map("kind","boolean","value",false); }
            actions.merge(kind.equals("SELECT")?"select-"+payload.get("selectMode"):kind,1,Integer::sum);
            String dialog=kind+":"+message;
            if(!dialog.equals(lastDialog)) { lastDialog=dialog;picked.clear(); }
            switch(kind) {
                case "PICK_TARGET": {
                    List<Object> candidates=new ArrayList<>(Json.array(payload.get("candidates")));
                    if(message.contains("starting player")) return uuid(snapshot.get("enginePlayerId"));
                    // Removal, theft and copies aim at the opponents' permanents first.
                    Set<Object> own=new HashSet<>();
                    for(Object player:Json.array(view.getOrDefault("players",List.of())))
                        if(Objects.equals(Json.object(player).get("playerId"),snapshot.get("enginePlayerId")))
                            own.addAll(Json.object(Json.object(player).get("battlefield")).keySet());
                    candidates.sort(Comparator.comparing(own::contains));
                    Object chosen=payload.get("options") instanceof Map?((Map<?,?>)payload.get("options")).get("chosenTargets"):null;
                    for(Object candidate:candidates)
                        if(!(chosen instanceof List && ((List<?>)chosen).contains(candidate)) && picked.add(String.valueOf(candidate)))
                            return uuid(candidate);
                    if(!types.contains("boolean") && !candidates.isEmpty()) return uuid(candidates.get(0));
                    break;
                }
                case "CHOOSE_CHOICE": {
                    List<Object> order=Json.array(payload.get("choiceOrder"));
                    if(!order.isEmpty()) return Json.map("kind","string","value",order.get(0));
                    break;
                }
                case "CHOOSE_MODE": return uuid(Json.array(payload.get("choiceOrder")).get(0));
                case "CHOOSE_ABILITY": case "PICK_ABILITY": return uuid(Json.object(Json.array(payload.get("abilities")).get(0)).get("id"));
                case "AMOUNT": return Json.map("kind","integer","value",prompt.get("min"));
                case "MULTI_AMOUNT": {
                    List<Object> values=new ArrayList<>();long total=0;
                    for(Object row:Json.array(payload.get("allocations"))) {long n=Json.integer(Json.object(row).get("min"));values.add(n);total+=n;}
                    long min=Json.integer(prompt.get("min"));
                    if(total<min && !values.isEmpty()) values.set(0,Json.integer(values.get(0))+min-total);
                    return Json.map("kind","integers","value",values);
                }
                case "CHOOSE_PILE": return Json.map("kind","boolean","value",true);
                case "PLAY_MANA": case "PLAY_X_MANA": {
                    // Tap a basic land of a colour the unpaid cost still needs, else any untapped land.
                    List<String> wantedLands=new ArrayList<>();
                    for(String[] colour:new String[][]{{"{w}","Plains"},{"{u}","Island"},{"{b}","Swamp"},{"{r}","Mountain"},{"{g}","Forest"}})
                        if(message.contains(colour[0])) wantedLands.add(colour[1]);
                    if(kind.equals("PLAY_MANA")) for(Object player:Json.array(view.getOrDefault("players",List.of()))) {
                        Map<String,Object> p=Json.object(player);
                        if(!Objects.equals(p.get("playerId"),snapshot.get("enginePlayerId"))) continue;
                        List<Map<String,Object>> lands=new ArrayList<>();
                        for(Object card:Json.object(p.get("battlefield")).values()) {
                            Map<String,Object> c=Json.object(card);
                            if(!Boolean.TRUE.equals(c.get("tapped")) && Json.array(c.getOrDefault("cardTypes",List.of())).contains("LAND")) lands.add(c);
                        }
                        lands.sort(Comparator.comparing(c->!wantedLands.contains(String.valueOf(c.get("name")))));
                        for(Map<String,Object> c:lands)
                            if(tried.add(turn+":mana:"+prompt.get("promptId")+":"+c.get("id"))) { actions.merge("manaTaps",1,Integer::sum);return uuid(c.get("id")); }
                    }
                    break;
                }
                case "SELECT": {
                    String mode=String.valueOf(payload.get("selectMode"));
                    if(!active) break;
                    if(mode.equals("attackers")) {
                        Map<?,?> options=payload.get("options") instanceof Map?(Map<?,?>)payload.get("options"):Map.of();
                        if(options.containsKey("specialButton") && tried.add(turn+":attack")) { actions.merge("attacks",1,Integer::sum);return Json.map("kind","string","value","special"); }
                        break;
                    }
                    if(mode.equals("priority")) {
                        Map<String,Object> playable=view.get("canPlayObjects") instanceof Map?Json.object(view.get("canPlayObjects")):Map.of();
                        Map<String,Object> objects=playable.get("objects") instanceof Map?Json.object(playable.get("objects")):Map.of();
                        for(String category:List.of("basicPlayAbilities","basicCastAbilities"))
                            for(Map.Entry<String,Object> entry:objects.entrySet())
                                if(Json.object(entry.getValue()).get(category)!=null && tried.add(turn+":"+category+":"+entry.getKey()))
                                    { actions.merge(category,1,Integer::sum);return uuid(entry.getKey()); }
                    }
                    break;
                }
                default: break;
            }
            if(types.contains("boolean")) return Json.map("kind","boolean","value",false);
            throw new AssertionError("fixture policy has no answer for "+kind+" "+payload);
        }
        private static Map<String,Object> uuid(Object id) { return Json.map("kind","uuid","value",String.valueOf(id)); }
    }

    // ---- Feature placement -----------------------------------------------------------------

    /**
     * Puts each missing board feature on the live game through upstream rules code, at a
     * checkpointed human priority decision, and returns the features placed. The caller then
     * re-asks that decision (Driver.reask), so the next checkpoint holds them.
     *
     * Runs on the test thread, only while the GAME thread is parked in the human's answer wait
     * (see parked). Nothing here asks a player a question, and upstream's
     * ThreadUtils.isRunGameThread accepts this "main" thread as a test runner. State-based
     * actions, triggers (onto the stack) and layered effects are left to the GAME thread, which
     * applies them in GameImpl.playPriority before it asks again.
     */
    private static Set<String> place(Game game,Set<String> missing,String name,long turn,long sequence) throws InterruptedException {
        parked(game);
        Player human=game.getState().getPlayers().values().stream().filter(p->p instanceof MobileHumanPlayer).findFirst().orElseThrow();
        Player opponent=game.getOpponents(human.getId()).stream().map(game::getPlayer).filter(p->p!=null && p.isInGame())
            .min(Comparator.comparing(Player::getName)).orElseThrow();
        // The source of every placement is the human's commander's own activated ability, Zedruu's
        // "{U}{R}{W}: Target opponent gains control of target permanent you control".
        Card commander=game.getCard(human.getCommandersIds().iterator().next());
        Ability zedruu=commander.getAbilities().stream()
            .filter(a->a.getEffects().stream().anyMatch(e->e instanceof TargetPlayerGainControlTargetPermanentEffect)).findFirst()
            .orElseThrow(()->new AssertionError("placement needs Zedruu's gain-control ability, not "+commander.getName()));
        Ability source=zedruu.copy();source.setControllerId(human.getId());
        // Basic lands have no enter-the-battlefield choices, so copying or giving one asks nobody.
        List<Permanent> lands=game.getBattlefield().getAllActivePermanents(human.getId()).stream()
            .filter(p->!p.isToken() && p.isLand(game) && p.isBasic(game)).sorted(Comparator.comparing(Permanent::getName)).collect(Collectors.toList());
        Set<String> placed=new TreeSet<>();List<String> how=new ArrayList<>();
        if(missing.contains("exile")) {
            Card top=human.getLibrary().getFromTop(game);
            if(top!=null && human.moveCards(top,Zone.EXILED,source,game)) { placed.add("exile");how.add("exile: top library card moved to exile (Player.moveCards)"); }
        }
        if(missing.contains("tokens") && new CreateTokenEffect(new SoldierToken()).apply(game,source)) {
            placed.add("tokens");how.add("tokens: a Soldier token (CreateTokenEffect, as Raise the Alarm)");
        }
        if(missing.contains("copies") && !lands.isEmpty()) {
            Effect copy=new CreateTokenCopyTargetEffect().setTargetPointer(new FixedTarget(lands.get(0),game));
            if(copy.apply(game,source)) { placed.add("copies");how.add("copies: a token copy of "+lands.get(0).getName()+" (CreateTokenCopyTargetEffect, as Quasiduplicate)"); }
        }
        if(missing.contains("controlChanged") && !lands.isEmpty()) {
            // The ability's own effect with its own targets, as it resolves: a GainControlTargetEffect
            // (Duration.Custom) that the GAME thread's layer pass applies.
            Ability give=source.copy();
            give.getTargets().get(0).add(opponent.getId(),game);
            Permanent land=lands.get(lands.size()-1);
            give.getTargets().get(1).add(land.getId(),game);
            if(give.getEffects().stream().allMatch(e->e.apply(game,give))) {
                placed.add("controlChanged");how.add("controlChanged: "+opponent.getName()+" gains control of "+land.getName()+" (Zedruu's effect)");
            }
        }
        if(missing.contains("stack")) {
            // Goes on the stack when the GAME thread next checks triggers, before it asks again.
            game.fireReflexiveTriggeredAbility(new ReflexiveTriggeredAbility(new GainLifeEffect(1),false),source);
            placed.add("stack");how.add("stack: a reflexive \"you gain 1 life\" trigger (Game.fireReflexiveTriggeredAbility)");
        }
        parked(game);
        System.out.println("PLACED "+name+" turn="+turn+" seq="+sequence+" "+placed+" of missing "+missing+": "+String.join("; ",how));
        return placed;
    }

    /**
     * Returns once the match's GAME thread is parked in MobileHumanPlayer.waitForResponse. That
     * loop only polls the answer queue and the concede queue until an answer arrives, and no AI
     * search runs during a human decision, so the test thread is then the only one touching the
     * game. Its writes happen before the GAME thread wakes: the answer passes through the
     * synchronized mailbox and the player's answer queue.
     */
    private static void parked(Game game) throws InterruptedException {
        String gameThread="GAME mobile-"+game.getId();
        long deadline=System.nanoTime()+TimeUnit.SECONDS.toNanos(10);
        while(true) {
            for(Map.Entry<Thread,StackTraceElement[]> entry:Thread.getAllStackTraces().entrySet()) {
                if(!entry.getKey().getName().equals(gameThread)) continue;
                boolean waiting=Arrays.stream(entry.getValue()).anyMatch(frame->frame.getClassName().equals(MobileHumanPlayer.class.getName())
                    && frame.getMethodName().equals("waitForResponse"));
                boolean conceding=Arrays.stream(entry.getValue()).anyMatch(frame->frame.getMethodName().equals("checkConcede"));
                // Timed wait inside waitForResponse: the answer queue poll.
                if(waiting && !conceding && entry.getKey().getState()==Thread.State.TIMED_WAITING) return;
            }
            check(System.nanoTime()<deadline,"GAME thread is not parked in the human's answer wait");
            Thread.sleep(5);
        }
    }

    // ---- Fingerprints ----------------------------------------------------------------------

    /** Everything the rules or a player could observe, without process-specific object IDs. */
    static String fingerprint(Game game) {
        StringBuilder text=new StringBuilder();
        text.append("turn=").append(game.getTurnNum()).append(" step=").append(game.getTurnStepType())
            .append(" active=").append(name(game,game.getActivePlayerId()))
            .append(" priority=").append(name(game,game.getState().getPriorityPlayerId()));
        List<Player> players=new ArrayList<>(game.getState().getPlayers().values());
        players.sort(Comparator.comparing(Player::getName));
        for(Player p:players) {
            text.append("\n ").append(p.getName()).append(" life=").append(p.getLife()).append(" lost=").append(p.hasLost())
                .append(" won=").append(p.hasWon()).append(" left=").append(p.hasLeft()).append(" counters=").append(p.getCountersAsCopy())
                .append(" pool=").append(p.getManaPool().getMana()).append(" landsPlayed=").append(p.getLandsPlayed())
                .append("\n  hand=").append(names(p.getHand().getCards(game),true))
                .append("\n  library=").append(names(p.getLibrary().getCards(game),false))
                .append("\n  graveyard=").append(names(p.getGraveyard().getCards(game),false));
        }
        List<String> battlefield=new ArrayList<>();
        for(Permanent perm:game.getBattlefield().getAllPermanents())
            battlefield.add(perm.getName()+"@"+name(game,perm.getControllerId())+"/"+name(game,perm.getOwnerId())
                +(perm.isTapped()?":T":"")+(perm.isToken()?":token":"")+(perm.isCopy()?":copy":"")+(perm.isFaceDown(game)?":down":"")
                +" "+perm.getPower().getValue()+"/"+perm.getToughness().getValue()+" dmg="+perm.getDamage()+" "+perm.getCounters(game)
                +" attached="+(perm.getAttachedTo()==null?"-":nameOf(game,perm.getAttachedTo())));
        Collections.sort(battlefield);
        text.append("\n battlefield=").append(String.join(" | ",battlefield));
        List<String> stack=new ArrayList<>();
        for(StackObject object:game.getStack()) stack.add(object.getName()+"@"+name(game,object.getControllerId()));
        text.append("\n stack=").append(String.join(" | ",stack));
        text.append("\n exile=").append(game.getExile().getAllCards(game).stream().map(Card::getName).sorted().collect(Collectors.joining("|")));
        List<String> command=new ArrayList<>();
        for(CommandObject object:game.getState().getCommand()) command.add(object.getName()+"@"+name(game,object.getControllerId()));
        Collections.sort(command);
        text.append("\n command=").append(String.join("|",command));
        return text.toString();
    }
    static Map<String,Object> features(Game game) {
        long tokens=0,copies=0,control=0;
        for(Permanent perm:game.getBattlefield().getAllPermanents()) {
            if(perm.isToken())tokens++;
            if(perm.isCopy())copies++;
            if(!perm.getControllerId().equals(perm.getOwnerId()))control++;
        }
        return Json.map("exile",(long)game.getExile().getAllCards(game).size(),"tokens",tokens,"copies",copies,
            "controlChanged",control,"stack",(long)game.getStack().size());
    }
    private static String names(Collection<? extends Card> cards,boolean sort) {
        List<String> names=cards.stream().map(Card::getName).collect(Collectors.toList());
        if(sort) Collections.sort(names);
        return String.join("|",names);
    }
    private static String name(Game game,UUID id) {
        if(id==null) return "-";
        Player player=game.getPlayer(id);
        return player==null?"?":player.getName();
    }
    private static String nameOf(Game game,UUID id) {
        mage.MageObject object=game.getObject(id);
        return object!=null?object.getName():name(game,id);
    }
    private static String diff(String expected,String actual) {
        String[] a=expected.split("\n"),b=actual.split("\n");
        for(int i=0;i<Math.min(a.length,b.length);i++) if(!a[i].equals(b[i])) return "line "+i+": expected ["+a[i]+"] actual ["+b[i]+"]";
        return "line count "+a.length+" vs "+b.length;
    }

    // ---- File helpers ----------------------------------------------------------------------

    private static Map<String,Object> header(byte[] file) {
        int length=ByteBuffer.wrap(file,10,4).getInt();
        return Json.parseObject(new String(file,14,length,StandardCharsets.UTF_8));
    }
    private static byte[] payload(byte[] file) {
        int length=ByteBuffer.wrap(file,10,4).getInt();
        return Arrays.copyOfRange(file,14+length,file.length);
    }
    private static byte[] withHeader(byte[] file,Map<String,Object> header,byte[] payload) {
        Map<String,Object> copy=new LinkedHashMap<>(header);
        copy.put("payloadBytes",(long)payload.length);copy.put("payloadSha256",Checkpoints.sha256(payload));
        byte[] json=Json.write(copy).getBytes(StandardCharsets.UTF_8);
        return ByteBuffer.allocate(14+json.length+payload.length).put(file,0,10).putInt(json.length).put(json).put(payload).array();
    }
    private static byte[] gzipSerialized(Object value) throws IOException {
        ByteArrayOutputStream bytes=new ByteArrayOutputStream();
        try(ObjectOutputStream out=new ObjectOutputStream(new GZIPOutputStream(bytes))) { out.writeObject(value); }
        return bytes.toByteArray();
    }

    // ---- Misc ------------------------------------------------------------------------------

    private static Map<String,Object> deck(String path) throws IOException { return Json.parseObject(Files.readString(Path.of(path))); }
    private static Map<String,Object> seat(String id,String name,Map<String,Object> deck,Integer skill) {
        Map<String,Object> seat=Json.map("seatId",id,"name",name,"controller",skill==null?"human":"ai","deck",deck);
        if(skill!=null) seat.put("aiSkill",skill);
        return seat;
    }
    private static Map<String,Object> solo(Map<String,Object> humanDeck,Map<String,Object> aiDeck,String path) {
        return Json.map("seats",List.of(seat(HUMAN,"Human",humanDeck,null),seat("ai","AI",aiDeck,1)),
            "checkpoint",Json.map("path",path));
    }
    /** GameImpl transients a live game also starts with as null. */
    private static final Set<String> NULL_IN_A_LIVE_GAME=Set.of("customData","losingPlayer","playerList","lastPlayersLifes","ownedCards");

    /**
     * Java deserialization leaves a transient field null unless readObject rebuilds it, and upstream adds such fields
     * (33eab47's triggered mana queue would have crashed the first Mirari's Wake after a resume).
     */
    private static void transientsRebuilt(Game game) throws Exception {
        for(Field field:mage.game.GameImpl.class.getDeclaredFields()) {
            int modifiers=field.getModifiers();
            if(!java.lang.reflect.Modifier.isTransient(modifiers) || java.lang.reflect.Modifier.isStatic(modifiers)
                || field.getType().isPrimitive() || NULL_IN_A_LIVE_GAME.contains(field.getName())) continue;
            field.setAccessible(true);
            check(field.get(game)!=null,"GameImpl."+field.getName()+" is null after a restore: prepare_upstream.patch_game must rebuild it");
        }
    }
    static Game game(XmageEngine engine,String id) throws Exception {
        Field matches=XmageEngine.class.getDeclaredField("matches");matches.setAccessible(true);
        Object running=((Map<?,?>)matches.get(engine)).get(id);
        Field game=running.getClass().getDeclaredField("game");game.setAccessible(true);
        return (Game)game.get(running);
    }
    private static long threads(String prefix) {
        return Thread.getAllStackTraces().keySet().stream().filter(t->t.isAlive() && t.getName().startsWith(prefix)).count();
    }
    private static String stats(String label,List<Long> values) {
        if(values.isEmpty()) return label+"=none";
        List<Long> sorted=new ArrayList<>(values);Collections.sort(sorted);
        return label+"[min="+sorted.get(0)+" median="+sorted.get(sorted.size()/2)+" p90="+sorted.get(Math.min(sorted.size()-1,sorted.size()*9/10))
            +" max="+sorted.get(sorted.size()-1)+"]";
    }
    private static void expect(String code,Runnable action) {
        try { action.run();throw new AssertionError("Expected "+code); }
        catch(BridgeException e) { check(code.equals(e.code()),"Expected "+code+", got "+e.code()+": "+e.getMessage()); }
    }
    private static void check(boolean value,String message) { if(!value) throw new AssertionError(message); }
}
