# FICHA · BTC+MSTR confirmación cruzada EWMAC(32,128)
Regla: Compro BTC cuando EWMAC(32d,128d) de BTC Y EWMAC(32d,128d) de MSTR son positivos simultáneamente. Vendo / voy corto cuando ambos son negativos. Sin posición cuando divergen. Salgo cuando la señal de acuerdo se invierte o desaparece. Stop: (pendiente de fase 03). Horario: cierre diario.
Por qué funcionaría: cuando dos activos correlacionados (corr≈0.66) acuerdan dirección, el trend tiene respaldo institucional (MSTR) y de mercado crypto (BTC) simultáneamente → mayor convicción y menor ruido.

## Fase 01 · Hipótesis · CRITERIO
Agente / skill: escritor-hipotesis
Qué se hizo: formulación verbal de la regla de entrada y salida con el mecanismo económico.
Resultado: hipótesis estructurada con activo (BTCUSDT), señal (doble EWMAC), mecanismo (confirmación cruzada BTC+MSTR) y dirección (largo cuando ambos positivos, corto cuando ambos negativos, flat cuando divergen).
Supuestos: correlación BTC-MSTR ≈ 0.66 tomada del enunciado del trader.
Veredicto: APRUEBA
Siguiente paso: AED en datos diarios para medir si la confirmación cruzada predice mejor retorno a 5 barras que cualquier día.

## Fase 02 · AED · CRITERIO + DATOS
Agente / skill: aed
Qué se hizo: carga de btcusdt_1d_binance.csv y mstr_btc_daily.csv; alineación por fechas comunes (2020-01-02 a 2026-10-28, 1715 días); corte in-sample al 70% más antiguo (1200 días); cálculo de EWMAC(32,128) sobre BTC y MSTR por separado; clasificación de días como acuerdo_largo (+1), acuerdo_corto (-1) y desacuerdo; medición de retorno promedio de BTC a 1, 5 y 20 barras en cada grupo; conteo de operaciones/año.
Resultado:
  Periodo in-sample: 2020-01-02 a 2024-10-08 (1200 días)
  Días con acuerdo largo:  706 (58.8%)
  Días con acuerdo corto:  305 (25.4%)
  Días con desacuerdo:     188 (15.7%)
  Retorno BTC promedio a 1d — acuerdo largo: +0.349% | acuerdo corto: -0.001% | desacuerdo: +0.395% | cualquier día: +0.271%
  Retorno BTC promedio a 5d — acuerdo largo: +1.827% | acuerdo corto: -0.066% | desacuerdo: +1.591% | cualquier día: +1.315%
  Retorno BTC promedio a 20d — acuerdo largo: +6.933% | acuerdo corto: +0.204% | desacuerdo: +8.091% | cualquier día: +5.395%
  Cambios de señal totales IS: 17 | Operaciones/año: 3.6
Supuestos: EWM calculado con span=32 y span=128 (adjust=False); retorno a N barras = pct_change(N) desplazado -N; se excluye el día donde EWM_BTC=0 (1 día).
Veredicto: APRUEBA (se insinúa efecto en largo; casos suficientes ≥30 en todos los grupos)
Siguiente paso: Fase 03 — escribir pseudocódigo con regla de entrada/salida/stop explícita.

## Fase 03 · Reglas · MOTOR
Agente / skill: agente reglas (manual)
Qué se hizo: convertida la regla en pseudocódigo sin ambigüedades; stop elegido por la cueva (3×ATR14) a pedido del trader; 8 supuestos declarados.
Resultado: pseudocódigo con bloque DATOS, bloque CADA DÍA (4 pasos), 8 supuestos; sin huecos sin resolver.
Supuestos: stop fijo en entrada 3×ATR(14); salida por stop al precio STOP_NIVEL; salida por señal al cierre; sin re-entrada el mismo día que se sale. Ver lista completa debajo.
Veredicto: APRUEBA
Siguiente paso: Fase 04 — backtest con agente validador, skill validador-4de4.

## Fase 04 · Backtest · MOTOR
Agente / skill: agente validador · skill validador-4de4
Qué se hizo: backtest vela a vela con la regla exacta del pseudocódigo Fase 03; datos alineados (2020-01-02 a 2026-10-28, 1715 filas comunes BTC+MSTR); split 70/30 (DM 1200 filas, FM 515 filas); EWMAC(32,128) sobre BTC y MSTR; ATR Wilder 14 velas; stop fijo 3×ATR14; sizing 1% de riesgo sobre capital acumulado; costes 0.10% por lado aplicados en entrada y salida; curva de equity vela a vela; resultados guardados en resultados/.
Resultado:
  Ops DM: 11 (largo 8, corto 3) | Caída DM: 12.82%
  Ops FM:  3 (largo 2, corto 1) | Caída FM:  3.23%
  Fecha de corte DM/FM: 2024-10-08 / 2024-10-09
  Ops por año (FM): 2.0

  | Criterio                         | Valor  | Resultado   |
  |----------------------------------|--------|-------------|
  | Factor de beneficio >= 1.3       |  8.10  | APRUEBA     |
  | Operaciones >= 30                |   3    | NO APRUEBA  |
  | Caída máxima < 20%               |  3.2%  | APRUEBA     |
  | PF sin la mejor > 1.0            |  3.57  | APRUEBA     |

