"""Test run of three safe-to-spend methods: 200 made-up people for each of 5 pay patterns, 52 weeks each,
with and without surprise costs. The rules are the same as safe_to_spend_experiment.py."""
import json,random,statistics as st,importlib.util,sys
sys.argv=['x']
s=importlib.util.spec_from_file_location('e','safe_to_spend_experiment.py');e=importlib.util.module_from_spec(s);s.loader.exec_module(e)
SE=200; base=e.person; cache={}
def shocked(p,seed):
    m,pay,b,w=base(p,seed); b=b[:]; r=random.Random(f'shock-{p}-{seed}')
    # about two surprise costs a year, each 10 to 30% of a month's pay. Bills are known ahead, surprises are not.
    sh=[0.0]*e.DAYS
    for d in range(e.DAYS):
        if r.random()<2/364: sh[d]=m*r.uniform(.10,.30)
    return m,pay,b,w,sh
def run(method,p,seed,shock):
    k=(p,seed)
    if not shock:
        e.person=base; return e.run(method,p,seed)
    m,pay,b,w,sh=shocked(p,seed)
    # a surprise removes cash on the day without any warning: model it as negative pay hidden from the method
    pay2=[a-x for a,x in zip(pay,sh)]
    e.person=lambda *_:(m,pay2,b,w); r=e.run(method,p,seed); e.person=base; return r
out={}
rng=random.Random(7)
for shock in (0,1):
    for meth in e.METHODS:
        for p in e.PATTERNS: out[(shock,meth,p)]=[run(meth,p,i,shock) for i in range(SE)]
def ci(x,n=2000):
    k=len(x); b=sorted(sum(x[int(rng.random()*k)] for _ in range(k))/k for _ in range(n)); return st.mean(x),b[int(.025*n)],b[int(.975*n)]
res={}
for shock in (0,1):
    for meth in e.METHODS:
        al=[r for p in e.PATTERNS for r in out[(shock,meth,p)]]
        res[f'{shock}|{meth}']={'short':ci([r['short'] for r in al]),'met':ci([r['met'] for r in al]),'unused':ci([r['unused'] for r in al]),'any':100*st.mean(r['events']>0 for r in al),'by':{p:[st.mean(r[k] for r in out[(shock,meth,p)]) for k in('short','met','unused')] for p in e.PATTERNS}}
    a=[r['short'] for p in e.PATTERNS for r in out[(shock,e.METHODS[0],p)]]
    for m2 in e.METHODS[1:]:
        c=[r['short'] for p in e.PATTERNS for r in out[(shock,m2,p)]]; res[f'{shock}|diff|{m2}']=ci([x-y for x,y in zip(a,c)]); res[f'{shock}|worse|{m2}']=100*st.mean(y>x+1e-9 for x,y in zip(a,c))
json.dump(res,open('bigrun.json','w'),indent=1)
for k,v in res.items(): print(k, v if not isinstance(v,dict) else {a:([round(z,2) for z in b] if isinstance(b,tuple) else b if not isinstance(b,dict) else {q:[round(z,1) for z in w] for q,w in b.items()}) for a,b in v.items()})
