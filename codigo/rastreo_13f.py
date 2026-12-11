# Rastreo de inversores institucionales via 13F de la SEC (gratis, EDGAR, sin API key).
# Druckenmiller (Duquesne Family Office), Soros Fund Management y los que agregues.
# Para CADA gestor baja sus dos ultimos 13F-HR, compara trimestre vs trimestre y marca:
#   NUEVA (posicion que antes no tenia), AUMENTA, REDUCE, VENDE (ya no esta), IGUAL.
# OJO: el 13F llega con ~45 dias de retraso, solo muestra LARGOS en acciones US. Sirve para IDEAS, no timing.
import urllib.request, json, re
from pathlib import Path
import pandas as pd

RES = Path(__file__).resolve().parent.parent / "resultados"
RES.mkdir(exist_ok=True)
UA = {"User-Agent": "reto-cueva-trading carlos@ieet.dev"}

GESTORES = {
    "Druckenmiller (Duquesne)": "1536411",
    "Soros Fund Management": "1029160",
    # agrega mas: "Nombre": "CIK",
}


def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30).read()


def ultimos_13f(cik, n=2):
    j = json.loads(get(f"https://data.sec.gov/submissions/CIK{int(cik):010d}.json"))
    r = j["filings"]["recent"]
    out = []
    for i, f in enumerate(r["form"]):
        if f == "13F-HR":
            out.append({"fecha": r["filingDate"][i], "acc": r["accessionNumber"][i]})
        if len(out) >= n:
            break
    return j.get("name", cik), out


def parse_infotable(cik, acc):
    a = acc.replace("-", "")
    idx = json.loads(get(f"https://www.sec.gov/Archives/edgar/data/{cik}/{a}/index.json"))
    files = [it["name"] for it in idx["directory"]["item"]]
    cand = [f for f in files if f.endswith(".xml") and "primary_doc" not in f]
    pick = next((f for f in cand if "table" in f.lower() or "info" in f.lower()), cand[0] if cand else None)
    if not pick:
        return pd.DataFrame()
    xml = get(f"https://www.sec.gov/Archives/edgar/data/{cik}/{a}/{pick}").decode("utf-8", "replace")
    filas = []
    for blk in re.findall(r"<infoTable>(.*?)</infoTable>", xml, re.S):
        def g(tag):
            m = re.search(fr"<{tag}>(.*?)</{tag}>", blk, re.S)
            return m.group(1).strip() if m else ""
        filas.append({"issuer": g("nameOfIssuer"), "cusip": g("cusip"),
                      "value": float(g("value") or 0),
                      "shares": float(re.search(r"<sshPrnamt>(.*?)</sshPrnamt>", blk).group(1)) if re.search(r"<sshPrnamt>(.*?)</sshPrnamt>", blk) else 0.0})
    df = pd.DataFrame(filas)
    if len(df):
        df = df.groupby(["cusip", "issuer"], as_index=False).agg({"value": "sum", "shares": "sum"})
    return df


def main():
    lineas, todas = [], []
    def log(s=""):
        print(s); lineas.append(s)
    for nombre, cik in GESTORES.items():
        try:
            real, fls = ultimos_13f(cik, 2)
            if not fls:
                log(f"\n### {nombre}: sin 13F-HR"); continue
            cur = parse_infotable(cik, fls[0]["acc"])
            prev = parse_infotable(cik, fls[1]["acc"]) if len(fls) > 1 else pd.DataFrame(columns=cur.columns)
            tot = cur["value"].sum()
            cur["pct"] = cur["value"] / tot * 100
            prev_sh = dict(zip(prev["cusip"], prev["shares"])) if len(prev) else {}
            def estado(row):
                if row["cusip"] not in prev_sh: return "NUEVA"
                d = row["shares"] - prev_sh[row["cusip"]]
                return "AUMENTA" if d > 0 else ("REDUCE" if d < 0 else "IGUAL")
            cur["estado"] = cur.apply(estado, axis=1)
            vendidas = set(prev_sh) - set(cur["cusip"]) if len(prev) else set()
            log(f"\n################ {real} ################")
            log(f"13F mas reciente: {fls[0]['fecha']} (vs {fls[1]['fecha'] if len(fls)>1 else '—'}) | posiciones: {len(cur)} | valor total: {tot:,.0f}")
            log("TOP 10 posiciones (% de la cartera):")
            for _, r in cur.sort_values("value", ascending=False).head(10).iterrows():
                log(f"  {r['pct']:5.1f}%  {r['issuer'][:34]:34} [{r['estado']}]")
            nuevas = cur[cur["estado"] == "NUEVA"].sort_values("value", ascending=False).head(8)
            log(f"NUEVAS posiciones este trimestre ({len(cur[cur['estado']=='NUEVA'])}):")
            for _, r in nuevas.iterrows():
                log(f"  {r['pct']:5.1f}%  {r['issuer'][:34]}")
            log(f"Posiciones VENDIDAS por completo: {len(vendidas)}")
            cur["gestor"] = real
            todas.append(cur)
        except Exception as e:
            log(f"\n### {nombre} ERROR: {repr(e)[:160]}")
    if todas:
        pd.concat(todas).to_csv(RES / "rastreo_13f_posiciones.csv", index=False)
    (RES / "rastreo_13f_resumen.txt").write_text("\n".join(lineas), encoding="utf-8")
    log(f"\nGuardado: {RES/'rastreo_13f_resumen.txt'} y rastreo_13f_posiciones.csv")


if __name__ == "__main__":
    main()
