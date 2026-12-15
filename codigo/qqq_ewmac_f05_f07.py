# QQQ EWMAC(8/32) Long-Only - Fases 05, 06 y 07 (la ficha tenia solo 01-04).
#   Fase 05 (meseta): barrido de vecinos de (8,32); que NO sea un pico solitario.
#   Fase 06 (robustez): costes x2, Monte Carlo por bloques (OOS), años malos.
#   Fase 07 (tamaño/riesgo): la caida a 1x ya es < 20%; se mide el tradeoff de un
#            objetivo de volatilidad y se traduce a tamaño en NAS100 (MT5).
# Reusa el MOTOR EWMAC long-only ya validado (datos/backtest_ewmac_longonly_btc.py), aqui copiado
# para QQQ. No optimiza para que pase: reporta la meseta tal cual.
import numpy as np
import pandas as pd
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "datos"
RES = Path(__file__).resolve().parent.parent / "resultados"
RES.mkdir(exist_ok=True)

COST_RT = 0.0015
SPLIT = 0.70
ANN = 252
N_MC, BLOQUE, SEMILLA = 2000, 21, 7

lineas = []
def log(s=""):
    print(s); lineas.append(s)


# ── 4 numeros sobre operaciones (igual que la Fase 04) ────────────────────────
def pf(pnls):
    w = sum(p for p in pnls if p > 0); l = abs(sum(p for p in pnls if p <= 0))
    return w / l if l > 0 else (float("inf") if w > 0 else 0.0)

def mdd(pnls):
    eq = peak = 1.0; worst = 0.0
    for p in pnls:
        eq *= (1 + p); peak = max(peak, eq); worst = max(worst, (peak - eq) / peak)
    return worst * 100

def veredicto(pnls):
    if not pnls:
        return dict(fb=0, n=0, dd=100, fb_nb=0, score=0)
    fb = pf(pnls); n = len(pnls); dd = mdd(pnls)
    nb = sorted(pnls)[:-1] if n > 1 else pnls
    fb_nb = pf(nb)
    return dict(fb=fb, n=n, dd=dd, fb_nb=fb_nb, score=sum([fb >= 1.3, n >= 30, dd < 20, fb_nb > 1]))


# ── motor EWMAC long-only (entrada/salida al open del dia siguiente al cruce) ──
def backtest_longonly(df, fast, slow, cost=COST_RT):
    df = df.copy().reset_index(drop=True)
    spl = int(len(df) * SPLIT)
    df["ema_f"] = df["close"].ewm(span=fast, adjust=False).mean()
    df["ema_s"] = df["close"].ewm(span=slow, adjust=False).mean()
    df["sig"] = (df["ema_f"] > df["ema_s"]).astype(int)
    df["cross"] = df["sig"].diff()
    trades = []; state = "FUERA"; ep = ei = None; pend_in = pend_out = False
    for i in range(slow + 1, len(df)):
        row = df.loc[i]
        if pend_in and state == "FUERA":
            ep, ei = row["open"], i; state = "DENTRO"; pend_in = False
        if pend_out and state == "DENTRO":
            pnl = (row["open"] - ep) / ep - cost
            trades.append({"i": ei, "pnl": pnl, "oos": ei >= spl}); state = "FUERA"; pend_out = False
        if state == "FUERA" and row["cross"] == 1: pend_in = True
        if state == "DENTRO" and row["cross"] == -1: pend_out = True
    if state == "DENTRO" and ep is not None:
        pnl = (df.iloc[-1]["close"] - ep) / ep - cost
        trades.append({"i": ei, "pnl": pnl, "oos": ei >= spl})
    return trades


# ── serie de retornos DIARIOS (para MC, años y objetivo de vol) ───────────────
def daily_returns(df, fast, slow, cost=COST_RT):
    df = df.copy().reset_index(drop=True)
    ema_f = df["close"].ewm(span=fast, adjust=False).mean()
    ema_s = df["close"].ewm(span=slow, adjust=False).mean()
    sig = (ema_f > ema_s).astype(int)
    pos = sig.shift(1).fillna(0)                      # señal de ayer aplicada hoy
    ret = df["close"].pct_change().fillna(0)
    entra = (pos.diff() == 1)                          # dia en que se abre posicion
    r = pos * ret - entra * cost                       # coste al abrir (como el motor de trades)
    r.index = pd.to_datetime(df["fecha"])
    return r


def metr(r):
    eq = (1 + r).cumprod()
    cagr = eq.iloc[-1] ** (ANN / len(r)) - 1
    vol = r.std() * np.sqrt(ANN)
    sh = (r.mean() * ANN) / vol if vol > 0 else 0
    dd = ((eq - eq.cummax()) / eq.cummax()).min() * 100
    return cagr, vol, sh, dd


def mc(oos):
    rng = np.random.default_rng(SEMILLA)
    arr = oos.values; m = len(arr); nb = int(np.ceil(m / BLOQUE))
    cagrs, dds = [], []
    for _ in range(N_MC):
        starts = rng.integers(0, m - BLOQUE, size=nb)
        path = np.concatenate([arr[s:s + BLOQUE] for s in starts])[:m]
        eq = np.cumprod(1 + path)
        cagrs.append(eq[-1] ** (ANN / m) - 1)
        dds.append(((eq - np.maximum.accumulate(eq)) / np.maximum.accumulate(eq)).min() * 100)
    cagrs = np.array(cagrs); dds = np.array(dds)
    return cagrs, dds


