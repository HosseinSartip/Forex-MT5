//+------------------------------------------------------------------+
//| KeyLevels_ICT.mq5                                                |
//| PWH/PWL, PDH/PDL, Asia, London, NY pre-market, prev NY close,    |
//| NY-open vline, first NY-session FVG on M1.                       |
//| MQL5 only. No DLL, no WebRequest, no TimeLocal()/TimeGMT().      |
//+------------------------------------------------------------------+
#property copyright   "KeyLevels_ICT"
#property version     "1.00"
#property description "Key levels + NY open + first NY M1 FVG (objects only)"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--- enums -----------------------------------------------------------
enum ENUM_DAY_DEFINITION { SERVER_DAY = 0,            // Server day 00:00-24:00
                           NY_17_00   = 1 };          // 17:00 NY to 17:00 NY
enum ENUM_EXT_MODE       { SEGMENT_TO_END_OF_DAY = 0, // Segment to end of day
                           RAY_RIGHT             = 1 };// Ray to the right
enum ENUM_NY_CLOSE       { NYCLOSE_16_00 = 0,         // 16:00 NY
                           NYCLOSE_17_00 = 1 };       // 17:00 NY
enum ENUM_LABEL_POS      { LABEL_AT_START = 0,        // At line start
                           LABEL_AT_END   = 1 };      // At line end / last bar
enum ENUM_SESS_FROM      { FROM_SESSION_START = 0,    // Session lines start at session start
                           FROM_DAY_START     = 1 };  // Session lines start at day start
enum ENUM_MIT_MODE       { MIT_WICK = 0,              // Wick fully crosses the gap
                           MIT_CLOSE = 1 };           // Candle closes beyond the far edge
enum ENUM_FVG_EXT        { FVG_TO_NY_SESSION_END = 0, // Extend to NY session end
                           FVG_TO_END_OF_DAY     = 1 };// Extend to end of day frame

//--- inputs ----------------------------------------------------------
input group "General"
input int                 LookbackDays          = 5;                   // Trading days to draw (1..60)
input int                 ServerUTCOffsetHours  = 0;                   // Server time = UTC + this (UNVERIFIED, fixed offset)
input ENUM_DAY_DEFINITION DayDefinition         = SERVER_DAY;          // Day definition for PDH/PDL and day frames
input ENUM_EXT_MODE       ExtensionMode         = SEGMENT_TO_END_OF_DAY;// Line extension mode
input bool                RayRightAllDays       = false;               // RAY_RIGHT also on historical days
input ENUM_SESS_FROM      SessionLineFrom       = FROM_SESSION_START;  // Where session lines start
input ENUM_LINE_STYLE     DevelopingStyle       = STYLE_DOT;           // Style while a session is still forming
input bool                UpdateOnEveryTick     = true;                // Refresh live frames on each tick
input string              InstanceTag           = "";                  // Needed only for 2+ instances on one chart
input bool                DebugMode             = false;               // Print UTC/NY/server times and levels

input group "Sessions (HH:MM). Asia/London = UTC, NY items = America/New_York"
input string              AsiaStartUTC          = "00:00";
input string              AsiaEndUTC            = "08:00";
input string              LondonStartUTC        = "08:00";
input string              LondonEndUTC          = "16:00";
input string              NYPreStartNY          = "04:00";
input string              NYPreEndNY            = "09:30";
input string              NYOpenNY              = "09:30";             // NY open (vline, FVG window start)
input string              NYSessionEndNY        = "16:00";             // Used to extend the FVG box
input ENUM_NY_CLOSE       NYCloseMode           = NYCLOSE_16_00;       // Prev-day NY close definition

input group "Previous Week H/L (PWH/PWL)"
input bool                ShowPW  = true;
input color               ColorPWH= clrDarkOrange;
input color               ColorPWL= clrDarkOrange;
input ENUM_LINE_STYLE     StylePW = STYLE_SOLID;
input int                 WidthPW = 2;

input group "Previous Day H/L (PDH/PDL)"
input bool                ShowPD  = true;
input color               ColorPDH= clrRoyalBlue;
input color               ColorPDL= clrRoyalBlue;
input ENUM_LINE_STYLE     StylePD = STYLE_SOLID;
input int                 WidthPD = 2;
input bool                IgnoreWeekendD1Bars = true;                  // Skip Sat/Sun D1 bars (SERVER_DAY mode)

input group "Asia H/L"
input bool                ShowAsia  = true;
input color               ColorAsiaH= clrMediumPurple;
input color               ColorAsiaL= clrMediumPurple;
input ENUM_LINE_STYLE     StyleAsia = STYLE_SOLID;
input int                 WidthAsia = 1;

input group "London H/L"
input bool                ShowLondon  = true;
input color               ColorLondonH= clrCrimson;
input color               ColorLondonL= clrCrimson;
input ENUM_LINE_STYLE     StyleLondon = STYLE_SOLID;
input int                 WidthLondon = 1;

input group "NY Pre-market H/L"
input bool                ShowPre  = true;
input color               ColorPreH= clrTeal;
input color               ColorPreL= clrTeal;
input ENUM_LINE_STYLE     StylePre = STYLE_SOLID;
input int                 WidthPre = 1;

input group "Previous day NY close"
input bool                ShowNYClose  = true;
input color               ColorNYClose = clrGray;
input ENUM_LINE_STYLE     StyleNYClose = STYLE_DASH;
input int                 WidthNYClose = 1;

input group "NY open vertical line"
input bool                ShowNYOpen   = true;
input color               ColorNYOpen  = clrGold;
input ENUM_LINE_STYLE     StyleNYOpen  = STYLE_DASH;
input int                 WidthNYOpen  = 1;

