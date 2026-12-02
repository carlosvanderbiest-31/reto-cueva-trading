//+------------------------------------------------------------------+
//|  TIS_015_IBS_NDX_LIVE.mq5                                        |
//|  Estrategia 015 - IBS mean reversion sobre NDX (Darwinex)        |
//|  VERSION DE PRODUCCION (forward / live)  |  magic 100015         |
//|                                                                  |
//|  Fuente: Pagonidis (2012), "The IBS effect in equity ETFs".      |
//|  Senal Python (la verdad): codigo/estrategias/015_ibs_ndx.py     |
//|     -> modulo codigo/estrategias/libreria/ibs.py                 |
//|  Motor replicado: codigo/sentinel/ejecucion.py (_simular) y      |
//|     codigo/sentinel/indicadores.py (sma, atr, ibs).              |
//|                                                                  |
//|  REGLA (literal del modulo ibs.py):                              |
//|    IBS = (C - L) / (H - L)        (rango 0 -> IBS = 0.5)         |
//|    ENTRADA (solo largo): IBS(t) < 0.2  Y  Close(t) > SMA200(t)   |
//|    SALIDA:               IBS(t) > 0.8  (sin filtro de tendencia) |
//|    Evaluada al cierre de la vela D1 t; ejecutada a MERCADO en la |
//|    APERTURA de t+1 (primer tick de la vela D1 nueva). Primero la |
//|    SALIDA y luego la ENTRADA: el motor puede salir y volver a    |
//|    entrar en la misma apertura.                                  |
//|                                                                  |
//|  TAMANO riesgo1pct_2atr (ejecucion.SIZING), identico al motor:  |
//|    f = min(InpTope, riesgo% / (k * ATR14_Wilder(t) / precio))    |
//|        * InpPesoCartera                                          |
//|    lotes = f * equity / (precio * contrato), al step mas cercano |
//|    El ATR SOLO dimensiona: no se coloca NINGUN stop real; la     |
//|    unica salida es la senal de IBS, como en el motor.            |
//|                                                                  |
//|  ESTE FICHERO = experts/015_IBS_NDX/TIS_015_IBS_NDX.mq5 (el EA   |
//|  de tester, que CUADRA 225/225 con el motor) + lo que pide       |
//|  reportes/entrega_reto_2026-10/ESPEC_EA.md para operar en real:  |
//|   1) inputs comunes (InpSimbolo, InpTope, InpPesoCartera,        |
//|      InpMinAntesCierre, InpPush, InpLatido, InpEtiqueta, ...);   |
//|   2) si el mercado esta cerrado en el primer tick de la vela     |
//|      (SymbolInfoSessionTrade / TRADE_RETCODE_MARKET_CLOSED), la  |
//|      orden queda PENDIENTE y se reintenta en cada tick y cada    |
//|      minuto (patron Apertura() de TIS_Libreria; el 037 lo        |
//|      necesito con XAUUSD);                                       |
//|   3) log de paridad paridad_<etiqueta>_trades.csv (Common\Files)|
//|      con las columnas que lee el reconciliador;                  |
//|   4) latido diario en el diario de expertos y push opcional.     |
//|  La regla, el ATR, el tamano y el orden salida->entrada NO       |
//|  cambian respecto al EA de tester.                               |
//|  Sin kill-switch: los frenos los lleva el EA maestro de cartera. |
//+------------------------------------------------------------------+
#property copyright   "Trade It Simple - Sentinel"
#property link        "https://tradeitsimplesolutions.com"
#property version     "1.00"
#property description "Sentinel 015 LIVE - IBS mean reversion NDX: IBS<0.2 y C>SMA200 -> largo en la apertura; IBS>0.8 -> fuera"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

input group "====== 015 REGLA (canonica de la fuente - NO OPTIMIZAR) ======"
input double   InpIBSEntrada     = 0.20;     // IBS de entrada (IBS < valor)
input double   InpIBSSalida      = 0.80;     // IBS de salida  (IBS > valor)
input int      InpSMA            = 200;      // Filtro de tendencia: Close > SMA(n)

input group "====== TAMANO riesgo1pct_2atr ======"
input double   InpRiesgoPct      = 1.0;      // Riesgo por operacion (% del equity)
input double   InpKATR           = 2.0;      // Multiplo de ATR (stop implicito: solo dimensiona)
input int      InpATRPeriodo     = 14;       // Periodo del ATR Wilder
input double   InpTope           = 1.0;      // Tope del nocional (fraccion del equity)
input double   InpPesoCartera    = 1.0;      // Peso en la cartera (multiplica f; 0-1)

