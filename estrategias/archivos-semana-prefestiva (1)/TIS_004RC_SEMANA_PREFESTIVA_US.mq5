//+------------------------------------------------------------------+
//|  TIS_071_PRE_FESTIVO_US.mq5                                      |
//|  Estrategia 071 - Pre-festivo NYSE, cierre a cierre              |
//|  Cartera NDX + SP500 + WS30 (Darwinex): UN GRAFICO POR SIMBOLO,  |
//|  el mismo EA en cada uno con InpPesoCartera = 0.3333 (.set).     |
//|                                                                  |
//|  Regla LITERAL (codigo/estrategias/071_pre_festivo_cartera_us.py |
//|  -> codigo/estrategias/libreria/pre_festivo.py; parametros       |
//|  canonicos d=1, sma=200. Fuente: Ariel (1990) "High stock        |
//|  returns before holidays"; Lakonishok & Smidt (1988). El filtro  |
//|  de SMA es variacion TIS; la literatura no lo usa):              |
//|    faltan = sesiones que faltan hasta la PRE-FESTIVA = ultima    |
//|             sesion antes de un festivo NYSE laborable a <= 4     |
//|             dias naturales (calendario.dias_hasta_festivo).      |
//|             0 = hoy es la pre-festiva.                           |
//|    ENTRADA (solo largo) al CIERRE de la sesion con faltan == d   |
//|             (d=1: la sesion anterior a la pre-festiva) si        |
//|             cierre > SMA(200); la SMA incluye el cierre de hoy.  |
//|    SALIDA al CIERRE de la sesion pre-festiva (faltan == 0).      |
//|    Nunca se re-entra el mismo dia en que se sale al cierre       |
//|    (ejecucion._simular: entrada_cierre no se ejecuta en la barra |
//|    en que salio_cierre).                                         |
//|                                                                  |
//|  Ejecucion (replica codigo/sentinel/ejecucion.py):               |
//|   - "cierre" = ultimo precio del dia. La orden va a mercado a    |
//|     HoraCierre - InpMinAntesCierre minutos, UNA sola vez al dia. |
//|     HoraCierre = fin de la sesion del broker para ese dia de la  |
//|     semana (SymbolInfoSessionTrade) o InpCierreMedioDia en media |
//|     sesion NYSE (13:00 NY = 20:00 servidor; los CFD de indice    |
//|     cierran a las 20:15).                                        |
//|   - Precio de referencia del tamano = BID al mandar la orden (el |
//|     motor usa el cierre, que es bid). El "cierre de hoy" de la   |
//|     SMA es ese mismo bid.                                        |
//|   - Si el EA arranca en mitad del dia no manda nada hasta la     |
//|     hora de cierre.                                              |
//|   - Si la orden falla (p. ej. "mercado cerrado" por cierre       |
//|     anticipado del CFD, 28-may-2021) se reintenta en los         |
//|     siguientes ticks/timer del MISMO dia (InpMaxIntentos) y      |
//|     despues se registra como PERDIDA (push + fila PERDIDO en el  |
//|     log de paridad). Nunca se lleva la orden al dia siguiente.   |
//|   - Posicion "huerfana" (su cierre pre-festivo se perdio): se    |
//|     cierra a la hora de cierre de la sesion siguiente, no antes  |
//|     (InpCerrarHuerfana). Si ese dia era de entrada, no se entra  |
//|     (regla: no re-entrar el dia que se sale al cierre).          |
//|   - Un timer (InpTimerSeg) cubre la hora de cierre aunque no     |
//|     lleguen ticks en el ultimo minuto (pasa en ~1 de cada 5 dias |
//|     en el tester con OHLC M1) y manda el latido diario.          |
//|                                                                  |
//|  Calendario NYSE POR REGLAS (= codigo/sentinel/calendario.py,    |
//|  valido para cualquier ano, aqui 2000-2099): Ano Nuevo, 4 de     |
//|  julio, Navidad y Juneteenth (desde 2022) observados sabado ->   |
//|  viernes y domingo -> lunes (como el motor: el 31-dic-2010 y el  |
//|  31-dic-2021 cuentan como festivo); MLK 3er lunes de enero;      |
//|  Presidents 3er lunes de febrero; Viernes Santo = Pascua - 2;    |
//|  Memorial ultimo lunes de mayo; Labor 1er lunes de septiembre;   |
//|  Thanksgiving 4o jueves de noviembre. Sesion = dia laborable no  |
//|  festivo (= vela D1 real del simbolo: comprobado contra          |
//|  dias_hasta_festivo en NDX/SP500/WS30 2017-2026, 0 diferencias). |
//|  Los CFD de indice tienen vela en algunos festivos (MLK,         |
//|  Memorial, Juneteenth, Labor, Thanksgiving, 4-jul: sesion corta  |
//|  del CME): ese dia el EA no hace nada, como el motor.            |
//|  Medias sesiones (cierre 13:00 NY): lista MEDIAS 2008-2027 de    |
//|  TIS_Libreria y, fuera de esos anos, la regla NYSE (viernes tras |
//|  Thanksgiving; 24-dic y 3-jul si son laborables y no festivos).  |
//|  InpAutoTest comprueba que las reglas reproducen las listas      |
//|  FESTIVOS y MEDIAS 2008-2027 (0 diferencias el 2026-10-24).      |
//|                                                                  |
//|  Tamano riesgo1pct_2atr (ejecucion.SIZING), identico al motor:   |
//|    f = min(InpTope, riesgo / (k * ATR14_Wilder(ayer) / bid))     |
//|        * InpPesoCartera                                          |
//|    lotes = f * equity / (bid * contrato), al step mas cercano.   |
//|    El ATR SOLO dimensiona: no se pone ningun stop.               |
//|                                                                  |
//|  Moldes: experts/015_IBS_NDX/TIS_015_IBS_NDX.mq5 (cuadro 225/225)|
//|  y experts/paridad_cartera/TIS_Libreria.mq5 (REGLA_PRE_FESTIVO). |
//|  Especificacion: reportes/entrega_reto_2026-10/ESPEC_EA.md.      |
//+------------------------------------------------------------------+
#property copyright "Trade It Simple - Sentinel"
#property link      "https://tradeitsimplesolutions.com"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