input group "First NY FVG (M1)"
input bool                ShowFVG               = true;
input color               ColorFVGBull          = clrMediumSeaGreen;
input color               ColorFVGBear          = clrIndianRed;
input bool                FVGFill               = true;                // false = outline only
input string              FVGSearchEndNY        = "16:00";             // Search window end (NY)
input int                 MaxMinutesAfterOpen   = 0;                   // 0 = no limit (limits c3 close time)
input int                 MinFVGSizePoints      = 0;                   // Minimum gap, in _Point
input bool                StrictMinuteContinuity= false;               // true: c1,c2,c3 must be exactly 60s apart
input ENUM_FVG_EXT        FVGExtendTo           = FVG_TO_NY_SESSION_END;
input bool                StopAtMitigation      = false;               // End the box at full mitigation
input ENUM_MIT_MODE       MitigationMode        = MIT_WICK;

input group "Labels"
input bool                ShowLabels            = true;
input int                 LabelFontSize         = 8;
input string              LabelFont             = "Arial";
input ENUM_LABEL_POS      LabelPosition         = LABEL_AT_START;

//--- types -----------------------------------------------------------
struct SStyle { bool show; color clrH; color clrL; ENUM_LINE_STYLE style; int width; };
struct SFrame { datetime start; datetime end; datetime repSrv; string stamp; };
struct SFVG   { bool bull; datetime t1; double top; double bot; int idx3; };

//--- globals (per indicator instance) --------------------------------
string   g_prefix = "";
bool     g_initOk = false, g_dirty = true, g_retry = false, g_fullPass = false, g_changed = false;
bool     g_warnM1 = false, g_warnD1 = false;
ulong    g_lastTry = 0;
int      g_retryCount = 0, g_lookback = 5;
datetime g_lastBar = 0, g_curFrameStart = 0;

int      g_asiaS, g_asiaE, g_lonS, g_lonE, g_preS, g_preE, g_nyOpenMin, g_fvgEndMin, g_nySessEndMin;

int      g_dstYear = -1;
datetime g_dstStart = 0, g_dstEnd = 0;

MqlRates g_m1[]; int g_m1n = 0;
MqlRates g_d1[]; int g_d1n = 0;
SFrame   g_frames[]; int g_nFrames = 0;
string   g_touched[];
SStyle   g_stPW, g_stPD, g_stAsia, g_stLon, g_stPre, g_stNYC;

//+------------------------------------------------------------------+
//| Parsing helpers                                                  |
//+------------------------------------------------------------------+
bool AllDigits12(const string s)
{
   int n = StringLen(s);
   if(n < 1 || n > 2) return false;
   for(int i = 0; i < n; i++)
   {
      ushort c = StringGetCharacter(s, i);
      if(c < '0' || c > '9') return false;
   }
   return true;
}

bool ParseHHMM(const string src, int &minutes)
{
   string t = src;
   StringTrimLeft(t); StringTrimRight(t);
   string p[];
   if(StringSplit(t, ':', p) != 2) return false;
   if(!AllDigits12(p[0]) || !AllDigits12(p[1])) return false;
   int h = (int)StringToInteger(p[0]);
   int m = (int)StringToInteger(p[1]);
   if(h < 0 || h > 24 || m < 0 || m > 59 || (h == 24 && m != 0)) return false;
   minutes = h * 60 + m;
   return true;
}

//+------------------------------------------------------------------+
//| Time conversion (no PC clock). Server -> UTC -> New York         |
//+------------------------------------------------------------------+
datetime FloorDay(const datetime t) { return (datetime)(((long)t / 86400) * 86400); }
datetime ServerToUTC(const datetime t) { return (datetime)((long)t - (long)ServerUTCOffsetHours * 3600); }
datetime UTCToServer(const datetime t) { return (datetime)((long)t + (long)ServerUTCOffsetHours * 3600); }

// n-th Sunday of a month, 00:00 (calendar arithmetic only)
datetime NthSundayOfMonth(const int year, const int month, const int n)
{
   MqlDateTime d;
   d.year = year; d.mon = month; d.day = 1; d.hour = 0; d.min = 0; d.sec = 0;
   d.day_of_week = 0; d.day_of_year = 0;
   MqlDateTime w;
   TimeToStruct(StructToTime(d), w);
   d.day = 1 + (7 - w.day_of_week) % 7 + (n - 1) * 7;
   return StructToTime(d);
}

// US rules (2007+): DST starts 2nd Sun of March 02:00 EST (=07:00 UTC),
// ends 1st Sun of November 02:00 EDT (=06:00 UTC). Input is UTC.
bool IsUSDST(const datetime utc)
{
   MqlDateTime d; TimeToStruct(utc, d);
   if(d.year != g_dstYear)
   {
      g_dstYear  = d.year;
      g_dstStart = (datetime)((long)NthSundayOfMonth(d.year, 3, 2) + 7 * 3600);
      g_dstEnd   = (datetime)((long)NthSundayOfMonth(d.year, 11, 1) + 6 * 3600);
   }
   return (utc >= g_dstStart && utc < g_dstEnd);
}

datetime UTCToNY(const datetime utc)
{
   return (datetime)((long)utc + (IsUSDST(utc) ? -4 : -5) * 3600);
}

// NY local -> UTC. Ambiguous hour (fall back): first occurrence (EDT).
// Non-existent hour (spring forward gap): read with the EST offset (-> 03:xx EDT).
datetime NYToUTC(const datetime ny)
{
   datetime uEDT = (datetime)((long)ny + 4 * 3600);
   if(IsUSDST(uEDT)) return uEDT;
   return (datetime)((long)ny + 5 * 3600);
}

datetime NYToServer(const datetime ny) { return UTCToServer(NYToUTC(ny)); }

//+------------------------------------------------------------------+
//| Misc helpers                                                     |
//+------------------------------------------------------------------+
string Stamp(const datetime t)
{
   MqlDateTime d; TimeToStruct(t, d);
   return StringFormat("%02d%02d%02d%02d%02d", d.year % 100, d.mon, d.day, d.hour, d.min);
}

