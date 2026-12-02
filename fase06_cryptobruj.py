#!/usr/bin/env python
"""Fase 06 TIS · Robustez para la grid+ADX de Cryptobruj.
  1) Monte Carlo: remuestreo del orden de operaciones -> distribucion de caida maxima.
     Criterio TIS: la caida del peor 5% debe ser < 25%.
  2) Anios malos: PF y retorno por anio natural (historia completa).
  3) Consistencia temporal (walk-forward simple): PF por ventana semestral OOS.
Parametros FIJADOS a priori (ADX<25, lookback 100). No se optimiza nada aqui."""
import backtest_cryptobruj_grid as bt
import numpy as np
import pandas as pd

np.random.seed(42)   # reproducible
bt.set_fee(0.0005)
bt.ADX_TH = 25
N_MC = 10000


def trades_df(df):
    return pd.DataFrame(bt.run(df, "long", 100, 0.10, 1.5, "adx"))


def maxdd(rets):
    eq = np.cumprod(1 + rets)
    peak = np.maximum.accumulate(eq)
    return ((eq - peak) / peak).min()


def pf(rets):
    g = rets[rets > 0].sum()
    l = abs(rets[rets <= 0].sum())
    return g / l if l > 0 else np.inf


for sym in ("BTCUSDT_1h", "ETHUSDT_1h"):
    df = bt.add_regime(bt.load(sym))
    oos = df[df["time"] >= "2023-01-01"].reset_index(drop=True)
    tr = trades_df(oos)
    r = tr["ret_net"].values

    print(f"\n{'='*60}\n{sym}  (OUT-OF-SAMPLE 2023-2026, {len(r)} operaciones)\n{'='*60}")

    # --- 1) Monte Carlo ---
    dds, finals = [], []
    for _ in range(N_MC):
        s = np.random.choice(r, size=len(r), replace=True)
        dds.append(maxdd(s))
        finals.append(np.cumprod(1 + s)[-1] - 1)
    dds = np.array(dds); finals = np.array(finals)
    dd_p95 = np.percentile(dds, 5)      # peor 5% (mas negativo)
    dd_med = np.median(dds)
    fin_p5 = np.percentile(finals, 5)
    fin_med = np.median(finals)
    crit = "PASA" if dd_p95 > -0.25 else "NO PASA"
    print(f"\n1) MONTE CARLO ({N_MC} remuestreos):")
    print(f"   caida max mediana = {dd_med:6.1%}   |  peor 5% = {dd_p95:6.1%}  -> {crit} (criterio < 25%)")
    print(f"   retorno final mediana = {fin_med:7.1%}  |  peor 5% = {fin_p5:7.1%}")
    print(f"   % escenarios rentables = {(finals>0).mean():.1%}")

    # --- 2) Anios malos (historia completa) ---
    full = trades_df(df)
    full["anio"] = pd.to_datetime(full["exit_time"]).dt.year
    print(f"\n2) POR ANIO (historia completa):")
    print(f"   {'anio':>5} {'ops':>4} {'WR':>6} {'PF':>6} {'retorno':>9}")
    for y, g in full.groupby("anio"):
        rr = g["ret_net"].values
        yr_ret = np.cumprod(1 + rr)[-1] - 1
        print(f"   {y:>5} {len(rr):>4} {(rr>0).mean():>6.1%} {pf(rr):>6.2f} {yr_ret:>9.1%}")

    # --- 3) Consistencia semestral OOS ---
    tr["sem"] = pd.to_datetime(tr["exit_time"]).dt.to_period("6M").astype(str)
    print(f"\n3) CONSISTENCIA SEMESTRAL (OOS):")
    pos = 0; tot = 0
    for s, g in tr.groupby("sem"):
        rr = g["ret_net"].values
        p = pf(rr); tot += 1; pos += p > 1
        print(f"   {s}  ops={len(rr):>3}  PF={p:5.2f}  ret={np.cumprod(1+rr)[-1]-1:7.1%}")
    print(f"   ventanas con PF>1: {pos}/{tot} = {pos/tot:.0%}")
