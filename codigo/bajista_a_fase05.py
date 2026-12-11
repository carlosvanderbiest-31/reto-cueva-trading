# Fase 05 - Meseta (no pico) de la estrategia A: ruptura a la baja en BTC 4h con filtro bajista SMA200.
# Reusa el MOTOR real (simular_corto, metricas) de bajista_abc_comparar.py; aqui solo barremos parametros.
# Se busca MESETA: una zona donde los VECINOS tambien funcionan. Se juzga FUERA DE MUESTRA, sin bajar el 1.3.
import numpy as np
import pandas as pd
from pathlib import Path
import bajista_abc_comparar as M   # motor comun

DATA = Path(__file__).resolve().parent.parent / "datos"
RES = Path(__file__).resolve().parent.parent / "resultados"

VENTANAS = [15, 20, 25, 30, 35, 40, 50]
RRS = [1.5, 2.0, 2.5, 3.0]
MULTS = [1.5, 2.0, 2.5]
OPS_MIN_IS = 20   # minimo de operaciones en muestra para considerar una celda


def bajista_mask(df):
    s = df.set_index("time")["close"]
    sma200d_prev = s.resample("1D").last().rolling(200).mean().shift(1)
    dia = df["time"].dt.floor("D")
    return (df["close"].values < dia.map(sma200d_prev).values)


def correr(df, ini, fin, ventana, mult, rr, bajista):
    l = df["low"].values; c = df["close"].values
    min_prev = pd.Series(l).rolling(ventana).min().shift(1).values
    sen = (c < min_prev) & bajista
    M.MULT_STOP, M.RR = mult, rr          # parchea los globales que usa el motor
    _, ops, eq, _ = M.simular_corto(df, sen, ini, fin)
    fb, fb_sin, nops, dd = M.metricas(ops, eq)
    return fb, fb_sin, nops, dd


def main():
    df = pd.read_csv(DATA / "BTCUSDT_4h.csv", parse_dates=["time"]).sort_values("time").reset_index(drop=True)
    n = len(df); corte = int(n * 0.70)
    bajista = bajista_mask(df)
    ini = 201

    filas = []
    for mult in MULTS:
        for v in VENTANAS:
            for rr in RRS:
                fb_is, _, ops_is, _ = correr(df, ini, corte, v, mult, rr, bajista)
                fb_oos, fbsin_oos, ops_oos, dd_oos = correr(df, corte, n, v, mult, rr, bajista)
                filas.append(dict(ventana=v, rr=rr, mult=mult,
                                  fb_is=fb_is, ops_is=ops_is,
                                  fb_oos=fb_oos, fbsin_oos=fbsin_oos, ops_oos=ops_oos, dd_oos=dd_oos))
    r = pd.DataFrame(filas)
    r.to_csv(RES / "bajista_a_fase05.csv", index=False)

    # --- meseta sobre FB EN MUESTRA (que es donde se disena) ---
    print("FB EN MUESTRA por VENTANA (filas) x RR (cols), un bloque por MULT. '.' = <20 ops")
    for mult in MULTS:
        print(f"\nMULT_STOP={mult}")
        print("ven\\rr  " + "  ".join(f"{rr:>5}" for rr in RRS))
        for v in VENTANAS:
            cells = []
            for rr in RRS:
                row = r[(r.ventana == v) & (r.rr == rr) & (r.mult == mult)].iloc[0]
                cells.append(f"{row.fb_is:5.2f}" if row.ops_is >= OPS_MIN_IS else "    .")
            print(f"{v:>5}   " + "  ".join(cells))

    # centro de meseta: celda con mayor MINIMO de FB_is entre sus vecinos (ventana/rr) al mismo mult
    def vecino_min(v, rr, mult):
        vi, ri = VENTANAS.index(v), RRS.index(rr)
        vals = []
        for dv in (-1, 0, 1):
            for dr in (-1, 0, 1):
                a, b = vi + dv, ri + dr
                if 0 <= a < len(VENTANAS) and 0 <= b < len(RRS):
                    row = r[(r.ventana == VENTANAS[a]) & (r.rr == RRS[b]) & (r.mult == mult)].iloc[0]
                    if row.ops_is < OPS_MIN_IS:
                        return -1
                    vals.append(row.fb_is)
        return min(vals) if vals else -1

    r["meseta"] = [vecino_min(row.ventana, row.rr, row.mult) for row in r.itertuples()]
    centro = r.sort_values("meseta", ascending=False).iloc[0]
    print(f"\nCENTRO DE MESETA (mejor peor-vecino en muestra): ventana={int(centro.ventana)} rr={centro.rr} mult={centro.mult} | peor vecino FB_is={centro.meseta:.2f}")
    print("\n=== Ese mismo juego de parametros FUERA DE MUESTRA (4 numeros TIS) ===")
    chk = [centro.fb_oos >= 1.3, centro.ops_oos >= 30, abs(centro.dd_oos) < 20, centro.fbsin_oos > 1]
    print(f"  FB={centro.fb_oos:.2f} (>=1.3 {'PASA' if chk[0] else 'FALLA'}) | ops={int(centro.ops_oos)} ({'PASA' if chk[1] else 'FALLA'}) | "
          f"caida={centro.dd_oos:.1f}% ({'PASA' if chk[2] else 'FALLA'}) | FB_sin={centro.fbsin_oos:.2f} ({'PASA' if chk[3] else 'FALLA'})")
    print(f"  VEREDICTO FUERA DE MUESTRA: {sum(chk)}/4")
    print(f"\nGuardado: {RES / 'bajista_a_fase05.csv'}")


if __name__ == "__main__":
    main()
