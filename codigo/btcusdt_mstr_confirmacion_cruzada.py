"""
Fase 04 - Backtest - BTC+MSTR confirmacion cruzada EWMAC(32,128)
Metodo TIS - regla exacta del pseudocodigo Fase 03
Capital inicial: $5,000 | Riesgo/op: 1% | Costes: 0.10% por lado
Split: 70% DM / 30% FM
"""

import pandas as pd
import numpy as np
import os
import sys

# Para evitar problemas de codificacion en Windows
if sys.platform == "win32":
    import io
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", errors="replace")

# --- 0. RUTAS ---
DIR_BASE  = r"C:\Users\carlo\Downloads\Mi trading\mi-cueva-tis"
CSV_BTC   = os.path.join(DIR_BASE, "datos", "btcusdt_1d_binance.csv")
CSV_MSTR  = os.path.join(DIR_BASE, "datos", "mstr_btc_daily.csv")
OUT_OPS   = os.path.join(DIR_BASE, "resultados",
                         "btcusdt_mstr_confirmacion_cruzada_operaciones.csv")
OUT_CURVA = os.path.join(DIR_BASE, "resultados",
                         "btcusdt_mstr_confirmacion_cruzada_curva.csv")

# --- 1. CARGAR Y ALINEAR DATOS ---
btc_raw = pd.read_csv(CSV_BTC, parse_dates=["fecha"])
btc_raw = btc_raw.rename(columns={"fecha": "date"})
btc_raw["date"] = pd.to_datetime(btc_raw["date"]).dt.normalize()
btc_raw = btc_raw.sort_values("date").reset_index(drop=True)

mstr_raw = pd.read_csv(CSV_MSTR, parse_dates=["date"])
mstr_raw["date"] = pd.to_datetime(mstr_raw["date"]).dt.normalize()
mstr_raw = mstr_raw.sort_values("date").reset_index(drop=True)

# Solo dias comunes a ambos CSV
df = pd.merge(
    btc_raw[["date", "open", "high", "low", "close"]],
    mstr_raw[["date", "mstr"]],
    on="date",
    how="inner"
).reset_index(drop=True)

print(f"Filas alineadas: {len(df)}")
print(f"Rango: {df['date'].iloc[0].date()} a {df['date'].iloc[-1].date()}")

# --- 2. INDICADORES ---
# EWMAC BTC
df["ewm32_btc"]  = df["close"].ewm(span=32,  adjust=False).mean()
df["ewm128_btc"] = df["close"].ewm(span=128, adjust=False).mean()
df["ewmac_btc"]  = df["ewm32_btc"] - df["ewm128_btc"]

# EWMAC MSTR
df["ewm32_mstr"]  = df["mstr"].ewm(span=32,  adjust=False).mean()
df["ewm128_mstr"] = df["mstr"].ewm(span=128, adjust=False).mean()
df["ewmac_mstr"]  = df["ewm32_mstr"] - df["ewm128_mstr"]

# ATR de Wilder (14 velas)
prev_close = df["close"].shift(1)
tr = pd.concat([
    df["high"] - df["low"],
    (df["high"] - prev_close).abs(),
    (df["low"]  - prev_close).abs()
], axis=1).max(axis=1)
# ATR Wilder = EWM com=13  (equivalente a RMA(14) = EWM alpha=1/14)
df["atr14"] = tr.ewm(com=13, adjust=False).mean()

# Senales diarias
df["acuerdo_largo"] = (df["ewmac_btc"] > 0) & (df["ewmac_mstr"] > 0)
df["acuerdo_corto"] = (df["ewmac_btc"] < 0) & (df["ewmac_mstr"] < 0)

# --- 3. SPLIT 70 / 30 ---
n_total = len(df)
n_dm    = int(n_total * 0.70)
df["tramo"] = "DM"
df.loc[df.index >= n_dm, "tramo"] = "FM"

fecha_fin_dm = df["date"].iloc[n_dm - 1].date()
fecha_ini_fm = df["date"].iloc[n_dm].date()
print(f"DM: {df['date'].iloc[0].date()} a {fecha_fin_dm} ({n_dm} filas)")
print(f"FM: {fecha_ini_fm} a {df['date'].iloc[-1].date()} ({n_total - n_dm} filas)")

# --- 4. BACKTEST VELA A VELA ---
CAPITAL_INICIAL = 5_000.0
RIESGO_PCT      = 0.01     # 1%
COSTE_PCT       = 0.001    # 0.10% por lado

