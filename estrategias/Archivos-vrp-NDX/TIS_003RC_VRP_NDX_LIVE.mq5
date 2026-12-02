//+------------------------------------------------------------------+
//|                                       TIS_030_VRP_NDX_LIVE.mq5   |
//|                          Trade It Simple SENTINEL 2026            |
//|      030 - Prima de riesgo de varianza (VRP) sobre NDX - REAL     |
//+------------------------------------------------------------------+
//========================================================
//  ID Sentinel: 030  |  Version REAL (forward / live)  |  magic 100030
//  Fuente: Bollerslev, Tauchen & Zhou (2009), Review of Financial Studies.
//  Motor de referencia: codigo/sentinel (fases.correr + ejecucion.simular)
//  Senal: codigo/estrategias/libreria/prima_riesgo_vol.py
//  Version: 1.00 LIVE | 2026-10-14
//
//  ESTE FICHERO = la version de backtest (TIS_030_VRP_NDX.mq5, que CUADRA
//  83/83 en la Paridad MT5) + lo que hace falta para operar en real.
//  La REGLA y el SIZING son los mismos, linea por linea. NO se tocan.
//
//  REGLA (evaluada al cierre de la vela D1 de NDX = primer tick de la
//  siguiente; ejecucion a mercado en esa apertura):
//    RV21 = desv. tipica muestral (ddof=1) de los log-retornos de las
//           ultimas 21 velas x sqrt(252) x 100                  [en %]
//    VRP  = VIX^2/12 - RV21^2/12                                [en %^2]
//           con el cierre del VIX de la MISMA fecha de calendario que la
//           vela (reindex exacto + ffill desde la vela NDX anterior)
//    q60, q40 = cuantiles lineales de los ultimos 504 VRP (min. 252 validos)
//    ENTRADA: VRP > q60 y sin posicion  -> compra a mercado
//    SALIDA : VRP < q40, o 21 velas desde la entrada -> cierre
//    Solo largos. Sin stop. Un solo trade a la vez. Nada de martingala.
//  SIZING (riesgo1pct_2atr): nocional = equity x min(1, riesgo/(k x ATR14_Wilder/precio))
//
//  ANADIDOS DE LA VERSION REAL
//  1) VIX automatico del CBOE por WebRequest (fichero publico VIX_History.csv,
//     cabecera DATE,OPEN,HIGH,LOW,CLOSE, fechas MM/DD/YYYY, 1990 -> hoy).
//     - FUENTE PRIMARIA del dia en curso: la cotizacion retardada del CBOE
//       (_VIX.json, mismo dominio). Desde las InpHoraCierreVIX (23:20
//       servidor = 16:20 Nueva York) el timer la pide; si su last_trade_time
//       es de la fecha de la vela y la hora es >= 16:14, su "close" es el VIX
//       de ese dia (memoria + VIX.N). Asi el dato esta ANTES de la apertura
//       de la 01:00 y la entrada se hace en la apertura, como el backtest.
//     - RESPALDO Y VERIFICACION: el historico VIX_History.csv (que el CBOE
//       actualiza al dia siguiente). Se descarga cuando falta el VIX de la
//       vela cerrada y, si hay cierres tomados del JSON sin confirmar, una
//       vez por hora hasta que llegue; si historico y JSON difieren mas de
//       0,01 se escribe AVISO con los dos valores (no se reabre nada).
//     - Reintentos cada InpTimerSeg (15 min) desde OnTimer y, con el mismo
//       limite, desde OnTick.
//     - Cada descarga: parsea el fichero entero, lo guarda en memoria, lo
//       escribe en MQL5\Files\VIX_D1.csv (formato YYYY.MM.DD, el respaldo
//       que lee la version de backtest) y actualiza el simbolo personalizado
//       VIX.N (lo crea si no existe) para poder verlo en un grafico.
//     - La regla se evalua en el primer tick de la vela nueva SOLO si ya
//       se tiene el VIX de la fecha de la vela cerrada. Si no, queda
//       "pendiente" y se evalua en cuanto llega (se anota el retraso en
//       minutos respecto a la apertura). Si la vela siguiente abre sin que
//       haya llegado: AVISO y esa vela no se opera.
//     - El historico se publica DESPUES de que abra la vela D1 de Darwinex
//       (01:00 servidor = 18:00 Nueva York); por eso el JSON es la fuente
//       primaria. Si fallan las dos, se espera y se entra en cuanto llega.
//       El relleno de festivos (ffill) sale solo: basta con que la serie
//       llegue hasta esa fecha o mas alla.
//     - En el Strategy Tester no hay WebRequest: ahi se lee VIX.N / el CSV
//       exactamente como la version de backtest (MQL_TESTER), de modo que
//       esta version reproduce el backtest al pie de la letra.
//  2) FRENOS FUNCIONALES (no se recalibran en los reinicios):
//     a) Freno TOTAL: equity por debajo de la referencia en mas de
//        InpMaxTotalDD %. La referencia se fija la PRIMERA vez que arranca
//        y se guarda en una variable global del terminal (nombre con el
//        magic). Un reinicio NO la cambia. Solo cambia a mano con
//        InpRefEquityManual (> 0).
//     b) Freno DIARIO: perdida del dia (hora servidor) mayor que
//        InpMaxDailyDD % respecto al equity de inicio del dia, tambien
//        guardado en variables globales (un reinicio a media jornada no lo
//        recalibra).
//     c) Al saltar cualquiera: cierra la posicion, AVISO en el diario (y
//        push si esta activado) y NO vuelve a operar hasta que Mariel
//        rearme con InpRearmarFrenos=true (y lo vuelva a poner en false).
//     En el tester los frenos van apagados por defecto (InpFrenosEnTester)
//     para que el tester reproduzca el backtest; con true se prueban.
//  3) REPARTO DE RIESGO CON LA 012 (misma cuenta, mismo NDX, ambas largas):
//     InpTopeNocionalConjunto = % del equity que puede haber abierto en NDX
//     sumando TODOS los magics. Si el nocional de la 030 mas el que ya hay
//     abierto en NDX supera el tope, la 030 se reduce al hueco; si el hueco
//     es menor que el lote minimo, no entra y lo deja escrito.
//     EL VALOR DEL TOPE LO DECIDE MARIEL. 100 = la suma nunca apalanca.
//  4) LATIDO DIARIO: una linea "030 LATIDO" a la hora InpHoraLatido (hora
//     servidor) con equity, estado de los frenos, ultimo VIX recibido y si
//     hay posicion; y "030 EA VIVO" al iniciar. Si un dia no aparece el
//     latido en el diario, el EA esta muerto.
//
//  VARIABLES GLOBALES DEL TERMINAL (Herramientas -> Variables globales, F3):
//     TIS030_<magic>_REF_EQ  referencia del freno total (equity)
//     TIS030_<magic>_REF_T   cuando se fijo
//     TIS030_<magic>_DIA_EQ  equity al empezar el dia (hora servidor)
//     TIS030_<magic>_DIA_T   fecha de ese dia
//     TIS030_<magic>_FRENO   0 = libre, 1 = freno TOTAL, 2 = freno DIARIO
//========================================================
#property copyright   "Trade It Simple 2026"
#property link        "https://www.tradeitsimplesolutions.com/"
#property version     "1.00"
#property description "Sentinel 030 LIVE - Prima de riesgo de varianza NDX (VRP > p60 rodante 2a)"
#property description "VIX del CBOE por WebRequest (cierre del dia + historico), frenos persistentes, reparto con la 012, latido diario"
#property tester_file "VIX_D1.csv"

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

input group "====== 030 REGLA (canonica de la fuente - NO OPTIMIZAR) ======"
input int      InpPctEntrada    = 60;        // Percentil de entrada (VRP > p60)
input int      InpPctSalida     = 40;        // Percentil de salida  (VRP < p40)
input int      InpVentana       = 21;        // Ventana de la vol realizada (velas)
input int      InpRodante       = 504;       // Ventana rodante de los cuantiles (velas)
input int      InpMinRodante    = 252;       // Minimo de valores VRP para dar senal
input int      InpMaxBarras     = 21;        // Salida por tiempo (velas desde la entrada)

input group "====== SIZING riesgo1pct_2atr ======"
input double   InpRiesgoPct     = 1.0;       // Riesgo por operacion (% del equity)
input double   InpKATR          = 2.0;       // Multiplo de ATR (stop implicito)
input int      InpATRPeriodo    = 14;        // Periodo del ATR Wilder

