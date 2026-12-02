//+------------------------------------------------------------------+
//|  TIS_076_KING_KELTNER.mq5                                        |
//|  Estrategia 076 - King Keltner (Pruitt & Hill 2003) sobre        |
//|  XAUUSD y XAGUSD (CFD de Darwinex). EA de PRODUCCION:            |
//|  UN grafico por simbolo, InpPesoCartera = 0.5 en cada uno.       |
//|  Sirve tambien para el Strategy Tester (InpModoEjecucion = 0).   |
//|                                                                  |
//|  Fuente: Pruitt & Hill, "Building Winning Trading Systems with   |
//|  TradeStation" (Wiley 2003), cap. 6.                             |
//|  Senal Python (la verdad):                                       |
//|    codigo/estrategias/076_king_keltner_metales_energia.py        |
//|    -> codigo/estrategias/libreria/doc_king_keltner.py (n=40,k=1) |
//|    ejecucion: codigo/sentinel/ejecucion.py (_simular)            |
//|                                                                  |
//|  Regla literal (velas D1 CERRADAS; k = la ultima cerrada):       |
//|    centro(k) = SMA40 del precio tipico (H+L+C)/3                 |
//|    rango(k)  = media SIMPLE de 40 rangos verdaderos (TR(0)=H-L)  |
//|    Plano: si centro(k) > centro(k-1) -> orden STOP de COMPRA en  |
//|           centro(k) + k*rango(k), activa toda la vela de hoy;    |
//|           si centro(k) < centro(k-1) -> STOP de VENTA en         |
//|           centro(k) - k*rango(k). (Nunca las dos a la vez.)      |
//|    InpSoloLargos = true (DEFECTO, decision 2026-10-25): sin la   |
//|      pata corta -> nunca nivel corto, SELL STOP ni corto, en los |
//|      dos modos. false = los dos lados del libro.                 |
//|    Fill: en el nivel, o en la APERTURA si abre mas alla (hueco). |
//|    En posicion: stop de salida en centro(k) (punto de            |
//|      liquidacion), puesto desde el CIERRE de la vela de entrada: |
//|      el dia de la entrada NO hay stop. Hueco a traves del stop = |
//|      salida en la apertura.                                      |
//|    El dia en que se sale NO se vuelve a entrar.                  |
//|    Todo sobre el BID (las velas del motor son BID).              |
//|                                                                  |
//|  InpModoEjecucion:                                               |
//|   0 = COMO EL MOTOR (paridad): el EA vigila los niveles sobre el |
//|       bid en cada tick y manda ordenes a MERCADO (sin pendientes |
//|       ni SL en el servidor). El hueco de apertura se ejecuta en  |
//|       la primera cotizacion de la vela. Patron REGLA_KING_KELTNER|
//|       de experts/paridad_cartera/TIS_Libreria.mq5.               |
//|   1 = PRODUCCION (como la pata R_KK del maestro                  |
//|       experts/cartera_reto/TIS_Cartera_RETO.mq5, copiada del     |
//|       molde ZQYJ): orden BUY/SELL STOP en el servidor con        |
//|       caducidad a InpHoraLimpieza:InpMinLimpieza (23:50), SL en  |
//|       el centro desde el dia siguiente a la entrada, huecos de   |
//|       apertura ejecutados a InpHoraLiquida (10:00 servidor,      |
//|       Londres liquido) y limpieza de SL y ordenes antes del      |
//|       rollover. Si el broker rechaza la orden STOP, la entrada   |
//|       pasa a las 10:00; si rechaza el SL, el EA lo vigila.       |
//|       Como el maestro, el modo 1 va por TIMER de 60 s (tambien   |
//|       en el tester) y solo actua EN SESION con cotizacion viva:  |
//|       la vela D1 empieza a las 00:00 y la sesion a las 01:00, y  |
//|       en el tick de las 00:00 el servidor rechaza todo (10018).  |
//|                                                                  |
//|  Tamano riesgo1pct_2atr (ejecucion.py):                          |
//|    f = min(InpTope, riesgo% / (k_atr * ATR14(k) / precio))       |
//|        * InpPesoCartera                                          |
//|    lotes = f * equity / (precio * contrato), al step del simbolo |
//|  ATR14 Wilder recursivo desde la primera vela. Precio = el px de |
//|  entrada del motor: max(nivel, open) en largo / min en corto     |
//|  (modo 0), el nivel de la orden STOP o el bid del fill (modo 1). |
//|  El ATR SOLO dimensiona.                                         |
//|                                                                  |
//|  Especificacion comun: reportes/entrega_reto_2026-10/ESPEC_EA.md |
//|  Esqueleto: experts/073_DOBLE7_SMH/TIS_073_DOBLE7_SMH.mq5        |
//+------------------------------------------------------------------+
#property copyright "Trade It Simple - Sentinel"
#property link      "https://tradeitsimplesolutions.com"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>

enum ENUM_MODO_076
{
   MODO_MOTOR      = 0,   // 0 = como el motor (paridad: niveles vigilados sobre el bid, ordenes a mercado)
   MODO_PRODUCCION = 1    // 1 = produccion (STOP y SL en el servidor, huecos a las 10:00, limpieza 23:50)
};

input group "====== 076 REGLA doc_king_keltner (canonica de la fuente - NO OPTIMIZAR) ======"
input int      InpKKn           = 40;        // n: SMA del precio tipico y media del rango verdadero
input double   InpKKk           = 1.0;       // k: multiplo del rango para los niveles de entrada
input bool     InpSoloLargos    = true;      // true = SOLO LARGOS (076 desde 2026-10-25): sin nivel corto, sin SELL STOP, nunca abre cortos

input group "====== TAMANO riesgo1pct_2atr ======"
input double   InpRiesgoPct     = 1.0;       // Riesgo por operacion (% del equity)
input double   InpKATR          = 2.0;       // Multiplo de ATR (stop implicito: SOLO dimensiona)
input int      InpATRPeriodo    = 14;        // Periodo del ATR Wilder
input double   InpTope          = 1.0;       // Fraccion maxima del equity (1 = nunca apalanca)
input double   InpPesoCartera   = 1.0;       // Peso de esta pata en la cartera (produccion: 0.5 por simbolo)

input group "====== EJECUCION ======"
input ENUM_MODO_076 InpModoEjecucion = MODO_PRODUCCION; // 0 = como el motor (paridad) / 1 = produccion
input string   InpSimbolo       = "";        // Simbolo a operar (vacio = el del grafico)
input int      InpMagic         = 100076;    // Magic Number (076)
input int      InpDesviacionPts = 30;        // Desviacion maxima (puntos)
input int      InpHoraLiquida   = 10;        // (modo 1) hora servidor a la que se ejecutan los huecos de apertura
input int      InpHoraLimpieza  = 23;        // (modo 1) a esta hora:minuto se quitan SL y ordenes STOP (rollover)
input int      InpMinLimpieza   = 50;