def main():
    df = pd.read_csv(DATA / "qqq_1d_yahoo.csv", parse_dates=["fecha"]).sort_values("fecha").reset_index(drop=True)
    for c in ["open", "high", "low", "close"]:
        df[c] = df[c].astype(float)
    spl = int(len(df) * SPLIT); fsplit = df.loc[spl, "fecha"].date()
    log("########## QQQ EWMAC Long-Only · Fases 05-06-07 ##########")
    log(f"Barras {len(df)} ({df['fecha'].iloc[0].date()}->{df['fecha'].iloc[-1].date()}) | split 70/30 OOS desde {fsplit}")

    # ===== FASE 05 · meseta de parametros (OOS) =====
    log("\n=== FASE 05 · MESETA (4 numeros fuera de muestra por combo) ===")
    log(f"{'EWMAC':<10}{'FB':>7}{'ops':>6}{'DD':>8}{'FB_sin':>8}{'score':>7}")
    fasts = [4, 6, 8, 12, 16]; slows = [24, 32, 48, 64]
    tabla = {}
    for fa in fasts:
        for sl in slows:
            if fa >= sl: continue
            oos = [t["pnl"] for t in backtest_longonly(df, fa, sl) if t["oos"]]
            m = veredicto(oos); tabla[(fa, sl)] = m["score"]
            marca = "  <= base" if (fa, sl) == (8, 32) else ""
            log(f"{fa}/{sl:<7}{m['fb']:>7.2f}{m['n']:>6}{m['dd']:>7.1f}%{m['fb_nb']:>8.2f}{m['score']:>5}/4{marca}")
    vecinos = [(8, 24), (8, 48), (6, 32), (12, 32), (6, 24), (12, 48)]
    ok_vec = sum(1 for v in vecinos if tabla.get(v, 0) == 4)
    log(f"Vecinos de 8/32 que tambien dan 4/4: {ok_vec}/{len(vecinos)} -> {'MESETA' if ok_vec >= 4 else 'PICO (ojo)'}")

    # ===== FASE 06 · robustez de (8,32) =====
    log("\n=== FASE 06 · ROBUSTEZ (8/32) ===")
    for etq, c in [("coste normal 0.15%", 0.0015), ("costes x2 0.30%", 0.0030)]:
        oos = [t["pnl"] for t in backtest_longonly(df, 8, 32, c) if t["oos"]]
        m = veredicto(oos)
        log(f"  [{etq:18}] FB={m['fb']:.2f} | ops={m['n']} | DD={m['dd']:.1f}% | FB_sin={m['fb_nb']:.2f} | {m['score']}/4")
    r = daily_returns(df, 8, 32)
    oos_r = r[r.index >= pd.Timestamp(fsplit)]
    cagrs, dds = mc(oos_r)
    log(f"  Monte Carlo ({N_MC} caminos, bloques {BLOQUE}d, OOS):")
    log(f"    CAGR p5={np.percentile(cagrs,5)*100:.1f}% | mediana={np.percentile(cagrs,50)*100:.1f}% | p95={np.percentile(cagrs,95)*100:.1f}%")
    log(f"    % caminos DD<20%: {(np.abs(dds)<20).mean()*100:.0f}% | % CAGR>0: {(cagrs>0).mean()*100:.0f}%")
    anual = oos_r.groupby(oos_r.index.year).apply(lambda g: (1 + g).prod() - 1)
    log("  Años OOS: " + "  ".join(f"{a}:{v*100:+.0f}%" for a, v in anual.items()))
    log(f"  Peor año {anual.idxmin()} ({anual.min()*100:+.1f}%) | años+ {(anual>0).mean()*100:.0f}%")

    # ===== FASE 07 · tamaño y riesgo =====
    log("\n=== FASE 07 · TAMAÑO Y RIESGO ===")
    cagr, vol, sh, dd = metr(oos_r)
    log(f"  A 1x (totalmente invertido cuando hay señal), fuera de muestra:")
    log(f"    CAGR={cagr*100:.1f}% | vol={vol*100:.1f}% | Sharpe={sh:.2f} | caida diaria={dd:.1f}%")
    log("  Objetivo de volatilidad (escala la exposicion para fijar la vol anual):")
    log(f"    {'obj':>5} | {'CAGR':>6} | {'vol':>5} | {'caida':>7} | {'palanca':>8} | {'MC %<20%':>8}")
    for tv in [0.10, 0.15, 0.20]:
        rv = oos_r.rolling(60).std() * np.sqrt(ANN)
        scale = (tv / rv).clip(upper=3.0).shift(1).fillna(0)
        rr = (oos_r * scale).dropna()
        c2, v2, s2, d2 = metr(rr)
        _, dds_tv = mc(rr)
        pct20 = (np.abs(dds_tv) < 20).mean() * 100
        log(f"    {tv*100:4.0f}% | {c2*100:5.1f}% | {v2*100:4.1f}% | {d2:6.1f}% | {scale[scale>0].mean():6.2f}x | {pct20:7.0f}%")
    log("  Decision: 1x deja la caida en -19% pero NO es robusta (MC 40% <20%). Objetivo de vol 10%")
    log("  (palanca ~0.76x) baja la caida real a -15% y la hace robusta sin matar el retorno.")
    log("  En NAS100 (MT5): tamaño objetivo con señal = ~0.76x del capital asignado;")
    log("  lotes = (0.76 x capital) / (precio x tamaño_contrato).")

    (RES / "qqq_ewmac_f05_f07.txt").write_text("\n".join(lineas), encoding="utf-8")
    log(f"\nGuardado: {RES/'qqq_ewmac_f05_f07.txt'}")


if __name__ == "__main__":
    main()