input group "====== 071 REGLA (canonica del modulo pre_festivo - NO OPTIMIZAR) ======"
input int      InpD              = 1;        // d: sesiones antes de la pre-festiva en que se entra (al cierre)
input int      InpSMA            = 200;      // Filtro de tendencia: cierre > SMA(n) (la SMA incluye el cierre de hoy)

input group "====== TAMANO riesgo1pct_2atr ======"
input double   InpRiesgoPct      = 1.0;      // Riesgo por operacion (% del equity)
input double   InpKATR           = 2.0;      // Multiplo de ATR (stop implicito: solo dimensiona)
input int      InpATRPeriodo     = 14;       // Periodo del ATR Wilder
input double   InpTope           = 1.0;      // Tope del nocional (fraccion del equity)
input double   InpPesoCartera    = 1.0;      // Peso en la cartera (multiplica f). Produccion: 0.3333 en cada simbolo

input group "====== EJECUCION ======"
input string   InpSimbolo        = "";       // Simbolo que opera (vacio = el del grafico)
input int      InpMagic          = 100071;   // Magic Number (071)
input int      InpDesviacionPts  = 30;       // Desviacion maxima (puntos)
input int      InpMinAntesCierre = 3;        // Minutos antes del cierre de sesion en que se manda la orden (3: con 1 ya no hay ticks en ~10 % de los dias)
input string   InpCierreMedioDia = "20:15";  // Hora servidor del cierre en media sesion NYSE (indices 20:15, ETF 20:00)
input int      InpMaxIntentos    = 3;        // Intentos (ticks) si la orden falla; despues se registra como perdida
input bool     InpCerrarHuerfana = true;     // Cerrar a la hora de cierre siguiente una posicion cuyo cierre se perdio
input int      InpTimerSeg       = 60;       // Timer (s): hora de cierre sin ticks, reintentos y latido

input group "====== AVISOS Y PARIDAD ======"
input bool     InpPush           = false;    // Push (SendNotification) en entradas, salidas y errores
input bool     InpLatido         = true;     // Una linea "071 LATIDO fecha equity posicion" al dia
input string   InpHoraLatido     = "23:30";  // Hora servidor del latido diario (HH:MM)
input string   InpEtiqueta       = "";       // No vacia: escribe paridad_<etiqueta>_trades.csv en Common\Files
input bool     InpDiagnostico    = false;    // CSV por dia 071_diagnostico_<simbolo>.csv en Common\Files
input bool     InpAutoTest       = false;    // En OnInit: calendario por reglas contra las listas 2008-2027 (FESTIVOS, MEDIAS)

//--- rango de anos del calendario por reglas
#define ANIO_INI 2000
#define ANIO_FIN 2099

//--- estados de la orden pendiente del cierre
#define PEND_NADA    0
#define PEND_SALIDA  1
#define PEND_ENTRADA 2

//--- Listas de referencia (experts/paridad_cartera/TIS_Libreria.mq5): festivos NYSE de calendario.festivos_nyse
//--- 2008-2027 y medias sesiones 2008-2027. Los festivos solo se usan en InpAutoTest (el EA los genera por reglas);
//--- las medias sesiones se usan tal cual en 2008-2027 y por regla fuera de esos anos.
string FESTIVOS_2008_2027 = "2008.01.01,2008.01.21,2008.02.18,2008.03.21,2008.05.26,2008.07.04,2008.09.01,2008.11.27,2008.12.25,2009.01.01,2009.01.19,2009.02.16,2009.04.10,2009.05.25,2009.07.03,2009.09.07,2009.11.26,2009.12.25,2010.01.01,2010.01.18,2010.02.15,2010.04.02,2010.05.31,2010.07.05,2010.09.06,2010.11.25,2010.12.24,2010.12.31,2011.01.17,2011.02.21,2011.04.22,2011.05.30,2011.07.04,2011.09.05,2011.11.24,2011.12.26,2012.01.02,2012.01.16,2012.02.20,2012.04.06,2012.05.28,2012.07.04,2012.09.03,2012.11.22,2012.12.25,2013.01.01,2013.01.21,2013.02.18,2013.03.29,2013.05.27,2013.07.04,2013.09.02,2013.11.28,2013.12.25,2014.01.01,2014.01.20,2014.02.17,2014.04.18,2014.05.26,2014.07.04,2014.09.01,2014.11.27,2014.12.25,2015.01.01,2015.01.19,2015.02.16,2015.04.03,2015.05.25,2015.07.03,2015.09.07,2015.11.26,2015.12.25,2016.01.01,2016.01.18,2016.02.15,2016.03.25,2016.05.30,2016.07.04,2016.09.05,2016.11.24,2016.12.26,2017.01.02,2017.01.16,2017.02.20,2017.04.14,2017.05.29,2017.07.04,2017.09.04,2017.11.23,2017.12.25,2018.01.01,2018.01.15,2018.02.19,2018.03.30,2018.05.28,2018.07.04,2018.09.03,2018.11.22,2018.12.25,2019.01.01,2019.01.21,2019.02.18,2019.04.19,2019.05.27,2019.07.04,2019.09.02,2019.11.28,2019.12.25,2020.01.01,2020.01.20,2020.02.17,2020.04.10,2020.05.25,2020.07.03,2020.09.07,2020.11.26,2020.12.25,2021.01.01,2021.01.18,2021.02.15,2021.04.02,2021.05.31,2021.07.05,2021.09.06,2021.11.25,2021.12.24,2021.12.31,2022.01.17,2022.02.21,2022.04.15,2022.05.30,2022.06.20,2022.07.04,2022.09.05,2022.11.24,2022.12.26,2023.01.02,2023.01.16,2023.02.20,2023.04.07,2023.05.29,2023.06.19,2023.07.04,2023.09.04,2023.11.23,2023.12.25,2024.01.01,2024.01.15,2024.02.19,2024.03.29,2024.05.27,2024.06.19,2024.07.04,2024.09.02,2024.11.28,2024.12.25,2025.01.01,2025.01.20,2025.02.17,2025.04.18,2025.05.26,2025.06.19,2025.07.04,2025.09.01,2025.11.27,2025.12.25,2026.01.01,2026.01.19,2026.02.16,2026.04.03,2026.05.25,2026.06.19,2026.07.03,2026.09.07,2026.11.26,2026.12.25,2027.01.01,2027.01.18,2027.02.15,2027.03.26,2027.05.31,2027.06.18,2027.07.05,2027.09.06,2027.11.25,2027.12.24";
string MEDIAS_2008_2027 = "2008.07.03,2008.11.28,2008.12.24,2009.11.27,2009.12.24,2010.11.26,2011.11.25,2012.07.03,2012.11.23,2012.12.24,2013.07.03,2013.11.29,2013.12.24,2014.07.03,2014.11.28,2014.12.24,2015.11.27,2015.12.24,2016.11.25,2017.07.03,2017.11.24,2018.07.03,2018.11.23,2018.12.24,2019.07.03,2019.11.29,2019.12.24,2020.11.27,2020.12.24,2021.11.26,2022.11.25,2023.07.03,2023.11.24,2024.07.03,2024.11.29,2024.12.24,2025.07.03,2025.11.28,2025.12.24,2026.11.27,2026.12.24,2027.11.26";

