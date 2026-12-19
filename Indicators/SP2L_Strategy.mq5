//+------------------------------------------------------------------+
//|                                               SP2L_Indicator.mq5 |
//|  SP2L price-action setup detector (BUY + mirrored SELL)          |
//|  - Closed-bar logic only (never uses the forming bar)            |
//|  - Server time is converted to UTC via ServerUTCOffsetHours      |
//+------------------------------------------------------------------+
#property copyright   "SP2L Indicator"
#property link        ""
#property version     "1.00"
#property description "SP2L = Same-direction push + P-Gap + HH/LL structure break + EMA60 filter."
#property description "State machine: SP2L > P-Gap > HH/LL > EMA60 > PB > ENTRY > TP1. Non-repainting."

#property indicator_chart_window
#property indicator_buffers 10
#property indicator_plots   4

#property indicator_label1  "EMA"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrLimeGreen
#property indicator_style1  STYLE_DASH
#property indicator_width1  1

#property indicator_label2  "SP2L Buy"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrLime
#property indicator_width2  2

#property indicator_label3  "SP2L Sell"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  clrRed
#property indicator_width3  2

#property indicator_label4  "SP2L Entry Filled"
#property indicator_type4   DRAW_COLOR_ARROW
#property indicator_color4  clrDodgerBlue,clrOrangeRed
#property indicator_width4  1

#define PFX      "SP2L_"
#define DB_ROWS  17

//+------------------------------------------------------------------+
//| Enumerations                                                     |
//+------------------------------------------------------------------+
enum ENUM_PGAP_MODE    { PGAP_3CANDLE = 0, PGAP_BODY = 1 };
enum ENUM_ENTRY_LEVEL  { ELM_GAP_EDGE = 0, ELM_PB_MID = 1, ELM_FIB = 2 };
enum ENUM_TP1_MODE     { TPM_PUSH_EXTREME = 0, TPM_FIXED_RR = 1, TPM_ATR = 2 };
enum ENUM_LONGPUSH     { LONG_REJECT = 0, LONG_USE_LAST = 1 };
enum ENUM_ENTRY2_TYPE  { E2_LIMIT = 0, E2_MICRO = 1 };
enum ENUM_GAP_MIT      { GAPMIT_TOUCH = 0, GAPMIT_FULL = 1 };
enum ENUM_SLBUF_MODE   { SLBUF_POINTS = 0, SLBUF_ATR = 1 };

enum ENUM_SETUP_STATE
{
   ST_NONE = 0, ST_SP2L_VALID = 1, ST_PB_DONE = 2, ST_FILLED = 3,
   ST_TP1_HIT = 4, ST_SL_HIT = 5, ST_EXPIRED = 6, ST_CANCELLED = 7
};

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "=== Strategy (C1: same-direction push) ==="
input int             MinPushCandles   = 2;             // Min consecutive push candles
input int             MaxPushCandles   = 6;             // Max push candles
input ENUM_LONGPUSH   LongPushAction   = LONG_REJECT;   // Run longer than max: reject / use last N
input double          MinBodyATRRatio  = 0.0;           // Min body / ATR per push candle (0 = off)
input int             ATRPeriod        = 14;            // ATR period
input bool            DojiAsPullback   = true;          // Doji (close==open) may act as the PB candle
input bool            UseCondPGap      = true;          // Require C2 (P-Gap)
input bool            UseCondStructure = true;          // Require C3 (HH/LL break)
input bool            UseCondEMA       = true;          // Require C4 (EMA filter)

input group "=== P-Gap (C2) ==="
input ENUM_PGAP_MODE  PGapMode         = PGAP_3CANDLE;  // P-Gap definition
input double          MinGapPoints     = 0.0;           // Min gap size (points)
input double          MinGapATRRatio   = 0.0;           // Min gap size / ATR (0 = off)
input bool            PGapIncludePreBar= true;          // Allow candle before push start as gap edge
input bool            ExtendGapUntilMitigated = true;   // Extend gap rectangle until mitigated
input ENUM_GAP_MIT    GapMitigationMode= GAPMIT_TOUCH;  // Mitigated when: touched / fully filled

input group "=== Structure (C3) ==="
input int             SwingStrength    = 3;             // Pivot bars left/right
input int             SwingLookback    = 100;           // Max bars searched back for the swing
input double          BreakBufferPoints= 0.0;           // Extra points beyond swing required

input group "=== EMA (C4) ==="
input int             EMAPeriod        = 60;            // EMA period
input bool            RequireAllPushAboveEMA = false;   // All push closes beyond EMA (else last only)
input bool            UseEMASlope      = false;         // EMA slope must agree with direction
input int             SlopeBars        = 5;             // Slope lookback bars

input group "=== Entry / SL / TP ==="
input ENUM_ENTRY_LEVEL EntryLevelMode  = ELM_GAP_EDGE;  // Entry level: gap edge / PB 50% / Fib
input double          FibRetracePct    = 50.0;          // Fib retracement % of push (mode Fib)
input int             LimitExpiryBars  = 10;            // Limit validity in bars after PB
input ENUM_SLBUF_MODE SLBufferMode     = SLBUF_POINTS;  // SL buffer type
input double          SLBufferPoints   = 10.0;          // SL buffer (points)
input double          SLBufferATRRatio = 0.1;           // SL buffer (x ATR)
input ENUM_TP1_MODE   TP1Mode          = TPM_PUSH_EXTREME; // TP1 mode
input double          TP1_RR           = 1.0;           // TP1 = RR multiple
input double          TP1_ATRMult      = 1.0;           // TP1 = ATR multiple
input bool            ConservativeSameBar = true;       // SL first if SL and TP in same bar
input bool            Enable2X         = true;          // Enable second entry ("2X")
input ENUM_ENTRY2_TYPE Entry2Type      = E2_LIMIT;      // 2X type: A limit / B micro
input ENUM_TIMEFRAMES MicroTF          = PERIOD_M1;     // Micro-entry timeframe (if lower than chart)
input bool            Entry2AfterStopOut = true;        // Allow 2X after Entry 1 stopped out
input bool            InvalidateOnCloseBeyondSL = true; // SP2L invalid on CLOSE beyond SL (else touch)
input int             Pb2MinBullBars   = 1;             // Min push-direction bars between PB1 and PB2
input int             Entry2WindowBars = 40;            // Max bars after PB1 to find PB2

input group "=== Time (server time -> UTC) ==="
input int             ServerUTCOffsetHours = 0;         // Server offset from UTC (hours)
input bool            UseSessionFilter = false;         // Use session filter
input int             StartHourUTC     = 7;             // Session start hour (UTC)
input int             StartMinUTC      = 0;             // Session start minute
input int             EndHourUTC       = 21;            // Session end hour (UTC)
input int             EndMinUTC        = 0;             // Session end minute
input bool            UseFridayCutoff  = false;         // Block new setups late Friday
input int             NoNewSetupAfterFridayHourUTC = 20;// Friday cutoff hour (UTC)
input bool            SkipWeekendSpanning = false;      // Skip pushes spanning a weekend gap

input group "=== Visuals ==="
input int             MaxBarsBack      = 3000;          // History bars processed
input int             MaxObjectsKept   = 150;           // Max chart objects kept
input bool            ShowInvalidSP2L  = false;         // Draw rejected pushes (gray + failed code)
input bool            ShowDashboard    = true;          // Show dashboard
input ENUM_BASE_CORNER DashCorner      = CORNER_LEFT_UPPER; // Dashboard corner
input int             DashFontSize     = 9;             // Dashboard font size
input int             DashX            = 10;            // Dashboard X offset
input int             DashY            = 20;            // Dashboard Y offset
input bool            UseUnicodeMarks  = true;          // Use check/cross glyphs (else [v]/[x])
input color           ClrEMA           = clrLimeGreen;
input color           ClrBuy           = clrLime;
input color           ClrSell          = clrRed;
input color           ClrGap           = clrHotPink;
input color           ClrLevel         = clrGold;
input color           ClrEntry         = clrDodgerBlue;
input color           ClrSL            = clrTomato;
input color           ClrTP            = clrLimeGreen;
input color           ClrInvalid       = clrGray;
input color           ClrDashText      = clrSilver;

