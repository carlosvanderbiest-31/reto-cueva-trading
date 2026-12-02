#!/usr/bin/env python
"""
Simulador de PAPER TRADING local · Cryptobruj Grid + Régimen ADX
100% gratis, sin claves, sin TradingView. Usa datos reales en vivo (ccxt, binance).
Cuenta virtual de $1.000, riesgo 1% por operación. Reutiliza el motor validado.

Dos modos:
  REPLAY (por defecto): simula los últimos N días al instante y te da el estado de
      cuenta (operaciones, P&L, curva). Como un mini-backtest reciente.
          python robots/paper_sim.py --days 180
  LIVE: cada hora revisa velas nuevas, registra las operaciones que se cierran y
      te dice el estado actual (plano / en posición, niveles, equity).
          python robots/paper_sim.py --live

Salida: resultados/paper_sim_<SYM>_trades.csv  +  resumen en pantalla.
"""
import sys, os, time, argparse
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from pathlib import Path
import numpy as np
import pandas as pd
import ccxt
import backtest_cryptobruj_grid as bt

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "resultados"
CAPITAL = 1000.0
RISK = 0.01              # 1% por operación (empieza en 0.005 en real)
SYMBOL_CCXT = {"BTCUSDT_1h": "BTC/USDT", "ETHUSDT_1h": "ETH/USDT"}


def fetch_live(sym_ccxt, days):
    ex = ccxt.binance({"enableRateLimit": True})
    need = days * 24 + 350                      # + calentamiento (rango 100 + ADX)
    since = ex.milliseconds() - need * 3600_000
    rows = []
    while True:
        batch = ex.fetch_ohlcv(sym_ccxt, "1h", since=since, limit=1000)
        if not batch:
            break
        rows += batch
        since = batch[-1][0] + 3600_000
        if len(batch) < 1000:
            break
        time.sleep(ex.rateLimit / 1000)
    df = pd.DataFrame(rows, columns=["ts", "open", "high", "low", "close", "volume"]).drop_duplicates("ts")
    df["time"] = pd.to_datetime(df["ts"], unit="ms", utc=True)
    return df[["time", "open", "high", "low", "close", "volume"]].iloc[:-1].reset_index(drop=True)


def account_from_trades(tr):
    """Convierte R-múltiplos a una cuenta de $1.000 con riesgo 1% compuesto."""
    eq = CAPITAL
    recs = []
    for _, t in tr.iterrows():
        pnl = eq * RISK * t["R"]
        eq += pnl
        recs.append({
            "entrada": t["entry_time"], "salida": t["exit_time"], "motivo": t["reason"],
            "R": round(t["R"], 2), "pnl_usd": round(pnl, 2), "equity": round(eq, 2),
        })
    return pd.DataFrame(recs)


def summarize(acc, sym, dias):
    if acc.empty:
        print(f"\n[{sym}] sin operaciones en los últimos {dias} días (quizá todo en tendencia).")
        return
    eqf = acc["equity"].iloc[-1]
    wr = (acc["R"] > 0).mean()
    peak = acc["equity"].cummax()
    dd = ((acc["equity"] - peak) / peak).min()
    print(f"\n===== CUENTA PAPEL · {sym} · últimos {dias} días =====")
    print(f"  capital inicial : ${CAPITAL:,.2f}")
    print(f"  capital final   : ${eqf:,.2f}  ({eqf/CAPITAL-1:+.1%})")
    print(f"  operaciones     : {len(acc)}   aciertos: {wr:.0%}")
    print(f"  caída máxima    : {dd:.1%}")
    print(f"  últimas 5 operaciones:")
    for _, r in acc.tail(5).iterrows():
        print(f"    {str(r['entrada'])[:16]} -> {str(r['salida'])[:16]}  {r['motivo']:<11} "
              f"R={r['R']:+.2f}  ${r['pnl_usd']:+.2f}  eq=${r['equity']:,.2f}")
    path = OUT / f"paper_sim_{sym}_trades.csv"
    acc.to_csv(path, index=False)
    print(f"  CSV: {path}")


def run_once(sym, days):
    df = bt.add_regime(fetch_live(SYMBOL_CCXT[sym], days))
    # recorta al tramo de 'days' pero deja el calentamiento para add_regime/run
    trades = pd.DataFrame(bt.run(df, "long", 100, 0.10, 1.5, "adx"))
    if not trades.empty:
        trades = trades[~trades["R"].isna()].reset_index(drop=True)
    acc = account_from_trades(trades) if not trades.empty else pd.DataFrame()
    # estado actual
    a = df["adx"].iloc[-1]
    lo = df["low"].tail(100).min(); hi = df["high"].tail(100).max()
    px = df["close"].iloc[-1]
    estado = "EN RÉGIMEN (operaría)" if a < bt.ADX_TH else "fuera de régimen (espera)"
    return acc, (px, a, lo, hi, estado)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--symbol", default="BTCUSDT_1h", choices=list(SYMBOL_CCXT))
    ap.add_argument("--days", type=int, default=180)
    ap.add_argument("--live", action="store_true")
    args = ap.parse_args()
    OUT.mkdir(exist_ok=True)

    if not args.live:
        acc, st = run_once(args.symbol, args.days)
        summarize(acc, args.symbol, args.days)
        print(f"\n  ESTADO AHORA: px={st[0]:.2f}  ADX={st[1]:.1f}  rango[{st[2]:.0f}-{st[3]:.0f}]  -> {st[4]}")
        return

    print(f"== PAPER LIVE == {args.symbol} | revisa cada hora | Ctrl+C para parar")
    seen = set()
    while True:
        try:
            acc, st = run_once(args.symbol, max(args.days, 30))
            nuevas = 0
            if not acc.empty:
                for _, r in acc.iterrows():
                    k = str(r["entrada"]) + str(r["salida"])
                    if k not in seen:
                        seen.add(k); nuevas += 1
            print(f"[{pd.Timestamp.utcnow():%Y-%m-%d %H:%M}] px={st[0]:.2f} ADX={st[1]:.1f} {st[4]} "
                  f"| equity=${acc['equity'].iloc[-1] if not acc.empty else CAPITAL:,.2f} | nuevas={nuevas}")
        except Exception as e:
            print("[error]", e)
        time.sleep(3600)


if __name__ == "__main__":
    main()