capital    = CAPITAL_INICIAL
posicion   = 0        # 0=fuera, 1=largo, -1=corto
precio_ent = 0.0
stop_nivel = 0.0
size_btc   = 0.0
riesgo_mon = 0.0
coste_ent  = 0.0
fecha_ent  = None
tramo_ent  = None

operaciones = []
curva       = []

for idx in range(len(df)):
    row    = df.iloc[idx]
    fecha  = row["date"]
    hi     = row["high"]
    lo     = row["low"]
    cl     = row["close"]
    atr    = row["atr14"]
    acl    = bool(row["acuerdo_largo"])
    acc    = bool(row["acuerdo_corto"])
    tramo  = row["tramo"]

    salio_hoy = False

    # --- PASO 3: comprobar salidas ---
    if posicion == 1:  # LARGO
        if lo <= stop_nivel:
            # salida por stop
            precio_sal = stop_nivel
            coste_sal  = precio_sal * size_btc * COSTE_PCT
            pnl        = (precio_sal - precio_ent) * size_btc - coste_ent - coste_sal
            r_op       = pnl / riesgo_mon if riesgo_mon > 0 else 0.0
            capital   += pnl
            operaciones.append({
                "fecha_entrada": fecha_ent, "fecha_salida": fecha,
                "direccion": "LARGO",
                "precio_entrada": precio_ent, "precio_salida": precio_sal,
                "stop_nivel": stop_nivel,
                "size_btc": size_btc, "riesgo_mon": riesgo_mon,
                "pnl": pnl, "r": r_op, "tramo": tramo_ent
            })
            posicion = 0; salio_hoy = True

        elif not acl:  # senal se apaga
            precio_sal = cl
            coste_sal  = precio_sal * size_btc * COSTE_PCT
            pnl        = (precio_sal - precio_ent) * size_btc - coste_ent - coste_sal
            r_op       = pnl / riesgo_mon if riesgo_mon > 0 else 0.0
            capital   += pnl
            operaciones.append({
                "fecha_entrada": fecha_ent, "fecha_salida": fecha,
                "direccion": "LARGO",
                "precio_entrada": precio_ent, "precio_salida": precio_sal,
                "stop_nivel": stop_nivel,
                "size_btc": size_btc, "riesgo_mon": riesgo_mon,
                "pnl": pnl, "r": r_op, "tramo": tramo_ent
            })
            posicion = 0; salio_hoy = True

    elif posicion == -1:  # CORTO
        if hi >= stop_nivel:
            precio_sal = stop_nivel
            coste_sal  = precio_sal * size_btc * COSTE_PCT
            pnl        = (precio_ent - precio_sal) * size_btc - coste_ent - coste_sal
            r_op       = pnl / riesgo_mon if riesgo_mon > 0 else 0.0
            capital   += pnl
            operaciones.append({
                "fecha_entrada": fecha_ent, "fecha_salida": fecha,
                "direccion": "CORTO",
                "precio_entrada": precio_ent, "precio_salida": precio_sal,
                "stop_nivel": stop_nivel,
                "size_btc": size_btc, "riesgo_mon": riesgo_mon,
                "pnl": pnl, "r": r_op, "tramo": tramo_ent
            })
            posicion = 0; salio_hoy = True

        elif not acc:
            precio_sal = cl
            coste_sal  = precio_sal * size_btc * COSTE_PCT
            pnl        = (precio_ent - precio_sal) * size_btc - coste_ent - coste_sal
            r_op       = pnl / riesgo_mon if riesgo_mon > 0 else 0.0
            capital   += pnl
            operaciones.append({
                "fecha_entrada": fecha_ent, "fecha_salida": fecha,
                "direccion": "CORTO",
                "precio_entrada": precio_ent, "precio_salida": precio_sal,
                "stop_nivel": stop_nivel,
                "size_btc": size_btc, "riesgo_mon": riesgo_mon,
                "pnl": pnl, "r": r_op, "tramo": tramo_ent
            })
            posicion = 0; salio_hoy = True

    # --- PASO 4: entrar (solo si salio_hoy=False, estamos fuera y ATR valido) ---
    if posicion == 0 and not salio_hoy and not np.isnan(atr) and atr > 0:
        if acl:
            stop_nivel = cl - 3.0 * atr
            dist       = cl - stop_nivel   # = 3*ATR, siempre > 0
            riesgo_mon = capital * RIESGO_PCT
            size_btc   = riesgo_mon / dist
            precio_ent = cl
            coste_ent  = precio_ent * size_btc * COSTE_PCT
            capital   -= coste_ent         # pago coste de entrada
            posicion   = 1
            fecha_ent  = fecha
            tramo_ent  = tramo

        elif acc:
            stop_nivel = cl + 3.0 * atr
            dist       = stop_nivel - cl   # = 3*ATR, siempre > 0
            riesgo_mon = capital * RIESGO_PCT
            size_btc   = riesgo_mon / dist
            precio_ent = cl
            coste_ent  = precio_ent * size_btc * COSTE_PCT
            capital   -= coste_ent
            posicion   = -1
            fecha_ent  = fecha
            tramo_ent  = tramo

    # --- CURVA de capital vela a vela ---
    if posicion == 1:
        capital_vela = capital + (cl - precio_ent) * size_btc
    elif posicion == -1:
        capital_vela = capital + (precio_ent - cl) * size_btc
    else:
        capital_vela = capital

    curva.append({"fecha": fecha, "tramo": tramo, "cuenta": capital_vela})

