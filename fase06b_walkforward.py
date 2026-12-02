#!/usr/bin/env python
"""Fase 06 (cierre) · Walk-forward rodante para la grid+ADX de Cryptobruj.

Parametros FIJOS a priori (ADX<25, lookback 100): no hay optimizacion por ventana.
Por eso el walk-forward aqui mide PERSISTENCIA del edge, no sobreajuste de optimizacion.

Diseno: ventana deslizante. Para cada paso:
  - referencia (IS): 12 meses previos
  - prueba (OOS):    6 meses siguientes
  - paso:            6 meses
Se mide PF en IS y en OOS (sobre R-multiplos = medida oficial 1% sizing).
Eficiencia walk-forward (WFE) = PF_oos / PF_is. Criterio TIS: conserva >= 0.50.
Tambien: % de ventanas OOS con PF > 1.3 (el filtro de los 4 numeros).
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import backtest_cryptobruj_grid as bt
import numpy as np, pandas as pd

bt.set_fee(0.0005); bt.ADX_TH = 25
LB = 100
BARS_D = 24                      # velas por dia (1H)
TRAIN = 365 * BARS_D
TEST  = 182 * BARS_D
STEP  = 182 * BARS_D


def pf_on_slice(df_full, a, b):
    """PF sobre R-multiplos para la ventana [a, b) (indices enteros del df completo).
    Prepende LB velas de calentamiento para que run() empiece a operar en 'a'."""
    sl = df_full.iloc[max(0, a - LB):b].reset_index(drop=True)
    tr = pd.DataFrame(bt.run(sl, "long", LB, 0.10, 1.5, "adx"))
    if tr.empty or "R" not in tr:
        return np.nan, 0
    R = tr["R"].dropna().values
    if len(R) == 0:
        return np.nan, 0
    g = R[R > 0].sum(); l = abs(R[R <= 0].sum())
    pf = g / l if l > 0 else np.inf
    return pf, len(R)


for sym in ("BTCUSDT_1h", "ETHUSDT_1h"):
    df = bt.add_regime(bt.load(sym))
    n = len(df)
    print(f"\n{'='*64}\n{sym} · WALK-FORWARD RODANTE (train 12m / test 6m / paso 6m)\n{'='*64}")
    print(f"{'prueba (OOS)':<24}{'PF_is':>7}{'PF_oos':>8}{'WFE':>7}{'ops_oos':>9}")
    wfes, oos_pfs, oos_profit, start = [], [], 0, TRAIN
    total = 0
    while start + TEST <= n:
        is_a, is_b = start - TRAIN, start
        oos_a, oos_b = start, start + TEST
        pf_is, _ = pf_on_slice(df, is_a, is_b)
        pf_oos, k = pf_on_slice(df, oos_a, oos_b)
        d0 = pd.Timestamp(df["time"].iloc[oos_a]).date()
        d1 = pd.Timestamp(df["time"].iloc[oos_b - 1]).date()
        wfe = (pf_oos / pf_is) if (pf_is and pf_is > 0 and not np.isnan(pf_is)
                                   and not np.isnan(pf_oos) and not np.isinf(pf_is)) else np.nan
        if not np.isnan(pf_oos) and not np.isinf(pf_oos):
            oos_pfs.append(pf_oos)
        if not np.isnan(wfe) and not np.isinf(wfe):
            wfes.append(wfe)
        if not np.isnan(pf_oos):
            oos_profit += pf_oos > 1.3
            total += 1
        pf_is_s = f"{pf_is:6.2f}" if not np.isinf(pf_is) else "   inf"
        pf_oos_s = f"{pf_oos:7.2f}" if not np.isinf(pf_oos) else "    inf"
        wfe_s = f"{wfe:6.2f}" if not np.isnan(wfe) else "     -"
        print(f"{str(d0)+' a '+str(d1):<24}{pf_is_s}{pf_oos_s}{wfe_s}{k:>9}")
        start += STEP

    wfe_med = np.median(wfes) if wfes else np.nan
    pf_oos_med = np.median(oos_pfs) if oos_pfs else np.nan
    pct_profit = oos_profit / total if total else np.nan
    print(f"\n  WFE mediana = {wfe_med:.2f}  ->  {'PASA' if wfe_med >= 0.5 else 'NO PASA'} (criterio >= 0.50)")
    print(f"  PF_oos mediana = {pf_oos_med:.2f}")
    print(f"  ventanas OOS con PF>1.3 = {oos_profit}/{total} = {pct_profit:.0%}")
