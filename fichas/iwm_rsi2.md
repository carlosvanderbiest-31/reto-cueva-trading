# FICHA · IWM · RSI(2) reversión (idea A)

Estado: CANDIDATA DE PORTAFOLIO (no validada individual: fase 06 en 3/4). Ver portafolio/candidatas.md.

Regla: Compro IWM cuando el RSI(2) cierra < 10 Y el cierre está sobre su MA200; entro al open
del día siguiente. Salgo al open del día siguiente cuando el cierre supera su MA5.
Stop: entrada − 2×ATR(14) (elegido por la cueva a pedido del trader). Horario: diario, solo largos.
Por qué funcionaría: propuesta (confírmala). Caídas bruscas de corto plazo en un índice líquido
(Russell 2000) se exageran; en tendencia alcista (precio>MA200) el precio revierte en 2–5 días.
Es el patrón Connors RSI2 probado en un activo distinto a QQQ → examen limpio.

## Fase 01 · Hipótesis · CRITERIO
Agente / skill: hipotesis
Qué se hizo: idea A del menú — RSI(2) reversión en IWM con filtro MA200.
Resultado: regla con activo, entrada, salida y filtro medibles; falta stop. Por qué propuesto.
Supuestos: RSI(2) Wilder; MA200/MA5 simples; costes ETF 0,02%/lado (supuesto).
Veredicto: APRUEBA
Siguiente paso: medir en datos (fase 02).

## Fase 02 · AED · CRITERIO + DATOS
Agente / skill: aed · codigo/ideas_abc.py
Qué se hizo: retorno forward cierre→cierre a H=5 tras RSI(2)<10 y close>MA200 vs cualquier día,
70% más antiguo de IWM norgate D1 (hasta 2018-11-16). Casos sin solaparse. Placebo 1.000 semilla 42.
Resultado: casos 145. Ventaja H=5 = +0,457% (señal +0,613% vs base +0,156%). Placebo p=0,031.
Años positivos 11/15.
Supuestos: costes 0,02%/lado; H=5 declarado antes de medir.
Veredicto: APRUEBA (4/4 — casos, ventaja, placebo <0,05 y años).
Siguiente paso: escribir reglas CON STOP (fase 03); el método exige stop para el tamaño.

## Fase 03 · Reglas · MOTOR
Agente / skill: reglas · codigo/iwm_rsi2.py
Qué se hizo: pseudocódigo completo con stop 2×ATR(14) (elegido por la cueva a pedido del trader).
Resultado: regla sin ambigüedad (abajo).
Supuestos: entrada al open[t+1]; stop intradía primero si coincide con la salida; una posición a
la vez; calentamiento 200 velas; costes 0,02%/lado.
Veredicto: APRUEBA
Siguiente paso: backtest fuera de muestra (fase 04).

## Fase 04 · Backtest · MOTOR
Agente / skill: validador-4de4 · codigo/iwm_rsi2.py
Qué se hizo: backtest 1% de riesgo al stop, costes 0,02%/lado, 70/30 sobre IWM norgate D1, corte 2018-11-16.
Resultado: DENTRO 155 ops, PF 1,49, caída 4,2%, PFsinMejor 1,43, acierto 71% → 4/4.
FUERA 61 ops, PF 1,68, caída 2,4%, PFsinMejor 1,57, acierto 70% → 4/4.
Supuestos: stop 2×ATR; 1% riesgo; costes 0,02%/lado.
Veredicto: APRUEBA (4/4 fuera de muestra).
Nota: parámetros originales RSI<10/MA5; la fase 05 los movió al centro de meseta RSI<7/MA8;
con esos, la fase 04 sigue 4/4 (dentro PF 1,75, fuera PF 1,65, 44 ops, caída 3,4%).
Siguiente paso: fase 05 y 06.

## Fase 05 · Optimización · MOTOR
Agente / skill: optimizar · codigo/iwm_rsi2_optimizar.py · mapa resultados/iwm_rsi2_meseta.png
Qué se hizo: rejilla de 35 combinaciones (umbral RSI {5,7,10,13,15,20,25} × media salida {2,3,5,8,10}),
solo dentro de muestra, FB por combinación. Mapa de calor guardado.
Resultado: superficie sana (33/35 casillas con FB>1,2). Con los parámetros declarados (RSI<10/MA5)
un vecino cae a FB 1,26 (<1,3): RSI10 está en el borde, es PICO. Se reubicó al centro de la meseta
más amplia, RSI<7/MA8 (8 vecinos entre 1,49 y 1,93, todos ≥1,3) y se comprobó una sola vez el
fuera de muestra: 4/4 (PF 1,65, 44 ops, caída 3,4%, PFsinMejor 1,54).
Supuestos: costes 0,02%/lado; umbrales de meseta provisionales del Reto.
Veredicto: APRUEBA (meseta en RSI<7/MA8, y 4 números 4/4 fuera de muestra).
Siguiente paso: robustez (fase 06).

## Fase 06 · Robustez · MOTOR
Agente / skill: robustez · codigo/iwm_rsi2_robustez.py · gráficas resultados/iwm_rsi2_robustez.png
Qué se hizo: 4 pruebas sobre los parámetros de la fase 05 (RSI<7/MA8), semilla 42.
Resultado: a) costes ×2 FB 1,59 (≥1,1) ✓ · b) Monte Carlo del orden caída p95 4,7% (<30%) ✓ ·
c) remuestreo FB p5 0,93 (>1) ✗ · d) años: ganan 72%, sin mejor año FB 1,61 (>1) ✓.
Supuestos: costes 0,02%/lado (×2 = 0,04%); umbrales provisionales del Reto. La prueba c usa las
44 operaciones fuera de muestra.
Veredicto: NO APRUEBA (3/4 — falla el remuestreo: con solo 44 operaciones fuera de muestra, en el
5% peor el FB baja a 0,93; muestra demasiado fina para certeza del 95%, no debilidad de la ventaja).
Siguiente paso: no está validada. Opciones legítimas: más datos fuera de muestra (más años o la
misma regla en otro activo hermano para sumar operaciones), o mantenerla como candidata de
portafolio, nunca bajar el umbral. No se hace la fase 07 hasta pasar la 06.

---
PSEUDOCÓDIGO · iwm_rsi2
  RSI2[t] = RSI Wilder de 2 sobre el cierre ; ATR[t] = media Wilder 14 del True Range
  MA200[t] = media simple 200 ; MAE[t] = media simple 8 (fase 05; original 5)
  SI no hay posición Y RSI2[t] < 7 Y close[t] > MA200[t]:   # umbral 7 (fase 05; original 10)
      entrada = open[t+1] ; stop = entrada - 2*ATR[t]
      tamaño tal que pérdida al stop = 1% de la cuenta
  SI hay posición (desde t+1):
      SI low[k] <= stop: cerrar a stop
      SINO SI close[k] > MAE[k]: cerrar a open[k+1]
  Costes 0,02% por lado. Una posición a la vez. Solo largos. Calentamiento 200 velas.