input group "====== EJECUCION ======"
input string   InpSimbolo        = "";       // Simbolo (vacio = el del grafico)
input int      InpMagic          = 100015;   // Magic Number (015)
input int      InpDesviacionPts  = 30;       // Desviacion maxima (puntos)
input int      InpMinAntesCierre = 0;        // NO APLICABLE (regla de apertura): se ignora
input string   InpCierreMedioDia = "20:15";  // NO APLICABLE (regla de apertura): se ignora

input group "====== AVISOS Y PARIDAD ======"
input bool     InpPush           = false;    // Push al movil en entradas, salidas y errores
input bool     InpLatido         = true;     // Una linea "015 LATIDO" al dia en el diario
input string   InpHoraLatido     = "23:30";  // Hora servidor del latido (HH:MM)
input string   InpEtiqueta       = "";       // Si no esta vacia: paridad_<etiqueta>_trades.csv en Common\Files
input bool     InpDiagnostico    = false;    // CSV por vela 015_diagnostico.csv (Common\Files)

//--- objetos de trading
CTrade         g_trade;
CPositionInfo  g_pos;

//--- simbolo operado
string         g_sim    = "";
int            g_digits = 1;
bool           g_tester = false;

//--- series del simbolo (velas CERRADAS, cronologicas: [0] = la mas vieja, [g_n-1] = la ultima cerrada)
MqlRates       g_velas[];
int            g_n = 0;

//--- estado
datetime       g_ultimaVela   = 0;               // vela D1 ya evaluada
int            g_hDiag        = INVALID_HANDLE;  // 015_diagnostico.csv
int            g_hLog         = INVALID_HANDLE;  // paridad_<etiqueta>_trades.csv
bool           g_pendSal      = false;           // salida de la apertura aun no ejecutada (sesion cerrada)
bool           g_pendEnt      = false;           // entrada de la apertura aun no ejecutada
double         g_atrK         = EMPTY_VALUE;     // ATR14 Wilder de la ultima vela cerrada (dimensiona)
double         g_ibsK         = 0.0;             // IBS de la ultima vela cerrada
double         g_smaK         = EMPTY_VALUE;     // SMA(n) de la ultima vela cerrada
string         g_accion       = "";              // lo ejecutado hoy (diagnostico)
double         g_fHoy         = 0.0;             // f de la entrada de hoy (diagnostico)
double         g_lotesHoy     = 0.0;             // lotes de la entrada de hoy (diagnostico)
bool           g_avisoCerrado = false;           // ya se escribio hoy que la sesion estaba cerrada
bool           g_avisoTrans   = false;           // ya se mando hoy el push de un error transitorio
datetime       g_ultimoLatido = 0;               // dia del ultimo latido

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpIBSEntrada <= 0.0 || InpIBSEntrada >= InpIBSSalida || InpIBSSalida >= 1.0)
   {
      Print("015: umbrales de IBS incoherentes (0 < entrada < salida < 1)");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpSMA < 2 || InpATRPeriodo < 2)
   {
      Print("015: periodos incoherentes");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpRiesgoPct <= 0.0 || InpKATR <= 0.0 || InpTope <= 0.0 || InpPesoCartera < 0.0 || InpPesoCartera > 1.0)
   {
      Print("015: tamano incoherente (riesgo > 0, k > 0, tope > 0, peso en 0-1)");
      return(INIT_PARAMETERS_INCORRECT);
   }

   g_tester = (bool)MQLInfoInteger(MQL_TESTER);
   g_sim    = (InpSimbolo == "" ? _Symbol : InpSimbolo);
   if(!SymbolSelect(g_sim, true))
   {
      Print("015: el simbolo '", g_sim, "' no existe en este terminal");
      return(INIT_PARAMETERS_INCORRECT);
   }
   g_digits = (int)SymbolInfoInteger(g_sim, SYMBOL_DIGITS);

   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints(InpDesviacionPts);
   g_trade.SetTypeFillingBySymbol(g_sim);
   g_trade.SetAsyncMode(false);

   ArraySetAsSeries(g_velas, false);

   if(InpEtiqueta != "")
      g_hLog = AbrirCSV("paridad_" + InpEtiqueta + "_trades.csv",
                        "hora,accion,lado,bid,ask,lotes,f,atr,equity,motivo\n");
   if(InpDiagnostico)
      g_hDiag = AbrirCSV("015_diagnostico.csv",
                         "fecha_vela,high,low,close,ibs,sma200,atr14,entrada,salida,en_pos,accion,f,lotes\n");

   g_ultimaVela = 0;
   g_pendSal = false; g_pendEnt = false;
   g_ultimoLatido = 0;
   if(!g_tester)
      EventSetTimer(60);                       // reintentos de la apertura y latido aunque no lleguen ticks

   ImprimirSesiones();
   Print("015 EA VIVO === TIS 015 IBS NDX LIVE v1.00 === ", g_sim, " | ", (g_tester ? "TESTER" : "REAL"),
         " | IBS<", DoubleToString(InpIBSEntrada, 2), " y C>SMA", InpSMA,
         " -> salida IBS>", DoubleToString(InpIBSSalida, 2),
         " | riesgo ", InpRiesgoPct, "% x ", InpKATR, "ATR(", InpATRPeriodo, ") tope ", InpTope, " peso ", InpPesoCartera,
         " | magic ", InpMagic, " | contrato ", SymbolInfoDouble(g_sim, SYMBOL_TRADE_CONTRACT_SIZE),
         " step ", SymbolInfoDouble(g_sim, SYMBOL_VOLUME_STEP),
         " | paridad ", (g_hLog != INVALID_HANDLE ? "paridad_" + InpEtiqueta + "_trades.csv" : "no"),
         " | push ", (InpPush ? "SI" : "no"), " | latido ", (InpLatido ? InpHoraLatido : "no"));
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(!g_tester) EventKillTimer();
   if(g_hDiag != INVALID_HANDLE) { FileClose(g_hDiag); g_hDiag = INVALID_HANDLE; }
   if(g_hLog  != INVALID_HANDLE) { FileClose(g_hLog);  g_hLog  = INVALID_HANDLE; }
   Print("015: EA detenido (motivo ", reason, ")");
}

