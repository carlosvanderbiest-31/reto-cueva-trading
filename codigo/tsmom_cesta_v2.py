# Cesta TSMOM v2 - trend-following GENERAL (todo regimen), no solo bajista.
# Mejoras sobre v1: (1) rebalanceo MENSUAL (menos whipsaw y costes), (2) objetivo de volatilidad de la
# CARTERA (capa la caida), manteniendo largo/corto diversificado. Se juzga como estrategia general:
# rendimiento global y fuera de muestra vs comprar y mantener SPY, en todos los regimenes.
import numpy as np
import pandas as pd
from pathlib import Path
import tsmom_cesta as V1

RES = Path(__file__).resolve().parent.parent / "resultados"
RES.mkdir(exist_ok=True)

L = 100
VOL_N = 60
TGT_VOL_ACT = 0.20     # vol objetivo por activo
TGT_VOL_PORT = 0.12    # vol objetivo de la CARTERA (capa el riesgo)
LEV_CAP, SCALE_CAP = 3.0, 2.0
COST_RT = 0.0015
SPLIT = 0.70
ANN = 252

lineas = []
def log(s=""):
    print(s); lineas.append(s)


def construir_cartera(cost_rt=COST_RT, tgt_vol_port=TGT_VOL_PORT):
    """Construye la cartera TSMOM v2 y devuelve las series clave (reutilizable por robustez)."""
    series = {k: V1.cargar(t, f) for k, (t, f) in V1.ACTIVOS.items()}
    px = pd.DataFrame(series).sort_index()
    ret = px.pct_change()
    pos = np.sign(px / px.shift(L) - 1)
    w = (TGT_VOL_ACT / (ret.rolling(VOL_N).std() * np.sqrt(ANN))).clip(upper=LEV_CAP)
    posw = pos * w
    # --- rebalanceo MENSUAL: la posicion decidida a fin de mes se mantiene el mes siguiente ---
    mensual = posw.resample("ME").last()
    posw_m = mensual.reindex(px.index, method="ffill").shift(1)
    turnover = posw_m.diff().abs()
    net = posw_m * ret - turnover * cost_rt
    port_raw = net.mean(axis=1)
    # --- objetivo de volatilidad de la CARTERA ---
    rvol = port_raw.rolling(VOL_N).std() * np.sqrt(ANN)
    scale = (tgt_vol_port / rvol).clip(upper=SCALE_CAP).shift(1)
    port = (port_raw * scale).dropna()
    corte = port.index[int(len(port) * SPLIT)]
    spy = ret["SPY"].reindex(port.index).dropna()
    return dict(net=net, posw_m=posw_m, port=port, corte=corte, spy=spy)


def main():
    d = construir_cartera()
    net, posw_m, port, corte, spy = d["net"], d["posw_m"], d["port"], d["corte"], d["spy"]

    log("########## CESTA TSMOM v2 (GENERAL) · mensual + objetivo vol cartera ##########")
    log(f"Activos: {', '.join(V1.ACTIVOS)} | L={L}d | vol cartera obj {TGT_VOL_PORT:.0%} | coste {COST_RT*100:.2f}%/cambio")
    log(f"Periodo: {port.index[0].date()} -> {port.index[-1].date()} | corte 70% {corte.date()}")

    log(f"\n{'tramo':<12} | {'CAGR':>7} | {'vol':>6} | {'Sharpe':>6} | {'caida':>7} | {'años+':>6} || {'SPY CAGR':>8} {'SPY caida':>9}")
    for etq, tr in [("TODO", port), ("DENTRO 70%", port[port.index < corte]), ("FUERA 30%", port[port.index >= corte])]:
        cagr, v, sh, dd, _, pa = V1.metricas_cartera(tr)
        s = spy.reindex(tr.index).dropna()
        sc, _, _, sdd, _, _ = V1.metricas_cartera(s)
        log(f"{etq:<12} | {cagr*100:6.2f}% | {v*100:5.1f}% | {sh:6.2f} | {dd:6.1f}% | {pa*100:5.0f}% || {sc*100:7.2f}% {sdd:8.1f}%")

    # --- 4 numeros TIS sobre las rachas largo/corto, FUERA DE MUESTRA ---
    todas = []
    for k in V1.ACTIVOS:
        todas += [pnl for pnl, oos in V1.trades_de(net[k].values, np.sign(posw_m[k].values), net.index, corte) if oos]
    r = np.array(todas)
    g = r[r > 0].sum(); p = -r[r < 0].sum()
    fb = g / p if p > 0 else float("inf")
    fb_nb = (lambda rr: (rr[rr > 0].sum() / -rr[rr < 0].sum()) if (rr < 0).any() else float("inf"))(np.delete(r, np.argmax(r))) if len(r) > 1 else 0
    _, _, _, dd_oos, _, _ = V1.metricas_cartera(port[port.index >= corte])
    chk = [fb >= 1.3, len(r) >= 30, abs(dd_oos) < 20, fb_nb > 1]
    log(f"\n=== 4 numeros TIS (rachas, FUERA DE MUESTRA) ===")
    log(f"  FB={fb:.2f} ({'PASA' if chk[0] else 'FALLA'}) | ops={len(r)} ({'PASA' if chk[1] else 'FALLA'}) | "
        f"caida cartera={dd_oos:.1f}% ({'PASA' if chk[2] else 'FALLA'}) | FB sin mejor={fb_nb:.2f} ({'PASA' if chk[3] else 'FALLA'})")
    log(f"  VEREDICTO FUERA DE MUESTRA: {sum(chk)}/4")

    (RES / "tsmom_cesta_v2.txt").write_text("\n".join(lineas), encoding="utf-8")
    log(f"\nGuardado: {RES/'tsmom_cesta_v2.txt'}")


if __name__ == "__main__":
    main()
