# Historico de 3 estrategias del Reto con datos largos (replica fiel de las reglas .mq5)
# IBS (QQQ~NDX), Double7 (SMH), King Keltner (XAUUSD + XAGUSD). Sizing 2% / 2xATR sin stop (salida por senal).
import numpy as np, pandas as pd

RISK, KATR, TOPE, COSTE_LADO = 2.0, 2.0, 1.0, 0.0005

def atr_wilder(h,l,c,n=14):
    pc=pd.Series(c).shift(1)
    tr=np.maximum(h-l, np.maximum((pd.Series(h)-pc).abs(),(pd.Series(l)-pc).abs()))
    tr.iloc[0]=h[0]-l[0]
    return tr.ewm(alpha=1/n, adjust=False).mean().values

def fnot(price, atr, peso):  # fraccion de nocional (equity) del robot
    mov=KATR*atr/price
    return min(TOPE, (RISK/100.0)/mov)*peso if mov>0 else 0.0

def metricas(trades, eq):
    r=np.array([t['r'] for t in trades])
    if len(r)==0: return dict(n=0,fb=0,fbs=0,dd=0)
    g=r[r>0].sum(); p=-r[r<0].sum(); fb=g/p if p>0 else np.inf
    rr=np.delete(r,np.argmax(r)) if len(r)>1 else r
    g2=rr[rr>0].sum(); p2=-rr[rr<0].sum(); fbs=g2/p2 if p2>0 else (np.inf if g2>0 else 0)
    dd=((eq-np.maximum.accumulate(eq))/np.maximum.accumulate(eq)).min()*100
    return dict(n=len(r),fb=fb,fbs=fbs,dd=dd)

def correr(nombre, df, senal_entrada, senal_salida, fill_entrada, precio_salida, peso=1.0, warm=200):
    o,h,l,c=df['open'].values,df['high'].values,df['low'].values,df['close'].values
    atr=atr_wilder(h,l,c)
    n=len(df); corte=int(n*0.70)
    out={}
    for tramo,(a,b) in {'DENTRO':(warm,corte),'FUERA':(corte,n)}.items():
        eq=1.0; curva=[1.0]; trades=[]; pos=False; entry=0; fent=0
        for t in range(a,b-1):
            if np.isnan(atr[t]) or atr[t]<=0: continue
            if pos and senal_salida(df,t,atr):
                px=precio_salida(df,t); ret=px/entry-1
                eq*= (1+ fent*ret - fent*2*COSTE_LADO); trades.append({'r':fent*ret-fent*2*COSTE_LADO}); curva.append(eq); pos=False
            if (not pos) and senal_entrada(df,t,atr):
                entry=fill_entrada(df,t); fent=fnot(entry,atr[t],peso); pos=True
        out[tramo]=metricas(trades, np.array(curva))
        out[tramo]['rango']=f"{df['fecha'].iloc[a].date()}->{df['fecha'].iloc[b-1].date()}"
    return out

def cargar_csv(p):
    d=pd.read_csv(p,parse_dates=['fecha']); return d.sort_values('fecha').reset_index(drop=True)
def cargar_parq(p):
    d=pd.read_parquet(p).rename(columns={'datetime_servidor':'fecha'}); d['fecha']=pd.to_datetime(d['fecha']); return d.sort_values('fecha').reset_index(drop=True)

def ibs(df):
    h,l,c=df['high'].values,df['low'].values,df['close'].values; rng=h-l
    df['ibs']=np.where(rng>0,(c-l)/rng,0.5); df['sma']=pd.Series(c).rolling(200).mean()
def precancel(): pass

resultados={}

# ---- IBS en QQQ ----
d=cargar_csv('datos/qqq_1d_yahoo.csv'); ibs(d)
resultados['IBS (QQQ~NDX)']=correr('IBS',d,
    lambda df,t,a: df['ibs'].iloc[t]<0.20 and df['close'].iloc[t]>df['sma'].iloc[t],
    lambda df,t,a: df['ibs'].iloc[t]>0.80,
    lambda df,t: df['open'].iloc[t+1], lambda df,t: df['open'].iloc[t+1], warm=200)

# ---- Double7 en SMH ----
d=cargar_parq('datos_limpios/norgate/D1/SMH.parquet')
c=d['close'].values; d['min7']=pd.Series(c).rolling(7).min(); d['max7']=pd.Series(c).rolling(7).max(); d['sma']=pd.Series(c).rolling(200).mean()
resultados['Double7 (SMH)']=correr('Double7',d,
    lambda df,t,a: df['close'].iloc[t]<=df['min7'].iloc[t] and df['close'].iloc[t]>df['sma'].iloc[t],
    lambda df,t,a: df['close'].iloc[t]>=df['max7'].iloc[t],
    lambda df,t: df['open'].iloc[t+1], lambda df,t: df['open'].iloc[t+1], warm=200)

# ---- King Keltner en oro y plata ----
def keltner(d):
    h,l,c=d['high'].values,d['low'].values,d['close'].values
    tip=(h+l+c)/3; d['cen']=pd.Series(tip).rolling(40).mean()
    pc=pd.Series(c).shift(1); tr=np.maximum(h-l,np.maximum((pd.Series(h)-pc).abs(),(pd.Series(l)-pc).abs())); tr.iloc[0]=h[0]-l[0]
    d['rango']=tr.rolling(40).mean()
    d['nivelL']=d['cen']+1.0*d['rango']; d['dir']=d['cen'].diff()
for s,nm in [('XAUUSD','King Keltner oro'),('XAGUSD','King Keltner plata')]:
    d=cargar_parq(f'datos_limpios/darwinex/D1/{s}.parquet'); keltner(d)
    # entrada: dir>0 y high de hoy alcanza nivelL(ayer); fill a nivelL. salida: low<=cen(ayer); fill a cen.
    resultados[nm]=correr(nm,d,
        lambda df,t,a: df['dir'].iloc[t-1]>0 and df['high'].iloc[t]>=df['nivelL'].iloc[t-1] and not np.isnan(df['nivelL'].iloc[t-1]),
        lambda df,t,a: df['low'].iloc[t]<=df['cen'].iloc[t-1],
        lambda df,t: df['nivelL'].iloc[t-1], lambda df,t: df['cen'].iloc[t-1], peso=0.5, warm=60)

print(f"{'Estrategia':22} {'tramo':6} {'ops':>4} {'FB':>6} {'FBsinmej':>8} {'caidaDD%':>9}  rango")
for nm,r in resultados.items():
    for tr in ('DENTRO','FUERA'):
        x=r[tr]; print(f"{nm:22} {tr:6} {x['n']:>4} {x['fb']:>6.2f} {x['fbs']:>8.2f} {x['dd']:>8.1f}%  {x.get('rango','')}")
