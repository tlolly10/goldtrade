# Gold Signal Monitor — Complete User Guide & Trading Playbook

## 1. Price Feed & Chart Alignment (OANDA / MT5)
- **Spot XAU/USD Sync (Default)**: Combines intraday OHLC candles with live Spot Gold (`XAU/USD`) pricing so Entry, Stop Loss, and Take Profit levels align with Spot XAU/USD (OANDA / MT5) instead of COMEX Futures (`GC=F`).
- **Native OANDA REST v20 (Optional)**: Click **OANDA Token** in the dashboard header, choose Practice or Live, and paste your free OANDA Personal Access Token to stream `XAU_USD` candles directly from OANDA.
- **Live TradingView Chart (`OANDA:XAUUSD`)**: Embedded directly on the dashboard and synced to your selected `15M` or `1H` timeframe.

---

## 2. How to Take a Trade (Step-by-Step)
1. **Set Your Account Balance**: Enter your trading balance in the **`Balance $`** box (e.g., `100`).
2. **Wait for a Callout**: When all rules align, the top banner switches from **MONITORING** to **BUY CALLOUT** (green) or **SELL CALLOUT** (red) and plays an alert tone.
3. **Check the Probability Badge (`0–100`)**:
   - **HIGH (`75–100`)**: Risk **`3%`** of your balance. Enter at **Current / Entry**, set **Stop Loss**, close **`50%`** of your position at **TP1 (`1:2`)**, move Stop Loss to breakeven **only after TP1 hits**, and let the remaining **`50%`** run to **TP2 Runner (`1:3`)**.
   - **MEDIUM (`55–74`)**: Risk **`2%`** of your balance. Enter at **Entry**, set **Stop Loss**, and close **`100%`** at **TP1 (`1:2`)**.
   - **LOW (`< 55`)**: Automatically blocked on `15m` to protect your account.
4. **Use the Exact Size**: Read **Mixed Size / Risk** on the banner (e.g., `3% ($3.00) • 0.250 oz`) and enter with fractional/cent-lot sizing matching your broker.

---

## 3. What Every Dashboard Section Means

### Header Controls
- **Balance `$`**: Updates your `$` risk and `oz` position size automatically.
- **Feed Selector**: Switch between `Spot XAUUSD (OANDA/MT5 Sync)`, `Native OANDA v20 (Token)`, and `COMEX Futures (GC=F)`.
- **Strategy Selector**: Defaults to `Dual-Strategy: Asian Breakout + EMA/VWAP Pullback`, or switch to any single strategy.
- **Timeframe (`15M` / `1H`)**: `15M` includes strict anti-exhaustion, macro, ATR, and London open filters.
- **Test Callout**: Fires a simulated BUY alert to test sound and logging.
- **Trade Journal & Export →**: Opens `/journal` with full trade history, day switcher, pagination, CSV, and PDF export.

### Top Callout Banner
Displays live status (`MONITORING`, `BUY`, `SELL`), Probability Grade (`HIGH`, `MEDIUM`, `LOW`), exact **Entry**, **Stop Loss**, **TP1 (`1:2`)**, **TP2 Runner (`1:3`)**, and **Mixed Size / Risk**.

### Strategy Condition Fit Meter
Shows every rule live (`PASS` or `WAIT`):
- **`[Quality]` Gates (`15m`)**:
  - **Macro Regime (Non-Mixed)**: `Price` and `EMA 50` must both be above `EMA 200` (Uptrend) or both below `EMA 200` (Downtrend).
  - **15m Volatility Cap (`ATR ≤ $12.50`)**: Blocks high-volatility news spikes that sweep stops.
  - **London Open Guard (`ADX ≥ 22` before `11:00 UTC`)**: Filters weak early-London fakeouts.
- **`[Breakout]` Rules**: Marks the Asian High/Low (`00:00–07:00 UTC`), requires active London/NY hours (`07:00–15:59 UTC`), `ADX > 18`, Anti-Exhaustion Guard (`ADX ≤ 45`, `Range ≤ 9×ATR`, `|Close - EMA50| ≤ 4.5×ATR`), and a breakout close aligned with `EMA 50`.
- **`[Pullback]` Rules**: Requires `07:00–17:59 UTC`, `ADX > 20`, `EMA 20` vs `EMA 50` + Session `VWAP` alignment, and an `RSI(14)` pullback trigger.

### Live Indicator Telemetry
- **Price**: Current Gold spot/feed price.
- **ATR (14)**: Average True Range volatility; sets Stop Loss (`1.5 × ATR`), TP1 (`3.0 × ATR`), and TP2 (`4.5 × ATR`).
- **ADX (14)**: Trend strength (>18/20 means directional trend; <18 means chop).
- **RSI (14)**: Momentum gauge (used for pullback entries).
- **EMA 20 / 50 & Macro / VWAP**: Trend structure and institutional fair value.

### Signal Log & Backtest Benchmark
- **Signal & Webhook Call Log**: Records every auto-monitor callout and TradingView webhook alert, automatically grading open calls as **`WIN (TP)`** or **`LOSS (SL)`**.
- **Backtest Benchmark**: Compares strategies on historical `GC=F` data (`1%` risk/trade, `$0.40/oz` spread).

---

## 4. Trade Journal (`/journal`) & TradingView Pine Script v6
- **Trade Journal**: View trades day by day (`Prev Day` / `Next Day` / `All Days`), track `Entry → Exit` (`Before → After`), `Hit TP / SL`, Win/Loss %, paginate (`20` rows/page default), log manual trades, and export **CSV** or **PDF**.
- **TradingView Pine Script v6**: Paste `tradingview/gold_signal_strategy.pine` (starting from `//@version=6`, without markdown backticks) into TradingView's Pine Editor on `OANDA:XAUUSD` (`15m` or `1h`).
