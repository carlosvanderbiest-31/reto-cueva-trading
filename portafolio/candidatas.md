# portafolio/candidatas.md · estrategias candidatas (aún NO validadas 4/4)

Aquí se anotan estrategias que avanzaron bien en el método pero todavía NO entran al portafolio
`portafolio_cueva_4estrategias.md` (reservado a validadas 4/4 con ficha completa). Una candidata
entra como miembro solo cuando cierra TODAS sus fases 4/4; nunca se baja el umbral para que pase.

---

## IWM · RSI(2) reversión + stop 2×ATR  · ficha: fichas/iwm_rsi2.md
Fecha de registro: 2026-12-15.

Recorrido en el método:
- Fase 02 AED: APRUEBA 4/4 (edge limpio en activo no usado antes; placebo p=0,031).
- Fase 04 Backtest: APRUEBA 4/4 fuera de muestra.
- Fase 05 Optimización: APRUEBA (meseta en RSI<7 / MA8; 4/4 OOS tras reubicar al centro).
- Fase 06 Robustez: NO APRUEBA 3/4 — falla el remuestreo (FB percentil 5 = 0,93, hace falta >1).

Por qué es candidata y no miembro: el fallo de la fase 06 es por MUESTRA FINA (solo 44 operaciones
fuera de muestra), no por debilidad de la ventaja (costes ×2, Monte Carlo y años malos los pasa).
Es la mejor idea del reto hasta ahora, pero el método exige 4/4 en robustez para validar.

Qué le falta para ascender a miembro del portafolio:
1. Sumar operaciones fuera de muestra (misma regla en un activo hermano: MDY, SPY o RSP) y
   reevaluar el remuestreo con la muestra combinada; o
2. Más años de datos cuando existan.
Hasta entonces: NO se le asigna capital en el portafolio; queda en observación.

Correlación esperada: reversión de corto plazo en renta variable US → probablemente correlacionada
con RSI2 QQQ / RSI2 MTUM (edge del mismo tipo); aportaría poca diversificación aunque se validara.
