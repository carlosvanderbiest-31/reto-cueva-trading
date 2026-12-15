# FICHA · QQQ · RSI(2) reversión SIN MA200, con stop 2×ATR (opción A)

Regla: Compro QQQ cuando el RSI(2) cierra por debajo de 10; entro al open del día siguiente.
Salgo al open del día siguiente cuando el cierre supera su media de 5 días (MA5).
Stop: entrada − 2×ATR(14). Horario: diario, solo largos.
Por qué funcionaría: propuesta (confírmala). Caídas bruscas de corto plazo en un índice líquido
se exageran; los compradores vuelven y el precio revierte en 2–5 días (reversión a la media).

## Fase 01 · Hipótesis · CRITERIO
Agente / skill: hipotesis
Qué se hizo: variante de la familia Connors RSI2 en QQQ, QUITANDO el filtro MA200 y AÑADIENDO
stop 2×ATR. Distinta de qqq_rsi2.md (que lleva MA200 y no lleva stop): cambia el comportamiento
(compra caídas aunque no haya tendencia) y el riesgo. Núcleo elegido por la cueva a pedido del trader.
Resultado: regla con activo, entrada, salida y stop medibles; por qué propuesto.
Supuestos: RSI(2) Wilder; ATR(14) Wilder; MA5 simple; costes ETF 0,02%/lado (supuesto).
Veredicto: APRUEBA
Siguiente paso: medir en datos (fase 02).

## Fase 02 · AED · CRITERIO + DATOS
Agente / skill: aed
Qué se hizo: retorno forward cierre→cierre tras RSI(2)<10 vs cualquier día, horizonte declarado
H=5, solo el 70% más antiguo de QQQ norgate D1 (hasta 2018-07-10). Casos sin solaparse. Placebo
1.000 sorteos semilla 42. Código: codigo/qqq_rsi2_stop.py.
Resultado: casos 259. Ventaja H=5 = +0,340% (señal +0,505% vs base +0,165%). Contexto: H=1
+0,226%, H=3 +0,237%. Placebo p=0,053. Años positivos 14/19.
Supuestos: costes 0,02%/lado; H=5 declarado antes de medir.
Veredicto: NO APRUEBA (3/4 — falla el placebo: p=0,053 ≥ 0,05; el azar lo iguala el 5,3% de las veces).
Siguiente paso: la idea cae; volver a fase 01 con una idea nueva.

## Fase 03 · Reglas · MOTOR
Agente / skill: reglas
Qué se hizo: pseudocódigo (abajo).
Veredicto: ANULADA (la fase 02 dio NO APRUEBA).

## Fase 04 · Backtest · MOTOR (informativo, ANULADA)
Agente / skill: validador-4de4 · codigo/qqq_rsi2_stop.py
Qué se hizo: backtest 1% riesgo, costes 0,02%/lado, 70/30 sobre QQQ norgate D1, corte 2018-07-10.
Resultado: DENTRO 270 ops, PF 1,46, caída 5,3%, PFsinMejor 1,44 → 4/4.
FUERA 110 ops, PF 1,27, caída 3,8%, PFsinMejor 1,20, acierto 64% → 3/4 (PF 1,27 < 1,30).
Además el 30% de QQQ ya fue visto por la familia RSI2/IBS: no es examen limpio.
Veredicto: ANULADA (la fase 02 dio NO APRUEBA). De haber contado, también caía (3/4).

---
PSEUDOCÓDIGO · qqq_rsi2_stop
  RSI2[t] = RSI Wilder de 2 sobre el cierre ; ATR[t] = media Wilder 14 del True Range
  MA5[t] = media simple de 5 cierres
  SI no hay posición Y RSI2[t] < 10:
      entrada = open[t+1] ; stop = entrada - 2*ATR[t]
      tamaño tal que pérdida al stop = 1% de la cuenta
  SI hay posición (desde t+1):
      SI low[k] <= stop: cerrar a stop
      SINO SI close[k] > MA5[k]: cerrar a open[k+1]
  Costes: 0,02% por lado en entrada y salida. Una posición a la vez. Solo largos.
