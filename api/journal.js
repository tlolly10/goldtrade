const { loadBacktestResults } = require("./_engine");

module.exports = async function handler(req, res) {
  const btAll = loadBacktestResults();
  const backtestTrades = [];
  for (const b of btAll) {
    if (b.StrategyId !== "dual_gold_15m" && b.StrategyId !== "london_ny_breakout") continue;
    for (const tr of (b.RecentTrades || [])) {
      const dStr = tr.EntryTimeUtc && tr.EntryTimeUtc.length >= 10 ? tr.EntryTimeUtc.slice(0, 10) : "";
      const outTxt = tr.Outcome === "TP" ? "WIN (TP)" : tr.Outcome === "SL" ? "LOSS (SL)" : String(tr.Outcome || "");
      backtestTrades.push({
        id: `bt-${b.Timeframe}-${tr.EntryTimeUtc}`,
        date: dStr,
        entryTimeUtc: `${tr.EntryTimeUtc} UTC`,
        exitTimeUtc: `${tr.ExitTimeUtc} UTC`,
        source: `Backtest (${b.Timeframe})`,
        action: tr.Side,
        strategy: b.StrategyName,
        probability: "BACKTEST",
        price: Number(tr.EntryPrice),
        stopLoss: Number(tr.StopLoss),
        takeProfit: Number(tr.TakeProfit),
        exitPrice: Number(tr.ExitPrice),
        outcome: outTxt,
        rMultiple: Number(tr.RMultiple),
        pnlPct: Math.round(Number(tr.RMultiple) * 100) / 100,
        reason: `Verified historical ${b.Timeframe} backtest trade`
      });
    }
  }
  res.status(200).json({ symbol: "XAUUSD (Spot)", liveTrades: [], backtestTrades });
};
