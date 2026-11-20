# Histórico de las 5 estrategias del Reto (datos largos)

Réplica fiel de las reglas de los robots `.mq5`, sobre datos largos (no el feed del bróker).
Sizing del Reto: 2% de riesgo por operación, 2×ATR (solo dimensiona, sin stop; la salida es por señal).
70% dentro de muestra / 30% fuera de muestra. El veredicto sale del tramo **fuera de muestra**.

Código: `codigo/reto_historico_3.py` (IBS, Double7, King Keltner) y `codigo/reto_historico_vrp_prefestiva.py` (VRP, pre-festiva).

| # | Estrategia | Datos usados | Fuera de muestra | TIS |
|---|-----------|--------------|------------------|-----|
| 001 | Double7 | SMH (norgate) 2012–2026 | 44 ops · FB 5,65 · caída 4,7% · FBsinmejor 5,17 | 4/4 ✅ |
| 003 | VRP | QQQ(≈NDX) + VIX del CBOE 2000–2026 | 73 ops · FB 3,18 · caída 7,7% · FBsinmejor 3,01 | 4/4 ✅ |
| 002 | King Keltner oro | XAUUSD (darwinex) 1998–2026 | 71 ops · FB 2,49 · caída 2,9% · FBsinmejor 2,13 | 4/4 ✅ |
| 002 | King Keltner plata | XAGUSD (darwinex) 2002–2026 | 72 ops · FB 2,04 · caída 6,0% · FBsinmejor 1,50 | 4/4 ✅ |
| 005 | IBS | QQQ(≈NDX) 2000–2026 | 180 ops · FB 1,72 · caída 9,4% · FBsinmejor 1,64 | 4/4 ✅ |
| 004 | Pre-festiva | SPY/QQQ/DIA + festivos del robot 2008–2026 | FB 1,1–1,6 · caída <1% (Dow no pasa) | ⚠️ flojita |

## Lectura
- **4 de 5 sólidas**: ganan dentro y fuera de muestra, caídas bajas, no dependen de una operación afortunada. Double7 y VRP, las más fuertes.
- **Pre-festiva, la débil**: dentro de muestra apenas cubre costes (FB ~1,0); fuera mejora algo (1,1–1,6) pero el Dow no pasa. Efecto de calendario flojo + 1 día de exposición = el spread se la come fácil. Vigilarla o darle menos peso.

## Avisos
- Son réplicas de las reglas sobre datos largos (QQQ como proxy del Nasdaq; SMH, oro, plata reales; VIX del CBOE; festivos del propio robot), **no el `.ex5` exacto sobre el feed del bróker**.
- Caída medida operación-por-operación (la vela-a-vela puede ser algo mayor).
- Costes supuestos 0,05%/lado (VRP y pre-festiva son los más sensibles al spread).
- El bróker (VT Markets) solo tiene ~2,7 años de historia D1 → el histórico largo se hace con los CSV de la cueva; con los datos del bróker la muestra es muy corta.
