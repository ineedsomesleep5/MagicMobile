package io.magicmobile.xmage;

import mage.constants.PhaseStep;
import mage.game.Game;
import mage.game.GameImpl;
import mage.game.events.TableEvent;
import mage.player.ai.ComputerPlayer6;
import mage.player.ai.SimulationNode2;
import mage.players.Player;
import mage.util.RandomUtil;
import java.lang.management.ManagementFactory;
import java.lang.reflect.Field;
import java.nio.file.Path;
import java.util.*;
import java.util.concurrent.TimeUnit;

/**
 * Times the AI's search at real decisions of one seeded AI-vs-AI game, with this build's search changes off and on
 * (docs/LIGHTER_ENGINE_PLAN.md). A measurement tool, never an app path. Like SearchEquivalence, each search runs on a deep
 * copy of the live game from the same seeded generator with no time limit (it ends at its depth or a node limit): twice
 * with the changes off, to see whether the position repeats at all, then on. Where it repeats, the move, score and node
 * count must be the same. Time and allocation come from the searching threads; the first probes warm the JVM up.
 *
 * Usage: SearchSpeed seed skill_a skill_b a_first(1|0) deck_a.json deck_b.json max_turns max_probes max_nodes first_turn
 * The changes are the static switches named in -Dmagicmobile.searchSwitches=owner#field,... (all of one kind: on is true).
 */
public final class SearchSpeed {
    private static final com.sun.management.ThreadMXBean THREADS=(com.sun.management.ThreadMXBean)ManagementFactory.getThreadMXBean();
    private static final List<Field> SWITCHES=new ArrayList<>();
    private static final int REPEAT=Integer.getInteger("magicmobile.searchRepeat",1);
    private static final boolean BY_SCORE=Boolean.getBoolean("magicmobile.searchByScore");
    private static final java.lang.reflect.Method SEED_IDS=seedIds();
    private static java.lang.reflect.Method seedIds() {
        try { return RandomUtil.class.getMethod("seedSearchIds",Long.class); } catch(NoSuchMethodException older) { return null; }
    }
    private static long[] off=new long[4],on=new long[4]; // ms, MB, nodes, copies

