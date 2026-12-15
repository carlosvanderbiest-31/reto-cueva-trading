"""
Ideas A, B, C · fase 02 (AED, 70%) + fase 04 (backtest 70/30 con costes).
Tres ideas NUEVAS e independientes (una ficha cada una).

A · IWM  RSI(2): compro si RSI2<10 y close>MA200; salgo si close>MA5; sin stop. H=5.
B · XAUUSD ruptura 20d: compro si close>max(high 20 previas); salgo si close<MA20; stop 2xATR. H=20.
C · SPY gap: compro si open<=close_prev*0.99 y close_prev>MA200; salgo a 3 dias; stop 1.5xATR. H=3.

Costes por defecto (METODO): ETF/indice/metal 0,02% por lado. Placebo 1000 sorteos semilla 42.
Fase 04: B y C con 1% de riesgo al stop; A sin stop -> fraccion fija (todo dentro), PF por retorno.
"""
import os
import numpy as np
import pandas as pd

AQ = os.path.dirname(__file__)
DL = os.path.join(AQ, "..", "datos_limpios")
COST = 0.0002
SEED = 42

def load(path):
    df = pd.read_parquet(path).rename(columns={"datetime_servidor": "time"})
    return df[["time", "open", "high", "low", "close"]].dropna().reset_index(drop=True)

def sma(x, n): return pd.Series(x).rolling(n).mean().to_numpy()
def wilder_rsi(close, n=2):
    d = np.diff(close, prepend=close[0]); up = np.clip(d, 0, None); dn = np.clip(-d, 0, None)
    au = pd.Series(up).ewm(alpha=1/n, adjust=False).mean().to_numpy()
    ad = pd.Series(dn).ewm(alpha=1/n, adjust=False).mean().to_numpy()
    return 100 - 100/(1 + np.where(ad == 0, np.inf, au/np.where(ad == 0, 1, ad)))
def atr(high, low, close, n=14):
    pc = np.roll(close, 1); pc[0] = close[0]
    tr = np.maximum(high-low, np.maximum(np.abs(high-pc), np.abs(low-pc)))
    return pd.Series(tr).ewm(alpha=1/n, adjust=False).mean().to_numpy()

# ---- AED generico (mide retorno forward de una senal vs cualquier vela) ----
def aed(time, entry_px, exit_px_at_h, mask, H, years):
    # entry_px[t], exit_px_at_h(t)->precio a H velas; retorno = exit/entry-1-2*COST
    n = len(entry_px)
    val = np.where(~np.isnan(entry_px))[0]; val = val[val < n - H]
    def ret(idx): return exit_px_at_h[idx] / entry_px[idx] - 1 - 2*COST
    base = ret(val).mean()
    sig = np.where(mask)[0]; sig = sig[sig < n - H]
    casos = []; last = -10**9
    for s in sig:
        if s - last < H: continue
        casos.append(s); last = s
    casos = np.array(casos, int)
    nca = len(casos)
    if nca == 0: return None
    sg = ret(casos).mean()
    rng = np.random.default_rng(SEED); allret = ret(val)
    pl = np.array([rng.choice(allret, size=nca, replace=False).mean() for _ in range(1000)])
    p = float((pl >= sg).mean())
    yok = yt = 0
    for y in np.unique(years[casos]):
        cy = casos[years[casos] == y]
        if len(cy) < 5: continue
        yt += 1
        vy = val[years[val] == y]
        if vy.size and ret(cy).mean() > ret(vy).mean(): yok += 1
    cond = int(nca >= 30) + int(sg - base > 0) + int(p < 0.05) + int(yt > 0 and yok >= yt/2)
    return dict(n=nca, sg=sg, base=base, edge=sg-base, p=p, yok=yok, yt=yt, cond=cond)

def cuatro(Rs, maxdd, en_R=True):
    Rs = np.array(Rs)
    if len(Rs) == 0: return None
    pos = Rs[Rs > 0].sum(); neg = -Rs[Rs < 0].sum()
    pf = pos/neg if neg > 0 else np.inf
    best = Rs.max(); pf_nb = (Rs[(Rs > 0) & (Rs != best)].sum())/neg if neg > 0 else np.inf
    c = int(pf >= 1.3) + int(len(Rs) >= 30) + int(maxdd*100 < 20) + int(pf_nb > 1)
    return dict(pf=pf, n=len(Rs), dd=maxdd*100, pf_nb=pf_nb, win=(Rs > 0).mean()*100, cond=c)

