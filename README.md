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
├── Indicators/     # Custom indicators (.mq5)
├── Include/        # Shared libraries (.mqh): risk, trade, utils
├── Scripts/        # One-off scripts (.mq5)
├── Presets/        # Optimized input sets (.set)
└── docs/backtests/ # Strategy Tester reports & screenshots
```

## Contents

### Expert Advisors
| Name | Strategy | Timeframe | Symbols | Status |
|------|----------|-----------|---------|--------|
| _coming soon_ | | | | |

### Indicators
| Name | Description | Status |
|------|-------------|--------|
| _coming soon_ | | |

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
- Compiled `.ex5` files are not committed; they are attached to GitHub Releases.

---

<div dir="rtl">

## معرفی (فارسی)

این مخزن شامل **اکسپرت‌ها (EA)**، **اندیکاتورها** و **اسکریپت‌های** اختصاصی برای **متاتریدر ۵** به زبان **MQL5** برای معاملات الگوریتمی فارکس است.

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
