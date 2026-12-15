"""
Idea A · IWM · RSI(2) reversion CON stop 2xATR (elegido por la cueva a pedido del trader).
Fase 04 del metodo TIS con la medida estandar: 1% de riesgo fijo al stop, 70/30, con costes.

Regla:
  Entrada: RSI(2)[t] < 10 Y close[t] > MA200[t]  -> compro open[t+1]; stop = entrada - 2*ATR(14)[t]
  Salida : close[k] > MA5[k] -> vendo open[k+1]   ; o stop intradia si low[k] <= stop
Costes ETF 0,02% por lado (supuesto METODO). RSI(2)/ATR(14) Wilder; MA200/MA5 simples.
"""
import os
import numpy as np
import pandas as pd

AQ = os.path.dirname(__file__)
F = os.path.join(AQ, "..", "datos_limpios", "norgate", "D1", "IWM.parquet")
COST = 0.0002
RISK = 0.01
RSI_THR = 7   # fase 05: centro de meseta (original declarado 10)
MA_EXIT = 8   # fase 05: centro de meseta (original declarado 5)

def wilder_rsi(close, n=2):
    d = np.diff(close, prepend=close[0]); up = np.clip(d, 0, None); dn = np.clip(-d, 0, None)
    au = pd.Series(up).ewm(alpha=1/n, adjust=False).mean().to_numpy()
    ad = pd.Series(dn).ewm(alpha=1/n, adjust=False).mean().to_numpy()
    return 100 - 100/(1 + np.where(ad == 0, np.inf, au/np.where(ad == 0, 1, ad)))

def atr(high, low, close, n=14):
    pc = np.roll(close, 1); pc[0] = close[0]
    tr = np.maximum(high-low, np.maximum(np.abs(high-pc), np.abs(low-pc)))
    return pd.Series(tr).ewm(alpha=1/n, adjust=False).mean().to_numpy()

def cuatro(Rs, dd):
    Rs = np.array(Rs)
    if len(Rs) == 0: return None
    pos = Rs[Rs > 0].sum(); neg = -Rs[Rs < 0].sum()
    pf = pos/neg if neg > 0 else np.inf
    best = Rs.max(); pf_nb = (Rs[(Rs > 0) & (Rs != best)].sum())/neg if neg > 0 else np.inf
    c = int(pf >= 1.3) + int(len(Rs) >= 30) + int(dd*100 < 20) + int(pf_nb > 1)
    return dict(pf=pf, n=len(Rs), dd=dd*100, pf_nb=pf_nb, win=(Rs > 0).mean()*100, cond=c)

def seg(close, high, low, openp, rsi2, ma200, ma5, a14, lo, hi):
    eq = 1.0; peak = 1.0; dd = 0.0; Rs = []; pos = False; entry = stop = rp = 0.0
    for t in range(lo, hi):
        if pos:
            if low[t] <= stop:
                r = (stop-entry)/entry - 2*COST; eq *= (1+RISK*(r/rp)); Rs.append(r/rp); pos = False
            elif close[t] > ma5[t] and t+1 < hi:
                r = (openp[t+1]-entry)/entry - 2*COST; eq *= (1+RISK*(r/rp)); Rs.append(r/rp); pos = False
            elif t == hi-1:
                r = (close[t]-entry)/entry - 2*COST; eq *= (1+RISK*(r/rp)); Rs.append(r/rp); pos = False
        if (not pos) and rsi2[t] < RSI_THR and close[t] > ma200[t] and t+1 < hi:
            e = openp[t+1]; s = e - 2*a14[t]
            if np.isfinite(s) and s < e: entry = e; stop = s; rp = (e-s)/e; pos = True
        peak = max(peak, eq); dd = max(dd, (peak-eq)/peak)
    return cuatro(Rs, dd)

def main():
    df = pd.read_parquet(F).rename(columns={"datetime_servidor": "time"})
    df = df[["time", "open", "high", "low", "close"]].dropna().reset_index(drop=True)
    close = df["close"].to_numpy(float); high = df["high"].to_numpy(float)
    low = df["low"].to_numpy(float); openp = df["open"].to_numpy(float)
    rsi2 = wilder_rsi(close, 2); a14 = atr(high, low, close, 14)
    ma200 = pd.Series(close).rolling(200).mean().to_numpy()
    ma5 = pd.Series(close).rolling(MA_EXIT).mean().to_numpy()
    n = len(df); cut = int(n*0.70)
    rin = seg(close, high, low, openp, rsi2, ma200, ma5, a14, 200, cut)
    rout = seg(close, high, low, openp, rsi2, ma200, ma5, a14, cut, n)
    out = [f"IWM RSI(2) + stop 2xATR · 1% riesgo · costes 0,02%/lado · corte {df['time'].iloc[cut]}"]
    for nm, r in (("DENTRO 70%", rin), ("FUERA 30%", rout)):
        if r is None: out.append(f"{nm}: sin ops"); continue
        out.append(f"{nm}: PF {r['pf']:.2f} · ops {r['n']} · caidaMax {r['dd']:.1f}% · "
                   f"PFsinMejor {r['pf_nb']:.2f} · acierto {r['win']:.0f}% · {r['cond']}/4")
    out.append(f"VEREDICTO FASE 04 (fuera de muestra): {rout['cond']}/4" if rout else "sin ops")
    txt = "\n".join(out); print(txt)
    with open(os.path.join(AQ, "..", "resultados", "iwm_rsi2.txt"), "w", encoding="utf-8") as fh:
        fh.write(txt)

if __name__ == "__main__":
    main()
