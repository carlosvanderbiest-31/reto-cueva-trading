//+------------------------------------------------------------------+
//|  TIS_073_DOBLE7_SMH.mq5                                          |
//|  Estrategia 073 - Double Seven (Connors & Alvarez 2009) sobre    |
//|  SMH, CFD de ETF de Darwinex. EA de PRODUCCION (sirve tambien    |
//|  para el Strategy Tester: misma logica, sin ramas distintas).    |
//|                                                                  |
//|  Fuente: Connors & Alvarez (2009), "Short Term Trading Strategies|
//|  That Work", cap. "The Double 7's Strategy".                     |
//|  Senal Python (la verdad): codigo/estrategias/073_doble7_smh.py  |
//|  -> codigo/estrategias/libreria/doble7.py, parametros canonicos  |
//|  n_entrada=7, n_salida=7, sma=200. Solo largos.                  |
//|                                                                  |
//|  Regla literal (todo sobre cierres de velas D1 CERRADAS; k = la  |
//|  ultima cerrada; las ventanas incluyen la propia vela k):        |
//|    ENTRADA: Close(k) <= min(Close[k-6..k])  Y  Close(k) > SMA200 |
//|    SALIDA:  Close(k) >= max(Close[k-6..k])                       |
//|  Evaluada al cierre de k, ejecutada a MERCADO en la apertura de  |
//|  la vela siguiente (fill "apertura_d1" del motor): primero la    |
//|  salida, despues la entrada (el motor puede salir y volver a     |
//|  entrar en la misma apertura). No piramida: si ya hay posicion   |
//|  y no hay senal de salida, la senal de entrada se ignora.        |
//|                                                                  |
//|  Tamano riesgo1pct_2atr, copia de codigo/sentinel/ejecucion.py:  |
//|    f = min(InpTope, riesgo% / (k_atr * ATR14(k) / precio))       |
//|        * InpPesoCartera                                          |
//|    lotes = f * equity / (precio * contrato), al step del simbolo |
//|  ATR14 = Wilder recursivo desde la primera vela (TR(0) = H - L), |
//|  min_periods = 14; el precio es el BID en el momento del fill.   |
//|  El ATR SOLO dimensiona: no se coloca NINGUN stop (la unica      |
//|  salida es la senal).                                            |
//|                                                                  |
//|  Sesion: SMH abre a las 16:32 (hora servidor). Si la vela D1     |
//|  nueva llega con el mercado cerrado (en el tester, el primer     |
//|  tick cae a las 16:00), la orden queda PENDIENTE y se reintenta  |
//|  en cada tick hasta que la sesion abre (patron Apertura() de     |
//|  experts/paridad_cartera/TIS_Libreria.mq5). Nunca se manda una   |
//|  orden con la sesion cerrada (tabla SymbolInfoSessionTrade). Si  |
//|  aun asi el broker contesta MARKET_CLOSED o PRICE_OFF (tabla y   |
//|  servidor no coinciden, o sin cotizacion justo a las 16:32) se   |
//|  reintenta en CADA tick para no perder el tick de apertura;      |
//|  solo sin tabla de sesiones se esperan 60 s entre intentos.      |
//|                                                                  |
//|  Vela sin ejecutar (solo en real: desconexion, dia sin           |
//|  negociacion): el motor SIEMPRE llena en la apertura de t+1,     |
//|  asi que una SALIDA que no se pudo ejecutar se ARRASTRA al dia   |
//|  siguiente (el motor ya esta plano: se cierra en cuanto se       |
//|  pueda) y una ENTRADA no ejecutada se arrastra salvo que al      |
//|  cierre de ese dia salte la salida (el motor saldria en esta     |
//|  misma apertura: no se entra). El EA converge al estado del      |
//|  motor en vez de quedarse con una posicion que el motor no       |
//|  tiene. Se avisa por push. En el tester no ocurre nunca.         |
//|                                                                  |
//|  Tope de lotes: los lotes se acotan a SYMBOL_VOLUME_MIN/MAX      |
//|  (ESPEC_EA.md). SMH tiene lote_max=1000: con 100.000 USD y los   |
//|  precios ajustados de 2011-2017 (SMH a 13-30 USD) el motor pide  |
//|  mas de 1.000 lotes y el tester compra menos nocional del que    |
//|  el motor simula (f ejecutada < f del motor en ese tramo; se     |
//|  avisa en el diario y el log lleva motivo senal;tope_lotes).     |
//|  La suma neta por nocional del reconciliador no lo ve; la curva  |
//|  de equity del tester si (docs/PARIDAD_MT5.md, seccion 2). En    |
//|  produccion (SMH a 500+ USD, ~20 lotes) el tope no actua.        |
//|                                                                  |
//|  Especificacion comun: reportes/entrega_reto_2026-10/ESPEC_EA.md |
//|  Moldes: experts/015_IBS_NDX/TIS_015_IBS_NDX.mq5 (cuadro 225/225)|
//|          experts/paridad_cartera/TIS_Libreria.mq5                |
//|          experts/030_VRP_NDX/TIS_030_VRP_NDX_LIVE.mq5 (latido)   |
//+------------------------------------------------------------------+
#property copyright "Trade It Simple - Sentinel"
#property link      "https://tradeitsimplesolutions.com"
#property version   "1.01"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