//+------------------------------------------------------------------+
//| CSV en Common\Files. En el tester cada pasada empieza limpia;     |
//| en real se CONSERVA lo escrito (se anade al final) para que un    |
//| reinicio del VPS no borre el historico de fills.                  |
//+------------------------------------------------------------------+
int AbrirCSV(string nombre, string cabecera)
{
   int h;
   if(g_tester)
      h = FileOpen(nombre, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   else
   {
      h = FileOpen(nombre, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(h != INVALID_HANDLE) FileSeek(h, 0, SEEK_END);
   }
   if(h == INVALID_HANDLE)
   {
      Print("015: no se pudo abrir ", nombre, " (error ", GetLastError(), ")");
      return h;
   }
   if(FileSize(h) == 0)
      FileWriteString(h, cabecera);
   return h;
}

//+------------------------------------------------------------------+
//| Tabla de sesiones de trading del simbolo (para el diario)         |
//+------------------------------------------------------------------+
void ImprimirSesiones()
{
   for(int d = 0; d <= 6; d++)
   {
      datetime a, b;
      string ss = "";
      for(int k = 0; SymbolInfoSessionTrade(g_sim, (ENUM_DAY_OF_WEEK)d, k, a, b); k++)
         ss += StringFormat(" [%s-%s]", TimeToString(a, TIME_MINUTES), TimeToString(b, TIME_MINUTES));
      if(ss != "")
         Print("015: sesion de trading dia ", d, " (0=dom):", ss);
   }
}

//+------------------------------------------------------------------+
//| La regla solo se evalua en el primer tick de cada vela D1, que es |
//| donde el precio disponible es la APERTURA de la vela nueva. Si la |
//| sesion aun esta cerrada, las ordenes quedan pendientes y se       |
//| reintentan en cada tick (y cada minuto desde OnTimer en real).    |
//+------------------------------------------------------------------+
void OnTick()
{
   datetime t = iTime(g_sim, PERIOD_D1, 0);
   if(t > 0 && t != g_ultimaVela)
   {
      if(!CargarVelas())                       // sin velas todavia: se reintenta en el siguiente tick
         return;
      g_ultimaVela = t;
      NuevoDia();
   }
   else if(g_pendSal || g_pendEnt)
      Apertura();
   Latido();
}

//+------------------------------------------------------------------+
//| OnTimer (solo en real): reintento de la apertura pendiente y      |
//| latido diario aunque el simbolo no mande ticks (fin de semana).   |
//+------------------------------------------------------------------+
void OnTimer()
{
   if(g_tester) return;
   if(g_pendSal || g_pendEnt)
      Apertura();
   Latido();
}

//+------------------------------------------------------------------+
//| Copia TODAS las velas D1 cerradas (desde la 1 hacia atras) en     |
//| orden cronologico. El ATR Wilder necesita la recursion completa.  |
//+------------------------------------------------------------------+
bool CargarVelas()
{
   int total = Bars(g_sim, PERIOD_D1);
   if(total < 2)
      return false;
   int n = CopyRates(g_sim, PERIOD_D1, 1, total - 1, g_velas);
   if(n < 2)
   {
      Print("015: CopyRates devolvio ", n, " (error ", GetLastError(), ")");
      return false;
   }
   g_n = n;
   return true;
}

//+------------------------------------------------------------------+
//| IBS de la vela i. Replica sentinel.indicadores.ibs:               |
//| rango 0 -> NaN -> fillna(0.5)                                     |
//+------------------------------------------------------------------+
double IBS(int i)
{
   double rng = g_velas[i].high - g_velas[i].low;
   if(rng <= 0.0)
      return 0.5;
   return (g_velas[i].close - g_velas[i].low) / rng;
}

//+------------------------------------------------------------------+
//| SMA simple de cierres terminando en i (incluida la vela i).       |
//| EMPTY_VALUE si faltan velas (equivale al min_periods=n de pandas).|
//+------------------------------------------------------------------+
double SMACierres(int i, int n)
{
   if(i < n - 1)
      return EMPTY_VALUE;
   double s = 0.0;
   for(int k = i - n + 1; k <= i; k++)
      s += g_velas[k].close;
   return s / n;
}

//+------------------------------------------------------------------+
//| ATR Wilder sobre todas las velas cerradas (valor en la ultima).   |
//| Replica true_range(df).ewm(alpha=1/n, adjust=False): TR(0)=H-L   |
//| y recursion desde la primera vela. Identico al EA de tester.      |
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
//| Tamano riesgo1pct_2atr. Copia literal de ejecucion.py:            |
//|   f = tope; si hay ATR: f = min(tope, riesgo / (k*atr[t]/px_in)) |
//|   f *= clip(peso, 0, 1)                                           |
//| Con InpTope=1 e InpPesoCartera=1 es exactamente el EA de tester.  |
//+------------------------------------------------------------------+
double CalcularLotes(double atrPrev, double precio, double &fOut)
{
   double equity   = AccountInfoDouble(ACCOUNT_EQUITY);
   double contrato = SymbolInfoDouble(g_sim, SYMBOL_TRADE_CONTRACT_SIZE);
   double step     = SymbolInfoDouble(g_sim, SYMBOL_VOLUME_STEP);
   double lotMin   = SymbolInfoDouble(g_sim, SYMBOL_VOLUME_MIN);
   double lotMax   = SymbolInfoDouble(g_sim, SYMBOL_VOLUME_MAX);
   double f = InpTope;                                     // sin ATR valido: f = tope (como el motor)
   if(atrPrev != EMPTY_VALUE && atrPrev > 0 && precio > 0)
      f = MathMin(InpTope, (InpRiesgoPct / 100.0) / (InpKATR * atrPrev / precio));
   f *= MathMin(MathMax(InpPesoCartera, 0.0), 1.0);        // peso en la cartera (motor: f * clip(peso, 0, 1))
   fOut = f;
   double nocional = f * equity;
   double lotes = 0.0;
   if(precio > 0 && contrato > 0)
      lotes = nocional / (precio * contrato);
   if(step > 0) lotes = MathRound(lotes / step) * step;    // al step mas cercano (el motor no redondea)
   lotes = MathMax(lotes, lotMin);
   lotes = MathMin(lotes, lotMax);
   return NormalizeDouble(lotes, 2);
}

//+------------------------------------------------------------------+
ulong TicketPosicion()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol() == g_sim && g_pos.Magic() == InpMagic)
         return g_pos.Ticket();
   return 0;
}