input group "====== AVISOS Y PARIDAD ======"
input bool     InpPush          = false;     // Push al movil en entradas, salidas y errores
input bool     InpLatido        = true;      // Una linea "076 LATIDO" al dia en el diario
input string   InpHoraLatido    = "23:30";   // Hora servidor del latido diario (HH:MM)
input string   InpEtiqueta      = "";        // Si no esta vacia: paridad_<etiqueta>_trades.csv en Common\Files
input bool     InpDiagnostico   = false;     // CSV por vela 076_diagnostico_<simbolo>.csv en Common\Files

#define VERSION_076         "1.00"
#define REINTENTOS_MAX      20     // intentos antes de rendirse (mercado cerrado / sin cotizacion no cuentan)
#define ESPERA_CERRADO_SEG  60     // segundos entre intentos tras "market closed" SOLO si el simbolo no tiene tabla de sesiones
#define ESPERA_PASAJERO_SEG 5      // segundos entre intentos tras un error pasajero
#define SEG_TIMER_PROD      60     // (modo 1) timer del maestro (InpSegTimer = 60), tambien en el tester

//--- objetos de trading
CTrade         g_trade;
CPositionInfo  g_pos;
COrderInfo     g_ord;

//--- simbolo operado
string         g_sym = "";
int            g_digits = 2;
bool           g_tester = false;
bool           g_hayTabla = false;
bool           g_prod = false;               // InpModoEjecucion == MODO_PRODUCCION

//--- velas D1 CERRADAS, cronologicas ([0] = la mas vieja, [g_n-1] = la ultima cerrada = k)
MqlRates       g_velas[];
int            g_n = 0;

//--- estado de la vela en curso
datetime       g_ultimaVela = 0;
double         g_atrK = EMPTY_VALUE;         // ATR14 Wilder en k (dimensiona las entradas de hoy)
double         g_cen = EMPTY_VALUE, g_cen1 = EMPTY_VALUE, g_rango = EMPTY_VALUE;
double         g_nivelL = EMPTY_VALUE;       // STOP de compra de hoy (solo si plano al empezar el dia)
double         g_nivelS = EMPTY_VALUE;       // STOP de venta de hoy
double         g_stop = EMPTY_VALUE;         // stop de salida de hoy (centro(k)); EMPTY el dia de la entrada
double         g_openHoy = 0.0;
bool           g_entroHoy = false;
bool           g_salioHoy = false;

//--- ordenes a mercado pendientes de ejecutar (se reintentan en cada tick)
bool           g_pendSal = false;
string         g_motivoSal = "";
bool           g_pendEnt = false;
int            g_ladoEnt = 0;
double         g_refEnt = 0.0;
string         g_motivoEnt = "";
bool           g_entArrastre = false;        // la entrada pendiente es de ayer (el motor ya estaba dentro)
int            g_intentos = 0;
datetime       g_proximoIntento = 0;
bool           g_avisoCerrado = false;

//--- modo 1 (produccion)
bool           g_gapSal = false;             // hueco a traves del stop: salir a las InpHoraLiquida
bool           g_gapEnt = false;             // hueco a traves del nivel: entrar a las InpHoraLiquida
int            g_gapLado = 0;
bool           g_slPuesto = false;           // SL en el servidor
bool           g_vigilarSL = false;          // SL rechazado: lo vigila el EA
bool           g_ordenesPuestas = false;     // hay orden STOP de entrada en el servidor
bool           g_vigilarEnt = false;         // orden STOP rechazada: el EA vigila el nivel
double         g_fOrdenL = 0.0, g_fOrdenS = 0.0;
bool           g_limpio = false;
bool           g_bloqueo = false;            // (modo 1) Abrir sin lotes: la entrada de hoy se abandona (g_bloqueo del maestro)

//--- ficheros y latido
int            g_hDiag = INVALID_HANDLE;
int            g_hLog  = INVALID_HANDLE;
datetime       g_ultimoLatido = 0;

//+------------------------------------------------------------------+
bool OK(double x) { return (x != EMPTY_VALUE); }
datetime Fecha(datetime t) { return (datetime)(t - (t % 86400)); }
int HoraMin(datetime t) { MqlDateTime m; TimeToStruct(t, m); return m.hour * 60 + m.min; }

int SegundosDe(string hhmm, int defH, int defM)
{
   int hh = defH, mm = defM;
   string p[];
   if(StringSplit(hhmm, ':', p) == 2) { hh = (int)StringToInteger(p[0]); mm = (int)StringToInteger(p[1]); }
   return hh * 3600 + mm * 60;
}

