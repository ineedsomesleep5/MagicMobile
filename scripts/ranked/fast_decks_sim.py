#!/usr/bin/env python3
"""What should happen to decks that win on turn 4 or 5 every time? (docs/RANKED_MODEL.md, "Fast decks"; 20 seconds)

    python3 scripts/ranked/fast_decks_sim.py

One in ten players brings a tuned deck (as good as six Power points): one of them, or three to rotate. The rest are honest regulars with one
commander or two. Each rule runs on three crowds of 3,000. `fast+ 3` is the rule in supabase/migrations/*_ranked_fast_wins.sql."""
import sys, random, statistics
from multiprocessing import Pool
sys.path.insert(0,str(__import__('pathlib').Path(__file__).resolve().parent))
import ranked_model as rm, season_sim as ss

FAST=1.6  # a tuned deck: as good as six Power points
class Streaky(ss.Season):
    """rule: none | swap (after n wins the commander must change) | less (wins past n pay one pip less) | tougher (past n the AI is 1 Power
    stronger a win, 4 at most) | both"""
    rule='none'; n=3; switch=True
    def pick_deck(self,p):
        tier=2 if p.placing else rm.tier_of(p.points)
        allowed=[i for i,d in enumerate(p.decks) if d[1]<=rm.MAX_BRACKET[tier]]
        st=self.st.setdefault(id(p),[None,0])
        if self.rule=='swap' and st[1]>=self.n and p.group!='x':
            allowed=[i for i in allowed if i!=st[0]]
        if not allowed: i,deck=-1,(-0.2,2)
        else:
            if p.smurf:
                best=sorted(allowed,key=lambda i:-p.decks[i][0]); i=best[0]
                if self.rule in('less','both','swap') and st[1]>=self.n:
                    other=[j for j in best if j!=st[0] and p.decks[j][0]>1]
                    if other: i=other[int(self.rng.random()*len(other))]
                elif st[0] in best and p.decks[st[0]][0]>1: i=st[0]
            elif st[0] in allowed: i=st[0]
            else: i=allowed[int(self.rng.random()*len(allowed))]
            deck=p.decks[i]
        if i!=st[0]: st[0],st[1]=i,0
        return deck
    def count(self,p,won,crushed,bracket,bonus):
        st=self.st[id(p)]; before=p.points; placing=p.placing
        super().count(p,won,crushed,bracket,bonus)
        if won and self.rule in('less','both') and st[1]>=self.n and not placing:
            t=rm.tier_of(before); gain=p.points-before
            # Bronze to Gold pay 2: one less. From Platinum a win pays 1: every other win past the limit pays nothing.
            cut=1 if gain>=2 else (1 if (st[1]-self.n)%2 else 0)
            p.points=max(before,p.points-cut)
        # How fast: real games, a tuned deck wins by its player's turn 5 in 16 of 26 wins, all others in 9 of 303.
        fast=won and self.rng.random()<(.6 if st[0]>=0 and p.decks[st[0]][0]>1 else .03)
        f=self.fast.setdefault(id(p),__import__('collections').deque(maxlen=10))
        if self.rule in('fast','fast+') and fast and sum(f)>=self.n and not placing:
            gain=p.points-before
            p.points=max(before,p.points-(gain if self.rule=='fast+' else (1 if gain>=2 or sum(f)%2 else 0)))
        f.append(fast)
        st[1]=st[1]+1 if won else 0
    def against_ai(self,p):
        if self.rule in('tougher','both'):
            st=self.st.setdefault(id(p),[None,0]); more=min(max(st[1]-self.n+1,0),4)
            self.rules.extra=more
        super().against_ai(p); self.rules.extra=0

class Lad(ss.Ladder):
    extra=0
    def opponent(self,p,roll):
        t=self.table
        if self.extra:
            k=(self.extra,); self.table=tuple((min(a+self.extra,10),min(b+self.extra,10),*r) for a,b,*r in t)
        try: return super().opponent(p,roll)
        finally: self.table=t

def people(n,seed):
    ps=ss.crowd(n,seed); rng=random.Random(seed+9)
    kinds={}
    for p in rng.sample([p for p in ps if p.group in('regular','grinder')],n//10):
        kind=rng.choice(['one fast deck','three fast decks'])
        p.smurf=True; p.arrives=min(p.arrives,20)
        b=rng.choice([3,4]); k=1 if kind=='one fast deck' else 3
        p.decks=[(FAST+rng.gauss(0,.1),b) for _ in range(k)]+[(rng.gauss(0,.35),3)]
        kinds[id(p)]=kind
    for p in ps:   # half of the honest regulars own one deck, the rest two
        if id(p) not in kinds and p.group in('regular','grinder','quitter'):
            if rng.random()<.5: p.decks=p.decks+[(rng.gauss(0,.35),p.decks[0][1])]; kinds[id(p)]='honest, two decks'
            else: kinds[id(p)]='honest, one commander'
    return ps,kinds

def run(a):
    rule,n,seed=a
    w=ss.World(seed); ps,kinds=people(3000,seed)
    s=Streaky(w,ps,Lad(w,rule,rm.PROPOSED,retune=True,underdog=rm.UNDERDOG_TO[0]),seed); s.rule,s.n,s.st=rule,n,{}; s.fast={}
    s.run(); out={}
    for kind in ('one fast deck','three fast decks','honest, one commander','honest, two decks'):
        part=[p for p in ps if kinds.get(id(p))==kind and p.games>=30]
        out[kind]=(sum(p.won for p in part)/sum(p.games for p in part),statistics.fmean(min(p.points,96) for p in part),sum(p.points>=80 for p in part)/len(part))
    full=[p for p in ps if p.games>=30]
    # person strength only: does rank show the player, not the deck?
    out['order']=(ss.spearman([p.points for p in full],[p.skill for p in full]),)
    return a,out
if __name__=='__main__':
    jobs=[(r,n,sd) for r,n in (('none',3),('swap',3),('less',3),('fast',2),('fast+',2),('fast+',3)) for sd in (1,2,3)]
    with Pool(3) as p: res=p.map(run,jobs,chunksize=1)
    print(f"{'rule':12}"+''.join(f"{k:>30}" for k in ('one fast deck','three fast decks','honest, one commander','honest, two decks'))+'   rank shows player')
    for r,n in dict.fromkeys((a[0],a[1]) for a,_ in res):
        o=[x for a,x in res if a[:2]==(r,n)]
        f=lambda k,i: statistics.fmean(x[k][i] for x in o)
        print(f"{r+' '+str(n):12}"+''.join(f"{f(k,0):>10.0%} win {f(k,1):4.0f}pt {f(k,2):4.0%} My" for k in ('one fast deck','three fast decks','honest, one commander','honest, two decks'))+f"   {f('order',0):.3f}")
