"""
AED Hipótesis C — Divergencia MSTR/BTC como señal de reversión
Fase 02 · TIS Method
"""
import pandas as pd
import numpy as np

# ─────────────────────────────────────────────
# 1. CARGA Y ALINEACIÓN
# ─────────────────────────────────────────────
base = r"C:\Users\carlo\Downloads\Mi trading\mi-cueva-tis\datos"

prices = pd.read_csv(f"{base}/mstr_btc_daily.csv", parse_dates=["date"], index_col="date")
returns = pd.read_csv(f"{base}/mstr_btc_returns.csv", parse_dates=["date"], index_col="date")

# Alinear por fecha (inner join)
prices = prices.sort_index()
returns = returns.sort_index()

# Usar retornos como base (tienen ambas series)
df = returns.copy()
df.columns = ["ret_btc", "ret_mstr"]

# Quitar NaN
df = df.dropna()

print(f"Serie completa: {df.index[0].date()} a {df.index[-1].date()}")
print(f"Total velas: {len(df)}")

# ─────────────────────────────────────────────
# 2. CORTE IN-SAMPLE 70%
# ─────────────────────────────────────────────
n_total = len(df)
n_insample = int(n_total * 0.70)
df_in = df.iloc[:n_insample].copy()
cutoff = df_in.index[-1]

print(f"\nPeriodo in-sample: {df_in.index[0].date()} a {cutoff.date()}")
print(f"Velas in-sample: {n_insample}")
print(f"Fecha de corte: {cutoff.date()}")

# ─────────────────────────────────────────────
# 3. CÁLCULO DE SPREAD Y Z-SCORE
# ─────────────────────────────────────────────
# Retorno acumulado de los últimos 20 días (rolling product)
df_in["ret_acum_20d_btc"] = (1 + df_in["ret_btc"]).rolling(20).apply(lambda x: x.prod()) - 1
df_in["ret_acum_20d_mstr"] = (1 + df_in["ret_mstr"]).rolling(20).apply(lambda x: x.prod()) - 1

# Spread = MSTR acum - BTC acum
df_in["spread"] = df_in["ret_acum_20d_mstr"] - df_in["ret_acum_20d_btc"]

# Z-score = (spread - media_90d) / std_90d
df_in["rolling_mean_90d"] = df_in["spread"].rolling(90).mean()
df_in["rolling_std_90d"] = df_in["spread"].rolling(90).std()
df_in["z_score"] = (df_in["spread"] - df_in["rolling_mean_90d"]) / df_in["rolling_std_90d"]

# Quitar NaN del periodo de calentamiento
df_calc = df_in.dropna(subset=["z_score"]).copy()
print(f"\nVelas con z-score calculado: {len(df_calc)}")
print(f"Rango z-score: {df_calc['z_score'].min():.2f} a {df_calc['z_score'].max():.2f}")

# ─────────────────────────────────────────────
# 4. SEÑALES
# ─────────────────────────────────────────────
# z > +2 → CORTO BTC (MSTR sobreperformó)
# z < -2 → LARGO BTC (MSTR subperformó)

# Detectar cruces (primera vela que cruza el umbral, no señales continuas)
# Para contar "eventos": usamos cruce de umbral (transición de dentro a fuera)
df_calc["signal"] = 0
df_calc.loc[df_calc["z_score"] > 2, "signal"] = -1  # SHORT BTC
df_calc.loc[df_calc["z_score"] < -2, "signal"] = 1   # LONG BTC

# Contar eventos de cruce (primer día que entra en zona > +2 o < -2)
df_calc["prev_signal"] = df_calc["signal"].shift(1).fillna(0)

# Evento SHORT: cruce hacia > +2 (antes no estaba en SHORT)
evento_short = ((df_calc["signal"] == -1) & (df_calc["prev_signal"] != -1))
# Evento LONG: cruce hacia < -2 (antes no estaba en LONG)
evento_long = ((df_calc["signal"] == 1) & (df_calc["prev_signal"] != 1))