//+------------------------------------------------------------------+
//| CSV en Common\Files: en el tester se empieza de cero; en real se  |
//| anade al final para no perder historia al reiniciar el EA.        |
//+------------------------------------------------------------------+
int AbrirCSV(string nombre, string cabecera)
{
   int h = INVALID_HANDLE;
   if(!g_tester && FileIsExist(nombre, FILE_COMMON))
   {
      h = FileOpen(nombre, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(h != INVALID_HANDLE)
      {
         FileSeek(h, 0, SEEK_END);
         return h;
      }
   }
   h = FileOpen(nombre, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(h != INVALID_HANDLE)
      FileWriteString(h, cabecera);
   else
      Print("076: no se pudo abrir ", nombre, " en Common\\Files (error ", GetLastError(), ")");
   return h;
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpKKn < 2 || InpKKk <= 0.0 || InpATRPeriodo < 2)
   {
      Print("076: parametros incoherentes (n >= 2, k > 0, ATR >= 2)");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpRiesgoPct <= 0.0 || InpKATR <= 0.0 || InpTope <= 0.0 || InpPesoCartera <= 0.0 || InpPesoCartera > 1.0)
   {
      Print("076: tamano incoherente (riesgo, k_atr, tope > 0; 0 < peso <= 1)");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpHoraLiquida < 0 || InpHoraLiquida > 23 || InpHoraLimpieza < 0 || InpHoraLimpieza > 23 || InpMinLimpieza < 0 || InpMinLimpieza > 59)
   {
      Print("076: horas incoherentes (InpHoraLiquida, InpHoraLimpieza 0-23; InpMinLimpieza 0-59)");
      return(INIT_PARAMETERS_INCORRECT);
   }

   g_tester = (bool)MQLInfoInteger(MQL_TESTER);
   g_prod = (InpModoEjecucion == MODO_PRODUCCION);
   g_sym = (InpSimbolo == "" ? _Symbol : InpSimbolo);
   if(g_sym != _Symbol && !SymbolSelect(g_sym, true))
   {
      Print("076: el simbolo ", g_sym, " no existe en el Observador de mercado");
      return(INIT_FAILED);
   }
   g_digits = (int)SymbolInfoInteger(g_sym, SYMBOL_DIGITS);

   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints(InpDesviacionPts);
   g_trade.SetTypeFillingBySymbol(g_sym);
   g_trade.SetAsyncMode(false);
   ArraySetAsSeries(g_velas, false);

   if(InpEtiqueta != "")
      g_hLog = AbrirCSV("paridad_" + InpEtiqueta + "_trades.csv", "hora,accion,lado,bid,ask,lotes,f,atr,equity,motivo\n");
   if(InpDiagnostico)
      g_hDiag = AbrirCSV("076_diagnostico_" + g_sym + ".csv",
                         "fecha_vela,open,high,low,close,centro,centro_prev,rango,nivel_largo,nivel_corto,stop,atr,en_pos,open_hoy,accion\n");

   g_ultimaVela = 0;
   g_pendSal = false; g_pendEnt = false; g_entArrastre = false;
   g_slPuesto = false; g_vigilarSL = false; g_ordenesPuestas = false; g_vigilarEnt = false;
   g_ultimoLatido = 0;
   if(g_prod)
      EventSetTimer(SEG_TIMER_PROD);          // modo 1: TODO va por timer, en real y en el tester (como el maestro)
   else if(!g_tester)
      EventSetTimer(15);                      // modo 0 en real: reintentos y latido aunque no lleguen ticks

   string ses = "";
   for(int d = 1; d <= 5; d++)
   {
      datetime a, b;
      for(int k = 0; SymbolInfoSessionTrade(g_sym, (ENUM_DAY_OF_WEEK)d, k, a, b); k++)
         ses += StringFormat(" %d:[%s-%s]", d, TimeToString(a, TIME_MINUTES), TimeToString(b, TIME_MINUTES));
   }
   g_hayTabla = (ses != "");
   Print("076 EA VIVO === TIS 076 KING KELTNER v", VERSION_076, " === ", g_sym, " | ", (g_tester ? "TESTER" : "REAL"),
         " | modo ", (g_prod ? StringFormat("1 PRODUCCION (STOP/SL en servidor, huecos a las %d:00, limpieza %02d:%02d)",
                                            InpHoraLiquida, InpHoraLimpieza, InpMinLimpieza)
                             : "0 COMO EL MOTOR (niveles vigilados sobre el bid, ordenes a mercado)"),
         " | centro SMA", InpKKn, "(H+L+C)/3 +- ", InpKKk, " x media", InpKKn, "(TR); salida en el centro",
         " | riesgo ", InpRiesgoPct, "% x ", InpKATR, "ATR(", InpATRPeriodo, ") tope ", InpTope, " peso ", InpPesoCartera,
         " | magic ", InpMagic, " | contrato ", SymbolInfoDouble(g_sym, SYMBOL_TRADE_CONTRACT_SIZE),
         " step ", SymbolInfoDouble(g_sym, SYMBOL_VOLUME_STEP), " | sesiones", (ses == "" ? " (sin datos)" : ses),
         " | etiqueta '", InpEtiqueta, "' push ", (InpPush ? "ON" : "OFF"), " latido ", (InpLatido ? InpHoraLatido : "OFF"));
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_prod || !g_tester) EventKillTimer();
   if(g_hDiag != INVALID_HANDLE) { FileClose(g_hDiag); g_hDiag = INVALID_HANDLE; }
   if(g_hLog  != INVALID_HANDLE) { FileClose(g_hLog);  g_hLog  = INVALID_HANDLE; }
   Print("076: EA detenido (motivo ", reason, ")");
}

//+------------------------------------------------------------------+
void OnTick()  { if(!g_prod) Procesar(); }                       // modo 1: los ticks no hacen nada (timer)
void OnTimer() { if(g_prod) ProcesarProduccion(); else if(!g_tester) Procesar(); }

//+------------------------------------------------------------------+
//| MODO 1: bucle del OnTimer del maestro para un simbolo. Solo con   |
//| cotizacion viva (TickFresco) y EN SESION (EnSesion): el primer    |
//| timer en sesion de la vela D1 nueva hace el NuevoDia (ordenes     |
//| STOP y SL); antes, a las 00:00, el servidor las rechaza con       |
//| 10018 market closed.                                              |
//+------------------------------------------------------------------+
void ProcesarProduccion()
{
   if(InpLatido && !g_tester)
      Latido();
   MqlTick tick;
   if(!SymbolInfoTick(g_sym, tick) || tick.bid <= 0.0 || tick.ask <= 0.0) return;
   if(TimeCurrent() - tick.time > 3 * MathMax(60, SEG_TIMER_PROD)) return;   // TickFresco del maestro
   if(!EnSesion(TimeCurrent())) return;
   datetime t0 = iTime(g_sym, PERIOD_D1, 0);
   if(t0 == 0 || tick.time < t0) return;
   if(t0 != g_ultimaVela)
   {
      g_ultimaVela = t0;
      NuevoDia();                                     // sin velas -> g_ultimaVela = 0 y se reintenta en el siguiente timer
      if(g_ultimaVela == 0) return;
   }
   IntradiaProduccion(tick.bid);
}

//+------------------------------------------------------------------+
//| EnSesion del maestro (sobre TimeCurrent, tabla de sesiones)       |
//+------------------------------------------------------------------+
bool EnSesion(datetime t)
{
   MqlDateTime d; TimeToStruct(t, d);
   int seg = (int)(t % 86400);
   datetime a, b;
   for(int k = 0; SymbolInfoSessionTrade(g_sym, (ENUM_DAY_OF_WEEK)d.day_of_week, k, a, b); k++)
   {
      int sa = (int)((long)a % 86400), sb = (int)((long)b % 86400);
      if(sb == 0 && (long)b > 0) sb = 86400;
      if(seg >= sa && seg < sb) return true;
   }
   return false;
}

void Procesar()
{
   datetime t = iTime(g_sym, PERIOD_D1, 0);
   if(t > 0 && t != g_ultimaVela)
   {
      g_ultimaVela = t;
      NuevoDia();
   }
   if(g_ultimaVela != 0)
      Intradia();
   if(InpLatido && !g_tester)
      Latido();
}

//+------------------------------------------------------------------+
//| Todas las velas D1 cerradas, cronologicas (molde 015/073).        |
//+------------------------------------------------------------------+
bool CargarVelas()
{
   int total = Bars(g_sym, PERIOD_D1);
   if(total < 2)
      return false;
   int n = CopyRates(g_sym, PERIOD_D1, 1, total - 1, g_velas);
   if(n < 2)
   {
      Print("076: CopyRates devolvio ", n, " (error ", GetLastError(), ")");
      return false;
   }
   g_n = n;
   return true;
}

//--- indicadores: replican codigo/sentinel/indicadores.py y doc_king_keltner.py ---------------

//+------------------------------------------------------------------+
//| Rango verdadero de la vela i (true_range: TR(0) = H - L)          |
//+------------------------------------------------------------------+
double TR(int i)
{
   double hl = g_velas[i].high - g_velas[i].low;
   if(i < 1) return hl;
   double pc = g_velas[i - 1].close;
   return MathMax(hl, MathMax(MathAbs(g_velas[i].high - pc), MathAbs(g_velas[i].low - pc)));
}

//+------------------------------------------------------------------+
//| centro(i) = ((H+L+C)/3).rolling(n).mean(); EMPTY si faltan velas  |
//+------------------------------------------------------------------+
double Tipico(int i) { return (g_velas[i].high + g_velas[i].low + g_velas[i].close) / 3.0; }

