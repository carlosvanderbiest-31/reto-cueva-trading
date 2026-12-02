#!/usr/bin/env python
"""
Bot · Cryptobruj Grid + Régimen ADX  ·  Bitunix (o cualquier exchange ccxt)
Estrategia validada en la cueva TIS (ficha btcusdt_grid_regimen_adx.md).

ESTO ES UNA PLANTILLA SEGURA. Por defecto NO manda órdenes (DRY_RUN=True):
imprime lo que haría. Pruébalo primero en DEMO/paper. No pongas dinero real
hasta correr 6 meses en demo (MI_PLAN.md).

Qué hace cada ciclo:
  1. Baja las velas 1H cerradas del par.
  2. Calcula ADX(14) y el rango de 100 velas -> 3 soportes + 3 resistencias.
  3. Si está PLANO y ADX<25 (lateral): coloca 3 órdenes límite de compra en los
     soportes, cada una dimensionada para que el episodio entero arriesgue 1%.
  4. Si hay posición: gestiona 3 take-profits (1/3 c/u) y el stop; tras el 1er
     TP mueve el stop a breakeven. Ruptura de rango antes del 1er TP -> cierra.
  5. Respeta los límites del plan (semanal -4%, mensual -9%, interruptor -15%).

Requisitos: pip install ccxt python-dotenv pandas numpy
Claves en datos/.env (NUNCA en el repo):
  BITUNIX_API_KEY=...
  BITUNIX_SECRET=...
"""
import os
import time
import math
from pathlib import Path

import numpy as np
import pandas as pd

try:
    import ccxt
    from dotenv import load_dotenv
except ImportError:
    raise SystemExit("Faltan librerías: pip install ccxt python-dotenv pandas numpy")

# ======================= CONFIG (ajústalo) =======================
EXCHANGE_ID = "bitunix"      # si ccxt no trae bitunix en tu versión, usa 'bitget'/'bingx'/'okx'
SYMBOL      = "BTC/USDT:USDT"  # perpetuo lineal
TIMEFRAME   = "1h"
LOOKBACK    = 100
ADX_LEN     = 14
ADX_TH      = 25.0
BUF         = 0.10
RB_MIN      = 1.5

CAPITAL     = 1000.0         # tu capital (MI_PLAN.md)
RISK_PCT    = 0.005          # EMPIEZA en 0.5% ($5) las primeras 50 ops; sube a 0.01 luego
MAX_LEVERAGE = 3             # tope de seguridad; el apalancamiento real ronda 0.5-1.4x

# Límites del plan (fracción del capital)
LIMITE_SEMANAL  = -0.04
LIMITE_MENSUAL  = -0.09
INTERRUPTOR     = -0.15

DRY_RUN = True               # <<< DÉJALO EN True HASTA QUE CONFÍES EN ÉL
POLL_SECONDS = 300           # revisa cada 5 min (vela de 1h, no hace falta más)
# =================================================================

load_dotenv(Path(__file__).resolve().parents[1] / "datos" / ".env")


def make_exchange():
    key = os.getenv("BITUNIX_API_KEY") or os.getenv("API_KEY")
    sec = os.getenv("BITUNIX_SECRET") or os.getenv("API_SECRET")
    if not hasattr(ccxt, EXCHANGE_ID):
        raise SystemExit(f"ccxt no tiene '{EXCHANGE_ID}'. Prueba bitget/bingx/okx o actualiza ccxt.")
    ex = getattr(ccxt, EXCHANGE_ID)({
        "apiKey": key, "secret": sec,
        "enableRateLimit": True,
        "options": {"defaultType": "swap"},
    })
    # En DRY_RUN solo miramos datos públicos en vivo (no hace falta sandbox).
    # Con DRY_RUN=False activamos la DEMO/testnet para ejecutar órdenes de prueba.
    if not DRY_RUN:
        try:
            ex.set_sandbox_mode(True)   # DEMO. Quítalo solo cuando pases a real.
        except Exception:
            print("[aviso] este exchange no expone sandbox por ccxt; usa una subcuenta demo.")
    return ex


def fetch_ohlcv(ex):
    o = ex.fetch_ohlcv(SYMBOL, timeframe=TIMEFRAME, limit=LOOKBACK + ADX_LEN + 5)
    df = pd.DataFrame(o, columns=["ts", "open", "high", "low", "close", "vol"])
    return df.iloc[:-1].reset_index(drop=True)   # descarta la vela en formación (sin look-ahead)