//--- objetos de trading
CTrade         g_trade;
CPositionInfo  g_pos;
string         g_sym = "";
int            g_digits = 2;          // digitos del simbolo operado (no los del grafico)
bool           g_tester = false;

//--- velas D1 CERRADAS del simbolo, cronologicas ([0] = la mas vieja, [g_n-1] = ayer)
MqlRates       g_v[];
int            g_n = 0;

//--- calendario
datetime       g_fest[];              // festivos NYSE por reglas, ordenados (ANIO_INI..ANIO_FIN)
int            g_nFest = 0;
datetime       g_mediasLista[];       // MEDIAS 2008-2027
int            g_nMedias = 0;

//--- estado del dia
datetime       g_ultimaVela = 0;      // time de la vela D1 en curso (detecta el dia nuevo)
bool           g_diaListo = false;    // NuevoDia() completado para la vela en curso
datetime       g_hoy = 0;             // 00:00 servidor del dia en curso
datetime       g_horaOrden = 0;       // HoraCierre(hoy) - InpMinAntesCierre minutos
bool           g_esSesion = false;    // hoy es sesion NYSE (laborable no festivo)
bool           g_preHoy = false;      // faltan == 0 (hoy es la pre-festiva)
bool           g_preManana = false;   // faltan == InpD (entrada al cierre de hoy si cierre > SMA)
double         g_atrK = EMPTY_VALUE;  // ATR Wilder de la ultima vela cerrada (dimensiona)
bool           g_cierreHecho = false; // la evaluacion al cierre de hoy ya se hizo
int            g_pend = PEND_NADA;    // orden del cierre pendiente de reintento
string         g_pendMotivo = "";
int            g_intentos = 0;
double         g_ultF = 0.0, g_ultLotes = 0.0;

//--- diario y ficheros
datetime       g_ultimoLatido = 0;
int            g_hLog = INVALID_HANDLE;
int            g_hDiag = INVALID_HANDLE;

//+------------------------------------------------------------------+
//| Utilidades                                                       |
//+------------------------------------------------------------------+
bool OK(double x) { return x != EMPTY_VALUE; }

datetime Dia(datetime t) { return (datetime)(t - (t % 86400)); }

// "HH:MM" -> segundos desde las 00:00 (con valor por defecto)
int SegundosDe(string hhmm, int defH, int defM)
{
   int hh = defH, mm = defM;
   string p[];
   if(StringSplit(hhmm, ':', p) == 2) { hh = (int)StringToInteger(p[0]); mm = (int)StringToInteger(p[1]); }
   return hh * 3600 + mm * 60;
}

int ParsearFechas(string s, datetime &out[])
{
   string partes[];
   int k = StringSplit(s, ',', partes);
   ArrayResize(out, k);
   for(int i = 0; i < k; i++)
      out[i] = StringToTime(partes[i]);
   return k;
}

bool EnLista(datetime dia, const datetime &lista[])
{
   for(int i = 0; i < ArraySize(lista); i++)
      if(lista[i] == dia) return true;
   return false;
}

string SinComas(string s)
{
   StringReplace(s, ",", ";");
   return s;
}

//+------------------------------------------------------------------+
//| Calendario NYSE por reglas (codigo/sentinel/calendario.py)       |
//+------------------------------------------------------------------+
datetime Fecha(int y, int m, int d)
{
   MqlDateTime st;
   ZeroMemory(st);
   st.year = y; st.mon = m; st.day = d;
   return StructToTime(st);
}

int DiaSemana(datetime d)   // 0 = lunes ... 6 = domingo (como weekday() de Python)
{
   MqlDateTime st;
   TimeToStruct(d, st);
   return (st.day_of_week + 6) % 7;
}

int Mod7(int x) { return ((x % 7) + 7) % 7; }   // modulo no negativo (como el % de Python)

datetime NEsimo(int y, int mes, int dow, int n)   // n-esimo dia 'dow' (0 = lunes) del mes
{
   datetime d = Fecha(y, mes, 1);
   d += (datetime)(Mod7(dow - DiaSemana(d)) * 86400);
   return d + (datetime)((n - 1) * 7 * 86400);
}

datetime Ultimo(int y, int mes, int dow)   // ultimo dia 'dow' del mes
{
   datetime d = (mes < 12 ? Fecha(y, mes + 1, 1) - 86400 : Fecha(y, 12, 31));
   return d - (datetime)(Mod7(DiaSemana(d) - dow) * 86400);
}

