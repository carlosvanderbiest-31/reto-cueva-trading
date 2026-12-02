# CONTEXTO · Investigación Cryptobruj → Estrategia Grid + Régimen ADX

Documento de trabajo que resume todo el proceso: desde analizar el canal de YouTube
**Cryptobruj** hasta validar y programar una estrategia para bot. Fechas: 28-nov a 2-dic 2026.
Ficha oficial: `fichas/btcusdt_grid_regimen_adx.md`. Memoria: `memory/cryptobruj_canal.md`.

---

## 1. De dónde salió esto (el encargo)
El trader pidió analizar a fondo el canal **youtube.com/@Cryptobruj** (creador: Aleix): buscar
estrategias, rentabilidad, y si aporta ventaja de mercado a su trading (él ya opera Smart
Money Concepts: CHoCH, BOS, zonas Sellside/Buyside, oscilador PunkAlgo).

### Qué es el canal (4 agentes de investigación)
- Análisis técnico cripto en español. ~102K subs YouTube, ~2.500 vídeos, Telegram ~19K.
- Todo gratis; monetiza por **comisiones de afiliados de exchanges** (Bitget, Bitunix, BingX,
  Pionex, OKX). Web: cryptobruj.com (usar rutas /en/). App propia: nexotrade.com.
- **Metodología pública = AT clásico**: RSI, MACD, divergencias, soportes/resistencias, MA200,
  velas. NO usa SMC (cero order blocks/CHoCH/BOS). Indicadores propios: "MACD con Divergencias"
  y "RSI con Divergencias" (TradingView).
- Rentabilidad: **autoreportada, sin auditar** (hoja de 99 trades: ~64% WR, +90% en 6 meses,
  sin SL/TP verificables). Claim "#1 ROI torneo Bitget KCGI 2025" no confirmado por Bitget.
  A favor: muestra pérdidas en vivo, no vende VIP. No es scam clásico.
- **Conflicto de interés:** gana por comisiones → incentivo a que operes mucho y apalancado.

### Veredicto del canal para el trader
De valor directo: **casi nada en señales** (latencia + crowding; sus niveles ya los ve él en
tiempo real). Valor real: calculadoras de riesgo, TradeAudit (auditar su propia operativa), y
como termómetro del sentimiento retail. NO usarlo como validación direccional (sesgo de
confirmación) ni copiar sus entradas apalancadas.

---

## 2. La estrategia que SÍ servía (y que él esconde)
Transcribimos su vídeo "Mi estrategia en 1 minuto" (`transcript_estrategia_cryptobruj.txt`,
con `transcribe_tiktok.py`). Regla textual:

> "Dibujas tres soportes, dibujas tres resistencias, entras en cada uno de los soportes,
> te sales en cada una de las resistencias… has promediado."

Es un **GRID de rango escalonado** (no la tabla de confluencia):
- 3 soportes + 3 resistencias definen el rango.
- Escala entrada en 3 tramos (long en soportes / short en resistencias).
- 3 take-profits, cierra ~1/3 en cada uno.
- Tras 1er TP → mueve SL a breakeven.
- Solo entra si el R:B vale la pena (ejemplo 1:2.63).

**El hueco clave:** no dice CUÁNDO operar el grid. Un grid muere en tendencia. Él filtra el
régimen a ojo. Esa es la pieza que mecanizamos y que marcó toda la diferencia.

---

## 3. Validación completa (método TIS, BTC/ETH 1H, 2017-2026)
Partición: in-sample 2017-2022 / out-of-sample 2023-2026. Costes taker 0.05%/lado.

### El grid TAL CUAL no sirve
- Sin filtro: PF 1.49 OOS, pierde vs buy&hold, maxDD -50%.
- Con shorts (long+short): **ruina -98%** (el grid vendiendo se arrolla en tendencias alcistas).

### El grid + filtro de régimen (ADX<25, solo largos) SÍ es un edge
Fase 04 (4 números, OOS, **sizing 1% oficial**):