input group "====== VIX (serie auxiliar) ======"
input string   InpSimboloVIX    = "VIX.N";   // Simbolo personalizado del VIX
input string   InpFicheroVIX    = "VIX_D1.csv"; // Respaldo: CSV en MQL5\Files
input bool     InpForzarCSV     = false;     // (tester) true = ignorar el simbolo y leer solo el CSV
input string   InpURLCBOE       = "https://cdn.cboe.com/api/global/us_indices/daily_prices/VIX_History.csv"; // Historico (respaldo y verificacion)
input string   InpURLCBOEHoy    = "https://cdn.cboe.com/api/global/delayed_quotes/quotes/_VIX.json"; // Cierre del dia (fuente primaria)
input string   InpHoraCierreVIX = "23:20";   // Hora servidor desde la que se pide el cierre del dia (16:20 NY)
input int      InpTimerSeg      = 900;       // Reintento / latido: cada cuantos segundos (900 = 15 min)
input string   InpProbarParser  = "";        // Prueba del parser CBOE: fichero en la carpeta comun (vacio = no)

input group "====== FRENOS (funcionales, persistentes) ======"
input double   InpMaxTotalDD    = 8.0;       // Freno TOTAL: % de caida del equity desde la referencia
input double   InpMaxDailyDD    = 3.0;       // Freno DIARIO: % de perdida desde el equity de inicio del dia
input double   InpRefEquityManual = 0.0;     // > 0: fija a mano la referencia del freno total (0 = no tocar)
input bool     InpRearmarFrenos = false;     // true = rearmar un freno saltado (volver a false despues)
input bool     InpFrenosEnTester = false;    // Activar los frenos dentro del Strategy Tester (prueba)

input group "====== REPARTO CON LA 012 (lo decide Mariel) ======"
input double   InpTopeNocionalConjunto = 100.0; // Tope del nocional abierto en NDX, todos los magics (% equity)

input group "====== DIARIO Y AVISOS ======"
input string   InpHoraLatido    = "23:30";   // Hora servidor del latido diario (HH:MM)
input bool     InpNotificarPush = true;      // Push al movil en avisos (requiere MetaQuotes ID)

input group "====== EJECUCION ======"
input int      InpMagic         = 100030;    // Magic Number (030)
input int      InpDesviacionPts = 30;        // Desviacion maxima (puntos)
input bool     InpDiagnostico   = true;      // Escribir 030_diagnostico.csv (carpeta comun)

//--- objetos de trading
CTrade         g_trade;
CPositionInfo  g_pos;

//--- series del propio simbolo (velas cerradas, cronologicas: [0] = la mas vieja)
MqlRates       g_velas[];
int            g_n = 0;

//--- VIX por vela NDX (alineado a g_velas; EMPTY_VALUE = sin dato)
double         g_vix[];

//--- serie del VIX en memoria (CSV de respaldo o descarga del CBOE), ordenada por fecha
datetime       g_csvT[];
double         g_csvC[];
int            g_csvN = 0;
bool           g_csvCargado = false;
bool           g_usarSimbolo = true;        // fuente activa en el tester: simbolo (true) o CSV (false)
bool           g_avisoFallback = false;

//--- estado comun
datetime       g_ultimaVela = 0;
int            g_hDiag = INVALID_HANDLE;

//--- estado de la version real
bool           g_tester = false;
bool           g_frenosActivos = false;
bool           g_pendiente = false;         // vela nueva a la espera del VIX
datetime       g_velaPendiente = 0;         // time de esa vela D1
datetime       g_pendienteDesde = 0;        // cuando abrio (para medir el retraso)
datetime       g_ultimoIntentoWeb = 0;      // ultimo intento del historico (CSV)
datetime       g_ultimoIntentoJSON = 0;     // ultimo intento del cierre del dia (JSON)
datetime       g_ultimaFechaCSV = 0;        // ultima fecha que vino del historico (no del JSON)
datetime       g_dqT[];                     // cierres tomados del JSON pendientes de confirmar con el historico
double         g_dqC[];
int            g_dqN = 0;
datetime       g_ultimoLatido = 0;          // fecha del ultimo latido
bool           g_primerTimer = true;
int            g_frenoEstado = 0;           // 0 libre, 1 total, 2 diario (espejo de la variable global)
string         g_gvRefEq, g_gvRefT, g_gvDiaEq, g_gvDiaT, g_gvFreno;

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpPctEntrada <= InpPctSalida || InpPctEntrada > 100 || InpPctSalida < 0)
   {
      Print("030: percentiles incoherentes (entrada debe ser > salida)");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpVentana < 2 || InpRodante < InpMinRodante || InpMinRodante < 2)
   {
      Print("030: ventanas incoherentes");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpMaxTotalDD <= 0 || InpMaxDailyDD <= 0 || InpTopeNocionalConjunto <= 0)
   {
      Print("030: los frenos y el tope conjunto deben ser > 0");
      return(INIT_PARAMETERS_INCORRECT);
   }

   g_tester        = (bool)MQLInfoInteger(MQL_TESTER);
   g_frenosActivos = (!g_tester || InpFrenosEnTester);

   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints(InpDesviacionPts);
   g_trade.SetTypeFilling(ORDER_FILLING_IOC);
   g_trade.SetAsyncMode(false);

   ArraySetAsSeries(g_velas, false);

   //--- nombres de las variables globales (llevan el magic)
   string pre = StringFormat("TIS030_%d_", InpMagic);
   g_gvRefEq = pre + "REF_EQ"; g_gvRefT = pre + "REF_T";
   g_gvDiaEq = pre + "DIA_EQ"; g_gvDiaT = pre + "DIA_T";
   g_gvFreno = pre + "FRENO";

   //--- prueba opcional del parser del CBOE (fichero en la carpeta comun, formato MM/DD/YYYY)
   if(InpProbarParser != "")
      ProbarParserCBOE(InpProbarParser);

   //--- fuente del VIX
   g_usarSimbolo = false;
   if(g_tester)
   {
      //--- igual que la version de backtest: simbolo VIX.N y, si no, CSV
      if(!InpForzarCSV)
      {
         if(SymbolSelect(InpSimboloVIX, true) && (bool)SymbolInfoInteger(InpSimboloVIX, SYMBOL_EXIST))
         {
            g_usarSimbolo = true;
            MqlRates tmp[];
            CopyRates(InpSimboloVIX, PERIOD_D1, 0, 10, tmp);   // dispara la sincronizacion del historico
         }
         else
            Print("030: el simbolo ", InpSimboloVIX, " no existe -> se usara el CSV ", InpFicheroVIX);
      }
      if(!g_usarSimbolo && !CargarCSV())
      {
         Print("030: sin fuente de VIX (ni simbolo ni CSV). Abortando.");
         return(INIT_FAILED);
      }
   }
   else
   {
      //--- real: la serie vive en memoria; arranca con el CSV de respaldo (si lo hay) y se completa del CBOE
      if(!CargarCSV())
         Print("030: sin ", InpFicheroVIX, " todavia; se descargara del CBOE en el primer intento");
      else
         Print("030: respaldo cargado, ultimo VIX ", TimeToString(g_csvT[g_csvN - 1], TIME_DATE),
               " close ", DoubleToString(g_csvC[g_csvN - 1], 2));
      if(StringFind(_Symbol, "NDX") < 0)
         Print("030 AVISO: este EA se valido sobre NDX y el grafico es ", _Symbol);
   }

   //--- frenos: referencia persistida, rearme a mano
   if(g_frenosActivos)
      InicializarFrenos();

   if(InpDiagnostico)
   {
      g_hDiag = FileOpen("030_diagnostico.csv", FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(g_hDiag != INVALID_HANDLE)
         FileWriteString(g_hDiag, "fecha_vela,close,vix,rv21,vrp,q_entrada,q_salida,n_validos,atr14,entrada,salida,en_pos,accion,lotes\n");
   }

   g_ultimaVela = 0;
   g_pendiente = false;
   if(!g_tester)
   {
      g_primerTimer = true;
      EventSetTimer(5);                        // primer timer enseguida (comprueba el acceso al CBOE); luego InpTimerSeg
   }

   Print("030 EA VIVO === TIS 030 VRP NDX LIVE v1.00 === ", _Symbol, " | ", (g_tester ? "TESTER" : "REAL"),
         " | VIX desde ", (g_tester ? (g_usarSimbolo ? InpSimboloVIX : InpFicheroVIX) : "CBOE (" + InpFicheroVIX + ")"),
         " | p", InpPctEntrada, "/p", InpPctSalida, " ventana ", InpVentana, " rodante ", InpRodante,
         " max_barras ", InpMaxBarras, " | riesgo ", InpRiesgoPct, "% x ", InpKATR, "ATR | magic ", InpMagic,
         " | frenos ", (g_frenosActivos ? "ON" : "OFF"), " total ", InpMaxTotalDD, "% dia ", InpMaxDailyDD,
         "% | tope conjunto ", InpTopeNocionalConjunto, "%");
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(!g_tester) EventKillTimer();
   if(g_hDiag != INVALID_HANDLE) { FileClose(g_hDiag); g_hDiag = INVALID_HANDLE; }
   Print("030: EA detenido (motivo ", reason, ")");
}

