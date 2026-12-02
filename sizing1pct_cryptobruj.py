#!/usr/bin/env python
"""Re-validacion con la MEDIDA OFICIAL de la cueva: riesgo fijo 1% al stop.
Cada episodio arriesga 1% del capital -> variacion de equity = 1% * R.
Un stop completo = -1R = -1%. Caida medida sobre esa curva de equity (vela a vela
de operaciones). Esto SI es comparable con los 4 numeros TIS y con otras fichas.

4 numeros (fase 04, OOS, con costes): PF>=1.3 | >=30 ops | maxDD<20% | PF-sin-mejor>1.
Fase 06: Monte Carlo (peor 5% caida < 25%) + anios.
"""
import backtest_cryptobruj_grid as bt
import numpy as np, pandas as pd

np.random.seed(42)
bt.set_fee(0.0005); bt.ADX_TH = 25
RISK = 0.01           # 1% por operacion
N_MC = 10000


def episodes(df):
    tr = pd.DataFrame(bt.run(df, "long", 100, 0.10, 1.5, "adx"))
    tr = tr[~tr["R"].isna()].reset_index(drop=True)
    return tr


def eq_metrics(R):
    """R = array de R-multiplos. Equity con 1% de riesgo fijo."""
    ret = RISK * R                       # variacion de equity por operacion
    eq = np.cumprod(1 + ret)
    peak = np.maximum.accumulate(eq)
    dd = ((eq - peak) / peak).min()
    g = ret[ret > 0].sum(); l = abs(ret[ret <= 0].sum())
    pf = g / l if l > 0 else np.inf
    best = ret.max(); pf_nb = (g - best) / l if l > 0 else np.inf
    return eq[-1] - 1, dd, pf, pf_nb


for sym in ("BTCUSDT_1h", "ETHUSDT_1h"):
    df = bt.add_regime(bt.load(sym))
    oos = df[df["time"] >= "2023-01-01"].reset_index(drop=True)
    tr = episodes(oos); R = tr["R"].values
    wr = (R > 0).mean()
    tot, dd, pf, pf_nb = eq_metrics(R)

    print(f"\n{'='*58}\n{sym}  OOS 2023-2026 · SIZING 1% OFICIAL · {len(R)} ops\n{'='*58}")
    print("4 NUMEROS (fase 04):")
    c1 = pf >= 1.3; c2 = len(R) >= 30; c3 = dd > -0.20; c4 = pf_nb > 1
    print(f"  PF={pf:.2f} {'OK' if c1 else 'X'} | ops={len(R)} {'OK' if c2 else 'X'} | "
          f"maxDD={dd:.1%} {'OK' if c3 else 'X'} | PF_sin_mejor={pf_nb:.2f} {'OK' if c4 else 'X'}")
    print(f"  win_rate={wr:.1%} | retorno_total(1% riesgo)={tot:.1%} | R_medio={R.mean():.2f}")
    score = sum([c1, c2, c3, c4])
    print(f"  VEREDICTO FASE 04: {score}/4  -> {'APRUEBA' if score==4 else 'NO APRUEBA'}")

    # Monte Carlo sobre R
    dds = []
    for _ in range(N_MC):
        s = np.random.choice(R, size=len(R), replace=True)
        _, d, _, _ = eq_metrics(s); dds.append(d)
    dds = np.array(dds); dd_p95 = np.percentile(dds, 5)
    mc_ok = dd_p95 > -0.25
    print(f"MONTE CARLO (fase 06): caida mediana={np.median(dds):.1%} | "
          f"peor 5%={dd_p95:.1%} -> {'PASA' if mc_ok else 'NO PASA'} (<25%)")

    # anios
    tr["anio"] = pd.to_datetime(tr["exit_time"]).dt.year
    full = episodes(df); full["anio"] = pd.to_datetime(full["exit_time"]).dt.year
    peores = []
    for y, g in full.groupby("anio"):
        rr = RISK * g["R"].values
        peores.append((y, np.cumprod(1 + rr)[-1] - 1))
    neg = [p for p in peores if p[1] < 0]
    print(f"ANIOS (historia completa): {len(peores)} anios, "
          f"{'SIN anios perdedores' if not neg else 'perdedores: '+str(neg)}")
