"""
Fase 02 · AED · Ley Kero (par EMA 9x20, horizonte 20 velas) · TODOS los activos D1.

Afirmacion de la Ley Kero (comunidad J. Navarrete / D. Quero):
  cuando la EMA rapida cruza a la lenta, el precio "debe" volver al nivel del cruce.

Esto NO es un retorno direccional, es un TOQUE DE NIVEL. Lo medimos en sus propios
terminos y lo juzgamos con el PLACEBO del metodo TIS: si el nivel del cruce no se toca
mas que un nivel AL AZAR por el que el precio tambien paso, es base rate, no ventaja.

Reglas del metodo (METODO.md, fase 02 sin pre-registro):
  - solo el 70% mas antiguo (el 30% se guarda para fase 04)
  - casos SIN SOLAPARSE (tras un cruce se saltan H velas)
  - placebo: 1000 sorteos sin reemplazo, semilla 42, <5% iguala o supera
  - repite: ventaja positiva en >= la mitad de los anios con >=5 casos
  - casos >= 30
"""
import os, glob
import numpy as np
import pandas as pd

BASE = os.path.join(os.path.dirname(__file__), "..", "datos_limpios")
EMA_F, EMA_S = 9, 20          # par Ley Kero intermedio
H = 20                        # horizonte declarado ANTES de medir (velas)
SEED = 42
N_SHUFFLE = 1000

def ema(x, n):
    return pd.Series(x).ewm(span=n, adjust=False).mean().to_numpy()

def fwd_touch(level, fhigh, flow):
    # toca si el nivel cae dentro del rango [min low, max high] de las prox H velas
    return (level >= flow) & (level <= fhigh)

def analizar(df):
    df = df.rename(columns={"datetime_servidor": "time"})
    df = df[["time", "open", "high", "low", "close"]].dropna().reset_index(drop=True)
    n = len(df)
    if n < 300:
        return None
    # corte 70/30 ANTES de medir; solo usamos el 70% mas antiguo
    corte = int(n * 0.70)
    fecha_corte = str(df["time"].iloc[corte])
    d = df.iloc[:corte].reset_index(drop=True)
    close = d["close"].to_numpy(float)
    high = d["high"].to_numpy(float)
    low = d["low"].to_numpy(float)
    m = len(d)
    if m < 200:
        return None

    ef, es = ema(close, EMA_F), ema(close, EMA_S)
    diff = ef - es
    sign = np.sign(diff)
    cross = np.where(sign[1:] != sign[:-1])[0] + 1   # indices de cruce

    # rango futuro de las proximas H velas (sin incluir la vela del evento)
    fhigh = np.full(m, np.nan); flow = np.full(m, np.nan)
    for j in range(m - 1):
        end = min(j + 1 + H, m)
        if end > j + 1:
            fhigh[j] = high[j + 1:end].max()
            flow[j] = low[j + 1:end].min()

    # casos sin solaparse: tras un cruce, saltar H velas
    casos = []
    last = -10**9
    for c in cross:
        if c - last < H:      # solapa con el caso anterior
            continue
        if c >= m - 1 or np.isnan(fhigh[c]):   # horizonte incompleto -> fuera
            continue
        casos.append(c)
        last = c
    casos = np.array(casos, int)
    ncasos = len(casos)
    if ncasos == 0:
        return None

    lvl = close[casos]
    toca_cross = fwd_touch(lvl, fhigh[casos], flow[casos]).mean()

    # linea base "cualquier vela": todas las velas con horizonte completo, nivel=su close
    val = np.where(~np.isnan(fhigh))[0]
    val = val[val < m - 1]
    base = fwd_touch(close[val], fhigh[val], flow[val]).mean()

    # placebo: 1000 sorteos de ncasos velas, semilla 42
    rng = np.random.default_rng(SEED)
    tocas = np.empty(N_SHUFFLE)
    for k in range(N_SHUFFLE):
        pick = rng.choice(val, size=ncasos, replace=False)
        tocas[k] = fwd_touch(close[pick], fhigh[pick], flow[pick]).mean()
    p_val = float((tocas >= toca_cross).mean())    # fraccion que iguala o supera

    # repite por anios: ventaja (toque cruce - base del mismo anio) en >= mitad de anios >=5 casos
    anio = pd.to_datetime(d["time"]).dt.year.to_numpy()
    anios_ok, anios_tot = 0, 0
    for y in np.unique(anio[casos]):
        cy = casos[anio[casos] == y]
        if len(cy) < 5:
            continue
        anios_tot += 1
        base_y = fwd_touch(close[val[anio[val] == y]], fhigh[val[anio[val] == y]],
                           flow[val[anio[val] == y]]).mean()
        tc_y = fwd_touch(close[cy], fhigh[cy], flow[cy]).mean()
        if tc_y > base_y:
            anios_ok += 1

    return dict(n=ncasos, corte=fecha_corte, toca_cross=toca_cross, base=base,
                edge=toca_cross - base, p=p_val, anios_ok=anios_ok, anios_tot=anios_tot)

def main():
    files = sorted(glob.glob(os.path.join(BASE, "*", "D1", "*.parquet")))
    rows = []
    for f in files:
        fuente = f.replace("\\", "/").split("/")[-3]
        sim = os.path.splitext(os.path.basename(f))[0]
        try:
            r = analizar(pd.read_parquet(f))
        except Exception:
            r = None
        if r is None:
            continue
        # 4 condiciones TIS (adaptadas a toque de nivel):
        c_casos = r["n"] >= 30
        c_ventaja = r["edge"] > 0
        c_placebo = r["p"] < 0.05
        c_anios = r["anios_tot"] > 0 and r["anios_ok"] >= r["anios_tot"] / 2
        cond = int(c_casos) + int(c_ventaja) + int(c_placebo) + int(c_anios)
        rows.append((f"{fuente}:{sim}", r["n"], r["toca_cross"], r["base"],
                     r["edge"], r["p"], f"{r['anios_ok']}/{r['anios_tot']}", f"{cond}/4"))
    res = pd.DataFrame(rows, columns=["activo", "casos", "toca_cruce", "base_azar",
                                      "edge", "p_placebo", "anios", "cond"])
    res = res.sort_values("edge", ascending=False).reset_index(drop=True)
    pd.set_option("display.width", 160, "display.max_rows", 300)
    print(f"Ley Kero EMA {EMA_F}x{EMA_S}, horizonte {H} velas · 70% in-sample · {len(res)} activos D1\n")
    print(res.to_string(index=False, float_format=lambda x: f"{x:.3f}"))
    aprueban = res[res["cond"] == "4/4"]
    print(f"\n4/4 (APRUEBA fase 02): {len(aprueban)} de {len(res)} activos")
    if len(aprueban):
        print(aprueban["activo"].tolist())
    print(f"\nMediana edge (toque cruce - toque azar): {res['edge'].median():.4f}")
    print(f"Mediana p placebo: {res['p_placebo'].median():.3f}")
    res.to_csv(os.path.join(os.path.dirname(__file__), "..", "resultados", "ley_kero_aed.csv"), index=False)

if __name__ == "__main__":
    main()