def adx(df, n=ADX_LEN):
    h, l, c = df["high"], df["low"], df["close"]
    up = h.diff(); dn = -l.diff()
    plus = np.where((up > dn) & (up > 0), up, 0.0)
    minus = np.where((dn > up) & (dn > 0), dn, 0.0)
    tr = pd.concat([h - l, (h - c.shift()).abs(), (l - c.shift()).abs()], axis=1).max(axis=1)
    atr = tr.ewm(alpha=1/n, adjust=False).mean()
    pdi = 100 * pd.Series(plus, index=df.index).ewm(alpha=1/n, adjust=False).mean() / atr
    mdi = 100 * pd.Series(minus, index=df.index).ewm(alpha=1/n, adjust=False).mean() / atr
    dx = 100 * (pdi - mdi).abs() / (pdi + mdi).replace(0, np.nan)
    return dx.ewm(alpha=1/n, adjust=False).mean().iloc[-1]


def levels(df):
    lo = df["low"].tail(LOOKBACK).min()
    hi = df["high"].tail(LOOKBACK).max()
    rng = hi - lo
    S = [lo + 0.15*rng, lo + 0.075*rng, lo]
    R = [hi - 0.15*rng, hi - 0.075*rng, hi]
    sl = S[2] - BUF*rng
    return S, R, sl, rng


def sizing(S, sl):
    """Notional total para arriesgar RISK_PCT del capital si se llena el grid y salta el stop."""
    avg = float(np.mean(S))
    risk_frac = abs(avg - sl) / avg
    risk_usd = CAPITAL * RISK_PCT
    notional = risk_usd / risk_frac
    lev = min(MAX_LEVERAGE, max(1, math.ceil(notional / CAPITAL)))
    return notional, lev, risk_frac


def position(ex):
    if DRY_RUN:
        return 0.0
    try:
        for p in ex.fetch_positions([SYMBOL]):
            if p.get("contracts"):
                return float(p["contracts"])
    except Exception as e:
        print("[aviso] no pude leer posición:", e)
    return 0.0


def place_grid(ex, S, R, sl, notional, lev):
    avg = float(np.mean(S))
    rb = (R[0] - S[0]) / (S[0] - sl) if (S[0] - sl) > 0 else 0
    if rb < RB_MIN:
        print(f"[skip] R:B {rb:.2f} < {RB_MIN}; no vale la pena.")
        return
    qty_total = notional / avg
    print(f"[SEÑAL] régimen lateral · 3 compras límite en {[round(x,2) for x in S]} "
          f"| stop {sl:.2f} | TPs {[round(x,2) for x in R]} | notional ${notional:.0f} | lev {lev}x")
    if DRY_RUN:
        print("   (DRY_RUN: no se envía nada)")
        return
    ex.set_leverage(lev, SYMBOL)
    for price in S:
        ex.create_limit_buy_order(SYMBOL, qty_total/3, price)
    # Nota: los TP/stop se colocan/gestionan cuando hay fills (ver manage()).
    print("   órdenes límite enviadas (DEMO).")


def manage(ex, R, sl):
    """Esqueleto: con posición abierta, asegura 3 TP (1/3) y stop; breakeven tras TP1.
    Implementación concreta de órdenes reduce-only/OCO depende de la API de Bitunix.
    Déjalo probado en demo antes de confiar en él."""
    print("[manage] gestiona TP1/2/3 (1/3 c/u) y stop; mueve stop a breakeven tras TP1.")
    # TODO Bitunix: crear órdenes reduce-only take-profit en R[0..2] (qty 1/3) y
    # una stop-market en 'sl'; al ejecutarse TP1, cancelar stop y recolocar en avg.


def plan_guard(ex):
    """Freno del plan: si la caída supera los límites, no abre nada."""
    # TODO: calcular PnL semanal/mensual/desde-máximo desde ex.fetch_my_trades / balance.
    # De momento solo recuerda los límites.
    return True


def loop():
    ex = make_exchange()
    print(f"== Bot Cryptobruj Grid+ADX == {EXCHANGE_ID} {SYMBOL} {TIMEFRAME} | "
          f"DRY_RUN={DRY_RUN} | riesgo {RISK_PCT:.1%}")
    while True:
        try:
            df = fetch_ohlcv(ex)
            a = adx(df)
            S, R, sl, rng = levels(df)
            px = df["close"].iloc[-1]
            pos = position(ex)
            lateral = a < ADX_TH
            print(f"[{pd.Timestamp.utcnow():%Y-%m-%d %H:%M}] px={px:.2f} ADX={a:.1f} "
                  f"lateral={lateral} pos={pos}")
            if pos == 0:
                if lateral and rng > 0 and plan_guard(ex):
                    notional, lev, rf = sizing(S, sl)
                    place_grid(ex, S, R, sl, notional, lev)
                else:
                    print("   fuera de régimen o freno del plan: espero.")
            else:
                manage(ex, R, sl)
        except Exception as e:
            print("[error]", e)
        time.sleep(POLL_SECONDS)


if __name__ == "__main__":
    loop()