input group "=== Alerts (once per event, on bar close) ==="
input bool            AlertPopup       = true;
input bool            AlertSound       = false;
input string          AlertSoundFile   = "alert.wav";
input bool            AlertPush        = false;
input bool            AlertMail        = false;

//+------------------------------------------------------------------+
//| Setup record                                                     |
//+------------------------------------------------------------------+
struct SetupRec
{
   int      id;              // index in g_set[]
   int      parent;          // parent record (-1 for Entry 1)
   int      entryNo;         // 1 or 2
   int      dir;             // +1 buy, -1 sell
   int      state;           // ENUM_SETUP_STATE
   bool     valid;           // false = rejected push (display only)
   bool     isMicro;         // Entry 2 type B
   int      pushStart, pushEnd, pbBar;
   int      gapBarA, gapBarB;
   int      swingBar, breakBar;
   double   pushHigh, pushLow;
   double   gapLo, gapHi, swingLevel;
   bool     hasGap, hasSwing;
   bool     c1, c2, c3, c4, cTime;
   string   failCodes;
   double   entry, sl, tp1, atrPB, microTrig;
   int      fillBar;  datetime tFill;
   int      endBar;   datetime tEnd;
   bool     gapOpen;  datetime tGapEnd;
   bool     watch2;   int p2phase;  int upCount;  bool p2hit;
   bool     dirty, retired;  int objCount;
};

//+------------------------------------------------------------------+
//| Globals                                                          |
//+------------------------------------------------------------------+
int      hEMA = INVALID_HANDLE, hATR = INVALID_HANDLE;

double   BufEMA[], BufBuy[], BufSell[], BufFill[], BufFillClr[];
double   BufEntry[], BufSL[], BufTP1[], BufState[], BufDir[];

datetime g_t[];
double   g_o[], g_h[], g_l[], g_c[], g_ema[], g_atr[];
int      g_own[];                 // which record owns the calc buffers of a bar
int      g_n = 0;                 // rates_total of the last processing pass

SetupRec g_set[];
int      g_cnt = 0, g_firstActive = 0, g_oldest = 0, g_objTotal = 0;
int      g_lastProcessed = -1;
bool     g_alertNow = false, g_liveMode = false;
int      g_tp = 0, g_sl = 0, g_fills = 0, g_setups = 0;
int      g_lastValid = -1, g_lastChild = -1;

string   g_suf[] = {"PUSH","GAP","GAPT","LVL","LVLT","LBL","ENT","SL","TP","ENTT","SLT","TPT"};

//+------------------------------------------------------------------+
//| Small utilities                                                  |
//+------------------------------------------------------------------+
datetime ToUTC(const datetime t)
{
   return (datetime)((long)t - (long)ServerUTCOffsetHours * 3600);
}

string UTCStr(const datetime serverTime)
{
   return TimeToString(ToUTC(serverTime), TIME_DATE | TIME_MINUTES) + " UTC";
}

string TFName()
{
   return StringSubstr(EnumToString((ENUM_TIMEFRAMES)_Period), 7);
}

string StateName(const int s)
{
   switch(s)
   {
      case ST_NONE:       return "NONE";
      case ST_SP2L_VALID: return "SP2L_VALID";
      case ST_PB_DONE:    return "PB_DONE (pending)";
      case ST_FILLED:     return "FILLED";
      case ST_TP1_HIT:    return "TP1_HIT";
      case ST_SL_HIT:     return "SL_HIT";
      case ST_EXPIRED:    return "EXPIRED";
      case ST_CANCELLED:  return "CANCELLED";
   }
   return "?";
}

// 1 = ok, 0 = fail, 2 = pending, 3 = not applicable
string MarkStr(const int m)
{
   if(m == 1) return UseUnicodeMarks ? ShortToString(0x2713) : "[v]";
   if(m == 0) return UseUnicodeMarks ? ShortToString(0x2717) : "[x]";
   if(m == 2) return "...";
   return "-";
}

color MarkClr(const int m)
{
   if(m == 1) return clrLimeGreen;
   if(m == 0) return clrTomato;
   if(m == 2) return clrGold;
   return clrGray;
}

bool InSession(const datetime serverT)
{
   MqlDateTime d;
   TimeToStruct(ToUTC(serverT), d);
   const int m = d.hour * 60 + d.min;
   const int s = StartHourUTC * 60 + StartMinUTC;
   const int e = EndHourUTC * 60 + EndMinUTC;
   if(s == e) return true;
   if(s < e)  return (m >= s && m < e);
   return (m >= s || m < e);                    // overnight wrap
}

bool SpansWeekend(const datetime t0, const datetime t1)
{
   MqlDateTime a, b;
   TimeToStruct(ToUTC(t0), a);
   TimeToStruct(ToUTC(t1), b);
   return ((a.day_of_week == 5 || a.day_of_week == 6) &&
           (b.day_of_week == 0 || b.day_of_week == 1) &&
           (t1 - t0) > (datetime)PeriodSeconds());
}

void InitRec(SetupRec &r)
{
   r.id = -1; r.parent = -1; r.entryNo = 1; r.dir = 0; r.state = ST_NONE;
   r.valid = false; r.isMicro = false;
   r.pushStart = -1; r.pushEnd = -1; r.pbBar = -1;
   r.gapBarA = -1; r.gapBarB = -1; r.swingBar = -1; r.breakBar = -1;
   r.pushHigh = 0.0; r.pushLow = 0.0; r.gapLo = 0.0; r.gapHi = 0.0; r.swingLevel = 0.0;
   r.hasGap = false; r.hasSwing = false;
   r.c1 = false; r.c2 = false; r.c3 = false; r.c4 = false; r.cTime = false;
   r.failCodes = "";
   r.entry = 0.0; r.sl = 0.0; r.tp1 = 0.0; r.atrPB = 0.0; r.microTrig = 0.0;
   r.fillBar = -1; r.tFill = 0; r.endBar = -1; r.tEnd = 0;
   r.gapOpen = false; r.tGapEnd = 0;
   r.watch2 = false; r.p2phase = 0; r.upCount = 0; r.p2hit = false;
   r.dirty = true; r.retired = false; r.objCount = 0;
}

int AddRec(SetupRec &r)
{
   if(g_cnt >= ArraySize(g_set))
      ArrayResize(g_set, g_cnt + 256);
   g_set[g_cnt] = r;
   g_set[g_cnt].id = g_cnt;
   g_cnt++;
   return g_cnt - 1;
}

//+------------------------------------------------------------------+
//| Candle helpers (arrays are non-series: index 0 = oldest)         |
//+------------------------------------------------------------------+
bool IsPushCandle(const int dir, const int i)
{
   return (dir > 0) ? (g_c[i] > g_o[i]) : (g_c[i] < g_o[i]);
}

bool IsCounterCandle(const int dir, const int i)
{
   if(dir > 0) { if(g_c[i] < g_o[i]) return true; }
   else        { if(g_c[i] > g_o[i]) return true; }
   return (DojiAsPullback && g_c[i] == g_o[i]);
}

void PushExtremes(const int pS, const int pE, double &hi, double &lo)
{
   hi = g_h[pS]; lo = g_l[pS];
   for(int k = pS + 1; k <= pE; k++)
   {
      if(g_h[k] > hi) hi = g_h[k];
      if(g_l[k] < lo) lo = g_l[k];
   }
}

