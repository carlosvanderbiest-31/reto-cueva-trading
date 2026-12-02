# Las 5 estrategias del Reto sobre los datos del BROKER (MetaTrader VT Markets, ~2.7 anios).
# Muestra corta: periodo completo, sin 70/30. Numeros orientativos, no veredicto TIS.
import numpy as np, pandas as pd
RISK,KATR,TOPE,COSTE=2.0,2.0,1.0,0.0005
def atrw(h,l,c,n=14):
    pc=pd.Series(c).shift(1); tr=np.maximum(h-l,np.maximum((pd.Series(h)-pc).abs(),(pd.Series(l)-pc).abs())); tr.iloc[0]=h[0]-l[0]
    return tr.ewm(alpha=1/n,adjust=False).mean().values
def fnot(p,a,peso=1.0):
    mov=KATR*a/p; return (min(TOPE,(RISK/100)/mov)*peso) if mov>0 else 0.0
def met(rs,eq):
    r=np.array(rs)
    if len(r)==0: return (0,0,0,0)
    g=r[r>0].sum(); p=-r[r<0].sum(); fb=g/p if p>0 else np.inf
    rr=np.delete(r,np.argmax(r)) if len(r)>1 else r; g2=rr[rr>0].sum(); p2=-rr[rr<0].sum()
    fbs=g2/p2 if p2>0 else (np.inf if g2>0 else 0)
    eq=np.array(eq); dd=((eq-np.maximum.accumulate(eq))/np.maximum.accumulate(eq)).min()*100
    return (len(r),fb,fbs,dd)
def load(fn): d=pd.read_csv(f'datos/mt/{fn}.csv',parse_dates=['fecha']); return d.sort_values('fecha').reset_index(drop=True)
out={}

# IBS en NAS100.
d=load('nas100'); h,l,c=d['high'].values,d['low'].values,d['close'].values; rng=h-l
ibs=np.where(rng>0,(c-l)/rng,0.5); sma=pd.Series(c).rolling(200).mean().values; atr=atrw(h,l,c); o=d['open'].values
eq=1.0;cu=[1.0];rs=[];pos=False;ent=0;fe=0
for t in range(200,len(d)-1):
    if np.isnan(sma[t]) or np.isnan(atr[t]) or atr[t]<=0: continue
    if pos and ibs[t]>0.80:
        r=fe*(o[t+1]/ent-1)-fe*2*COSTE; eq*=1+r; rs.append(r); cu.append(eq); pos=False
    if (not pos) and ibs[t]<0.20 and c[t]>sma[t]:
        ent=o[t+1]; fe=fnot(ent,atr[t]); pos=True
out['IBS (NAS100.)']=met(rs,cu)

# Double7 en SMH
d=load('smh'); c=d['close'].values; o=d['open'].values; atr=atrw(d['high'].values,d['low'].values,c)
mn=pd.Series(c).rolling(7).min().values; mx=pd.Series(c).rolling(7).max().values; sma=pd.Series(c).rolling(200).mean().values
eq=1.0;cu=[1.0];rs=[];pos=False;ent=0;fe=0
for t in range(200,len(d)-1):
    if np.isnan(sma[t]) or np.isnan(atr[t]) or atr[t]<=0: continue
    if pos and c[t]>=mx[t]:
        r=fe*(o[t+1]/ent-1)-fe*2*COSTE; eq*=1+r; rs.append(r); cu.append(eq); pos=False
    if (not pos) and c[t]<=mn[t] and c[t]>sma[t]:
        ent=o[t+1]; fe=fnot(ent,atr[t]); pos=True
out['Double7 (SMH)']=met(rs,cu)