input group "====== 073 REGLA doble7 (canonica de la fuente - NO OPTIMIZAR) ======"
input int      InpNEntrada      = 7;         // n_entrada: Close <= minimo de los n ultimos cierres
input int      InpNSalida       = 7;         // n_salida:  Close >= maximo de los n ultimos cierres
input int      InpSMA           = 200;       // sma: filtro de tendencia, Close > SMA(n)

input group "====== TAMANO riesgo1pct_2atr ======"
input double   InpRiesgoPct     = 1.0;       // Riesgo por operacion (% del equity)
input double   InpKATR          = 2.0;       // Multiplo de ATR (stop implicito: SOLO dimensiona)
input int      InpATRPeriodo    = 14;        // Periodo del ATR Wilder
input double   InpTope          = 1.0;       // Fraccion maxima del equity (1 = nunca apalanca)
input double   InpPesoCartera   = 1.0;       // Peso de esta pata en la cartera (multiplica f)

input group "====== EJECUCION ======"
input string   InpSimbolo       = "";        // Simbolo a operar (vacio = el del grafico)
input int      InpMagic         = 100073;    // Magic Number (073)
input int      InpDesviacionPts = 30;        // Desviacion maxima (puntos)

input group "====== AVISOS Y PARIDAD ======"
input bool     InpPush          = false;     // Push al movil en entradas, salidas y errores
input bool     InpLatido        = true;      // Una linea "073 LATIDO" al dia en el diario
input string   InpHoraLatido    = "23:30";   // Hora servidor del latido diario (HH:MM)
input string   InpEtiqueta      = "";        // Si no esta vacia: paridad_<etiqueta>_trades.csv en Common\Files
input bool     InpDiagnostico   = false;     // CSV por vela 073_diagnostico.csv en Common\Files

//--- reintentos de una orden que el broker rechaza por un motivo pasajero (requote, precio movido, conexion)
#define VERSION_073         "1.01"
#define REINTENTOS_MAX      20     // intentos antes de rendirse (mercado cerrado / sin cotizacion no cuentan)
#define ESPERA_CERRADO_SEG  60     // segundos entre intentos tras "market closed" SOLO si el simbolo no tiene tabla de sesiones
#define ESPERA_PASAJERO_SEG 5      // segundos entre intentos tras un error pasajero

//--- objetos de trading
CTrade         g_trade;
CPositionInfo  g_pos;

//--- simbolo operado
string         g_sym = "";
int            g_digits = 2;
bool           g_tester = false;
bool           g_hayTabla = false;             // el simbolo tiene tabla de sesiones (SymbolInfoSessionTrade)

//--- velas D1 CERRADAS, cronologicas ([0] = la mas vieja, [g_n-1] = la ultima cerrada = k)
MqlRates       g_velas[];
int            g_n = 0;