//+------------------------------------------------------------------+
//| C1 - push detection. Returns true if a candidate push exists.    |
//| c1ok tells whether the C1 sub-rules (length / body) pass.        |
//+------------------------------------------------------------------+
bool DetectPush(const int dir, const int pb, int &pS, int &pE, bool &c1ok)
{
   pE = pb - 1;
   pS = pE;
   c1ok = false;
   if(pE < 1) return false;

   int k = pE;
   while(k >= 0 && IsPushCandle(dir, k)) k--;
   pS = k + 1;
   const int cnt = pE - pS + 1;
   if(cnt < MinPushCandles) return false;

   c1ok = true;
   if(cnt > MaxPushCandles)
   {
      if(LongPushAction == LONG_REJECT) c1ok = false;
      else                              pS = pE - MaxPushCandles + 1;
   }
   if(c1ok && MinBodyATRRatio > 0.0)
   {
      for(k = pS; k <= pE; k++)
         if(MathAbs(g_c[k] - g_o[k]) < MinBodyATRRatio * g_atr[k]) { c1ok = false; break; }
   }
   return true;
}

//+------------------------------------------------------------------+
//| First pullback candle: previous candle is a push candle and this |
//| candle is counter-direction.                                     |
//+------------------------------------------------------------------+
bool DetectPullback(const int dir, const int j)
{
   if(j < 1) return false;
   return IsPushCandle(dir, j - 1) && IsCounterCandle(dir, j);
}