double KKcentro(int i)
{
   if(i < InpKKn - 1 || i < 0) return EMPTY_VALUE;
   double s = 0.0;
   for(int j = i - InpKKn + 1; j <= i; j++)
      s += Tipico(j);
   return s / InpKKn;
}

//+------------------------------------------------------------------+
//| rango(i) = true_range.rolling(n).mean() (media SIMPLE, no Wilder) |
//+------------------------------------------------------------------+
double KKrango(int i)
{
   if(i < InpKKn - 1 || i < 0) return EMPTY_VALUE;
   double s = 0.0;
   for(int j = i - InpKKn + 1; j <= i; j++)
      s += TR(j);
   return s / InpKKn;
}

//+------------------------------------------------------------------+
//| ATR Wilder (min_periods=n, adjust=False): copia literal del 015.  |
//+------------------------------------------------------------------+
double ATRWilderUltimo(int n)
{
   if(g_n < n) return EMPTY_VALUE;
   double a = 1.0 / n;
   double atr = g_velas[0].high - g_velas[0].low;
   for(int i = 1; i < g_n; i++)
      atr = (1.0 - a) * atr + a * TR(i);
   return atr;
}

//+------------------------------------------------------------------+
ulong Ticket(int &lado)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol() == g_sym && g_pos.Magic() == InpMagic)
      {
         lado = (g_pos.PositionType() == POSITION_TYPE_BUY ? 1 : -1);
         return g_pos.Ticket();
      }
   lado = 0;
   return 0;
}

void BorrarPendientes()
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
      if(g_ord.SelectByIndex(i) && g_ord.Symbol() == g_sym && g_ord.Magic() == InpMagic)
         g_trade.OrderDelete(g_ord.Ticket());
   g_ordenesPuestas = false;
}

//+------------------------------------------------------------------+
//| Deals de este EA desde 'desde' (la vela D1 en curso). Tras un     |
//| reinicio a mitad de dia: no re-entrar si ya salio hoy, sin stop   |
//| si entro hoy (molde OperadoHoy del maestro). Solo en real.        |
//+------------------------------------------------------------------+
void OperadoHoy(datetime desde, bool &hayIn, bool &hayOut)
{
   hayIn = false; hayOut = false;
   if(!HistorySelect(desde, TimeCurrent() + 86400)) return;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if(HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic) continue;
      if(HistoryDealGetString(d, DEAL_SYMBOL) != g_sym) continue;
      long e = HistoryDealGetInteger(d, DEAL_ENTRY);
      if(e == DEAL_ENTRY_IN) hayIn = true;
      else if(e == DEAL_ENTRY_OUT || e == DEAL_ENTRY_INOUT || e == DEAL_ENTRY_OUT_BY) hayOut = true;
   }
}

//+------------------------------------------------------------------+
//| Primer tick de la vela D1 nueva: niveles y stop del dia.          |
//+------------------------------------------------------------------+
void NuevoDia()
{
   // ordenes a mercado de ayer sin ejecutar (solo en real: desconexion): se arrastran
   bool arrSal = (!g_prod && g_pendSal), arrEnt = (!g_prod && g_pendEnt);   // modo 1: la KK del maestro no arrastra nada
   int ladoArr = g_ladoEnt;
   if(arrSal || arrEnt)
   {
      string m = StringFormat("076 AVISO: la vela %s paso sin ejecutar su %s%s en %s; se arrastra a hoy (la salida se ejecuta; "
                              "la entrada solo si el motor sigue dentro)", TimeToString(Fecha(TimeCurrent() - 86400), TIME_DATE),
                              (arrSal ? "SALIDA" : ""), (arrEnt ? (arrSal ? "+ENTRADA" : "ENTRADA") : ""), g_sym);
      Print(m); Avisar(m);
   }
   g_pendSal = false; g_pendEnt = false; g_entArrastre = false;
   g_intentos = 0; g_proximoIntento = 0; g_avisoCerrado = false;
   g_entroHoy = false; g_salioHoy = false;
   g_gapSal = false; g_gapEnt = false; g_gapLado = 0;
   g_vigilarSL = false; g_vigilarEnt = false; g_limpio = false;
   g_nivelL = EMPTY_VALUE; g_nivelS = EMPTY_VALUE; g_stop = EMPTY_VALUE;
   if(g_prod) BorrarPendientes();

   if(!CargarVelas())
   {
      Print("076: sin velas en la apertura de ", TimeToString(g_ultimaVela, TIME_DATE), "; se reintenta en el siguiente tick");
      g_ultimaVela = 0;
      g_pendSal = arrSal; g_pendEnt = arrEnt;
      return;
   }
   int k = g_n - 1;
   g_atrK = ATRWilderUltimo(InpATRPeriodo);
   g_cen = KKcentro(k); g_cen1 = KKcentro(k - 1); g_rango = KKrango(k);
   if(OK(g_cen) && OK(g_cen1) && OK(g_rango))
   {
      // Sentido del centro: centro(k) - centro(k-1) = (tipico(k) - tipico(k-n)) / n en aritmetica exacta. Se decide por
      // esa diferencia con tolerancia de EMPATE (1e-9 relativo) y no comparando las dos sumas: cuando H+L+C de la vela
      // que entra y la que sale suman lo mismo, la media movil de pandas (suma que anade y quita) da dos centros
      // IDENTICOS (sin orden) y las dos sumas directas del EA difieren en el ultimo bit -> el EA abria una orden que el
      // motor no tiene (7 empates en XAU/XAG/XTI 1998-2026, todos "iguales" en pandas; la menor diferencia real es 2e-5
      // relativa, cuatro ordenes de magnitud por encima de la tolerancia). Verificado 2026-10-25.
      double tpk = Tipico(k);
      double dir = tpk - Tipico(k - InpKKn);
      double tol = 1e-9 * MathAbs(tpk);
      if(dir >  tol) g_nivelL = g_cen + InpKKk * g_rango;
      if(dir < -tol && !InpSoloLargos) g_nivelS = g_cen - InpKKk * g_rango;   // solo largos: no hay nivel corto
   }
   g_openHoy = iOpen(g_sym, PERIOD_D1, 0);

   if(!g_tester)
   {
      bool hayIn, hayOut; OperadoHoy(g_ultimaVela, hayIn, hayOut);
      g_entroHoy = hayIn; g_salioHoy = hayOut;
   }
   int lado; ulong tk = Ticket(lado);
   if(tk != 0 && !g_entroHoy)
      g_stop = g_cen;                                   // punto de liquidacion: centro al cierre de ayer

   string accion = "";
   if(arrSal && tk != 0)
   {
      g_pendSal = true; g_motivoSal = "arrastre_salida"; accion = "ARRASTRE_SALIDA";
   }
   else if(arrEnt && tk == 0 && !g_salioHoy && OK(g_cen) &&
           ((ladoArr == 1 && g_openHoy > g_cen) || (ladoArr == -1 && g_openHoy < g_cen)))
   {   // el motor entro ayer y hoy no abre a traves de su stop: sigue dentro -> se replica ahora
      g_pendEnt = true; g_ladoEnt = ladoArr; g_refEnt = g_openHoy; g_motivoEnt = "arrastre_entrada"; g_entArrastre = true;
      accion = "ARRASTRE_ENTRADA";
   }

   if(g_prod && accion == "")
      accion = PrepararProduccion(tk, lado);

   Print("076 VELA ", TimeToString(g_velas[k].time, TIME_DATE), " close=", DoubleToString(g_velas[k].close, g_digits),
         " centro=", (OK(g_cen) ? DoubleToString(g_cen, g_digits + 2) : "-"),
         " centro_prev=", (OK(g_cen1) ? DoubleToString(g_cen1, g_digits + 2) : "-"),
         " rango=", (OK(g_rango) ? DoubleToString(g_rango, g_digits + 2) : "-"),
         " nivelL=", (OK(g_nivelL) ? DoubleToString(g_nivelL, g_digits) : "-"),
         " nivelS=", (OK(g_nivelS) ? DoubleToString(g_nivelS, g_digits) : "-"),
         " stop=", (OK(g_stop) ? DoubleToString(g_stop, g_digits) : "-"),
         " atr=", (OK(g_atrK) ? DoubleToString(g_atrK, g_digits + 2) : "-"),
         " open_hoy=", DoubleToString(g_openHoy, g_digits),
         " en_pos=", lado, (accion == "" ? "" : " -> " + accion));

   if(g_hDiag != INVALID_HANDLE)
   {
      FileWriteString(g_hDiag, StringFormat("%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%d,%s,%s\n",
                      TimeToString(g_velas[k].time, TIME_DATE),
                      DoubleToString(g_velas[k].open, g_digits), DoubleToString(g_velas[k].high, g_digits),
                      DoubleToString(g_velas[k].low, g_digits), DoubleToString(g_velas[k].close, g_digits),
                      (OK(g_cen) ? DoubleToString(g_cen, 8) : ""), (OK(g_cen1) ? DoubleToString(g_cen1, 8) : ""),
                      (OK(g_rango) ? DoubleToString(g_rango, 8) : ""),
                      (OK(g_nivelL) ? DoubleToString(g_nivelL, 8) : ""), (OK(g_nivelS) ? DoubleToString(g_nivelS, 8) : ""),
                      (OK(g_stop) ? DoubleToString(g_stop, 8) : ""), (OK(g_atrK) ? DoubleToString(g_atrK, 8) : ""),
                      lado, DoubleToString(g_openHoy, g_digits), accion));
      FileFlush(g_hDiag);
   }
}

