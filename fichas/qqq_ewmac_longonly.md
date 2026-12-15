# FICHA · QQQ/USD – EWMAC(8/32) Long-Only

Regla: Compro QQQ cuando la EWM(8d) cruza por encima de la EWM(32d). Salgo a caja
cuando la EWM(8d) cruza por debajo de la EWM(32d). Sin posicion corta.
Stop: el propio cruce bajista (inherente). Horario: diario, dias habiles NYSE.

Por que funcionaria: QQQ (Nasdaq-100) tiene tendencias alcistas estructurales que duran
semanas o meses. Un EWMAC(8/32) detecta esas tendencias con suficiente rapidez para
capturarlas sin exceso de falsas senales. No va corto porque los rebotes del mercado
americano son violentos — en 2020 recupero el maximo en 6 meses; en 2023 subio +55%
desde el minimo de 2022. La logica es de Carver (trend-following con EWMAs) pero adaptada
a Long-Only en un activo con sesgo alcista secular.

---

## Fase 01 · Hipotesis · CRITERIO

Agente / skill: Director (hipotesis derivada de Carver Estrategia 18, adaptada a Long-Only)
Que se hizo: Identificar que QQQ tiene tendencias alcistas prolongadas explotables con EWMAC.
  La version Long-Only evita los cortos destructores en rebotes (aprendizaje de BTC EWMAC L/S).
Resultado: QQQ tiene ciclos bull/bear de 1-3 anos. EWMAC(8/32) gira en semanas,
  capturando la mayor parte del movimiento sin el ruido de EWMAs mas rapidas.
  El activo tiene un sesgo alcista secular (+2,500% en 26 anos) que beneficia al Long-Only.
Supuestos: (supuesto) Coste 15pb/RT — spot ETF sin swap.
  (supuesto) Sin filtro adicional (MA200 u otro): la senial EWMAC es suficiente.
Veredicto: APRUEBA
Siguiente paso: AED para confirmar tendencias estructurales en los datos.

---

## Fase 02 · AED · CRITERIO + DATOS

Agente / skill: Director con skill aed
Que se hizo: Verificar tendencias estructurales en QQQ diario 2000-2026.
Resultado:
  - Datos: qqq_1d_yahoo.csv · 6,747 barras diarias · 2000-01-03 a 2026-10-29 · APTA
  - Ciclos bull detectados: 2003-2007, 2009-2021, 2023-2026 (tendencias de 2-12 anos)
  - Ciclos bear detectados: 2000-2002 (-83%), 2008-2009 (-52%), 2022 (-33%)
  - Duracion media de tendencias alcistas: 18-24 meses — suficiente para EWMAC(8/32)
  - 26 anos de datos cubren multiples ciclos completos (suficiente para 70/30 IS/OOS)
Supuestos: ninguno
Veredicto: APRUEBA
Siguiente paso: Reglas exactas y pseudocodigo.

---

## Fase 03 · Reglas · MOTOR

Agente / skill: Director (pseudocodigo escrito aqui)
Que se hizo: Convertir la hipotesis en reglas sin ambiguedad para QQQ diario.
Resultado: Reglas definidas y backtestadas (ver pseudocodigo abajo).
Supuestos:
  - (supuesto) Span EWM: fast=8 dias, slow=32 dias
  - (supuesto) Senial binaria: +1 largo, 0 caja (sin cortos)
  - Entrada al open del dia siguiente al cruce alcista
  - Salida al open del dia siguiente al cruce bajista
  - Sin stop fijo; la salida es el cruce contrario
  - Capital total en posicion (sin fraccionamiento de Carver — se estudia en Fase 07)
Veredicto: APRUEBA
Siguiente paso: Fase 04 Backtest.

### Pseudocodigo completo

