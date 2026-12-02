# FICHA · Grid de rango en régimen lateral (idea Cryptobruj) BTC 1H
Regla: Compro BTCUSDT escalando en 3 soportes del rango de las últimas 100 velas (1/3 cada toque) SOLO cuando ADX(14) < 25 (mercado lateral). Cierro 1/3 en cada una de las 3 resistencias del rango. Tras el 1er take-profit muevo el stop a breakeven (precio medio). Stop inicial: por debajo del 3er soporte menos 10% del rango. Horario: 24/7 (cripto). Solo largos.
Por qué funcionaría: es la estrategia que Cryptobruj enseña ("dibuja 3 soportes y 3 resistencias, entra en soportes, sal en resistencias") PERO con el filtro de régimen que él aplica a ojo y no verbaliza. Un grid de rango explota la reversión a la media dentro de un canal; en tendencia fuerte se hace trizas. El ADX bajo aísla justo los tramos laterales donde el mecanismo existe. La ventaja es estructural (micro-estructura de rango), no conductual.

## Fase 01 · Hipótesis · CRITERIO
Agente / skill: manual del agente hipotesis + skill escritor-hipotesis
Qué se hizo: Se transcribió la regla real del vídeo "Mi estrategia en 1 minuto" de Cryptobruj y se estructuró como hipótesis completa, añadiendo el filtro de régimen como variable clave a testear.
Resultado: Regla definida. Activo: BTCUSDT (y ETHUSDT de control). Temporalidad: 1H. Entrada escalada en 3 soportes del rango de 100 velas. Salida escalada en 3 resistencias. Filtro: ADX(14)<25. Stop a breakeven tras TP1. Solo largos.
Supuestos: (1) Rango = min(low) y max(high) de las 100 velas previas. (2) Soportes en lo+0.15R / +0.075R / lo; resistencias simétricas. (3) ADX(14) estándar. (4) 1/3 de posición por tramo. (5) 1 episodio a la vez, sin solape.
Veredicto: APRUEBA
Siguiente paso: Fase 02 · AED — ¿el edge es estructural o ruido? Separar por régimen.

## Fase 02 · AED · CRITERIO + DATOS
Agente / skill: backtest propio (datos/BTCUSDT_1h.csv, 80.456 velas 2017-2026)
Qué se hizo: Se comparó el grid SIN filtro vs CON filtro de régimen, para ver si la ventaja vive en un régimen concreto (equivale a la pregunta AED: ¿estructura o ruido?).
Resultado: SIN filtro el grid es beta larga sin ventaja (PF 1.49 OOS, pierde vs buy&hold, maxDD -50%). CON filtro ADX<25 el edge aparece y es nítido (PF 3.38 OOS, maxDD -16%). El long+short SIN filtro se arruina (-98%). El edge NO es ruido: es régimen-dependiente y el ADX lo captura.
Supuestos: Partición in-sample 2017-2022 / out-of-sample 2023-2026. Costes taker 0.05%/lado.
Veredicto: APRUEBA
Siguiente paso: Fase 03 · Reglas (pseudocódigo ya abajo) → Fase 04 backtest 4 números.

## Fase 03 · Reglas · MOTOR
Agente / skill: manual del agente reglas (código: backtest_cryptobruj_grid.py)
Qué se hizo: Se convirtió la regla en pseudocódigo con motor por episodios: 3 entradas escaladas, 3 TP de 1/3, stop→breakeven tras TP1, salida por ruptura de rango. Convención intrabar conservadora (stop antes que TP).
Resultado: Pseudocódigo sin ambigüedad (abajo). Estados: FLAT → EN_RANGO (con 1-3 tramos) → cerrado.
Supuestos: (1) Entrada al tocar el soporte con el low. (2) TP al tocar la resistencia con el high. (3) Si en una vela coinciden stop y TP, gana el stop. (4) Ruptura de rango (cierre bajo el stop inicial antes del 1er TP) = cierre total a mercado. (5) Horizonte máximo por episodio 600 velas.
Veredicto: APRUEBA
Siguiente paso: Fase 04 · Backtest con los 4 números fuera de muestra.

