# GUÍA DEMO · Grid de rango + Régimen ADX (Cryptobruj) en Bitunix

Guía para probar en DEMO la estrategia de la ficha `fichas/btcusdt_grid_regimen_adx.md`.
Fase 08 (puesta en marcha). El dinero del demo es ficticio: aquí validas la EJECUCIÓN,
no la rentabilidad (esa ya está validada en fases 04-06).

---

## 1. ¿Pasa todos los pasos del TIS?
Sí pasa toda la validación. El único paso que no se "aprueba" en backtest es el 08 (el demo),
que es justo lo que haces con esta guía.

| Fase | Estado |
|---|---|
| 01 Hipótesis · 02 AED · 03 Reglas | APRUEBA |
| 04 Backtest (4 números OOS) | BTC 4/4 · ETH 4/4 |
| 05 Optimización (meseta) | APRUEBA (50 combos, PF 2.35-3.40) |
| 06 Robustez (Monte Carlo + costes×4 + años + walk-forward) | APRUEBA (BTC 16/16, ETH 15/16) |
| 07 Tamaño y riesgo | APRUEBA (compatible con MI_PLAN) |
| 08 Puesta en marcha | EN CURSO = este demo |

Dos asteriscos honestos: (1) se usó un motor propio, no el `validador-4de4` oficial (el grid
escalado no lo mide ese validador de entrada única), aunque se aplicaron los mismos 4 números;
(2) la estrategia contradice tu estilo del plan (compra debilidad en soportes, no fuerza; es 1H,
no swing 4H; ~30 ops/año vs 8.9). Son criterios tuyos, no fallos del método.

---

## 2. Capital para el demo
- **Recomendado: $1.000** (igual que tu plan real). Así el resultado del demo se traduce directo.
  Con 1% de riesgo cada tramo del grid es de ~$130-280, muy por encima del mínimo de Bitunix.
- **Mínimo mecánico: ~$300.** Por debajo, en rangos anchos los 3 tramos podrían no llegar al
  tamaño mínimo de orden (BTC ~0.0001, ETH ~0.01). No hay razón para bajar tanto en demo.

→ Usa **$1.000** en el demo.

---

## 3. Configuración en Bitunix demo (manual, guiado por señales)
Hoy el camino realista es manual: el bot automático para Bitunix aún no está terminado
(ccxt no trae 'bitunix' y falta el `manage()`). Esto es lo que pide tu plan: "demo 6 meses,
valido ejecución".

1. **Bitunix → modo "Demo Trading"** (dinero virtual). Pon el saldo en ~$1.000 USDT si puedes.
2. **Par:** `BTCUSDT` perpetuo (o `ETHUSDT`), gráfico **1H**. Margen **aislado**.
   Apalancamiento **2x-3x máximo** (la exposición real ronda 1x; el resto es colchón).
3. **Saber cuándo entrar** — corre el vigía de señales en tu PC:
   ```
   cd "C:\Users\carlo\Downloads\Trading\Mi trading\mi-cueva-tis"
   python robots\paper_sim.py --live
   ```
   Cada hora imprime: precio, ADX, si está EN RÉGIMEN (ADX<25) y los niveles del rango
   (3 soportes / 3 resistencias / stop). Alternativa: alertas del `.pine` en TradingView.
4. **Cuando esté EN RÉGIMEN**, en Bitunix demo coloca:
   - **3 órdenes límite de COMPRA** en S1, S2, S3 — cada una **1/3** del tamaño.
   - **3 órdenes límite de VENTA reduce-only (TP)** en R1, R2, R3 — 1/3 cada una.
   - **1 stop** en `S3 − 10% del rango`.
5. **Gestión:** cuando toque el 1er TP (R1), **mueve el stop al precio medio de entrada**
   (breakeven). Una sola operación/episodio a la vez.
6. **Registra** cada operación con `/diario-trading` y revisa con `/vigia`.

### Tamaño exacto de cada orden
- Riesgo total por episodio = 1% del capital = **$10** (sobre $1.000).
- Tamaño total de posición (notional) = $10 ÷ (distancia de la entrada media al stop, en %).
- Cada tramo = ese total ÷ 3.
- El `paper_sim.py` imprime los niveles; con el par y los niveles del momento se calculan las
  3 cantidades exactas para meter en Bitunix.

---

## 4. Niveles (recordatorio de la regla)
Con el rango de las últimas 100 velas: `lo = mínimo`, `hi = máximo`, `R = hi − lo`.
- Soportes:     **S1 = lo + 0.15R · S2 = lo + 0.075R · S3 = lo**
- Resistencias: **R1 = hi − 0.15R · R2 = hi − 0.075R · R3 = hi**
- Stop inicial: **S3 − 0.10R**
- Filtro: solo operar si **ADX(14) < 25** y si `(R1−S1)/(S1−stop) ≥ 1.5`.

---

## 5. Cuándo pasar a real (MI_PLAN)
- Demo 6 meses validando ejecución (no llegas a 30 ops, es normal).
- Luego real a **0.5% ($5/op)** las primeras 50 ops.
- Escalar a 1% un escalón cada 20 ops dentro de lo esperado.
- Límites: semanal -4% ($40), mensual -9% ($90), interruptor -15% ($150).

---

## 6. Camino automático (opcional, más adelante)
El bot `robots/cryptobruj_grid_bot.py` ejecuta solo, pero le falta terminar el `manage()`
(TP/stop reduce-only + breakeven) y Bitunix no está en ccxt todavía. Para demo automático:
usar la testnet de un exchange ccxt (Bitget/BingX) o terminar ese código. El simulador
`paper_sim.py` ya hace un paper trading local completo, gratis y sin claves.
