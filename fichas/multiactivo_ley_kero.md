# FICHA · Ley Kero (retorno al nivel del cruce de EMAs)

Regla: Marco el nivel = precio del cruce cuando la EMA 9 cruza a la EMA 20 (en cualquier
sentido). La Ley Kero dice que el precio VUELVE a tocar ese nivel dentro de ~20 velas.
Salida/stop: no aplica en fase 02 (se mide el comportamiento, no una operación).
Horario: velas diarias (D1), cierre de vela.
Por qué funcionaría: propuesta (confírmala). Tras el cruce el precio dejó una zona poco
negociada y los creadores de mercado la rellenan, así que el precio regresa al nivel.

## Fase 01 · Hipótesis · CRITERIO
Agente / skill: hipotesis
Qué se hizo: se concretó la idea de la comunidad (J. Navarrete / D. Quero) en un
comportamiento medible: "toque del nivel del cruce 9×20 dentro de 20 velas". Núcleo
(par, nivel, horizonte) elegido por la cueva a pedido del trader.
Resultado: regla con activo, evento, nivel y horizonte medibles; por qué, propuesto.
Supuestos: par 9×20 (intermedio estándar Ley Kero); horizonte 20 velas; nivel = close del cruce.
Veredicto: APRUEBA (es un comportamiento medible con un porqué escrito, pendiente de confirmar).
Siguiente paso: medir en datos (fase 02).

## Fase 02 · AED · CRITERIO + DATOS
Agente / skill: aed
Qué se hizo: en los 112 activos D1 (Norgate, Darwinex, Dukascopy), solo el 70% más antiguo,
se midió la tasa de TOQUE del nivel del cruce dentro de 20 velas y se comparó con un placebo:
1.000 sorteos (semilla 42) de la misma cantidad de velas al azar por las que el precio pasó.
Casos sin solaparse (se saltan 20 velas tras cada cruce). Código: codigo/ley_kero_aed.py.
Resultado: la tasa de toque del cruce es altísima (mediana ≈ 0,93) PERO la de un nivel al azar
es prácticamente igual. Ventaja mediana sobre el azar = +0,0005 (cero). p del placebo mediana =
0,63 (hace falta < 0,05). Solo 2 de 112 activos dan 4/4 (UNG, XOP) con p 0,045–0,047, justo
bajo el umbral; con 112 pruebas el azar ya produce ~5–6 así, o sea que 2 es menos que la
casualidad. Tabla completa en resultados/ley_kero_aed.csv.
También en 5 cripto D1 (BTCUSDT, ETHUSDT, SOLUSDT, XRPUSDT, BCHUSDT, desde datos/): 0 aprueban;
BTC edge +0,0017 placebo p=0,91; XRP/BCH 3/4 pero fallan placebo (p≈0,42). Mismo resultado que el resto.
Supuestos: costes no aplican a una tasa de toque (se mide comportamiento, no operación);
horizonte 20 velas e indicadores estándar (EMA ewm, span). Ideas probadas sobre estos CSV: varias.
Veredicto: NO APRUEBA (falla ventaja, placebo y años: no supera al azar).
Siguiente paso: la idea cae; volver a fase 01 con una idea nueva (otro comportamiento).

## Fase 02b · AED versión EXIGENTE · CRITERIO + DATOS
Agente / skill: aed · codigo/ley_kero_exigente_aed.py
Qué se hizo: prueba fiel a Navarrete sobre los 117 activos (112 D1 + 5 cripto), 70% antiguo.
El precio debe PRIMERO alejarse ≥1×ATR(14) del nivel del cruce (en ≤10 velas) y LUEGO se mide
si vuelve a tocarlo dentro de 20 velas, contra un placebo de niveles al azar que también se
alejaron 1×ATR. Resultado en resultados/ley_kero_exigente.csv.
Resultado: tasa de regreso ~0,60–0,75 en todos los activos, IGUAL vengan del cruce o del azar.
Edge mediano sobre el azar = −0,003 (cero). p placebo mediano = 0,58. BTC 3/4 (edge +0,034,
placebo p=0,42, falla). Solo 2 de 117 dan 4/4 (XRP, XTIUSD), menos que los ~6 que da el azar
por puro multiple-testing al 5%.
Supuestos: alejamiento 1×ATR en 10 velas, regreso en 20, declarados antes de medir.
Veredicto: NO APRUEBA (el nivel del cruce no es más imán que un nivel al azar que se alejó igual).
Siguiente paso: idea definitivamente descartada en ambas versiones (simple y exigente).

## Fases 03 a 08 · ANULADAS (la fase 02 dio NO APRUEBA)