//--- estado de la vela en curso
datetime       g_ultimaVela = 0;             // time de la vela D1 en curso (0 = aun ninguna)
double         g_atrK = EMPTY_VALUE;         // ATR14 Wilder en k (dimensiona la entrada de hoy)
bool           g_pendSal = false;            // salida de la apertura pendiente de ejecutar
bool           g_pendEnt = false;            // entrada de la apertura pendiente de ejecutar
int            g_intentos = 0;               // intentos fallidos por error pasajero
datetime       g_proximoIntento = 0;         // no reintentar antes de esta hora
bool           g_avisoCerrado = false;       // ya se aviso de que la sesion esta cerrada (una vez al dia)
bool           g_arrastreSal = false;        // salida de ayer sin ejecutar: se cierra hoy (el motor ya esta plano)
bool           g_arrastreEnt = false;        // entrada de ayer sin ejecutar: se replica hoy si el motor sigue largo

//--- ficheros y latido
int            g_hDiag = INVALID_HANDLE;
int            g_hLog  = INVALID_HANDLE;
datetime       g_ultimoLatido = 0;

//+------------------------------------------------------------------+
bool OK(double x) { return (x != EMPTY_VALUE); }
datetime Fecha(datetime t) { return (datetime)(t - (t % 86400)); }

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
//| Abre un CSV en Common\Files. En el tester se empieza de cero      |
//| (el reconciliador quiere un fichero por corrida); en real se     |
//| anade al final para no perder historia al reiniciar el EA.       |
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
      Print("073: no se pudo abrir ", nombre, " en Common\\Files (error ", GetLastError(), ")");
   return h;
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpNEntrada < 1 || InpNSalida < 1 || InpSMA < 2 || InpATRPeriodo < 2)
   {
      Print("073: periodos incoherentes (n_entrada, n_salida >= 1; sma, ATR >= 2)");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpRiesgoPct <= 0.0 || InpKATR <= 0.0 || InpTope <= 0.0 || InpPesoCartera <= 0.0 || InpPesoCartera > 1.0)
   {
      Print("073: tamano incoherente (riesgo, k_atr, tope > 0; 0 < peso <= 1)");
      return(INIT_PARAMETERS_INCORRECT);
   }

   g_tester = (bool)MQLInfoInteger(MQL_TESTER);
   g_sym = (InpSimbolo == "" ? _Symbol : InpSimbolo);
   if(g_sym != _Symbol && !SymbolSelect(g_sym, true))
   {
      Print("073: el simbolo ", g_sym, " no existe en el Observador de mercado");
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
      g_hDiag = AbrirCSV("073_diagnostico.csv",
                         "fecha_vela,open,high,low,close,min_entrada,max_salida,sma,atr,entrada,salida,en_pos,accion\n");

   g_ultimaVela = 0;
   g_pendSal = false; g_pendEnt = false;
   g_arrastreSal = false; g_arrastreEnt = false;
   g_ultimoLatido = 0;
   if(!g_tester)
      EventSetTimer(15);                      // en real: reintentos y latido aunque no lleguen ticks

   // sesiones del simbolo (para saber cuando se puede mandar la orden de la apertura)
   string ses = "";
   for(int d = 1; d <= 5; d++)
   {
      datetime a, b;
      for(int k = 0; SymbolInfoSessionTrade(g_sym, (ENUM_DAY_OF_WEEK)d, k, a, b); k++)
         ses += StringFormat(" %d:[%s-%s]", d, TimeToString(a, TIME_MINUTES), TimeToString(b, TIME_MINUTES));
   }
   g_hayTabla = (ses != "");
   Print("073 EA VIVO === TIS 073 DOBLE7 SMH v", VERSION_073, " === ", g_sym, " | ", (g_tester ? "TESTER" : "REAL"),
         " | entrada Close<=min(", InpNEntrada, ") y Close>SMA", InpSMA, " -> salida Close>=max(", InpNSalida, ")",
         " | riesgo ", InpRiesgoPct, "% x ", InpKATR, "ATR(", InpATRPeriodo, ") tope ", InpTope, " peso ", InpPesoCartera,
         " | magic ", InpMagic, " | contrato ", SymbolInfoDouble(g_sym, SYMBOL_TRADE_CONTRACT_SIZE),
         " step ", SymbolInfoDouble(g_sym, SYMBOL_VOLUME_STEP), " | sesiones", (ses == "" ? " (sin datos)" : ses),
         " | etiqueta '", InpEtiqueta, "' push ", (InpPush ? "ON" : "OFF"), " latido ", (InpLatido ? InpHoraLatido : "OFF"));
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(!g_tester) EventKillTimer();
   if(g_hDiag != INVALID_HANDLE) { FileClose(g_hDiag); g_hDiag = INVALID_HANDLE; }
   if(g_hLog  != INVALID_HANDLE) { FileClose(g_hLog);  g_hLog  = INVALID_HANDLE; }
   Print("073: EA detenido (motivo ", reason, ")");
}

