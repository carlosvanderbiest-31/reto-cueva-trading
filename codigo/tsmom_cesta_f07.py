# Fase 07 - Tamaño y riesgo de la cesta TSMOM v2.
# Barre el objetivo de volatilidad de la CARTERA y busca el que deja la caida < 20% de forma ROBUSTA
# (en Monte Carlo, no en un solo camino), midiendo cuanto retorno cuesta. Tambien valida a costes x2.
# Reusa construir_cartera (v2), metricas (v1) y cuatro_numeros (robustez). No optimiza la senal: solo el riesgo.
import numpy as np
import pandas as pd
from pathlib import Path
import tsmom_cesta_v2 as V2
import tsmom_cesta as V1
import tsmom_cesta_robustez as R

RES = Path(__file__).resolve().parent.parent / "resultados"
RES.mkdir(exist_ok=True)
VOLS = [0.06, 0.08, 0.10, 0.12]
N_MC, BLOQUE, SEMILLA = 2000, 21, 7

lineas = []
def log(s=""):
    print(s); lineas.append(s)


def mc_dd_bajo20(oos):
    rng = np.random.default_rng(SEMILLA)
    arr = oos.values; m = len(arr); nb = int(np.ceil(m / BLOQUE))
    dds = []
    for _ in range(N_MC):
        starts = rng.integers(0, m - BLOQUE, size=nb)
        path = np.concatenate([arr[s:s + BLOQUE] for s in starts])[:m]
        eq = np.cumprod(1 + path)
        dds.append(((eq - np.maximum.accumulate(eq)) / np.maximum.accumulate(eq)).min() * 100)
    dds = np.array(dds)
    return (np.abs(dds) < 20).mean() * 100, np.percentile(dds, 5)


def fila(tv, cost):
    d = V2.construir_cartera(cost_rt=cost, tgt_vol_port=tv)
    oos = d["port"][d["port"].index >= d["corte"]]
    cagr, v, sh, dd, _, _ = V1.metricas_cartera(oos)
    fb, n, dd2, fbnb, s = R.cuatro_numeros(d)
    pct20, ddp5 = mc_dd_bajo20(oos)
    return dict(tv=tv, cost=cost, cagr=cagr, vol=v, sh=sh, dd=dd, fb=fb, n=n, fbnb=fbnb, s=s, pct20=pct20, ddp5=ddp5)


def main():
    log("########## FASE 07 · TAMAÑO Y RIESGO · Cesta TSMOM v2 ##########")
    log("Objetivo: caida fuera de muestra < 20% y robusta (MC % caminos < 20% alto). Coste normal 0.15%.")
    log(f"\n{'vol_obj':>7} | {'CAGR':>6} | {'vol':>5} | {'Sharpe':>6} | {'caida':>7} | {'FB':>4} | {'ops':>4} | {'4num':>4} | {'MC %<20%':>8} | {'MC caida p5':>11}")
    filas = []
    for tv in VOLS:
        r = fila(tv, 0.0015)
        filas.append(r)
        log(f"{tv*100:6.0f}% | {r['cagr']*100:5.2f}% | {r['vol']*100:4.1f}% | {r['sh']:6.2f} | {r['dd']:6.1f}% | {r['fb']:.2f} | {r['n']:>4} | {r['s']}/4 | {r['pct20']:7.0f}% | {r['ddp5']:10.1f}%")

    # elegir el mayor vol que cumpla caida OOS < 20% y MC robusto (>=80% caminos < 20%)
    ok = [r for r in filas if abs(r["dd"]) < 20 and r["pct20"] >= 80]
    elegido = max(ok, key=lambda r: r["tv"]) if ok else min(filas, key=lambda r: abs(r["dd"]))
    log(f"\nElegido (mayor retorno que cumple caida<20% robusta): vol objetivo {elegido['tv']*100:.0f}%")
    base12 = next(r for r in filas if r["tv"] == 0.12)
    log(f"  Coste en retorno vs 12%: CAGR {base12['cagr']*100:.2f}% -> {elegido['cagr']*100:.2f}% | caida {base12['dd']:.1f}% -> {elegido['dd']:.1f}%")

    # validacion del elegido a costes x2
    r2 = fila(elegido["tv"], 0.0030)
    log(f"\n=== Validacion del elegido ({elegido['tv']*100:.0f}%) a COSTES x2 (0.30%) ===")
    log(f"  CAGR={r2['cagr']*100:.2f}% | caida={r2['dd']:.1f}% | FB={r2['fb']:.2f} | FB_sin={r2['fbnb']:.2f} | ops={r2['n']} | {r2['s']}/4 | MC %<20%={r2['pct20']:.0f}%")

    v = elegido
    chk4 = [v["fb"] >= 1.3, v["n"] >= 30, abs(v["dd"]) < 20, v["fbnb"] > 1]
    log(f"\n=== 4 numeros del elegido (coste normal, fuera de muestra) ===")
    log(f"  FB={v['fb']:.2f} | ops={v['n']} | caida={v['dd']:.1f}% | FB_sin={v['fbnb']:.2f} -> {sum(chk4)}/4")

    (RES / "tsmom_cesta_f07.txt").write_text("\n".join(lineas), encoding="utf-8")
    log(f"\nGuardado: {RES/'tsmom_cesta_f07.txt'}")


if __name__ == "__main__":
    main()
