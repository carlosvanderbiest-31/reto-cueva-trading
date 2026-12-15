"""
Fase 05 · Optimizacion (meseta, no pico) · IWM RSI(2) + stop 2xATR.
Dos parametros que la regla YA tiene: umbral RSI de entrada y periodo de la media de salida.
Solo DENTRO de muestra (70%). No se mira el 30% durante la busqueda.
Meseta si los 8 vecinos del centro tienen FB>=1,3, >=30 ops y >=70% del FB central.
"""
import os
import numpy as np
import pandas as pd

AQ = os.path.dirname(__file__)
F = os.path.join(AQ, "..", "datos_limpios", "norgate", "D1", "IWM.parquet")
COST = 0.0002
RISK = 0.01
RSI_GRID = [5, 7, 10, 13, 15, 20, 25]     # umbral de entrada (actual 10)
MAE_GRID = [2, 3, 5, 8, 10]               # periodo media de salida (actual 5)
RSI0, MAE0 = 10, 5

def wilder_rsi(close, n=2):
    d = np.diff(close, prepend=close[0]); up = np.clip(d, 0, None); dn = np.clip(-d, 0, None)
    au = pd.Series(up).ewm(alpha=1/n, adjust=False).mean().to_numpy()
    ad = pd.Series(dn).ewm(alpha=1/n, adjust=False).mean().to_numpy()
    return 100 - 100/(1 + np.where(ad == 0, np.inf, au/np.where(ad == 0, 1, ad)))

def atr(high, low, close, n=14):
    pc = np.roll(close, 1); pc[0] = close[0]
    tr = np.maximum(high-low, np.maximum(np.abs(high-pc), np.abs(low-pc)))
    return pd.Series(tr).ewm(alpha=1/n, adjust=False).mean().to_numpy()

def pf_n(close, high, low, openp, rsi2, ma200, a14, ma5, thr, lo, hi):
    Rs = []; pos = False; entry = stop = rp = 0.0
    for t in range(lo, hi):
        if pos:
            if low[t] <= stop:
                r = (stop-entry)/entry - 2*COST; Rs.append(r/rp); pos = False
            elif close[t] > ma5[t] and t+1 < hi:
                r = (openp[t+1]-entry)/entry - 2*COST; Rs.append(r/rp); pos = False
            elif t == hi-1:
                r = (close[t]-entry)/entry - 2*COST; Rs.append(r/rp); pos = False
        if (not pos) and rsi2[t] < thr and close[t] > ma200[t] and t+1 < hi:
            e = openp[t+1]; s = e - 2*a14[t]
            if np.isfinite(s) and s < e: entry = e; stop = s; rp = (e-s)/e; pos = True
    Rs = np.array(Rs)
    if len(Rs) == 0: return 0.0, 0
    pos_s = Rs[Rs > 0].sum(); neg = -Rs[Rs < 0].sum()
    return (pos_s/neg if neg > 0 else np.inf), len(Rs)

def main():
    df = pd.read_parquet(F).rename(columns={"datetime_servidor": "time"})
    df = df[["time", "open", "high", "low", "close"]].dropna().reset_index(drop=True)
    close = df["close"].to_numpy(float); high = df["high"].to_numpy(float)
    low = df["low"].to_numpy(float); openp = df["open"].to_numpy(float)
    rsi2 = wilder_rsi(close, 2); a14 = atr(high, low, close, 14)
    ma200 = pd.Series(close).rolling(200).mean().to_numpy()
    n = len(df); cut = int(n*0.70)
    maes = {m: pd.Series(close).rolling(m).mean().to_numpy() for m in MAE_GRID}

    grid = np.zeros((len(MAE_GRID), len(RSI_GRID)))
    gridn = np.zeros_like(grid, dtype=int)
    for i, mae in enumerate(MAE_GRID):
        for j, thr in enumerate(RSI_GRID):
            pf, nn = pf_n(close, high, low, openp, rsi2, ma200, a14, maes[mae], thr, 200, cut)
            grid[i, j] = pf; gridn[i, j] = nn

    ci = MAE_GRID.index(MAE0); cj = RSI_GRID.index(RSI0)
    pf0 = grid[ci, cj]
    print(f"IWM RSI(2) fase 05 · {len(RSI_GRID)*len(MAE_GRID)} combinaciones · DENTRO de muestra (hasta {df['time'].iloc[cut]})")
    print("FB dentro de muestra (filas=media salida, cols=umbral RSI):")
    print("        RSI " + " ".join(f"{r:>6}" for r in RSI_GRID))
    for i, mae in enumerate(MAE_GRID):
        print(f"  MA{mae:<3} " + " ".join(f"{grid[i,j]:>6.2f}" for j in range(len(RSI_GRID))))
    print(f"\nCentro (RSI<{RSI0}, MA{MAE0}): FB {pf0:.2f}, ops {gridn[ci,cj]}")

    vec = []
    for di in (-1, 0, 1):
        for dj in (-1, 0, 1):
            if di == 0 and dj == 0: continue
            i, j = ci+di, cj+dj
            if 0 <= i < len(MAE_GRID) and 0 <= j < len(RSI_GRID):
                vec.append((RSI_GRID[j], MAE_GRID[i], grid[i, j], gridn[i, j]))
    ok = all(pf >= 1.3 and nn >= 30 and pf >= 0.7*pf0 for _, _, pf, nn in vec)
    print(f"\nVecinos ({len(vec)}): " + ", ".join(f"RSI{r}/MA{m}:FB{pf:.2f}/n{nn}" for r, m, pf, nn in vec))
    print(f"VEREDICTO FASE 05: {'MESETA -> APRUEBA' if ok else 'PICO -> NO APRUEBA'}")
    print("(parametros actuales se mantienen; 4 numeros fuera de muestra ya son 4/4 en fase 04)")

    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        fig, ax = plt.subplots(figsize=(7, 4))
        im = ax.imshow(grid, aspect="auto", cmap="viridis", origin="lower")
        ax.set_xticks(range(len(RSI_GRID))); ax.set_xticklabels(RSI_GRID)
        ax.set_yticks(range(len(MAE_GRID))); ax.set_yticklabels(MAE_GRID)
        ax.set_xlabel("umbral RSI entrada"); ax.set_ylabel("periodo media salida")
        ax.set_title("IWM RSI(2) - FB dentro de muestra")
        ax.plot(cj, ci, "rs", markersize=14, markerfacecolor="none", markeredgewidth=2)
        for i in range(len(MAE_GRID)):
            for j in range(len(RSI_GRID)):
                ax.text(j, i, f"{grid[i,j]:.2f}", ha="center", va="center", color="w", fontsize=7)
        fig.colorbar(im, label="factor de beneficio")
        fig.tight_layout()
        fig.savefig(os.path.join(AQ, "..", "resultados", "iwm_rsi2_meseta.png"), dpi=110)
        print("mapa de calor -> resultados/iwm_rsi2_meseta.png")
    except Exception as e:
        print(f"(no se pudo dibujar el mapa: {e})")

if __name__ == "__main__":
    main()
