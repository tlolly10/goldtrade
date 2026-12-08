# Gold Signal Monitor & TradingView Strategy

Automated Gold (`GC=F` / `XAUUSD`) strategy backtester, TradingView Pine Script v5 indicator/strategy, and live local signal callout dashboard.

## Backtested Winner: London/NY Asian-Range Breakout + EMA 50 + ADX
Tested on real `GC=F` market data (1% risk per trade, `$0.40/oz` spread cost):
- **Asian Range (`00:00-07:00 UTC`)**: Marks overnight liquidity high and low.
- **London/NY Window (`07:00-16:00 UTC`)**: Monitors for a breakout close above Asian High (`BUY`) or below Asian Low (`SELL`).
- **Trend & Momentum Filters**: `ADX(14) > 18` and price aligned with `EMA(50)`.
- **Dynamic ATR Risk Management**: `SL = 1.5 * ATR(14)`, `TP = 3.0 * ATR(14)` (`1:2` Risk-to-Reward).

## Quick Start

### 1. Run Strategy Backtest
```powershell
powershell -ExecutionPolicy Bypass -File .\backtest\run_backtest.ps1
```

### 2. Start Live Monitor & Webhook Dashboard
```powershell
powershell -ExecutionPolicy Bypass -File .\monitor\gold_monitor_server.ps1
```
Opens `http://localhost:8765/` and polls live Gold candles every 60 seconds, showing a Strategy Condition Fit Meter and firing BUY/SELL callouts with Entry, Stop Loss, and Take Profit.

### 3. Load in TradingView
1. Open TradingView -> `XAUUSD` or `GC1!` (`15m` or `1h` chart).
2. Open **Pine Editor**, paste `tradingview/gold_signal_strategy.pine`, and click **Add to chart**.
3. Click **Alert** -> select `BUY GOLD Signal` / `SELL GOLD Signal` (or `Any alert() function call` with Webhook URL if using a public tunnel to `http://localhost:8765/webhook`).

### 4. Run Automated Tests
```powershell
powershell -ExecutionPolicy Bypass -File .\tests\test_system.ps1
```

### 5. Deploy to GitHub & Vercel (Mobile Access Anywhere)
1. Create a new repository on GitHub (e.g., `gold-signal-monitor`) and upload the entire `gold-signal-monitor` folder (`public/`, `api/`, `vercel.json`, `package.json`, `.gitignore`, etc.).
2. Log into [Vercel](https://vercel.com), click **Add New → Project**, and import your GitHub repository.
3. Keep the default **Other / Static + Serverless Functions** preset (no build command needed) and click **Deploy**.
4. Open your new `https://<your-app>.vercel.app` URL on your phone! *(Optional: add `OANDA_API_TOKEN` in Vercel → Project Settings → Environment Variables or paste it in the dashboard's **OANDA Token** panel.)*