//+------------------------------------------------------------------+
//| Modo 1 (copia de NuevoDiaKK del maestro): SL en el centro u orden |
//| STOP de entrada; huecos de apertura -> a las InpHoraLiquida.      |
//+------------------------------------------------------------------+
string PrepararProduccion(ulong tk, int lado)
{
   if(HoraMin(TimeCurrent()) >= InpHoraLimpieza * 60 + InpMinLimpieza)
   {
      g_limpio = true;
      return "fuera_de_hora";                          // vela que empieza tras la limpieza: nada hasta manana
   }
   if(tk != 0)
   {
      if(!OK(g_stop)) return "";
      if((lado == 1 && g_openHoy <= g_stop) || (lado == -1 && g_openHoy >= g_stop))
      {
         g_gapSal = true;                               // el motor sale EN LA APERTURA -> a las 10:00
         return StringFormat("HUECO_STOP_salida_%02d:00", InpHoraLiquida);
      }
      PonerSL(tk);
      return (g_slPuesto ? "SL_EN_CENTRO" : "SL_VIGILADO");
   }
   if(g_salioHoy || g_entroHoy) return "";
   if(OK(g_nivelL) && g_openHoy >= g_nivelL) { g_gapEnt = true; g_gapLado = 1;  return StringFormat("HUECO_entrada_LARGO_%02d:00", InpHoraLiquida); }
   if(OK(g_nivelS) && g_openHoy <= g_nivelS) { g_gapEnt = true; g_gapLado = -1; return StringFormat("HUECO_entrada_CORTO_%02d:00", InpHoraLiquida); }
   string a = "";
   if(OK(g_nivelL)) { PonerStopEntrada(1, g_nivelL);  a = (g_ordenesPuestas ? "BUY_STOP" : StringFormat("STOP_RECHAZADO_LARGO_%02d:00", InpHoraLiquida)); }
   if(OK(g_nivelS)) { PonerStopEntrada(-1, g_nivelS); a = (g_ordenesPuestas ? "SELL_STOP" : StringFormat("STOP_RECHAZADO_CORTO_%02d:00", InpHoraLiquida)); }
   return a;
}

void PonerSL(ulong tk)
{
   g_trade.SetExpertMagicNumber(InpMagic);
   if(g_trade.PositionModify(tk, NormalizeDouble(g_stop, g_digits), 0.0))
   {
      g_slPuesto = true; g_vigilarSL = false;
   }
   else
   {
      g_slPuesto = false; g_vigilarSL = true;
      string m = StringFormat("076 AVISO: SL %s en %s rechazado (%s, %u): lo vigila el EA sobre el bid", g_sym,
                              DoubleToString(g_stop, g_digits), g_trade.ResultRetcodeDescription(), g_trade.ResultRetcode());
      Print(m); Avisar(m);
   }
}

//+------------------------------------------------------------------+
//| Modo 1: orden STOP en el nivel con caducidad a la hora de         |
//| limpieza (molde ZQYJ). Rechazada -> el EA vigila el nivel.        |
//+------------------------------------------------------------------+
void PonerStopEntrada(int lado, double nivel)
{
   if(lado == -1 && InpSoloLargos) return;           // solo largos: nunca SELL STOP
   double f = 0.0; bool topado = false;
   double lotes = CalcularLotes(g_atrK, nivel, f, topado);
   if(lotes <= 0.0) return;
   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetTypeFillingBySymbol(g_sym);
   bool especifica = ((SymbolInfoInteger(g_sym, SYMBOL_EXPIRATION_MODE) & SYMBOL_EXPIRATION_SPECIFIED) != 0);
   datetime exp = Fecha(TimeCurrent()) + InpHoraLimpieza * 3600 + InpMinLimpieza * 60;
   ENUM_ORDER_TYPE_TIME tt = (especifica ? ORDER_TIME_SPECIFIED : ORDER_TIME_GTC);   // GTC: la limpieza la borra igual
   if(!especifica) exp = 0;
   double px = NormalizeDouble(nivel, g_digits);
   string com = StringFormat("076 KK %s f=%.3f", (lado == 1 ? "largo" : "corto"), f);
   bool ok = (lado == 1) ? g_trade.BuyStop(lotes, px, g_sym, 0.0, 0.0, tt, exp, com)
                         : g_trade.SellStop(lotes, px, g_sym, 0.0, 0.0, tt, exp, com);
   if(ok && (g_trade.ResultRetcode() == TRADE_RETCODE_DONE || g_trade.ResultRetcode() == TRADE_RETCODE_PLACED))
   {
      g_ordenesPuestas = true;
      if(lado == 1) g_fOrdenL = f; else g_fOrdenS = f;
      Log(TimeCurrent(), "ORDEN_STOP", lado, lotes, f, "nivel=" + DoubleToString(nivel, g_digits) + (topado ? ";tope_lotes" : ""));
   }
   else
   {   // como el maestro: la entrada pasa a las InpHoraLiquida a mercado
      g_gapEnt = true; g_gapLado = lado;
      string m = StringFormat("076 AVISO: orden %s %s en %s rechazada (%s, %u): queda para las %d:00", (lado == 1 ? "BUY STOP" : "SELL STOP"),
                              g_sym, DoubleToString(nivel, g_digits), g_trade.ResultRetcodeDescription(), g_trade.ResultRetcode(), InpHoraLiquida);
      Print(m); Avisar(m);
   }
}