n_short_events = evento_short.sum()
n_long_events = evento_long.sum()

print(f"\n=== SEÑAL DE DIVERGENCIA ===")
print(f"Eventos z > +2 (MSTR sobreperformó — señal CORTO BTC): {n_short_events}")
print(f"Eventos z < -2 (MSTR subperformó — señal LARGO BTC): {n_long_events}")
print(f"Total eventos: {n_short_events + n_long_events}")

# ─────────────────────────────────────────────
# 5. RETORNO DE BTC DESPUÉS DE CADA SEÑAL
# ─────────────────────────────────────────────
def forward_returns(df_base, mask_eventos, horizons=[5, 10, 20], direction=1):
    """
    direction: 1 = esperamos BTC suba (LARGO), -1 = esperamos BTC baje (CORTO)
    Retorna dict con métricas para cada horizonte.
    """
    event_dates = df_base.index[mask_eventos]
    results = {}
    for h in horizons:
        fwd_rets = []
        for d in event_dates:
            pos = df_base.index.get_loc(d)
            end_pos = pos + h
            if end_pos < len(df_base):
                # Retorno acumulado de BTC en los siguientes h días
                future_slice = df_base["ret_btc"].iloc[pos:end_pos]
                cum_ret = (1 + future_slice).prod() - 1
                fwd_rets.append(cum_ret)
        if fwd_rets:
            arr = np.array(fwd_rets)
            avg = arr.mean() * 100
            # Para SHORT: favorable si BTC baja (ret < 0)
            # Para LONG: favorable si BTC sube (ret > 0)
            if direction == -1:  # CORTO: favorable = BTC baja
                pct_favorable = (arr < 0).mean() * 100
            else:  # LARGO: favorable = BTC sube
                pct_favorable = (arr > 0).mean() * 100
            results[h] = {"n": len(arr), "avg_pct": avg, "pct_favorable": pct_favorable}
        else:
            results[h] = {"n": 0, "avg_pct": np.nan, "pct_favorable": np.nan}
    return results

# Señales SHORT (z > +2): esperamos que BTC baje
short_results = forward_returns(df_calc, evento_short, horizons=[5, 10, 20], direction=-1)
# Señales LONG (z < -2): esperamos que BTC suba
long_results = forward_returns(df_calc, evento_long, horizons=[5, 10, 20], direction=1)

# Baseline: retorno de BTC en cualquier vela
baseline_5 = []
baseline_20 = []
for i in range(len(df_calc) - 20):
    r5 = (1 + df_calc["ret_btc"].iloc[i:i+5]).prod() - 1
    r20 = (1 + df_calc["ret_btc"].iloc[i:i+20]).prod() - 1
    baseline_5.append(r5)
    baseline_20.append(r20)

base_avg_5 = np.mean(baseline_5) * 100
base_avg_20 = np.mean(baseline_20) * 100

print(f"\n--- Señal CORTO BTC (z > +2, esperamos BTC baje) ---")
for h in [5, 10, 20]:
    r = short_results[h]
    print(f"  {h}d: promedio {r['avg_pct']:.2f}% | % veces BTC bajó (favorable SHORT): {r['pct_favorable']:.1f}% | n={r['n']}")

print(f"\n--- Señal LARGO BTC (z < -2, esperamos BTC suba) ---")
for h in [5, 10, 20]:
    r = long_results[h]
    print(f"  {h}d: promedio {r['avg_pct']:.2f}% | % veces BTC subió (favorable LARGO): {r['pct_favorable']:.1f}% | n={r['n']}")

print(f"\nBaseline (cualquier vela): 5d={base_avg_5:.2f}% | 20d={base_avg_20:.2f}%")

# ─────────────────────────────────────────────
# 6. BACKTEST ALWAYS-IN CON POSICIÓN CONTINUA
# ─────────────────────────────────────────────
# Regla: cuando z > +2 → SHORT BTC; cuando z < -2 → LONG BTC
# La posición se mantiene hasta que el z-score cambia de zona
# Sin señal (entre -2 y +2): cerramos posición (flat)
# Variante 2: mantenemos última señal

