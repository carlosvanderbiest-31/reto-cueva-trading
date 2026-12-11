# Fase 04 - Aprovechar caidas (LADO CORTO). Compara 3 ideas con el mismo motor TIS.
#   A - Ruptura a la baja (breakdown): corto al romper el minimo de N velas.
#   B - Vender el rebote: corto en sobrecompra corta (RSI2 alto) con precio < MA larga (regimen bajista).
#   C - Continuacion tras volumen extremo: corto tras vela roja con volumen muy por encima de lo normal.
# Motor comun: 1% riesgo fijo, stop/objetivo por ATR, costes 0.1%/lado, 70% dentro / 30% fuera, caida vela a vela.
# Mismas reglas de salida para las 3 (stop ATR + objetivo RR + maximo de velas) para que la comparacion sea justa.
import numpy as np
import pandas as pd
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "datos"
RES = Path(__file__).resolve().parent.parent / "resultados"
RES.mkdir(exist_ok=True)

# --- motor comun ---
ATR_N, MULT_STOP, RR, MAX_VELAS = 14, 2.0, 2.0, 30
RIESGO, COSTE_LADO, CUENTA0 = 0.01, 0.001, 10000.0

# --- parametros por idea ---
VENTANA_A = 30            # A: minimo de N velas
RSI_N, SC_B, MA_N = 2, 95, 200   # B: RSI2 > 95 (sobrecompra) y close < MA200
VOL_N, VOL_K = 20, 3.0    # C: volumen > K * media(VOL_N) y vela roja


def rsi_cutler(c, n):
    d = pd.Series(c).diff()
    g = d.clip(lower=0).rolling(n).mean()
    p = (-d.clip(upper=0)).rolling(n).mean()
    rs = g / p.replace(0, np.nan)
    return (100 - 100 / (1 + rs)).fillna(50).values


def construir_senales(df):
    o, h, l, c, v = (df[x].values for x in ("open", "high", "low", "close", "volume"))
    min_prev = pd.Series(l).rolling(VENTANA_A).min().shift(1).values
    rsi = rsi_cutler(c, RSI_N)
    ma = pd.Series(c).rolling(MA_N).mean().values
    vol_med = pd.Series(v).rolling(VOL_N).mean().shift(1).values
    # --- CONDICION BAJISTA MACRO: precio por debajo de la SMA200 DIARIA ---
    # Se reconstruye la SMA200 de cierres diarios desde los mismos datos intradia y se usa
    # el valor del dia ANTERIOR ya cerrado (shift 1) para no mirar el futuro.
    s = df.set_index("time")["close"]
    sma200d_prev = s.resample("1D").last().rolling(200).mean().shift(1)
    dia = df["time"].dt.floor("D")
    sma_macro = dia.map(sma200d_prev).values
    bajista = c < sma_macro            # NaN (sin 200 dias de historico) -> False
    sen_A = (c < min_prev) & bajista
    sen_B = (rsi > SC_B) & (c < ma) & bajista
    sen_C = (v > VOL_K * vol_med) & (c < o) & bajista
    return {"A ruptura-baja": sen_A, "B vender-rebote": sen_B, "C vol-extremo": sen_C}


