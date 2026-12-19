# Forex-MT5

Custom **Expert Advisors (EAs)**, **indicators** and **scripts** for **MetaTrader 5**, written in **MQL5** for Forex algorithmic trading.

![Platform](https://img.shields.io/badge/platform-MetaTrader%205-blue)
![Language](https://img.shields.io/badge/language-MQL5-orange)
![License](https://img.shields.io/badge/license-MIT-green)

> ⚠️ **Risk disclaimer:** Trading Forex and CFDs on margin carries a high level of risk. Everything in this repository is for research and education. Test every EA on a demo account first. Past backtest results do not guarantee future performance.

## Repository structure

```text
Forex-MT5/
├── Experts/        # Expert Advisors (.mq5)
├── Indicators/     # Custom indicators (.mq5 + compiled .ex5)
├── Include/        # Shared libraries (.mqh): risk, trade, utils
├── Scripts/        # One-off scripts (.mq5)
├── Presets/        # Optimized input sets (.set)
└── docs/backtests/ # Strategy Tester reports & screenshots
```

## Contents

### Indicators

| Indicator | What it does | Type | Repaints |
|-----------|--------------|------|----------|
| [SP2L_Strategy](#sp2l_strategy) | SP2L price-action setup detector (BUY + mirrored SELL) with entry, SL, TP1 and second entry ("2X") | Signals + levels + dashboard | No (closed bars only) |
| [Sessions_Levels_FVG](#sessions_levels_fvg) | ICT key levels: PWH/PWL, PDH/PDL, Asia, London, NY pre-market, previous NY close, NY-open line and first NY-session M1 FVG | Chart objects | Forming levels update live (dotted) |

Each indicator ships as source (`.mq5`) and a compiled build (`.ex5`) in `Indicators/`.

### Expert Advisors
_Coming soon._

---

### SP2L_Strategy

**SP2L = Same-direction Push + P-Gap + HH/LL structure break + EMA60 filter.**
A state machine walks every setup through `SP2L → P-Gap → HH/LL → EMA → Pullback → Entry → TP1 / SL`, using closed bars only, so signals never repaint.

**Setup conditions (each can be switched on/off)**

| # | Condition | Key inputs |
|---|-----------|------------|
| C1 | 2–6 consecutive candles pushing in one direction (optional min body / ATR) | `MinPushCandles`, `MaxPushCandles`, `LongPushAction`, `MinBodyATRRatio` |
| C2 | P-Gap (3-candle or body gap) left by the push, extended until mitigated | `PGapMode`, `MinGapPoints`, `MinGapATRRatio`, `GapMitigationMode` |
| C3 | Push breaks the last swing high (BUY) / swing low (SELL) | `SwingStrength`, `SwingLookback`, `BreakBufferPoints` |
| C4 | Push closes beyond EMA 60 (optional slope filter) | `EMAPeriod`, `RequireAllPushAboveEMA`, `UseEMASlope` |

**Trade plan drawn on the chart**
- **Entry:** gap edge, 50% of the pullback candle, or a Fibonacci retracement of the push (`EntryLevelMode`, `FibRetracePct`); limit valid for `LimitExpiryBars`.
- **Stop loss:** beyond the setup extreme plus a buffer in points or × ATR (`SLBufferMode`).
- **TP1:** push extreme, fixed R:R or ATR multiple (`TP1Mode`); `ConservativeSameBar` assumes SL first when both are hit in one bar.
- **2X second entry:** limit or micro-timeframe entry after a second pullback, optionally after Entry 1 is stopped out (`Enable2X`, `Entry2Type`, `MicroTF`).

**Filters:** UTC session window, Friday cutoff, skip pushes spanning a weekend (`ServerUTCOffsetHours` converts broker time to UTC).
**Visuals:** EMA line, buy/sell arrows, gap rectangles, entry/SL/TP levels, rejected setups with failure code (optional) and an on-chart dashboard.
**Alerts:** popup, sound, push notification and e-mail, once per event on bar close.

---

### Sessions_Levels_FVG

Draws the reference levels ICT-style traders mark by hand, for the last `LookbackDays` trading days (1–60):

| Level | Default colour | Toggle |
|-------|----------------|--------|
| Previous week high / low (PWH / PWL) | Dark orange | `ShowPW` |
| Previous day high / low (PDH / PDL) | Royal blue | `ShowPD` |
| Asia session high / low (00:00–08:00 UTC) | Purple | `ShowAsia` |
| London session high / low (08:00–16:00 UTC) | Crimson | `ShowLondon` |
| NY pre-market high / low (04:00–09:30 New York) | Teal | `ShowPre` |
| Previous day NY close (16:00 or 17:00 NY) | Gray, dashed | `ShowNYClose` |
| NY open vertical line (09:30 NY) | Gold, dashed | `ShowNYOpen` |
| First Fair Value Gap of the NY session on M1 | Green (bull) / red (bear) box | `ShowFVG` |

- New York times follow US daylight-saving automatically; set `ServerUTCOffsetHours` to your broker's offset from UTC.
- Day frame: broker server day or 17:00–17:00 New York (`DayDefinition`).
- Lines run to the end of the day or as rays (`ExtensionMode`); levels still forming are drawn dotted.
- FVG box: minimum size, search window, mitigation by wick or close, extend to NY session end or end of day.
- Objects only (no buffers), no DLLs and no `WebRequest`. Use `InstanceTag` to run two copies on one chart.

## Installation

1. In MetaTrader 5 open **File → Open Data Folder**.
2. Copy the folders into `MQL5/`:
   - `Experts/*` → `MQL5/Experts/`
   - `Indicators/*` → `MQL5/Indicators/`
   - `Include/*` → `MQL5/Include/`
   - `Scripts/*` → `MQL5/Scripts/`
   - `Presets/*` → `MQL5/Presets/`
3. Open MetaEditor (F4) and compile (F7), or restart the terminal.
4. Drag the EA/indicator onto a chart and enable **Algo Trading**.

## Backtesting

- Use **Strategy Tester** (Ctrl+R) with *Every tick based on real ticks*.
- Load the matching `.set` file from `Presets/`.
- Save reports and equity-curve screenshots to `docs/backtests/<EA-name>/`.

## Coding conventions

- One EA / indicator per file, file name = product name (e.g. `PinBar_EA.mq5`).
- Inputs grouped with `input group` and documented with comments.
- Shared logic (lot sizing, trade management) lives in `Include/`.
- Every release is tagged `vMAJOR.MINOR.PATCH`; changes go in `CHANGELOG.md`.
- Each product ships as `.mq5` source plus a compiled `.ex5` build.

---

<div dir="rtl">

## معرفی (فارسی)

این مخزن شامل **اکسپرت‌ها (EA)**، **اندیکاتورها** و **اسکریپت‌های** اختصاصی برای **متاتریدر ۵** به زبان **MQL5** برای معاملات الگوریتمی فارکس است.

### محتوا
- **SP2L_Strategy:** اندیکاتور تشخیص ستاپ پرایس‌اکشن SP2L (خرید و فروش) با شرط‌های پوش هم‌جهت، P-Gap، شکست سقف/کف و فیلتر EMA60؛ نقطه ورود، حد ضرر، TP1، ورود دوم، داشبورد و هشدار. بدون ری‌پینت.
- **Sessions_Levels_FVG:** سطوح کلیدی ICT: سقف/کف هفته و روز قبل، سشن آسیا، لندن و پیش‌بازار نیویورک، بسته‌شدن نیویورک، خط بازگشایی نیویورک و اولین FVG یک‌دقیقه‌ای سشن نیویورک.

### نصب
۱. در متاتریدر ۵ از منوی **File ← Open Data Folder** پوشه داده را باز کنید.
۲. محتوای پوشه‌های Experts، Indicators، Include، Scripts و Presets را در پوشه‌های هم‌نام داخل `MQL5` کپی کنید.
۳. در MetaEditor (کلید F4) فایل‌ها را کامپایل کنید (F7).
۴. اکسپرت یا اندیکاتور را روی چارت بکشید و **Algo Trading** را فعال کنید.

### هشدار ریسک
معاملات فارکس با اهرم ریسک بالایی دارد. محتوای این مخزن صرفاً آموزشی و پژوهشی است؛ هر اکسپرت را ابتدا روی حساب دمو آزمایش کنید.

</div>

## License

[MIT](LICENSE) © 2026 Hossein Sartip