# Construir posición diaria (1 = long, -1 = short, 0 = flat)
df_bt = df_calc.copy()

# Variante 1: solo en zona activa
df_bt["pos_v1"] = df_bt["signal"]

# Variante 2: mantener última señal (always-in)
pos_v2 = []
last_pos = 0
for sig in df_bt["signal"]:
    if sig != 0:
        last_pos = sig
    pos_v2.append(last_pos)
df_bt["pos_v2"] = pos_v2

# Costes: 0.05% por operación (0.1% ida y vuelta), solo cuando cambia la posición
# Para always-in calculamos número de cambios
def backtest(df, pos_col, cost_per_trade=0.001):
    """Backtest con retorno diario de BTC, posición en t-1 aplicada en t."""
    pos = df[pos_col].shift(1).fillna(0)
    ret = df["ret_btc"]

    # Costes: cuando cambia la posición
    pos_change = (pos != pos.shift(1).fillna(0)).astype(float)
    cost = pos_change * cost_per_trade

    daily_ret = pos * ret - cost

    equity = (1 + daily_ret).cumprod()

    # Factor de beneficio
    wins = daily_ret[daily_ret > 0].sum()
    losses = abs(daily_ret[daily_ret < 0].sum())
    pf = wins / losses if losses > 0 else np.inf

    # DD máxima
    rolling_max = equity.cummax()
    drawdown = (equity - rolling_max) / rolling_max
    max_dd = drawdown.min() * 100

    # Operaciones (cambios de posición que no sean a flat con la misma dirección)
    trades = pos_change.sum()

    # Retorno total
    total_ret = (equity.iloc[-1] - 1) * 100

    # Ops/año
    years = len(df) / 252
    ops_per_year = trades / years if years > 0 else 0

    # PF sin mejor operación
    sorted_wins = daily_ret[daily_ret > 0].sort_values(ascending=False)
    if len(sorted_wins) > 0:
        wins_no_best = sorted_wins.iloc[1:].sum()
        pf_no_best = wins_no_best / losses if losses > 0 else np.inf
    else:
        pf_no_best = 0

    return {
        "pf": pf,
        "pf_no_best": pf_no_best,
        "max_dd_pct": max_dd,
        "n_trades": int(trades),
        "ops_per_year": ops_per_year,
        "total_ret_pct": total_ret,
        "equity": equity
    }

res_v1 = backtest(df_bt, "pos_v1")
res_v2 = backtest(df_bt, "pos_v2")

print(f"\n=== BACKTEST CON POSICION CONTINUA (always-in) ===")
print(f"\nVariante 1 (solo en zona activa, flat entre señales):")
print(f"  PF: {res_v1['pf']:.2f} | PF sin mejor: {res_v1['pf_no_best']:.2f}")
print(f"  DD: {res_v1['max_dd_pct']:.1f}% | Ops totales: {res_v1['n_trades']} | Ops/año: {res_v1['ops_per_year']:.1f}")
print(f"  Retorno total: {res_v1['total_ret_pct']:.1f}%")

print(f"\nVariante 2 (mantiene última señal, always-in):")
print(f"  PF: {res_v2['pf']:.2f} | PF sin mejor: {res_v2['pf_no_best']:.2f}")
print(f"  DD: {res_v2['max_dd_pct']:.1f}% | Ops totales: {res_v2['n_trades']} | Ops/año: {res_v2['ops_per_year']:.1f}")
print(f"  Retorno total: {res_v2['total_ret_pct']:.1f}%")

# ─────────────────────────────────────────────
# 7. VEREDICTO 4/4
# ─────────────────────────────────────────────
print(f"\n=== VEREDICTO 4/4 (criterios fuera de muestra — aquí solo orientación in-sample) ===")
# Nota: los 4 criterios del método TIS son para fase 04 (fuera de muestra)
# Aquí los calculamos in-sample como orientación