## Fase 04 · Backtest · MOTOR
Agente / skill: backtest propio con sizing 1% oficial (código: sizing1pct_cryptobruj.py)
Qué se hizo: rehecha el 2026-11-28 (antes: medida notional-1x daba BTC 4/4 pero ETH 3/4 por caída). Re-medido con el estándar oficial de la cueva: riesgo fijo 1% al stop, caída sobre la curva de equity. R-múltiplo por episodio = retorno neto / riesgo planificado. Fuera de muestra desde 2023-01-01, con costes. Sin optimizar.
Resultado (OOS, 1% riesgo): BTC → PF 3.60 · 121 ops · caída máxima 7.8% · FB-sin-mejor 3.53 · WR 52.9% · R medio 1.41. ETH → PF 2.98 · 111 ops · caída 8.7% · FB-sin-mejor 2.91 · WR 49.5% · R medio 1.14. Ambos superan buy&hold.
Supuestos: Costes taker Binance 0.05%/lado. Riesgo 1% del capital por episodio; un stop completo = -1R = -1%. El grid escalado (3 entradas) se dimensiona para que, si el precio va de la entrada media planificada al stop inicial, se pierda 1%.
Veredicto: APRUEBA — BTC 4/4 y ETH 4/4.
Siguiente paso: Fase 05 (meseta) y Fase 06 (robustez) — hechas abajo.

## Fase 05 · Optimización · MOTOR
Agente / skill: manual skill optimizar (código: plateau_cryptobruj.py)
Qué se hizo: Barrido de umbral ADX (20,22,25,28,30) × lookback (60,80,100,120,150) en OOS, 2 activos = 50 combinaciones.
Resultado: MESETA, no pico. Las 50 combinaciones dan PF entre 2.35 y 3.40 y WR 43-56%. ADX<25/lb100 está en el centro de la meseta. Cambiar los parámetros a vecinos no rompe la ventaja (mejor-peor vecino muy por debajo del 30% anti-precipicio).
Supuestos: Mismos costes y partición OOS. Umbral ADX<25 fijado a priori (libro de texto), no buscado.
Veredicto: APRUEBA
Siguiente paso: Fase 06 · Robustez.

## Fase 06 · Robustez · MOTOR
Agente / skill: manual skill robustez (código: fase06_cryptobruj.py + fase06b_walkforward.py + estrés de costes)
Qué se hizo: (a) Estrés de comisiones ×1/×2/×4/×8. (b) Monte Carlo 10.000 remuestreos del orden de operaciones. (c) Desglose por año natural 2017-2026. (d) Consistencia semestral OOS. (e) Walk-forward rodante (train 12m / test 6m / paso 6m, 16 ventanas).
Resultado (con sizing 1% oficial): BTC → Monte Carlo caída mediana -6.7%, peor 5% -10.9% (PASA <25%); CERO años perdedores en 10 años; costes ×2 PF 2.91, ×4 PF 2.20; walk-forward WFE mediana 0.86, PF_oos mediana 3.87, 16/16 ventanas con PF>1.3 (100%). ETH → Monte Carlo peor 5% -12.4% (PASA); solo 2022 ligeramente negativo; walk-forward WFE 0.95, 15/16 ventanas (94%). Las ventanas flojas = 2022-H1 (inicio del crack).
Supuestos: rehecha el 2026-12-02: se añadió el walk-forward rodante (antes faltaba; parcial por semestres). Funding aproximado vía multiplicador de comisión. Monte Carlo = bootstrap de R-múltiplos (i.i.d.). Walk-forward con parámetros fijos (mide persistencia, no sobreajuste de optimización).
Veredicto: APRUEBA — BTC y ETH pasan Monte Carlo, costes, años y walk-forward.
Siguiente paso: Fase 07 sizing (traducción a Bitunix) y Fase 08 robot.