//+------------------------------------------------------------------+
//| C2 - P-Gap. Returns the LATEST gap inside the push.              |
//+------------------------------------------------------------------+
bool CheckPGap(const int dir, const int pS, const int pE,
               double &gLo, double &gHi, int &bA, int &bB)
{
   int minPrev = PGapIncludePreBar ? pS - 1 : pS;
   if(minPrev < 0) minPrev = 0;
   const double minPts = MinGapPoints * _Point;

   if(PGapMode == PGAP_3CANDLE)
   {
      // candle k is inside the push; k-1 may be the bar before the push; k+1 <= pE
      for(int k = pE - 1; k >= pS; k--)
      {
         const int a = k - 1, b = k + 1;
         if(a < minPrev) continue;
         double lo, hi;
         if(dir > 0) { if(!(g_l[b] > g_h[a])) continue; lo = g_h[a]; hi = g_l[b]; }
         else        { if(!(g_h[b] < g_l[a])) continue; lo = g_h[b]; hi = g_l[a]; }
         const double size = hi - lo;
         if(size < minPts) continue;
         if(MinGapATRRatio > 0.0 && size < MinGapATRRatio * g_atr[k]) continue;
         gLo = lo; gHi = hi; bA = a; bB = b;
         return true;
      }
      return false;
   }

   // body-gap mode: Open[i] beyond Close[i-1]
   for(int i = pE; i >= pS; i--)
   {
      const int a = i - 1;
      if(a < minPrev) continue;
      double lo, hi;
      if(dir > 0) { if(!(g_o[i] > g_c[a] + minPts)) continue; lo = g_c[a]; hi = g_o[i]; }
      else        { if(!(g_o[i] < g_c[a] - minPts)) continue; lo = g_o[i]; hi = g_c[a]; }
      const double size = hi - lo;
      if(MinGapATRRatio > 0.0 && size < MinGapATRRatio * g_atr[i]) continue;
      gLo = lo; gHi = hi; bA = a; bB = i;
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Confirmed pivot (SwingStrength bars each side). Right side bars  |
//| must be strictly beyond; left side may be equal.                 |
//+------------------------------------------------------------------+
bool IsPivot(const int dir, const int p)
{
   const int S = SwingStrength;
   if(p - S < 0 || p + S >= g_n) return false;
   if(dir > 0)
   {
      const double v = g_h[p];
      for(int m = 1; m <= S; m++)
      {
         if(g_h[p - m] > v)  return false;
         if(g_h[p + m] >= v) return false;
      }
      return true;
   }
   const double v2 = g_l[p];
   for(int m = 1; m <= S; m++)
   {
      if(g_l[p - m] < v2)  return false;
      if(g_l[p + m] <= v2) return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| C3 - structure break. The pivot must be fully confirmed BEFORE   |
//| the first push candle (pivot + SwingStrength < pushStart).       |
//+------------------------------------------------------------------+
bool CheckStructureBreak(const int dir, const int pS, const int pE,
                         double &lvl, int &sBar, int &bBar)
{
   const int S     = SwingStrength;
   const int first = pS - 1 - S;
   const int last  = MathMax(S, first - SwingLookback);
   int p = -1;
   for(int k = first; k >= last; k--)
      if(IsPivot(dir, k)) { p = k; break; }
   if(p < 0) return false;

   lvl  = (dir > 0) ? g_h[p] : g_l[p];
   sBar = p;
   const double buf = BreakBufferPoints * _Point;
   for(int k = pS; k <= pE; k++)
   {
      if(dir > 0 && g_h[k] > lvl + buf) { bBar = k; return true; }
      if(dir < 0 && g_l[k] < lvl - buf) { bBar = k; return true; }
   }
   return false;
}

//+------------------------------------------------------------------+
//| C4 - EMA filter                                                  |
//+------------------------------------------------------------------+
bool CheckEMAFilter(const int dir, const int pS, const int pE)
{
   if(g_ema[pE] <= 0.0) return false;
   if(dir > 0)
   {
      if(RequireAllPushAboveEMA)
      {
         for(int k = pS; k <= pE; k++) if(!(g_c[k] > g_ema[k])) return false;
      }
      else if(!(g_c[pE] > g_ema[pE])) return false;
   }
   else
   {
      if(RequireAllPushAboveEMA)
      {
         for(int k = pS; k <= pE; k++) if(!(g_c[k] < g_ema[k])) return false;
      }
      else if(!(g_c[pE] < g_ema[pE])) return false;
   }
   if(UseEMASlope)
   {
      const int b = pE - SlopeBars;
      if(b < 0) return false;
      const double d = g_ema[pE] - g_ema[b];
      if(dir > 0 && d <= 0.0) return false;
      if(dir < 0 && d >= 0.0) return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Time filters, evaluated on the candle completing the validation  |
//+------------------------------------------------------------------+
bool TimeFilterOK(const int pS, const int pb)
{
   const datetime tv = g_t[pb];
   if(UseSessionFilter && !InSession(tv)) return false;
   if(UseFridayCutoff)
   {
      MqlDateTime d;
      TimeToStruct(ToUTC(tv), d);
      if(d.day_of_week == 5 && d.hour >= NoNewSetupAfterFridayHourUTC) return false;
   }
   if(SkipWeekendSpanning)
   {
      for(int k = MathMax(pS, 1); k <= pb; k++)
         if(SpansWeekend(g_t[k - 1], g_t[k])) return false;
   }
   return true;
}

bool FillAllowed(const int j)
{
   return (!UseSessionFilter || InSession(g_t[j]));
}

//+------------------------------------------------------------------+
//| TP1 from entry/SL (also re-used when a micro trigger moves)      |
//+------------------------------------------------------------------+
bool RecalcTP(SetupRec &r)
{
   const double risk = (r.dir > 0) ? (r.entry - r.sl) : (r.sl - r.entry);
   if(risk <= 0.0) return false;
   double tp;
   if(TP1Mode == TPM_PUSH_EXTREME)    tp = (r.dir > 0) ? r.pushHigh : r.pushLow;
   else if(TP1Mode == TPM_FIXED_RR)   tp = r.entry + r.dir * TP1_RR * risk;
   else                               tp = r.entry + r.dir * TP1_ATRMult * r.atrPB;
   r.tp1 = NormalizeDouble(tp, _Digits);
   const double reward = (r.dir > 0) ? (r.tp1 - r.entry) : (r.entry - r.tp1);
   return (reward > 0.0);
}

//+------------------------------------------------------------------+
//| Entry / SL / TP1 computation. Returns false if geometry invalid. |
//+------------------------------------------------------------------+
bool ComputeEntrySLTP(SetupRec &r, const int pbBar)
{
   r.atrPB = g_atr[pbBar];
   const double buf = (SLBufferMode == SLBUF_POINTS) ? SLBufferPoints * _Point
                                                     : SLBufferATRRatio * r.atrPB;
   r.sl = NormalizeDouble((r.dir > 0) ? r.pushLow - buf : r.pushHigh + buf, _Digits);

   double e;
   if(r.isMicro)
      e = r.microTrig;
   else
   {
      int mode = EntryLevelMode;
      if(mode == ELM_GAP_EDGE && !r.hasGap) mode = ELM_FIB;     // fallback if no gap exists
      if(mode == ELM_GAP_EDGE)
         e = (r.dir > 0) ? r.gapHi : r.gapLo;                    // edge nearest to the push direction
      else if(mode == ELM_PB_MID)
         e = 0.5 * (g_h[pbBar] + g_l[pbBar]);
      else
      {
         const double rng = r.pushHigh - r.pushLow;
         const double f   = FibRetracePct / 100.0;
         e = (r.dir > 0) ? r.pushHigh - f * rng : r.pushLow + f * rng;
      }
   }
   r.entry = NormalizeDouble(e, _Digits);
   return RecalcTP(r);
}

//+------------------------------------------------------------------+
//| Calculation buffers (readable by an EA)                          |
//+------------------------------------------------------------------+
void WriteBuffers(const SetupRec &r)
{
   if(r.pbBar < 0 || r.pbBar >= ArraySize(g_own)) return;
   if(g_own[r.pbBar] != r.id) return;
   BufEntry[r.pbBar] = r.entry;
   BufSL[r.pbBar]    = r.sl;
   BufTP1[r.pbBar]   = r.tp1;
   BufState[r.pbBar] = (double)r.state;
   BufDir[r.pbBar]   = (double)r.dir;
}

//+------------------------------------------------------------------+
//| Alerts                                                           |
//+------------------------------------------------------------------+
void SendAlerts(const string ev, const SetupRec &r, const int j)
{
   if(!g_alertNow) return;
   const datetime tClose = g_t[j] + PeriodSeconds();
   const string msg = StringFormat("SP2L %s %s | %s %s%s | Entry %s SL %s TP1 %s | bar close %s",
                                   _Symbol, TFName(), ev,
                                   (r.dir > 0 ? "BUY" : "SELL"),
                                   (r.entryNo == 2 ? " (2X)" : ""),
                                   DoubleToString(r.entry, _Digits),
                                   DoubleToString(r.sl, _Digits),
                                   DoubleToString(r.tp1, _Digits),
                                   UTCStr(tClose));
   if(AlertPopup) Alert(msg);
   if(AlertSound) PlaySound(AlertSoundFile);
   if(AlertPush)  SendNotification(msg);
   if(AlertMail)  SendMail("SP2L " + _Symbol + " " + ev, msg);
}

//+------------------------------------------------------------------+
//| State helpers                                                    |
//+------------------------------------------------------------------+
void SetState(SetupRec &r, const int st, const int j)
{
   r.state = st;
   r.dirty = true;
   if(st == ST_TP1_HIT || st == ST_SL_HIT || st == ST_EXPIRED || st == ST_CANCELLED)
   {
      r.endBar = j;
      r.tEnd   = g_t[j];
   }
   if(st == ST_TP1_HIT) g_tp++;
   if(st == ST_SL_HIT)  g_sl++;
   WriteBuffers(r);
   if(st == ST_TP1_HIT) SendAlerts("TP1 HIT", r, j);
   if(st == ST_SL_HIT)  SendAlerts("SL HIT", r, j);
}

void DoFill(SetupRec &r, const int j)
{
   r.state   = ST_FILLED;
   r.fillBar = j;
   r.tFill   = g_t[j];
   r.dirty   = true;
   g_fills++;
   BufFill[j]    = r.entry;
   BufFillClr[j] = (r.dir > 0) ? 0.0 : 1.0;
   WriteBuffers(r);
   SendAlerts("ENTRY FILLED", r, j);
}

// 0 = nothing, 1 = SL, 2 = TP1
int ResolveHits(const bool brokeSL, const bool reachTP)
{
   if(brokeSL && reachTP) return ConservativeSameBar ? 1 : 2;
   if(brokeSL) return 1;
   if(reachTP) return 2;
   return 0;
}

//+------------------------------------------------------------------+
//| Pending limit: fill / cancel logic on closed bar j > pbBar       |
//+------------------------------------------------------------------+
void LimitUpdate(SetupRec &r, const int j)
{
   const bool buy = (r.dir > 0);
   const double lo = g_l[j], hi = g_h[j];
   const bool touchE  = buy ? (lo <= r.entry) : (hi >= r.entry);
   const bool brokeSL = buy ? (lo <= r.sl)    : (hi >= r.sl);
   const bool reachTP = buy ? (hi >= r.tp1)   : (lo <= r.tp1);

   if(touchE && FillAllowed(j))
   {
      DoFill(r, j);
      const int res = ResolveHits(brokeSL, reachTP);
      if(res == 1)                                   SetState(r, ST_SL_HIT, j);
      else if(res == 2 && !ConservativeSameBar)      SetState(r, ST_TP1_HIT, j);
      return;                                        // conservative: TP not credited on the fill bar
   }
   if(brokeSL || reachTP) SetState(r, ST_CANCELLED, j);
}

void FilledUpdate(SetupRec &r, const int j)
{
   const bool buy = (r.dir > 0);
   const bool brokeSL = buy ? (g_l[j] <= r.sl)  : (g_h[j] >= r.sl);
   const bool reachTP = buy ? (g_h[j] >= r.tp1) : (g_l[j] <= r.tp1);
   const int res = ResolveHits(brokeSL, reachTP);
   if(res == 1)      SetState(r, ST_SL_HIT, j);
   else if(res == 2) SetState(r, ST_TP1_HIT, j);
}

//+------------------------------------------------------------------+
//| Micro entry (type B): one candle of the micro stream             |
//+------------------------------------------------------------------+
void MicroCandle(SetupRec &r, const int j, const double o, const double h,
                 const double l, const double c)
{
   const bool buy = (r.dir > 0);
   const bool brokeSL = buy ? (l <= r.sl)  : (h >= r.sl);
   const bool reachTP = buy ? (h >= r.tp1) : (l <= r.tp1);

   if(r.state == ST_PB_DONE)
   {
      const bool trig = buy ? (h > r.microTrig) : (l < r.microTrig);
      if(trig && FillAllowed(j))
      {
         DoFill(r, j);
         const int res = ResolveHits(brokeSL, reachTP);
         if(res == 1)                              SetState(r, ST_SL_HIT, j);
         else if(res == 2 && !ConservativeSameBar) SetState(r, ST_TP1_HIT, j);
         return;
      }
      if(brokeSL || reachTP) { SetState(r, ST_CANCELLED, j); return; }
      // no trigger: follow the last counter-direction candle extreme
      const bool counter = buy ? (c < o) : (c > o);
      if(counter)
      {
         r.microTrig = buy ? h : l;
         r.entry = NormalizeDouble(r.microTrig, _Digits);
         if(!RecalcTP(r)) SetState(r, ST_CANCELLED, j);
      }
   }
   else if(r.state == ST_FILLED)
   {
      const int res = ResolveHits(brokeSL, reachTP);
      if(res == 1)      SetState(r, ST_SL_HIT, j);
      else if(res == 2) SetState(r, ST_TP1_HIT, j);
   }
}

void MicroUpdate(SetupRec &r, const int j)
{
   if(MicroTF != PERIOD_CURRENT && PeriodSeconds(MicroTF) < PeriodSeconds())
   {
      MqlRates sub[];
      ArraySetAsSeries(sub, false);
      const int n = CopyRates(_Symbol, MicroTF, g_t[j], g_t[j] + PeriodSeconds() - 1, sub);
      if(n > 0)
      {
         for(int k = 0; k < n; k++)
         {
            if(r.state != ST_PB_DONE && r.state != ST_FILLED) break;
            MicroCandle(r, j, sub[k].open, sub[k].high, sub[k].low, sub[k].close);
         }
         return;
      }
   }
   MicroCandle(r, j, g_o[j], g_h[j], g_l[j], g_c[j]);   // chart timeframe (or no lower-TF data)
}

void MicroInitTrigger(SetupRec &r, const int q)
{
   const bool buy = (r.dir > 0);
   r.microTrig = buy ? g_h[q] : g_l[q];
   if(MicroTF != PERIOD_CURRENT && PeriodSeconds(MicroTF) < PeriodSeconds())
   {
      MqlRates sub[];
      ArraySetAsSeries(sub, false);
      const int n = CopyRates(_Symbol, MicroTF, g_t[q], g_t[q] + PeriodSeconds() - 1, sub);
      for(int k = n - 1; k >= 0; k--)
      {
         const bool counter = buy ? (sub[k].close < sub[k].open) : (sub[k].close > sub[k].open);
         if(counter) { r.microTrig = buy ? sub[k].high : sub[k].low; break; }
      }
   }
}

//+------------------------------------------------------------------+
//| Entry-2 watcher: detects the SECOND pullback of the parent SP2L. |
//| Never resizes g_set (only raises the p2hit flag).                |
//+------------------------------------------------------------------+
void Watch2(SetupRec &r, const int j)
{
   if(!r.watch2 || j <= r.pbBar) return;

   if(r.state == ST_FILLED || r.state == ST_TP1_HIT || r.state == ST_CANCELLED) { r.watch2 = false; return; }
   if(r.state == ST_SL_HIT && !Entry2AfterStopOut)                              { r.watch2 = false; return; }
   if(j - r.pbBar > Entry2WindowBars)                                           { r.watch2 = false; return; }

   // SP2L still valid? (SL level not invalidated)
   bool inv;
   if(r.dir > 0) inv = InvalidateOnCloseBeyondSL ? (g_c[j] < r.sl) : (g_l[j] <= r.sl);
   else          inv = InvalidateOnCloseBeyondSL ? (g_c[j] > r.sl) : (g_h[j] >= r.sl);
   if(inv) { r.watch2 = false; return; }

   if(r.p2phase == 0)
   {
      if(IsPushCandle(r.dir, j)) { r.p2phase = 1; r.upCount = 1; }
   }
   else
   {
      if(IsPushCandle(r.dir, j)) r.upCount++;
      else if(IsCounterCandle(r.dir, j))
      {
         if(r.upCount >= Pb2MinBullBars) { r.p2hit = true; r.watch2 = false; }
         else r.p2phase = 0;
      }
   }
}

void CreateEntry2(const int pi, const int j)
{
   SetupRec c;
   c = g_set[pi];
   c.parent  = pi;
   c.entryNo = 2;
   c.valid   = true;
   c.isMicro = (Entry2Type == E2_MICRO);
   c.pbBar   = j;
   c.state   = ST_SP2L_VALID;
   c.fillBar = -1; c.tFill = 0; c.endBar = -1; c.tEnd = 0;
   c.watch2  = false; c.p2hit = false; c.p2phase = 0; c.upCount = 0;
   c.gapOpen = false; c.tGapEnd = 0;
   c.dirty   = true; c.retired = false; c.objCount = 0;
   c.failCodes = "";

   if(c.isMicro) MicroInitTrigger(c, j);
   if(!ComputeEntrySLTP(c, j)) return;                       // invalid geometry: no second entry

   // type A at the same level as a still-pending Entry 1 would be a duplicate order
   if(!c.isMicro && g_set[pi].state == ST_PB_DONE &&
      MathAbs(c.entry - g_set[pi].entry) < _Point) return;

   const bool slBroken = (c.dir > 0) ? (g_l[j] <= c.sl) : (g_h[j] >= c.sl);
   if(slBroken) return;

   c.state = ST_PB_DONE;
   const int idx = AddRec(c);
   if(g_own[j] < 0) g_own[j] = idx;
   WriteBuffers(g_set[idx]);
   if(c.parent == g_lastValid) g_lastChild = idx;
   SendAlerts(c.isMicro ? "2X MICRO ARMED" : "2X LIMIT PLACED", g_set[idx], j);
}

//+------------------------------------------------------------------+
//| Update one record with closed bar j (chronological order)        |
//+------------------------------------------------------------------+
void UpdateSetupState(SetupRec &r, const int j)
{
   if(!r.valid) return;

   if(r.state == ST_PB_DONE && j > r.pbBar)
   {
      if(j - r.pbBar > LimitExpiryBars)  SetState(r, ST_EXPIRED, j);
      else if(r.isMicro)                 MicroUpdate(r, j);
      else                               LimitUpdate(r, j);
   }
   else if(r.state == ST_FILLED && j > r.fillBar)
      FilledUpdate(r, j);

   if(r.entryNo == 1 && r.watch2) Watch2(r, j);
}

bool GapTouched(const SetupRec &r, const int b)
{
   if(r.dir > 0) return (GapMitigationMode == GAPMIT_TOUCH) ? (g_l[b] <= r.gapHi) : (g_l[b] <= r.gapLo);
   return (GapMitigationMode == GAPMIT_TOUCH) ? (g_h[b] >= r.gapLo) : (g_h[b] >= r.gapHi);
}

bool IsFinished(const SetupRec &r)
{
   if(r.gapOpen || r.watch2 || r.p2hit) return false;
   return !(r.state == ST_PB_DONE || r.state == ST_FILLED || r.state == ST_SP2L_VALID);
}

//+------------------------------------------------------------------+
//| Detect a new SP2L whose first pullback candle is closed bar j    |
//+------------------------------------------------------------------+
void EvaluateSP2L(const int j)
{
   for(int dir = 1; dir >= -1; dir -= 2)
   {
      if(!DetectPullback(dir, j)) continue;
      int pS, pE;
      bool c1 = false;
      if(!DetectPush(dir, j, pS, pE, c1)) continue;
      if(pS < 1) continue;

      SetupRec r;
      InitRec(r);
      r.dir = dir; r.entryNo = 1; r.parent = -1;
      r.pushStart = pS; r.pushEnd = pE; r.pbBar = j;
      PushExtremes(pS, pE, r.pushHigh, r.pushLow);
      r.atrPB = g_atr[j];

      r.c1     = c1;
      r.hasGap = CheckPGap(dir, pS, pE, r.gapLo, r.gapHi, r.gapBarA, r.gapBarB);
      r.c2     = (!UseCondPGap) || r.hasGap;
      r.hasSwing = CheckStructureBreak(dir, pS, pE, r.swingLevel, r.swingBar, r.breakBar);
      r.c3     = (!UseCondStructure) || r.hasSwing;
      r.c4     = (!UseCondEMA) || CheckEMAFilter(dir, pS, pE);
      r.cTime  = TimeFilterOK(pS, j);

      string codes = "";
      if(!r.c1)    codes += "C1 ";
      if(!r.c2)    codes += "C2 ";
      if(!r.c3)    codes += "C3 ";
      if(!r.c4)    codes += "C4 ";
      if(!r.cTime) codes += "TF ";
      StringTrimRight(codes);

      if(codes != "")
      {
         if(!ShowInvalidSP2L) continue;
         r.valid = false;
         r.state = ST_NONE;
         r.failCodes = codes;
         r.hasGap = false; r.hasSwing = false;      // nothing but the rejected push is drawn
         AddRec(r);
         continue;
      }

      // ---- valid SP2L ----
      r.valid = true;
      r.state = ST_SP2L_VALID;
      const bool geomOK = ComputeEntrySLTP(r, j);

      if(r.hasGap && ExtendGapUntilMitigated)
      {
         r.gapOpen = true;
         for(int b = r.gapBarB + 1; b <= j; b++)
            if(GapTouched(r, b)) { r.gapOpen = false; r.tGapEnd = g_t[b]; break; }
      }

      if(!geomOK)
      {
         r.state = ST_CANCELLED; r.failCodes = "RR";
         r.endBar = j; r.tEnd = g_t[j];
      }
      else
      {
         r.state = ST_PB_DONE;                                         // limit order placed
         const bool slBroken = (dir > 0) ? (g_l[j] <= r.sl) : (g_h[j] >= r.sl);
         if(slBroken) { r.state = ST_CANCELLED; r.endBar = j; r.tEnd = g_t[j]; }
      }
      r.watch2 = (Enable2X && r.state == ST_PB_DONE);

      const int idx = AddRec(r);
      g_own[j] = idx;
      g_setups++;
      g_lastValid = idx;
      g_lastChild = -1;
      WriteBuffers(g_set[idx]);

      const double off = (g_atr[j] > 0.0) ? g_atr[j] * 0.3 : 30 * _Point;
      if(dir > 0) BufBuy[j]  = g_l[j] - off;
      else        BufSell[j] = g_h[j] + off;

      SendAlerts("SP2L VALID", g_set[idx], j);
      if(g_set[idx].state == ST_PB_DONE) SendAlerts("LIMIT PLACED", g_set[idx], j);
   }
}

//+------------------------------------------------------------------+
//| Process one closed bar                                           |
//+------------------------------------------------------------------+
void ProcessBar(const int j)
{
   const int n0 = g_cnt;
   for(int i = g_firstActive; i < n0; i++)
   {
      UpdateSetupState(g_set[i], j);
      if(g_set[i].p2hit)
      {
         g_set[i].p2hit = false;
         CreateEntry2(i, j);                      // may resize g_set: no references kept
      }
      if(g_set[i].gapOpen && GapTouched(g_set[i], j))
      {
         g_set[i].gapOpen = false;
         g_set[i].tGapEnd = g_t[j];
         g_set[i].dirty = true;
      }
      if(!IsFinished(g_set[i])) g_set[i].dirty = true;
   }
   while(g_firstActive < g_cnt && IsFinished(g_set[g_firstActive])) g_firstActive++;

   EvaluateSP2L(j);
}

//+------------------------------------------------------------------+
//| Object helpers                                                   |
//+------------------------------------------------------------------+
string ObjName(const SetupRec &r, const string suf)
{
   return PFX + IntegerToString(r.id) + "_" + suf;
}

void PutTwoPoint(SetupRec &r, const string suf, const ENUM_OBJECT type,
                 const datetime t1, const double p1, const datetime t2, const double p2,
                 const color clr, const int width, const ENUM_LINE_STYLE style, const bool fill)
{
   const string nm = ObjName(r, suf);
   if(ObjectFind(0, nm) < 0)
   {
      if(!ObjectCreate(0, nm, type, 0, t1, p1, t2, p2)) return;
      r.objCount++; g_objTotal++;
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      if(type == OBJ_TREND)     ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
      if(type == OBJ_RECTANGLE) { ObjectSetInteger(0, nm, OBJPROP_FILL, fill); ObjectSetInteger(0, nm, OBJPROP_BACK, true); }
   }
   else
   {
      ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
      ObjectSetDouble(0,  nm, OBJPROP_PRICE, 0, p1);
      ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
      ObjectSetDouble(0,  nm, OBJPROP_PRICE, 1, p2);
   }
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, style);
}

void PutText(SetupRec &r, const string suf, const datetime t, const double p, const string txt,
             const color clr, const ENUM_ANCHOR_POINT anc, const int fs, const string tip = "")
{
   const string nm = ObjName(r, suf);
   if(ObjectFind(0, nm) < 0)
   {
      if(!ObjectCreate(0, nm, OBJ_TEXT, 0, t, p)) return;
      r.objCount++; g_objTotal++;
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      ObjectSetString(0, nm, OBJPROP_FONT, "Arial");
   }
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t);
   ObjectSetDouble(0,  nm, OBJPROP_PRICE, 0, p);
   ObjectSetString(0,  nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, anc);
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fs);
   if(tip != "") ObjectSetString(0, nm, OBJPROP_TOOLTIP, tip);
}

//+------------------------------------------------------------------+
//| DrawSetup(): idempotent (creates or updates the setup's objects) |
//+------------------------------------------------------------------+
void DrawSetup(SetupRec &r)
{
   if(r.retired || r.pbBar < 0 || r.pbBar >= g_n) return;
   const bool buy = (r.dir > 0);
   const int  per = PeriodSeconds();
   const datetime lastT = g_t[g_n - 1] + per;
   const double off  = (r.atrPB > 0.0) ? r.atrPB * 0.35 : 30 * _Point;
   const double lblP = buy ? g_h[r.pbBar] + off : g_l[r.pbBar] - off;
   const ENUM_ANCHOR_POINT lblA = buy ? ANCHOR_LOWER : ANCHOR_UPPER;
   const int fs = MathMax(7, DashFontSize - 1);

   if(!r.valid)
   {
      PutTwoPoint(r, "PUSH", OBJ_RECTANGLE, g_t[r.pushStart], r.pushHigh, g_t[r.pushEnd] + per, r.pushLow,
                  ClrInvalid, 1, STYLE_DOT, false);
      PutText(r, "LBL", g_t[r.pbBar], lblP, "x " + r.failCodes, ClrInvalid, lblA, fs,
              "Rejected SP2L (" + r.failCodes + ") " + UTCStr(g_t[r.pbBar]));
      r.dirty = false;
      return;
   }

   const color cd = buy ? ClrBuy : ClrSell;

   if(r.entryNo == 1)
   {
      PutTwoPoint(r, "PUSH", OBJ_RECTANGLE, g_t[r.pushStart], r.pushHigh, g_t[r.pushEnd] + per, r.pushLow,
                  cd, 1, STYLE_DOT, false);
      if(r.hasGap)
      {
         const datetime g1 = g_t[r.gapBarA];
         datetime g2 = g_t[r.gapBarB] + per;
         if(ExtendGapUntilMitigated)
            g2 = r.gapOpen ? lastT : (r.tGapEnd > g1 ? r.tGapEnd : g_t[r.gapBarB] + per);
         PutTwoPoint(r, "GAP", OBJ_RECTANGLE, g1, r.gapHi, g2, r.gapLo, ClrGap, 1, STYLE_SOLID, true);
         PutText(r, "GAPT", g1, r.gapHi, "P-Gap", ClrGap, ANCHOR_LEFT_LOWER, fs);
      }
      if(r.hasSwing && r.breakBar > r.swingBar)
      {
         PutTwoPoint(r, "LVL", OBJ_TREND, g_t[r.swingBar], r.swingLevel, g_t[r.breakBar], r.swingLevel,
                     ClrLevel, 1, STYLE_DASH, false);
         PutText(r, "LVLT", g_t[(r.swingBar + r.breakBar) / 2], r.swingLevel, buy ? "HH" : "LL",
                 ClrLevel, buy ? ANCHOR_LOWER : ANCHOR_UPPER, fs);
      }
   }

   // label with condition ticks
   string lbl;
   if(r.entryNo == 1)
      lbl = "SP2L " + (buy ? "BUY" : "SELL") +
            (UseCondPGap      ? " " + MarkStr(1) + "Gap" : "") +
            (UseCondStructure ? " " + MarkStr(1) + (buy ? "HH" : "LL") : "") +
            (UseCondEMA       ? " " + MarkStr(1) + "EMA" : "");
   else
      lbl = "2X-" + (r.isMicro ? "B " : "A ") + (buy ? "BUY" : "SELL");

   const string tip = StringFormat("%s | bar %s | Entry %s SL %s TP1 %s | %s",
                                   lbl, UTCStr(g_t[r.pbBar]),
                                   DoubleToString(r.entry, _Digits), DoubleToString(r.sl, _Digits),
                                   DoubleToString(r.tp1, _Digits), StateName(r.state));
   PutText(r, "LBL", g_t[r.pbBar], lblP, lbl, cd, lblA, fs, tip);

   if(r.entry > 0.0 && r.sl > 0.0 && r.tp1 > 0.0)
   {
      const datetime t0 = g_t[r.pbBar];
      datetime te = (r.endBar >= 0) ? g_t[r.endBar] + per : lastT;
      if(te <= t0) te = t0 + per;
      PutTwoPoint(r, "ENT", OBJ_TREND, t0, r.entry, te, r.entry, ClrEntry, 1, STYLE_SOLID, false);
      PutTwoPoint(r, "SL",  OBJ_TREND, t0, r.sl,    te, r.sl,    ClrSL,    1, STYLE_SOLID, false);
      PutTwoPoint(r, "TP",  OBJ_TREND, t0, r.tp1,   te, r.tp1,   ClrTP,    1, STYLE_SOLID, false);
      PutText(r, "ENTT", te, r.entry, "Entry " + DoubleToString(r.entry, _Digits), ClrEntry, ANCHOR_LEFT, fs);
      PutText(r, "SLT",  te, r.sl,    "SL "    + DoubleToString(r.sl, _Digits),    ClrSL,    ANCHOR_LEFT, fs);
      PutText(r, "TPT",  te, r.tp1,   "TP1 "   + DoubleToString(r.tp1, _Digits),   ClrTP,    ANCHOR_LEFT, fs);
   }
   r.dirty = false;
}

void DeleteSetupObjects(SetupRec &r)
{
   for(int k = 0; k < ArraySize(g_suf); k++)
      ObjectDelete(0, ObjName(r, g_suf[k]));
   g_objTotal -= r.objCount;
   if(g_objTotal < 0) g_objTotal = 0;
   r.objCount = 0;
   r.retired  = true;
}

void TrimObjects()
{
   while(g_objTotal > MaxObjectsKept && g_oldest < g_cnt - 1)
   {
      DeleteSetupObjects(g_set[g_oldest]);
      g_oldest++;
   }
}

// full = history rebuild: draw only as many recent setups as the object budget allows
void DrawDirty(const bool full)
{
   if(full)
   {
      int budget = MaxObjectsKept;
      int start  = g_cnt;
      while(start > 0)
      {
         const int cost = g_set[start - 1].valid ? 11 : 2;
         if(budget < cost) break;
         budget -= cost;
         start--;
      }
      for(int i = 0; i < start; i++) g_set[i].retired = true;
      g_oldest = start;
      for(int i = start; i < g_cnt; i++) DrawSetup(g_set[i]);
   }
   else
   {
      for(int i = g_oldest; i < g_cnt; i++)
         if(g_set[i].dirty && !g_set[i].retired) DrawSetup(g_set[i]);
   }
   TrimObjects();
}

//+------------------------------------------------------------------+
//| Dashboard                                                        |
//+------------------------------------------------------------------+
void DB_Put(const int idx, const string text, const color clr)
{
   const string nm = PFX + "DB_" + IntegerToString(idx);
   if(ObjectFind(0, nm) < 0)
   {
      if(!ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0)) return;
      const bool right = (DashCorner == CORNER_RIGHT_UPPER || DashCorner == CORNER_RIGHT_LOWER);
      const bool lower = (DashCorner == CORNER_LEFT_LOWER  || DashCorner == CORNER_RIGHT_LOWER);
      ENUM_ANCHOR_POINT a;
      if(right) a = lower ? ANCHOR_RIGHT_LOWER : ANCHOR_RIGHT_UPPER;
      else      a = lower ? ANCHOR_LEFT_LOWER  : ANCHOR_LEFT_UPPER;
      const int lh = DashFontSize + 6;
      const int y  = lower ? DashY + (DB_ROWS - 1 - idx) * lh : DashY + idx * lh;
      ObjectSetInteger(0, nm, OBJPROP_CORNER, DashCorner);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, a);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, DashX);
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, DashFontSize);
   }
   if(ObjectGetString(0, nm, OBJPROP_TEXT) != text) ObjectSetString(0, nm, OBJPROP_TEXT, text);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
}