//+------------------------------------------------------------------+
//| OnTick / OnTimer: la misma rutina. La regla se evalua una vez por |
//| vela D1 (en su primer tick); el resto de ticks solo reintentan    |
//| las ordenes pendientes y, en real, mandan el latido.              |
//+------------------------------------------------------------------+
void OnTick()  { Procesar(); }
void OnTimer() { if(!g_tester) Procesar(); }

void Procesar()
{
   datetime t = iTime(g_sym, PERIOD_D1, 0);
   if(t > 0 && t != g_ultimaVela)
   {
      if(g_pendSal || g_pendEnt)
         ArrastrarPendientes();
      g_ultimaVela = t;
      NuevoDia();
   }
   else if(g_pendSal || g_pendEnt)
      Apertura();
   if(InpLatido && !g_tester)
      Latido();
}

//+------------------------------------------------------------------+
//| Copia TODAS las velas D1 cerradas (desde la 1 hacia atras) en     |
//| orden cronologico: CopyRates(D1, 1, total-1), como el molde 015.  |
//| El ATR Wilder necesita la recursion completa desde la primera.    |
//+------------------------------------------------------------------+
bool CargarVelas()
{
   int total = Bars(g_sym, PERIOD_D1);
   if(total < 2)
      return false;
   int n = CopyRates(g_sym, PERIOD_D1, 1, total - 1, g_velas);
   if(n < 2)
   {
      Print("073: CopyRates devolvio ", n, " (error ", GetLastError(), ")");
      return false;
   }
   g_n = n;
   return true;
}

//--- indicadores: replican codigo/sentinel/indicadores.py sobre la serie de cierres ----------

//+------------------------------------------------------------------+
//| SMA simple de cierres terminando en i, ventana n que incluye i.   |
//| EMPTY_VALUE si faltan velas (= min_periods=n de pandas).          |
//+------------------------------------------------------------------+
double SMACierres(int i, int n)
{
   if(i < n - 1 || i < 0)
      return EMPTY_VALUE;
   double s = 0.0;
   for(int j = i - n + 1; j <= i; j++)
      s += g_velas[j].close;
   return s / n;
}

//+------------------------------------------------------------------+
//| Minimo / maximo de los n ultimos cierres terminando en i (la      |
//| propia vela i incluida) = c.rolling(n).min() / .max() de pandas.  |
//| EMPTY_VALUE si faltan velas (rolling con min_periods = n -> NaN,  |
//| y una comparacion con NaN es False: no hay senal).                |
//+------------------------------------------------------------------+
double MinCierres(int i, int n)
{
   if(i < n - 1 || i < 0)
      return EMPTY_VALUE;
   double m = g_velas[i].close;
   for(int j = i - n + 1; j <= i; j++)
      m = MathMin(m, g_velas[j].close);
   return m;
}

double MaxCierres(int i, int n)
{
   if(i < n - 1 || i < 0)
      return EMPTY_VALUE;
   double m = g_velas[i].close;
   for(int j = i - n + 1; j <= i; j++)
      m = MathMax(m, g_velas[j].close);
   return m;
}