//+------------------------------------------------------------------+
//| Evaluacion de la regla en la vela recien cerrada (g_velas[g_n-1]) |
//| y ordenes de la apertura (salida y luego entrada).                |
//+------------------------------------------------------------------+
void NuevoDia()
{
   int k = g_n - 1;
   g_ibsK = IBS(k);
   g_smaK = SMACierres(k, InpSMA);
   g_atrK = ATRWilderUltimo(InpATRPeriodo);
   bool senalValida = (g_smaK != EMPTY_VALUE);

   bool entrada = senalValida && (g_ibsK < InpIBSEntrada) && (g_velas[k].close > g_smaK);
   bool salida  = (g_ibsK > InpIBSSalida);          // la salida no depende del filtro de tendencia

   //--- una orden de ayer que no llego a ejecutarse (sesion cerrada todo el dia) no se arrastra:
   //    el motor evalua cada vela con su propia senal; se avisa y manda la senal de hoy
   if(g_pendSal || g_pendEnt)
   {
      string m = StringFormat("015 AVISO: la %s de la vela anterior no llego a ejecutarse; manda la senal de hoy",
                              (g_pendSal ? "SALIDA" : "ENTRADA"));
      Print(m); Avisar(m);
   }
   //--- arranque a mitad de dia en real: la senal de ayer se ejecuta ahora, no en la apertura
   if(!g_tester && TimeCurrent() - g_ultimaVela > 2 * 3600)
   {
      string m = StringFormat("015 AVISO: evaluacion de la vela a las %s (arranque tardio): si hay orden, va ahora y no en la apertura",
                              TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES));
      Print(m); Avisar(m);
   }

   ulong ticket = TicketPosicion();
   g_pendSal = (ticket != 0 && salida);
   g_pendEnt = entrada;
   g_accion = ""; g_fHoy = 0.0; g_lotesHoy = 0.0;
   g_avisoCerrado = false; g_avisoTrans = false;

   Apertura();

   //--- diagnostico por vela (para comparar vela a vela con el motor Python)
   if(g_hDiag != INVALID_HANDLE)
   {
      string accion = g_accion + (g_pendSal ? "+SALIDA_PENDIENTE" : "") + (g_pendEnt ? "+ENTRADA_PENDIENTE" : "");
      FileWriteString(g_hDiag, StringFormat("%s,%s,%s,%s,%.6f,%s,%s,%d,%d,%d,%s,%.4f,%.2f\n",
                      TimeToString(g_velas[k].time, TIME_DATE),
                      DoubleToString(g_velas[k].high, g_digits), DoubleToString(g_velas[k].low, g_digits),
                      DoubleToString(g_velas[k].close, g_digits), g_ibsK,
                      (g_smaK == EMPTY_VALUE ? "" : DoubleToString(g_smaK, 2)),
                      (g_atrK == EMPTY_VALUE ? "" : DoubleToString(g_atrK, 4)),
                      (entrada ? 1 : 0), (salida ? 1 : 0), (TicketPosicion() != 0 ? 1 : 0),
                      accion, g_fHoy, g_lotesHoy));
      FileFlush(g_hDiag);
   }
}

