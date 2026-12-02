#!/usr/bin/env python
"""
Backtest de la estrategia GRID/rango de Cryptobruj.

Regla real (transcrita de su video "Mi estrategia en 1 minuto"):
  - Dibuja 3 soportes + 3 resistencias (un rango).
  - LONG: escala entrada en 3 tramos (1/3 cada uno) al tocar cada soporte (promedia).
  - Cierra 1/3 en cada una de las 3 resistencias (3 take-profits).
  - Tras el 1er TP, mueve el SL a breakeven (precio medio de entrada).
  - Solo opera si el R:B "vale la pena" (filtro de ratio).
  - (Simétrico para SHORT en resistencias.)

Mecanizacion de "3 soportes / 3 resistencias" (la parte que el no define):
  rango de las ultimas L velas -> lo=min(low), hi=max(high), R=hi-lo
  Soportes:   S1=lo+0.15R (mas alto), S2=lo+0.075R, S3=lo
  Resistencias: R1=hi-0.15R (mas baja), R2=hi-0.075R, R3=hi
  SL long = S3 - buf*R  ;  SL short = R3 + buf*R

Metodologia (curso TIS):
  - Particion in-sample (diseno) vs out-of-sample (validacion).
  - Costes: comision taker por lado. (Funding aparte, ver nota.)
  - Baseline: buy & hold del activo.
  - Metricas: n trades, win rate, profit factor, retorno, CAGR, maxDD, Sharpe, R:B realizado.

Uso:
  python backtest_cryptobruj_grid.py --symbol BTCUSDT_1h --side long
  python backtest_cryptobruj_grid.py --symbol ETHUSDT_1h --side both --lookback 100
"""
import argparse
from pathlib import Path
import numpy as np
import pandas as pd

DATA = Path(__file__).parent / "datos"
OOS_START = "2023-01-01"      # in-sample < esto <= out-of-sample
FEE = 0.0005                  # 0.05% taker por lado (futuros)
ANNUAL_HOURS = 24 * 365       # para Sharpe/CAGR en datos 1h


def set_fee(x):
    global FEE
    FEE = x


def load(symbol):
    df = pd.read_csv(DATA / f"{symbol}.csv", parse_dates=["time"])
    df = df.sort_values("time").reset_index(drop=True)
    for c in ("open", "high", "low", "close"):
        df[c] = df[c].astype(float)
    return df


def add_regime(df, adx_n=14, ma_n=200, slope_n=50):
    """Calcula ADX(14), MA200 y pendiente de la MA200 para el filtro de regimen.
    Umbrales de libro (fijados a priori, NO optimizados):
      - ranging si ADX < 25  (tendencia debil)
      - ranging si |pendiente MA200 en slope_n velas| < 2%  (MA plana)."""
    h, l, c = df["high"], df["low"], df["close"]
    up = h.diff()
    dn = -l.diff()
    plus_dm = np.where((up > dn) & (up > 0), up, 0.0)
    minus_dm = np.where((dn > up) & (dn > 0), dn, 0.0)
    tr = pd.concat([(h - l), (h - c.shift()).abs(), (l - c.shift()).abs()], axis=1).max(axis=1)
    atr = tr.ewm(alpha=1 / adx_n, adjust=False).mean()
    plus_di = 100 * pd.Series(plus_dm, index=df.index).ewm(alpha=1 / adx_n, adjust=False).mean() / atr
    minus_di = 100 * pd.Series(minus_dm, index=df.index).ewm(alpha=1 / adx_n, adjust=False).mean() / atr
    dx = 100 * (plus_di - minus_di).abs() / (plus_di + minus_di).replace(0, np.nan)
    df["adx"] = dx.ewm(alpha=1 / adx_n, adjust=False).mean()
    ma = c.rolling(ma_n).mean()
    df["ma200"] = ma
    df["ma_slope"] = (ma - ma.shift(slope_n)).abs() / ma
    return df


ADX_TH = 25  # umbral por defecto (libro de texto)


def regime_ok(df, i, mode):
    if mode == "none":
        return True
    adx = df["adx"].iat[i]
    slope = df["ma_slope"].iat[i]
    if pd.isna(adx) or pd.isna(slope):
        return False
    ranging_adx = adx < ADX_TH
    ranging_flat = slope < 0.02
    if mode == "adx":
        return ranging_adx
    if mode == "flat":
        return ranging_flat
    if mode == "both":
        return ranging_adx and ranging_flat
    return True


def build_levels(lo, hi, buf):
    R = hi - lo
    S = [lo + 0.15 * R, lo + 0.075 * R, lo]            # S1>S2>S3
    Rz = [hi - 0.15 * R, hi - 0.075 * R, hi]           # R1<R2<R3
    return S, Rz, R