//+------------------------------------------------------------------+
//| OnTick                                                           |
//+------------------------------------------------------------------+
void OnTick()
{
   if(g_frenosActivos && !ComprobarFrenos())
      return;

   if(g_tester)
   {
      //--- identico a la version de backtest
      if(!EsVelaNueva()) return;
      if(!CargarVelas()) return;
      if(!ActualizarVIX()) return;
      EvaluarRegla();
      return;
   }

   //--- real
   if(EsVelaNueva())
   {
      if(g_pendiente)
         AvisarVelaNoOperada();
      g_pendiente      = true;
      g_velaPendiente  = g_ultimaVela;
      g_pendienteDesde = TimeCurrent();
   }
   if(g_pendiente)
      IntentarEvaluar();
}

//+------------------------------------------------------------------+
//| OnTimer (solo en real): reintentos del VIX, frenos y latido       |
//+------------------------------------------------------------------+
void OnTimer()
{
   if(g_tester) return;
   if(g_primerTimer)
   {
      g_primerTimer = false;
      EventKillTimer();
      EventSetTimer(InpTimerSeg);
      Print("030: comprobando el acceso al CBOE...");
      DescargarCBOE();
   }
   if(g_frenosActivos)
      ComprobarFrenos();
   //--- cierre del dia en curso (fuente primaria) a partir de InpHoraCierreVIX
   datetime D = Fecha(iTime(_Symbol, PERIOD_D1, 0));
   if(D > 0 && !TieneVIXDe(D) && TimeCurrent() >= D + SegundosDe(InpHoraCierreVIX, 23, 20))
      ObtenerVIXHoy(D);
   //--- verificacion: si hay cierres del JSON sin confirmar, pedir el historico (como mucho una vez por hora)
   if(g_dqN > 0 && TimeCurrent() - g_ultimoIntentoWeb >= 4 * InpTimerSeg)
      DescargarCBOE();
   if(g_pendiente && g_frenoEstado == 0)
      IntentarEvaluar();
   Latido();
}

//+------------------------------------------------------------------+
bool EsVelaNueva()
{
   datetime t = iTime(_Symbol, PERIOD_D1, 0);
   if(t == g_ultimaVela)
      return false;
   g_ultimaVela = t;
   return true;
}

//+------------------------------------------------------------------+
//| Copia TODAS las velas D1 cerradas (desde la 1 hacia atras) en      |
//| orden cronologico. El ATR Wilder necesita la recursion completa.  |
//+------------------------------------------------------------------+
bool CargarVelas()
{
   int total = Bars(_Symbol, PERIOD_D1);
   if(total < 2)
      return false;
   int n = CopyRates(_Symbol, PERIOD_D1, 1, total - 1, g_velas);
   if(n < 2)
   {
      Print("030: CopyRates del simbolo devolvio ", n, " (error ", GetLastError(), ")");
      return false;
   }
   g_n = n;
   return true;
}

//+------------------------------------------------------------------+
//| Fecha de calendario (00:00) de un datetime                        |
//+------------------------------------------------------------------+
datetime Fecha(datetime t) { return (datetime)(t - (t % 86400)); }

//+------------------------------------------------------------------+
//| Carga el CSV de respaldo en g_csvT/g_csvC (ordenado por fecha)    |
//+------------------------------------------------------------------+
bool CargarCSV()
{
   if(g_csvCargado)
      return (g_csvN > 0);
   int h = FileOpen(InpFicheroVIX, FILE_READ | FILE_CSV | FILE_ANSI | FILE_SHARE_READ, ',');
   if(h == INVALID_HANDLE)
   {
      Print("030: no se puede abrir MQL5\\Files\\", InpFicheroVIX, " (error ", GetLastError(), ")");
      return false;
   }
   ArrayResize(g_csvT, 0); ArrayResize(g_csvC, 0);
   int k = 0, cap = 0;
   while(!FileIsEnding(h))
   {
      string sFecha = FileReadString(h);
      if(FileIsEnding(h) && sFecha == "") break;
      string sO = FileReadString(h);
      string sH = FileReadString(h);
      string sL = FileReadString(h);
      string sC = FileReadString(h);
      if(sFecha == "date" || sFecha == "") continue;      // cabecera / linea vacia
      datetime t = StringToTime(sFecha);
      if(t <= 0) continue;
      if(k >= cap) { cap += 2048; ArrayResize(g_csvT, cap); ArrayResize(g_csvC, cap); }
      g_csvT[k] = Fecha(t);
      g_csvC[k] = StringToDouble(sC);
      k++;
   }
   FileClose(h);
   ArrayResize(g_csvT, k); ArrayResize(g_csvC, k);
   g_csvN = k;
   g_csvCargado = true;
   if(k > 0) g_ultimaFechaCSV = g_csvT[k - 1];
   Print("030: VIX cargado del CSV: ", k, " filas (", (k > 0 ? TimeToString(g_csvT[0], TIME_DATE) : "-"),
         " -> ", (k > 0 ? TimeToString(g_csvT[k - 1], TIME_DATE) : "-"), ")");
   return (k > 0);
}

//+------------------------------------------------------------------+
//| Asigna a cada vela NDX el cierre del VIX de su MISMA fecha.        |
//| Replica pandas: v.reindex(df.index.normalize()).ffill()           |
//|  - coincidencia exacta de fecha -> ese valor                      |
//|  - sin coincidencia -> el valor asignado a la vela NDX anterior   |
//|    (los dias del VIX que no son velas NDX NO se usan)             |
//+------------------------------------------------------------------+
bool ActualizarVIX()
{
   datetime srcT[]; double srcC[]; int m = 0;

   if(g_usarSimbolo)
   {
      MqlRates rv[];
      ArraySetAsSeries(rv, false);
      datetime t0 = Fecha(g_velas[0].time) - 40 * 86400;
      datetime t1 = Fecha(g_velas[g_n - 1].time) + 86399;
      int got = CopyRates(InpSimboloVIX, PERIOD_D1, t0, t1, rv);
      if(got > 0)
      {
         ArrayResize(srcT, got); ArrayResize(srcC, got);
         for(int i = 0; i < got; i++) { srcT[i] = Fecha(rv[i].time); srcC[i] = rv[i].close; }
         m = got;
      }
      else
      {
         if(!g_avisoFallback)
         {
            Print("030: CopyRates(", InpSimboloVIX, ") no devuelve datos (error ", GetLastError(),
                  ") -> respaldo CSV ", InpFicheroVIX);
            g_avisoFallback = true;
         }
         if(!CargarCSV()) return false;
         g_usarSimbolo = false;
      }
   }
   if(!g_usarSimbolo)
   {
      if(!CargarCSV()) return false;
      m = g_csvN;
      ArrayResize(srcT, m); ArrayResize(srcC, m);
      ArrayCopy(srcT, g_csvT); ArrayCopy(srcC, g_csvC);
   }

   ArrayResize(g_vix, g_n);
   int j = 0;
   double ultimo = EMPTY_VALUE;
   for(int i = 0; i < g_n; i++)
   {
      datetime d = Fecha(g_velas[i].time);
      while(j < m && srcT[j] < d) j++;          // dias del VIX sin vela NDX: se saltan (no actualizan 'ultimo')
      if(j < m && srcT[j] == d)
         ultimo = srcC[j];
      g_vix[i] = ultimo;                         // ffill desde la vela NDX anterior
   }
   return true;
}

//+------------------------------------------------------------------+
//| ATR Wilder de TODA la serie: ewm(alpha=1/n, adjust=False) sobre   |
//| TR, sembrado en TR[0] = high-low (pandas salta el NaN del cierre  |
//| previo). Devuelve el valor de la ultima vela cerrada; EMPTY_VALUE |
//| si hay menos de n velas (min_periods).                            |
//+------------------------------------------------------------------+
double ATRWilderUltimo(int n)
{
   if(g_n < n) return EMPTY_VALUE;
   double a = 1.0 / n;
   double atr = g_velas[0].high - g_velas[0].low;
   for(int i = 1; i < g_n; i++)
   {
      double pc = g_velas[i - 1].close;
      double tr = MathMax(g_velas[i].high - g_velas[i].low,
                  MathMax(MathAbs(g_velas[i].high - pc), MathAbs(g_velas[i].low - pc)));
      atr = (1.0 - a) * atr + a * tr;
   }
   return atr;
}

