# Fase 04 - Aprovechar caidas (LADO CORTO) en activos NO cripto: oro, plata y ETFs, en DIARIO.
# Mismas 3 ideas (A ruptura-baja, B vender-rebote, C vol-extremo) con filtro bajista SMA200 (directa en diario).
# Reusa el MOTOR real (simular_corto, metricas, rsi_cutler, constantes) de bajista_abc_comparar.py.
import numpy as np
import pandas as pd
from pathlib import Path
import bajista_abc_comparar as M

DATA = Path(__file__).resolve().parent.parent / "datos"
RES = Path(__file__).resolve().parent.parent / "resultados"

ACTIVOS = {
    "GLD oro":  "gld_1d_yahoo.csv",
    "SLV plata": "slv_1d_yahoo.csv",
    "SPY sp500": "spy_1d_yahoo.csv",
    "QQQ nasdaq": "qqq_1d_yahoo.csv",
    "IBB biotec": "ibb_1d_yahoo.csv",
    "MTUM momentum": "mtum_1d_yahoo.csv",
}


def construir_senales_diario(df):
    o, h, l, c, v = (df[x].values for x in ("open", "high", "low", "close", "volume"))
    min_prev = pd.Series(l).rolling(M.VENTANA_A).min().shift(1).values
    rsi = M.rsi_cutler(c, M.RSI_N)
    ma = pd.Series(c).rolling(M.MA_N).mean().values     # SMA200 diaria directa
    vol_med = pd.Series(v).rolling(M.VOL_N).mean().shift(1).values
    bajista = c < ma                                     # condicion bajista: precio < SMA200
    sen_A = (c < min_prev) & bajista
    sen_B = (rsi > M.SC_B) & bajista                     # sobrecompra corta en regimen bajista
    sen_C = (v > M.VOL_K * vol_med) & (c < o) & bajista
    return {"A ruptura-baja": sen_A, "B vender-rebote": sen_B, "C vol-extremo": sen_C}


def main():
    filas = []
    for etiqueta, archivo in ACTIVOS.items():
        ruta = DATA / archivo
        if not ruta.exists():
            print(f"(falta {archivo}, salto)"); continue
        df = pd.read_csv(ruta, parse_dates=["fecha"]).rename(columns={"fecha": "time"})
        df = df.sort_values("time").dropna(subset=["close"]).reset_index(drop=True)
        n = len(df); corte = int(n * 0.70)
        senales = construir_senales_diario(df)
        print(f"\n########## {etiqueta}  ({df['time'].iloc[0].date()} -> {df['time'].iloc[-1].date()}, {n} dias, corte 70% {df['time'].iloc[corte].date()}) ##########")
        for nombre, sen in senales.items():
            _, ops, eq, _ = M.simular_corto(df, sen, corte, n)   # FUERA DE MUESTRA
            fb, fb_sin, nops, dd = M.metricas(ops, eq)
            ver = sum([fb >= 1.3, nops >= 30, abs(dd) < 20, fb_sin > 1])
            filas.append((f"{etiqueta} | {nombre}", nops, fb, fb_sin, dd, ver))
            print(f"  [{nombre:16}] FM: ops={nops:4} | FB={fb:5.2f} | FB_sin={fb_sin:5.2f} | caida={dd:6.1f}% | {ver}/4")
    resumen = pd.DataFrame(filas, columns=["caso", "ops", "FB", "FB_sin_mejor", "caida_%", "veredicto_4"])
    resumen.to_csv(RES / "bajista_abc_multiactivo.csv", index=False)
    print("\n===== RESUMEN FUERA DE MUESTRA (4 numeros TIS) · oro/plata/ETFs · filtro bajista SMA200 =====")
    print(resumen.to_string(index=False))
    print(f"\nGuardado: {RES / 'bajista_abc_multiactivo.csv'}")


if __name__ == "__main__":
    main()
