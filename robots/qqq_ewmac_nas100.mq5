//+------------------------------------------------------------------+
//|  qqq_ewmac_nas100.mq5                                             |
//|  EA de la cueva TIS · idea "qqq_ewmac_longonly" en NAS100         |
//|                                                                  |
//|  EJECUTA la regla ya validada en Python (fichas/qqq_ewmac_       |
//|  longonly.md, 01->07). NO la revalida.                           |
//|                                                                  |
//|  Regla (D1, SOLO LARGOS):                                        |
//|   - Señal = EMA(8) por encima de EMA(32) de los cierres diarios. |
//|   - EMA8 > EMA32  -> LARGO ; EMA8 <= EMA32 -> CAJA (nunca corto). |
//|   - Entra al abrir la vela D1 siguiente al cruce alcista; sale   |
//|     al abrir la vela siguiente al cruce bajista (sin stop fijo). |
//|   - Tamaño (Fase 07): al ENTRAR, escala la posicion a un objetivo|
//|     de volatilidad del 10% anual (palanca ~0.76x de media,       |
//|     tope 3x). Se dimensiona una vez al entrar y se mantiene.     |
//|                                                                  |
//|  Validado en QQQ (ETF). NAS100 (indice Nasdaq-100) es su proxy   |
//|  directo en MT5: mismo subyacente, no el ETF exacto.             |
//+------------------------------------------------------------------+
#property copyright "Cueva TIS"
#property version   "1.00"
#property strict

#include <Trade/Trade.mqh>
CTrade trade;

input string Simbolo       = "";      // vacio = usa el simbolo del grafico (ponlo en NAS100)
input int    FastEMA       = 8;       // EMA rapida (dias)
input int    SlowEMA       = 32;      // EMA lenta (dias)
input double TargetVol     = 0.10;    // objetivo de volatilidad anual (Fase 07)
input int    VolN          = 60;      // ventana para medir la volatilidad (dias)
input double LevCap        = 3.0;     // tope de apalancamiento
input double RiesgoCapital = 1.0;     // fraccion del equity a asignar a esta estrategia
input long   Magic         = 770022;  // identificador de las ordenes de este EA
input bool   LogDetallado  = true;

string   g_sym;
datetime g_ultima_barra = 0;          // ultima vela D1 ya procesada

//+------------------------------------------------------------------+
int OnInit()
  {
   g_sym = (StringLen(Simbolo) > 0) ? Simbolo : _Symbol;
   if(!SymbolSelect(g_sym, true))
     {
      Print("ERROR: el simbolo '", g_sym, "' no existe en este broker. Corrige el input Simbolo.");
      return(INIT_FAILED);
     }
   if(FastEMA >= SlowEMA)
     {
      Print("ERROR: FastEMA debe ser menor que SlowEMA.");
      return(INIT_FAILED);
     }
   trade.SetExpertMagicNumber(Magic);
   PrintFormat("qqq_ewmac_nas100 iniciado en %s. EMA %d/%d long-only, objetivo vol %.0f%%.",
               g_sym, FastEMA, SlowEMA, TargetVol * 100);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason) {}

//+------------------------------------------------------------------+
//| Actua una vez por cada vela D1 nueva cerrada.                    |
//+------------------------------------------------------------------+
void OnTick()
  {
   datetime barra = iTime(g_sym, PERIOD_D1, 0);
   if(barra == g_ultima_barra) return;            // ya procesamos esta vela
   g_ultima_barra = barra;
   Revisar();
  }

//+------------------------------------------------------------------+
//| EMA estilo pandas ewm(adjust=False): alpha=2/(span+1), sembrada  |
//| con el primer valor y recursiva. Devuelve la EMA en la ultima    |
//| barra de 'c' (c en orden cronologico).                           |
//+------------------------------------------------------------------+
double EmaFinal(const double &c[], int n, int span)
  {
   double a = 2.0 / (span + 1.0);
   double e = c[0];
   for(int i = 1; i < n; i++) e = a * c[i] + (1.0 - a) * e;
   return e;
  }