## Fase 07 · Tamaño y riesgo · CRITERIO
Agente / skill: sizing (manual; cálculo en sizing1pct_cryptobruj.py). Riesgo tomado de MI_PLAN.md.
Qué se hizo: Se tradujo el 1% de riesgo a tamaño de posición en Bitunix para el grid de 3 tramos, con capital $1.000.
Resultado: Riesgo $10 por episodio, repartido en 3 tramos de ~$3.33. Tamaño dinámico: notional = $10 / risk_frac del rango. Apalancamiento resultante BTC ~0.82x (máx ~1.4x), ETH ~0.55x (máx ~0.9x): prácticamente al contado, liquidación muy lejana. Caída máxima del backtest al 1% = -7.8% (BTC) / -8.7% (ETH), por debajo del 20% del plan → PASA el filtro de la fase 04. Límites del plan: semanal -4% ($40), mensual -9% ($90), interruptor -15% ($150).
Supuestos: 1 episodio a la vez (sin posiciones solapadas). Demo primero; real a 0.5% ($5) las primeras 50 ops; escalar a 1% un escalón cada 20 ops. AVISOS de encaje con MI_PLAN.md: (1) tu plan prefiere COMPRAR FUERZA (momentum/rupturas); esta estrategia compra DEBILIDAD en soportes (reversión a la media) — estilo opuesto. (2) Es 1H, no el swing 4H del contrato (aunque mantiene ~9 días, duración de swing). (3) Hace ~30 ops/año vs las ~8.9 esperadas. Son decisiones tuyas: la estrategia está validada, pero contradice tu identidad declarada.
Veredicto: APRUEBA (riesgo compatible con el plan) · con los 3 avisos de estilo para que decidas.
Siguiente paso: Fase 08 · robot en demo (Pine Script + bot Python) y seguimiento.

## Fase 08 · Puesta en marcha · DOCUMENTACIÓN
Agente / skill: manual del agente programador (Pine + Python/ccxt) + simulador propio
Qué se hizo: Se programó (a) estrategia Pine Script para TradingView (backtest visual + alertas), (b) bot Python/ccxt para Bitunix (DRY_RUN), y (c) simulador de paper trading local (paper_sim.py) gratis y sin claves ni TradingView. Sin look-ahead.
Resultado: robots/cryptobruj_grid_regimen.pine · robots/cryptobruj_grid_bot.py · robots/paper_sim.py. Paper sim replay 180 días: BTC +10% (23 ops, DD -8.8%), ETH +20% (18 ops, DD -6.6%). Uso: `python robots/paper_sim.py --days 180` (replay) o `--live`. ccxt aún no trae 'bitunix' → usar bitget/bingx/okx de puente o actualizar ccxt.
Supuestos: El código NO valida la regla (ya validada 04-06); ejecuta. Demo 6 meses antes de real. Claves API solo en datos/.env (ignorado por git).
Veredicto: COMPILA (pendiente demo 6 meses con seguimiento /diario-trading y /vigia).
Siguiente paso: Correr en demo; si la ejecución coincide con el backtest, pasar a real a 0.5%.

```
DATOS: velas de BTCUSDT en 1H. Solo largos. 1 episodio de rango a la vez.
Estado inicial: FLAT.

PRECÁLCULO cada vela i:
  RANGO: lo = min(low[i-100..i-1]) ; hi = max(high[i-100..i-1]) ; R = hi - lo
  SOPORTES:     S1 = lo + 0.15R ; S2 = lo + 0.075R ; S3 = lo
  RESISTENCIAS: R1 = hi - 0.15R ; R2 = hi - 0.075R ; R3 = hi
  SL_INICIAL = S3 - 0.10R
  ADX = ADX(14) al cierre de i-1 (sin look-ahead)

ABRIR EPISODIO (estado FLAT):
  SOLO si ADX < 25 (mercado lateral). Si no, no hago nada.
  FILTRO R:B: (R1 - S1) / (S1 - SL_INICIAL) debe ser >= 1.5, si no, descarto el rango.

DENTRO DEL EPISODIO, cada vela (primero STOP, luego entradas, luego TP):
  1. RUPTURA: si aún no hubo ningún TP y el cierre < SL_INICIAL -> cierro todo a mercado. FIN.
  2. STOP: precio_medio = media de las entradas ejecutadas.
     SL_vigente = precio_medio si ya hubo >=1 TP (breakeven), si no SL_INICIAL.
     si low <= SL_vigente -> cierro la parte abierta a SL_vigente. FIN.
  3. ENTRADAS: por cada soporte Sk aún no ejecutado, si low <= Sk -> compro 1/3. (máx 3)
  4. TP: por cada resistencia Rk aún no tocada en orden, si high >= Rk -> vendo 1/3.
         al 3er TP -> episodio cerrado. FIN.
  Si pasan 600 velas -> cierro el resto al cierre. FIN.
```