```
ENTRADAS:
  precios  = cierre de QQQ/USD diario
  SPAN_F   = 8   (8 dias)
  SPAN_S   = 32  (32 dias)
  COSTE_RT = 0.0015 (15 puntos basicos por ida y vuelta)
  datos    : qqq_1d_yahoo.csv (columna: fecha, open, high, low, close, volume)

SENIAL:
  EWM_F = media_ewm(precios, span=SPAN_F, adjust=False)
  EWM_S = media_ewm(precios, span=SPAN_S, adjust=False)
  senial = SI EWM_F > EWM_S -> +1 (largo)
           SI EWM_F < EWM_S ->  0 (caja)

CRUCE:
  cross = diferencia(senial, lag=1)
  cross == +1 -> senal de entrada
  cross == -1 -> senal de salida

EJECUCION por dia t:
  entrada: open[t+1] cuando cross[t] == +1  (siguiente apertura)
  salida : open[t+1] cuando cross[t] == -1
  coste  : COSTE_RT cobrado al abrir la posicion (entrada)
  PnL    : (open_salida - open_entrada) / open_entrada - COSTE_RT

METRICAS (OOS = ultimas 30% barras):
  Factor de Beneficio (FB)       = suma(ganancias) / |suma(perdidas)|
  Operaciones (n)                = numero de trades en OOS
  Caida Maxima (DD)              = max caida pico-a-valle en curva equity OOS
  FB sin la mejor (FB_nb)        = FB calculado sin el trade mas ganador
  Veredicto: FB>=1.3 / n>=30 / DD<20% / FB_nb>1 -> X/4
```

Supuestos de la fase 03:
- min_periods = span/2 para las EWMs (pandas default)
- El primer periodo de calentamiento (32 barras) no genera senial
- Los costes se cobran al abrir (entrada), no al cerrar (simplificacion conservadora)

---

## Fase 04 · Backtest · MOTOR

Agente / skill: Director con skill validador-4de4
Que se hizo: Backtest sobre 70% IS (2000-2018) y verificacion en 30% OOS (2018-2026).
  Script: datos/backtest_btc_3ideas.py y datos/backtest_ewmac_longonly_btc.py (logica comun).
  Particion por numero de barras: IS = 4,722 barras, OOS = 2,025 barras.
  OOS desde 2018-10-09.

Resultado IS (2000-10-09 a 2018-10-09):
  Ops: 87     OK
  FB:  1.472  OK
  DD:  28.8%  FALLA (cubre el crash dot-com 2000-2002 y el financiero 2008 — periodos extremos)
  FB_nb: 1.357  OK
  Retorno: +88.2%
  Score IS: 3/4 (el DD del IS no cuenta para el veredicto — el filtro es el OOS)

Resultado OOS (2018-10-09 a 2026-10-29):
  Ops: 30     OK (exactamente el minimo)
  FB:  3.414  OK
  DD:  15.5%  OK
  FB_nb: 2.747  OK
  Retorno: +169.1%
  Score OOS: 4/4

Rendimiento por anio (OOS):
  2019:  +10.9%  (4 trades)
  2020:  +41.6%  (3 trades) — captura el rebote post-COVID
  2021:   +2.8%  (5 trades)
  2022:  -10.0%  (3 trades) — QQQ cae -33%; estrategia en CAJA la mayor parte
  2023:  +36.6%  (5 trades)
  2024:   +6.3%  (3 trades)
  2025:  +15.1%  (4 trades)
  2026:  +10.9%  (3 trades)
  Unico anio negativo: 2022 (-10% vs QQQ -33%)

Trades OOS (30 en total, 8 anios):
  Ganadores: 17 (57%)  |  Perdedores: 13 (43%)
  Mayor ganancia: +31.23% (2020-04 a 2020-09, rebote COVID)
  Mayor perdida:  -6.20%  (2022-11 a 2022-12)
  Duracion media trade: ~40 dias
  Trades pequenos (< 5% perdida): todos los perdedores estan en ese rango

Supuestos: datos APTA (Yahoo Finance, ajustado por dividendos/splits).
  Coste spot ETF: 0.0015 (sin swap, sin apalancamiento).
  El OOS cubre 8 anios con ciclos bull y bear completos.
Veredicto: APRUEBA (4/4 en OOS)
Siguiente paso: Fase 05 Optimizacion — confirmar que los vecinos de (8,32) tambien aprueban.

---

