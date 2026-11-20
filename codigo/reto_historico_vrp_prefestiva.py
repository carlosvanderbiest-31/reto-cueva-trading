# Historico VRP (NDX~QQQ + VIX) y Pre-festiva (SPY/QQQ/DIA). Reglas .mq5, sizing 2%/2xATR sin stop, 70/30.
import numpy as np, pandas as pd

RISK,KATR,TOPE,COSTE=2.0,2.0,1.0,0.0005
def atrw(h,l,c,n=14):
    pc=pd.Series(c).shift(1); tr=np.maximum(h-l,np.maximum((pd.Series(h)-pc).abs(),(pd.Series(l)-pc).abs())); tr.iloc[0]=h[0]-l[0]
    return tr.ewm(alpha=1/n,adjust=False).mean().values
def fnot(price,atr,peso=1.0):
    mov=KATR*atr/price; return (min(TOPE,(RISK/100)/mov)*peso) if mov>0 else 0.0
def met(rs,eq):
    r=np.array(rs)
    if len(r)==0: return dict(n=0,fb=0,fbs=0,dd=0)
    g=r[r>0].sum(); p=-r[r<0].sum(); fb=g/p if p>0 else np.inf
    rr=np.delete(r,np.argmax(r)) if len(r)>1 else r; g2=rr[rr>0].sum(); p2=-rr[rr<0].sum()
    fbs=g2/p2 if p2>0 else (np.inf if g2>0 else 0)
    eq=np.array(eq); dd=((eq-np.maximum.accumulate(eq))/np.maximum.accumulate(eq)).min()*100
    return dict(n=len(r),fb=fb,fbs=fbs,dd=dd)
def ccsv(p): d=pd.read_csv(p,parse_dates=['fecha']); return d.sort_values('fecha').reset_index(drop=True)
def cparq(p): d=pd.read_parquet(p).rename(columns={'datetime_servidor':'fecha'}); d['fecha']=pd.to_datetime(d['fecha']); return d.sort_values('fecha').reset_index(drop=True)

res={}
# ================= VRP =================
q=ccsv('datos/qqq_1d_yahoo.csv'); vix=pd.read_csv('datos/vix_cboe.csv',parse_dates=['fecha'])
q=q.merge(vix,on='fecha',how='left'); q['vix']=q['vix'].ffill()
c=q['close'].values; lr=np.log(q['close']/q['close'].shift(1))
rv=lr.rolling(21).std(ddof=1)*np.sqrt(252)*100
q['vrp']=(q['vix']**2 - rv**2)/12.0
q['p60']=q['vrp'].rolling(504,min_periods=252).quantile(0.60)
q['p40']=q['vrp'].rolling(504,min_periods=252).quantile(0.40)
q['atr']=atrw(q['high'].values,q['low'].values,c)
o=q['open'].values; n=len(q); corte=int(n*0.70)
for tramo,(a,b) in {'DENTRO':(504,corte),'FUERA':(corte,n)}.items():
    eq=1.0;curva=[1.0];rs=[];pos=False;entry=0;fe=0;held=0
    for t in range(a,b-1):
        vrp=q['vrp'].iloc[t]; p60=q['p60'].iloc[t]; p40=q['p40'].iloc[t]
        if np.isnan(vrp) or np.isnan(p60) or np.isnan(q['atr'].iloc[t]): continue
        if pos:
            held+=1
            if vrp<p40 or held>=21:
                px=o[t+1]; r=fe*(px/entry-1)-fe*2*COSTE; eq*=(1+r); rs.append(r); curva.append(eq); pos=False
        if (not pos) and vrp>p60:
            entry=o[t+1]; fe=fnot(entry,q['atr'].iloc[t]); pos=True; held=0
    res[f'VRP (QQQ+VIX) {tramo}']=met(rs,curva)

# ================= PRE-FESTIVA =================
fest=open('datos/festivos_us.txt').read().strip().split(',')
festset=set(pd.to_datetime(fest, format='%Y.%m.%d'))
def prefestiva(path, cargador, peso=1/3):
    d=cargador(path)
    c=d['close'].values; d['sma']=pd.Series(c).rolling(200).mean(); d['atr']=atrw(d['high'].values,d['low'].values,c)
    fechas=list(d['fecha']); idxpre=[]
    fset=sorted(festset)
    tdias=pd.DatetimeIndex(fechas)
    for H in fset:
        prev=tdias[tdias<H]
        if len(prev)==0: continue
        pre=prev[-1]  # sesion pre-festiva (faltan==0)
        i=tdias.get_loc(pre)
        if i>=1: idxpre.append(i)
    idxpre=sorted(set(idxpre))
    n=len(d); corte=int(n*0.70); out={}
    for tramo,(a,b) in {'DENTRO':(200,corte),'FUERA':(corte,n)}.items():
        eq=1.0;curva=[1.0];rs=[]
        for i in idxpre:
            if i<a or i>=b: continue
            ent=i-1  # faltan==1: entrada al cierre
            if np.isnan(d['sma'].iloc[ent]) or np.isnan(d['atr'].iloc[ent]): continue
            if d['close'].iloc[ent] <= d['sma'].iloc[ent]: continue   # filtro SMA200
            entry=d['close'].iloc[ent]; exitp=d['close'].iloc[i]      # salida al cierre pre-festivo
            fe=fnot(entry,d['atr'].iloc[ent],peso); r=fe*(exitp/entry-1)-fe*2*COSTE
            eq*=(1+r); rs.append(r); curva.append(eq)
        out[tramo]=met(rs,curva)
    return out
legs={'Pre-festiva SPY':('datos/spy_1d_yahoo.csv',ccsv),'Pre-festiva QQQ':('datos/qqq_1d_yahoo.csv',ccsv),'Pre-festiva DIA(Dow)':('datos_limpios/norgate/D1/DIA.parquet',cparq)}
for nm,(p,cg) in legs.items():
    r=prefestiva(p,cg); res[f'{nm} DENTRO']=r['DENTRO']; res[f'{nm} FUERA']=r['FUERA']

print(f"{'Estrategia / tramo':28} {'ops':>4} {'FB':>6} {'FBsinmej':>8} {'caidaDD%':>9}")
for nm,x in res.items():
    print(f"{nm:28} {x['n']:>4} {x['fb']:>6.2f} {x['fbs']:>8.2f} {x['dd']:>8.1f}%")