//+------------------------------------------------------------------+
//| Ordenes de la apertura: primero la SALIDA, luego la ENTRADA (solo |
//| si queda plano), como ejecucion._simular. Si la sesion esta       |
//| cerrada o el broker devuelve MARKET_CLOSED (u otro error          |
//| transitorio) la orden sigue pendiente y se reintenta.             |
//+------------------------------------------------------------------+
void Apertura()
{
   if(!SesionAbierta())
   {
      if(!g_avisoCerrado)
      {
         Print("015: sesion de ", g_sim, " cerrada a las ", TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES),
               "; la orden de la apertura queda pendiente (",
               (g_pendSal ? "SALIDA" : ""), (g_pendSal && g_pendEnt ? "+" : ""), (g_pendEnt ? "ENTRADA" : ""), ")");
         g_avisoCerrado = true;
      }
      return;
   }
   ulong ticket = TicketPosicion();

   //--- 1) salida en esta apertura
   if(g_pendSal)
   {
      if(ticket == 0)
         g_pendSal = false;                    // ya no hay posicion (cerrada a mano o por otro)
      else
      {
         int r = Cerrar(ticket);
         if(r == 1) { g_pendSal = false; ticket = 0; }
         else if(r < 0) g_pendSal = false;     // error definitivo: no se insiste
      }
      if(g_pendSal) return;                    // transitorio: la entrada espera a la salida
   }

   //--- 2) entrada en esta apertura (solo si queda plano)
   if(g_pendEnt)
   {
      if(ticket != 0) { g_pendEnt = false; return; }
      int r = Abrir();
      if(r == 1) g_pendEnt = false;
      else if(r < 0) g_pendEnt = false;
   }
}