//+------------------------------------------------------------------+
//| Resto de ticks de la vela                                         |
//+------------------------------------------------------------------+
void Intradia()
{
   MqlTick tick;
   if(!SymbolInfoTick(g_sym, tick)) return;
   double bid = tick.bid;

   // 1) ordenes a mercado ya decididas y aun sin ejecutar (sesion cerrada, error pasajero)
   if(g_pendSal || g_pendEnt)
   {
      Ejecutar();
      return;
   }
   int lado; ulong tk = Ticket(lado);

   // 2) MODO 0 = como el motor (REGLA_KING_KELTNER de TIS_Libreria): todo sobre el bid
   if(tk != 0 && OK(g_stop) && !g_entroHoy)
   {
      if((lado == 1 && bid <= g_stop) || (lado == -1 && bid >= g_stop))
      {
         g_pendSal = true;
         g_motivoSal = (((lado == 1 && g_openHoy <= g_stop) || (lado == -1 && g_openHoy >= g_stop)) ? "stop_apertura" : "stop");
         Ejecutar();
      }
      return;
   }
   if(tk == 0 && !g_salioHoy && !g_entroHoy)
   {
      if(OK(g_nivelL) && bid >= g_nivelL)
      {
         g_pendEnt = true; g_ladoEnt = 1; g_refEnt = MathMax(g_nivelL, g_openHoy);
         g_motivoEnt = (g_openHoy >= g_nivelL ? "stop_largo_apertura" : "stop_largo");
         Ejecutar();
      }
      else if(OK(g_nivelS) && bid <= g_nivelS)
      {
         g_pendEnt = true; g_ladoEnt = -1; g_refEnt = MathMin(g_nivelS, g_openHoy);
         g_motivoEnt = (g_openHoy <= g_nivelS ? "stop_corto_apertura" : "stop_corto");
         Ejecutar();
      }
   }
}

//+------------------------------------------------------------------+
//| MODO 1 = produccion: copia de IntradiaKK del maestro (cada timer  |
//| en sesion): limpieza 23:50, deteccion de fills del servidor,      |
//| huecos a las InpHoraLiquida, SL rechazado vigilado por el EA.     |
//+------------------------------------------------------------------+
void IntradiaProduccion(double bid)
{
   int lado; ulong tk = Ticket(lado);
   int hm = HoraMin(TimeCurrent());
   if(hm >= InpHoraLimpieza * 60 + InpMinLimpieza)
   {   // antes del rollover: fuera SL y ordenes STOP (no llenar con el spread de medianoche)
      if(!g_limpio)
      {
         BorrarPendientes();
         if(tk != 0 && g_slPuesto)
         {
            g_trade.SetExpertMagicNumber(InpMagic);
            if(g_trade.PositionModify(tk, 0.0, 0.0)) g_slPuesto = false;
         }
         g_limpio = true;
         Print("076 LIMPIEZA ", TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES), ": fuera ordenes STOP y SL hasta la vela siguiente");
      }
      return;
   }
   // deteccion de fills del servidor (en el timer, como el maestro): SL ejecutado / orden STOP ejecutada
   if(tk == 0 && g_slPuesto)
   {
      g_slPuesto = false; g_vigilarSL = false; g_salioHoy = true;
      Log(TimeCurrent(), "OUT", 0, 0.0, 0.0, "sl_kk");
   }
   if(tk != 0 && !g_entroHoy && !g_slPuesto && !g_gapSal && !OK(g_stop))
   {   // la posicion nacio hoy de una orden STOP: sin stop el dia de entrada (como el motor)
      g_entroHoy = true; BorrarPendientes();
      Log(TimeCurrent(), "IN", lado, 0.0, 0.0, "orden_stop");
   }
   bool liquida = (hm >= InpHoraLiquida * 60);
   if(g_gapSal && liquida && tk != 0)
   {
      if(Cerrar(tk, lado, StringFormat("stop_apertura_%02dh", InpHoraLiquida))) g_gapSal = false;
      return;
   }
   if(g_gapEnt && liquida && tk == 0 && !g_salioHoy && !g_entroHoy)
   {
      if(Abrir(g_gapLado, bid, StringFormat("entrada_apertura_%02dh", InpHoraLiquida)) || g_bloqueo) g_gapEnt = false;
      return;
   }
   // SL rechazado por el broker: lo vigila el EA
   if(tk != 0 && !g_slPuesto && OK(g_stop) && !g_entroHoy && !g_gapSal)
      if((lado == 1 && bid <= g_stop) || (lado == -1 && bid >= g_stop))
         Cerrar(tk, lado, "stop_ea");
}