//+------------------------------------------------------------------+
//| VRP de la vela i (indice cronologico). EMPTY_VALUE si no existe.  |
//+------------------------------------------------------------------+
double VRP(int i, int ventana)
{
   if(i < ventana) return EMPTY_VALUE;                 // hacen falta 'ventana' retornos = ventana+1 cierres
   if(g_vix[i] == EMPTY_VALUE) return EMPTY_VALUE;
   double r[]; ArrayResize(r, ventana);
   double suma = 0.0;
   for(int k = 0; k < ventana; k++)
   {
      int idx = i - ventana + 1 + k;
      if(g_velas[idx].close <= 0 || g_velas[idx - 1].close <= 0) return EMPTY_VALUE;
      r[k] = MathLog(g_velas[idx].close / g_velas[idx - 1].close);
      suma += r[k];
   }
   double media = suma / ventana, ss = 0.0;
   for(int k = 0; k < ventana; k++) ss += (r[k] - media) * (r[k] - media);
   double rv = MathSqrt(ss / (ventana - 1)) * MathSqrt(252.0) * 100.0;
   double vix = g_vix[i];
   return vix * vix / 12.0 - rv * rv / 12.0;
}

//+------------------------------------------------------------------+
//| Cuantil con interpolacion lineal (pandas default) sobre v[0..n-1] |
//+------------------------------------------------------------------+
double CuantilLineal(const double &v[], int n, double q)
{
   if(n <= 0) return EMPTY_VALUE;
   if(n == 1) return v[0];
   double pos = q * (n - 1);
   int lo = (int)MathFloor(pos);
   if(lo >= n - 1) return v[n - 1];
   double fr = pos - lo;
   return v[lo] + fr * (v[lo + 1] - v[lo]);
}

//+------------------------------------------------------------------+
//| Posicion abierta de este EA en este simbolo (ticket o 0)          |
//+------------------------------------------------------------------+
ulong TicketPosicion()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol() == _Symbol && g_pos.Magic() == InpMagic)
         return g_pos.Ticket();
   return 0;
}

//+------------------------------------------------------------------+
//| Numero de posiciones de este EA (debe ser 0 o 1)                  |
//+------------------------------------------------------------------+
int ContarPosiciones()
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol() == _Symbol && g_pos.Magic() == InpMagic)
         c++;
   return c;
}

//+------------------------------------------------------------------+
//| Nocional ya abierto en este simbolo por OTROS magics (la 012,     |
//| operaciones manuales...), a precio actual                         |
//+------------------------------------------------------------------+
double NocionalOtros()
{
   double contrato = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   double precio   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double total = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol() == _Symbol && g_pos.Magic() != InpMagic)
         total += g_pos.Volume() * contrato * precio;
   return total;
}

//+------------------------------------------------------------------+
//| Lotes segun riesgo1pct_2atr: f = min(1, riesgo/(k*ATR/precio))    |
//| nocional = f * equity ; lotes = nocional / (precio * contrato)    |
//| (identico a la version de backtest)                               |
//+------------------------------------------------------------------+
double CalcularLotes(double atrPrev, double precio, double &fOut)
{
   double equity   = AccountInfoDouble(ACCOUNT_EQUITY);
   double contrato = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   double step     = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double lotMin   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double lotMax   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double f = 1.0;                                         // tope: 100 % del equity, nunca apalanca
   if(atrPrev != EMPTY_VALUE && atrPrev > 0 && precio > 0)
      f = MathMin(1.0, (InpRiesgoPct / 100.0) / (InpKATR * atrPrev / precio));
   fOut = f;
   double nocional = f * equity;
   double lotes = nocional / (precio * contrato);
   if(step > 0) lotes = MathRound(lotes / step) * step;    // al step mas cercano (el motor no redondea)
   lotes = MathMax(lotes, lotMin);
   lotes = MathMin(lotes, lotMax);
   return NormalizeDouble(lotes, 2);
}

//+------------------------------------------------------------------+
//| Reparto con la 012: recorta los lotes al hueco que deja el tope   |
//| conjunto. Devuelve 0 si el hueco es menor que el lote minimo.     |
//| Si no hay nada mas abierto en NDX y el tope es >= 100, no cambia  |
//| nada (el sizing de la 030 ya esta acotado al 100 % del equity).   |
//+------------------------------------------------------------------+
double AplicarTopeConjunto(double lotes, double precio)
{
   double equity   = AccountInfoDouble(ACCOUNT_EQUITY);
   double contrato = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   double step     = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double lotMin   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double otros    = NocionalOtros();
   double tope     = equity * InpTopeNocionalConjunto / 100.0;
   double mio      = lotes * precio * contrato;
   if(otros + mio <= tope + 0.01)
      return lotes;
   double hueco = tope - otros;
   double lotesHueco = 0.0;
   if(hueco > 0 && precio > 0 && contrato > 0)
   {
      lotesHueco = hueco / (precio * contrato);
      if(step > 0) lotesHueco = MathFloor(lotesHueco / step) * step;   // hacia abajo: nunca por encima del tope
   }
   if(lotesHueco < lotMin - 1e-9)
   {
      Print("030 SIN HUECO: nocional abierto en ", _Symbol, " por otros magics ", DoubleToString(otros, 0),
            " + 030 ", DoubleToString(mio, 0), " > tope ", DoubleToString(tope, 0),
            " (", InpTopeNocionalConjunto, "% del equity). Hueco ", DoubleToString(hueco, 0), " < lote minimo. No entra.");
      return 0.0;
   }
   Print("030 REPARTO: otros magics ", DoubleToString(otros, 0), " + 030 ", DoubleToString(mio, 0),
         " > tope ", DoubleToString(tope, 0), " -> lotes ", DoubleToString(lotes, 2), " reducidos a ", DoubleToString(lotesHueco, 2));
   return NormalizeDouble(lotesHueco, 2);
}

//+------------------------------------------------------------------+
//| Evaluacion de la regla en la vela recien cerrada (g_velas[g_n-1]) |
//| (identica a la version de backtest salvo el tope conjunto, que    |
//| solo actua si hay otras posiciones en NDX)                        |
//+------------------------------------------------------------------+
void EvaluarRegla()
{
   int k = g_n - 1;
   double vrpK = VRP(k, InpVentana);
   double qE = EMPTY_VALUE, qS = EMPTY_VALUE;
   int nValidos = 0;

   //--- ventana rodante: los ultimos InpRodante valores de VRP (incluido el actual), solo los validos
   double win[]; ArrayResize(win, InpRodante);
   int desde = MathMax(0, k - InpRodante + 1);
   for(int i = desde; i <= k; i++)
   {
      double v = (i == k) ? vrpK : VRP(i, InpVentana);
      if(v != EMPTY_VALUE) win[nValidos++] = v;
   }
   bool senalValida = (vrpK != EMPTY_VALUE && nValidos >= InpMinRodante);
   if(senalValida)
   {
      ArrayResize(win, nValidos);
      ArraySort(win);
      qE = CuantilLineal(win, nValidos, InpPctEntrada / 100.0);
      qS = CuantilLineal(win, nValidos, InpPctSalida / 100.0);
   }
   bool entrada = senalValida && (vrpK > qE);
   bool salida  = senalValida && (vrpK < qS);

   double atrPrev = ATRWilderUltimo(InpATRPeriodo);
   string accion = "";
   double lotes = 0.0;

   //--- un solo trade a la vez: si hubiera mas de una posicion con este magic, algo va mal
   if(ContarPosiciones() > 1)
      Print("030 AVISO: hay ", ContarPosiciones(), " posiciones con el magic ", InpMagic, " en ", _Symbol, " (debe ser 1). Revisar a mano.");

   //--- 1) salida (por senal o por tiempo) en esta apertura
   ulong ticket = TicketPosicion();
   bool enPos = (ticket != 0);
   if(enPos)
   {
      datetime tEntrada = g_pos.Time();                                  // g_pos queda seleccionada en TicketPosicion()
      int barrasDesde = iBarShift(_Symbol, PERIOD_D1, tEntrada, false);  // 0 = entrada en la vela actual
      bool porTiempo = (InpMaxBarras > 0 && barrasDesde >= InpMaxBarras);
      if(salida || porTiempo)
      {
         if(g_trade.PositionClose(ticket))
         {
            accion = (salida ? "SALIDA_senal" : "SALIDA_tiempo");
            enPos = false;
            Print("030 ", accion, " ", TimeToString(g_velas[k].time, TIME_DATE), " VRP=", DoubleToString(vrpK, 3),
                  " q", InpPctSalida, "=", DoubleToString(qS, 3), " barras=", barrasDesde);
         }
         else
            Print("030: error cerrando #", ticket, ": ", g_trade.ResultRetcodeDescription());
      }
   }

   //--- 2) entrada en esta apertura (incluida la reentrada tras salida por tiempo)
   if(!enPos && entrada)
   {
      double precio = SymbolInfoDouble(_Symbol, SYMBOL_BID);          // = open de la vela nueva en el primer tick
      double f = 1.0;
      lotes = CalcularLotes(atrPrev, precio, f);
      if(!g_tester)
         lotes = AplicarTopeConjunto(lotes, precio);                   // reparto con la 012 (solo en real)
      if(lotes > 0)
      {
         string comentario = StringFormat("030 VRP=%.2f f=%.3f", vrpK, f);
         if(g_trade.Buy(lotes, _Symbol, 0.0, 0.0, 0.0, comentario))
         {
            accion = (accion == "" ? "ENTRADA" : accion + "+ENTRADA");
            Print("030 ENTRADA ", TimeToString(g_velas[k].time, TIME_DATE), " VRP=", DoubleToString(vrpK, 3),
                  " q", InpPctEntrada, "=", DoubleToString(qE, 3), " ATR=", DoubleToString(atrPrev, 2),
                  " f=", DoubleToString(f, 4), " lotes=", DoubleToString(lotes, 2), " @", DoubleToString(precio, 1));
         }
         else
            Print("030: error comprando: ", g_trade.ResultRetcodeDescription());
      }
   }

   //--- diagnostico por vela (para comparar con el motor Python)
   if(g_hDiag != INVALID_HANDLE)
   {
      FileWriteString(g_hDiag, StringFormat("%s,%.1f,%s,%s,%s,%s,%s,%d,%s,%d,%d,%d,%s,%.2f\n",
                      TimeToString(g_velas[k].time, TIME_DATE), g_velas[k].close,
                      (g_vix[k] == EMPTY_VALUE ? "" : DoubleToString(g_vix[k], 2)),
                      (vrpK == EMPTY_VALUE ? "" : DoubleToString(RVUltimo(k), 4)),
                      (vrpK == EMPTY_VALUE ? "" : DoubleToString(vrpK, 6)),
                      (qE == EMPTY_VALUE ? "" : DoubleToString(qE, 6)),
                      (qS == EMPTY_VALUE ? "" : DoubleToString(qS, 6)),
                      nValidos,
                      (atrPrev == EMPTY_VALUE ? "" : DoubleToString(atrPrev, 4)),
                      (entrada ? 1 : 0), (salida ? 1 : 0), (TicketPosicion() != 0 ? 1 : 0), accion, lotes));
      FileFlush(g_hDiag);
   }
}