# King Keltner oro y plata
for fn,nm in [('xau','King Keltner oro'),('xag','King Keltner plata')]:
    d=load(fn); h,l,c=d['high'].values,d['low'].values,d['close'].values
    tip=(h+l+c)/3; cen=pd.Series(tip).rolling(40).mean().values
    pc=pd.Series(c).shift(1); tr=np.maximum(h-l,np.maximum((pd.Series(h)-pc).abs(),(pd.Series(l)-pc).abs())); tr.iloc[0]=h[0]-l[0]
    rango=tr.rolling(40).mean().values; nivelL=cen+1.0*rango; dire=pd.Series(cen).diff().values; atr=atrw(h,l,c)
    eq=1.0;cu=[1.0];rs=[];pos=False;ent=0;fe=0
    for t in range(41,len(d)):
        if np.isnan(nivelL[t-1]) or np.isnan(atr[t]) or atr[t]<=0: continue
        if pos and l[t]<=cen[t-1]:
            px=cen[t-1]; r=fe*(px/ent-1)-fe*2*COSTE; eq*=1+r; rs.append(r); cu.append(eq); pos=False
        if (not pos) and dire[t-1]>0 and h[t]>=nivelL[t-1]:
            ent=nivelL[t-1]; fe=fnot(ent,atr[t],0.5); pos=True
    out[nm]=met(rs,cu)

# VRP en NAS100. + VIX.N
d=load('nas100'); vixn=load('vixn').rename(columns={'close':'vix'})[['fecha','vix']]
d=d.merge(vixn,on='fecha',how='left'); d['vix']=d['vix'].ffill()
c=d['close'].values; o=d['open'].values; lr=np.log(d['close']/d['close'].shift(1))
rv=lr.rolling(21).std(ddof=1)*np.sqrt(252)*100; vrp=((d['vix']**2-rv**2)/12.0)
p60=vrp.rolling(504,min_periods=252).quantile(0.60).values; p40=vrp.rolling(504,min_periods=252).quantile(0.40).values
atr=atrw(d['high'].values,d['low'].values,c); vrp=vrp.values
eq=1.0;cu=[1.0];rs=[];pos=False;ent=0;fe=0;held=0
for t in range(len(d)-1):
    if np.isnan(vrp[t]) or np.isnan(p60[t]) or np.isnan(atr[t]): continue
    if pos:
        held+=1
        if vrp[t]<p40[t] or held>=21:
            r=fe*(o[t+1]/ent-1)-fe*2*COSTE; eq*=1+r; rs.append(r); cu.append(eq); pos=False
    if (not pos) and vrp[t]>p60[t]:
        ent=o[t+1]; fe=fnot(ent,atr[t]); pos=True; held=0
out['VRP (NAS100.+VIX.N)']=met(rs,cu)

# Pre-festiva
fest=set(pd.to_datetime(open('datos/festivos_us.txt').read().strip().split(','),format='%Y.%m.%d'))
for fn,nm in [('sp500','Pre-festiva SP500.'),('nas100','Pre-festiva NAS100.'),('dj30','Pre-festiva DJ30.')]:
    d=load(fn); c=d['close'].values; sma=pd.Series(c).rolling(200).mean().values; atr=atrw(d['high'].values,d['low'].values,c)
    td=pd.DatetimeIndex(d['fecha']); idxpre=[]
    for H in sorted(fest):
        prev=td[td<H]
        if len(prev):
            i=td.get_loc(prev[-1])
            if i>=1: idxpre.append(i)
    eq=1.0;cu=[1.0];rs=[]
    for i in sorted(set(idxpre)):
        ent=i-1
        if ent<200 or np.isnan(sma[ent]) or np.isnan(atr[ent]): continue
        if c[ent]<=sma[ent]: continue
        fe=fnot(c[ent],atr[ent],1/3); r=fe*(c[i]/c[ent]-1)-fe*2*COSTE; eq*=1+r; rs.append(r); cu.append(eq)
    out[nm]=met(rs,cu)

print(f"{'Estrategia (datos broker)':28} {'ops':>4} {'FB':>6} {'FBsinmej':>8} {'caidaDD%':>9}")
for nm,(n,fb,fbs,dd) in out.items():
    print(f"{nm:28} {n:>4} {fb:>6.2f} {fbs:>8.2f} {dd:>8.1f}%")
