# Fase 08 (previo al despliegue) - Revalidacion de la cesta TSMOM v2 recortada a los instrumentos
# que SI existen en MetaTrader 5 retail. Se caen IBB y MTUM (no suele haberlos). La cesta validada
# tenia 8 activos; quitar 2 es una cesta DISTINTA, asi que hay que comprobar que sigue pasando los
# 4 numeros fuera de muestra al 6% de vol objetivo ANTES de escribir el EA. No optimiza nada.
# Reusa construir_cartera (v2), metricas_cartera/cargar (v1) y cuatro_numeros (robustez).
import numpy as np
from pathlib import Path
import tsmom_cesta as V1
import tsmom_cesta_v2 as V2
import tsmom_cesta_robustez as R

RES = Path(__file__).resolve().parent.parent / "resultados"
RES.mkdir(exist_ok=True)

# --- recorte: solo los instrumentos de MT5 (SP500, NAS100, XAU, XAG, BTC, ETH) ---
FUERA = {"IBB", "MTUM"}
TGT = 0.06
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
    return (np.abs(np.array(dds)) < 20).mean() * 100


def validar(etq, cost):
    d = V2.construir_cartera(cost_rt=cost, tgt_vol_port=TGT)
    oos = d["port"][d["port"].index >= d["corte"]]
    cagr, v, sh, dd, _, _ = V1.metricas_cartera(oos)
    fb, n, dd2, fbnb, s = R.cuatro_numeros(d)
    pct20 = mc_dd_bajo20(oos)
    log(f"  [{etq:14}] FB={fb:.2f} | ops={n} | caida={dd:.1f}% | FB_sin={fbnb:.2f} | {s}/4 | "
        f"CAGR={cagr*100:.2f}% Sharpe={sh:.2f} | MC %<20%={pct20:.0f}%")
    return s


def main():
    # recortar la cesta GLOBAL que usan v2/robustez
    V1.ACTIVOS = {k: val for k, val in V1.ACTIVOS.items() if k not in FUERA}
    log("########## FASE 08 (previo) · CESTA TSMOM recortada a MetaTrader 5 ##########")
    log(f"Activos MT5: {', '.join(V1.ACTIVOS)} | vol cartera obj {TGT:.0%} | fuera: {', '.join(FUERA)}")
    log("Mapa a simbolos CFD: SPY->SP500, QQQ->NAS100, GLD->XAUUSD, SLV->XAGUSD, BTC->BTCUSD, ETH->ETHUSD")
    log("\n=== 4 numeros fuera de muestra (coste normal 0.15% y x2) ===")
    s1 = validar("normal 0.15%", 0.0015)
    s2 = validar("x2 0.30%", 0.0030)
    log(f"\nVEREDICTO cesta de 6 (MT5): {s1}/4 a coste normal, {s2}/4 a costes x2.")
    (RES / "tsmom_cesta_mt5.txt").write_text("\n".join(lineas), encoding="utf-8")
    log(f"\nGuardado: {RES / 'tsmom_cesta_mt5.txt'}")


if __name__ == "__main__":
    main()