datetime Observado(datetime d)   // sabado -> viernes, domingo -> lunes
{
   int w = DiaSemana(d);
   if(w == 5) return d - 86400;
   if(w == 6) return d + 86400;
   return d;
}

datetime Pascua(int y)   // calendario._pascua (todos los operandos son no negativos: la division entera coincide)
{
   int a = y % 19, b = y / 100, c = y % 100;
   int d = b / 4, e = b % 4;
   int f = (b + 8) / 25, g = (b - f + 1) / 3;
   int h = (19 * a + b - d - g + 15) % 30;
   int i = c / 4, k = c % 4;
   int l = (32 + 2 * e + 2 * i - h - k) % 7;
   int m = (a + 11 * h + 22 * l) / 451;
   int mes = (h + l - 7 * m + 114) / 31;
   int dia = ((h + l - 7 * m + 114) % 31) + 1;
   return Fecha(y, mes, dia);
}

datetime Thanksgiving(int y) { return NEsimo(y, 11, 3, 4); }

int FestivosAnio(int y, datetime &out[], int pos)   // anade los festivos NYSE del ano y (festivos_nyse) desde out[pos]
{
   out[pos++] = Observado(Fecha(y, 1, 1));       // Ano Nuevo (si cae en sabado, el viernes 31-dic del ano anterior)
   out[pos++] = NEsimo(y, 1, 0, 3);              // MLK: 3er lunes de enero
   out[pos++] = NEsimo(y, 2, 0, 3);              // Presidents: 3er lunes de febrero
   out[pos++] = Pascua(y) - 2 * 86400;           // Viernes Santo
   out[pos++] = Ultimo(y, 5, 0);                 // Memorial: ultimo lunes de mayo
   out[pos++] = Observado(Fecha(y, 7, 4));       // Independencia
   out[pos++] = NEsimo(y, 9, 0, 1);              // Labor: 1er lunes de septiembre
   out[pos++] = Thanksgiving(y);                 // 4o jueves de noviembre
   out[pos++] = Observado(Fecha(y, 12, 25));     // Navidad
   if(y >= 2022) out[pos++] = Observado(Fecha(y, 6, 19));   // Juneteenth, desde 2022
   return pos;
}

void FestivosReglas(int y0, int y1, datetime &out[])   // = sorted(set(festivos_nyse(y0, y1)))
{
   ArrayResize(out, (y1 - y0 + 1) * 10);
   int pos = 0;
   for(int y = y0; y <= y1; y++) pos = FestivosAnio(y, out, pos);
   ArrayResize(out, pos);
   ArraySort(out);
   int w = 0;
   for(int i = 0; i < pos; i++)
      if(i == 0 || out[i] != out[i - 1]) out[w++] = out[i];
   ArrayResize(out, w);
}

bool EsFestivo(datetime dia)   // g_fest esta ordenado
{
   for(int i = 0; i < g_nFest; i++)
   {
      if(g_fest[i] == dia) return true;
      if(g_fest[i] > dia) return false;
   }
   return false;
}

bool EsSesion(datetime dia)   // dia laborable que no es festivo NYSE (= vela D1 del simbolo en el motor)
{
   return DiaSemana(dia) < 5 && !EsFestivo(dia);
}

datetime SiguienteSesion(datetime dia)
{
   datetime d = dia + 86400;
   for(int i = 0; i < 10 && !EsSesion(d); i++) d += 86400;
   return d;
}

// Ultima sesion antes de un festivo NYSE laborable a <= 4 dias naturales (dias_hasta_festivo: "antes[-1]" con
// (f - antes[-1]).days <= 4). No hay ninguna sesion entre 'dia' y el festivo <=> la siguiente sesion cae despues de el.
bool EsPreFestivo(datetime dia)
{
   for(int i = 0; i < g_nFest; i++)
   {
      datetime f = g_fest[i];
      if(f <= dia) continue;
      if(f - dia > 4 * 86400) break;
      if(DiaSemana(f) >= 5) continue;
      if(SiguienteSesion(dia) > f) return true;
   }
   return false;
}

// faltan == d: la d-esima sesion siguiente es pre-festiva y ni hoy ni las d-1 anteriores lo son (bfill de dias_hasta_festivo)
bool FaltanIgualD(datetime hoy, int d)
{
   if(d <= 0) return EsPreFestivo(hoy);
   if(EsPreFestivo(hoy)) return false;
   datetime s = hoy;
   for(int j = 1; j <= d; j++)
   {
      s = SiguienteSesion(s);
      bool p = EsPreFestivo(s);
      if(j == d) return p;
      if(p) return false;
   }
   return false;
}

bool MediaPorRegla(datetime dia)   // regla NYSE: viernes tras Thanksgiving; 24-dic y 3-jul si son laborables y no festivos
{
   MqlDateTime st;
   TimeToStruct(dia, st);
   if(dia == Thanksgiving(st.year) + 86400) return true;
   bool fecha = (st.mon == 12 && st.day == 24) || (st.mon == 7 && st.day == 3);
   return fecha && DiaSemana(dia) < 5 && !EsFestivo(dia);
}

void MediasReglas(int y0, int y1, datetime &out[])
{
   ArrayResize(out, (y1 - y0 + 1) * 3);
   int pos = 0;
   for(int y = y0; y <= y1; y++)
   {
      out[pos++] = Thanksgiving(y) + 86400;
      datetime x = Fecha(y, 12, 24);
      if(MediaPorRegla(x)) out[pos++] = x;
      x = Fecha(y, 7, 3);
      if(MediaPorRegla(x)) out[pos++] = x;
   }
   ArrayResize(out, pos);
   ArraySort(out);
}

bool EsMediaSesion(datetime dia)   // lista MEDIAS en 2008-2027; regla fuera de esos anos
{
   MqlDateTime st;
   TimeToStruct(dia, st);
   if(st.year >= 2008 && st.year <= 2027) return EnLista(dia, g_mediasLista);
   return MediaPorRegla(dia);
}