def run(df, side, lookback, buf, rb_min, regime="none", range_break=True):
    """Motor por episodios. Una posicion de rango a la vez.
    Devuelve lista de trades (dict) y la curva de equity por retorno compuesto."""
    high = df["high"].values
    low = df["low"].values
    close = df["close"].values
    t = df["time"].values
    n = len(df)

    trades = []
    i = lookback
    while i < n - 1:
        if not regime_ok(df, i, regime):
            i += 1
            continue
        lo = low[i - lookback:i].min()
        hi = high[i - lookback:i].max()
        if hi <= lo:
            i += 1
            continue
        S, Rz, Rng = build_levels(lo, hi, buf)

        # --- intento LONG ---
        took = None
        if side in ("long", "both"):
            took = _episode(high, low, close, t, i, "long", S, Rz, Rng, buf, rb_min, range_break, lookback)
        if took is None and side in ("short", "both"):
            took = _episode(high, low, close, t, i, "short", S, Rz, Rng, buf, rb_min, range_break, lookback)

        if took is not None:
            trades.append(took)
            i = took["exit_idx"] + 1      # sin solapar episodios
        else:
            i += 1
    return trades


def _episode(high, low, close, t, start, direction, S, Rz, Rng, buf, rb_min, range_break, lookback):
    """Simula un episodio de rango desde 'start'. Entradas escaladas en 3 niveles,
    3 TP de 1/3 cada uno, SL->breakeven tras 1er TP. Convencion intrabar conservadora:
    dentro de una vela el SL se evalua ANTES que el TP."""
    if direction == "long":
        entries_lv = S          # compra en soportes (low toca)
        tps_lv = Rz             # vende en resistencias (high toca)
        sl0 = S[2] - buf * Rng
    else:
        entries_lv = Rz         # short en resistencias (high toca)
        tps_lv = S              # cubre en soportes (low toca)
        sl0 = Rz[2] + buf * Rng
    # riesgo planificado = distancia media-entrada -> stop inicial (fraccion), para sizing 1%
    avg_plan = float(np.mean(entries_lv))
    risk_frac = abs(avg_plan - sl0) / avg_plan

    # filtro R:B usando el 1er nivel de entrada y 1er TP contra SL inicial
    entry_ref = entries_lv[0]
    tp_ref = tps_lv[0]
    risk = abs(entry_ref - sl0)
    reward = abs(tp_ref - entry_ref)
    if risk <= 0 or reward / risk < rb_min:
        return None

    filled = []            # precios de entrada ejecutados
    tps_hit = 0
    sl = sl0
    qty_each = 1.0 / 3.0   # fraccion por tramo
    closed_frac = 0.0
    realized = 0.0         # suma de (ret_fraccion) ponderado, en terminos de retorno sobre notional unitario
    max_horizon = lookback * 6  # corta episodios eternos

    i = start
    end = min(len(high) - 1, start + max_horizon)
    while i <= end:
        h, l = high[i], low[i]

        # ruptura de rango -> cerrar todo a mercado (close) a perdida/ganancia
        if range_break and filled:
            if direction == "long" and close[i] < sl0 and tps_hit == 0:
                avg = np.mean(filled)
                realized += (len(filled) * qty_each) * ((close[i] - avg) / avg) * dir_sign(direction)
                return _close(trades_dir(direction), filled, start, i, t, realized, tps_hit, "range_break", risk_frac)
            if direction == "short" and close[i] > sl0 and tps_hit == 0:
                avg = np.mean(filled)
                realized += (len(filled) * qty_each) * ((close[i] - avg) / avg) * dir_sign(direction)
                return _close(trades_dir(direction), filled, start, i, t, realized, tps_hit, "range_break", risk_frac)

        # --- SL primero (conservador) ---
        if filled:
            avg = np.mean(filled)
            sl_now = avg if tps_hit >= 1 else sl0   # breakeven tras 1er TP
            if direction == "long" and l <= sl_now:
                frac_open = len(filled) * qty_each - closed_frac
                realized += frac_open * ((sl_now - avg) / avg)
                return _close("long", filled, start, i, t, realized, tps_hit,
                              "breakeven" if tps_hit >= 1 else "stop", risk_frac)
            if direction == "short" and h >= sl_now:
                frac_open = len(filled) * qty_each - closed_frac
                realized += frac_open * ((avg - sl_now) / avg)
                return _close("short", filled, start, i, t, realized, tps_hit,
                              "breakeven" if tps_hit >= 1 else "stop", risk_frac)

        # --- entradas escaladas ---
        for lv in range(len(filled), 3):
            price = entries_lv[lv]
            if direction == "long" and l <= price:
                filled.append(price)
            elif direction == "short" and h >= price:
                filled.append(price)
            else:
                break

        # --- take profits (1/3 en cada nivel) ---
        if filled:
            avg = np.mean(filled)
            while tps_hit < 3:
                tp = tps_lv[tps_hit]
                if direction == "long" and h >= tp:
                    realized += qty_each * ((tp - avg) / avg)
                    closed_frac += qty_each
                    tps_hit += 1
                elif direction == "short" and l <= tp:
                    realized += qty_each * ((avg - tp) / avg)
                    closed_frac += qty_each
                    tps_hit += 1
                else:
                    break
            if tps_hit == 3:
                return _close(direction, filled, start, i, t, realized, tps_hit, "tp3", risk_frac)

        i += 1

    # fin de horizonte: cerrar remanente a close
    if filled:
        avg = np.mean(filled)
        frac_open = len(filled) * qty_each - closed_frac
        if direction == "long":
            realized += frac_open * ((close[end] - avg) / avg)
        else:
            realized += frac_open * ((avg - close[end]) / avg)
        return _close(direction, filled, start, end, t, realized, tps_hit, "timeout", risk_frac)
    return None


