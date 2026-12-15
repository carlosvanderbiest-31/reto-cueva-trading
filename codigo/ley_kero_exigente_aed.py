"""
Fase 02 · AED · Ley Kero EXIGENTE · todos los activos D1 (tradicionales + cripto).

Version fiel a Navarrete: el precio PRIMERO se aleja del nivel del cruce (deja la zona
sin negociar) y LUEGO vuelve. Solo contamos el cruce como caso si hubo alejamiento real,
y medimos el regreso DESDE que se alejo, contra un placebo de niveles al azar que tambien
se alejaron lo mismo.

Diseno (declarado ANTES de medir):
  - par EMA 9x20; nivel = close del cruce
  - alejamiento: el cierre se separa >= 1*ATR(14 en el cruce) del nivel, dentro de W=10 velas
  - regreso: tras alejarse, el precio toca otra vez el nivel dentro de H=20 velas
  - placebo: 1000 sorteos semilla 42 de velas que tambien se alejaron 1*ATR; <5% iguala/supera
  - anios: ventaja positiva en >= mitad de los anios con >=5 casos
  - casos >= 30
  - solo el 70% mas antiguo (el 30% es el examen de la fase 04)
"""
import os, glob
import numpy as np
import pandas as pd

AQ = os.path.dirname(__file__)
BASE = os.path.join(AQ, "..", "datos_limpios")
EMA_F, EMA_S = 9, 20
W = 10            # ventana para alejarse
H = 20            # ventana para volver (desde el alejamiento)
KA = 1.0          # alejamiento en multiplos de ATR
SEED = 42
N_SHUFFLE = 1000

def ema(x, n): return pd.Series(x).ewm(span=n, adjust=False).mean().to_numpy()

def atr(high, low, close, n=14):
    pc = np.roll(close, 1); pc[0] = close[0]
    tr = np.maximum(high - low, np.maximum(np.abs(high - pc), np.abs(low - pc)))
    return pd.Series(tr).ewm(alpha=1/n, adjust=False).mean().to_numpy()

def analizar(df):
    df = df.rename(columns={"datetime_servidor": "time", "fecha": "time"})
    df = df[["time", "open", "high", "low", "close"]].dropna().reset_index(drop=True)
    n = len(df)
    if n < 400: return None
    corte = int(n * 0.70)
    d = df.iloc[:corte].reset_index(drop=True)
    close = d["close"].to_numpy(float); high = d["high"].to_numpy(float); low = d["low"].to_numpy(float)
    m = len(d)
    if m < 300: return None
    a = atr(high, low, close, 14)

    # Para cada vela i: indice de alejamiento dep[i] (primer j en (i, i+W] con |close-L|>=KA*ATR[i]),
    # y hit[i] = tras alejarse, toca L dentro de H velas. Valido = hubo alejamiento con horizonte.
    dep = np.full(m, -1)
    hit = np.full(m, -1)   # -1 = no valido, 0/1 = resultado
    for i in range(m):
        L = close[i]; thr = KA * a[i]
        if not np.isfinite(thr) or thr <= 0: continue
        jmax = min(i + W, m - 1)
        dd = -1
        for j in range(i + 1, jmax + 1):
            if abs(close[j] - L) >= thr:
                dd = j; break
        if dd == -1: continue
        end = min(dd + H, m - 1)
        if end <= dd: continue
        dep[i] = dd
        seg_hi = high[dd + 1:end + 1]; seg_lo = low[dd + 1:end + 1]
        if seg_hi.size == 0: dep[i] = -1; continue
        hit[i] = int((seg_lo.min() <= L) and (L <= seg_hi.max()))

    valido = np.where(hit >= 0)[0]
    if valido.size < 10: return None

    ef, es = ema(close, EMA_F), ema(close, EMA_S)
    sign = np.sign(ef - es)
    cross = np.where(sign[1:] != sign[:-1])[0] + 1

    # casos: cruces que se alejaron, sin solaparse (saltar W+H tras un caso)
    casos = []; last = -10**9
    for c in cross:
        if c - last < (W + H): continue
        if c < m and hit[c] >= 0:
            casos.append(c); last = c
    casos = np.array(casos, int)
    nca = len(casos)
    if nca == 0: return None

    hr_cross = hit[casos].mean()
    base = hit[valido].mean()

    rng = np.random.default_rng(SEED)
    pl = np.empty(N_SHUFFLE)
    for k in range(N_SHUFFLE):
        pl[k] = hit[rng.choice(valido, size=nca, replace=False)].mean()
    p = float((pl >= hr_cross).mean())

    anio = pd.to_datetime(d["time"]).dt.year.to_numpy()
    yok = yt = 0
    for y in np.unique(anio[casos]):
        cy = casos[anio[casos] == y]
        if len(cy) < 5: continue
        yt += 1
        vy = valido[anio[valido] == y]
        if vy.size and hit[cy].mean() > hit[vy].mean(): yok += 1

    return dict(n=nca, hr=hr_cross, base=base, edge=hr_cross - base, p=p, yok=yok, yt=yt)

def fila(nombre, r):
    cond = int(r["n"] >= 30) + int(r["edge"] > 0) + int(r["p"] < 0.05) + int(r["yt"] > 0 and r["yok"] >= r["yt"]/2)
    return (nombre, r["n"], r["hr"], r["base"], r["edge"], r["p"], f"{r['yok']}/{r['yt']}", f"{cond}/4")

def main():
    rows = []
    for f in sorted(glob.glob(os.path.join(BASE, "*", "D1", "*.parquet"))):
        fuente = f.replace("\\", "/").split("/")[-3]
        sim = os.path.splitext(os.path.basename(f))[0]
        try: r = analizar(pd.read_parquet(f))
        except Exception: r = None
        if r: rows.append(fila(f"{fuente}:{sim}", r))
    cripto = {"BTCUSDT": "btcusdt_1d_binance", "ETHUSDT": "ethusdt_1d_yahoo",
              "SOLUSDT": "solusdt_1d_yahoo", "XRPUSDT": "xrpusdt_1d_yahoo", "BCHUSDT": "bchusdt_1d_yahoo"}
    for sim, fn in cripto.items():
        try: r = analizar(pd.read_csv(os.path.join(AQ, "..", "datos", fn + ".csv")))
        except Exception: r = None
        if r: rows.append(fila(f"cripto:{sim}", r))

    res = pd.DataFrame(rows, columns=["activo", "casos", "hr_cruce", "base_azar", "edge", "p_placebo", "anios", "cond"])
    res = res.sort_values("edge", ascending=False).reset_index(drop=True)
    pd.set_option("display.width", 160, "display.max_rows", 300)
    print(f"Ley Kero EXIGENTE · aleja {KA}xATR en {W} velas, vuelve en {H} · 70% in-sample · {len(res)} activos\n")
    print(res.to_string(index=False, float_format=lambda x: f"{x:.3f}"))
    ok = res[res["cond"] == "4/4"]
    print(f"\n4/4 (APRUEBA): {len(ok)} de {len(res)}" + (f" -> {ok['activo'].tolist()}" if len(ok) else ""))
    print(f"Mediana edge: {res['edge'].median():.4f} · mediana p placebo: {res['p_placebo'].median():.3f}")
    res.to_csv(os.path.join(AQ, "..", "resultados", "ley_kero_exigente.csv"), index=False)

if __name__ == "__main__":
    main()