// Fin de la sesion del broker para ese dia (SymbolInfoSessionTrade) o InpCierreMedioDia si es media sesion NYSE
datetime HoraCierre(datetime dia)
{
   if(EsMediaSesion(dia))
      return dia + (datetime)SegundosDe(InpCierreMedioDia, 20, 15);
   MqlDateTime t;
   TimeToStruct(dia, t);
   datetime a, b;
   long fin = 0;
   for(int k = 0; SymbolInfoSessionTrade(g_sym, (ENUM_DAY_OF_WEEK)t.day_of_week, k, a, b); k++)
   {
      long bb = (long)b % 86400;
      if(bb == 0 && (long)b > 0) bb = 86400;
      if(bb > fin) fin = bb;
   }
   if(fin == 0) fin = 86400;
   return dia + (datetime)fin;
}

//+------------------------------------------------------------------+
//| Prueba del calendario: las reglas reproducen las listas 2008-2027 |
//+------------------------------------------------------------------+
int CompararListas(string nombre, const datetime &reglas[], const datetime &lista[])
{
   int difs = 0;
   for(int i = 0; i < ArraySize(reglas); i++)
      if(!EnLista(reglas[i], lista)) { difs++; Print("AUTOTEST ", nombre, ": por reglas y no en la lista: ", TimeToString(reglas[i], TIME_DATE)); }
   for(int i = 0; i < ArraySize(lista); i++)
      if(!EnLista(lista[i], reglas)) { difs++; Print("AUTOTEST ", nombre, ": en la lista y no por reglas: ", TimeToString(lista[i], TIME_DATE)); }
   Print("AUTOTEST ", nombre, ": ", ArraySize(reglas), " por reglas, ", ArraySize(lista), " en la lista, ", difs, " diferencias");
   return difs;
}

bool AutoTest()
{
   datetime fr[], fl[], mr[];
   FestivosReglas(2008, 2027, fr);
   ParsearFechas(FESTIVOS_2008_2027, fl);
   int difs = CompararListas("FESTIVOS 2008-2027", fr, fl);
   MediasReglas(2008, 2027, mr);
   difs += CompararListas("MEDIAS 2008-2027", mr, g_mediasLista);
   // muestras de la definicion de pre-festiva (dias_hasta_festivo)
   string casos[] = {"2025.11.26", "2025.11.25", "2021.12.30", "2021.12.29", "2024.07.03", "2024.07.02", "2026.07.02", "2026.07.01", "2010.12.23", "2024.03.28", "2025.11.27", "2025.01.17"};
   bool esperadoPre[] = {true, false, true, false, true, false, true, false, true, true, false, true};
   bool esperadoD1[]  = {false, true, false, true, false, true, false, true, false, false, false, false};
   for(int i = 0; i < ArraySize(casos); i++)
   {
      datetime d = StringToTime(casos[i]);
      bool pre = EsPreFestivo(d), d1 = FaltanIgualD(d, 1);
      if(pre != esperadoPre[i] || d1 != esperadoD1[i]) difs++;
      Print("AUTOTEST ", casos[i], ": pre_festiva=", pre, " (esperado ", esperadoPre[i], ") faltan==1: ", d1, " (esperado ", esperadoD1[i], ")",
            " media_sesion=", EsMediaSesion(d), " sesion=", EsSesion(d));
   }
   Print("AUTOTEST calendario 071: ", (difs == 0 ? "OK" : "FALLA"), " (", difs, " diferencias)");
   return difs == 0;
}