def dir_sign(d):
    return 1.0 if d == "long" else -1.0


def trades_dir(d):
    return d


def _close(direction, filled, start, exit_idx, t, realized, tps_hit, reason, risk_frac=np.nan):
    # coste: comision por cada fill de entrada + por cada cierre (aprox: entradas + 3 salidas)
    n_legs = len(filled) + max(tps_hit, 1)
    cost = n_legs * FEE
    net = realized - cost
    # R-multiplo para sizing 1%: retorno neto / riesgo planificado. Un stop completo ~ -1R.
    R = net / risk_frac if risk_frac and not np.isnan(risk_frac) and risk_frac > 0 else np.nan
    return {
        "direction": direction,
        "entry_time": pd.Timestamp(t[start]),
        "exit_time": pd.Timestamp(t[exit_idx]),
        "exit_idx": exit_idx,
        "n_entries": len(filled),
        "tps_hit": tps_hit,
        "ret_gross": realized,
        "ret_net": net,
        "R": R,
        "reason": reason,
    }


def metrics(trades, df, label):
    if not trades:
        print(f"  [{label}] sin trades")
        return
    tr = pd.DataFrame(trades)
    rets = tr["ret_net"].values
    wins = rets[rets > 0]
    losses = rets[rets <= 0]
    wr = len(wins) / len(rets)
    pf = wins.sum() / abs(losses.sum()) if losses.sum() != 0 else np.inf
    # equity compuesta (riesgo fijo = cada trade mueve el capital por su ret_net sobre notional 1x)
    eq = np.cumprod(1 + rets)
    total_ret = eq[-1] - 1
    peak = np.maximum.accumulate(eq)
    maxdd = ((eq - peak) / peak).min()
    # periodo
    span_years = (tr["exit_time"].iloc[-1] - tr["entry_time"].iloc[0]).days / 365.25
    cagr = (eq[-1] ** (1 / span_years) - 1) if span_years > 0 else np.nan
    sharpe = rets.mean() / rets.std() * np.sqrt(len(rets) / max(span_years, 1e-9)) if rets.std() > 0 else np.nan
    avg_rb = wins.mean() / abs(losses.mean()) if len(losses) and losses.mean() != 0 else np.nan

    print(f"  [{label}] trades={len(rets)}  win_rate={wr:5.1%}  profit_factor={pf:4.2f}  "
          f"R:B_real={avg_rb:4.2f}")
    print(f"           ret_total={total_ret:7.1%}  CAGR={cagr:6.1%}  maxDD={maxdd:6.1%}  Sharpe~={sharpe:4.2f}")
    reasons = tr["reason"].value_counts().to_dict()
    print(f"           salidas={reasons}")


def buyhold(df, label):
    r = df["close"].iloc[-1] / df["close"].iloc[0] - 1
    print(f"  [{label}] BUY&HOLD ret_total={r:7.1%}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--symbol", default="BTCUSDT_1h")
    ap.add_argument("--side", default="both", choices=["long", "short", "both"])
    ap.add_argument("--lookback", type=int, default=100)
    ap.add_argument("--buf", type=float, default=0.10, help="buffer de SL en fraccion del rango")
    ap.add_argument("--rb_min", type=float, default=1.5, help="ratio R:B minimo para entrar")
    ap.add_argument("--regime", default="none", choices=["none", "adx", "flat", "both"],
                    help="filtro de regimen: solo operar en rango")
    args = ap.parse_args()

    df = load(args.symbol)
    df = add_regime(df)
    is_df = df[df["time"] < OOS_START].reset_index(drop=True)
    oos_df = df[df["time"] >= OOS_START].reset_index(drop=True)

    print(f"\n=== {args.symbol} | side={args.side} | lookback={args.lookback} | buf={args.buf} | "
          f"R:B_min={args.rb_min} | regime={args.regime} | fee={FEE:.2%}/lado ===")
    print(f"Datos: {df['time'].iloc[0].date()} -> {df['time'].iloc[-1].date()}  ({len(df)} velas)")

    for name, d in (("IN-SAMPLE 2017-2022", is_df), ("OUT-OF-SAMPLE 2023-2026", oos_df)):
        print(f"\n-- {name} ({d['time'].iloc[0].date()} -> {d['time'].iloc[-1].date()}) --")
        trades = run(d, args.side, args.lookback, args.buf, args.rb_min, args.regime)
        metrics(trades, d, "estrategia")
        buyhold(d, "baseline ")


if __name__ == "__main__":
    main()
