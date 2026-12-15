"""
Fase 06 · Robustez · IWM RSI(2) + stop 2xATR (parametros de la fase 05). Semilla 42.
4 pruebas (umbrales provisionales del Reto):
  a. Costes x2 (0,04%/lado) en el 30% fuera de muestra: FB >= 1,1
  b. Monte Carlo del orden (1000 barajadas de las ops fuera de muestra, 1% riesgo): caida p95 < 30%
  c. Remuestreo con reemplazo (1000): FB del percentil 5 > 1
  d. Anios malos (todo el periodo, por fecha de salida, en R): >= mitad de anios gana y, sin el
     mejor anio, FB > 1
"""
import os
import numpy as np
import pandas as pd

AQ = os.path.dirname(__file__)
F = os.path.join(AQ, "..", "datos_limpios", "norgate", "D1", "IWM.parquet")
RISK = 0.01
SEED = 42
RSI_THR = 7   # parametros de la fase 05 (centro de meseta)
MA_EXIT = 8

def wilder_rsi(close, n=2):
    d = np.diff(close, prepend=close[0]); up = np.clip(d, 0, None); dn = np.clip(-d, 0, None)
    au = pd.Series(up).ewm(alpha=1/n, adjust=False).mean().to_numpy()
    ad = pd.Series(dn).ewm(alpha=1/n, adjust=False).mean().to_numpy()
    return 100 - 100/(1 + np.where(ad == 0, np.inf, au/np.where(ad == 0, 1, ad)))

def atr(high, low, close, n=14):
    pc = np.roll(close, 1); pc[0] = close[0]
    tr = np.maximum(high-low, np.maximum(np.abs(high-pc), np.abs(low-pc)))
    return pd.Series(tr).ewm(alpha=1/n, adjust=False).mean().to_numpy()

def trades(close, high, low, openp, rsi2, ma200, a14, ma5, years, lo, hi, cost):
    """Devuelve lista de (R, anio_salida)."""
    res = []; pos = False; entry = stop = rp = 0.0
    for t in range(lo, hi):
        if pos:
            if low[t] <= stop:
                r = (stop-entry)/entry - 2*cost; res.append((r/rp, years[t])); pos = False
            elif close[t] > ma5[t] and t+1 < hi:
                r = (openp[t+1]-entry)/entry - 2*cost; res.append((r/rp, years[t+1])); pos = False
            elif t == hi-1:
                r = (close[t]-entry)/entry - 2*cost; res.append((r/rp, years[t])); pos = False
        if (not pos) and rsi2[t] < RSI_THR and close[t] > ma200[t] and t+1 < hi:
            e = openp[t+1]; s = e - 2*a14[t]
            if np.isfinite(s) and s < e: entry = e; stop = s; rp = (e-s)/e; pos = True
    return res

def pf(Rs):
    Rs = np.array(Rs)
    pos = Rs[Rs > 0].sum(); neg = -Rs[Rs < 0].sum()
    return pos/neg if neg > 0 else np.inf

def main():
    df = pd.read_parquet(F).rename(columns={"datetime_servidor": "time"})
    df = df[["time", "open", "high", "low", "close"]].dropna().reset_index(drop=True)
    close = df["close"].to_numpy(float); high = df["high"].to_numpy(float)
    low = df["low"].to_numpy(float); openp = df["open"].to_numpy(float)
    years = pd.to_datetime(df["time"]).dt.year.to_numpy()
    rsi2 = wilder_rsi(close, 2); a14 = atr(high, low, close, 14)
    ma200 = pd.Series(close).rolling(200).mean().to_numpy()
    ma5 = pd.Series(close).rolling(MA_EXIT).mean().to_numpy()
    n = len(df); cut = int(n*0.70)
    rng = np.random.default_rng(SEED)
    args = (close, high, low, openp, rsi2, ma200, a14, ma5, years)

    # fuera de muestra, costes normales y x2
    out_n = trades(*args, cut, n, 0.0002)
    out_2 = trades(*args, cut, n, 0.0004)
    R = np.array([r for r, _ in out_n]); R2 = np.array([r for r, _ in out_2])

    # a. costes x2
    pf2 = pf(R2); a_ok = pf2 >= 1.1
    # b. Monte Carlo del orden
    dds = []
    for _ in range(1000):
        perm = rng.permutation(R); eq = 1.0; peak = 1.0; dd = 0.0
        for r in perm:
            eq *= (1 + RISK*r); peak = max(peak, eq); dd = max(dd, (peak-eq)/peak)
        dds.append(dd*100)
    p95 = np.percentile(dds, 95); b_ok = p95 < 30
    # c. remuestreo con reemplazo
    pfs = [pf(rng.choice(R, size=len(R), replace=True)) for _ in range(1000)]
    p5 = np.percentile(pfs, 5); c_ok = p5 > 1
    # d. anios (todo el periodo, por fecha de salida)
    full = trades(*args, 200, n, 0.0002)
    dfy = pd.DataFrame(full, columns=["R", "anio"])
    por_anio = dfy.groupby("anio")["R"].sum()
    frac_gana = (por_anio > 0).mean()
    best_year = por_anio.idxmax()
    pf_sin_best = pf(dfy[dfy["anio"] != best_year]["R"].to_numpy())
    d_ok = (frac_gana >= 0.5) and (pf_sin_best > 1)

    cond = int(a_ok)+int(b_ok)+int(c_ok)+int(d_ok)
    out = []
    out.append(f"IWM RSI(2) fase 06 · robustez · fuera de muestra {len(R)} ops · semilla 42")
    out.append(f"a. Costes x2 (0,04%/lado): FB {pf2:.2f}  (>=1,1) {'OK' if a_ok else 'FALLA'}")
    out.append(f"b. Monte Carlo orden: caida p95 {p95:.1f}%  (<30%) {'OK' if b_ok else 'FALLA'}")
    out.append(f"c. Remuestreo: FB p5 {p5:.2f}  (>1) {'OK' if c_ok else 'FALLA'}")
    out.append(f"d. Anios: ganan {frac_gana*100:.0f}% (>=50%), FB sin mejor anio ({best_year}) {pf_sin_best:.2f} (>1) {'OK' if d_ok else 'FALLA'}")
    out.append("   por anio (R): " + ", ".join(f"{int(y)}:{v:+.1f}" for y, v in por_anio.items()))
    out.append(f"VEREDICTO FASE 06: {cond}/4  {'APRUEBA' if cond == 4 else 'NO APRUEBA'}")
    txt = "\n".join(out); print(txt)
    with open(os.path.join(AQ, "..", "resultados", "iwm_rsi2_robustez.txt"), "w", encoding="utf-8") as fh:
        fh.write(txt)

    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(11, 4))
        for _ in range(200):
            perm = rng.permutation(R); ax1.plot(np.cumprod(1 + RISK*perm), color="gray", alpha=0.15, lw=0.6)
        ax1.plot(np.cumprod(1 + RISK*R), color="red", lw=1.6, label="orden real")
        ax1.set_title("Monte Carlo del orden (fuera de muestra)"); ax1.legend()
        por_anio.plot(kind="bar", ax=ax2, color=["g" if v > 0 else "r" for v in por_anio])
        ax2.set_title("Resultado por anio (R)"); ax2.axhline(0, color="k", lw=0.8)
        fig.tight_layout()
        fig.savefig(os.path.join(AQ, "..", "resultados", "iwm_rsi2_robustez.png"), dpi=110)
        print("graficas -> resultados/iwm_rsi2_robustez.png")
    except Exception as e:
        print(f"(no se pudieron dibujar las graficas: {e})")

if __name__ == "__main__":
    main()
