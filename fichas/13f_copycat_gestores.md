FICHA · Copiar 13F de gestores top (Druckenmiller, Soros)

Regla: Compro la acción cuando un gestor top revela una posición NUEVA y grande (>=1% de su cartera) en su
13F, el día de la publicación del filing. Salgo a 1/3/6 meses. Stop: no aplica (estudio de eventos).
Horario: diario, mercado US.
Por qué funcionaría (propuesta): los grandes inversores tienen información y criterio; seguir sus apuestas
nuevas debería anticipar subidas. (A validar: el 13F llega con ~45 días de retraso.)

## Fase 01 · Hipótesis · director
Agente / skill: director
Qué se hizo: hipótesis de "copycat 13F" — seguir las nuevas posiciones grandes de gestores top.
Resultado: hipótesis clara; mercado = acciones US; horizonte = 1-6 meses.
Supuestos: posición nueva = no estaba el trimestre anterior; grande = >=1% de la cartera.
Veredicto: APRUEBA (pasa a AED).
Siguiente paso: medir exceso sobre SPY con placebo.

## Fase 02 · AED · codigo/estudio_13f_aed.py
Agente / skill: aed · datos (SEC EDGAR 13F + OpenFIGI CUSIP->ticker + yfinance precios)
Qué se hizo: 162 posiciones nuevas >=1% de Druckenmiller (Duquesne) y Soros, 16 trimestres (2023-2026).
Exceso = retorno de la acción menos el del SPY en la MISMA ventana (controla la deriva). Placebo = picks
al azar (1000). Estabilidad por año.
Resultado: 148 eventos con ticker, 118 tickers. Exceso vs SPY: 1 mes +0.79% (42.6% positivos);
3 meses −0.45% (39.6%); 6 meses −0.70% (40.0%). Placebo a 3 meses 77.6%. Años a favor 3/4.
Supuestos: entrada al cierre del primer día de bolsa >= fecha del filing; coste no incluido (ya pierde en bruto);
algunos CUSIP mapean a bonos convertibles (ruido descartado por falta de precio).
Veredicto: NO APRUEBA (2/4). Copiar mecánicamente los 13F no bate al SPY: el exceso es negativo a 3-6 meses
y picks al azar ganan el 78% de las veces (placebo). El retraso de ~45 días y la falta de timing/coberturas lo
explican.
Siguiente paso: NO perseguir esta idea. El rastreador rastreo_13f.py queda como fuente de IDEAS (no estrategia
mecánica). Si se reintenta algún día: gestores de valor a largo plazo (12 meses+) y filtrar solo acción común.

Archivos: codigo/estudio_13f_aed.py · codigo/rastreo_13f.py · resultados/estudio_13f_aed.txt
