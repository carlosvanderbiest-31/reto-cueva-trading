//+------------------------------------------------------------------+
//|  cesta_tsmom.mq5                                                  |
//|  EA de la cueva TIS · idea "cesta_tsmom" (trend-following L/C)    |
//|                                                                  |
//|  EJECUTA la regla ya validada en Python (fichas/cesta_tsmom.md). |
//|  NO la revalida: el codigo no es una prueba de la estrategia.    |
//|                                                                  |
//|  Regla (rebalanceo MENSUAL, D1):                                 |
//|   - Por cada activo de la cesta: me pongo LARGO si el retorno de |
//|     los ultimos L=100 dias es positivo, CORTO si es negativo.    |
//|   - Cada activo se escala a una vol objetivo (20% anual).        |
//|   - La cartera entera se escala a una vol objetivo (6% anual).   |
//|   - Salida = giro de tendencia (cambio de signo); no hay stop    |
//|     fijo (asi fue validada). El riesgo lo capa la vol objetivo.  |
//|                                                                  |
//|  Cesta MT5 (6): SP500, NAS100, XAUUSD, XAGUSD, BTCUSD, ETHUSD    |
//|  (SPY->SP500, QQQ->NAS100, GLD->XAUUSD, SLV->XAGUSD).            |
//+------------------------------------------------------------------+
#property copyright "Cueva TIS"
#property version   "1.00"
#property strict

#include <Trade/Trade.mqh>
CTrade trade;

#define MAXW 1024   // tope de la ventana de vol (segunda dimension fija de ret_hist)

//--- SIMBOLOS: ajusta los nombres EXACTOS a los de tu broker ---
input string Sym1 = "SP500.";       // SPY  -> indice SP500   (nombre VTMarkets, con punto)
input string Sym2 = "NAS100.";      // QQQ  -> indice NASDAQ 100 (con punto)
input string Sym3 = "XAUUSD-VIP";   // GLD  -> oro
input string Sym4 = "XAGUSD-VIP";   // SLV  -> plata
input string Sym5 = "BTCUSD";       // BTC
input string Sym6 = "ETHUSD";       // ETH

//--- PARAMETROS DE LA REGLA (los validados; no los toques sin revalidar) ---
input int    L            = 100;    // lookback de tendencia (dias)
input int    VolN         = 60;     // ventana para medir volatilidad (dias)
input double TgtVolAct    = 0.20;   // vol anual objetivo por activo
input double TgtVolPort   = 0.06;   // vol anual objetivo de la CARTERA
input double LevCap       = 3.0;    // tope de apalancamiento por activo
input double ScaleCap     = 2.0;    // tope del escalado de cartera
input int    ANN          = 252;    // dias de trading al año

//--- OPERATIVA ---
input double RiesgoCapital = 1.0;   // fraccion del capital a usar como base (1.0 = equity completo)
input long   Magic         = 770011;// identificador de las ordenes de este EA
input int    DiaRebalanceo = 1;     // dia del mes en que rebalancea (1 = primer dia de trading)
input bool   LogDetallado  = true;

string   g_sym[6];
int      g_n = 0;
datetime g_ultimo_rebal = 0;        // mes ya rebalanceado (marca de tiempo)

//+------------------------------------------------------------------+
int OnInit()
  {
   string tmp[6] = {Sym1,Sym2,Sym3,Sym4,Sym5,Sym6};
   g_n = 0;
   for(int i=0;i<6;i++)
     {
      string s = tmp[i];
      if(StringLen(s)==0) continue;
      if(!SymbolSelect(s,true))
        {
         Print("AVISO: el simbolo '",s,"' no existe en este broker; se omite de la cesta.");
         continue;
        }
      g_sym[g_n++] = s;
     }
   if(g_n < 2)
     {
      Print("ERROR: la cesta necesita al menos 2 simbolos validos. Corrige los nombres (Sym1..Sym6).");
      return(INIT_FAILED);
     }
   trade.SetExpertMagicNumber(Magic);
   PrintFormat("cesta_tsmom iniciado. %d simbolos en la cesta. Rebalanceo mensual (dia %d).",g_n,DiaRebalanceo);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason) {}

