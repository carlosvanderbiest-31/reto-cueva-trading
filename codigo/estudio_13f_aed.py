# Fase 02 AED - ¿Seguir las NUEVAS posiciones grandes de gestores top (13F) bate al mercado?
# Evento: posicion nueva (no estaba el trimestre anterior) con peso >= PCT_MIN% en el 13F.
# Mido el retorno de esa accion a 21/63/126 dias de bolsa desde la fecha del filing, MENOS el del SPY
# (asi controlo la deriva alcista). Placebo = picks al azar. Estabilidad por anio.
# Reusa el bajador de 13F de rastreo_13f.py. CUSIP->ticker via OpenFIGI (gratis). Precios via yfinance.
import json, time, urllib.request
from pathlib import Path
import numpy as np
import pandas as pd
import yfinance as yf
from rastreo_13f import get, ultimos_13f, parse_infotable

RES = Path(__file__).resolve().parent.parent / "resultados"
RES.mkdir(exist_ok=True)

GESTORES = {"Druckenmiller (Duquesne)": "1536411", "Soros Fund Management": "1029160"}
NQ = 16            # trimestres hacia atras
PCT_MIN = 1.0      # peso minimo de la posicion nueva (% de la cartera)
HORIZ = [21, 63, 126]
H_JUICIO = 63
N_PLACEBO, SEMILLA = 1000, 42

lineas = []
def log(s=""):
    print(s); lineas.append(s)


def eventos_de_gestor(nombre, cik):
    real, fls = ultimos_13f(cik, NQ)
    cache = {}
    ev = []
    for i in range(len(fls) - 1):
        cur_f, prev_f = fls[i], fls[i + 1]
        for f in (cur_f, prev_f):
            if f["acc"] not in cache:
                try: cache[f["acc"]] = parse_infotable(cik, f["acc"])
                except Exception: cache[f["acc"]] = pd.DataFrame()
        cur, prev = cache[cur_f["acc"]], cache[prev_f["acc"]]
        if cur.empty: continue
        prevc = set(prev["cusip"]) if not prev.empty else set()
        tot = cur["value"].sum()
        if tot <= 0: continue
        cur = cur.assign(pct=cur["value"] / tot * 100)
        new = cur[(~cur["cusip"].isin(prevc)) & (cur["pct"] >= PCT_MIN)]
        for _, r in new.iterrows():
            ev.append({"fecha": pd.Timestamp(cur_f["fecha"]), "cusip": r["cusip"], "pct": r["pct"], "gestor": real})
    return ev


def cusip_a_ticker(cusips):
    mp = {}
    cus = list(cusips)
    for k in range(0, len(cus), 10):
        chunk = cus[k:k + 10]
        body = [{"idType": "ID_CUSIP", "idValue": c} for c in chunk]
        for intento in range(3):
            try:
                req = urllib.request.Request("https://api.openfigi.com/v3/mapping", data=json.dumps(body).encode(),
                                             headers={"Content-Type": "application/json", "User-Agent": "reto-cueva carlos@ieet.dev"})
                res = json.loads(urllib.request.urlopen(req, timeout=30).read().decode())
                for c, r in zip(chunk, res):
                    d = r.get("data", [])
                    if d and d[0].get("ticker"):
                        mp[c] = d[0]["ticker"].replace(" ", "-")
                break
            except Exception:
                time.sleep(4)
    return mp