//+------------------------------------------------------------------+
//| ATR Wilder sobre todas las velas cerradas (valor en la ultima):   |
//| true_range.ewm(alpha=1/n, adjust=False, min_periods=n).mean().    |
//| TR(0) = H - L (el shift(1) deja NaN y el max lo ignora). Copia    |
//| literal del 015, que ya cuadro contra el motor.                   |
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
//| Senal doble7 al cierre de la vela k (doble7.senal):                |
//|   entrada = (c <= c.rolling(n_entrada).min()) & (c > sma(c, sma)) |
//|   salida  =  c >= c.rolling(n_salida).max()                        |
//+------------------------------------------------------------------+
void Senal(int k, bool &ent, bool &sal, double &mn, double &mx, double &sma)
{
   mn  = MinCierres(k, InpNEntrada);
   mx  = MaxCierres(k, InpNSalida);
   sma = SMACierres(k, InpSMA);
   double c = g_velas[k].close;
   ent = OK(mn) && OK(sma) && (c <= mn) && (c > sma);
   sal = OK(mx) && (c >= mx);
}

//+------------------------------------------------------------------+
//| Posicion de este EA en el simbolo (ticket, lado +1/-1; 0 si nada) |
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

//+------------------------------------------------------------------+
//| Primer tick de la vela D1 nueva: senal al cierre de ayer (k) ->   |
//| ordenes a mercado en la apertura de hoy. Primero la SALIDA, luego |
//| la ENTRADA (ejecucion._simular). Si el mercado aun esta cerrado,  |
//| quedan pendientes y Apertura() las reintenta en cada tick.        |
//+------------------------------------------------------------------+
void NuevoDia()
{
   g_pendSal = false; g_pendEnt = false;
   g_intentos = 0; g_proximoIntento = 0; g_avisoCerrado = false;
   if(!CargarVelas())
   {
      Print("073: sin velas en la apertura de ", TimeToString(g_ultimaVela, TIME_DATE), "; se reintenta en el siguiente tick");
      g_ultimaVela = 0;                      // que el siguiente tick vuelva a intentarlo
      return;
   }
   int k = g_n - 1;
   bool ent = false, sal = false;
   double mn, mx, sma;
   Senal(k, ent, sal, mn, mx, sma);
   g_atrK = ATRWilderUltimo(InpATRPeriodo);

   int lado; ulong tk = Ticket(lado);
   bool enPos = (tk != 0);
   // Arrastre de la vela anterior (solo en real; ver cabecera): una SALIDA no ejecutada deja al motor plano y
   // al EA en posicion -> se cierra hoy. Una ENTRADA no ejecutada deja al motor largo desde ayer -> se replica
   // hoy, salvo que ayer al cierre saltara la salida (el motor saldria en esta misma apertura: no se entra).
   bool arrSal = g_arrastreSal && enPos;
   bool arrEnt = g_arrastreEnt && !sal;
   g_arrastreSal = false; g_arrastreEnt = false;
   g_pendSal = enPos && (sal || arrSal);                     // salida: solo si hay posicion
   g_pendEnt = (ent || arrEnt) && (!enPos || g_pendSal);     // entrada: solo si queda plano (no piramida)
   string accion = (g_pendSal ? "SALIDA" : "") + (g_pendEnt ? (g_pendSal ? "+ENTRADA" : "ENTRADA") : "");
   if(arrSal || arrEnt) accion = "ARRASTRE:" + accion;

   Print("073 VELA ", TimeToString(g_velas[k].time, TIME_DATE), " close=", DoubleToString(g_velas[k].close, g_digits),
         " min", InpNEntrada, "=", (OK(mn) ? DoubleToString(mn, g_digits) : "-"),
         " max", InpNSalida, "=", (OK(mx) ? DoubleToString(mx, g_digits) : "-"),
         " sma", InpSMA, "=", (OK(sma) ? DoubleToString(sma, g_digits) : "-"),
         " atr=", (OK(g_atrK) ? DoubleToString(g_atrK, 4) : "-"),
         " entrada=", (ent ? 1 : 0), " salida=", (sal ? 1 : 0), " en_pos=", (enPos ? 1 : 0),
         " -> ", (accion == "" ? "nada" : accion));

   if(g_hDiag != INVALID_HANDLE)
   {
      FileWriteString(g_hDiag, StringFormat("%s,%s,%s,%s,%s,%s,%s,%s,%s,%d,%d,%d,%s\n",
                      TimeToString(g_velas[k].time, TIME_DATE),
                      DoubleToString(g_velas[k].open, g_digits), DoubleToString(g_velas[k].high, g_digits),
                      DoubleToString(g_velas[k].low, g_digits), DoubleToString(g_velas[k].close, g_digits),
                      (OK(mn) ? DoubleToString(mn, g_digits) : ""), (OK(mx) ? DoubleToString(mx, g_digits) : ""),
                      (OK(sma) ? DoubleToString(sma, 4) : ""), (OK(g_atrK) ? DoubleToString(g_atrK, 6) : ""),
                      (ent ? 1 : 0), (sal ? 1 : 0), (enPos ? 1 : 0), accion));
      FileFlush(g_hDiag);
   }

   if(g_pendSal || g_pendEnt)
      Apertura();
}