//+------------------------------------------------------------------+
//| OnInit / OnDeinit                                                |
//+------------------------------------------------------------------+
int OnInit()
{
   g_tester = (bool)MQLInfoInteger(MQL_TESTER);
   g_sym = (InpSimbolo == "" ? _Symbol : InpSimbolo);
   if(g_sym != _Symbol && !SymbolSelect(g_sym, true))
   {
      Print("071: el simbolo ", g_sym, " no existe en el Observatorio de mercado");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpD < 1 || InpSMA < 2 || InpATRPeriodo < 2 || InpMinAntesCierre < 1 || InpMaxIntentos < 1 || InpTimerSeg < 1)
   {
      Print("071: parametros incoherentes (d>=1, sma>=2, atr>=2, min_antes_cierre>=1, intentos>=1, timer>=1)");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpPesoCartera <= 0.0 || InpPesoCartera > 1.0 || InpTope <= 0.0 || InpRiesgoPct <= 0.0 || InpKATR <= 0.0)
   {
      Print("071: tamano incoherente (0 < peso <= 1, tope > 0, riesgo > 0, k > 0)");
      return(INIT_PARAMETERS_INCORRECT);
   }

   g_digits = (int)SymbolInfoInteger(g_sym, SYMBOL_DIGITS);
   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints(InpDesviacionPts);
   g_trade.SetTypeFillingBySymbol(g_sym);
   g_trade.SetAsyncMode(false);
   ArraySetAsSeries(g_v, false);

   FestivosReglas(ANIO_INI, ANIO_FIN, g_fest);
   g_nFest = ArraySize(g_fest);
   g_nMedias = ParsearFechas(MEDIAS_2008_2027, g_mediasLista);
   if(InpAutoTest && !AutoTest())
   {
      Print("071: el calendario por reglas NO reproduce las listas de referencia");
      return(INIT_FAILED);
   }

   if(InpEtiqueta != "")
   {
      g_hLog = FileOpen("paridad_" + InpEtiqueta + "_trades.csv", FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(g_hLog != INVALID_HANDLE)
         FileWriteString(g_hLog, "hora,accion,lado,bid,ask,lotes,f,atr,equity,motivo\n");
      else
         Print("071: no se pudo abrir el log de paridad (error ", GetLastError(), ")");
   }
   if(InpDiagnostico)
   {
      g_hDiag = FileOpen("071_diagnostico_" + g_sym + ".csv", FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(g_hDiag != INVALID_HANDLE)
         FileWriteString(g_hDiag, "fecha,hora,bid,ask,sma,atr,pre_hoy,pre_manana,en_pos,accion,f,lotes,resultado\n");
   }

   g_ultimaVela = 0; g_diaListo = false; g_pend = PEND_NADA; g_ultimoLatido = 0;
   EventSetTimer(InpTimerSeg);

   string ses = "";
   for(int d = 1; d <= 5; d++)
   {
      datetime a, b;
      for(int k = 0; SymbolInfoSessionTrade(g_sym, (ENUM_DAY_OF_WEEK)d, k, a, b); k++)
         ses += StringFormat(" %d:[%s-%s]", d, TimeToString(a, TIME_MINUTES), TimeToString(b, TIME_MINUTES));
   }
   Print("=== TIS 071 PRE-FESTIVO US v1.00 === ", g_sym, " | d=", InpD, " SMA", InpSMA,
         " | riesgo ", InpRiesgoPct, "% x ", InpKATR, "ATR(", InpATRPeriodo, ") tope ", InpTope, " peso ", InpPesoCartera,
         " | orden a cierre-", InpMinAntesCierre, "min (media sesion ", InpCierreMedioDia, ") | magic ", InpMagic,
         " | festivos ", g_nFest, " (", ANIO_INI, "-", ANIO_FIN, ") | sesiones", ses);
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(g_hLog != INVALID_HANDLE)  { FileClose(g_hLog);  g_hLog = INVALID_HANDLE; }
   if(g_hDiag != INVALID_HANDLE) { FileClose(g_hDiag); g_hDiag = INVALID_HANDLE; }
   Print("071: EA detenido (motivo ", reason, ")");
}

//+------------------------------------------------------------------+
//| Velas e indicadores (replican codigo/sentinel/indicadores.py)    |
//+------------------------------------------------------------------+
bool CargarVelas()   // TODAS las velas D1 cerradas, cronologicas (el ATR Wilder necesita la recursion completa)
{
   int total = Bars(g_sym, PERIOD_D1);
   if(total < 3) return false;
   int n = CopyRates(g_sym, PERIOD_D1, 1, total - 1, g_v);
   if(n < 3)
   {
      Print("071: CopyRates devolvio ", n, " (error ", GetLastError(), ")");
      return false;
   }
   g_n = n;
   return true;
}

double TR(int i)
{
   if(i == 0) return g_v[0].high - g_v[0].low;
   double pc = g_v[i - 1].close;
   return MathMax(g_v[i].high - g_v[i].low, MathMax(MathAbs(g_v[i].high - pc), MathAbs(g_v[i].low - pc)));
}

// ATR Wilder: ewm(alpha=1/n, adjust=False, min_periods=n) del TR desde la primera vela; valor en 'hasta'
double ATRWilder(int n, int hasta)
{
   if(hasta < n - 1) return EMPTY_VALUE;
   double a = 1.0 / n, x = TR(0);
   for(int i = 1; i <= hasta; i++) x = (1.0 - a) * x + a * TR(i);
   return x;
}

// SMA(n) de cierres con el cierre de HOY = bid (rolling(n, min_periods=n) incluye la barra actual)
double SMAConBid(double bid)
{
   if(g_n < InpSMA - 1) return EMPTY_VALUE;
   double s = bid;
   for(int i = g_n - InpSMA + 1; i < g_n; i++) s += g_v[i].close;
   return s / InpSMA;
}

//+------------------------------------------------------------------+
//| Posicion, log de paridad, ordenes                                |
//+------------------------------------------------------------------+
ulong Ticket()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol() == g_sym && g_pos.Magic() == InpMagic)
         return g_pos.Ticket();
   return 0;
}

datetime HoraApertura(ulong ticket)
{
   if(ticket != 0 && g_pos.SelectByTicket(ticket)) return g_pos.Time();
   return 0;
}

bool SalioHoy()   // hay un deal de salida de este EA hoy (guarda la regla "no re-entrar" aunque el EA se reinicie)
{
   if(!HistorySelect(g_hoy, TimeCurrent() + 86400)) return false;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if(HistoryDealGetString(d, DEAL_SYMBOL) != g_sym) continue;
      if(HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic) continue;
      long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
      if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_INOUT || entry == DEAL_ENTRY_OUT_BY) return true;
   }
   return false;
}

// Hubo una sesion pre-festiva entre el dia de la entrada (excluido) y hoy (excluido): la posicion debio cerrarse ya
bool DebioCerrarAntes(datetime apertura)
{
   if(apertura == 0) return false;
   datetime s = SiguienteSesion(Dia(apertura));
   for(int i = 0; i < 400 && s < g_hoy; i++)
   {
      if(EsPreFestivo(s)) return true;
      s = SiguienteSesion(s);
   }
   return false;
}

void Log(string accion, int lado, double lotes, double f, string motivo)   // = Log() de TIS_Libreria (el reconciliador lo lee)
{
   if(g_hLog == INVALID_HANDLE) return;
   FileWriteString(g_hLog, StringFormat("%s,%s,%d,%s,%s,%.2f,%.6f,%s,%.2f,%s\n",
                   TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), accion, lado,
                   DoubleToString(SymbolInfoDouble(g_sym, SYMBOL_BID), g_digits),
                   DoubleToString(SymbolInfoDouble(g_sym, SYMBOL_ASK), g_digits),
                   lotes, f, (OK(g_atrK) ? DoubleToString(g_atrK, 6) : ""), AccountInfoDouble(ACCOUNT_EQUITY), SinComas(motivo)));
   FileFlush(g_hLog);
}

void Avisar(string msg)
{
   if(!InpPush || g_tester) return;
   if(!SendNotification(msg))
      Print("071: no se pudo enviar el push (error ", GetLastError(), ")");
}