# --- 5. CERRAR POSICION ABIERTA AL FINAL (si queda) ---
if posicion != 0:
    cl_final  = df["close"].iloc[-1]
    fecha_fin = df["date"].iloc[-1]
    tr_fin    = df["tramo"].iloc[-1]
    if posicion == 1:
        precio_sal = cl_final
        coste_sal  = precio_sal * size_btc * COSTE_PCT
        pnl        = (precio_sal - precio_ent) * size_btc - coste_ent - coste_sal
    else:
        precio_sal = cl_final
        coste_sal  = precio_sal * size_btc * COSTE_PCT
        pnl        = (precio_ent - precio_sal) * size_btc - coste_ent - coste_sal
    r_op = pnl / riesgo_mon if riesgo_mon > 0 else 0.0
    capital += pnl
    operaciones.append({
        "fecha_entrada": fecha_ent, "fecha_salida": fecha_fin,
        "direccion": "LARGO" if posicion == 1 else "CORTO",
        "precio_entrada": precio_ent, "precio_salida": precio_sal,
        "stop_nivel": stop_nivel,
        "size_btc": size_btc, "riesgo_mon": riesgo_mon,
        "pnl": pnl, "r": r_op, "tramo": tramo_ent
    })

# --- 6. DATAFRAMES ---
ops_df  = pd.DataFrame(operaciones)
curv_df = pd.DataFrame(curva)

print(f"\nOperaciones totales: {len(ops_df)}")
if len(ops_df) > 0:
    print(ops_df[["fecha_entrada", "fecha_salida", "direccion", "r", "tramo"]].to_string(index=False))

# --- 7. METRICAS ---
def metricas(ops, label, curv_df_all):
    if len(ops) == 0:
        print(f"\n[{label}] Sin operaciones")
        return {}

    ganadores = ops.loc[ops["r"] > 0, "r"]
    perdedores = ops.loc[ops["r"] < 0, "r"].abs()

    bruta_gan = float(ganadores.sum()) if len(ganadores) > 0 else 0.0
    bruta_per = float(perdedores.sum()) if len(perdedores) > 0 else 0.0
    pf = bruta_gan / bruta_per if bruta_per > 0 else float("inf")

    # PF sin la mejor operacion (excluir solo una ocurrencia)
    mejor_r   = ops["r"].max()
    idx_mejor = ops.loc[ops["r"] == mejor_r].index[0]
    ops_sin   = ops.drop(idx_mejor)
    gan2 = float(ops_sin.loc[ops_sin["r"] > 0, "r"].sum()) if len(ops_sin) > 0 else 0.0
    per2 = float(ops_sin.loc[ops_sin["r"] < 0, "r"].abs().sum()) if len(ops_sin) > 0 else 0.0
    pf_sin = gan2 / per2 if per2 > 0 else float("inf")

    # Ops por ano
    dias = (ops["fecha_salida"].max() - ops["fecha_entrada"].min()).days
    ops_year = len(ops) / (dias / 365.25) if dias > 0 else 0.0

    # Caida maxima vela a vela (curva del tramo)
    sub_curva = curv_df_all.loc[curv_df_all["tramo"] == label, "cuenta"].reset_index(drop=True)
    rolling_max = sub_curva.cummax()
    dd = (sub_curva - rolling_max) / rolling_max
    max_dd = float(dd.min())

    largo_ops = int((ops["direccion"] == "LARGO").sum())
    corto_ops = int((ops["direccion"] == "CORTO").sum())

    print(f"\n=== {label} ===")
    print(f"  Operaciones totales   : {len(ops)}")
    print(f"    Largo               : {largo_ops}")
    print(f"    Corto               : {corto_ops}")
    print(f"  Factor de beneficio   : {pf:.4f}")
    print(f"  PF sin la mejor       : {pf_sin:.4f}")
    print(f"  Caida maxima          : {max_dd*100:.2f}%")
    print(f"  Ops / ano             : {ops_year:.1f}")
    print(f"  R total               : {ops['r'].sum():.2f}")
    print(f"  R promedio / op       : {ops['r'].mean():.2f}")
    print(f"  Mejor R               : {mejor_r:.2f}")

    return {
        "ops": len(ops), "largo": largo_ops, "corto": corto_ops,
        "pf": pf, "pf_sin": pf_sin, "max_dd": max_dd,
        "ops_year": ops_year, "mejor_r": mejor_r
    }