//+------------------------------------------------------------------+
//| Hay sesion de negociacion abierta ahora (hora servidor)? Se mira  |
//| la tabla de sesiones del simbolo; sin tabla, se asume abierta y   |
//| manda el retcode del broker.                                      |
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

//+------------------------------------------------------------------+
//| El retcode permite reintentar? Mercado cerrado / sin cotizacion:  |
//| siempre (hasta la vela siguiente), en cada tick si hay tabla de   |
//| sesiones. Errores pasajeros: hasta REINTENTOS_MAX veces.          |
//+------------------------------------------------------------------+
bool Reintentable(uint retcode)
{
   if(retcode == TRADE_RETCODE_MARKET_CLOSED || retcode == TRADE_RETCODE_PRICE_OFF)
   {
      // Con tabla de sesiones SesionAbierta() ya ha dicho "abierta": si el broker aun rechaza (tabla y servidor
      // no coinciden, o sin cotizacion justo a las 16:32) se reintenta en CADA tick, como TIS_Libreria, para
      // llenar en el primer tick negociable (el open D1 del motor). Sin tabla se espera ESPERA_CERRADO_SEG.
      g_proximoIntento = (g_hayTabla ? 0 : TimeTradeServer() + ESPERA_CERRADO_SEG);
      if(!g_avisoCerrado)
      {
         Print("073: ", (retcode == TRADE_RETCODE_MARKET_CLOSED ? "mercado cerrado" : "sin cotizacion (price off)"),
               " en la apertura de la vela; la orden queda pendiente y se reintenta");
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
//| Ordenes de la apertura: salida y luego entrada. Se reintenta si   |
//| la sesion esta cerrada (CFD de ETF: la vela llega antes de las    |
//| 16:32) o si el broker devuelve un error pasajero.                 |
//+------------------------------------------------------------------+
void Apertura()
{
   if(!g_pendSal && !g_pendEnt) return;
   if(TimeTradeServer() < g_proximoIntento) return;
   if(!SesionAbierta())
   {
      if(!g_avisoCerrado)
      {
         Print("073: sesion cerrada en la apertura de la vela ", TimeToString(g_ultimaVela, TIME_DATE),
               "; ", (g_pendSal ? "SALIDA " : ""), (g_pendEnt ? "ENTRADA " : ""), "pendiente hasta que abra");
         g_avisoCerrado = true;
      }
      return;
   }

   int lado; ulong tk = Ticket(lado);
   if(g_pendSal)
   {
      if(tk == 0)
         g_pendSal = false;                  // ya no hay posicion (cerrada fuera del EA)
      else if(Cerrar(tk, lado, "senal"))
      {
         g_pendSal = false;
         tk = 0;
      }
      else if(!Reintentable(g_trade.ResultRetcode()))
      {
         g_pendSal = false;
         string m = StringFormat("073 ERROR: no se pudo cerrar la posicion de %s en la apertura de %s: %s (%u)", g_sym,
                                 TimeToString(g_ultimaVela, TIME_DATE), g_trade.ResultRetcodeDescription(), g_trade.ResultRetcode());
         Print(m); Avisar(m);
      }
      if(g_pendSal) return;                  // la entrada espera a que se ejecute la salida (orden del motor)
   }
   if(g_pendEnt)
   {
      if(tk != 0)
      {
         g_pendEnt = false;                  // sigue en posicion: la senal de entrada no piramida
         return;
      }
      if(Abrir(1, SymbolInfoDouble(g_sym, SYMBOL_BID), "senal"))
         g_pendEnt = false;
      else if(!Reintentable(g_trade.ResultRetcode()))
      {
         g_pendEnt = false;
         string m = StringFormat("073 ERROR: no se pudo comprar %s en la apertura de %s: %s (%u)", g_sym,
                                 TimeToString(g_ultimaVela, TIME_DATE), g_trade.ResultRetcodeDescription(), g_trade.ResultRetcode());
         Print(m); Avisar(m);
      }
   }
}

//+------------------------------------------------------------------+
//| Tamano riesgo1pct_2atr (ejecucion.py):                            |
//|   f = min(tope, riesgo / (k_atr * atr_sz[i-1] / px_in)) * peso    |
//| precioRef = BID del fill (el motor entra al open, que es BID).    |
//| Lotes acotados a SYMBOL_VOLUME_MIN/MAX (ESPEC_EA.md); topado=true |
//| si actua el maximo: el motor no tiene tope de lotes (cabecera).   |
//+------------------------------------------------------------------+
double CalcularLotes(double atrPrev, double precio, double &fOut, bool &topado)
{
   double equity   = AccountInfoDouble(ACCOUNT_EQUITY);
   double contrato = SymbolInfoDouble(g_sym, SYMBOL_TRADE_CONTRACT_SIZE);
   double step     = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_STEP);
   double lotMin   = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MIN);
   double lotMax   = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MAX);
   double f = InpTope;                                     // sin ATR (faltan velas): el tope, como el motor
   if(OK(atrPrev) && atrPrev > 0.0 && precio > 0.0)
      f = MathMin(InpTope, (InpRiesgoPct / 100.0) / (InpKATR * atrPrev / precio));
   f = f * InpPesoCartera;
   fOut = f;
   double lotes = f * equity / (precio * contrato);
   if(step > 0.0) lotes = MathRound(lotes / step) * step;   // al step mas cercano (el motor usa la fraccion exacta)
   lotes = MathMax(lotes, lotMin);
   topado = (lotMax > 0.0 && lotes > lotMax);
   if(topado)
   {
      // Tope del simbolo (SMH: 1000). f (y el log) sigue siendo la fraccion que pide la regla, no la ejecutada.
      Print(StringFormat("073 AVISO: lotes objetivo %.2f > lote maximo %.2f de %s (precio %s, equity %.2f, f=%.4f): "
                         "se manda el maximo; el nocional queda en el %.0f%% del que simula el motor",
                         lotes, lotMax, g_sym, DoubleToString(precio, g_digits), equity, f, 100.0 * lotMax / lotes));
      lotes = lotMax;
   }
   return NormalizeDouble(lotes, 2);
}

