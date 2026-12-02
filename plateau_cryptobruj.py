#!/usr/bin/env python
"""Chequeo de meseta (fase 05 TIS) para la grid+ADX de Cryptobruj.
Barre umbral ADX y lookback en OUT-OF-SAMPLE. Si los vecinos tambien funcionan
-> meseta (robusto). Si solo funciona un punto -> pico (sobreajuste, descartar)."""
import backtest_cryptobruj_grid as bt
import numpy as np, pandas as pd

OOS = "2023-01-01"


def one(df, lookback, adx_th):
    bt.ADX_TH = adx_th
    trades = bt.run(df, "long", lookback, 0.10, 1.5, "adx")
    if not trades:
        return None
    r = pd.DataFrame(trades)["ret_net"].values
    wr = (r > 0).mean()
    pf = r[r > 0].sum() / abs(r[r <= 0].sum()) if (r <= 0).any() else np.inf
    eq = np.cumprod(1 + r); peak = np.maximum.accumulate(eq)
    dd = ((eq - peak) / peak).min()
    sh = r.mean() / r.std() * np.sqrt(len(r)) if r.std() > 0 else np.nan
    return len(r), wr, pf, dd, sh


for sym in ("BTCUSDT_1h", "ETHUSDT_1h"):
    df = bt.add_regime(bt.load(sym))
    oos = df[df["time"] >= OOS].reset_index(drop=True)
    print(f"\n===== {sym} OUT-OF-SAMPLE | barrido meseta (PF) =====")
    print("           ADX<20   ADX<22   ADX<25   ADX<28   ADX<30")
    for lb in (60, 80, 100, 120, 150):
        row = f"lookback={lb:>3} "
        for th in (20, 22, 25, 28, 30):
            res = one(oos, lb, th)
            row += f"  {res[2]:5.2f} " if res else "    -   "
        print(row)
    print("  (mismo barrido, win_rate)")
    print("           ADX<20   ADX<22   ADX<25   ADX<28   ADX<30")
    for lb in (60, 80, 100, 120, 150):
        row = f"lookback={lb:>3} "
        for th in (20, 22, 25, 28, 30):
            res = one(oos, lb, th)
            row += f"  {res[1]:5.1%}" if res else "    -   "
        print(row)
