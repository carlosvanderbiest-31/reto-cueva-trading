# Puesta en marcha en MetaTrader 5 (equipo / VPS)

Checklist para correr los robots de la cueva en el equipo donde tendrás MT5 abierto.
**Empieza siempre en cuenta DEMO.** El código ejecuta reglas ya validadas; no las revalida.

## Qué archivos llevar a ese equipo
Solo los EA. **No** hace falta Python, ni los CSV de `datos/`, ni `codigo/`, ni `resultados/`:
el EA toma los precios del propio MT5.
- `robots/cesta_tsmom.mq5` — cesta TSMOM largo/corto (6 símbolos), rebalanceo mensual.
- `robots/qqq_ewmac_nas100.mq5` — EWMAC 8/32 solo largos en NAS100, diario.

Opcional (solo como referencia de las reglas, no para operar):
- `fichas/cesta_tsmom.md` y `fichas/qqq_ewmac_longonly.md`.

La forma más fácil de pasarlos: en el otro equipo descarga de GitHub la carpeta `robots/`
(o esos dos `.mq5`). No necesitas clonar todo el repo.

## Instalación (una vez)
1. En MT5: **Archivo → Abrir carpeta de datos** → entra a `MQL5\Experts\`.
2. Copia ahí los dos `.mq5`.
3. Abre MetaEditor (F4) y **Compila (F7)** cada uno → debe decir *0 errores* (se generan los `.ex5`).
   Los `.ex5` se generan en cada equipo; no se suben a GitHub.

## Antes de arrancar
- Tener los **símbolos** en Observación del Mercado. Nombres en el bróker VTMarkets:
  `SP500.`, `NAS100.`, `XAUUSD-VIP`, `XAGUSD-VIP`, `BTCUSD`, `ETHUSD`.
  (En otro bróker pueden cambiar: ajusta los inputs `Sym1..Sym6` del EA; si un nombre no existe,
  el EA lo avisa en la pestaña **Diario/Expertos** y lo omite.)
- Activar el botón **"Trading algorítmico"** (barra superior).

## Cargar cada robot
- **cesta_tsmom:** arrástralo a UN gráfico de cualquiera de los 6 símbolos (opera los 6 solo).
  Rebalancea una vez al mes.
- **qqq_ewmac_nas100:** arrástralo a un gráfico de **NAS100 en D1**. Deja `Simbolo` vacío
  (usa el del gráfico). Solo largos; revisa una vez al día.

## Seguimiento
- Revisa la pestaña **Operaciones** (posiciones abiertas) y **Diario/Expertos** (mensajes del EA).
- Compara 1-2 meses de operaciones contra el backtest antes de pasar a dinero real.
- Nunca escribas aquí el número ni la contraseña de tu cuenta.

## Para 24/7
Si ese equipo es un **VPS**, déjalo encendido con MT5 y los EA puestos. Si es tu PC, el robot
solo opera mientras MT5 esté abierto y con internet.
