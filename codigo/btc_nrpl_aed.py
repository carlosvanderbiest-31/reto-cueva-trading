# AED fase 02 - BTC, senal CONTRARIA con NRPL (Net Realized Profit/Loss).
# Hipotesis: comprar cuando el NRPL esta en un extremo BAJO (capitulacion: se realiza mucha perdida)
# rinde mas que comprar en dias al azar; y el extremo ALTO (euforia) precede a retornos pobres.
# El filo se busca por EXTREMOS (z-score movil), no por el signo a secas.
# Precio diario = cierre resampleado de BTCUSDT_1h.csv. NRPL diario de BGeometrics.
# Metodo TIS: in-sample 70%, retornos forward netos de coste, placebo 1000, estabilidad por anio.
import numpy as np
import pandas as pd
from pathlib import Path

BASE = Path(__file__).resolve().parent.parent
NRPL = BASE / "datos" / "btc_nrpl_bgeometrics.csv"
PRECIO = BASE / "datos" / "BTCUSDT_1h.csv"
OUT = BASE / "resultados" / "btc_nrpl_aed.txt"

WIN_Z = 180          # ventana del z-score movil (dias)
Z_LO, Z_HI = -1.0, 1.5   # extremos: compra si z<=Z_LO ; euforia/venta si z>=Z_HI
HORIZONTES = [10, 20, 30]
H_JUICIO = 20
COSTE_RT = 2 * 0.001     # 0.1%/lado spot
SEMILLA, N_PLACEBO = 42, 1000

lineas = []
def log(s=""):
    print(s); lineas.append(s)

# --- datos ---
nrpl = pd.read_csv(NRPL, parse_dates=["fecha"])[["fecha", "nrpl_usd"]]
px = pd.read_csv(PRECIO, parse_dates=["time"]).sort_values("time")
diario = px.set_index("time")["close"].resample("1D").last().rename("close")
diario.index = diario.index.tz_localize(None)
dfp = diario.reset_index().rename(columns={"time": "fecha"})
df = nrpl.merge(dfp, on="fecha", how="inner").sort_values("fecha").reset_index(drop=True)
n = len(df); corte = int(n * 0.70)
log(f"Dias con NRPL + precio: {n} | {df['fecha'].iloc[0].date()} -> {df['fecha'].iloc[-1].date()} | corte 70% en {df['fecha'].iloc[corte].date()}")

# --- z-score movil del NRPL (sin mirar el futuro: usa su propia historia pasada) ---
m = df["nrpl_usd"].rolling(WIN_Z).mean()
s = df["nrpl_usd"].rolling(WIN_Z).std()
df["z"] = (df["nrpl_usd"] - m) / s
c = df["close"].values

def ret_fwd(h):
    r = np.full(n, np.nan); r[:-h] = c[h:] / c[:-h] - 1.0; return r

def evaluar_senal(mask_full, nombre, lado):
    # lado "compra": esperamos ventaja > base y > 0 ; "venta": esperamos ventaja < base
    log(f"\n=== Senal: {nombre}  (lado {lado}) ===")
    ins = np.zeros(n, bool); ins[:corte] = True
    log(f"{'H':>4} | {'n':>5} | {'media_senal':>12} | {'media_base':>11} | {'dif':>9}")
    for h in HORIZONTES:
        r = ret_fwd(h); valido = ins & ~np.isnan(r)
        m_s = (r[valido & mask_full] - COSTE_RT)
        m_b = (r[valido] - COSTE_RT)
        if len(m_s) == 0:
            log(f"{h:>4} |     0 |           - |           - |        -"); continue
        log(f"{h:>4} | {len(m_s):>5} | {m_s.mean():>12.5f} | {m_b.mean():>11.5f} | {m_s.mean()-m_b.mean():>9.5f}")
    # juicio en H_JUICIO
    h = H_JUICIO; r = ret_fwd(h); valido = ins & ~np.isnan(r)
    sig = r[valido & mask_full] - COSTE_RT
    base = r[valido] - COSTE_RT
    ncasos = len(sig)
    if ncasos == 0:
        log("Sin casos en muestra."); return 0
    ventaja = sig.mean() - base.mean()
    ok_ventaja = ventaja > 0 if lado == "compra" else ventaja < 0
    # placebo
    rng = np.random.default_rng(SEMILLA); pool = base; sup = 0
    for _ in range(N_PLACEBO):
        mp = rng.choice(pool, size=ncasos, replace=False).mean()
        if (mp >= sig.mean()) if lado == "compra" else (mp <= sig.mean()):
            sup += 1
    pct = sup / N_PLACEBO
    # por anio
    sub = df.iloc[:corte].copy(); sub["r"] = ret_fwd(h)[:corte]; sub["sig"] = mask_full[:corte]
    sub["anio"] = sub["fecha"].dt.year
    ra = {}
    for a, gg in sub[sub["sig"] & ~sub["r"].isna()].groupby("anio"):
        if len(gg) >= 5:
            ra[a] = gg["r"].mean() - COSTE_RT
    if lado == "compra":
        apos = sum(1 for v in ra.values() if v > 0)
    else:
        apos = sum(1 for v in ra.values() if v < 0)
    ok_anios = bool(ra) and apos >= len(ra) / 2
    checks = [ncasos >= 30, ok_ventaja, pct < 0.05, ok_anios]
    log(f"JUICIO H={h}d:")
    log(f"  1) casos={ncasos} -> {'PASA' if checks[0] else 'FALLA'} (>=30)")
    log(f"  2) senal {sig.mean()*100:+.3f}% vs base {base.mean()*100:+.3f}% = {ventaja*100:+.3f}% -> {'PASA' if checks[1] else 'FALLA'}")
    log(f"  3) placebo {pct*100:.1f}% -> {'PASA' if checks[2] else 'FALLA'} (<5%)")
    log(f"  4) anios a favor {apos}/{len(ra)} -> {'PASA' if checks[3] else 'FALLA'}  {({a: round(v*100,2) for a,v in ra.items()})}")
    log(f"  VEREDICTO: {sum(checks)}/4")
    return sum(checks)

# --- senales ---
z = df["z"].values
compra_lit = (df["nrpl_usd"].values < 0) & ~np.isnan(z)   # literal: NRPL negativo
compra_ext = z <= Z_LO                                     # extremo bajo (capitulacion)
venta_ext = z >= Z_HI                                       # extremo alto (euforia)

log("\n########## AED NRPL contrario · BTC diario ##########")
evaluar_senal(compra_lit, f"COMPRA literal (NRPL<0)  n_total={int(np.nansum(compra_lit))}", "compra")
evaluar_senal(compra_ext, f"COMPRA extremo (z<={Z_LO})  n_total={int(np.nansum(compra_ext))}", "compra")
evaluar_senal(venta_ext, f"VENTA extremo (z>={Z_HI})  n_total={int(np.nansum(venta_ext))}", "venta")

OUT.write_text("\n".join(lineas), encoding="utf-8")
log(f"\nGuardado: {OUT}")
