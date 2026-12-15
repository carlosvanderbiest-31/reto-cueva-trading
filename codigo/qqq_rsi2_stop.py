"""
Opcion A · QQQ · RSI(2) reversion SIN filtro MA200, CON stop 2xATR.
Idea nueva (distinta de qqq_rsi2.md, que lleva MA200 y no lleva stop).

Fase 02 (AED) + Fase 04 (backtest) del metodo TIS, en un solo motor.
  - RSI(2) Wilder, ATR(14) Wilder, MA5 simple (estandar METODO.md).
  - Costes ETF por defecto: 0,02% por lado (supuesto METODO.md).
  - 70% mas antiguo para disenar / AED; 30% mas reciente = examen fase 04.
  - Fase 02: retorno forward tras RSI2<10 vs cualquier dia, H declarado=5,
    placebo 1000 sorteos semilla 42, anios >= mitad. (mide comportamiento, sin stop)
  - Fase 04: 1% de riesgo fijo, caida vela a vela, PF en R, OOS, 4 numeros.
"""
import os
import numpy as np
import pandas as pd

F = os.path.join(os.path.dirname(__file__), "..", "datos_limpios", "norgate", "D1", "QQQ.parquet")
COST = 0.0002          # por lado (ETF, supuesto METODO)
H = 5                  # horizonte declarado ANTES de medir (fase 02)
SEED = 42
RISK = 0.01            # 1% por operacion (fase 04)

def wilder_rsi(close, n=2):
    d = np.diff(close, prepend=close[0])
    up = np.clip(d, 0, None); dn = np.clip(-d, 0, None)
    au = pd.Series(up).ewm(alpha=1/n, adjust=False).mean().to_numpy()
    ad = pd.Series(dn).ewm(alpha=1/n, adjust=False).mean().to_numpy()
    rs = np.where(ad == 0, np.inf, au / np.where(ad == 0, 1, ad))
    return 100 - 100 / (1 + rs)

def atr(high, low, close, n=14):
    pc = np.roll(close, 1); pc[0] = close[0]
    tr = np.maximum(high - low, np.maximum(np.abs(high - pc), np.abs(low - pc)))
    return pd.Series(tr).ewm(alpha=1/n, adjust=False).mean().to_numpy()

def load():
    df = pd.read_parquet(F).rename(columns={"datetime_servidor": "time"})
    df = df[["time", "open", "high", "low", "close"]].dropna().reset_index(drop=True)
    return df

# ---------- FASE 02 · AED ----------
def aed(df):
    n = len(df); cut = int(n * 0.70)
    fecha = str(df["time"].iloc[cut])
    d = df.iloc[:cut].reset_index(drop=True)
    close = d["close"].to_numpy(float)
    rsi2 = wilder_rsi(close, 2)
    m = len(d)
    # senal: RSI2[t] < 10 (se mide retorno cierre->cierre a H velas)
    sig = np.where(rsi2 < 10)[0]
    sig = sig[sig < m - H]
    # sin solaparse: tras una senal, saltar H velas
    casos = []; last = -10**9
    for s in sig:
        if s - last < H: continue
        casos.append(s); last = s
    casos = np.array(casos, int)
    def fwd(idx, h):
        return close[idx + h] / close[idx] - 1 - 2 * COST
    out = {}
    for h in (1, 3, 5):
        val = np.arange(m - h)
        base = (close[val + h] / close[val] - 1 - 2 * COST).mean()
        cas = casos[casos < m - h]
        sg = fwd(cas, h).mean()
        out[h] = (sg, base, sg - base, len(cas))
    # placebo al horizonte H=5
    h = H; cas = casos[casos < m - h]; nca = len(cas)
    sg = fwd(cas, h).mean()
    val = np.arange(m - h)
    rng = np.random.default_rng(SEED)
    pl = np.empty(1000)
    allret = close[val + h] / close[val] - 1 - 2 * COST
    for k in range(1000):
        pl[k] = rng.choice(allret, size=nca, replace=False).mean()
    p = float((pl >= sg).mean())
    # anios
    anio = pd.to_datetime(d["time"]).dt.year.to_numpy()
    yok = yt = 0
    for y in np.unique(anio[cas]):
        cy = cas[anio[cas] == y]
        if len(cy) < 5: continue
        yt += 1
        vy = val[anio[val] == y]
        by = (close[vy + h] / close[vy] - 1 - 2 * COST).mean()
        if fwd(cy, h).mean() > by: yok += 1
    return fecha, out, p, yok, yt, nca

