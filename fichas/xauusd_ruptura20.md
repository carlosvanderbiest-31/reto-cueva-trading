# FICHA · XAUUSD (oro) · ruptura de 20 días (idea B)

Regla: Compro oro cuando el cierre supera el máximo de las 20 velas previas; entro al open del
día siguiente. Salgo al open del día siguiente cuando el cierre cae bajo su MA20. Stop: entrada −
2×ATR(14). Horario: diario, solo largos.
Por qué funcionaría: propuesta (confírmala). Familia seguimiento de tendencia: una ruptura de
máximos arrancaría una tendencia que continúa (momentum).

## Fase 01 · Hipótesis · CRITERIO
Agente / skill: hipotesis
Qué se hizo: idea B del menú — ruptura de 20 días en XAUUSD con stop 2×ATR y salida por MA20.
Resultado: regla completa con activo, entrada, salida y stop.
Supuestos: ATR(14) Wilder; MA20/máximo20 estándar; costes metal 0,02%/lado (supuesto).
Veredicto: APRUEBA
Siguiente paso: medir en datos (fase 02).

## Fase 02 · AED · CRITERIO + DATOS
Agente / skill: aed · codigo/ideas_abc.py
Qué se hizo: retorno forward cierre→cierre a H=20 tras la ruptura vs cualquier día, 70% más
antiguo de XAUUSD darwinex D1 (hasta 2018-01-22). Casos sin solaparse. Placebo 1.000 semilla 42.
Resultado: casos 115. Ventaja H=20 = +0,137% (señal +0,767% vs base +0,630%). Placebo p=0,386.
Años positivos 7/15.
Supuestos: costes 0,02%/lado; H=20 declarado antes de medir.
Veredicto: NO APRUEBA (2/4 — falla placebo p=0,386 y años 7/15: la ruptura no predice más
subida que un día al azar).
Siguiente paso: la idea cae en fase 02. El backtest (abajo) se ve bien, pero el "beneficio" viene
del régimen tendencial del oro + stop, no de una ventaja de la señal; por el método, se descarta.

## Fase 03 · Reglas · MOTOR
Veredicto: ANULADA (la fase 02 dio NO APRUEBA).

## Fase 04 · Backtest · MOTOR (informativo, ANULADA)
Agente / skill: codigo/ideas_abc.py · 1% riesgo, costes 0,02%/lado, 70/30, corte 2018-01-22.
Resultado: DENTRO 101 ops, PF 1,78, caída 4,7%, PFsinMejor 1,56 → 4/4.
FUERA 43 ops, PF 2,49, caída 2,6%, PFsinMejor 2,07, acierto 44% → 4/4.
Veredicto: ANULADA (la fase 02 dio NO APRUEBA; no se valida una regla que no pasó la 02).