//+------------------------------------------------------------------+
//| Dentro de una sesion de trading del simbolo (hora servidor).      |
//| Sin tabla de sesiones -> true: que decida el broker (el retcode   |
//| MARKET_CLOSED tambien deja la orden pendiente).                   |
//+------------------------------------------------------------------+
bool SesionAbierta()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   long seg = (long)dt.hour * 3600 + (long)dt.min * 60 + (long)dt.sec;
   datetime desde, hasta;
   int sesiones = 0;
   for(int i = 0; i < 8; i++)
   {
      if(!SymbolInfoSessionTrade(g_sim, (ENUM_DAY_OF_WEEK)dt.day_of_week, i, desde, hasta))
         break;
      sesiones++;
      long a = (long)desde;
      long b = (long)hasta;
      if(b <= a) b = 86400;                    // fin a las 24:00 (o 00:00-00:00 = todo el dia)
      if(seg >= a && seg < b)
         return true;
   }
   return (sesiones == 0);
}

//+------------------------------------------------------------------+
//| Error de una orden: 1 nunca; 0 = transitorio (se reintenta);      |
//| -1 = definitivo (se descarta). MARKET_CLOSED no es un error: se   |
//| escribe una vez al dia y se espera a que abra la sesion.          |
//+------------------------------------------------------------------+
bool Transitorio(uint rc)
{
   return (rc == TRADE_RETCODE_MARKET_CLOSED || rc == TRADE_RETCODE_REQUOTE || rc == TRADE_RETCODE_PRICE_CHANGED ||
           rc == TRADE_RETCODE_PRICE_OFF || rc == TRADE_RETCODE_CONNECTION || rc == TRADE_RETCODE_TIMEOUT ||
           rc == TRADE_RETCODE_TOO_MANY_REQUESTS);
}

int ErrorOrden(string que)
{
   uint rc = g_trade.ResultRetcode();
   if(rc == TRADE_RETCODE_MARKET_CLOSED)
   {
      if(!g_avisoCerrado)
      {
         Print("015: ", que, ": el broker dice mercado cerrado (", rc, "); la orden queda pendiente");
         g_avisoCerrado = true;
      }
      return 0;
   }
   bool trans = Transitorio(rc);
   string m = StringFormat("015 %s %s: %u %s%s", (trans ? "AVISO" : "ERROR"), que, rc,
                           g_trade.ResultRetcodeDescription(), (trans ? " (se reintenta)" : " (se descarta)"));
   Print(m);
   if(!trans || !g_avisoTrans) Avisar(m);
   if(trans) g_avisoTrans = true;
   return (trans ? 0 : -1);
}

//+------------------------------------------------------------------+
//| Cierre de la posicion por senal (IBS > salida). 1/0/-1.           |
//+------------------------------------------------------------------+
int Cerrar(ulong ticket)
{
   double vol = (g_pos.SelectByTicket(ticket) ? g_pos.Volume() : 0.0);
   if(g_trade.PositionClose(ticket))
   {
      Log("OUT", 1, vol, 0.0, "senal");
      g_accion = (g_accion == "" ? "SALIDA" : g_accion + "+SALIDA");
      string m = StringFormat("015 SALIDA %s %.2f lotes @ %s | vela %s IBS=%.4f",
                              g_sim, vol, DoubleToString(g_trade.ResultPrice(), g_digits),
                              TimeToString(g_velas[g_n - 1].time, TIME_DATE), g_ibsK);
      Print(m); Avisar(m);
      return 1;
   }
   return ErrorOrden("cerrando #" + (string)ticket);
}