void UpdateDashTime()
{
   if(!ShowDashboard) return;
   DB_Put(14, "UTC now : " + TimeToString(ToUTC(TimeCurrent()), TIME_DATE | TIME_SECONDS) + " UTC", ClrDashText);
}

void UpdateDashboard()
{
   if(!ShowDashboard) return;
   DB_Put(0, "SP2L  " + _Symbol + " " + TFName(), ClrDashText);

   int m[7];
   for(int k = 0; k < 7; k++) m[k] = 3;
   string stateTxt = "no setup", entTxt = "-", slTxt = "-", tpTxt = "-", rrTxt = "-", hhll = "HH/LL";
   string x2Txt = "2X     : -";

   if(g_lastValid >= 0)
   {
      SetupRec L = g_set[g_lastValid];
      hhll = (L.dir > 0) ? "HH" : "LL";
      m[0] = 1;
      m[1] = UseCondPGap      ? 1 : 3;
      m[2] = UseCondStructure ? 1 : 3;
      m[3] = UseCondEMA       ? 1 : 3;
      m[4] = 1;
      if(L.state == ST_PB_DONE)                                   m[5] = 2;
      else if(L.fillBar >= 0)                                     m[5] = 1;
      else if(L.state == ST_EXPIRED || L.state == ST_CANCELLED)   m[5] = 0;
      if(L.state == ST_TP1_HIT)      m[6] = 1;
      else if(L.state == ST_SL_HIT)  m[6] = 0;
      else if(L.state == ST_FILLED)  m[6] = 2;

      stateTxt = (L.dir > 0 ? "BUY  " : "SELL ") + StateName(L.state);
      entTxt = DoubleToString(L.entry, _Digits);
      slTxt  = DoubleToString(L.sl, _Digits);
      tpTxt  = DoubleToString(L.tp1, _Digits);
      const double risk = (L.dir > 0) ? L.entry - L.sl : L.sl - L.entry;
      const double rew  = (L.dir > 0) ? L.tp1 - L.entry : L.entry - L.tp1;
      if(risk > 0.0) rrTxt = DoubleToString(rew / risk, 2);
      if(g_lastChild >= 0)
         x2Txt = "2X     : " + (g_set[g_lastChild].isMicro ? "B " : "A ") + StateName(g_set[g_lastChild].state);
   }

   DB_Put(1, "SP2L    " + MarkStr(m[0]), MarkClr(m[0]));
   DB_Put(2, "P-Gap   " + MarkStr(m[1]), MarkClr(m[1]));
   DB_Put(3, hhll + "     " + MarkStr(m[2]), MarkClr(m[2]));
   DB_Put(4, "EMA" + IntegerToString(EMAPeriod) + "  " + MarkStr(m[3]), MarkClr(m[3]));
   DB_Put(5, "PB      " + MarkStr(m[4]), MarkClr(m[4]));
   DB_Put(6, "ENTRY   " + MarkStr(m[5]), MarkClr(m[5]));
   DB_Put(7, "TP1     " + MarkStr(m[6]), MarkClr(m[6]));
   DB_Put(8,  "State  : " + stateTxt, ClrDashText);
   DB_Put(9,  "Entry  : " + entTxt, ClrDashText);
   DB_Put(10, "SL     : " + slTxt, ClrDashText);
   DB_Put(11, "TP1    : " + tpTxt, ClrDashText);
   DB_Put(12, "RR     : " + rrTxt, ClrDashText);
   DB_Put(13, x2Txt, ClrDashText);
   UpdateDashTime();
   const int done = g_tp + g_sl;
   const string wr = (done > 0) ? DoubleToString(100.0 * g_tp / done, 1) + "%" : "n/a";
   DB_Put(15, StringFormat("TP1 %d | SL %d | Win %s", g_tp, g_sl, wr), ClrDashText);
   DB_Put(16, StringFormat("Setups %d | Fills %d", g_setups, g_fills), ClrDashText);
}