# Tomamos la variante 1 (más conservadora)
r = res_v1
total_events = n_short_events + n_long_events

crit1 = r["pf"] >= 1.3
crit2 = total_events >= 30  # Ops mínimas
crit3 = abs(r["max_dd_pct"]) < 20
crit4 = r["pf_no_best"] > 1.0

score = sum([crit1, crit2, crit3, crit4])

print(f"  PF >= 1.3: {r['pf']:.2f} -> {'SI' if crit1 else 'NO'}")
print(f"  Eventos >= 30: {total_events} -> {'SI' if crit2 else 'NO'}")
print(f"  DD < 20%: {abs(r['max_dd_pct']):.1f}% -> {'SI' if crit3 else 'NO'}")
print(f"  PF sin mejor > 1.0: {r['pf_no_best']:.2f} -> {'SI' if crit4 else 'NO'}")
print(f"  SCORE IN-SAMPLE: {score}/4")

# ─────────────────────────────────────────────
# 8. RESUMEN ESTADÍSTICO DE Z-SCORE
# ─────────────────────────────────────────────
print(f"\n=== ESTADÍSTICAS DEL Z-SCORE (in-sample) ===")
print(f"  Velas con z > +2: {(df_calc['z_score'] > 2).sum()}")
print(f"  Velas con z < -2: {(df_calc['z_score'] < -2).sum()}")
print(f"  Velas entre -2 y +2: {((df_calc['z_score'] >= -2) & (df_calc['z_score'] <= 2)).sum()}")
print(f"  Media z-score: {df_calc['z_score'].mean():.3f}")
print(f"  Std z-score: {df_calc['z_score'].std():.3f}")

# Correlación BTC-MSTR in-sample
corr = df_in["ret_btc"].corr(df_in["ret_mstr"])
print(f"\n  Correlación BTC-MSTR (retornos diarios, in-sample): {corr:.3f}")

print(f"\n=== RESUMEN FINAL ===")
print(f"Periodo in-sample: {df_in.index[0].date()} a {cutoff.date()}")
print(f"\n=== SEÑAL DE DIVERGENCIA ===")
print(f"Eventos z > +2 (MSTR sobreperformó): {n_short_events} casos")
s5 = short_results[5]
s20 = short_results[20]
print(f"  Retorno BTC promedio a 5d después: {s5['avg_pct']:.2f}% | % veces BTC bajó (favorable): {s5['pct_favorable']:.1f}%")
print(f"  Retorno BTC promedio a 20d después: {s20['avg_pct']:.2f}%")
print(f"Eventos z < -2 (MSTR subperformó): {n_long_events} casos")
l5 = long_results[5]
l20 = long_results[20]
print(f"  Retorno BTC promedio a 5d después: {l5['avg_pct']:.2f}% | % veces BTC subió (favorable): {l5['pct_favorable']:.1f}%")
print(f"  Retorno BTC promedio a 20d después: {l20['avg_pct']:.2f}%")
print(f"\n=== BACKTEST CON POSICION CONTINUA (V1 - solo zona activa) ===")
print(f"PF: {res_v1['pf']:.2f} | PF sin mejor: {res_v1['pf_no_best']:.2f} | DD: {abs(res_v1['max_dd_pct']):.1f}% | Ops totales: {res_v1['n_trades']} | Ops/año: {res_v1['ops_per_year']:.1f}")
print(f"\n=== BACKTEST CON POSICION CONTINUA (V2 - always-in) ===")
print(f"PF: {res_v2['pf']:.2f} | PF sin mejor: {res_v2['pf_no_best']:.2f} | DD: {abs(res_v2['max_dd_pct']):.1f}% | Ops totales: {res_v2['n_trades']} | Ops/año: {res_v2['ops_per_year']:.1f}")
print(f"\nVeredicto 4/4 (in-sample orientativo): {score}/4")
