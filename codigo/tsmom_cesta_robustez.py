# Fase 06 - Robustez de la cesta TSMOM v2 (estrategia GENERAL).
#   1) Costes x2: ¿sobrevive si doblamos el coste por cambio?
#   2) Monte Carlo: bootstrap por bloques de los retornos fuera de muestra -> distribucion de CAGR y caida.
#   3) Años malos: retorno por año, para ver que no depende de uno solo.
# Reusa construir_cartera() de tsmom_cesta_v2 y las metricas de tsmom_cesta.
import numpy as np
import pandas as pd
from pathlib import Path
import tsmom_cesta_v2 as V2
import tsmom_cesta as V1

RES = Path(__file__).resolve().parent.parent / "resultados"
RES.mkdir(exist_ok=True)
N_MC, BLOQUE, SEMILLA = 2000, 21, 7

lineas = []
def log(s=""):
    print(s); lineas.append(s)


def cuatro_numeros(d):
    net, posw_m, port, corte = d["net"], d["posw_m"], d["port"], d["corte"]
    todas = []
    for k in V1.ACTIVOS:
        todas += [pnl for pnl, oos in V1.trades_de(net[k].values, np.sign(posw_m[k].values), net.index, corte) if oos]
    r = np.array(todas)
    g = r[r > 0].sum(); p = -r[r < 0].sum()
    fb = g / p if p > 0 else float("inf")
    fb_nb = (lambda rr: (rr[rr > 0].sum() / -rr[rr < 0].sum()) if (rr < 0).any() else float("inf"))(np.delete(r, np.argmax(r))) if len(r) > 1 else 0
    _, _, _, dd, _, _ = V1.metricas_cartera(port[port.index >= corte])
    chk = [fb >= 1.3, len(r) >= 30, abs(dd) < 20, fb_nb > 1]
    return fb, len(r), dd, fb_nb, sum(chk)


def main():
    log("########## FASE 06 · ROBUSTEZ · Cesta TSMOM v2 ##########")

    # 1) Costes x1 vs x2
    log("\n=== 1) Costes (fuera de muestra) ===")
    for etq, c in [("normal 0.15%", 0.0015), ("x2 0.30%", 0.0030)]:
        d = V2.construir_cartera(cost_rt=c)
        fb, n, dd, fbnb, s = cuatro_numeros(d)
        cagr, v, sh, _, _, _ = V1.metricas_cartera(d["port"][d["port"].index >= d["corte"]])
        log(f"  [{etq:14}] FB={fb:.2f} | ops={n} | caida={dd:.1f}% | FB_sin={fbnb:.2f} | {s}/4 | CAGR={cagr*100:.2f}% Sharpe={sh:.2f}")

    # base para MC y años (coste normal)
    d = V2.construir_cartera()
    port = d["port"]; oos = port[port.index >= d["corte"]]

    # 2) Monte Carlo por bloques sobre los retornos OOS
    log(f"\n=== 2) Monte Carlo ({N_MC} caminos, bloques de {BLOQUE} dias, sobre FUERA DE MUESTRA) ===")
    rng = np.random.default_rng(SEMILLA)
    arr = oos.values; m = len(arr); nb = int(np.ceil(m / BLOQUE))
    cagrs, dds = [], []
    for _ in range(N_MC):
        starts = rng.integers(0, m - BLOQUE, size=nb)
        path = np.concatenate([arr[s:s + BLOQUE] for s in starts])[:m]
        eq = np.cumprod(1 + path)
        cagrs.append(eq[-1] ** (252 / m) - 1)
        dds.append(((eq - np.maximum.accumulate(eq)) / np.maximum.accumulate(eq)).min() * 100)
    cagrs = np.array(cagrs); dds = np.array(dds)
    log(f"  CAGR  p5={np.percentile(cagrs,5)*100:5.2f}% | mediana={np.percentile(cagrs,50)*100:5.2f}% | p95={np.percentile(cagrs,95)*100:5.2f}%")
    log(f"  Caida p5(peor)={np.percentile(dds,5):6.1f}% | mediana={np.percentile(dds,50):6.1f}% | p95(mejor)={np.percentile(dds,95):6.1f}%")
    log(f"  % caminos con CAGR>0: {(cagrs>0).mean()*100:.0f}% | % con caida < 20%: {(np.abs(dds)<20).mean()*100:.0f}%")

    # 3) Años malos
    log("\n=== 3) Retorno por año (cartera completa) ===")
    anual = port.groupby(port.index.year).apply(lambda g: (1 + g).prod() - 1)
    fila = "  " + "  ".join(f"{a}:{v*100:+.0f}%" for a, v in anual.items())
    log(fila)
    peor = anual.idxmin()
    log(f"  Peor año: {peor} ({anual.min()*100:+.1f}%) | años positivos: {(anual>0).mean()*100:.0f}%")

    (RES / "tsmom_cesta_robustez.txt").write_text("\n".join(lineas), encoding="utf-8")
    log(f"\nGuardado: {RES/'tsmom_cesta_robustez.txt'}")


if __name__ == "__main__":
    main()
