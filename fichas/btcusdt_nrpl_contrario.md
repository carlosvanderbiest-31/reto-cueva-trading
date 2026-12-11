FICHA · BTC NRPL contrario (comprar capitulación / vender euforia)

Regla: Compro BTC cuando el NRPL on-chain (beneficio realizado − pérdida realizada, en USD) está en
extremo BAJO (capitulación). Vendo/salgo cuando está en extremo muy ALTO (euforia). Stop: no aplica (AED
mide retornos forward, no opera con stop). Horario: diario, 24/7.
Por qué funcionaría: en capitulación las manos débiles venden a pérdida y el precio se pasa de frenada;
quien compra les da liquidez y cobra la prima. (propuesta del trader, de un video de bitcoinycriptos; la
métrica es nativa de Glassnode)

## Fase 01 · Hipótesis · director
Agente / skill: director
Qué se hizo: se formuló la hipótesis contraria por EXTREMOS (no por el signo): comprar el pánico, soltar la euforia.
Resultado: hipótesis escrita; mercado = BTC; horizonte = días/swing (no temporalidad baja).
Supuestos: NRPL diario como indicador; extremos vía z-score móvil.
Veredicto: APRUEBA (pasa a AED).
Siguiente paso: medir si hay ventaja estructural con datos reales.

## Fase 02 · AED · skill aed
Agente / skill: aed · datos (codigo/descargar_nrpl_bgeometrics.py)
Qué se hizo: NRPL diario de BGeometrics (bitcoin-data.com, GRATIS, 2022-12-11 a 2026-12-10, 1461 días).
Retornos forward H=10/20/30 netos de coste, placebo de 1000 sorteos, estabilidad por año. Señales probadas:
compra NRPL<0 (literal), compra extremo z≤−1, venta extremo z≥+1.5.
Resultado (H=20d, fuera de muestra de diseño): compra NRPL<0 → 3/4 (ventaja +0.76% pero placebo 22.6%);
compra z≤−1 → 2/4 (ventaja +4.35% pero solo 9 casos); venta z≥+1.5 → 1/4 (sin ventaja, el mercado siguió subiendo).
Supuestos: precio diario = cierre resampleado de BTCUSDT_1h; el NRPL del día se asume disponible al cierre;
z-score móvil de 180 días; coste 0.1%/lado.
Veredicto: NO APRUEBA. La ventaja de "comprar barato" no se distingue de la deriva alcista de BTC
(placebo 22.6%: comprar días al azar gana casi lo mismo). Los extremos apuntan bien (+4.3%) pero faltan
casos: 4 años gratis = casi un solo ciclo, sin suficientes capitulaciones.
Siguiente paso: conseguir 8-10 años de NRPL (fuente de pago o reconstruida) y repetir el AED por extremos.
Sin más historia no se puede confirmar ni descartar la versión por extremos.

Archivos: datos/btc_nrpl_bgeometrics.csv · codigo/descargar_nrpl_bgeometrics.py · codigo/btc_nrpl_aed.py ·
resultados/btc_nrpl_aed.txt · resultados/btc_nrpl_calidad.txt
Fuente de datos gratis (sin token): https://bitcoin-data.com/v1/  (endpoints: realized-profit, realized-loss, profit-loss)