//+------------------------------------------------------------------+
//| Se dispara en cada tick; solo actua 1 vez al mes (rebalanceo).   |
//+------------------------------------------------------------------+
void OnTick()
  {
   MqlDateTime t;
   TimeToStruct(TimeCurrent(),t);
   if(t.day < DiaRebalanceo) return;              // aun no llego el dia de rebalanceo del mes

   // marca de mes: "AAAAMM". Si ya rebalanceamos este mes, no repetir.
   long mes_actual = (long)t.year*100 + t.mon;
   MqlDateTime tu; TimeToStruct(g_ultimo_rebal,tu);
   long mes_ultimo = (g_ultimo_rebal==0)?0:((long)tu.year*100 + tu.mon);
   if(mes_actual == mes_ultimo) return;

   Rebalancear();
   g_ultimo_rebal = TimeCurrent();
  }

//+------------------------------------------------------------------+
//| Calculo + ejecucion del rebalanceo mensual                       |
//+------------------------------------------------------------------+
void Rebalancear()
  {
   int need = L + VolN + 5;                        // historial D1 necesario
   double posw[6];                                 // signo*peso por activo
   double ret_hist[6][MAXW];                       // retornos diarios recientes (para vol de cartera)
   bool   ok[6];
   int    m_ret = VolN;                            // ventana comun de retornos para la vol de cartera
   if(m_ret > MAXW) m_ret = MAXW;                  // no exceder la 2a dimension fija

   for(int i=0;i<g_n;i++)
     {
      ok[i]=false; posw[i]=0.0;
      double close[];
      int copied = CopyClose(g_sym[i],PERIOD_D1,0,need,close);
      if(copied < need)
        {
         PrintFormat("AVISO %s: historial D1 insuficiente (%d de %d). Se omite este mes.",g_sym[i],copied,need);
         continue;
        }
      // CopyClose devuelve en orden cronologico: [0]=mas antiguo ... [copied-1]=mas reciente
      int last = copied-1;

      // --- momentum: signo del retorno de los ultimos L dias ---
      double mom = close[last]/close[last-L] - 1.0;
      double signo = (mom>0)?1.0:((mom<0)?-1.0:0.0);

      // --- vol anual del activo (stdev de retornos diarios, ventana VolN) ---
      double rr[];
      ArrayResize(rr,m_ret);
      for(int k=0;k<m_ret;k++)
        {
         int idx = last-k;                          // retorno del dia idx
         rr[k] = close[idx]/close[idx-1] - 1.0;
        }
      double sd = StdevArr(rr,m_ret);
      double volann = sd*MathSqrt((double)ANN);
      if(volann<=0.0){ continue; }

      double w = TgtVolAct/volann;
      if(w>LevCap) w=LevCap;
      posw[i] = signo*w;

      // guardar retornos para la vol de cartera (2a dimension fija)
      for(int k=0;k<m_ret;k++) ret_hist[i][k]=rr[k];
      ok[i]=true;
     }

   // --- vol de la CARTERA con la posicion actual (ex-ante) y escalado a TgtVolPort ---
   double portr[];
   ArrayResize(portr,m_ret);
   int nval=0; for(int i=0;i<g_n;i++) if(ok[i]) nval++;
   if(nval<2){ Print("Rebalanceo abortado: menos de 2 activos validos este mes."); return; }

   for(int k=0;k<m_ret;k++)
     {
      double s=0.0;
      for(int i=0;i<g_n;i++) if(ok[i]) s += posw[i]*ret_hist[i][k];
      portr[k] = s/(double)nval;                    // cartera = promedio de activos (como en Python)
     }
   double portsd = StdevArr(portr,m_ret);
   double portvol = portsd*MathSqrt((double)ANN);
   double scale = (portvol>0.0)? TgtVolPort/portvol : 0.0;
   if(scale>ScaleCap) scale=ScaleCap;

   double equity = AccountInfoDouble(ACCOUNT_EQUITY)*RiesgoCapital;
   if(LogDetallado)
      PrintFormat("REBALANCEO | equity base=%.2f | vol cartera=%.1f%% | scale=%.2f | activos=%d",
                  equity,portvol*100.0,scale,nval);

   // --- fijar cada activo a su exposicion objetivo ---
   for(int i=0;i<g_n;i++)
     {
      if(!ok[i]){ continue; }
      double frac = scale*posw[i]/(double)nval;      // fraccion de equity (con signo) para este activo
      AjustarPosicion(g_sym[i],frac,equity);
     }
  }