//+------------------------------------------------------------------+
//| RV21 de la vela i (solo para el diagnostico)                      |
//+------------------------------------------------------------------+
double RVUltimo(int i)
{
   int v = InpVentana;
   if(i < v) return 0.0;
   double r[]; ArrayResize(r, v); double suma = 0.0;
   for(int k = 0; k < v; k++) { int idx = i - v + 1 + k; r[k] = MathLog(g_velas[idx].close / g_velas[idx - 1].close); suma += r[k]; }
   double media = suma / v, ss = 0.0;
   for(int k = 0; k < v; k++) ss += (r[k] - media) * (r[k] - media);
   return MathSqrt(ss / (v - 1)) * MathSqrt(252.0) * 100.0;
}

//==================================================================//
//                      VERSION REAL: VIX DEL CBOE                   //
//==================================================================//

//+------------------------------------------------------------------+
//| Fecha del ultimo VIX en memoria (0 si no hay)                     |
//+------------------------------------------------------------------+
datetime UltimaFechaVIX() { return (g_csvN > 0 ? g_csvT[g_csvN - 1] : 0); }

//+------------------------------------------------------------------+
//| Se tiene el VIX de la vela cerrada mas reciente? Basta con que la  |
//| serie llegue hasta esa fecha o mas alla: si la fecha exacta no    |
//| esta (festivo del CBOE con vela NDX), el ffill del motor es el    |
//| valor definitivo.                                                 |
//+------------------------------------------------------------------+
bool TieneVIXDe(datetime fechaVela) { return (g_csvN > 0 && UltimaFechaVIX() >= fechaVela); }

//+------------------------------------------------------------------+
//| Intenta evaluar la vela pendiente: si falta el VIX, lo pide al     |
//| CBOE (con el limite de InpTimerSeg entre intentos) y espera.      |
//+------------------------------------------------------------------+
void IntentarEvaluar()
{
   if(!CargarVelas()) return;
   datetime fechaNecesaria = Fecha(g_velas[g_n - 1].time);
   if(!TieneVIXDe(fechaNecesaria))
   {
      if(TimeCurrent() >= fechaNecesaria + SegundosDe(InpHoraCierreVIX, 23, 20))
         ObtenerVIXHoy(fechaNecesaria);                    // primero el cierre del dia (JSON)
      if(!TieneVIXDe(fechaNecesaria) && (g_ultimoIntentoWeb == 0 || TimeCurrent() - g_ultimoIntentoWeb >= InpTimerSeg))
         DescargarCBOE();                                  // luego el historico
      if(!TieneVIXDe(fechaNecesaria))
         return;                                           // sigue pendiente
   }
   if(!ActualizarVIX()) return;
   int retrasoMin = (int)((TimeCurrent() - g_pendienteDesde) / 60);
   if(retrasoMin >= 1)
      Print("030: VIX del ", TimeToString(fechaNecesaria, TIME_DATE), " disponible ", retrasoMin,
            " min despues de la apertura de la vela ", TimeToString(g_velaPendiente, TIME_DATE), "; se evalua ahora");
   g_pendiente = false;
   EvaluarRegla();
}

//+------------------------------------------------------------------+
void AvisarVelaNoOperada()
{
   datetime necesaria = (g_n > 0 ? Fecha(g_velas[g_n - 1].time) : 0);
   string msg = StringFormat("030 AVISO: la vela %s abrio y cerro sin recibir el VIX del %s (ultimo VIX en memoria %s). Esa vela NO se opero.",
                             TimeToString(g_velaPendiente, TIME_DATE), TimeToString(necesaria, TIME_DATE),
                             (g_csvN > 0 ? TimeToString(UltimaFechaVIX(), TIME_DATE) : "ninguno"));
   Print(msg);
   Avisar(msg);
}

//+------------------------------------------------------------------+
//| Parsea una linea del CSV del CBOE (o del respaldo). Acepta fechas |
//| MM/DD/YYYY (CBOE), YYYY-MM-DD y YYYY.MM.DD. Devuelve false en la  |
//| cabecera o en lineas vacias / mal formadas.                       |
//+------------------------------------------------------------------+
bool ParsearLineaCBOE(string linea, datetime &t, double &o, double &h, double &l, double &c)
{
   StringReplace(linea, "\r", "");
   StringTrimLeft(linea); StringTrimRight(linea);
   if(linea == "") return false;
   string campos[];
   if(StringSplit(linea, ',', campos) < 5) return false;
   string sF = campos[0];
   StringTrimLeft(sF); StringTrimRight(sF);
   if(sF == "") return false;
   ushort c0 = StringGetCharacter(sF, 0);
   if(c0 < '0' || c0 > '9') return false;                  // cabecera DATE,... / date,...
   int y = 0, m = 0, d = 0;
   if(StringFind(sF, "/") >= 0)
   {
      string p[];
      if(StringSplit(sF, '/', p) != 3) return false;        // MM/DD/YYYY
      m = (int)StringToInteger(p[0]); d = (int)StringToInteger(p[1]); y = (int)StringToInteger(p[2]);
   }
   else
   {
      string s2 = sF;
      StringReplace(s2, "-", ".");
      string p[];
      if(StringSplit(s2, '.', p) != 3) return false;        // YYYY.MM.DD / YYYY-MM-DD
      y = (int)StringToInteger(p[0]); m = (int)StringToInteger(p[1]); d = (int)StringToInteger(p[2]);
   }
   if(y < 1970 || m < 1 || m > 12 || d < 1 || d > 31) return false;
   t = StringToTime(StringFormat("%04d.%02d.%02d", y, m, d));
   if(t <= 0) return false;
   t = Fecha(t);
   o = StringToDouble(campos[1]); h = StringToDouble(campos[2]);
   l = StringToDouble(campos[3]); c = StringToDouble(campos[4]);
   return (c > 0);
}