//+------------------------------------------------------------------+
//| Compra a mercado en la apertura. Precio de referencia del tamano  |
//| = BID del fill (= open de la vela nueva en el primer tick). 1/0/-1|
//+------------------------------------------------------------------+
int Abrir()
{
   double precio = SymbolInfoDouble(g_sim, SYMBOL_BID);
   double f = 0.0;
   double lotes = CalcularLotes(g_atrK, precio, f);
   if(precio <= 0.0 || lotes <= 0.0)
   {
      string m = StringFormat("015 ERROR: no se puede dimensionar la entrada (precio %s, lotes %.2f); se descarta",
                              DoubleToString(precio, g_digits), lotes);
      Print(m); Avisar(m);
      return -1;
   }
   string comentario = StringFormat("015 IBS=%.3f f=%.3f", g_ibsK, f);
   if(g_trade.Buy(lotes, g_sim, 0.0, 0.0, 0.0, comentario))
   {
      g_fHoy = f; g_lotesHoy = lotes;
      Log("IN", 1, lotes, f, "entrada");
      g_accion = (g_accion == "" ? "ENTRADA" : g_accion + "+ENTRADA");
      string m = StringFormat("015 ENTRADA %s %.2f lotes @ %s | vela %s IBS=%.4f SMA=%.1f ATR=%.2f f=%.4f equity=%.2f",
                              g_sim, lotes, DoubleToString(precio, g_digits),
                              TimeToString(g_velas[g_n - 1].time, TIME_DATE), g_ibsK, g_smaK, g_atrK, f,
                              AccountInfoDouble(ACCOUNT_EQUITY));
      Print(m); Avisar(m);
      return 1;
   }
   return ErrorOrden("comprando " + DoubleToString(lotes, 2) + " lotes");
}

//+------------------------------------------------------------------+
//| Log de paridad (mismas columnas que Log() de TIS_Libreria; el     |
//| reconciliador lo empareja por hora con los deals del informe).    |
//+------------------------------------------------------------------+
void Log(string accion, int lado, double lotes, double f, string motivo)
{
   if(g_hLog == INVALID_HANDLE) return;
   FileWriteString(g_hLog, StringFormat("%s,%s,%d,%s,%s,%.2f,%.6f,%s,%.2f,%s\n",
                   TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), accion, lado,
                   DoubleToString(SymbolInfoDouble(g_sim, SYMBOL_BID), g_digits),
                   DoubleToString(SymbolInfoDouble(g_sim, SYMBOL_ASK), g_digits),
                   lotes, f, (g_atrK != EMPTY_VALUE ? DoubleToString(g_atrK, 6) : ""),
                   AccountInfoDouble(ACCOUNT_EQUITY), motivo));
   FileFlush(g_hLog);
}

//+------------------------------------------------------------------+
//| Push al movil (requiere MetaQuotes ID en el terminal). Nunca en   |
//| el tester.                                                        |
//+------------------------------------------------------------------+
void Avisar(string msg)
{
   if(!InpPush || g_tester) return;
   if(!SendNotification(msg))
      Print("015: no se pudo enviar el push (error ", GetLastError(), ")");
}

//+------------------------------------------------------------------+
int SegundosDe(string hhmm, int defH, int defM)
{
   int hh = defH, mm = defM;
   string p[];
   if(StringSplit(hhmm, ':', p) == 2) { hh = (int)StringToInteger(p[0]); mm = (int)StringToInteger(p[1]); }
   return hh * 3600 + mm * 60;
}

//+------------------------------------------------------------------+
//| Latido diario: una linea "015 LATIDO" a partir de InpHoraLatido   |
//| (hora servidor), una vez por dia, con equity y posicion. Si un    |
//| dia no aparece, el EA esta muerto.                                |
//+------------------------------------------------------------------+
void Latido()
{
   if(!InpLatido) return;
   datetime ahora = TimeCurrent();
   datetime hoy = (datetime)(ahora - (ahora % 86400));
   if(g_ultimoLatido == hoy) return;
   if(ahora < hoy + SegundosDe(InpHoraLatido, 23, 30)) return;
   g_ultimoLatido = hoy;

   string pos = "NO";
   ulong ticket = TicketPosicion();
   if(ticket != 0 && g_pos.SelectByTicket(ticket))
      pos = StringFormat("SI %.2f lotes desde %s (%.2f %s)", g_pos.Volume(), TimeToString(g_pos.Time(), TIME_DATE),
                         g_pos.Profit() + g_pos.Swap(), AccountInfoString(ACCOUNT_CURRENCY));
   string pend = (g_pendSal ? "SALIDA" : (g_pendEnt ? "ENTRADA" : "no"));
   Print(StringFormat("015 LATIDO %s | equity %.2f | posicion %s | pendiente %s | ultima vela evaluada %s",
                      TimeToString(ahora, TIME_DATE | TIME_MINUTES), AccountInfoDouble(ACCOUNT_EQUITY), pos, pend,
                      (g_ultimaVela > 0 ? TimeToString(g_ultimaVela, TIME_DATE) : "ninguna")));
}
//+------------------------------------------------------------------+