//+------------------------------------------------------------------+
//| Lleva la posicion del simbolo a la exposicion objetivo (fraccion |
//| de equity, con signo). Compra/vende la diferencia en lotes.      |
//+------------------------------------------------------------------+
void AjustarPosicion(string sym,double frac,double equity)
  {
   double price = SymbolInfoDouble(sym,SYMBOL_BID);
   if(price<=0.0){ PrintFormat("AVISO %s: sin precio, se omite.",sym); return; }
   double contract = SymbolInfoDouble(sym,SYMBOL_TRADE_CONTRACT_SIZE);
   if(contract<=0.0) contract=1.0;

   double notional_obj = frac*equity;                         // valor objetivo (con signo)
   double valor_1lote  = price*contract;                      // valor aprox de 1 lote (moneda de cotizacion)
   if(valor_1lote<=0.0){ return; }
   double lotes_obj = notional_obj/valor_1lote;               // lotes objetivo (con signo)

   // normalizar al paso de lote
   double lotmin = SymbolInfoDouble(sym,SYMBOL_VOLUME_MIN);
   double lotmax = SymbolInfoDouble(sym,SYMBOL_VOLUME_MAX);
   double lotstep= SymbolInfoDouble(sym,SYMBOL_VOLUME_STEP);
   double mag = MathAbs(lotes_obj);
   if(lotstep>0.0) mag = MathFloor(mag/lotstep)*lotstep;
   if(mag>lotmax) mag=lotmax;
   double lotes_signed = (lotes_obj>=0.0?1.0:-1.0)*mag;
   if(mag<lotmin) lotes_signed = 0.0;                         // demasiado pequeño: plano

   // posicion neta actual de ESTE EA en el simbolo
   double actual = PosicionNeta(sym);                         // en lotes, con signo
   double delta  = lotes_signed - actual;
   if(lotstep>0.0 && MathAbs(delta) < lotstep*0.5) return;    // ya estamos en el objetivo

   // Cruzar de signo o ajustar: lo mas simple y robusto es cerrar lo que haya y reabrir al objetivo.
   if(actual!=0.0) CerrarSimbolo(sym);

   if(MathAbs(lotes_signed) >= lotmin && lotes_signed!=0.0)
     {
      if(lotes_signed>0) trade.Buy(MathAbs(lotes_signed),sym);
      else               trade.Sell(MathAbs(lotes_signed),sym);
      if(LogDetallado)
         PrintFormat("  %s objetivo frac=%.4f -> %.2f lotes (%s)",sym,frac,lotes_signed,
                     (lotes_signed>0?"LARGO":"CORTO"));
     }
   else if(LogDetallado)
      PrintFormat("  %s objetivo frac=%.4f -> plano (lote < minimo)",sym,frac);
  }

//+------------------------------------------------------------------+
//| Posicion neta (lotes, con signo) de este EA en un simbolo        |
//+------------------------------------------------------------------+
double PosicionNeta(string sym)
  {
   double net=0.0;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=sym) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=Magic) continue;
      double v=PositionGetDouble(POSITION_VOLUME);
      long   tipo=PositionGetInteger(POSITION_TYPE);
      net += (tipo==POSITION_TYPE_BUY)? v : -v;
     }
   return net;
  }

//+------------------------------------------------------------------+
//| Cierra todas las posiciones de este EA en un simbolo             |
//+------------------------------------------------------------------+
void CerrarSimbolo(string sym)
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=sym) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=Magic) continue;
      trade.PositionClose(ticket);
     }
  }

//+------------------------------------------------------------------+
//| Desviacion estandar (poblacional) de un array de n valores       |
//+------------------------------------------------------------------+
double StdevArr(double &a[],int n)
  {
   if(n<=1) return 0.0;
   double mean=0.0; for(int k=0;k<n;k++) mean+=a[k]; mean/=n;
   double s=0.0;    for(int k=0;k<n;k++){ double d=a[k]-mean; s+=d*d; }
   return MathSqrt(s/n);
  }
//+------------------------------------------------------------------+
