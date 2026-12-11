# Fase 01/04 - TREND-FOLLOWING de CESTA (TSMOM largo/corto) diversificada: cripto + oro/plata + ETFs.
# Hipotesis (Moskowitz, Ooi, Pedersen 2012): seguir la tendencia de cada activo (largo si sube, CORTO si
# baja) en una cesta diversificada gana en las caidas largas, porque captura tendencias sostenidas.
# Regla por activo: posicion = signo del retorno de los ultimos L dias; se escala a riesgo (vol objetivo)
# para que ningun activo domine; la cesta = promedio de los activos disponibles. Costes por cambio de posicion.
import numpy as np
import pandas as pd
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "datos"
RES = Path(__file__).resolve().parent.parent / "resultados"

L = 100           # lookback de tendencia (dias)
TGT_VOL = 0.20    # vol anual objetivo por activo
VOL_N = 60        # ventana para medir vol
LEV_CAP = 3.0
COST_RT = 0.0015  # 15 pb por cambio de exposicion
SPLIT = 0.70
ANN = 252

ACTIVOS = {
    "GLD": ("y", "gld_1d_yahoo.csv"), "SLV": ("y", "slv_1d_yahoo.csv"),
    "SPY": ("y", "spy_1d_yahoo.csv"), "QQQ": ("y", "qqq_1d_yahoo.csv"),
    "IBB": ("y", "ibb_1d_yahoo.csv"), "MTUM": ("y", "mtum_1d_yahoo.csv"),
    "BTC": ("c", "BTCUSDT_1h.csv"), "ETH": ("c", "ETHUSDT_1h.csv"),
}

lineas = []
def log(s=""):
    print(s); lineas.append(s)


def cargar(tipo, archivo):
    if tipo == "y":
        s = pd.read_csv(DATA / archivo, parse_dates=["fecha"]).set_index("fecha")["close"].sort_index()
    else:
        d = pd.read_csv(DATA / archivo, parse_dates=["time"]).sort_values("time")
        s = d.set_index("time")["close"].resample("1D").last()
        s.index = s.index.tz_localize(None)
    return s.dropna()


def metricas_cartera(r):
    eq = (1 + r).cumprod()
    cagr = eq.iloc[-1] ** (ANN / len(r)) - 1
    vol = r.std() * np.sqrt(ANN)
    sharpe = (r.mean() * ANN) / vol if vol > 0 else 0
    dd = ((eq - eq.cummax()) / eq.cummax()).min() * 100
    anios = r.groupby(r.index.year).apply(lambda g: (1 + g).prod() - 1)
    pos = (anios > 0).mean()
    return cagr, vol, sharpe, dd, anios, pos


def trades_de(net_a, signo, fechas, corte_fecha):
    """Convierte las rachas de posicion constante (largo o corto) de un activo en 'operaciones'."""
    out, cur = [], None
    for i in range(len(signo)):
        s = signo[i]
        if np.isnan(net_a[i]) or s == 0:
            if cur: out.append(cur); cur = None
            continue
        if cur is None or s != cur["s"]:
            if cur: out.append(cur)
            cur = {"s": s, "r": 1.0, "ini": fechas[i]}
        cur["r"] *= (1 + net_a[i])
    if cur: out.append(cur)
    return [(t["r"] - 1, t["ini"] >= corte_fecha) for t in out]


def main():
    series = {k: cargar(t, f) for k, (t, f) in ACTIVOS.items()}
    px = pd.DataFrame(series).sort_index()
    ret = px.pct_change()
    mom = px / px.shift(L) - 1
    pos = np.sign(mom)                                   # +1 largo / -1 corto
    vol = ret.rolling(VOL_N).std() * np.sqrt(ANN)
    w = (TGT_VOL / vol).clip(upper=LEV_CAP)
    pos_w = (pos * w).shift(1)                            # posicion de ayer aplicada a hoy
    turnover = pos_w.diff().abs()
    net = pos_w * ret - turnover * COST_RT               # neto por activo
    port = net.mean(axis=1).dropna()                     # cesta = promedio de disponibles
    corte_fecha = port.index[int(len(port) * SPLIT)]

    log("########## TSMOM CESTA (largo/corto) · cripto + oro/plata + ETFs ##########")
    log(f"Activos: {', '.join(ACTIVOS)} | L={L}d | vol objetivo {TGT_VOL:.0%} | coste {COST_RT*100:.2f}%/cambio")
    log(f"Periodo cartera: {port.index[0].date()} -> {port.index[-1].date()} | corte 70% {corte_fecha.date()}")

    for etq, tramo in [("TODO", port), ("DENTRO 70%", port[port.index < corte_fecha]), ("FUERA 30%", port[port.index >= corte_fecha])]:
        cagr, v, sh, dd, anios, pos_a = metricas_cartera(tramo)
        log(f"\n[{etq}] CAGR {cagr*100:6.2f}% | vol {v*100:5.1f}% | Sharpe {sh:4.2f} | caida max {dd:6.1f}% | años+ {pos_a*100:.0f}%")

    # --- lo que importa: comportamiento en los BAJISTAS reales ---
    log("\n=== Rendimiento en episodios BAJISTAS (cesta vs comprar y mantener SPY) ===")
    spy = ret["SPY"]
    ventanas = {"2018 Q4": ("2018-10-01", "2018-12-31"),
                "Crash 2020": ("2020-02-19", "2020-03-23"),
                "Bajista 2022": ("2022-01-01", "2022-12-31")}
    for nom, (a, b) in ventanas.items():
        pc = port.loc[a:b]; ps = spy.loc[a:b].dropna()
        if len(pc) and len(ps):
            log(f"  {nom:14}: cesta {( (1+pc).prod()-1)*100:+6.1f}%  |  SPY {((1+ps).prod()-1)*100:+6.1f}%")

    # --- lectura 4 numeros TIS sobre las 'operaciones' (rachas) FUERA DE MUESTRA ---
    todas = []
    for k in ACTIVOS:
        na = net[k].values; sg = np.sign(pos_w[k].values); fe = net.index
        todas += [pnl for pnl, oos in trades_de(na, sg, fe, corte_fecha) if oos]
    r = np.array(todas)
    g = r[r > 0].sum(); p = -r[r < 0].sum()
    fb = g / p if p > 0 else float("inf")
    fb_nb = (lambda rr: (rr[rr > 0].sum() / -rr[rr < 0].sum()) if (rr < 0).any() else float("inf"))(np.delete(r, np.argmax(r))) if len(r) > 1 else 0
    _, _, _, dd_oos, _, _ = metricas_cartera(port[port.index >= corte_fecha])
    chk = [fb >= 1.3, len(r) >= 30, abs(dd_oos) < 20, fb_nb > 1]
    log(f"\n=== 4 numeros TIS (rachas largo/corto de la cesta, FUERA DE MUESTRA) ===")
    log(f"  FB={fb:.2f} ({'PASA' if chk[0] else 'FALLA'}) | ops={len(r)} ({'PASA' if chk[1] else 'FALLA'}) | "
        f"caida cartera={dd_oos:.1f}% ({'PASA' if chk[2] else 'FALLA'}) | FB sin mejor={fb_nb:.2f} ({'PASA' if chk[3] else 'FALLA'})")
    log(f"  VEREDICTO FUERA DE MUESTRA: {sum(chk)}/4")

    RES.mkdir(exist_ok=True)
    (RES / "tsmom_cesta.txt").write_text("\n".join(lineas), encoding="utf-8")
    log(f"\nGuardado: {RES / 'tsmom_cesta.txt'}")


if __name__ == "__main__":
    main()