//+------------------------------------------------------------------+
//| Fills que hace el SERVIDOR (modo 1): orden STOP de entrada y SL.  |
//| Se registran con la hora del deal (el reconciliador empareja la   |
//| hora del log con la del deal del informe).                        |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   if(!HistoryDealSelect(trans.deal)) return;
   if(HistoryDealGetString(trans.deal, DEAL_SYMBOL) != g_sym) return;
   if(HistoryDealGetInteger(trans.deal, DEAL_MAGIC) != InpMagic) return;
   long entry  = HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
   long reason = HistoryDealGetInteger(trans.deal, DEAL_REASON);
   long dtipo  = HistoryDealGetInteger(trans.deal, DEAL_TYPE);
   datetime hora = (datetime)HistoryDealGetInteger(trans.deal, DEAL_TIME);
   double vol = HistoryDealGetDouble(trans.deal, DEAL_VOLUME);
   double px  = HistoryDealGetDouble(trans.deal, DEAL_PRICE);
   ulong orden = (ulong)HistoryDealGetInteger(trans.deal, DEAL_ORDER);
   if(entry == DEAL_ENTRY_IN)
   {
      long otipo = -1;
      if(HistoryOrderSelect(orden)) otipo = HistoryOrderGetInteger(orden, ORDER_TYPE);
      if(otipo != ORDER_TYPE_BUY_STOP && otipo != ORDER_TYPE_SELL_STOP) return;   // a mercado: lo registra Abrir()
      int lado = (dtipo == DEAL_TYPE_BUY ? 1 : -1);
      double f = (lado == 1 ? g_fOrdenL : g_fOrdenS);   // estado y log: IntradiaProduccion en el siguiente timer (maestro)
      string m = StringFormat("076 ENTRADA %s %s %.2f lotes @ %s (orden STOP, f=%.4f atr=%s equity=%.2f)", (lado == 1 ? "COMPRA" : "VENTA"),
                              g_sym, vol, DoubleToString(px, g_digits), f, (OK(g_atrK) ? DoubleToString(g_atrK, g_digits + 2) : "-"),
                              AccountInfoDouble(ACCOUNT_EQUITY));
      Print(m); Avisar(m);
   }
   else if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_INOUT || entry == DEAL_ENTRY_OUT_BY)
   {
      if(reason == DEAL_REASON_EXPERT) return;        // cierre a mercado del EA: lo registra Cerrar()
      int lado = (dtipo == DEAL_TYPE_SELL ? 1 : -1);  // el deal de salida de un largo es una venta
      string motivo = (reason == DEAL_REASON_SL ? "sl_centro" : (reason == DEAL_REASON_SO ? "stop_out" : "cierre_externo"));
      string m = StringFormat("076 SALIDA %s %s %s @ %s [%s] equity=%.2f", (lado == 1 ? "LARGO" : "CORTO"), TimeToString(hora, TIME_DATE | TIME_SECONDS), g_sym, DoubleToString(px, g_digits), motivo, AccountInfoDouble(ACCOUNT_EQUITY));
      Print(m); Avisar(m);
   }
}

//+------------------------------------------------------------------+
//| Sesion abierta segun la tabla del simbolo (sin tabla: abierta).   |
//+------------------------------------------------------------------+
bool SesionAbierta()
{
   datetime ahora = TimeTradeServer();
   MqlDateTime t; TimeToStruct(ahora, t);
   long seg = (long)(ahora - Fecha(ahora));
   datetime a, b;
   bool hayTabla = false;
   for(int k = 0; SymbolInfoSessionTrade(g_sym, (ENUM_DAY_OF_WEEK)t.day_of_week, k, a, b); k++)
   {
      hayTabla = true;
      long ini = (long)a % 86400;
      long fin = (long)b % 86400;
      if(fin == 0 && (long)b > 0) fin = 86400;
      if(seg >= ini && seg < fin) return true;
   }
   return !hayTabla;
}

bool Reintentable(uint retcode)
{
   if(retcode == TRADE_RETCODE_MARKET_CLOSED || retcode == TRADE_RETCODE_PRICE_OFF)
   {
      g_proximoIntento = (g_hayTabla ? 0 : TimeTradeServer() + ESPERA_CERRADO_SEG);
      if(!g_avisoCerrado)
      {
         Print("076: ", (retcode == TRADE_RETCODE_MARKET_CLOSED ? "mercado cerrado" : "sin cotizacion (price off)"),
               "; la orden queda pendiente y se reintenta");
         g_avisoCerrado = true;
      }
      return true;
   }
   if(retcode == TRADE_RETCODE_REQUOTE || retcode == TRADE_RETCODE_PRICE_CHANGED ||
      retcode == TRADE_RETCODE_TIMEOUT || retcode == TRADE_RETCODE_CONNECTION || retcode == TRADE_RETCODE_TOO_MANY_REQUESTS ||
      retcode == TRADE_RETCODE_LOCKED)
   {
      g_intentos++;
      g_proximoIntento = TimeTradeServer() + ESPERA_PASAJERO_SEG;
      return (g_intentos < REINTENTOS_MAX);
   }
   return false;
}

//+------------------------------------------------------------------+
//| Ejecuta la salida y luego la entrada pendientes (a mercado). Una  |
//| vez decidida, la orden se manda en cuanto se pueda, aunque el     |
//| precio vuelva (el motor ya lleno en el nivel o en la apertura).   |
//+------------------------------------------------------------------+
void Ejecutar()
{
   if(!g_pendSal && !g_pendEnt) return;
   if(TimeTradeServer() < g_proximoIntento) return;
   if(!SesionAbierta())
   {
      if(!g_avisoCerrado)
      {
         Print("076: sesion cerrada; ", (g_pendSal ? "SALIDA " : ""), (g_pendEnt ? "ENTRADA " : ""), "pendiente hasta que abra");
         g_avisoCerrado = true;
      }
      return;
   }
   int lado; ulong tk = Ticket(lado);
   if(g_pendSal)
   {
      if(tk == 0)
         g_pendSal = false;
      else if(Cerrar(tk, lado, g_motivoSal))
      {
         g_pendSal = false; tk = 0;
      }
      else if(!Reintentable(g_trade.ResultRetcode()))
      {
         g_pendSal = false;
         string m = StringFormat("076 ERROR: no se pudo cerrar %s (%s): %s (%u)", g_sym, g_motivoSal,
                                 g_trade.ResultRetcodeDescription(), g_trade.ResultRetcode());
         Print(m); Avisar(m);
      }
      if(g_pendSal) return;
   }
   if(g_pendEnt)
   {
      if(tk != 0) { g_pendEnt = false; return; }       // no piramida
      if(g_salioHoy && !g_entArrastre) { g_pendEnt = false; return; }   // no se re-entra el dia en que se sale
      if(g_ladoEnt == -1 && InpSoloLargos) { g_pendEnt = false; return; }   // solo largos: nunca un corto
      if(Abrir(g_ladoEnt, g_refEnt, g_motivoEnt))
         g_pendEnt = false;
      else if(!Reintentable(g_trade.ResultRetcode()))
      {
         g_pendEnt = false;
         string m = StringFormat("076 ERROR: no se pudo abrir %s %s (%s): %s (%u)", (g_ladoEnt == 1 ? "LARGO" : "CORTO"), g_sym,
                                 g_motivoEnt, g_trade.ResultRetcodeDescription(), g_trade.ResultRetcode());
         Print(m); Avisar(m);
      }
   }
}

//+------------------------------------------------------------------+
//| Tamano riesgo1pct_2atr (ejecucion.py): f = min(tope, riesgo /     |
//| (k_atr * atr_sz[i-1] / px_in)) * peso; lotes al step, min/max.    |
//+------------------------------------------------------------------+
double CalcularLotes(double atrPrev, double precio, double &fOut, bool &topado)
{
   double equity   = AccountInfoDouble(ACCOUNT_EQUITY);
   double contrato = SymbolInfoDouble(g_sym, SYMBOL_TRADE_CONTRACT_SIZE);
   double step     = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_STEP);
   double lotMin   = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MIN);
   double lotMax   = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MAX);
   topado = false;
   fOut = 0.0;
   if(precio <= 0.0 || contrato <= 0.0) return 0.0;
   double f = InpTope;
   if(OK(atrPrev) && atrPrev > 0.0)
      f = MathMin(InpTope, (InpRiesgoPct / 100.0) / (InpKATR * atrPrev / precio));
   f = f * InpPesoCartera;
   fOut = f;
   double lotes = f * equity / (precio * contrato);
   if(step > 0.0) lotes = MathRound(lotes / step) * step;
   lotes = MathMax(lotes, lotMin);
   topado = (lotMax > 0.0 && lotes > lotMax);
   if(topado)
   {
      Print(StringFormat("076 AVISO: lotes objetivo %.2f > lote maximo %.2f de %s (precio %s, equity %.2f, f=%.4f): se manda el maximo",
                         lotes, lotMax, g_sym, DoubleToString(precio, g_digits), equity, f));
      lotes = lotMax;
   }
   return NormalizeDouble(lotes, 2);
}