def main():
    eventos = []
    for nombre, cik in GESTORES.items():
        eventos += eventos_de_gestor(nombre, cik)
    ev = pd.DataFrame(eventos).drop_duplicates(subset=["fecha", "cusip", "gestor"])
    log(f"Eventos (nuevas posiciones >= {PCT_MIN}% de cartera): {len(ev)} | filings {ev['fecha'].min().date()} -> {ev['fecha'].max().date()}")

    mp = cusip_a_ticker(ev["cusip"].unique())
    ev["ticker"] = ev["cusip"].map(mp)
    ev = ev.dropna(subset=["ticker"])
    log(f"Con ticker mapeado (OpenFIGI): {len(ev)} eventos | {ev['ticker'].nunique()} tickers unicos")

    tickers = sorted(set(ev["ticker"]) | {"SPY"})
    ini = (ev["fecha"].min() - pd.Timedelta(days=10)).date()
    px = yf.download(tickers, start=str(ini), interval="1d", auto_adjust=True, progress=False)["Close"]
    if isinstance(px, pd.Series): px = px.to_frame()
    spy = px["SPY"].dropna()

    def fwd(serie, fecha, h):
        s = serie.dropna()
        pos = s.index.searchsorted(fecha)
        if pos >= len(s) or pos + h >= len(s): return None, None, None
        d0, d1 = s.index[pos], s.index[pos + h]
        return s.iloc[pos + h] / s.iloc[pos] - 1.0, d0, d1

    def exceso(ticker, fecha, h):
        if ticker not in px.columns: return None
        r, d0, d1 = fwd(px[ticker], fecha, h)
        if r is None: return None
        rs0 = spy.iloc[spy.index.searchsorted(d0)] if spy.index.searchsorted(d0) < len(spy) else None
        p1 = spy.index.searchsorted(d1)
        if rs0 is None or p1 >= len(spy): return None
        rspy = spy.iloc[p1] / rs0 - 1.0
        return r - rspy

    log(f"\n{'H(dias)':>8} | {'n':>4} | {'exceso medio vs SPY':>20} | {'% positivos':>11}")
    series_excesos = {}
    for h in HORIZ:
        xs = [exceso(t, f, h) for t, f in zip(ev["ticker"], ev["fecha"])]
        xs = np.array([x for x in xs if x is not None])
        series_excesos[h] = xs
        if len(xs):
            log(f"{h:>8} | {len(xs):>4} | {xs.mean()*100:>19.2f}% | {(xs>0).mean()*100:>10.1f}%")

    # --- juicio en H_JUICIO ---
    xs = series_excesos[H_JUICIO]
    n = len(xs)
    if n == 0:
        log("Sin datos suficientes."); _guardar(); return
    media = xs.mean()
    # placebo: picks al azar (ticker al azar, fecha al azar de los eventos) misma muestra
    rng = np.random.default_rng(SEMILLA)
    universo = [t for t in tickers if t != "SPY" and t in px.columns]
    fechas = list(ev["fecha"])
    sup = 0
    for _ in range(N_PLACEBO):
        draw = []
        for _ in range(n):
            x = exceso(rng.choice(universo), rng.choice(fechas), H_JUICIO)
            if x is not None: draw.append(x)
        if draw and np.mean(draw) >= media: sup += 1
    pct = sup / N_PLACEBO
    ev["anio"] = ev["fecha"].dt.year
    ev["x"] = [exceso(t, f, H_JUICIO) for t, f in zip(ev["ticker"], ev["fecha"])]
    ra = {int(a): g["x"].dropna().mean() for a, g in ev.groupby("anio") if g["x"].notna().sum() >= 5}
    apos = sum(1 for v in ra.values() if v > 0)
    chk = [n >= 30, media > 0, pct < 0.05, bool(ra) and apos >= len(ra) / 2]
    log(f"\n=== JUICIO H={H_JUICIO} dias (exceso sobre SPY) ===")
    log(f"  1) eventos={n} -> {'PASA' if chk[0] else 'FALLA'} (>=30)")
    log(f"  2) exceso medio {media*100:+.2f}% -> {'PASA' if chk[1] else 'FALLA'} (>0: baten al SPY)")
    log(f"  3) placebo {pct*100:.1f}% -> {'PASA' if chk[2] else 'FALLA'} (<5%)")
    log(f"  4) años positivos {apos}/{len(ra)} -> {'PASA' if chk[3] else 'FALLA'}  { {a: round(v*100,1) for a,v in ra.items()} }")
    log(f"  VEREDICTO: {sum(chk)}/4")
    _guardar()


def _guardar():
    (RES / "estudio_13f_aed.txt").write_text("\n".join(lineas), encoding="utf-8")
    log(f"\nGuardado: {RES/'estudio_13f_aed.txt'}")


if __name__ == "__main__":
    main()
