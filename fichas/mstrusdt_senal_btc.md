# FICHA · MSTR operado con señal EWMAC de BTC
Regla: Compro MSTR cuando EWMAC(32d,128d) de BTC pasa a positivo. Vendo/corto cuando EWMAC(32d,128d) de BTC pasa a negativo. Salgo cuando el EWMAC de BTC invierte. Stop: no definido (fase cerrada en 02). Horario: cierre diario.
Por qué funcionaría: BTC es el motor del mercado crypto; su señal EWMAC es más limpia que la de MSTR, que lleva ruido idiosincrático (deuda, eventos corporativos). Usar BTC como disparador y MSTR como activo operado capturaría la tendencia con la amplificación de MSTR.

## Fase 01 · Hipótesis · CRITERIO
Agente / skill: escritor-hipotesis (manual)
Qué se hizo: formulación de la regla con activo (MSTR), disparador (EWMAC de BTC), salida (reversión de señal BTC) y mecanismo económico.
Resultado: hipótesis estructurada — activo MSTR, señal BTC EWMAC(32,128), entrada en cruce a positivo, salida en cruce a negativo.
Supuestos: EWMAC calculado con span=32 y span=128 (Carver estándar, adjust=False); datos CSV mstr_btc_daily.csv.
Veredicto: APRUEBA
Siguiente paso: AED — medir si la señal EWMAC de BTC predice el movimiento de MSTR mejor que la señal propia de MSTR.

## Fase 02 · AED · CRITERIO + DATOS
Agente / skill: skill aed
Qué se hizo: carga de mstr_btc_daily.csv; corte 70% in-sample (2020-01-02 a 2024-10-08, ~1200 días); cálculo de EWMAC(32,128) sobre BTC; backtest de MSTR usando señal de BTC; comparación con benchmark (EWMAC propio de MSTR) y con buy-and-hold MSTR.
Resultado:
  Backtest IS — señal BTC → MSTR:
    PF: 1.09 | PF sin mejor: 1.17 | DD: -92.5% | Ops: 14 | Ops/año: 2.9
  Benchmark — señal propia MSTR → MSTR:
    PF: 1.18 (señal de BTC es peor que la propia)
  Buy-and-hold MSTR IS: +1231.9% vs estrategia +13.9%
  Veredicto 4/4 in-sample (orientativo): 1/4
    PF >= 1.3: NO (1.09) | Ops >= 30: NO (14) | DD < 20%: NO (92.5%) | PF sin mejor > 1: SI (1.17)
Supuestos: costes 0.1% por lado (supuesto, dato Binance/Yahoo alineado); EWM con span=32 y 128, adjust=False.
Veredicto: NO APRUEBA — la señal de BTC no supera a la señal propia de MSTR; operaciones insuficientes (14 < 30) y caída catastrófica (92.5%). Misma limitación estructural de velocidad que EWMAC directo en Carver 18.
Siguiente paso: Volver a Fase 01 con idea nueva. Opciones: (A) MSTR directo con señal más rápida o stop más ancho para alcanzar ≥30 ops; (B) usar MSTR como activo con otro tipo de señal (RSI, breakout); (C) idea distinta con los CSV ya disponibles en datos/.