| | PF | ops | maxDD | PF sin mejor | WR | R medio | Veredicto |
|---|---|---|---|---|---|---|---|
| **BTC** | 3.60 | 121 | -7.8% | 3.53 | 52.9% | 1.41 | **4/4** |
| **ETH** | 2.98 | 111 | -8.7% | 2.91 | 49.5% | 1.14 | **4/4** |

- **Fase 05 (meseta):** 50 combinaciones ADX(20-30) × lookback(60-150), PF 2.35-3.40. No es pico.
- **Fase 06 (robustez):**
  - Monte Carlo 10.000 remuestreos: peor-5% caída BTC -10.9%, ETH -12.4% → PASA (<25%).
  - Años: BTC **0 años perdedores en 10 años** (el filtro ADX lo saca de los cracks: en 2018
    y 2022 buy&hold perdía -60% y la estrategia hacía +17% y +20%). ETH solo 2022 en -0.8%.
  - Costes ×4: PF sigue >2. Solo se degrada a ×8 (irreal).
- **Fase 07 (sizing):** riesgo $10 (1% de $1.000) en 3 tramos. Apalancamiento real BTC ~0.82x /
  ETH ~0.55x (casi al contado, liquidación lejana). Episodio dura ~9 días.

### Avisos honestos vs MI_PLAN.md
1. Contradice su estilo: su plan es **comprar fuerza** (momentum/rupturas); esto compra
   **debilidad** en soportes (reversión). Estilo opuesto.
2. Es 1H, no el swing 4H del contrato (aunque mantiene ~9 días).
3. Hace ~30 ops/año vs las ~8.9 esperadas.
→ Validada, pero no es la identidad de trader que firmó. Decisión suya adoptarla o no.

---

## 4. Robot programado (fase 08)
- **`robots/cryptobruj_grid_regimen.pine`** — Pine Script v5 para TradingView (backtest visual
  + alertas "Toque S1"/"Toque R1"). Sin look-ahead (ADX y rango sobre velas cerradas).
- **`robots/cryptobruj_grid_bot.py`** — bot Python/ccxt para Bitunix. Arranca en `DRY_RUN=True`
  (solo imprime señales, no opera). Respeta límites del plan. El `manage()` (colocar TP/stop
  reduce-only + breakeven) está como TODO — para demo autónomo hay que terminarlo por exchange.
  Nota: ccxt aún no trae 'bitunix'; usar bitget/bingx/okx de puente o actualizar ccxt.

Verificado en vivo (DRY_RUN sobre Bitget): el bot corre y, con BTC en ADX=38 (tendencia),
responde correctamente "fuera de régimen, esperaría".

---