//+------------------------------------------------------------------+
//| Log de paridad (igual que Log() de TIS_Libreria): el reconciliador|
//| empareja la hora con el deal del informe del tester.              |
//+------------------------------------------------------------------+
void Log(string accion, int lado, double lotes, double f, string motivo)
{
   if(g_hLog == INVALID_HANDLE) return;
   FileWriteString(g_hLog, StringFormat("%s,%s,%d,%s,%s,%.2f,%.6f,%s,%.2f,%s\n",
                   TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), accion, lado,
                   DoubleToString(SymbolInfoDouble(g_sym, SYMBOL_BID), g_digits),
                   DoubleToString(SymbolInfoDouble(g_sym, SYMBOL_ASK), g_digits),
                   lotes, f, (OK(g_atrK) ? DoubleToString(g_atrK, 6) : ""), AccountInfoDouble(ACCOUNT_EQUITY), motivo));
   FileFlush(g_hLog);
}

//+------------------------------------------------------------------+
bool Abrir(int lado, double precioRef, string motivo)
{
   double f = 0.0; bool topado = false;
   double lotes = CalcularLotes(g_atrK, precioRef, f, topado);
   if(lotes <= 0.0)
   {
      Print("073: lotes calculados <= 0 (precio ", precioRef, ", equity ", AccountInfoDouble(ACCOUNT_EQUITY), ")");
      return false;
   }
   string comentario = StringFormat("073 D7 f=%.3f", f);
   bool ok = (lado == 1) ? g_trade.Buy(lotes, g_sym, 0.0, 0.0, 0.0, comentario)
                         : g_trade.Sell(lotes, g_sym, 0.0, 0.0, 0.0, comentario);
   if(ok)
   {
      Log("IN", lado, lotes, f, (topado ? motivo + ";tope_lotes" : motivo));
      string m = StringFormat("073 ENTRADA %s %s %.2f lotes%s @ %s (f=%.4f atr=%s equity=%.2f)", (lado == 1 ? "COMPRA" : "VENTA"),
                              g_sym, lotes, (topado ? " (TOPE DEL SIMBOLO)" : ""), DoubleToString(g_trade.ResultPrice(), g_digits), f,
                              (OK(g_atrK) ? DoubleToString(g_atrK, 4) : "-"), AccountInfoDouble(ACCOUNT_EQUITY));
      Print(m); Avisar(m);
   }
   else
      Print("073: error abriendo: ", g_trade.ResultRetcodeDescription(), " (", g_trade.ResultRetcode(), ")");
   return ok;
}