    public static void main(String[] args) throws Exception {
        for(String name:System.getProperty("magicmobile.searchSwitches","").split(",")) if(!name.isBlank()) {
            Field field=Class.forName(name.substring(0,name.indexOf('#'))).getDeclaredField(name.substring(name.indexOf('#')+1));
            field.setAccessible(true);SWITCHES.add(field);
        }
        long seed=Long.parseLong(args[0]);
        AICalibration.Seat seatA=new AICalibration.Seat(Integer.parseInt(args[1]),"","",seed^0x5EA7A11CEL);
        AICalibration.Seat seatB=new AICalibration.Seat(Integer.parseInt(args[2]),"","",seed^0x5EA7B0B0L);
        boolean aFirst=args[3].equals("1");
        int maxTurns=Integer.parseInt(args[6]),maxProbes=Integer.parseInt(args[7]),maxNodes=Integer.parseInt(args[8]),firstTurn=Integer.parseInt(args[9]);
        XmageEngine engine=new XmageEngine("jvm-ai-calibration");
        Map<String,Map<String,Object>> decks=new HashMap<>();
        Map<String,Object> deckA=AICalibration.deck(decks,args[4]),deckB=AICalibration.deck(decks,args[5]);
        int[] probes={0},repeats={0},equal={0},decisions={0},small={0},limited={0},tied={0};
        try {
            RandomUtil.setSeed(seed);
            if(SEED_IDS!=null) SEED_IDS.invoke(null,Long.valueOf(seed));
            MobileAICancellation players=new MobileAICancellation(),lifecycle=new MobileAICancellation();
            MobileCommanderMatch match=new MobileCommanderMatch();
            Player a=AICalibration.aiPlayer(players,"A",seatA),b=AICalibration.aiPlayer(players,"B",seatB);
            if(aFirst) { match.addPlayer(a,DeckLoader.load(deckA));match.addPlayer(b,DeckLoader.load(deckB)); }
            else { match.addPlayer(b,DeckLoader.load(deckB));match.addPlayer(a,DeckLoader.load(deckA)); }
            match.startMatch();match.startGame();
            MobileCommanderGame game=(MobileCommanderGame)match.getGame();
            game.setCancellation(lifecycle);
            // the game only supplies positions: its own AIs think for a second at most
            for(Player player:List.of(a,b)) {
                SearchEquivalence.set(game.getPlayer(player.getId()),ComputerPlayer6.class,"maxThinkTimeSecs",4); // its nodes end it first, so nearly always the same game
                SearchEquivalence.set(game.getPlayer(player.getId()),ComputerPlayer6.class,"maxNodes",60);
            }
            Set<String> probed=new HashSet<>(),tried=new HashSet<>();
            game.addTableEventListener(event->{
                if(event.getEventType()!=TableEvent.EventType.UPDATE ) return;
                // the game goes on to boards big enough to think about
                for(Player player:game.getPlayers().values()) if(player.getLife()<40) player.setLife(80,game,null);
                UUID deciding=game.getPriorityPlayerId();
                if(probes[0]>=maxProbes || game.getTurnNum()<firstTurn) return;
                if(deciding==null || !game.getStack().isEmpty() || !MobileAICancellation.searchesAt(game.getTurnStepType())) return;
                String when=game.getTurnNum()+" "+game.getTurnStepType();
                if(probed.contains(when)) return;
                try {
                    long probeSeed=seed+31L*game.getTurnNum();
                    decisions[0]++;
                    Run first=search(game,deciding,probeSeed,maxNodes,false);
                    if(first.nodes<Integer.getInteger("magicmobile.searchLeast",20)) { small[0]++;if(!tried.add(when)) probed.add(when);return; }
                    probed.add(when);probes[0]++;
                    boolean flip=probes[0]%2==0; // neither way always runs on the warmer JVM
                    Run changed=flip?search(game,deciding,probeSeed,maxNodes,true):null;
                    Run again=search(game,deciding,probeSeed,maxNodes,false);
                    if(!flip) changed=search(game,deciding,probeSeed,maxNodes,true);
                    if(lifecycle.isClosing()) return; // out of time: the last search was cut off
                    boolean repeats1=first.decision.equals(again.decision),same=first.decision.equals(changed.decision);
                    if(BY_SCORE) { // other nodes: the move and its score have to be the same, unless a search ran into the node limit
                        if(first.nodes>maxNodes) { limited[0]++;repeats1=false; }
                        else { same=first.score==changed.score;if(same && !first.name.equals(changed.name)) { tied[0]++;System.out.println("TIE "+first.name+" | "+changed.name); } }
                    }
                    if(repeats1) { repeats[0]++;if(same) equal[0]++;else System.out.println("DIFFERS turn "+game.getTurnNum()+"\n  off "+first.decision+"\n  on  "+changed.decision); }
                    for(int i=1;i<REPEAT;i++) { // the fastest of several, on a warm JVM
                        Run a1=search(game,deciding,probeSeed,maxNodes,i%2==0),b1=search(game,deciding,probeSeed,maxNodes,i%2!=0);
                        Run offAgain=i%2==0?b1:a1,onAgain=i%2==0?a1:b1;
                        if(offAgain.ms<again.ms) again=offAgain;
                        if(onAgain.ms<changed.ms) changed=onAgain;
                    }
                    if(lifecycle.isClosing()) return;
                    if(probes[0]>2) { add(off,again);add(on,changed); }
                    System.out.printf("turn %d %s nodes %d/%d copies %d/%d ms %d/%d MB %d/%d %s%n",game.getTurnNum(),game.getTurnStepType(),again.nodes,changed.nodes,
                        again.copies,changed.copies,again.ms,changed.ms,again.mb,changed.mb,repeats1?(same?"same":"DIFFERENT"):"never repeats");
                } catch(Exception e) { System.out.println("probe failed: "+e);e.printStackTrace(System.out); }
            });
            Thread worker=new Thread(()->{ try { if(SEED_IDS!=null) SEED_IDS.invoke(null,Long.valueOf(seed+1));game.start(aFirst?a.getId():b.getId()); } catch(Throwable failure) { if(!lifecycle.isClosing()) failure.printStackTrace(System.out); } },"GAME search-speed");
            worker.setDaemon(true);worker.start();
            long deadline=System.nanoTime()+TimeUnit.SECONDS.toNanos(Long.getLong("magicmobile.searchSeconds",35));
            while(worker.isAlive() && game.getTurnNum()<=maxTurns && probes[0]<maxProbes && System.nanoTime()<deadline) worker.join(100);
            System.out.println("LIMITED "+limited[0]+" TIED "+tied[0]);
            System.out.println("END turn "+game.getTurnNum()+" ended "+game.hasEnded()+" alive "+worker.isAlive()+" decisions "+decisions[0]+" small "+small[0]);
            lifecycle.close();players.close();worker.interrupt();worker.join(500);
        } finally { /* the process ends here */ }
        System.out.printf("TOTAL probes %d repeat %d equal %d | off ms %d MB %d nodes %d copies %d | on ms %d MB %d nodes %d copies %d%n",
            probes[0],repeats[0],equal[0],off[0],off[1],off[2],off[3],on[0],on[1],on[2],on[3]);
        System.exit(0);
    }
    private static void add(long[] sum,Run run) { sum[0]+=run.ms;sum[1]+=run.mb;sum[2]+=run.nodes;sum[3]+=run.copies; }
    record Run(String decision,String name,int score,int nodes,int copies,long ms,long mb) {}