//+------------------------------------------------------------------+
//| Parsea el texto completo del CSV del CBOE en velas (una por dia,  |
//| ordenadas, sin duplicados). Devuelve el numero de filas.          |
//+------------------------------------------------------------------+
int ParsearTextoCBOE(const string &texto, MqlRates &rates[])
{
   string lineas[];
   int nl = StringSplit(texto, '\n', lineas);
   ArrayResize(rates, 0);
   int k = 0, cap = 0, saltadas = 0;
   datetime anterior = 0;
   for(int i = 0; i < nl; i++)
   {
      datetime t; double o, h, l, c;
      if(!ParsearLineaCBOE(lineas[i], t, o, h, l, c)) continue;
      if(t <= anterior) { saltadas++; continue; }          // fuera de orden o duplicada
      if(k >= cap) { cap += 2048; ArrayResize(rates, cap); }
      rates[k].time = t; rates[k].open = o; rates[k].high = h; rates[k].low = l; rates[k].close = c;
      rates[k].tick_volume = 1; rates[k].spread = 0; rates[k].real_volume = 0;
      anterior = t;
      k++;
   }
   ArrayResize(rates, k);
   if(saltadas > 0) Print("030: parser CBOE: ", saltadas, " filas fuera de orden o duplicadas (saltadas)");
   return k;
}

//+------------------------------------------------------------------+
//| Descarga VIX_History.csv del CBOE, lo parsea y, si trae algo      |
//| nuevo, actualiza memoria + CSV de respaldo + simbolo VIX.N        |
//+------------------------------------------------------------------+
bool DescargarCBOE()
{
   g_ultimoIntentoWeb = TimeCurrent();
   char datos[]; char res[]; string cabeceras;
   ResetLastError();
   int codigo = WebRequest("GET", InpURLCBOE, "", 15000, datos, res, cabeceras);
   if(codigo == -1)
   {
      int err = GetLastError();
      if(err == 4014)
      {
         string msg = "030 AVISO: WebRequest NO autorizado. En el terminal: Herramientas -> Opciones -> Asesores Expertos -> "
                      "marcar 'Permitir WebRequest para las URL listadas' y anadir https://cdn.cboe.com";
         Print(msg);
         Avisar(msg);
      }
      else
         Print("030 AVISO: WebRequest fallo (error ", err, "). Se reintenta en ", InpTimerSeg / 60, " min.");
      return false;
   }
   if(codigo != 200)
   {
      Print("030 AVISO: el CBOE respondio HTTP ", codigo, ". Se reintenta en ", InpTimerSeg / 60, " min.");
      return false;
   }
   string texto = CharArrayToString(res, 0, WHOLE_ARRAY, CP_UTF8);
   MqlRates rates[];
   int n = ParsearTextoCBOE(texto, rates);
   if(n < 1000)
   {
      Print("030 AVISO: el fichero del CBOE trae solo ", n, " filas validas (", ArraySize(res), " bytes); se ignora.");
      return false;
   }
   datetime ultimaAntes = UltimaFechaVIX();
   if(rates[n - 1].time < g_ultimaFechaCSV)
   {
      Print("030 AVISO: el CBOE devuelve un historico mas viejo (", TimeToString(rates[n - 1].time, TIME_DATE),
            ") que el que ya se tenia (", TimeToString(g_ultimaFechaCSV, TIME_DATE), "); se ignora.");
      return false;
   }
   //--- verificacion de los cierres tomados del JSON
   VerificarDQ(rates, n);
   //--- memoria: el historico y, detras, los cierres del JSON que el historico aun no trae
   ArrayResize(g_csvT, n + g_dqN); ArrayResize(g_csvC, n + g_dqN);
   for(int i = 0; i < n; i++) { g_csvT[i] = rates[i].time; g_csvC[i] = rates[i].close; }
   int k = n;
   for(int i = 0; i < g_dqN; i++)
      if(g_dqT[i] > rates[n - 1].time) { g_csvT[k] = g_dqT[i]; g_csvC[k] = g_dqC[i]; k++; }
   ArrayResize(g_csvT, k); ArrayResize(g_csvC, k);
   g_csvN = k; g_csvCargado = true;
   g_ultimaFechaCSV = rates[n - 1].time;
   //--- respaldo y simbolo
   GuardarCSV(rates, n);
   ActualizarSimboloVIX(rates, n);
   Print("030: historico del CBOE descargado: ", n, " filas, ultimo ", TimeToString(rates[n - 1].time, TIME_DATE),
         " close ", DoubleToString(rates[n - 1].close, 2), (rates[n - 1].time > ultimaAntes ? " (NUEVO)" : " (sin cambios)"));
   return true;
}

//+------------------------------------------------------------------+
//| "HH:MM" -> segundos desde las 00:00 (con valor por defecto)       |
//+------------------------------------------------------------------+
int SegundosDe(string hhmm, int defH, int defM)
{
   int hh = defH, mm = defM;
   string p[];
   if(StringSplit(hhmm, ':', p) == 2) { hh = (int)StringToInteger(p[0]); mm = (int)StringToInteger(p[1]); }
   return hh * 3600 + mm * 60;
}

//+------------------------------------------------------------------+
//| JSON sin librerias: valor numerico de "clave": 123.45             |
//+------------------------------------------------------------------+
bool LeerNumeroJSON(const string &texto, string clave, double &valor)
{
   int pos = StringFind(texto, "\"" + clave + "\":");
   if(pos < 0) return false;
   pos += StringLen(clave) + 3;
   int fin = pos;
   while(fin < StringLen(texto))
   {
      ushort ch = StringGetCharacter(texto, fin);
      if(ch == ' ') { if(fin == pos) pos++; fin++; continue; }
      if((ch >= '0' && ch <= '9') || ch == '.' || ch == '-' || ch == '+' || ch == 'e' || ch == 'E') { fin++; continue; }
      break;
   }
   if(fin <= pos) return false;
   valor = StringToDouble(StringSubstr(texto, pos, fin - pos));
   return true;
}

//+------------------------------------------------------------------+
//| JSON sin librerias: valor de texto de "clave": "..."              |
//+------------------------------------------------------------------+
bool LeerCadenaJSON(const string &texto, string clave, string &valor)
{
   int pos = StringFind(texto, "\"" + clave + "\":");
   if(pos < 0) return false;
   int ini = StringFind(texto, "\"", pos + StringLen(clave) + 3);
   if(ini < 0) return false;
   int fin = StringFind(texto, "\"", ini + 1);
   if(fin < 0) return false;
   valor = StringSubstr(texto, ini + 1, fin - ini - 1);
   return true;
}

//+------------------------------------------------------------------+
//| Cierre del dia D desde la cotizacion retardada del CBOE (JSON).   |
//| Se acepta solo si last_trade_time es del dia D y >= 16:14 (NY).   |
//+------------------------------------------------------------------+
bool ObtenerVIXHoy(datetime D)
{
   if(g_ultimoIntentoJSON != 0 && TimeCurrent() - g_ultimoIntentoJSON < InpTimerSeg) return false;
   g_ultimoIntentoJSON = TimeCurrent();
   char datos[]; char res[]; string cabeceras;
   ResetLastError();
   int codigo = WebRequest("GET", InpURLCBOEHoy, "", 15000, datos, res, cabeceras);
   if(codigo == -1)
   {
      int err = GetLastError();
      if(err == 4014)
      {
         string msg = "030 AVISO: WebRequest NO autorizado. En el terminal: Herramientas -> Opciones -> Asesores Expertos -> "
                      "marcar 'Permitir WebRequest para las URL listadas' y anadir https://cdn.cboe.com";
         Print(msg);
         Avisar(msg);
      }
      else
         Print("030 AVISO: WebRequest del cierre del dia fallo (error ", err, "). Se reintenta en ", InpTimerSeg / 60, " min.");
      return false;
   }
   if(codigo != 200) { Print("030 AVISO: el CBOE (cierre del dia) respondio HTTP ", codigo); return false; }
   string texto = CharArrayToString(res, 0, WHOLE_ARRAY, CP_UTF8);
   double c = 0, o = 0, h = 0, l = 0; string ltt = "";
   if(!LeerNumeroJSON(texto, "close", c) || !LeerCadenaJSON(texto, "last_trade_time", ltt) || c <= 0)
   {
      Print("030 AVISO: el JSON del CBOE no trae close / last_trade_time (", StringLen(texto), " bytes)");
      return false;
   }
   if(!LeerNumeroJSON(texto, "open", o)) o = c;
   if(!LeerNumeroJSON(texto, "high", h)) h = c;
   if(!LeerNumeroJSON(texto, "low", l))  l = c;
   //--- last_trade_time = "2026-10-13T16:15:01"
   string sFecha = StringSubstr(ltt, 0, 10), sHora = StringSubstr(ltt, 11, 8);
   StringReplace(sFecha, "-", ".");
   datetime fechaLTT = Fecha(StringToTime(sFecha));
   int segLTT = SegundosDe(StringSubstr(sHora, 0, 5), 0, 0);
   if(fechaLTT != D || segLTT < 16 * 3600 + 14 * 60)
   {
      Print("030: cierre del dia aun no disponible (last_trade_time ", ltt, ", se esperaba el ", TimeToString(D, TIME_DATE), " >= 16:14)");
      return false;
   }
   if(g_csvN > 0 && UltimaFechaVIX() >= D) return true;      // ya lo teniamos (p. ej. del historico)
   //--- memoria (detras del ultimo) + pendiente de confirmar + VIX.N
   ArrayResize(g_csvT, g_csvN + 1); ArrayResize(g_csvC, g_csvN + 1);
   g_csvT[g_csvN] = D; g_csvC[g_csvN] = c; g_csvN++; g_csvCargado = true;
   ArrayResize(g_dqT, g_dqN + 1); ArrayResize(g_dqC, g_dqN + 1);
   g_dqT[g_dqN] = D; g_dqC[g_dqN] = c; g_dqN++;
   MqlRates r[1];
   r[0].time = D; r[0].open = o; r[0].high = h; r[0].low = l; r[0].close = c;
   r[0].tick_volume = 1; r[0].spread = 0; r[0].real_volume = 0;
   ActualizarSimboloVIX(r, 1);
   Print("030: VIX ", TimeToString(D, TIME_DATE), " = ", DoubleToString(c, 2), " (delayed_quotes, last_trade ", sHora,
         "); pendiente de confirmar con el historico");
   return true;
}