# ---------- FASE 04 · Backtest ----------
def run_segment(close, high, low, openp, rsi2, ma5, atr14, lo, hi):
    eq = 1.0; peak = 1.0; maxdd = 0.0
    Rs = []
    pos = False; entry = stop = risk_pct = 0.0
    for t in range(lo, hi):
        if pos:
            # stop intradia
            if low[t] <= stop:
                ret = (stop - entry) / entry - 2 * COST
                eq *= (1 + RISK * (ret / risk_pct)); Rs.append(ret / risk_pct); pos = False
            elif close[t] > ma5[t]:
                if t + 1 < hi:
                    ret = (openp[t + 1] - entry) / entry - 2 * COST
                    eq *= (1 + RISK * (ret / risk_pct)); Rs.append(ret / risk_pct); pos = False
            elif t == hi - 1:
                ret = (close[t] - entry) / entry - 2 * COST
                eq *= (1 + RISK * (ret / risk_pct)); Rs.append(ret / risk_pct); pos = False
        if (not pos) and rsi2[t] < 10 and t + 1 < hi:
            e = openp[t + 1]; s = e - 2 * atr14[t]
            if s < e and np.isfinite(s):
                entry = e; stop = s; risk_pct = (e - s) / e; pos = True
        peak = max(peak, eq); maxdd = max(maxdd, (peak - eq) / peak)
    return np.array(Rs), maxdd

def cuatro_numeros(Rs, maxdd):
    if len(Rs) == 0: return None
    pos = Rs[Rs > 0].sum(); neg = -Rs[Rs < 0].sum()
    pf = pos / neg if neg > 0 else np.inf
    best = Rs.max()
    pos2 = Rs[(Rs > 0) & (Rs != best)].sum()
    pf_nb = pos2 / neg if neg > 0 else np.inf
    return dict(pf=pf, n=len(Rs), dd=maxdd * 100, pf_nb=pf_nb,
                acierto=(Rs > 0).mean() * 100)

def backtest(df):
    close = df["close"].to_numpy(float); high = df["high"].to_numpy(float)
    low = df["low"].to_numpy(float); openp = df["open"].to_numpy(float)
    rsi2 = wilder_rsi(close, 2); atr14 = atr(high, low, close, 14)
    ma5 = pd.Series(close).rolling(5).mean().to_numpy()
    n = len(df); cut = int(n * 0.70)
    Rin, ddin = run_segment(close, high, low, openp, rsi2, ma5, atr14, 200, cut)
    Rout, ddout = run_segment(close, high, low, openp, rsi2, ma5, atr14, cut, n)
    return cuatro_numeros(Rin, ddin), cuatro_numeros(Rout, ddout), str(df["time"].iloc[cut])

def veredicto(r):
    if r is None: return "sin ops"
    c = int(r["pf"] >= 1.3) + int(r["n"] >= 30) + int(r["dd"] < 20) + int(r["pf_nb"] > 1)
    return f"{c}/4"

def main():
    df = load()
    print(f"QQQ norgate D1 · {len(df)} velas · {df['time'].iloc[0]} a {df['time'].iloc[-1]}")
    out = []
    fecha, ha, p, yok, yt, nca = aed(df)
    out.append("\n=== FASE 02 · AED (70% hasta " + fecha + ", sin stop, mide comportamiento) ===")
    out.append(f"{'H':>3} {'senal':>9} {'base':>9} {'ventaja':>9} {'casos':>6}")
    for h in (1, 3, 5):
        sg, b, e, nc = ha[h]
        out.append(f"{h:>3} {sg*100:>8.3f}% {b*100:>8.3f}% {e*100:>8.3f}% {nc:>6}")
    out.append(f"placebo H=5: p={p:.3f} (hace falta <0,05) · anios {yok}/{yt} (hace falta mitad) · casos {nca}")
    c_casos = nca >= 30; c_vent = ha[5][2] > 0; c_pl = p < 0.05; c_any = yt > 0 and yok >= yt/2
    cond = int(c_casos)+int(c_vent)+int(c_pl)+int(c_any)
    out.append(f"VEREDICTO FASE 02: {cond}/4  (casos {c_casos}, ventaja {c_vent}, placebo {c_pl}, anios {c_any})")

    rin, rout, fc = backtest(df)
    out.append(f"\n=== FASE 04 · Backtest (1% riesgo, costes {COST*100:.2f}%/lado, corte {fc}) ===")
    for nombre, r in (("DENTRO 70%", rin), ("FUERA 30%", rout)):
        if r is None:
            out.append(f"{nombre}: sin operaciones"); continue
        out.append(f"{nombre}: PF {r['pf']:.2f} · ops {r['n']} · caidaMax {r['dd']:.1f}% · "
                    f"PFsinMejor {r['pf_nb']:.2f} · acierto {r['acierto']:.0f}% · {veredicto(r)}")
    out.append(f"VEREDICTO FASE 04 (fuera de muestra): {veredicto(rout)}")
    txt = "\n".join(out)
    print(txt)
    with open(os.path.join(os.path.dirname(__file__), "..", "resultados", "qqq_rsi2_stop.txt"), "w", encoding="utf-8") as fh:
        fh.write(txt)

if __name__ == "__main__":
    main()
