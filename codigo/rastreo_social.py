# Rastreador SOCIAL de figuras que mueven el mercado (Trump, Musk, CZ, ...).
# ASISTENTE, NO senal automatica: captura posts, los clasifica por ACTIVO y TONO (alcista/bajista) y alerta.
# TU decides. La parte de clasificacion funciona ya (reglas); se puede subir a un LLM despues.
#
# IMPORTANTE sobre el dato en vivo (dic 2026):
#   - X (Twitter): NO hay tier gratis. Pago por uso (~$0.005/post) o alternativas baratas: SocialData
#     ($0.20/1000), twitterapi.io ($0.15/1000), Sorsa (100 gratis). Pon la clave en .env (X_API_KEY=...).
#   - Trump Truth Social: la "Truth API" oficial es para HFT (~$100k/mes). Archivos publicos (ej. trumpstruth.org)
#     permiten bajar su historial con retraso.
#   Este script trae un CONECTOR enchufable: si hay clave en .env baja en vivo; si no, usa posts de
#   datos/posts_entrada.jsonl (campos: fecha, cuenta, texto) o una muestra interna para que veas como funciona.
import os, json
from pathlib import Path

BASE = Path(__file__).resolve().parent.parent
RES = BASE / "resultados"; RES.mkdir(exist_ok=True)
ENTRADA = BASE / "datos" / "posts_entrada.jsonl"

WATCHLIST = ["realDonaldTrump", "elonmusk", "cz_binance", "DruckenmillerQ", "GeorgeSoros"]

# activo -> palabras clave que lo mencionan
ACTIVOS = {
    "BTC": ["bitcoin", "btc"], "ETH": ["ethereum", "eth"], "DOGE": ["doge", "dogecoin"],
    "TSLA": ["tesla", "tsla"], "BNB/cripto": ["binance", "bnb"],
    "ORO": ["gold", "oro"], "SPX/riesgo": ["tariff", "arancel", "rate", "fed", "recession", "recesion"],
}
POS = ["buy", "bullish", "great", "up", "love", "support", "comprar", "subir", "fuerte", "win"]
NEG = ["sell", "bearish", "crash", "down", "ban", "tariff", "arancel", "weak", "caer", "recession", "recesion", "fraud"]

MUESTRA = [
    {"fecha": "2026-12-10", "cuenta": "elonmusk", "texto": "Dogecoin to the moon, love it"},
    {"fecha": "2026-12-10", "cuenta": "realDonaldTrump", "texto": "We will impose massive tariffs on China immediately"},
    {"fecha": "2026-12-11", "cuenta": "cz_binance", "texto": "Bitcoin fundamentals stronger than ever, BUIDL"},
    {"fecha": "2026-12-11", "cuenta": "elonmusk", "texto": "Great weather today"},
]


def tono(t):
    tl = t.lower()
    p = sum(w in tl for w in POS); n = sum(w in tl for w in NEG)
    return "ALCISTA" if p > n else ("BAJISTA" if n > p else "NEUTRO")


def activos_en(t):
    tl = t.lower()
    return [a for a, kws in ACTIVOS.items() if any(k in tl for k in kws)]


def fuente_en_vivo():
    # enchufa aqui tu proveedor si hay clave; devuelve lista de dicts o None
    if os.environ.get("X_API_KEY"):
        return None  # TODO: llamar al proveedor (SocialData / twitterapi.io) con WATCHLIST
    return None


def cargar_posts():
    vivo = fuente_en_vivo()
    if vivo:
        return vivo, "en vivo (X_API_KEY)"
    if ENTRADA.exists():
        return [json.loads(l) for l in ENTRADA.read_text(encoding="utf-8").splitlines() if l.strip()], str(ENTRADA)
    return MUESTRA, "muestra interna (demo)"


def main():
    posts, origen = cargar_posts()
    lineas = [f"RASTREADOR SOCIAL · fuente: {origen}", f"Cuentas vigiladas: {', '.join(WATCHLIST)}", ""]
    alertas = 0
    for p in posts:
        acts = activos_en(p.get("texto", ""))
        if not acts:
            continue
        alertas += 1
        t = tono(p["texto"])
        lineas.append(f"[{p.get('fecha','?')}] @{p.get('cuenta','?')} -> {', '.join(acts)} | {t}")
        lineas.append(f"    \"{p['texto'][:90]}\"")
    lineas.append("")
    lineas.append(f"Posts relevantes (mencionan un activo vigilado): {alertas} de {len(posts)}")
    lineas.append("AVISO: esto es una ALERTA para que TU decidas; no es una senal validada ni una orden.")
    texto = "\n".join(lineas)
    print(texto)
    (RES / "rastreo_social.txt").write_text(texto, encoding="utf-8")


if __name__ == "__main__":
    main()