//+------------------------------------------------------------------+
//| Compara los cierres tomados del JSON con el historico recien      |
//| descargado. Difieren > 0,01 -> AVISO con los dos valores. Nunca   |
//| reabre ni cierra nada.                                            |
//+------------------------------------------------------------------+
void VerificarDQ(const MqlRates &rates[], int n)
{
   if(g_dqN == 0 || n == 0) return;
   datetime restT[]; double restC[]; int restN = 0;
   for(int i = 0; i < g_dqN; i++)
   {
      double hist = EMPTY_VALUE;
      for(int j = n - 1; j >= 0 && rates[j].time >= g_dqT[i]; j--)
         if(rates[j].time == g_dqT[i]) { hist = rates[j].close; break; }
      if(hist == EMPTY_VALUE)
      {
         if(rates[n - 1].time > g_dqT[i])
         {
            string m = StringFormat("030 AVISO: el historico del CBOE ya pasa del %s pero NO trae ese dia; se opero con el cierre del JSON %.2f. No se reabre nada.",
                                    TimeToString(g_dqT[i], TIME_DATE), g_dqC[i]);
            Print(m); Avisar(m);
            continue;                                          // resuelto (sin dato en el historico)
         }
         ArrayResize(restT, restN + 1); ArrayResize(restC, restN + 1);
         restT[restN] = g_dqT[i]; restC[restN] = g_dqC[i]; restN++;   // sigue pendiente
         continue;
      }
      if(MathAbs(hist - g_dqC[i]) > 0.01)
      {
         string m = StringFormat("030 AVISO: VIX %s: delayed_quotes %.2f vs historico %.2f (difieren %.2f). Se opero con %.2f; el historico manda desde ahora. No se reabre nada.",
                                 TimeToString(g_dqT[i], TIME_DATE), g_dqC[i], hist, MathAbs(hist - g_dqC[i]), g_dqC[i]);
         Print(m); Avisar(m);
      }
      else
         Print("030: VIX ", TimeToString(g_dqT[i], TIME_DATE), " = ", DoubleToString(hist, 2), " confirmado por el historico");
   }
   ArrayResize(g_dqT, restN); ArrayResize(g_dqC, restN);
   if(restN > 0) { ArrayCopy(g_dqT, restT); ArrayCopy(g_dqC, restC); }
   g_dqN = restN;
}

//+------------------------------------------------------------------+
//| Escribe MQL5\Files\VIX_D1.csv en el formato del respaldo           |
//| (date,open,high,low,close con YYYY.MM.DD)                         |
//+------------------------------------------------------------------+
void GuardarCSV(const MqlRates &rates[], int n)
{
   int h = FileOpen(InpFicheroVIX, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE)
   {
      Print("030 AVISO: no se puede escribir MQL5\\Files\\", InpFicheroVIX, " (error ", GetLastError(), ")");
      return;
   }
   FileWriteString(h, "date,open,high,low,close\n");
   for(int i = 0; i < n; i++)
      FileWriteString(h, StringFormat("%s,%.2f,%.2f,%.2f,%.2f\n", TimeToString(rates[i].time, TIME_DATE),
                      rates[i].open, rates[i].high, rates[i].low, rates[i].close));
   FileClose(h);
}

//+------------------------------------------------------------------+
//| Crea (si hace falta) el simbolo personalizado VIX.N y vuelca la   |
//| serie (misma receta que Importar_VIX_custom.mq5)                  |
//+------------------------------------------------------------------+
void ActualizarSimboloVIX(const MqlRates &rates[], int n)
{
   if(!(bool)SymbolInfoInteger(InpSimboloVIX, SYMBOL_EXIST))
   {
      if(!CustomSymbolCreate(InpSimboloVIX, "Custom\\Sentinel", NULL))
      {
         Print("030 AVISO: no se pudo crear el simbolo ", InpSimboloVIX, " (error ", GetLastError(), "); la regla sigue con la serie en memoria");
         return;
      }
      CustomSymbolSetString (InpSimboloVIX, SYMBOL_DESCRIPTION, "CBOE VIX - serie auxiliar Sentinel 030");
      CustomSymbolSetString (InpSimboloVIX, SYMBOL_CURRENCY_BASE, "USD");
      CustomSymbolSetString (InpSimboloVIX, SYMBOL_CURRENCY_PROFIT, "USD");
      CustomSymbolSetString (InpSimboloVIX, SYMBOL_CURRENCY_MARGIN, "USD");
      CustomSymbolSetInteger(InpSimboloVIX, SYMBOL_DIGITS, 2);
      CustomSymbolSetDouble (InpSimboloVIX, SYMBOL_POINT, 0.01);
      CustomSymbolSetDouble (InpSimboloVIX, SYMBOL_TRADE_TICK_SIZE, 0.01);
      CustomSymbolSetDouble (InpSimboloVIX, SYMBOL_TRADE_TICK_VALUE, 1.0);
      CustomSymbolSetDouble (InpSimboloVIX, SYMBOL_TRADE_CONTRACT_SIZE, 1.0);
      CustomSymbolSetDouble (InpSimboloVIX, SYMBOL_VOLUME_MIN, 1.0);
      CustomSymbolSetDouble (InpSimboloVIX, SYMBOL_VOLUME_STEP, 1.0);
      CustomSymbolSetInteger(InpSimboloVIX, SYMBOL_TRADE_MODE, SYMBOL_TRADE_MODE_DISABLED);
      CustomSymbolSetInteger(InpSimboloVIX, SYMBOL_CHART_MODE, SYMBOL_CHART_MODE_LAST);
      Print("030: simbolo ", InpSimboloVIX, " creado");
   }
   else if(!(bool)SymbolInfoInteger(InpSimboloVIX, SYMBOL_CUSTOM))
   {
      Print("030 AVISO: ", InpSimboloVIX, " existe y no es personalizado; no se toca");
      return;
   }
   int subidas = CustomRatesUpdate(InpSimboloVIX, rates, n);
   if(subidas < 0)
      Print("030 AVISO: CustomRatesUpdate(", InpSimboloVIX, ") fallo (error ", GetLastError(), ")");
   SymbolSelect(InpSimboloVIX, true);
}

//+------------------------------------------------------------------+
//| Prueba del parser con un fichero de la carpeta comun (formato      |
//| crudo del CBOE: DATE,OPEN,HIGH,LOW,CLOSE y MM/DD/YYYY)             |
//+------------------------------------------------------------------+
void ProbarParserCBOE(string fichero)
{
   int h = FileOpen(fichero, FILE_READ | FILE_TXT | FILE_ANSI | FILE_SHARE_READ | FILE_COMMON);
   if(h == INVALID_HANDLE)
   {
      Print("030 PRUEBA PARSER: no se puede abrir Common\\Files\\", fichero, " (error ", GetLastError(), ")");
      return;
   }
   string texto = "";
   while(!FileIsEnding(h))
      texto += FileReadString(h) + "\n";
   FileClose(h);
   MqlRates rates[];
   int n = ParsearTextoCBOE(texto, rates);
   if(n == 0) { Print("030 PRUEBA PARSER: 0 filas validas en ", fichero); return; }
   //--- valores conocidos: 16/03/2020 cierre 82.69 (maximo historico de cierre); 22/12/1993 cierre 9.31 (minimo historico; el 24 fue festivo)
   double c20200316 = EMPTY_VALUE, c19931222 = EMPTY_VALUE;
   datetime d1 = D'2020.03.16', d2 = D'1993.12.22';
   for(int i = 0; i < n; i++)
   {
      if(rates[i].time == d1) c20200316 = rates[i].close;
      if(rates[i].time == d2) c19931222 = rates[i].close;
   }
   Print("030 PRUEBA PARSER (", fichero, "): ", n, " filas, ", TimeToString(rates[0].time, TIME_DATE), " -> ",
         TimeToString(rates[n - 1].time, TIME_DATE), " | 2020.03.16 close=", DoubleToString(c20200316, 2),
         " (esperado 82.69) | 1993.12.22 close=", DoubleToString(c19931222, 2), " (esperado 9.31) | ultimo close=",
         DoubleToString(rates[n - 1].close, 2), " -> ",
         ((MathAbs(c20200316 - 82.69) < 0.005 && MathAbs(c19931222 - 9.31) < 0.005) ? "OK" : "FALLO"));
}