//+------------------------------------------------------------------+
//| Reset everything (full recalculation)                            |
//+------------------------------------------------------------------+
void ResetState()
{
   ObjectsDeleteAll(0, PFX);
   ArrayResize(g_set, 0);
   g_cnt = 0; g_firstActive = 0; g_oldest = 0; g_objTotal = 0;
   g_tp = 0; g_sl = 0; g_fills = 0; g_setups = 0;
   g_lastValid = -1; g_lastChild = -1;
   ArrayInitialize(BufBuy, 0.0);   ArrayInitialize(BufSell, 0.0);
   ArrayInitialize(BufFill, 0.0);  ArrayInitialize(BufFillClr, 0.0);
   ArrayInitialize(BufEntry, 0.0); ArrayInitialize(BufSL, 0.0);
   ArrayInitialize(BufTP1, 0.0);   ArrayInitialize(BufState, 0.0);
   ArrayInitialize(BufDir, 0.0);
   ArrayResize(g_own, g_n);
   ArrayInitialize(g_own, -1);
}

//+------------------------------------------------------------------+
//| Indicator initialisation                                         |
//+------------------------------------------------------------------+
int OnInit()
{
   if(MinPushCandles < 2 || MaxPushCandles < MinPushCandles || SwingStrength < 1 ||
      EMAPeriod < 2 || ATRPeriod < 1 || SlopeBars < 1 || LimitExpiryBars < 1)
   {
      Print("SP2L: invalid input parameters.");
      return INIT_PARAMETERS_INCORRECT;
   }

   SetIndexBuffer(0, BufEMA,     INDICATOR_DATA);
   SetIndexBuffer(1, BufBuy,     INDICATOR_DATA);
   SetIndexBuffer(2, BufSell,    INDICATOR_DATA);
   SetIndexBuffer(3, BufFill,    INDICATOR_DATA);
   SetIndexBuffer(4, BufFillClr, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(5, BufEntry,   INDICATOR_CALCULATIONS);
   SetIndexBuffer(6, BufSL,      INDICATOR_CALCULATIONS);
   SetIndexBuffer(7, BufTP1,     INDICATOR_CALCULATIONS);
   SetIndexBuffer(8, BufState,   INDICATOR_CALCULATIONS);
   SetIndexBuffer(9, BufDir,     INDICATOR_CALCULATIONS);

   ArraySetAsSeries(BufEMA, false);   ArraySetAsSeries(BufBuy, false);
   ArraySetAsSeries(BufSell, false);  ArraySetAsSeries(BufFill, false);
   ArraySetAsSeries(BufFillClr, false); ArraySetAsSeries(BufEntry, false);
   ArraySetAsSeries(BufSL, false);    ArraySetAsSeries(BufTP1, false);
   ArraySetAsSeries(BufState, false); ArraySetAsSeries(BufDir, false);

   PlotIndexSetInteger(1, PLOT_ARROW, 233);     // up arrow
   PlotIndexSetInteger(2, PLOT_ARROW, 234);     // down arrow
   PlotIndexSetInteger(3, PLOT_ARROW, 159);     // dot
   for(int p = 0; p < 4; p++) PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, 0.0);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, ClrEMA);
   PlotIndexSetInteger(1, PLOT_LINE_COLOR, ClrBuy);
   PlotIndexSetInteger(2, PLOT_LINE_COLOR, ClrSell);
   PlotIndexSetInteger(3, PLOT_COLOR_INDEXES, 2);
   PlotIndexSetInteger(3, PLOT_LINE_COLOR, 0, ClrBuy);
   PlotIndexSetInteger(3, PLOT_LINE_COLOR, 1, ClrSell);
   PlotIndexSetString(0, PLOT_LABEL, "EMA" + IntegerToString(EMAPeriod));
   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, EMAPeriod);

   hEMA = iMA(_Symbol, _Period, EMAPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(hEMA == INVALID_HANDLE)
   {
      Print("SP2L: failed to create iMA handle, error ", GetLastError());
      return INIT_FAILED;
   }
   hATR = iATR(_Symbol, _Period, ATRPeriod);
   if(hATR == INVALID_HANDLE)
   {
      Print("SP2L: failed to create iATR handle, error ", GetLastError());
      return INIT_FAILED;
   }

   IndicatorSetString(INDICATOR_SHORTNAME, "SP2L");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   g_lastProcessed = -1;
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, PFX);
   if(hEMA != INVALID_HANDLE) { IndicatorRelease(hEMA); hEMA = INVALID_HANDLE; }
   if(hATR != INVALID_HANDLE) { IndicatorRelease(hATR); hATR = INVALID_HANDLE; }
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Keep the EMA plot alive on the forming bar (display only)        |
//+------------------------------------------------------------------+
void UpdateEMATail(const int rates_total)
{
   double tmp[];
   ArraySetAsSeries(tmp, false);
   if(CopyBuffer(hEMA, 0, 0, 2, tmp) == 2 && rates_total >= 2)
   {
      BufEMA[rates_total - 2] = tmp[0];
      BufEMA[rates_total - 1] = tmp[1];
   }
}