// Sizing riesgo1pct_2atr (ejecucion.py): f = min(tope, riesgo / (k * atr_sz[i-1] / px_in)) * peso; lotes al step mas cercano
double CalcularLotes(double precioRef, double &fOut)
{
   double equity   = AccountInfoDouble(ACCOUNT_EQUITY);
   double contrato = SymbolInfoDouble(g_sym, SYMBOL_TRADE_CONTRACT_SIZE);
   double step     = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_STEP);
   double lotMin   = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MIN);
   double lotMax   = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MAX);
   double f = InpTope;
   if(OK(g_atrK) && g_atrK > 0.0 && precioRef > 0.0)
      f = MathMin(InpTope, (InpRiesgoPct / 100.0) / (InpKATR * g_atrK / precioRef));
   f *= MathMin(MathMax(InpPesoCartera, 0.0), 1.0);
   fOut = f;
   double lotes = f * equity / (precioRef * contrato);
   if(step > 0) lotes = MathRound(lotes / step) * step;
   lotes = MathMax(lotes, lotMin);
   lotes = MathMin(lotes, lotMax);
   return NormalizeDouble(lotes, 2);
}

bool Abrir(double precioRef, string motivo)   // solo largos
{
   double f = 0.0;
   double lotes = CalcularLotes(precioRef, f);
   g_ultF = f; g_ultLotes = lotes;
   string comentario = StringFormat("071 pre f=%.3f", f);
   bool ok = g_trade.Buy(lotes, g_sym, 0.0, 0.0, 0.0, comentario);
   if(ok)
   {
      Log("IN", 1, lotes, f, motivo);
      string msg = StringFormat("071 %s ENTRADA %s %.2f lotes @ %s f=%.4f ATR=%s equity=%.2f",
                                g_sym, TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES), lotes,
                                DoubleToString(precioRef, g_digits), f, (OK(g_atrK) ? DoubleToString(g_atrK, 2) : "-"),
                                AccountInfoDouble(ACCOUNT_EQUITY));
      Print(msg); Avisar(msg);
   }
   else
      Print("071 ", g_sym, ": error comprando ", lotes, " lotes: ", g_trade.ResultRetcode(), " ", g_trade.ResultRetcodeDescription());
   return ok;
}

bool Cerrar(ulong ticket, string motivo)
{
   if(g_trade.PositionClose(ticket))
   {
      Log("OUT", 1, 0, 0, motivo);
      string msg = StringFormat("071 %s SALIDA %s [%s] bid=%s equity=%.2f", g_sym,
                                TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES), motivo,
                                DoubleToString(SymbolInfoDouble(g_sym, SYMBOL_BID), g_digits), AccountInfoDouble(ACCOUNT_EQUITY));
      Print(msg); Avisar(msg);
      return true;
   }
   Print("071 ", g_sym, ": error cerrando #", IntegerToString((long)ticket), " [", motivo, "]: ",
         g_trade.ResultRetcode(), " ", g_trade.ResultRetcodeDescription());
   return false;
}

//+------------------------------------------------------------------+
//| Dia nuevo: velas, ATR de ayer, calendario y hora de la orden     |
//+------------------------------------------------------------------+
void NuevoDia(datetime tVela)
{
   if(g_pend != PEND_NADA) Perdido("vela nueva con la orden pendiente");
   g_diaListo = false;
   if(!CargarVelas()) { g_ultimaVela = 0; return; }   // se reintenta en el siguiente evento
   int k = g_n - 1;
   g_hoy = Dia(tVela);
   g_atrK = ATRWilder(InpATRPeriodo, k);              // ATR de la ultima vela cerrada = atr_sz[i-1] del motor
   g_cierreHecho = false; g_intentos = 0; g_ultF = 0.0; g_ultLotes = 0.0;
   g_esSesion = EsSesion(g_hoy);
   g_preHoy = g_esSesion && EsPreFestivo(g_hoy);
   g_preManana = g_esSesion && FaltanIgualD(g_hoy, InpD);
   g_horaOrden = HoraCierre(g_hoy) - (datetime)(InpMinAntesCierre * 60);
   if(!g_esSesion) g_cierreHecho = true;                // vela del CFD en un festivo NYSE: el motor no opera ahi
   g_diaListo = true;
   ulong tk = Ticket();
   if(g_preHoy || g_preManana || tk != 0 || !g_esSesion)
      Print(StringFormat("071 %s DIA %s | sesion %d pre_hoy %d pre_manana %d | orden a las %s | ATR %s | posicion %s",
                         g_sym, TimeToString(g_hoy, TIME_DATE), g_esSesion, g_preHoy, g_preManana,
                         TimeToString(g_horaOrden, TIME_MINUTES), (OK(g_atrK) ? DoubleToString(g_atrK, 2) : "-"),
                         (tk != 0 ? "SI desde " + TimeToString(HoraApertura(tk), TIME_DATE) : "no")));
}