    static Run search(Game live,UUID deciding,long seed,int maxNodes,boolean newWay) throws Exception {
        for(Field field:SWITCHES) field.setBoolean(null,newWay);
        try {
            Game position=live.copy();
            position.getPlayerList().setCurrent(deciding);
            Player searcher=position.getPlayer(deciding);
            SearchEquivalence.set(searcher,ComputerPlayer6.class,"maxThinkTimeSecs",600);
            SearchEquivalence.set(searcher,ComputerPlayer6.class,"maxNodes",maxNodes);
            ((List<?>)SearchEquivalence.get(searcher,ComputerPlayer6.class,"actions")).clear();
            SearchEquivalence.set(searcher,searcher.getClass(),"expert",false);
            SearchEquivalence.set(searcher,searcher.getClass(),"mistakePercent",0);
            RandomUtil.setSeed(seed);
            if(SEED_IDS!=null) { // both searches make the same ids on the one search thread that runs them
                ((java.util.concurrent.ExecutorService)SearchEquivalence.get(null,ComputerPlayer6.class,"threadPoolSimulations"))
                    .submit(()->{ SEED_IDS.invoke(null,Long.valueOf(seed));return null; }).get();
            }
            SimulationNode2.resetCount();
            int copies=GameImpl.COPIED_COUNT.get();
            long bytes=allocated(),started=System.nanoTime();
            searcher.priority(position);
            long ms=(System.nanoTime()-started)/1_000_000,mb=(allocated()-bytes)>>20;
            SimulationNode2 kept=(SimulationNode2)SearchEquivalence.get(searcher,ComputerPlayer6.class,"root");
            StringBuilder move=new StringBuilder(),name=new StringBuilder();
            if(kept==null || kept.getAbilities()==null) move.append("none");
            else for(mage.abilities.Ability ability:kept.getAbilities()) {
                move.append(ability);name.append(ability);
                ability.getAllSelectedTargets().forEach(t->t.getTargets().forEach(id->{ move.append(" ->").append(id);
                    mage.MageObject object=position.getObject(id);name.append(" ->").append(object==null?"player":object.getName()); }));
                move.append(';');
            }
            int nodes=SimulationNode2.getCount();
            return new Run(move+" score "+(kept==null?0:kept.getScore())+" nodes "+nodes,name.toString(),kept==null?0:kept.getScore(),nodes,GameImpl.COPIED_COUNT.get()-copies,ms,mb);
        } finally { for(Field field:SWITCHES) field.setBoolean(null,true); }
    }
    /** Bytes allocated by every thread so far: the search runs on its own pool. */
    private static long allocated() {
        long sum=0;
        for(long bytes:THREADS.getThreadAllocatedBytes(THREADS.getAllThreadIds())) if(bytes>0) sum+=bytes;
        return sum;
    }
}