# ---------------- IDEA A · IWM RSI2 (sin stop, fraccion fija) ----------------
def idea_A(df):
    close = df["close"].to_numpy(float); openp = df["open"].to_numpy(float)
    rsi2 = wilder_rsi(close, 2); ma200 = sma(close, 200); ma5 = sma(close, 5)
    years = pd.to_datetime(df["time"]).dt.year.to_numpy()
    n = len(df); cut = int(n*0.70); H = 5
    mask = (rsi2 < 10) & (close > ma200)
    # AED en 70%: retorno close->close a H
    exitH = np.full(n, np.nan); exitH[:n-H] = close[H:]
    a = aed(df["time"].to_numpy()[:cut], np.where(np.arange(n) < cut, close, np.nan)[:cut],
            np.concatenate([close[H:], [np.nan]*H])[:cut], mask[:cut], H, years[:cut])
    # backtest fraccion fija
    def seg(lo, hi):
        eq = 1.0; peak = 1.0; dd = 0.0; Rs = []; pos = False; entry = 0.0
        for t in range(lo, hi):
            if pos:
                if close[t] > ma5[t] and t+1 < hi:
                    r = openp[t+1]/entry - 1 - 2*COST; eq *= (1+r); Rs.append(r); pos = False
                elif t == hi-1:
                    r = close[t]/entry - 1 - 2*COST; eq *= (1+r); Rs.append(r); pos = False
                else:
                    cur = eq*(close[t]/entry); peak = max(peak, cur); dd = max(dd, (peak-cur)/peak)
            if (not pos) and mask[t] and t+1 < hi:
                entry = openp[t+1]; pos = True
            peak = max(peak, eq); dd = max(dd, (peak-eq)/peak)
        return cuatro(Rs, dd)
    return a, seg(200, cut), seg(cut, n), str(df["time"].iloc[cut])

# ---------------- IDEA B · XAUUSD ruptura 20d (stop 2xATR, 1% riesgo) --------
def idea_B(df):
    close = df["close"].to_numpy(float); high = df["high"].to_numpy(float)
    low = df["low"].to_numpy(float); openp = df["open"].to_numpy(float)
    max20 = pd.Series(high).rolling(20).max().shift(1).to_numpy()
    ma20 = sma(close, 20); a14 = atr(high, low, close, 14)
    years = pd.to_datetime(df["time"]).dt.year.to_numpy()
    n = len(df); cut = int(n*0.70); H = 20
    mask = close > max20
    a = aed(df["time"].to_numpy()[:cut], np.where(np.arange(n) < cut, close, np.nan)[:cut],
            np.concatenate([close[H:], [np.nan]*H])[:cut], mask[:cut], H, years[:cut])
    def seg(lo, hi):
        eq = 1.0; peak = 1.0; dd = 0.0; Rs = []; pos = False; entry = stop = rp = 0.0
        for t in range(lo, hi):
            if pos:
                if low[t] <= stop:
                    r = (stop-entry)/entry - 2*COST; eq *= (1+0.01*(r/rp)); Rs.append(r/rp); pos = False
                elif close[t] < ma20[t] and t+1 < hi:
                    r = (openp[t+1]-entry)/entry - 2*COST; eq *= (1+0.01*(r/rp)); Rs.append(r/rp); pos = False
                elif t == hi-1:
                    r = (close[t]-entry)/entry - 2*COST; eq *= (1+0.01*(r/rp)); Rs.append(r/rp); pos = False
            if (not pos) and mask[t] and t+1 < hi:
                e = openp[t+1]; s = e - 2*a14[t]
                if np.isfinite(s) and s < e: entry = e; stop = s; rp = (e-s)/e; pos = True
            peak = max(peak, eq); dd = max(dd, (peak-eq)/peak)
        return cuatro(Rs, dd)
    return a, seg(200, cut), seg(cut, n), str(df["time"].iloc[cut])

