# FICHA · SPY · reversión por gap bajista (idea C)

Regla: Compro SPY cuando abre ≤ −1% bajo el cierre del día previo Y el cierre previo está sobre
su MA200; entro al open de ese día. Salgo a los 3 días (al cierre). Stop: entrada − 1,5×ATR(14).
Horario: diario, solo largos.
Por qué funcionaría: propuesta (confírmala). Un gap bajista en tendencia alcista sería una
sobrerreacción de apertura que rebota en pocos días (reversión a la media).

## Fase 01 · Hipótesis · CRITERIO
Agente / skill: hipotesis
Qué se hizo: idea C del menú — reversión por gap −1% en SPY con filtro MA200, salida 3 días, stop 1,5×ATR.
Resultado: regla completa con activo, entrada, salida y stop.
Supuestos: ATR(14) Wilder; MA200 simple; costes ETF/índice 0,02%/lado (supuesto).
Veredicto: APRUEBA
Siguiente paso: medir en datos (fase 02).

## Fase 02 · AED · CRITERIO + DATOS
Agente / skill: aed · codigo/ideas_abc.py
Qué se hizo: retorno open→close a 3 días tras un gap ≤−1% con cierre previo>MA200 vs cualquier día,
70% más antiguo de SPY norgate D1 (hasta 2016-09-06). Casos sin solaparse. Placebo 1.000 semilla 42.
Resultado: casos 85. Ventaja H=3 = +0,071% (señal +0,113% vs base +0,042%). Placebo p=0,363.
Años positivos 5/9.
Supuestos: costes 0,02%/lado; H=3 declarado antes de medir; entrada al open del día del gap.
Veredicto: NO APRUEBA (3/4 — falla placebo p=0,363: el azar iguala la ventaja).
Siguiente paso: la idea cae; además el backtest fuera de muestra confirma (PF 1,03, 2/4).

## Fase 03 · Reglas · MOTOR
Veredicto: ANULADA (la fase 02 dio NO APRUEBA).

## Fase 04 · Backtest · MOTOR (informativo, ANULADA)
Agente / skill: codigo/ideas_abc.py · 1% riesgo, costes 0,02%/lado, 70/30, corte 2016-09-06.
Resultado: DENTRO 88 ops, PF 1,25, caída 5,7%, PFsinMejor 1,17 → 3/4.
FUERA 64 ops, PF 1,03, caída 6,6%, PFsinMejor 0,97, acierto 48% → 2/4.
Veredicto: ANULADA (la fase 02 dio NO APRUEBA).