//+------------------------------------------------------------------+
bool Cerrar(ulong ticket, int lado, string motivo)
{
   if(g_trade.PositionClose(ticket))
   {
      Log("OUT", lado, 0.0, 0.0, motivo);
      string m = StringFormat("073 SALIDA %s @ %s [%s] equity=%.2f", g_sym, DoubleToString(g_trade.ResultPrice(), g_digits),
                              motivo, AccountInfoDouble(ACCOUNT_EQUITY));
      Print(m); Avisar(m);
      return true;
   }
   Print("073: error cerrando #", ticket, ": ", g_trade.ResultRetcodeDescription(), " (", g_trade.ResultRetcode(), ")");
   return false;
}

//+------------------------------------------------------------------+
//| La vela D1 cambio con ordenes de la apertura aun pendientes (en   |
//| real: desconexion, dia sin negociacion). El motor siempre llena   |
//| en la apertura de t+1, asi que no se descartan: se ARRASTRAN y    |
//| NuevoDia() las resuelve con la senal de hoy (ver cabecera).       |
//+------------------------------------------------------------------+
void ArrastrarPendientes()
{
   g_arrastreSal = g_pendSal;
   g_arrastreEnt = g_pendEnt;
   string m = StringFormat("073 AVISO: la vela %s paso sin ejecutar su %s%s en %s; se arrastra a la apertura de hoy "
                           "(la salida se ejecuta; la entrada solo si el motor sigue largo)",
                           TimeToString(g_ultimaVela, TIME_DATE), (g_pendSal ? "SALIDA" : ""),
                           (g_pendEnt ? (g_pendSal ? "+ENTRADA" : "ENTRADA") : ""), g_sym);
   Print(m); Avisar(m);
   g_pendSal = false; g_pendEnt = false;
}

//+------------------------------------------------------------------+
void Avisar(string msg)
{
   if(!InpPush || g_tester) return;
   if(!SendNotification(msg))
      Print("073: no se pudo enviar el push (error ", GetLastError(), ")");
}

//+------------------------------------------------------------------+
//| Latido diario a InpHoraLatido (hora servidor): una linea al dia,  |
//| el timer la manda aunque no haya ticks (fin de semana incluido).  |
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
      pos = StringFormat("SI %s %.2f lotes desde %s (%.2f $)", (lado == 1 ? "largo" : "corto"), g_pos.Volume(),
                         TimeToString(g_pos.Time(), TIME_DATE), g_pos.Profit() + g_pos.Swap());
   Print(StringFormat("073 LATIDO %s | equity %.2f | posicion %s | pendiente %s | ultima vela %s",
                      TimeToString(ahora, TIME_DATE | TIME_MINUTES), AccountInfoDouble(ACCOUNT_EQUITY), pos,
                      ((g_pendSal || g_pendEnt) ? "SI" : "no"),
                      (g_n > 0 ? TimeToString(g_velas[g_n - 1].time, TIME_DATE) : "-")));
}
//+------------------------------------------------------------------+