dm_ops = ops_df[ops_df["tramo"] == "DM"].copy() if len(ops_df) > 0 else pd.DataFrame()
fm_ops = ops_df[ops_df["tramo"] == "FM"].copy() if len(ops_df) > 0 else pd.DataFrame()

res_dm = metricas(dm_ops, "DM", curv_df)
res_fm = metricas(fm_ops, "FM", curv_df)

# --- 8. VEREDICTO FM ---
print("\n" + "=" * 55)
print("VEREDICTO FUERA DE MUESTRA (FM) - 4 criterios TIS")
print("=" * 55)

aprobados = 0
resultados = []

if res_fm:
    pf_val     = res_fm.get("pf", 0.0)
    ops_val    = res_fm.get("ops", 0)
    dd_val     = abs(res_fm.get("max_dd", 1.0))  # positivo
    pf_sin_val = res_fm.get("pf_sin", 0.0)

    checks = [
        ("Factor de beneficio >= 1.3", f"{pf_val:.2f}",        pf_val >= 1.3),
        ("Operaciones >= 30",           str(ops_val),           ops_val >= 30),
        (f"Caida maxima < 20%",         f"{dd_val*100:.1f}%",   dd_val < 0.20),
        ("PF sin la mejor > 1.0",       f"{pf_sin_val:.2f}",    pf_sin_val > 1.0),
    ]

    for nombre, val_str, pasa in checks:
        marca = "APRUEBA" if pasa else "NO APRUEBA"
        if pasa:
            aprobados += 1
        print(f"  {nombre:35s} | {val_str:>8s} | {marca}")
        resultados.append((nombre, val_str, pasa))

    print(f"\n  Veredicto: {aprobados}/4")
    if aprobados == 4:
        print("  APRUEBA - pasa a Fase 05")
    else:
        print("  NO APRUEBA - vuelve a Fase 01")

    # Avisos de margen estrecho (< 10%)
    if 1.3 <= pf_val < 1.3 * 1.10:
        print("  AVISO: PF pasa justo (< 10% de margen sobre 1.3) - es fragil")
    if 0.18 < dd_val < 0.20:
        print("  AVISO: caida pasa justo (< 10% de margen bajo 20%) - es fragil")
    if 1.0 < pf_sin_val < 1.10:
        print("  AVISO: PF sin la mejor pasa justo - es fragil")
else:
    print("  Sin operaciones FM - NO APRUEBA (0/4)")
    aprobados = 0

# --- 9. APALANCAMIENTO ---
if len(ops_df) > 0:
    ops_df["valor_posicion"] = ops_df["precio_entrada"] * ops_df["size_btc"]
    apalancadas = ops_df[ops_df["valor_posicion"] > CAPITAL_INICIAL]
    if len(apalancadas) > 0:
        max_ap = float((apalancadas["valor_posicion"] / CAPITAL_INICIAL).max())
        print(f"\n  APALANCAMIENTO: {len(apalancadas)} operaciones con valor > capital inicial")
        print(f"  Maximo apalancamiento: {max_ap:.2f}x")
    else:
        print("\n  Sin apalancamiento (valor de posicion <= capital inicial en todas las ops)")

# --- 10. GUARDAR RESULTADOS ---
if len(ops_df) > 0:
    ops_save = ops_df[["fecha_entrada", "fecha_salida", "direccion",
                        "precio_entrada", "precio_salida", "stop_nivel", "r", "tramo"]].copy()
    ops_save.to_csv(OUT_OPS, index=False, float_format="%.6f")
    print(f"\nGuardado operaciones: {OUT_OPS}")

curv_df.to_csv(OUT_CURVA, index=False, float_format="%.4f")
print(f"Guardado curva: {OUT_CURVA}")

print("\nDone.")