string TS(const datetime srv)
{
   datetime u = ServerToUTC(srv), n = UTCToNY(u);
   return StringFormat("srv=%s utc=%s ny=%s",
                       TimeToString(srv, TIME_DATE | TIME_MINUTES),
                       TimeToString(u,   TIME_DATE | TIME_MINUTES),
                       TimeToString(n,   TIME_DATE | TIME_MINUTES));
}

bool Dbg() { return (DebugMode && g_fullPass); }

string ObjName(const string key, const string stamp)
{
   string n = g_prefix + key + "_" + stamp;
   if(StringLen(n) > 61) n = StringSubstr(n, 0, 61);
   return n;
}

void Touch(const string name)
{
   if(!g_fullPass) return;
   int n = ArraySize(g_touched);
   ArrayResize(g_touched, n + 1, 64);
   g_touched[n] = name;
}

bool PriceDiff(const double a, const double b) { return MathAbs(a - b) > _Point * 0.01; }

void InitStyle(SStyle &s, const bool show, const color ch, const color cl,
               const ENUM_LINE_STYLE st, const int w)
{ s.show = show; s.clrH = ch; s.clrL = cl; s.style = st; s.width = w; }

void WarnThrottled(const string msg)
{
   if(g_retryCount % 30 == 0) Print("[KL] WARNING: ", msg);
   g_retryCount++;
}

//+------------------------------------------------------------------+
//| M1 / D1 cache access                                             |
//+------------------------------------------------------------------+
int LowerBoundM1(const datetime t) // first index with time >= t
{
   int lo = 0, hi = g_m1n;
   while(lo < hi)
   {
      int mid = (lo + hi) / 2;
      if(g_m1[mid].time < t) lo = mid + 1; else hi = mid;
   }
   return lo;
}

bool RangeHL(const datetime s, const datetime e, double &hi, double &lo)
{
   int i = LowerBoundM1(s);
   bool found = false;
   hi = -DBL_MAX; lo = DBL_MAX;
   for(; i < g_m1n && g_m1[i].time < e; i++)
   {
      if(g_m1[i].high > hi) hi = g_m1[i].high;
      if(g_m1[i].low  < lo) lo = g_m1[i].low;
      found = true;
   }
   return found;
}

void CheckCoverage(const string tag, const ENUM_TIMEFRAMES tf, const datetime hardNeed,
                   const datetime softNeed, const datetime got, bool &warned)
{
   long first = 0;
   datetime avail = SeriesInfoInteger(_Symbol, tf, SERIES_FIRSTDATE, first) ? (datetime)first : got;
   if(warned) return;
   if(avail > hardNeed)
   { PrintFormat("[KL] WARNING: %s history starts %s, but the lookback needs data from %s. Oldest days will be incomplete.",
                 tag, TimeToString(avail), TimeToString(hardNeed)); warned = true; }
   else if(avail > softNeed)
   { PrintFormat("[KL] NOTE: %s history starts %s (preferred margin %s). Previous-day/close levels of the oldest days may be missing.",
                 tag, TimeToString(avail), TimeToString(softNeed)); warned = true; }
}

bool LoadM1(const datetime from, const datetime now, const datetime oldestStart)
{
   if(!(bool)SeriesInfoInteger(_Symbol, PERIOD_M1, SERIES_SYNCHRONIZED))
   { WarnThrottled("M1 series not synchronized yet; retrying."); return false; }
   ArraySetAsSeries(g_m1, false);                 // index 0 = oldest
   ResetLastError();
   int n = CopyRates(_Symbol, PERIOD_M1, from, now, g_m1);
   if(n <= 0)
   { g_m1n = 0; WarnThrottled(StringFormat("CopyRates(M1) returned %d (err %d); retrying.", n, GetLastError())); return false; }
   g_m1n = n;
   CheckCoverage("M1", PERIOD_M1, oldestStart, from, g_m1[0].time, g_warnM1);
   return true;
}

bool LoadD1(const datetime from, const datetime now, const datetime oldestStart)
{
   if(!(bool)SeriesInfoInteger(_Symbol, PERIOD_D1, SERIES_SYNCHRONIZED))
   { WarnThrottled("D1 series not synchronized yet; retrying."); return false; }
   ArraySetAsSeries(g_d1, false);
   ResetLastError();
   int n = CopyRates(_Symbol, PERIOD_D1, from, now, g_d1);
   if(n <= 0)
   { g_d1n = 0; WarnThrottled(StringFormat("CopyRates(D1) returned %d (err %d); retrying.", n, GetLastError())); return false; }
   g_d1n = n;
   CheckCoverage("D1", PERIOD_D1, (datetime)((long)oldestStart - 14 * 86400), from, g_d1[0].time, g_warnD1);
   return true;
}

//+------------------------------------------------------------------+
//| Day frames                                                       |
//| SERVER_DAY: [00:00,24:00) server. NY_17_00: [17:00 NY, 17:00 NY).|
//+------------------------------------------------------------------+
datetime CurrentFrameStart(const datetime now)
{
   if(DayDefinition == SERVER_DAY) return FloorDay(now);
   datetime nyNow = UTCToNY(ServerToUTC(now));
   datetime cand  = (datetime)((long)FloorDay(nyNow) + 17 * 3600);
   if(nyNow < cand) cand = (datetime)((long)cand - 86400);
   return UTCToServer(NYToUTC(cand));
}

// frame k days before the frame that starts at curStart; dow = weekday of the frame's representative date
void FrameByOffset(const datetime curStart, const int k, datetime &s, datetime &e, int &dow)
{
   MqlDateTime d;
   if(DayDefinition == SERVER_DAY)
   {
      s = (datetime)((long)curStart - (long)k * 86400);
      e = (datetime)((long)s + 86400);
      TimeToStruct(s, d); dow = d.day_of_week;
      return;
   }
   datetime nyCur = UTCToNY(ServerToUTC(curStart));            // exactly 17:00 local
   datetime ns = (datetime)((long)nyCur - (long)k * 86400);
   datetime ne = (datetime)((long)ns + 86400);
   s = UTCToServer(NYToUTC(ns));
   e = UTCToServer(NYToUTC(ne));
   TimeToStruct(ne, d); dow = d.day_of_week;                   // frame is named after the NY date it ends on
}