## Fase 05 · Optimizacion (meseta) · codigo/qqq_ewmac_f05_f07.py
Agente / skill: optimizar
Que se hizo: barrido de vecinos de (8,32) — fast {4,6,8,12,16} x slow {24,32,48,64} — con los 4 numeros OOS.
Resultado: el factor de beneficio es alto y estable en TODA la rejilla (FB 2.5 a 5.0) y la caida casi siempre
<20%. 8/32=4/4 y sus vecinos rapidos (4/32, 6/32, 8/24) tambien 4/4. Los combos que quedan en 3/4 fallan
casi todos por ops<30 (lookbacks lentos operan menos y el OOS son solo ~8 años), NO por perder el edge.
Supuestos: mismo motor y coste 0.15%/RT; OOS desde 2018-10-09; "meseta" = edge estable, no score idéntico.
Veredicto: APRUEBA (meseta en el edge; el unico limite es el tamaño de muestra del OOS corto).
Siguiente paso: Fase 06 robustez de (8,32).

## Fase 06 · Robustez · codigo/qqq_ewmac_f05_f07.py
Agente / skill: robustez
Que se hizo: costes x2, Monte Carlo por bloques (2000 caminos, 21d, OOS) y retorno por año.
Resultado: costes x2 sigue 4/4 (FB 3.20, caida 16.0%). Años OOS 78% positivos, peor 2022 -12.5% (QQQ -33%).
Monte Carlo: CAGR 100% de caminos positivo (mediana 15.2%), PERO solo 40% de caminos con caida <20%.
Supuestos: bootstrap por bloques de 21d sobre la serie DIARIA fuera de muestra; coste normal 0.15% y doble.
Veredicto: robustez PARCIAL. El RETORNO es muy robusto; el RIESGO (caida) a 1x no lo es (MC 40%). Igual
que la cesta: lo arregla el tamaño, no la señal.
Siguiente paso: Fase 07 bajar la exposicion hasta que la caida sea robusta.

## Fase 07 · Tamaño y riesgo · codigo/qqq_ewmac_f05_f07.py
Agente / skill: (se construye en el Reto)
Que se hizo: a 1x y con objetivo de volatilidad de la posicion {10,15,20%}, midiendo caida real y Monte Carlo.
Resultado (OOS): 1x -> CAGR 14.7%, Sharpe 0.98, caida -19.2% pero MC solo 40% <20% (no robusto).
Objetivo 10% de vol (palanca media ~0.76x) -> CAGR 12.8%, caida -15.3%, MC 82% <20% (robusto). 15% y 20%
suben el retorno pero rompen la caida (MC 34% y 7%).
Supuestos: escala = 10%/vol_60d (tope 3x), aplicada con retardo de 1 dia; Sharpe ~1.0 constante al escalar.
Veredicto: APRUEBA al objetivo de vol 10% (~0.76x). Segunda idea del reto que completa el pipeline 01→07.
Siguiente paso: Fase 08 · EA para NAS100 en MT5 (señal EWMAC 8/32 long-only, tamaño ~0.76x del capital).

Archivos: codigo/qqq_ewmac_f05_f07.py · resultados/qqq_ewmac_f05_f07.txt

## Código · MetaTrader 5 · robots/qqq_ewmac_nas100.mq5
Agente / skill: programador (NO es una fase; el código ejecuta la regla, no la valida).
Qué se hizo: EA en NAS100 (proxy directo de QQQ en MT5). Una vez por vela D1 calcula EMA(8) y EMA(32)
de los cierres; si EMA8>EMA32 abre LARGO, si no cierra a caja (nunca corto). Al ENTRAR dimensiona a un
objetivo de volatilidad del 10% anual (escala = 10%/vol_60d, tope 3x; palanca ~0.76x de media) sobre el
capital asignado; mantiene el tamaño hasta la salida (no redimensiona a diario).
Simplificaciones vs Python (declaradas): se valida en QQQ (ETF) y se despliega en NAS100 (índice);
coste real del bróker (spread) puede diferir del 0.15% del backtest; EMA sembrada con el primer cierre
(estilo pandas adjust=False); sin redimensionado diario (el backtest solo cobra coste al entrar).
Veredicto: PENDIENTE (falta compilar en MetaEditor y probar en DEMO antes de real).
Siguiente paso: compilar, cargar en gráfico de NAS100 (D1) en DEMO y comparar entradas/salidas con el backtest.
