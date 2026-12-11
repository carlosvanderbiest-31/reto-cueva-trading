# Descarga NRPL (Net Realized Profit/Loss) de BTC desde la API GRATUITA de BGeometrics (bitcoin-data.com).
# Sin token. Devuelve ~ultimos 4 anios (limite del plan gratis). Diario.
#   /v1/realized-profit  -> realizedProfit (USD, >=0)
#   /v1/realized-loss    -> realizedLoss   (USD, <=0)
#   /v1/profit-loss      -> profitLoss     (RATIO profit/loss, ~1)
# NRPL neto (USD) = realizedProfit + realizedLoss  (la perdida ya viene en negativo).
#   nrpl_usd < 0  -> se realiza mas perdida que beneficio (capitulacion / idea "comprar")
#   nrpl_usd >> 0 -> toma masiva de beneficio (euforia / idea "vender")
import json
import urllib.request
from pathlib import Path
import pandas as pd

BASE = "https://bitcoin-data.com/v1"
OUT = Path(__file__).resolve().parent.parent / "datos" / "btc_nrpl_bgeometrics.csv"
RES = Path(__file__).resolve().parent.parent / "resultados"
RES.mkdir(exist_ok=True)


def bajar(endpoint, campo):
    req = urllib.request.Request(f"{BASE}/{endpoint}", headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=30) as r:
        data = json.loads(r.read().decode("utf-8", "replace"))
    s = pd.DataFrame(data)[["d", campo]].rename(columns={"d": "fecha", campo: campo})
    s["fecha"] = pd.to_datetime(s["fecha"])
    return s


def main():
    rp = bajar("realized-profit", "realizedProfit")
    rl = bajar("realized-loss", "realizedLoss")
    pr = bajar("profit-loss", "profitLoss")
    df = rp.merge(rl, on="fecha", how="outer").merge(pr, on="fecha", how="outer").sort_values("fecha")
    df = df.rename(columns={"realizedProfit": "realized_profit_usd",
                            "realizedLoss": "realized_loss_usd",
                            "profitLoss": "pl_ratio"})
    df["nrpl_usd"] = df["realized_profit_usd"] + df["realized_loss_usd"]
    df = df[["fecha", "realized_profit_usd", "realized_loss_usd", "nrpl_usd", "pl_ratio"]]
    df.to_csv(OUT, index=False, date_format="%Y-%m-%d")

    # --- informe de calidad ---
    n = len(df)
    nul = df.isna().sum().to_dict()
    neg = int((df["nrpl_usd"] < 0).sum())
    pos = int((df["nrpl_usd"] > 0).sum())
    rep = (f"NRPL BGeometrics (bitcoin-data.com, gratis)\n"
           f"Filas: {n} | rango: {df['fecha'].min().date()} -> {df['fecha'].max().date()}\n"
           f"Nulos por columna: {nul}\n"
           f"Dias NRPL negativo (compra): {neg} ({neg/n*100:.1f}%) | positivo (venta): {pos} ({pos/n*100:.1f}%)\n"
           f"nrpl_usd min: {df['nrpl_usd'].min():.3e} | max: {df['nrpl_usd'].max():.3e}\n"
           f"Guardado: {OUT}\n")
    (RES / "btc_nrpl_calidad.txt").write_text(rep, encoding="utf-8")
    print(rep)


if __name__ == "__main__":
    main()