// end of the frame that contains instant (t-1s)
datetime FrameEndContaining(const datetime t)
{
   datetime x = (datetime)((long)t - 1);
   if(DayDefinition == SERVER_DAY) return (datetime)((((long)x / 86400) + 1) * 86400);
   datetime xl = UTCToNY(ServerToUTC(x));
   datetime c  = (datetime)((long)FloorDay(xl) + 17 * 3600);
   if(xl >= c) c = (datetime)((long)c + 86400);
   return UTCToServer(NYToUTC(c));
}

void BuildFrames(const datetime now)
{
   ArrayResize(g_frames, 0); g_nFrames = 0;
   datetime cur = CurrentFrameStart(now);
   int maxScan = g_lookback * 3 + 14;
   for(int k = 0; k < maxScan && g_nFrames < g_lookback; k++)
   {
      datetime s, e; int dow;
      FrameByOffset(cur, k, s, e, dow);
      if(dow < 1 || dow > 5) continue;                         // Mon-Fri frames only
      SFrame f;
      f.start  = s; f.end = e;
      f.repSrv = (DayDefinition == SERVER_DAY) ? FloorDay(s) : FloorDay((datetime)((long)e - 1));
      f.stamp  = Stamp(s);
      ArrayResize(g_frames, g_nFrames + 1);
      g_frames[g_nFrames] = f;
      g_nFrames++;
   }
}

//+------------------------------------------------------------------+
//| Session boundaries: first session start >= frame start.          |
//| ny=false: UTC clock, ny=true: America/New_York clock (DST-aware).|
//| end <= start means the session crosses midnight (+24h).          |
//+------------------------------------------------------------------+
void SessionBounds(const SFrame &f, const bool ny, const int startMin, const int endMin,
                   datetime &s, datetime &e)
{
   int dur = endMin - startMin;
   if(dur <= 0) dur += 1440;
   datetime fsU = ServerToUTC(f.start);
   datetime sU, eU;
   if(ny)
   {
      datetime base = FloorDay(UTCToNY(fsU));
      datetime sL   = (datetime)((long)base + startMin * 60);
      sU = NYToUTC(sL);
      if(sU < fsU) { sL = (datetime)((long)sL + 86400); sU = NYToUTC(sL); }
      eU = NYToUTC((datetime)((long)sL + dur * 60));           // duration on the local clock
   }
   else
   {
      sU = (datetime)((long)FloorDay(fsU) + startMin * 60);
      if(sU < fsU) sU = (datetime)((long)sU + 86400);
      eU = (datetime)((long)sU + dur * 60);
   }
   s = UTCToServer(sU); e = UTCToServer(eU);
}

datetime NYClockInFrame(const SFrame &f, const int minOfDay)
{
   datetime s, e;
   SessionBounds(f, true, minOfDay, minOfDay + 1, s, e);
   return s;
}

//+------------------------------------------------------------------+
//| Level calculations                                               |
//+------------------------------------------------------------------+
// (2) PDH/PDL. SERVER_DAY: previous existing D1 bar. NY_17_00: from M1 over the previous non-empty frame.
bool CalcPrevDay(const SFrame &f, double &hi, double &lo)
{
   if(DayDefinition == SERVER_DAY)
   {
      for(int j = g_d1n - 1; j >= 0; j--)
      {
         if(g_d1[j].time >= f.start) continue;
         if(IgnoreWeekendD1Bars)
         { MqlDateTime d; TimeToStruct(g_d1[j].time, d); if(d.day_of_week == 0 || d.day_of_week == 6) continue; }
         hi = g_d1[j].high; lo = g_d1[j].low;
         return true;
      }
      return false;
   }
   for(int k = 1; k <= 8; k++)
   {
      datetime s, e; int dow;
      FrameByOffset(f.start, k, s, e, dow);
      if(RangeHL(s, e, hi, lo)) return true;
   }
   return false;
}

// (1) PWH/PWL from D1 bars, Mon 00:00 .. Sat 00:00 server time of the last completed week with data.
bool CalcPrevWeek(const SFrame &f, double &hi, double &lo)
{
   MqlDateTime d; TimeToStruct(f.repSrv, d);
   long thisMon = (long)f.repSrv - (long)((d.day_of_week + 6) % 7) * 86400;
   for(int w = 1; w <= 4; w++)
   {
      datetime ws = (datetime)(thisMon - (long)w * 7 * 86400);
      datetime we = (datetime)((long)ws + 5 * 86400);
      bool found = false; double h = -DBL_MAX, l = DBL_MAX;
      for(int j = 0; j < g_d1n; j++)
      {
         if(g_d1[j].time < ws) continue;
         if(g_d1[j].time >= we) break;
         if(g_d1[j].high > h) h = g_d1[j].high;
         if(g_d1[j].low  < l) l = g_d1[j].low;
         found = true;
      }
      if(found) { hi = h; lo = l; return true; }
   }
   return false;
}

// (6) Close of the last M1 bar before 16:00/17:00 NY on the previous trading day (skips Sat/Sun/holidays).
bool CalcPrevNYClose(const SFrame &f, double &price)
{
   datetime openS  = NYClockInFrame(f, g_nyOpenMin);
   datetime nyDate = FloorDay(UTCToNY(ServerToUTC(openS)));
   int cutMin = (NYCloseMode == NYCLOSE_16_00) ? 960 : 1020;
   for(int k = 1; k <= 7; k++)
   {
      datetime dL = (datetime)((long)nyDate - (long)k * 86400);
      MqlDateTime w; TimeToStruct(dL, w);
      if(w.day_of_week == 0 || w.day_of_week == 6) continue;
      datetime cutS = NYToServer((datetime)((long)dL + cutMin * 60));
      datetime dayS = NYToServer(dL);
      int idx = LowerBoundM1(cutS) - 1;                        // last bar with open time < cutoff
      if(idx >= 0 && g_m1[idx].time >= dayS) { price = g_m1[idx].close; return true; }
   }
   return false;
}

