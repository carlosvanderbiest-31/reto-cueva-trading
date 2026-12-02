# FICHA · Divergencia MSTR/BTC como señal de reversión (z-score)
Regla: Vendo BTC (CORTO) cuando el z-score del spread MSTR-BTC a 20 días supera +2. Compro BTC (LARGO) cuando el z-score cae por debajo de -2. Salgo cuando el z-score regresa entre -2 y +2. Stop: no definido aún (fase 03). Horario: diario (cierre de sesión).
Por qué funcionaría: la correlación histórica BTC-MSTR (0.65) implica divergencias temporales que se revierten. En 2024 MSTR +323% vs BTC +108%; en 2025 MSTR -49% vs BTC -10%. El exceso de retorno acumulado a 20 días normalizado por su propia volatilidad (z-score) captaría esas reversiones.

## Fase 01 · Hipótesis · CRITERIO
Agente / skill: escritor-hipotesis (manual)
Qué se hizo: Se formalizó la regla verbal del trader en entrada, salida, mercado y razonamiento.
Resultado: Hipótesis C definida — z-score del spread MSTR-BTC como disparador de reversión en BTC.
Supuestos: ventana acumulación 20d, ventana rolling z-score 90d, umbral ±2σ.
Veredicto: APRUEBA
Siguiente paso: AED — medir si hay efecto de reversión visible y contar casos.

## Fase 02 · AED · CRITERIO + DATOS
Agente / skill: skill aed · codigo/aed_hipotesis_c.py
Qué se hizo: Cargados mstr_btc_returns.csv (2020-01-03 a 2026-10-28, 1714 velas). Corte 70% in-sample en 2024-10-08 (1199 velas, 1091 con z-score calculado). Se calculó ret_acum_20d para BTC y MSTR, spread = MSTR - BTC, z-score = (spread - media_90d) / std_90d. Se contaron eventos de cruce ≥ ±2σ y se midieron retornos de BTC a 5, 10 y 20 días después. Se corrió backtest always-in en dos variantes (flat vs mantener señal) con costes 0.1% por operación.
Resultado:
  Periodo in-sample: 2020-01-03 a 2024-10-08
  Correlación BTC-MSTR (retornos diarios): 0.647
  Rango z-score: -2.82 a +4.91
  Velas con z > +2: 78 | Velas con z < -2: 10

  SEÑAL z > +2 (CORTO BTC — MSTR sobreperformó): 26 eventos de cruce
    BTC a 5d después: promedio +2.21% | veces BTC bajó (favorable SHORT): 48.0%
    BTC a 10d después: promedio +3.04% | veces BTC bajó: 48.0%
    BTC a 20d después: promedio +4.84% | veces BTC bajó: 44.0%
    Baseline 5d: +1.25% | Baseline 20d: +5.44%
    → BTC NO baja tras señal CORTO: promedio positivo y % favorable < 50%

  SEÑAL z < -2 (LARGO BTC — MSTR subperformó): 5 eventos de cruce
    BTC a 5d después: promedio +4.88% | veces BTC subió (favorable LARGO): 80.0%
    BTC a 10d después: promedio +13.58% | veces BTC subió: 80.0%
    BTC a 20d después: promedio +17.21% | veces BTC subió: 100.0%
    → Señal LARGO muestra efecto pero con SOLO 5 casos (insuficiente, n < 30)

  BACKTEST V1 (solo zona activa, flat entre señales):
    PF: 0.99 | PF sin mejor: 0.90 | DD: 33.2% | Ops: 61 | Ops/año: 14.1
  BACKTEST V2 (always-in, mantiene última señal):
    PF: 0.89 | PF sin mejor: 0.88 | DD: 92.6% | Ops: 11 | Ops/año: 2.5

  Veredicto 4/4 in-sample (orientativo): 1/4
    PF >= 1.3: NO (0.99) | Eventos >= 30: SI (31 total) | DD < 20%: NO (33.2%) | PF sin mejor > 1: NO (0.90)

Supuestos: ventana 20d para acumulación, 90d para rolling z-score, umbral ±2, coste 0.1% por operación (ida y vuelta), sin stop definido, datos Binance + Yahoo Finance alineados por fecha.
Veredicto: NO APRUEBA
  — La señal CORTO (z > +2) no muestra efecto de reversión: BTC sube en promedio +2.21% a 5d (vs baseline +1.25%) y la dirección es desfavorable en >50% de los casos.
  — La señal LARGO (z < -2) muestra números atractivos (80-100% favorable) pero con solo 5 casos: es una pista, no una conclusión. n < 30 es insuficiente por definición del método.
  — El backtest destruye capital en ambas variantes (PF < 1 antes de costes adicionales, DD 33-92%).
Siguiente paso: Volver a fase 01 con una idea nueva. Opciones: (A) usar solo la señal LARGO con más historia o menor umbral para conseguir ≥30 casos; (B) cambiar activo a MSTR directamente como operando en vez de BTC; (C) idea distinta con otro activo ya disponible en datos/.
