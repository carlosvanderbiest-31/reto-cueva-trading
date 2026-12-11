FICHA · Cesta TSMOM (trend-following largo/corto diversificado)

Regla: En una cesta (BTC, ETH, GLD oro, SLV plata, SPY, QQQ, IBB, MTUM), por cada activo me pongo LARGO si
su retorno de los últimos 100 días es positivo y CORTO si es negativo. Salgo/giro cuando el signo cambia.
Stop: no hay stop fijo; el giro de tendencia es la salida, y cada activo se escala a una volatilidad objetivo.
Horario: diario (cierre).
Por qué funcionaría: las tendencias se alimentan de flujos lentos; seguirlas en una cesta diversificada
captura las caídas largas (quien va corto en el activo que baja gana). (Moskowitz, Ooi y Pedersen, 2012)

## Fase 01 · Hipótesis · director
Agente / skill: director
Qué se hizo: hipótesis de momentum de serie temporal (TSMOM) largo/corto en cesta, para aprovechar bajistas.
Resultado: hipótesis sólida y documentada; mercado = cesta multiactivo; horizonte = semanas/meses.
Supuestos: señal = signo del retorno de 100 días; cesta = promedio de activos; riesgo igualado por volatilidad.
Veredicto: APRUEBA.
Siguiente paso: backtest con costes, 70/30.

## Fase 04 · Backtest · codigo/tsmom_cesta.py
Agente / skill: validador (motor propio de cartera)
Qué se hizo: TSMOM L=100d, vol objetivo 20%/activo, coste 0.15%/cambio, cesta = promedio, split 70/30.
Datos: GLD/SLV/SPY/QQQ/IBB/MTUM diarios Yahoo + BTC/ETH resampleados a diario. Periodo 2000-2026.
Resultado (FUERA DE MUESTRA): CAGR 5.96%, Sharpe 0.41, caída −36.7%, años+ 71%. Episodios bajistas:
2018Q4 cesta +17.5% vs SPY −13.5%; 2022 cesta +5.0% vs SPY −18.2%; Crash 2020 cesta −28.3% vs SPY −33.4%.
4 números: FB=0.98, ops=2083, caída −36.7%, FB sin mejor 0.94 → 1/4.
Supuestos: rebalanceo diario; posición de ayer aplicada al retorno de hoy; coste por cambio de exposición.
Veredicto: NO APRUEBA (1/4). PERO el mecanismo funciona: capturó los bajistas LENTOS (2018, 2022). Falla por
whipsaw diario (2083 microoperaciones, FB≈1), caída de cartera muy alta (−37%, cripto domina) y porque una
tendencia de 100 días es lenta para crashes rápidos (2020).
Siguiente paso: versión con rebalanceo semanal/mensual (menos whipsaw), objetivo de volatilidad de CARTERA
(capar caída al 15-20%) y quizá una tendencia más rápida para crashes; validar cada cambio fuera de muestra.

Archivos: codigo/tsmom_cesta.py · resultados/tsmom_cesta.txt