//+------------------------------------------------------------------+
//| Object upsert helpers (create once, ObjectMove only on change)   |
//+------------------------------------------------------------------+
void UpsertTrend(const string nm, const datetime t1, const double p1, const datetime t2, const double p2,
                 const bool ray, const color clr, const ENUM_LINE_STYLE sty, const int w, const string tip)
{
   if(ObjectFind(0, nm) < 0)
   {
      if(!ObjectCreate(0, nm, OBJ_TREND, 0, t1, p1, t2, p2))
      { if(DebugMode) PrintFormat("[KL] ObjectCreate %s failed, err %d", nm, GetLastError()); return; }
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_SELECTED, false);
      ObjectSetInteger(0, nm, OBJPROP_RAY_LEFT, false);
      ObjectSetInteger(0, nm, OBJPROP_BACK, false);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, nm, OBJPROP_WIDTH, w);
      ObjectSetInteger(0, nm, OBJPROP_STYLE, sty);
      ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, ray);
      ObjectSetString(0, nm, OBJPROP_TOOLTIP, tip);
      g_changed = true;
      return;
   }
   if((datetime)ObjectGetInteger(0, nm, OBJPROP_TIME, 0) != t1 || PriceDiff(ObjectGetDouble(0, nm, OBJPROP_PRICE, 0), p1))
   { ObjectMove(0, nm, 0, t1, p1); g_changed = true; }
   if((datetime)ObjectGetInteger(0, nm, OBJPROP_TIME, 1) != t2 || PriceDiff(ObjectGetDouble(0, nm, OBJPROP_PRICE, 1), p2))
   { ObjectMove(0, nm, 1, t2, p2); g_changed = true; }
   if((ENUM_LINE_STYLE)ObjectGetInteger(0, nm, OBJPROP_STYLE) != sty)
   { ObjectSetInteger(0, nm, OBJPROP_STYLE, sty); g_changed = true; }
   if((bool)ObjectGetInteger(0, nm, OBJPROP_RAY_RIGHT) != ray)
   { ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, ray); g_changed = true; }
   if(ObjectGetString(0, nm, OBJPROP_TOOLTIP) != tip)
   { ObjectSetString(0, nm, OBJPROP_TOOLTIP, tip); g_changed = true; }
}

void UpsertText(const string nm, const datetime t, const double p, const string txt,
                const color clr, const ENUM_ANCHOR_POINT anc)
{
   if(ObjectFind(0, nm) < 0)
   {
      if(!ObjectCreate(0, nm, OBJ_TEXT, 0, t, p)) return;
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_BACK, false);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, LabelFontSize);
      ObjectSetString(0, nm, OBJPROP_FONT, LabelFont);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, anc);
      ObjectSetString(0, nm, OBJPROP_TEXT, txt);
      g_changed = true;
      return;
   }
   if((datetime)ObjectGetInteger(0, nm, OBJPROP_TIME, 0) != t || PriceDiff(ObjectGetDouble(0, nm, OBJPROP_PRICE, 0), p))
   { ObjectMove(0, nm, 0, t, p); g_changed = true; }
   if(ObjectGetString(0, nm, OBJPROP_TEXT) != txt)
   { ObjectSetString(0, nm, OBJPROP_TEXT, txt); g_changed = true; }
}

void UpsertRect(const string nm, const datetime t1, const double top, const datetime t2, const double bot,
                const color clr, const string tip)
{
   if(ObjectFind(0, nm) < 0)
   {
      if(!ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t1, top, t2, bot)) return;
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, nm, OBJPROP_STYLE, STYLE_SOLID);
      ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, nm, OBJPROP_FILL, FVGFill);
      ObjectSetInteger(0, nm, OBJPROP_BACK, true);
      ObjectSetString(0, nm, OBJPROP_TOOLTIP, tip);
      g_changed = true;
      return;
   }
   if((datetime)ObjectGetInteger(0, nm, OBJPROP_TIME, 0) != t1 || PriceDiff(ObjectGetDouble(0, nm, OBJPROP_PRICE, 0), top))
   { ObjectMove(0, nm, 0, t1, top); g_changed = true; }
   if((datetime)ObjectGetInteger(0, nm, OBJPROP_TIME, 1) != t2 || PriceDiff(ObjectGetDouble(0, nm, OBJPROP_PRICE, 1), bot))
   { ObjectMove(0, nm, 1, t2, bot); g_changed = true; }
}

//+------------------------------------------------------------------+
//| Draw one horizontal level (+ optional label)                     |
//+------------------------------------------------------------------+
void DrawLevel(const string key, const string stamp, const string text, const double price,
               const datetime t1, const datetime t2, const bool ray,
               const SStyle &st, const ENUM_LINE_STYLE style, const bool isHigh)
{
   color clr = isHigh ? st.clrH : st.clrL;
   string nm = ObjName(key, stamp);
   Touch(nm);
   UpsertTrend(nm, t1, price, t2, price, ray, clr, style, st.width,
               text + " " + DoubleToString(price, _Digits));
   if(!ShowLabels) return;
   string ln = nm + "_T";
   Touch(ln);
   datetime tl; ENUM_ANCHOR_POINT an;
   if(LabelPosition == LABEL_AT_START)
   { tl = t1; an = isHigh ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER; }
   else
   { tl = (ray || t2 > g_lastBar) ? g_lastBar : t2; an = isHigh ? ANCHOR_RIGHT_LOWER : ANCHOR_RIGHT_UPPER; }
   UpsertText(ln, tl, price, text, clr, an);
}