//+------------------------------------------------------------------+
//| Log de paridad: hora,accion,lado,bid,ask,lotes,f,atr,equity,motivo|
//+------------------------------------------------------------------+
void Log(datetime hora, string accion, int lado, double lotes, double f, string motivo)
{
   if(g_hLog == INVALID_HANDLE) return;
   FileWriteString(g_hLog, StringFormat("%s,%s,%d,%s,%s,%.2f,%.6f,%s,%.2f,%s\n",
                   TimeToString(hora, TIME_DATE | TIME_SECONDS), accion, lado,
                   DoubleToString(SymbolInfoDouble(g_sym, SYMBOL_BID), g_digits),
                   DoubleToString(SymbolInfoDouble(g_sym, SYMBOL_ASK), g_digits),
                   lotes, f, (OK(g_atrK) ? DoubleToString(g_atrK, 6) : ""), AccountInfoDouble(ACCOUNT_EQUITY), motivo));
   FileFlush(g_hLog);
}

//+------------------------------------------------------------------+
bool Abrir(int lado, double precioRef, string motivo)
{
   if(lado == -1 && InpSoloLargos)
   {   // solo largos: ninguna ruta (hueco, vigilancia, arrastre) abre un corto; la entrada se abandona
      g_bloqueo = true; g_pendEnt = false; g_gapEnt = false;
      Print("076: entrada CORTA ignorada (InpSoloLargos = true) [", motivo, "]");
      return false;
   }
   double f = 0.0; bool topado = false;
   double lotes = CalcularLotes(g_atrK, precioRef, f, topado);
   g_bloqueo = (lotes <= 0.0);
   if(lotes <= 0.0)
   {
      Print("076: lotes calculados <= 0 (precio ", precioRef, ", equity ", AccountInfoDouble(ACCOUNT_EQUITY), ")");
      return false;
   }
   g_trade.SetExpertMagicNumber(InpMagic);
   string comentario = StringFormat("076 KK f=%.3f", f);
   bool ok = (lado == 1) ? g_trade.Buy(lotes, g_sym, 0.0, 0.0, 0.0, comentario)
                         : g_trade.Sell(lotes, g_sym, 0.0, 0.0, 0.0, comentario);
   if(ok && (g_trade.ResultRetcode() == TRADE_RETCODE_DONE || g_trade.ResultRetcode() == TRADE_RETCODE_PLACED))
   {
      Log(TimeCurrent(), "IN", lado, lotes, f, (topado ? motivo + ";tope_lotes" : motivo));
      if(g_entArrastre)
      {   // replica de una entrada de ayer: para el motor la posicion ya es de ayer -> stop de hoy activo
         g_entArrastre = false;
         g_stop = g_cen;
         if(g_prod)
         {
            int l2; ulong t2 = Ticket(l2);
            if(t2 != 0 && OK(g_stop)) PonerSL(t2);
         }
      }
      else
         g_entroHoy = true;
      string m = StringFormat("076 ENTRADA %s %s %.2f lotes%s @ %s [%s] (f=%.4f atr=%s equity=%.2f)", (lado == 1 ? "COMPRA" : "VENTA"),
                              g_sym, lotes, (topado ? " (TOPE DEL SIMBOLO)" : ""), DoubleToString(g_trade.ResultPrice(), g_digits), motivo, f,
                              (OK(g_atrK) ? DoubleToString(g_atrK, g_digits + 2) : "-"), AccountInfoDouble(ACCOUNT_EQUITY));
      Print(m); Avisar(m);
      return true;
   }
   Print("076: error abriendo: ", g_trade.ResultRetcodeDescription(), " (", g_trade.ResultRetcode(), ")");
   return false;
}

//+------------------------------------------------------------------+
bool Cerrar(ulong ticket, int lado, string motivo)
{
   g_trade.SetExpertMagicNumber(InpMagic);
   if(g_trade.PositionClose(ticket))
   {
      Log(TimeCurrent(), "OUT", lado, 0.0, 0.0, motivo);
      g_salioHoy = true; g_slPuesto = false; g_vigilarSL = false;
      string m = StringFormat("076 SALIDA %s @ %s [%s] equity=%.2f", g_sym, DoubleToString(g_trade.ResultPrice(), g_digits),
                              motivo, AccountInfoDouble(ACCOUNT_EQUITY));
      Print(m); Avisar(m);
      return true;
   }
   Print("076: error cerrando #", ticket, ": ", g_trade.ResultRetcodeDescription(), " (", g_trade.ResultRetcode(), ")");
   return false;
}

//+------------------------------------------------------------------+
void Avisar(string msg)
{
   if(!InpPush || g_tester) return;
   if(!SendNotification(msg))
      Print("076: no se pudo enviar el push (error ", GetLastError(), ")");
}

//+------------------------------------------------------------------+
//| Latido diario a InpHoraLatido (hora servidor)                     |
//+------------------------------------------------------------------+
void Latido()
{
   datetime ahora = TimeTradeServer();
   datetime hoy = Fecha(ahora);
   if(g_ultimoLatido == hoy) return;
   if(ahora < hoy + SegundosDe(InpHoraLatido, 23, 30)) return;
   g_ultimoLatido = hoy;

   string pos = "NO";
   int lado; ulong ticket = Ticket(lado);
   if(ticket != 0)
      pos = StringFormat("SI %s %.2f lotes desde %s (%.2f $) stop %s", (lado == 1 ? "largo" : "corto"), g_pos.Volume(),
                         TimeToString(g_pos.Time(), TIME_DATE), g_pos.Profit() + g_pos.Swap(),
                         (OK(g_stop) ? DoubleToString(g_stop, g_digits) : "sin stop (entro hoy)"));
   Print(StringFormat("076 LATIDO %s %s | modo %d | equity %.2f | posicion %s | niveles L %s S %s | ordenes STOP %s | ultima vela %s",
                      g_sym, TimeToString(ahora, TIME_DATE | TIME_MINUTES), (int)InpModoEjecucion, AccountInfoDouble(ACCOUNT_EQUITY), pos,
                      (OK(g_nivelL) ? DoubleToString(g_nivelL, g_digits) : "-"), (OK(g_nivelS) ? DoubleToString(g_nivelS, g_digits) : "-"),
                      (g_ordenesPuestas ? "SI" : "no"), (g_n > 0 ? TimeToString(g_velas[g_n - 1].time, TIME_DATE) : "-")));
}
//+------------------------------------------------------------------+
