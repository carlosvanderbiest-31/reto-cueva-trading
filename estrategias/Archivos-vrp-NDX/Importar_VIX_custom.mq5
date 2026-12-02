//+------------------------------------------------------------------+
//|                                        Importar_VIX_custom.mq5   |
//|                          Trade It Simple SENTINEL 2026            |
//|   Crea el simbolo personalizado VIX.N y carga MQL5\Files\VIX_D1.csv|
//+------------------------------------------------------------------+
//  Para la 030 (prima de riesgo de varianza NDX): Darwinex no cotiza el
//  VIX, asi que el EA lo lee de un simbolo personalizado. Este script:
//    1. Si el simbolo ya existe (y es personalizado) lo borra y lo recrea
//       (idempotente: se puede lanzar las veces que haga falta).
//    2. Lo crea con 2 decimales, sin trading, en el grupo Custom\Sentinel.
//    3. Lee VIX_D1.csv (date,open,high,low,close ; fecha YYYY.MM.DD) y
//       sube una vela por dia con time = fecha 00:00 (CustomRatesUpdate).
//       MT5 guarda esas velas como M1 y construye el D1 a partir de ellas:
//       al haber una sola vela por dia, el D1 conserva el OHLC exacto.
//  Fuente del CSV: Norgate ($VIX, 1990-2026), exportado desde Sentinel
//  (copia en reportes/030_prima_riesgo_vol_ndx/VIX_D1.csv).
//+------------------------------------------------------------------+
#property copyright "Trade It Simple 2026"
#property link      "https://www.tradeitsimplesolutions.com/"
#property version   "1.00"
#property description "Crea/recarga el simbolo personalizado VIX.N desde MQL5\\Files\\VIX_D1.csv"
#property script_show_inputs

input string InpSimbolo = "VIX.N";              // Nombre del simbolo personalizado
input string InpFichero = "VIX_D1.csv";         // CSV en MQL5\Files (date,open,high,low,close)
input string InpGrupo   = "Custom\\Sentinel";   // Carpeta en el Observador de mercado

//+------------------------------------------------------------------+
datetime Fecha(datetime t) { return (datetime)(t - (t % 86400)); }

//+------------------------------------------------------------------+
bool LeerCSV(MqlRates &rates[])
{
   int h = FileOpen(InpFichero, FILE_READ | FILE_CSV | FILE_ANSI | FILE_SHARE_READ, ',');
   if(h == INVALID_HANDLE)
   {
      Print("Importar_VIX: no se puede abrir MQL5\\Files\\", InpFichero, " (error ", GetLastError(), ")");
      return false;
   }
   int k = 0, cap = 0;
   datetime anterior = 0;
   while(!FileIsEnding(h))
   {
      string sFecha = FileReadString(h);
      if(FileIsEnding(h) && sFecha == "") break;
      string sO = FileReadString(h);
      string sH = FileReadString(h);
      string sL = FileReadString(h);
      string sC = FileReadString(h);
      if(sFecha == "date" || sFecha == "") continue;
      datetime t = Fecha(StringToTime(sFecha));
      if(t <= 0) continue;
      if(t <= anterior) { Print("Importar_VIX: fecha fuera de orden o duplicada: ", sFecha, " (se salta)"); continue; }
      if(k >= cap) { cap += 2048; ArrayResize(rates, cap); }
      rates[k].time        = t;
      rates[k].open        = StringToDouble(sO);
      rates[k].high        = StringToDouble(sH);
      rates[k].low         = StringToDouble(sL);
      rates[k].close       = StringToDouble(sC);
      rates[k].tick_volume = 1;
      rates[k].spread      = 0;
      rates[k].real_volume = 0;
      anterior = t;
      k++;
   }
   FileClose(h);
   ArrayResize(rates, k);
   return (k > 0);
}