//+------------------------------------------------------------------+
//| Main calculation                                                 |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   const int warm = MathMax(EMAPeriod, ATRPeriod) + SwingLookback + 2 * SwingStrength + SlopeBars + 10;
   if(rates_total < warm + 5) return 0;
   if(BarsCalculated(hEMA) <= 0 || BarsCalculated(hATR) <= 0) return prev_calculated;

   const int lastClosed = rates_total - 2;                       // never use rates_total-1 (forming)
   const bool full = (prev_calculated == 0 || prev_calculated > rates_total ||
                      g_lastProcessed < 0 || g_lastProcessed > lastClosed);

   if(!full && lastClosed <= g_lastProcessed)
   {
      UpdateEMATail(rates_total);                                // no new closed bar
      UpdateDashTime();
      return rates_total;
   }

   ArraySetAsSeries(time, false);  ArraySetAsSeries(open, false);
   ArraySetAsSeries(high, false);  ArraySetAsSeries(low, false);
   ArraySetAsSeries(close, false);

   g_n = rates_total;
   ArrayCopy(g_t, time);
   ArrayCopy(g_o, open);
   ArrayCopy(g_h, high);
   ArrayCopy(g_l, low);
   ArrayCopy(g_c, close);
   ArraySetAsSeries(g_ema, false);
   ArraySetAsSeries(g_atr, false);
   if(CopyBuffer(hEMA, 0, 0, rates_total, g_ema) < rates_total) return 0;
   if(CopyBuffer(hATR, 0, 0, rates_total, g_atr) < rates_total) return 0;
   ArrayCopy(BufEMA, g_ema, 0, 0, rates_total);

   int first;
   if(full)
   {
      ResetState();
      first = MathMax(warm, rates_total - 1 - MaxBarsBack);
   }
   else
   {
      first = g_lastProcessed + 1;
      const int old = ArraySize(g_own);
      ArrayResize(g_own, rates_total);
      for(int k = old; k < rates_total; k++) g_own[k] = -1;
      for(int k = first; k < rates_total; k++)                   // clear slots of new bars
      {
         BufBuy[k] = 0.0; BufSell[k] = 0.0; BufFill[k] = 0.0; BufFillClr[k] = 0.0;
         BufEntry[k] = 0.0; BufSL[k] = 0.0; BufTP1[k] = 0.0; BufState[k] = 0.0; BufDir[k] = 0.0;
      }
   }

   g_liveMode = !full;                                           // alerts only in live (incremental) mode
   for(int j = first; j <= lastClosed; j++)
   {
      g_alertNow = (g_liveMode && j >= rates_total - 2);
      ProcessBar(j);
      g_lastProcessed = j;
   }
   g_alertNow = false;
   if(first > lastClosed) g_lastProcessed = lastClosed;

   DrawDirty(full);
   UpdateDashboard();
   ChartRedraw();
   return rates_total;
}
//+------------------------------------------------------------------+