## 4b. Cierre de fase 06 y demo (2026-12-02)
**Ubicación canónica:** esta cueva vive en `C:\Users\carlo\Downloads\Trading\Mi trading\mi-cueva-tis`
(datos originales 2017-2026, 80.457 velas 1H). En una sesión intermedia se trabajó por error sobre
una copia en `Downloads\Mi trading\`; esa copia se consolidó aquí y se eliminó, para quedar con una
sola cueva. Todo el trabajo (walk-forward + simulador) está ya en esta ruta.

**Walk-forward rodante** (train 12m / test 6m / paso 6m, 16 ventanas, datos 2017-2026):
- BTC: WFE mediana 0.86, PF_oos mediana 3.87, 16/16 ventanas con PF>1.3 (100%).
- ETH: WFE mediana 0.95, PF_oos mediana 3.46, 15/16 (94%). La floja = 2022-H1 (crack). → PASA (WFE ≥ 0.50).

**Validación 1% oficial (datos 2017-2026):** BTC 4/4 (PF 3.60, DD -7.8%, R medio 1.41, 0 años
perdedores); ETH 4/4 (PF 2.98, DD -8.7%, R medio 1.14; solo 2022 -0.8%). Meseta: 50 combos, PF
2.35-3.40. Monte Carlo peor-5% BTC -10.9% / ETH -12.4% → PASA.
**La estrategia pasa fases 01-07 limpio y fase 06 COMPLETA (incl. walk-forward).**

**Simulador de paper trading local** (`robots/paper_sim.py`, gratis, sin claves ni TradingView):
cuenta virtual $1.000, 1% riesgo, datos reales vía ccxt. Replay últimos 180 días: BTC +10%
(23 ops, DD -8.8%), ETH +20% (18 ops, DD -6.6%). Ambos en régimen al 2026-12-02 (ADX 13/14).

## 5. Inventario de archivos (todos en mi-cueva-tis/)
- `fichas/btcusdt_grid_regimen_adx.md` — ficha oficial, fases 01-08.
- `backtest_cryptobruj_grid.py` — motor del backtest (grid + filtro régimen + R-múltiplos).
- `download_datos.py` — re-descarga BTC/ETH 1h de Binance a datos/.
- `plateau_cryptobruj.py` — barrido de meseta (fase 05).
- `fase06_cryptobruj.py` — Monte Carlo, años, semestres (fase 06, notional-1x).
- `fase06b_walkforward.py` — walk-forward rodante (cierre fase 06).
- `sizing1pct_cryptobruj.py` — re-validación con sizing 1% oficial (4 números + MC).
- `robots/cryptobruj_grid_regimen.pine` — robot TradingView (visual + alertas).
- `robots/cryptobruj_grid_bot.py` — bot Python/ccxt para Bitunix (DRY_RUN, demo).
- `robots/paper_sim.py` — simulador de paper trading local (replay + live).
- `resultados/paper_sim_*_trades.csv` — operaciones del simulador.
- `transcript_estrategia_cryptobruj.txt` — transcripción de su vídeo (estaba en Downloads/).
- `resultados/btcusdt_grid_regimen_adx_contexto.md` — este documento.

---

## 6. Estado actual y siguientes pasos
**Dónde estamos:** validación TIS COMPLETA (fases 01-07 + fase 06 cerrada con walk-forward).
Fase 08 = demo. Tres caminos de demo disponibles, todos gratis:
- **paper_sim.py** (lo más fácil, sin TradingView ni claves): `python robots/paper_sim.py --days 180`
  (replay) o `--live` (en vivo cada hora). YA funciona.
- **TradingView Paper** (Paso A, visual): pegar el .pine, Strategy Tester + alertas.
- **Bitunix demo** manual con alertas del .pine.

Pendiente inmediato (Paso A):
1. Pegar el `.pine` en TradingView (símbolo BINANCE:BTCUSDT, 1H), Add to chart.
2. Leer Strategy Tester → Performance Summary.
3. Comparar fidelidad con el backtest oficial. **Deben cuadrar** (±): nº ops ~250-290 en todo
   el histórico, aciertos ~48-55%, Profit Factor ~2-3.5. NO cuadran (y se ignoran): Net Profit
   y Max Drawdown % (TradingView usa 27% equity por tramo, no el 1% de riesgo).
   Alarma si: ops en miles o <50, aciertos <35%, PF <1 → ajustar el Pine.

Después:
- Paso B: alertas al móvil + ejecutar en la demo de Bitunix 6 meses (lo que pide el plan).
- Registrar con `/diario-trading`, vigilar con `/vigia`.
- Si la ejecución real coincide con el backtest → real a 0.5% ($5/op), escalar a 1%.
- Opcional: terminar `manage()` del bot Python para demo autónomo.
- Opcional ETH: ya pasa 4/4; se puede añadir como segundo mercado del mismo robot.

**Conclusión de una línea:** de todo el canal Cryptobruj, la única pieza con ventaja real y
validada es su grid + el filtro de régimen que no enseña (ADX<25, solo largos) — probada,
dimensionada y programada; falta solo correrla en demo antes de dinero real.