Supuestos: capital $5,000; riesgo 1%/op; costes 0.10% por lado (supuesto); split 70/30; caída vela a vela; sin apalancamiento en ninguna operación.
Veredicto: 3/4 — NO APRUEBA
Siguiente paso: volver a Fase 01 con una idea nueva. La regla falla en volumen de operaciones: solo 3 trades en FM (~2/año) — muy por debajo de las 30 requeridas. No se optimiza; se descarta esta variante.

---

```
DATOS:
  Activo operado : BTCUSDT, velas diarias, UTC.
  Activo señal   : MSTRUSDT, velas diarias, UTC (CSV alineado con BTC: datos/mstr_btc_daily.csv).

INDICADORES (se recalculan al cierre de cada vela de BTC):
  EWM_BTC_R   = media exponencial del cierre de BTC,  span=32,  adjust=False
  EWM_BTC_L   = media exponencial del cierre de BTC,  span=128, adjust=False
  EWMAC_BTC   = EWM_BTC_R − EWM_BTC_L
  EWM_MSTR_R  = media exponencial del cierre de MSTR, span=32,  adjust=False
  EWM_MSTR_L  = media exponencial del cierre de MSTR, span=128, adjust=False
  EWMAC_MSTR  = EWM_MSTR_R − EWM_MSTR_L
  ATR14       = ATR de Wilder de 14 velas de BTC (high, low, close)
  STOP_NIVEL  = fijado al entrar; no se mueve durante la operación

CADA DÍA, al cierre de la vela de BTC:
  1. Recalcular EWMAC_BTC, EWMAC_MSTR y ATR14 con los datos de hoy.
  2. Definir:
       ACUERDO_LARGO = (EWMAC_BTC > 0) Y (EWMAC_MSTR > 0)
       ACUERDO_CORTO = (EWMAC_BTC < 0) Y (EWMAC_MSTR < 0)
  3. SI estoy dentro (LARGO o CORTO), comprobar salidas en este orden:
       a. SI estoy en LARGO  Y el mínimo de hoy <= STOP_NIVEL
            → SALGO al precio STOP_NIVEL. FIN del día.
       b. SI estoy en CORTO  Y el máximo de hoy >= STOP_NIVEL
            → SALGO al precio STOP_NIVEL. FIN del día.
       c. SI estoy en LARGO  Y NO ACUERDO_LARGO
            → SALGO al cierre de hoy. FIN del día.
       d. SI estoy en CORTO  Y NO ACUERDO_CORTO
            → SALGO al cierre de hoy. FIN del día.
       e. (ninguna condición) → no hago nada. FIN del día.
  4. SI estoy fuera:
       a. SI ACUERDO_LARGO:
            STOP_NIVEL = cierre de hoy − (3 × ATR14)
            COMPRA BTC al cierre de hoy. FIN del día.
       b. SI ACUERDO_CORTO:
            STOP_NIVEL = cierre de hoy + (3 × ATR14)
            VENDE BTC (CORTO) al cierre de hoy. FIN del día.
       c. (señales divergen o alguna es cero) → no hago nada. FIN del día.

SUPUESTOS:
  1. Stop fijo al precio de la vela de entrada; no se arrastra.
     (elegido por la cueva a pedido del trader: 3×ATR(14) — estándar Carver)
  2. Si el mínimo (largo) o máximo (corto) del día toca STOP_NIVEL, se asume que el
     precio tocó el stop intradía: la salida se ejecuta al precio STOP_NIVEL.
  3. Todas las demás entradas y salidas se ejecutan al cierre de la vela que dispara
     la condición; sin slippage adicional (el coste ya está en 0.10 % por lado del método).
  4. No se re-entra el mismo día que se sale: si el paso 3 produce SALGO, el paso 4
     no se ejecuta ese día.
  5. ATR de Wilder: 14 velas, calculado sobre high, low y close de BTC (METODO.md).
  6. Medias exponenciales con span (span=32 ↔ com=31); adjust=False (Carver estándar).
  7. MSTR sirve solo como disparador de señal; posición, stop y tamaño son siempre de BTC.
  8. Si EWMAC_BTC = 0 exactamente o EWMAC_MSTR = 0: no hay entrada (">" y "<" son estrictos).
```