def simular_corto(df, senal, ini, fin):
    o, h, l, c = (df[x].values for x in ("open", "high", "low", "close"))
    prev_c = pd.Series(c).shift(1)
    tr = np.maximum(h - l, np.maximum((pd.Series(h) - prev_c).abs(), (pd.Series(l) - prev_c).abs()))
    atr = tr.rolling(ATR_N).mean().values
    cuenta = CUENTA0
    equity, cierres, ops = [], [CUENTA0], []
    t = ini
    while t < fin - 1:
        if not senal[t] or np.isnan(atr[t]) or atr[t] <= 0:
            equity.append((df["time"].iloc[t], cuenta)); t += 1; continue
        entrada = o[t + 1]                      # vendemos en la apertura siguiente
        riesgo_precio = MULT_STOP * atr[t]
        stop = entrada + riesgo_precio          # stop por ENCIMA (corto)
        objetivo = entrada - RR * riesgo_precio  # objetivo por DEBAJO
        if objetivo <= 0 or riesgo_precio <= 0:
            equity.append((df["time"].iloc[t], cuenta)); t += 1; continue
        unidades = (RIESGO * cuenta) / riesgo_precio
        coste_ent = COSTE_LADO * unidades * entrada
        k, salida = t + 1, None
        while k < fin:
            mtm = cuenta + unidades * (entrada - c[k]) - coste_ent   # corto: gano si baja
            equity.append((df["time"].iloc[k], mtm))
            if h[k] >= stop:
                salida = stop; break            # stop primero si coincide
            if l[k] <= objetivo:
                salida = objetivo; break
            if (k - (t + 1)) >= MAX_VELAS:
                salida = c[k]; break
            k += 1
        if salida is None:
            salida = c[fin - 1]; k = fin - 1
        coste_sal = COSTE_LADO * unidades * salida
        pnl = unidades * (entrada - salida) - coste_ent - coste_sal
        cuenta += pnl
        cierres.append(cuenta)
        ops.append({"fecha": df["time"].iloc[t + 1], "entrada": entrada, "salida": salida,
                    "r": pnl / (RIESGO * CUENTA0), "pnl": pnl})
        t = k + 1
    eq = pd.DataFrame(equity, columns=["fecha", "cuenta"])
    return cuenta, pd.DataFrame(ops), eq, np.array(cierres)


def metricas(ops, eq):
    if len(ops) == 0:
        return 0.0, 0.0, 0, 0.0
    r = ops["pnl"].values
    g = r[r > 0].sum(); p = -r[r < 0].sum()
    fb = g / p if p > 0 else float("inf")
    if len(r) > 1:
        rr = np.delete(r, np.argmax(r))
        g2 = rr[rr > 0].sum(); p2 = -rr[rr < 0].sum()
        fb_sin = g2 / p2 if p2 > 0 else float("inf")
    else:
        fb_sin = 0.0
    cv = eq["cuenta"].values
    dd = ((cv - np.maximum.accumulate(cv)) / np.maximum.accumulate(cv)).min() * 100 if len(cv) else 0.0
    return fb, fb_sin, len(r), dd


def evaluar(ruta, etiqueta):
    df = pd.read_csv(ruta, parse_dates=["time"]).sort_values("time").reset_index(drop=True)
    n = len(df); corte = int(n * 0.70)
    senales = construir_senales(df)
    print(f"\n########## {etiqueta}  ({df['time'].iloc[0].date()} -> {df['time'].iloc[-1].date()}, {n} velas, corte 70% {df['time'].iloc[corte].date()}) ##########")
    filas = []
    for nombre, sen in senales.items():
        cuenta, ops, eq, _ = simular_corto(df, sen, corte, n)   # FUERA DE MUESTRA
        fb, fb_sin, nops, dd = metricas(ops, eq)
        chk = [fb >= 1.3, nops >= 30, abs(dd) < 20, fb_sin > 1]
        veredicto = sum(chk)
        filas.append((nombre, nops, fb, fb_sin, dd, cuenta, veredicto))
        print(f"  [{nombre:16}] FM: ops={nops:4} | FB={fb:5.2f} | FB_sin_mejor={fb_sin:5.2f} | caida={dd:6.1f}% | cuenta={cuenta:8.0f} | {veredicto}/4")
    return filas


if __name__ == "__main__":
    todo = []
    for tf in ("1h", "4h"):
        ruta = DATA / f"BTCUSDT_{tf}.csv"
        if ruta.exists():
            todo += [(f"BTC {tf} | " + f[0],) + f[1:] for f in evaluar(ruta, f"BTCUSDT {tf}")]
    resumen = pd.DataFrame(todo, columns=["caso", "ops", "FB", "FB_sin_mejor", "caida_%", "cuenta_final", "veredicto_4"])
    resumen.to_csv(RES / "bajista_abc_resumen.csv", index=False)
    print("\n===== RESUMEN FUERA DE MUESTRA (4 numeros TIS) · con filtro bajista SMA200 diaria =====")
    print(resumen.to_string(index=False))
    print(f"\nGuardado: {RES / 'bajista_abc_resumen.csv'}")