void ProcessSession(const SFrame &f, const string kH, const string kL, const string tH, const string tL,
                    const bool ny, const int sMin, const int eMin, const SStyle &st,
                    const bool ray, const datetime now)
{
   if(!st.show) return;
   datetime s, e;
   SessionBounds(f, ny, sMin, eMin, s, e);
   if(Dbg()) PrintFormat("[KL] %s session: start{%s} end{%s}", tH, TS(s), TS(e));
   if(s > now) return;                                          // not started yet
   double hi, lo;
   if(!RangeHL(s, e, hi, lo)) return;                           // no M1 data in the session
   bool dev = (now < e);                                        // still forming -> "developing"
   datetime t1 = (SessionLineFrom == FROM_SESSION_START) ? s : f.start;
   datetime t2 = FrameEndContaining(e);                         // end of the day in which the session ends
   if(t2 <= t1) t2 = (datetime)((long)t1 + 60);
   ENUM_LINE_STYLE sty = dev ? DevelopingStyle : st.style;
   string suf = dev ? " (dev)" : "";
   DrawLevel(kH, f.stamp, tH + suf, hi, t1, t2, ray, st, sty, true);
   DrawLevel(kL, f.stamp, tL + suf, lo, t1, t2, ray, st, sty, false);
   if(Dbg()) PrintFormat("[KL] %s=%s  %s=%s %s", tH, DoubleToString(hi, _Digits), tL, DoubleToString(lo, _Digits), dev ? "(developing)" : "(frozen)");
}

//+------------------------------------------------------------------+
//| (7) NY open vertical line                                        |
//+------------------------------------------------------------------+
void DrawNYOpen(const SFrame &f)
{
   datetime t = NYClockInFrame(f, g_nyOpenMin);
   string nm = ObjName("NYO", f.stamp);
   Touch(nm);
   if(Dbg()) PrintFormat("[KL] NY open: %s", TS(t));
   if(ObjectFind(0, nm) < 0)
   {
      if(!ObjectCreate(0, nm, OBJ_VLINE, 0, t, 0)) return;
      ObjectSetInteger(0, nm, OBJPROP_COLOR, ColorNYOpen);
      ObjectSetInteger(0, nm, OBJPROP_STYLE, StyleNYOpen);
      ObjectSetInteger(0, nm, OBJPROP_WIDTH, WidthNYOpen);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_BACK, true);
      ObjectSetString(0, nm, OBJPROP_TOOLTIP, "NY open (America/New_York)");
      g_changed = true;
   }
   else if((datetime)ObjectGetInteger(0, nm, OBJPROP_TIME, 0) != t)
   { ObjectMove(0, nm, 0, t, 0); g_changed = true; }
}

//+------------------------------------------------------------------+
//| (8) First FVG of the NY session on M1                            |
//| Anchors: c1 = first candle (open time = left edge of the box),   |
//| c2 = impulse candle, c3 = third candle. The FVG exists only once |
//| c3 has CLOSED: formed = c3.open + 60s. c1.open >= NY open, and   |
//| formed <= search end (and <= open + MaxMinutesAfterOpen if > 0). |
//| Bull: High[c1] < Low[c3], zone [High[c1], Low[c3]].              |
//| Bear: Low[c1] > High[c3], zone [High[c3], Low[c1]].              |
//+------------------------------------------------------------------+
bool FindFirstFVG(const datetime openS, const datetime endS, const datetime now, SFVG &z)
{
   long maxEnd = (MaxMinutesAfterOpen > 0) ? (long)openS + (long)MaxMinutesAfterOpen * 60 : LONG_MAX;
   for(int i = LowerBoundM1(openS); i + 2 < g_m1n; i++)
   {
      long formed = (long)g_m1[i + 2].time + 60;
      if(formed > (long)endS || formed > maxEnd || formed > (long)now) break;
      if(StrictMinuteContinuity &&
         ((long)g_m1[i + 1].time - (long)g_m1[i].time != 60 ||
          (long)g_m1[i + 2].time - (long)g_m1[i + 1].time != 60)) continue;
      double hi1 = g_m1[i].high, lo1 = g_m1[i].low, hi3 = g_m1[i + 2].high, lo3 = g_m1[i + 2].low;
      double gapB = lo3 - hi1;                                  // bullish gap
      double gapS = lo1 - hi3;                                  // bearish gap
      if(gapB > 0 && gapB / _Point + 1e-6 >= MinFVGSizePoints)
      { z.bull = true;  z.t1 = g_m1[i].time; z.bot = hi1; z.top = lo3; z.idx3 = i + 2; return true; }
      if(gapS > 0 && gapS / _Point + 1e-6 >= MinFVGSizePoints)
      { z.bull = false; z.t1 = g_m1[i].time; z.top = lo1; z.bot = hi3; z.idx3 = i + 2; return true; }
   }
   return false;
}

datetime FindMitigation(const SFVG &z, const datetime limit)
{
   for(int j = z.idx3 + 1; j < g_m1n && g_m1[j].time < limit; j++)
   {
      bool hit;
      if(z.bull) hit = (MitigationMode == MIT_WICK) ? (g_m1[j].low  <= z.bot) : (g_m1[j].close <= z.bot);
      else       hit = (MitigationMode == MIT_WICK) ? (g_m1[j].high >= z.top) : (g_m1[j].close >= z.top);
      if(hit) return (datetime)((long)g_m1[j].time + 60);       // end of the mitigating bar
   }
   return 0;
}