# ---------------- IDEA C · SPY gap (stop 1.5xATR, 1% riesgo, salida 3d) ------
def idea_C(df):
    close = df["close"].to_numpy(float); high = df["high"].to_numpy(float)
    low = df["low"].to_numpy(float); openp = df["open"].to_numpy(float)
    ma200 = sma(close, 200); a14 = atr(high, low, close, 14)
    years = pd.to_datetime(df["time"]).dt.year.to_numpy()
    n = len(df); cut = int(n*0.70); H = 3
    prev_close = np.roll(close, 1); prev_ma200 = np.roll(ma200, 1)
    mask = (openp <= prev_close*0.99) & (prev_close > prev_ma200)
    mask[0] = False
    # AED: entrada al open[t], salida close[t+H-1]; vs cualquier dia open->close+H-1
    entry_px = openp.copy().astype(float)
    exitH = np.concatenate([close[H-1:], [np.nan]*(H-1)])  # close[t+H-1]
    a = aed(df["time"].to_numpy()[:cut], np.where(np.arange(n) < cut, entry_px, np.nan)[:cut],
            exitH[:cut], mask[:cut], H, years[:cut])
    def seg(lo, hi):
        eq = 1.0; peak = 1.0; dd = 0.0; Rs = []; pos = False; entry = stop = rp = 0.0; hold = 0
        for t in range(lo, hi):
            if pos:
                if low[t] <= stop:
                    r = (stop-entry)/entry - 2*COST; eq *= (1+0.01*(r/rp)); Rs.append(r/rp); pos = False
                else:
                    hold += 1
                    if hold >= H or t == hi-1:
                        r = (close[t]-entry)/entry - 2*COST; eq *= (1+0.01*(r/rp)); Rs.append(r/rp); pos = False
            if (not pos) and mask[t]:
                e = openp[t]; s = e - 1.5*a14[t-1] if t > 0 else np.nan
                if np.isfinite(s) and s < e:
                    entry = e; stop = s; rp = (e-s)/e; pos = True; hold = 0
                    if low[t] <= stop:  # stop el mismo dia de entrada
                        r = (stop-entry)/entry - 2*COST; eq *= (1+0.01*(r/rp)); Rs.append(r/rp); pos = False
            peak = max(peak, eq); dd = max(dd, (peak-eq)/peak)
        return cuatro(Rs, dd)
    return a, seg(200, cut), seg(cut, n), str(df["time"].iloc[cut])

def pinta(nombre, a, rin, rout, fc, out):
    out.append(f"\n########## {nombre} ##########")
    if a is None:
        out.append("FASE 02: sin casos suficientes");
    else:
        out.append(f"FASE 02 (70%): casos {a['n']} · senal {a['sg']*100:+.3f}% · base {a['base']*100:+.3f}% · "
                   f"ventaja {a['edge']*100:+.3f}% · placebo p={a['p']:.3f} · anios {a['yok']}/{a['yt']} · {a['cond']}/4")
    for nm, r in (("DENTRO 70%", rin), ("FUERA 30%", rout)):
        if r is None: out.append(f"{nm}: sin ops"); continue
        out.append(f"{nm}: PF {r['pf']:.2f} · ops {r['n']} · caidaMax {r['dd']:.1f}% · "
                   f"PFsinMejor {r['pf_nb']:.2f} · acierto {r['win']:.0f}% · {r['cond']}/4")
    f02 = "APRUEBA" if (a and a['cond'] == 4) else "NO APRUEBA"
    out.append(f"VEREDICTO fase 02: {f02}  (corte {fc})")

def main():
    out = []
    a, i, o, fc = idea_A(load(os.path.join(DL, "norgate", "D1", "IWM.parquet")))
    pinta("A · IWM RSI(2)", a, i, o, fc, out)
    a, i, o, fc = idea_B(load(os.path.join(DL, "darwinex", "D1", "XAUUSD.parquet")))
    pinta("B · XAUUSD ruptura 20d", a, i, o, fc, out)
    a, i, o, fc = idea_C(load(os.path.join(DL, "norgate", "D1", "SPY.parquet")))
    pinta("C · SPY gap -1%", a, i, o, fc, out)
    txt = "\n".join(out); print(txt)
    with open(os.path.join(AQ, "..", "resultados", "ideas_abc.txt"), "w", encoding="utf-8") as fh:
        fh.write(txt)

if __name__ == "__main__":
    main()