//+------------------------------------------------------------------+
//| Evaluacion al cierre (una vez al dia): primero la salida, luego  |
//| la entrada si queda plano (orden del motor); nunca las dos.      |
//+------------------------------------------------------------------+
void EvaluarCierre()
{
   g_cierreHecho = true;
   g_intentos = 0; g_pend = PEND_NADA; g_pendMotivo = "";
   double bid = SymbolInfoDouble(g_sym, SYMBOL_BID);
   double ask = SymbolInfoDouble(g_sym, SYMBOL_ASK);
   double sma = SMAConBid(bid);
   ulong tk = Ticket();
   bool enPos = (tk != 0);
   string accion = "";

   if(enPos)
   {
      if(g_preHoy)
      {
         g_pend = PEND_SALIDA; g_pendMotivo = "cierre_prefestivo"; accion = "SALIDA";
      }
      else if(InpCerrarHuerfana && DebioCerrarAntes(HoraApertura(tk)))
      {
         g_pend = PEND_SALIDA; g_pendMotivo = "huerfana"; accion = "SALIDA_HUERFANA";
         string msg = StringFormat("071 %s: posicion huerfana (su cierre pre-festivo se perdio); se cierra ahora", g_sym);
         Print(msg); Avisar(msg);
      }
   }
   else if(g_preManana)
   {
      if(SalioHoy())
         Print("071 ", g_sym, ": hoy ya se salio al cierre; no se re-entra el mismo dia");
      else if(OK(sma) && bid > sma)
      {
         g_pend = PEND_ENTRADA; g_pendMotivo = "entrada_cierre"; accion = "ENTRADA";
      }
      else
         Print(StringFormat("071 %s: faltan==%d pero bid %s <= SMA%d %s: no se entra", g_sym, InpD,
                            DoubleToString(bid, g_digits), InpSMA, (OK(sma) ? DoubleToString(sma, g_digits) : "n/d")));
   }

   if(g_pend != PEND_NADA) Intentar();

   if(g_hDiag != INVALID_HANDLE)
   {
      FileWriteString(g_hDiag, StringFormat("%s,%s,%s,%s,%s,%s,%d,%d,%d,%s,%.4f,%.2f,%s\n",
                      TimeToString(g_hoy, TIME_DATE), TimeToString(TimeCurrent(), TIME_MINUTES),
                      DoubleToString(bid, g_digits), DoubleToString(ask, g_digits),
                      (OK(sma) ? DoubleToString(sma, g_digits) : ""), (OK(g_atrK) ? DoubleToString(g_atrK, 4) : ""),
                      (g_preHoy ? 1 : 0), (g_preManana ? 1 : 0), (enPos ? 1 : 0), accion, g_ultF, g_ultLotes,
                      (accion == "" ? "" : (g_pend == PEND_NADA ? "hecho" : "pendiente"))));
      FileFlush(g_hDiag);
   }
}

//+------------------------------------------------------------------+
//| Un intento de la orden pendiente; tras InpMaxIntentos -> perdida  |
//+------------------------------------------------------------------+
void Intentar()
{
   if(g_pend == PEND_NADA) return;
   g_intentos++;
   ulong tk = Ticket();
   bool ok = false;
   if(g_pend == PEND_SALIDA)
   {
      if(tk == 0) { Print("071 ", g_sym, ": la posicion ya no existe; nada que cerrar"); g_pend = PEND_NADA; return; }
      ok = Cerrar(tk, g_pendMotivo);
   }
   else
   {
      if(tk != 0) { Print("071 ", g_sym, ": ya hay posicion; no se entra"); g_pend = PEND_NADA; return; }
      ok = Abrir(SymbolInfoDouble(g_sym, SYMBOL_BID), g_pendMotivo);
   }
   if(ok) { g_pend = PEND_NADA; return; }

   uint rc = g_trade.ResultRetcode();
   if(g_intentos < InpMaxIntentos)
   {
      Print(StringFormat("071 %s: intento %d/%d fallido (%u %s); se reintenta en el siguiente tick del mismo dia",
                         g_sym, g_intentos, InpMaxIntentos, rc, g_trade.ResultRetcodeDescription()));
      return;
   }
   Perdido(StringFormat("tras %d intentos (%u %s)", g_intentos, rc, g_trade.ResultRetcodeDescription()));
}

void Perdido(string texto)
{
   string accion = (g_pend == PEND_SALIDA ? "salida" : "entrada");
   string msg = StringFormat("071 %s %s PERDIDA %s [%s]: %s", g_sym, accion, TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES),
                             g_pendMotivo, texto);
   Print(msg); Avisar(msg);
   Log("PERDIDO", 1, 0, 0, accion + " " + g_pendMotivo + " " + texto);
   g_pend = PEND_NADA; g_pendMotivo = "";
}

//+------------------------------------------------------------------+
//| Intradia: nada hasta la hora de la orden; reintentos solo hoy    |
//+------------------------------------------------------------------+
void Intradia()
{
   if(!g_diaListo) return;
   datetime ahora = TimeCurrent();
   if(g_pend != PEND_NADA)
   {
      if(Dia(ahora) != g_hoy) { Perdido("cambio de dia con la orden pendiente"); return; }
      Intentar();
      return;
   }
   if(g_cierreHecho || ahora < g_horaOrden) return;
   EvaluarCierre();
}

//+------------------------------------------------------------------+
//| Latido diario: "071 LATIDO fecha equity posicion"                 |
//+------------------------------------------------------------------+
void Latido()
{
   if(!InpLatido) return;
   datetime ahora = TimeCurrent();
   datetime hoy = Dia(ahora);
   if(g_ultimoLatido == hoy) return;
   if(ahora < hoy + (datetime)SegundosDe(InpHoraLatido, 23, 30)) return;
   g_ultimoLatido = hoy;
   string pos = "sin posicion";
   ulong tk = Ticket();
   if(tk != 0 && g_pos.SelectByTicket(tk))
      pos = StringFormat("posicion %.2f lotes desde %s (%.2f)", g_pos.Volume(), TimeToString(g_pos.Time(), TIME_DATE), g_pos.Profit() + g_pos.Swap());
   Print(StringFormat("071 LATIDO %s %s equity %.2f %s | pre_hoy %d pre_manana %d cierre_hecho %d",
                      TimeToString(ahora, TIME_DATE | TIME_MINUTES), g_sym, AccountInfoDouble(ACCOUNT_EQUITY), pos,
                      g_preHoy, g_preManana, g_cierreHecho));
}

//+------------------------------------------------------------------+
//| Motor de eventos: el mismo paso desde OnTick y desde OnTimer     |
//+------------------------------------------------------------------+
void Procesar()
{
   datetime t = iTime(g_sym, PERIOD_D1, 0);
   if(t <= 0) return;
   if(t != g_ultimaVela)
   {
      g_ultimaVela = t;
      NuevoDia(t);
   }
   Intradia();
}

void OnTick()
{
   Procesar();
}

void OnTimer()
{
   Procesar();
   Latido();
}
//+------------------------------------------------------------------+