void ProcessFVG(const SFrame &f, const datetime now)
{
   datetime openS = NYClockInFrame(f, g_nyOpenMin);
   if(openS > now) return;
   datetime d0       = FloorDay(UTCToNY(ServerToUTC(openS)));  // NY calendar date of this session
   datetime endSrch  = NYToServer((datetime)((long)d0 + g_fvgEndMin * 60));
   datetime sessEnd  = (FVGExtendTo == FVG_TO_NY_SESSION_END)
                       ? NYToServer((datetime)((long)d0 + g_nySessEndMin * 60)) : f.end;
   SFVG z;
   if(!FindFirstFVG(openS, endSrch, now, z)) return;
   datetime tR = sessEnd;
   if(StopAtMitigation)
   {
      datetime m = FindMitigation(z, sessEnd);
      if(m > 0 && m < tR) tR = m;
   }
   if((long)tR < (long)z.t1 + 180) tR = (datetime)((long)z.t1 + 180);
   color clr = z.bull ? ColorFVGBull : ColorFVGBear;
   string nm = ObjName("FVG", f.stamp);
   Touch(nm);
   UpsertRect(nm, z.t1, z.top, tR, z.bot, clr,
              StringFormat("NY 1st FVG (%s) %s - %s", z.bull ? "Bull" : "Bear",
                           DoubleToString(z.bot, _Digits), DoubleToString(z.top, _Digits)));
   if(ShowLabels)
   {
      string ln = nm + "_T";
      Touch(ln);
      UpsertText(ln, z.t1, z.top, z.bull ? "NY 1st FVG (Bull)" : "NY 1st FVG (Bear)", clr, ANCHOR_LEFT_LOWER);
   }
   if(Dbg()) PrintFormat("[KL] 1st FVG %s: c1{%s} zone %s..%s right edge{%s}", z.bull ? "BULL" : "BEAR",
                         TS(z.t1), DoubleToString(z.bot, _Digits), DoubleToString(z.top, _Digits), TS(tR));
}

//+------------------------------------------------------------------+
//| One frame (day)                                                  |
//+------------------------------------------------------------------+
void ProcessFrame(const int idx, const datetime now)
{
   SFrame f = g_frames[idx];
   bool ray = (ExtensionMode == RAY_RIGHT) && (idx == 0 || RayRightAllDays);
   double hi, lo, px;
   if(Dbg()) PrintFormat("[KL] ---- Frame %s start{%s} end{%s}", f.stamp, TS(f.start), TS(f.end));

   if(g_stPW.show && CalcPrevWeek(f, hi, lo))
   {
      DrawLevel("PWH", f.stamp, "PWH", hi, f.start, f.end, ray, g_stPW, g_stPW.style, true);
      DrawLevel("PWL", f.stamp, "PWL", lo, f.start, f.end, ray, g_stPW, g_stPW.style, false);
      if(Dbg()) PrintFormat("[KL] PWH=%s PWL=%s", DoubleToString(hi, _Digits), DoubleToString(lo, _Digits));
   }
   if(g_stPD.show && CalcPrevDay(f, hi, lo))
   {
      DrawLevel("PDH", f.stamp, "PDH", hi, f.start, f.end, ray, g_stPD, g_stPD.style, true);
      DrawLevel("PDL", f.stamp, "PDL", lo, f.start, f.end, ray, g_stPD, g_stPD.style, false);
      if(Dbg()) PrintFormat("[KL] PDH=%s PDL=%s", DoubleToString(hi, _Digits), DoubleToString(lo, _Digits));
   }
   ProcessSession(f, "ASH", "ASL", "Asia H",     "Asia L",     false, g_asiaS, g_asiaE, g_stAsia, ray, now);
   ProcessSession(f, "LNH", "LNL", "London H",   "London L",   false, g_lonS,  g_lonE,  g_stLon,  ray, now);
   ProcessSession(f, "NPH", "NPL", "NY Pre H",   "NY Pre L",   true,  g_preS,  g_preE,  g_stPre,  ray, now);
   if(g_stNYC.show && CalcPrevNYClose(f, px))
   {
      DrawLevel("NYC", f.stamp, "PD NY Close", px, f.start, f.end, ray, g_stNYC, g_stNYC.style, true);
      if(Dbg()) PrintFormat("[KL] Prev NY close=%s", DoubleToString(px, _Digits));
   }
   if(ShowNYOpen) DrawNYOpen(f);
   if(ShowFVG)    ProcessFVG(f, now);
}

//+------------------------------------------------------------------+
//| Recalc paths                                                     |
//+------------------------------------------------------------------+
void PruneObjects()
{
   int total = ObjectsTotal(0, -1, -1);
   for(int i = total - 1; i >= 0; i--)
   {
      string nm = ObjectName(0, i, -1, -1);
      if(StringFind(nm, g_prefix) != 0) continue;
      bool keep = false;
      for(int k = 0; k < ArraySize(g_touched); k++)
         if(g_touched[k] == nm) { keep = true; break; }
      if(!keep) { ObjectDelete(0, nm); g_changed = true; }
   }
}

void DebugOffsetSanity()
{
   // Heuristic only: most FX brokers reopen Sunday ~17:00 NY. If the first bar after the
   // weekend gap shows a very different NY time, ServerUTCOffsetHours is probably wrong.
   for(int i = g_m1n - 1; i > 0; i--)
      if((long)g_m1[i].time - (long)g_m1[i - 1].time >= 36 * 3600)
      {
         PrintFormat("[KL] Weekend-open bar after gap: {%s}  (expected ~17:00 NY for most FX brokers; heuristic, not proof)",
                     TS(g_m1[i].time));
         return;
      }
}

void FullRecalc(const datetime now)
{
   BuildFrames(now);
   if(g_nFrames == 0) { Print("[KL] No frames could be built."); g_dirty = false; g_retry = false; return; }
   datetime oldest = g_frames[g_nFrames - 1].start;
   bool dayChanged = (g_frames[0].start != g_curFrameStart);

   if(!LoadM1((datetime)((long)oldest - 12 * 86400), now, oldest)) { g_retry = true; return; }
   if(g_dirty || dayChanged || g_d1n <= 0)
      if(!LoadD1((datetime)((long)oldest - 45 * 86400), now, oldest)) { g_retry = true; return; }

   g_curFrameStart = g_frames[0].start;
   g_fullPass = true;
   ArrayResize(g_touched, 0);
   if(DebugMode) DebugOffsetSanity();
   for(int i = 0; i < g_nFrames; i++) ProcessFrame(i, now);
   PruneObjects();
   g_fullPass = false;
   g_dirty = false; g_retry = false; g_retryCount = 0;
}

