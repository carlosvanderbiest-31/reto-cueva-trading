#!/usr/bin/env python
"""Re-descarga velas 1H de Binance a datos/<SIM>_1h.csv (formato time,open,high,low,close,volume).
Paginado con ccxt. Uso: python download_datos.py"""
import time as _t
from pathlib import Path
import ccxt
import pandas as pd

OUT = Path(__file__).parent / "datos"
OUT.mkdir(exist_ok=True)
START = "2018-01-01T00:00:00Z"
PAIRS = {"BTCUSDT_1h": "BTC/USDT", "ETHUSDT_1h": "ETH/USDT"}


def fetch_all(ex, symbol):
    since = ex.parse8601(START)
    now = ex.milliseconds()
    rows = []
    while since < now:
        batch = ex.fetch_ohlcv(symbol, "1h", since=since, limit=1000)
        if not batch:
            break
        rows += batch
        since = batch[-1][0] + 3600_000
        _t.sleep(ex.rateLimit / 1000)
        if len(batch) < 1000:
            break
    return rows


def main():
    ex = ccxt.binance({"enableRateLimit": True})
    for name, sym in PAIRS.items():
        print(f">> bajando {sym} ...")
        rows = fetch_all(ex, sym)
        df = pd.DataFrame(rows, columns=["ts", "open", "high", "low", "close", "volume"])
        df = df.drop_duplicates("ts").sort_values("ts")
        df["time"] = pd.to_datetime(df["ts"], unit="ms", utc=True)
        df = df[["time", "open", "high", "low", "close", "volume"]]
        path = OUT / f"{name}.csv"
        df.to_csv(path, index=False)
        print(f"   {len(df)} velas -> {path}  ({df['time'].iloc[0].date()} a {df['time'].iloc[-1].date()})")


if __name__ == "__main__":
    main()