double StdevRet(const double &c[], int n, int ventana)
  {
   // desviacion estandar de los ultimos 'ventana' retornos diarios
   int m = ventana; if(m > n - 1) m = n - 1;
   double r[]; ArrayResize(r, m);
   for(int k = 0; k < m; k++)
     {
      int idx = (n - 1) - k;
      r[k] = c[idx] / c[idx - 1] - 1.0;
     }
   double mean = 0; for(int k = 0; k < m; k++) mean += r[k]; mean /= m;
   double s = 0;    for(int k = 0; k < m; k++){ double d = r[k] - mean; s += d * d; }
   return (m > 1) ? MathSqrt(s / m) : 0.0;
  }

//+------------------------------------------------------------------+
//| Logica principal: señal EWMAC y gestion de la posicion           |
//+------------------------------------------------------------------+
void Revisar()
  {
   int need = SlowEMA + VolN + 50;
   double close[];
   // usamos velas CERRADas: empezamos en la barra 1 (la 0 es la vela en curso)
   int copied = CopyClose(g_sym, PERIOD_D1, 1, need, close);
   if(copied < SlowEMA + VolN + 2)
     {
      PrintFormat("AVISO: historial D1 insuficiente (%d). Espera a que el broker cargue mas velas.", copied);
      return;
     }
   // CopyClose: [0]=mas antiguo ... [copied-1]=mas reciente (ultima vela cerrada)
   double ema_f = EmaFinal(close, copied, FastEMA);
   double ema_s = EmaFinal(close, copied, SlowEMA);
   bool   senal_larga = (ema_f > ema_s);

   double actual = PosicionNeta(g_sym);           // lotes de este EA (>0 largo)

   if(!senal_larga)
     {
      if(actual > 0.0)
        {
         CerrarSimbolo(g_sym);
         if(LogDetallado) Print("Señal BAJISTA: cierro la posicion (a caja).");
        }
      return;
     }

   // señal larga: si ya estamos largos, mantener (no redimensionar: el backtest solo
   // cobra coste al entrar). Si estamos planos, abrir dimensionado a la vol objetivo.
   if(actual > 0.0) return;

   double volann = StdevRet(close, copied, VolN) * MathSqrt(252.0);
   if(volann <= 0.0){ Print("AVISO: vol=0, no abro."); return; }
   double scale = TargetVol / volann;
   if(scale > LevCap) scale = LevCap;

   double equity = AccountInfoDouble(ACCOUNT_EQUITY) * RiesgoCapital;
   double price  = SymbolInfoDouble(g_sym, SYMBOL_ASK);
   double contract = SymbolInfoDouble(g_sym, SYMBOL_TRADE_CONTRACT_SIZE);
   if(price <= 0.0 || contract <= 0.0){ Print("AVISO: sin precio/contrato."); return; }

   double lotes = (scale * equity) / (price * contract);
   double lotmin = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MIN);
   double lotmax = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MAX);
   double lotstep = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_STEP);
   if(lotstep > 0.0) lotes = MathFloor(lotes / lotstep) * lotstep;
   if(lotes > lotmax) lotes = lotmax;

   if(lotes < lotmin)
     {
      if(LogDetallado)
         PrintFormat("Señal ALCISTA pero el lote objetivo (%.4f) < minimo (%.2f): capital insuficiente, quedo plano.",
                     lotes, lotmin);
      return;
     }
   trade.Buy(lotes, g_sym);
   if(LogDetallado)
      PrintFormat("Señal ALCISTA: compro %.2f lotes (escala %.2fx, vol %.1f%%).", lotes, scale, volann * 100);
  }

//+------------------------------------------------------------------+
double PosicionNeta(string sym)
  {
   double net = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != sym) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      double v = PositionGetDouble(POSITION_VOLUME);
      net += (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? v : -v;
     }
   return net;
  }

void CerrarSimbolo(string sym)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != sym) continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic) continue;
      trade.PositionClose(ticket);
     }
  }
//+------------------------------------------------------------------+