void TickUpdate(const datetime now)   // cheap: only the newest two frames (crossing-midnight sessions)
{
   g_fullPass = false;
   int n = MathMin(2, g_nFrames);
   for(int i = 0; i < n; i++) ProcessFrame(i, now);
}

void Step()
{
   if(!g_initOk) return;
   datetime now = TimeCurrent();
   if(now == 0) { g_retry = true; return; }
   bool full = g_dirty, tickOnly = false;
   if(!full)
   {
      if(g_m1n <= 0) full = true;
      else
      {
         MqlRates r[];
         if(CopyRates(_Symbol, PERIOD_M1, 0, 1, r) == 1)
         {
            if(r[0].time > g_m1[g_m1n - 1].time) full = true;                 // new M1 bar
            else if(r[0].time == g_m1[g_m1n - 1].time) { g_m1[g_m1n - 1] = r[0]; tickOnly = true; }
         }
      }
   }
   if(full)
   {
      if(g_retry && GetTickCount64() - g_lastTry < 1000) return;              // throttle retries
      g_lastTry = GetTickCount64();
      FullRecalc(now);
   }
   else if(tickOnly && UpdateOnEveryTick) TickUpdate(now);
   if(g_changed) { ChartRedraw(0); g_changed = false; }
}

//+------------------------------------------------------------------+
void DebugSelfTest()
{
   MqlDateTime d; TimeToStruct(TimeCurrent(), d);
   for(int y = d.year - 1; y <= d.year + 1; y++)
   {
      datetime ds = (datetime)((long)NthSundayOfMonth(y, 3, 2) + 7 * 3600);
      datetime de = (datetime)((long)NthSundayOfMonth(y, 11, 1) + 6 * 3600);
      PrintFormat("[KL] %d DST start UTC %s: NY %s -> %s | DST end UTC %s: NY %s -> %s", y,
                  TimeToString(ds, TIME_DATE | TIME_SECONDS),
                  TimeToString(UTCToNY((datetime)((long)ds - 1)), TIME_DATE | TIME_SECONDS),
                  TimeToString(UTCToNY(ds), TIME_DATE | TIME_SECONDS),
                  TimeToString(de, TIME_DATE | TIME_SECONDS),
                  TimeToString(UTCToNY((datetime)((long)de - 1)), TIME_DATE | TIME_SECONDS),
                  TimeToString(UTCToNY(de), TIME_DATE | TIME_SECONDS));
   }
}

int OnInit()
{
   if(ServerUTCOffsetHours < -12 || ServerUTCOffsetHours > 14)
   { Print("[KL] ServerUTCOffsetHours must be in -12..14"); return INIT_PARAMETERS_INCORRECT; }
   g_lookback = MathMax(1, MathMin(LookbackDays, 60));

   if(!ParseHHMM(AsiaStartUTC, g_asiaS) || !ParseHHMM(AsiaEndUTC, g_asiaE) ||
      !ParseHHMM(LondonStartUTC, g_lonS) || !ParseHHMM(LondonEndUTC, g_lonE) ||
      !ParseHHMM(NYPreStartNY, g_preS)   || !ParseHHMM(NYPreEndNY, g_preE)   ||
      !ParseHHMM(NYOpenNY, g_nyOpenMin)  || !ParseHHMM(FVGSearchEndNY, g_fvgEndMin) ||
      !ParseHHMM(NYSessionEndNY, g_nySessEndMin))
   { Print("[KL] Invalid HH:MM input (use 00:00..24:00)"); return INIT_PARAMETERS_INCORRECT; }
   if(g_asiaS >= 1440 || g_lonS >= 1440 || g_preS >= 1440 || g_nyOpenMin >= 1440 ||
      g_asiaS == g_asiaE || g_lonS == g_lonE || g_preS == g_preE)
   { Print("[KL] Session start must be < 24:00 and start != end"); return INIT_PARAMETERS_INCORRECT; }
   if(g_fvgEndMin <= g_nyOpenMin)
   { Print("[KL] FVGSearchEndNY must be later than NYOpenNY"); return INIT_PARAMETERS_INCORRECT; }

   InitStyle(g_stPW,   ShowPW,      ColorPWH,     ColorPWL,     StylePW,      WidthPW);
   InitStyle(g_stPD,   ShowPD,      ColorPDH,     ColorPDL,     StylePD,      WidthPD);
   InitStyle(g_stAsia, ShowAsia,    ColorAsiaH,   ColorAsiaL,   StyleAsia,    WidthAsia);
   InitStyle(g_stLon,  ShowLondon,  ColorLondonH, ColorLondonL, StyleLondon,  WidthLondon);
   InitStyle(g_stPre,  ShowPre,     ColorPreH,    ColorPreL,    StylePre,     WidthPre);
   InitStyle(g_stNYC,  ShowNYClose, ColorNYClose, ColorNYClose, StyleNYClose, WidthNYClose);

   string tag = (StringLen(InstanceTag) > 0) ? InstanceTag + "_" : "";
   g_prefix = "KL_" + _Symbol + "_" + IntegerToString(ChartID()) + "_" + tag;
   if(StringLen(g_prefix) > 44)                                   // object names are limited to 63 chars
      g_prefix = "KL_" + IntegerToString(ChartID()) + "_" + tag;

   ArraySetAsSeries(g_m1, false);
   ArraySetAsSeries(g_d1, false);
   IndicatorSetString(INDICATOR_SHORTNAME, "KeyLevels_ICT");
   g_lastBar = iTime(_Symbol, _Period, 0);
   g_dirty = true; g_initOk = true;
   EventSetTimer(2);                                              // retry driver when no ticks arrive
   if(DebugMode) DebugSelfTest();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, g_prefix);                                 // only objects with this instance's prefix
   ChartRedraw(0);
}

void OnTimer()
{
   if(g_retry) Step();
}

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
{
   g_lastBar = iTime(_Symbol, _Period, 0);
   if(g_lastBar == 0) g_lastBar = TimeCurrent();
   if(prev_calculated == 0) g_dirty = true;                       // first run / history reload
   Step();
   return rates_total;
}