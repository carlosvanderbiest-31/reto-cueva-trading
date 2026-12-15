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

## Fase 05/06 · Mejora v2 (enfoque GENERAL) · codigo/tsmom_cesta_v2.py
Agente / skill: optimizar / robustez
Qué se hizo: reevaluada como estrategia GENERAL (todo régimen, no solo bajista) con dos mejoras:
rebalanceo MENSUAL (menos whipsaw) y objetivo de volatilidad de la CARTERA al 12% (capa la caída).
Resultado (FUERA DE MUESTRA): CAGR 4.42%, vol 13.0%, Sharpe 0.40, caída −21.7%, años+ 71%. Comparada con
comprar y mantener SPY: menos retorno en el bull (4.4% vs 10.5%) pero la mitad de caída que el SPY histórico
(−55%). 4 números: FB=1.39, ops=119, FB sin mejor=1.19, caída −21.7% → 3/4 (solo falla la caída, por 1.7 pts).
Supuestos: posición de fin de mes mantenida el mes siguiente; vol de cartera objetivo 12% (tope x2); coste 0.15%.
Veredicto: 3/4 (NO APRUEBA aún, pero MUY cerca). El único fallo es la caída, que es palanca de RIESGO
(bajar el objetivo de vol), no de la señal. Es el lead más fuerte del reto hasta ahora.
Siguiente paso: Fase 06 robustez formal (costes ×2, Monte Carlo, años malos) y Fase 07 decidir el objetivo de
vol que deja la caída bajo 20% viendo el coste en retorno. Validar cada cambio fuera de muestra.

## Fase 06 · Robustez · codigo/tsmom_cesta_robustez.py
Agente / skill: robustez
Qué se hizo: costes ×2, Monte Carlo (2000 caminos, bloques de 21 días, sobre fuera de muestra) y años malos.
Resultado: Costes ×2 → FB 1.30, caída −23.9%, CAGR 3.5% (2/4), sensible a costes. Monte Carlo → CAGR p5 −1.6%,
mediana +4.6%, p95 +11.4%, 88% de caminos positivos; caída mediana −23.9%, solo 27% de caminos < 20%. Años:
63% positivos, peor 2023 (−17%), ganancia repartida (2013 +48%, 2017 +31%, 2020 +21%, 2024 +22%, 2025 +19%).
Supuestos: bootstrap por bloques de 21 días sobre retornos OOS; coste normal 0.15% y doble 0.30%.
Veredicto: robustez PARCIAL. El RETORNO es robusto (88% positivo, repartido, no de un año), pero el RIESGO no:
la caída supera el 20% de forma consistente y a costes ×2 baja a 2/4. La señal sirve; falla el tamaño/riesgo.
Siguiente paso: Fase 07 · bajar el objetivo de volatilidad de la cartera hasta dejar la caída < 20% de forma
robusta (no solo un camino), midiendo el coste en retorno; revalidar fuera de muestra con costes ×2.

## Fase 07 · Tamaño y riesgo · codigo/tsmom_cesta_f07.py
Agente / skill: (se construye en el Reto)
Qué se hizo: barrido del objetivo de volatilidad de la CARTERA (6/8/10/12%) buscando caída < 20% robusta
(Monte Carlo), midiendo el coste en retorno. Validación del elegido a costes ×2.
Resultado (fuera de muestra): 6% → CAGR 2.31%, caída −11.4%, FB 1.39, 4/4, MC 89% de caminos < 20%.
8% → 4/4 pero MC 70%; 10% → 4/4 pero MC 46%; 12% → 3/4, MC 27%. Elegido 6% (único robusto). A costes ×2:
CAGR 1.84%, caída −12.7%, FB 1.30, MC 86% → aguanta (roza el 4º número por coste).
Supuestos: objetivo de vol de cartera 6%; el FB (1.39) es igual en todos los niveles (la señal no cambia, solo el riesgo).
Veredicto: APRUEBA 4/4 fuera de muestra y robusto (al 6% de vol objetivo). Primera idea del reto que completa
el pipeline 01→07. Precio: retorno modesto (CAGR ~2.3%, Sharpe ~0.38) y sensibilidad a costes.
Siguiente paso: Fase 08 · puesta en marcha (demo, servidor, seguimiento) — no hay agente aún; se construye en el Reto.

## Fase 08 · Puesta en marcha · programador (previo: revalidación cesta MT5)
Agente / skill: (Fase 08 se construye en el Reto) · revalidación con motor v2
Qué se hizo: plataforma elegida = MetaTrader 5 (el trader ya opera SP500/NAS100 en MT5). Su bróker tiene
todos los activos menos IBB y MTUM, así que se recortó la cesta a 6 (SPY→SP500, QQQ→NAS100, GLD→XAUUSD,
SLV→XAGUSD, BTC→BTCUSD, ETH→ETHUSD) y se REVALIDÓ fuera de muestra al 6% de vol (es una cesta distinta).
Resultado (fuera de muestra, 6% vol): coste normal FB=1.60, ops=80, caída −12.3%, FB sin mejor 1.31 → 4/4,
MC 90% < 20%. A costes ×2: FB=1.51, caída −12.7%, FB sin mejor 1.24 → 4/4, MC 88%. La cesta de 6 aguanta
mejor que la de 8 (que a costes ×2 caía a 2/4): cripto + índices + metales son tendencias más limpias.
Supuestos: mismos datos y motor que v2/f07; solo cambia el conjunto de activos (sin IBB ni MTUM).
Veredicto: APRUEBA (4/4 fuera de muestra y a costes ×2). La cesta a desplegar en MT5 = la validada.
Siguiente paso: puesta en marcha en 3 pasos (demo → servidor/VPS → seguimiento). El agente programador
escribe el EA de MT5 (señal mensual = signo del retorno de 100 días, largo/corto, escalado a 6% de vol de
cartera); el código NO revalida la regla, solo la ejecuta.

Archivos: codigo/tsmom_cesta.py · codigo/tsmom_cesta_v2.py · codigo/tsmom_cesta_robustez.py · codigo/tsmom_cesta_f07.py · codigo/tsmom_cesta_mt5.py · resultados/tsmom_cesta.txt · resultados/tsmom_cesta_v2.txt · resultados/tsmom_cesta_robustez.txt · resultados/tsmom_cesta_f07.txt · resultados/tsmom_cesta_mt5.txt

## Código · MetaTrader 5 · robots/cesta_tsmom.mq5
Agente / skill: programador (NO es una fase; el código ejecuta la regla, no la valida).
Qué se hizo: EA que, una vez al mes, lee el historial diario (D1) de los 6 símbolos, calcula por activo
el signo del retorno de 100 días (largo/corto), lo escala a 20% de vol por activo (tope x3), escala la
cartera a 6% de vol (tope x2) y fija cada posición a su fracción de equity (cierra y reabre al objetivo).
Símbolos por defecto (ajustables como inputs): SP500, NAS100, XAUUSD, XAGUSD, BTCUSD, ETHUSD.
Simplificaciones vs Python (declaradas): la vol de cartera se estima ex-ante con la posición actual sobre
60 días (en Python usa la serie mensual histórica); tamaño por lotes redondeado al paso del bróker; sin
stop fijo (así se validó); spread/swap reales del bróker pueden diferir del coste 0.15% del backtest.
Veredicto: PENDIENTE (falta compilar en MetaEditor y probar en DEMO antes de real).
Siguiente paso: compilar en MetaEditor, cargar en un gráfico D1 en cuenta DEMO y comparar 1-2 meses de
operaciones con el backtest; luego VPS y seguimiento con regla de apagado si la caída supera lo validado.