//+------------------------------------------------------------------+
void OnStart()
{
   //--- 1) idempotencia: si existe, fuera
   if((bool)SymbolInfoInteger(InpSimbolo, SYMBOL_EXIST))
   {
      if(!(bool)SymbolInfoInteger(InpSimbolo, SYMBOL_CUSTOM))
      {
         Print("Importar_VIX: ", InpSimbolo, " existe y NO es personalizado. Elige otro nombre.");
         return;
      }
      SymbolSelect(InpSimbolo, false);
      if(!CustomSymbolDelete(InpSimbolo))
      {
         // Falla si hay un grafico abierto con el simbolo: entonces se vacia el historico y se recarga encima.
         Print("Importar_VIX: no se pudo borrar ", InpSimbolo, " (error ", GetLastError(),
               ", cierra sus graficos). Se recarga el historico encima.");
         int borradas = CustomRatesDelete(InpSimbolo, 0, D'2100.01.01');
         Print("Importar_VIX: velas borradas: ", borradas);
      }
      else
         Print("Importar_VIX: ", InpSimbolo, " borrado; se recrea.");
   }

   //--- 2) crear
   if(!(bool)SymbolInfoInteger(InpSimbolo, SYMBOL_EXIST))
   {
      if(!CustomSymbolCreate(InpSimbolo, InpGrupo, NULL))
      {
         Print("Importar_VIX: CustomSymbolCreate fallo (error ", GetLastError(), ")");
         return;
      }
      CustomSymbolSetString (InpSimbolo, SYMBOL_DESCRIPTION, "CBOE VIX (Norgate) - serie auxiliar Sentinel 030");
      CustomSymbolSetString (InpSimbolo, SYMBOL_CURRENCY_BASE, "USD");
      CustomSymbolSetString (InpSimbolo, SYMBOL_CURRENCY_PROFIT, "USD");
      CustomSymbolSetString (InpSimbolo, SYMBOL_CURRENCY_MARGIN, "USD");
      CustomSymbolSetInteger(InpSimbolo, SYMBOL_DIGITS, 2);
      CustomSymbolSetDouble (InpSimbolo, SYMBOL_POINT, 0.01);
      CustomSymbolSetDouble (InpSimbolo, SYMBOL_TRADE_TICK_SIZE, 0.01);
      CustomSymbolSetDouble (InpSimbolo, SYMBOL_TRADE_TICK_VALUE, 1.0);
      CustomSymbolSetDouble (InpSimbolo, SYMBOL_TRADE_CONTRACT_SIZE, 1.0);
      CustomSymbolSetDouble (InpSimbolo, SYMBOL_VOLUME_MIN, 1.0);
      CustomSymbolSetDouble (InpSimbolo, SYMBOL_VOLUME_STEP, 1.0);
      CustomSymbolSetInteger(InpSimbolo, SYMBOL_TRADE_MODE, SYMBOL_TRADE_MODE_DISABLED);
      CustomSymbolSetInteger(InpSimbolo, SYMBOL_CHART_MODE, SYMBOL_CHART_MODE_LAST);
   }

   //--- 3) cargar velas
   MqlRates rates[];
   if(!LeerCSV(rates))
   {
      Print("Importar_VIX: CSV vacio o ilegible.");
      return;
   }
   int n = ArraySize(rates);
   int subidas = CustomRatesUpdate(InpSimbolo, rates, n);
   if(subidas < 0)
   {
      Print("Importar_VIX: CustomRatesUpdate fallo (error ", GetLastError(), ")");
      return;
   }
   SymbolSelect(InpSimbolo, true);
   Print("Importar_VIX: ", InpSimbolo, " listo. ", subidas, " velas de ", n, " (",
         TimeToString(rates[0].time, TIME_DATE), " -> ", TimeToString(rates[n - 1].time, TIME_DATE),
         "). Ultimo cierre: ", DoubleToString(rates[n - 1].close, 2));

   //--- 4) comprobacion: leer por fecha una vela conocida
   MqlRates chk[];
   datetime d = rates[n - 1].time;
   int got = CopyRates(InpSimbolo, PERIOD_D1, d, d + 86399, chk);
   if(got == 1)
      Print("Importar_VIX: comprobacion OK -> D1 ", TimeToString(chk[0].time, TIME_DATE), " close ", DoubleToString(chk[0].close, 2));
   else
      Print("Importar_VIX: aviso, CopyRates D1 por fecha devolvio ", got, " (puede tardar unos segundos en sincronizar)");
}
//+------------------------------------------------------------------+