//==================================================================//
//                      FRENOS PERSISTENTES                          //
//==================================================================//

//+------------------------------------------------------------------+
//| Lee/fija la referencia del freno total y el estado del freno      |
//+------------------------------------------------------------------+
void InicializarFrenos()
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   //--- referencia del freno total: se fija UNA vez; los reinicios la respetan
   if(InpRefEquityManual > 0)
   {
      GlobalVariableSet(g_gvRefEq, InpRefEquityManual);
      GlobalVariableSet(g_gvRefT, (double)TimeCurrent());
      Print("030 FRENOS: referencia del freno total fijada A MANO en ", DoubleToString(InpRefEquityManual, 2),
            " (pon InpRefEquityManual=0 para que no se vuelva a fijar en cada reinicio)");
   }
   else if(!GlobalVariableCheck(g_gvRefEq) || GlobalVariableGet(g_gvRefEq) <= 0)
   {
      GlobalVariableSet(g_gvRefEq, equity);
      GlobalVariableSet(g_gvRefT, (double)TimeCurrent());
      Print("030 FRENOS: primera vez: referencia del freno total = equity actual ", DoubleToString(equity, 2));
   }
   else
      Print("030 FRENOS: referencia del freno total recuperada: ", DoubleToString(GlobalVariableGet(g_gvRefEq), 2),
            " (fijada el ", TimeToString((datetime)GlobalVariableGet(g_gvRefT), TIME_DATE | TIME_MINUTES), "); NO se recalibra");
   //--- estado del freno
   g_frenoEstado = (GlobalVariableCheck(g_gvFreno) ? (int)GlobalVariableGet(g_gvFreno) : 0);
   if(g_frenoEstado != 0)
   {
      if(InpRearmarFrenos)
      {
         GlobalVariableSet(g_gvFreno, 0);
         g_frenoEstado = 0;
         Print("030 FRENOS: freno REARMADO a mano. Vuelve a poner InpRearmarFrenos=false.");
      }
      else
         Print("030 FRENOS: freno ", (g_frenoEstado == 1 ? "TOTAL" : "DIARIO"),
               " SALTADO en una sesion anterior: el EA NO opera hasta rearmar (InpRearmarFrenos=true)");
   }
   else
      GlobalVariableSet(g_gvFreno, 0);
   //--- equity de inicio del dia (hora servidor), persistido
   ActualizarInicioDia(equity);
}

//+------------------------------------------------------------------+
void ActualizarInicioDia(double equity)
{
   double hoy = (double)Fecha(TimeCurrent());
   if(!GlobalVariableCheck(g_gvDiaT) || GlobalVariableGet(g_gvDiaT) != hoy || !GlobalVariableCheck(g_gvDiaEq))
   {
      GlobalVariableSet(g_gvDiaT, hoy);
      GlobalVariableSet(g_gvDiaEq, equity);
      if(!g_tester)
         Print("030 FRENOS: equity de inicio del dia ", TimeToString((datetime)hoy, TIME_DATE), " = ", DoubleToString(equity, 2));
   }
}

//+------------------------------------------------------------------+
//| Comprueba los dos frenos. Devuelve false si el EA no debe operar. |
//+------------------------------------------------------------------+
bool ComprobarFrenos()
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   ActualizarInicioDia(equity);
   if(g_frenoEstado != 0)
   {
      //--- ya saltado: por si quedo algo abierto (p. ej. cierre rechazado), insistir
      if(TicketPosicion() != 0) CerrarTodo("freno ya saltado");
      return false;
   }
   double refEq = GlobalVariableGet(g_gvRefEq);
   double diaEq = GlobalVariableGet(g_gvDiaEq);
   double ddTotal = (refEq > 0 ? (refEq - equity) / refEq * 100.0 : 0.0);
   double ddDia   = (diaEq > 0 ? (diaEq - equity) / diaEq * 100.0 : 0.0);
   if(ddTotal > InpMaxTotalDD)
   {
      DispararFreno(1, StringFormat("030 FRENO TOTAL: equity %.2f, %.2f%% por debajo de la referencia %.2f (limite %.1f%%). Posicion cerrada. EA PARADO hasta rearmar.",
                                    equity, ddTotal, refEq, InpMaxTotalDD));
      return false;
   }
   if(ddDia > InpMaxDailyDD)
   {
      DispararFreno(2, StringFormat("030 FRENO DIARIO: equity %.2f, %.2f%% por debajo del inicio del dia %.2f (limite %.1f%%). Posicion cerrada. EA PARADO hasta rearmar.",
                                    equity, ddDia, diaEq, InpMaxDailyDD));
      return false;
   }
   return true;
}

//+------------------------------------------------------------------+
void DispararFreno(int tipo, string msg)
{
   g_frenoEstado = tipo;
   GlobalVariableSet(g_gvFreno, tipo);
   CerrarTodo(tipo == 1 ? "freno total" : "freno diario");
   Print(msg);
   Avisar(msg);
}

//+------------------------------------------------------------------+
void CerrarTodo(string motivo)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol() == _Symbol && g_pos.Magic() == InpMagic)
      {
         if(g_trade.PositionClose(g_pos.Ticket()))
            Print("030 CERRADA #", g_pos.Ticket(), " [", motivo, "]");
         else
            Print("030: error cerrando #", g_pos.Ticket(), " [", motivo, "]: ", g_trade.ResultRetcodeDescription());
      }
}

//==================================================================//
//                      DIARIO Y AVISOS                              //
//==================================================================//

//+------------------------------------------------------------------+
void Avisar(string msg)
{
   if(!InpNotificarPush || g_tester) return;
   if(!SendNotification(msg))
      Print("030: no se pudo enviar el push (error ", GetLastError(), ")");
}

//+------------------------------------------------------------------+
//| Latido diario a InpHoraLatido (hora servidor); el timer manda uno  |
//| por dia aunque no haya ticks (fin de semana incluido)             |
//+------------------------------------------------------------------+
void Latido()
{
   datetime ahora = TimeCurrent();
   datetime hoy = Fecha(ahora);
   if(g_ultimoLatido == hoy) return;
   if(ahora < hoy + SegundosDe(InpHoraLatido, 23, 30)) return;
   g_ultimoLatido = hoy;

   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double refEq  = (GlobalVariableCheck(g_gvRefEq) ? GlobalVariableGet(g_gvRefEq) : 0);
   double diaEq  = (GlobalVariableCheck(g_gvDiaEq) ? GlobalVariableGet(g_gvDiaEq) : 0);
   double ddTotal = (refEq > 0 ? (refEq - equity) / refEq * 100.0 : 0.0);
   double ddDia   = (diaEq > 0 ? (diaEq - equity) / diaEq * 100.0 : 0.0);
   string freno = (g_frenoEstado == 0 ? "OK" : (g_frenoEstado == 1 ? "SALTADO TOTAL" : "SALTADO DIARIO"));
   string pos = "NO";
   ulong ticket = TicketPosicion();
   if(ticket != 0)
      pos = StringFormat("SI %.2f lotes desde %s (%.2f $)", g_pos.Volume(), TimeToString(g_pos.Time(), TIME_DATE), g_pos.Profit() + g_pos.Swap());
   string vix = (g_csvN > 0 ? TimeToString(UltimaFechaVIX(), TIME_DATE) + " (" + DoubleToString(g_csvC[g_csvN - 1], 2) +
                 (g_dqN > 0 && g_dqT[g_dqN - 1] == UltimaFechaVIX() ? ", JSON sin confirmar" : "") + ")" : "ninguno");
   Print(StringFormat("030 LATIDO %s | equity %.2f | freno %s (DD total %.2f%% de %.0f, dia %.2f%%) | ultimo VIX %s | posicion %s | vela pendiente %s",
                      TimeToString(ahora, TIME_DATE | TIME_MINUTES), equity, freno, ddTotal, refEq, ddDia, vix, pos,
                      (g_pendiente ? "SI (" + TimeToString(g_velaPendiente, TIME_DATE) + ")" : "no")));
}
//+------------------------------------------------------------------+
