const { STRATEGY_IDS, getStrategyName, computeAll, evaluateAt, getMarketFeed, loadBacktestResults } = require("./_engine");

module.exports = async function handler(req, res) {
  try {
    let body = {};
    if (req.method === "POST") {
      body = typeof req.body === "string" ? JSON.parse(req.body || "{}") : (req.body || {});
    }
    const q = req.query || {};
    const strategyId = body.strategyId || q.strategyId || "dual_gold_15m";
    const timeframe = body.timeframe || q.timeframe || "15m";
    const feedMode = body.feedMode || q.feedMode || "spot_sync";
    const oandaEnv = body.oandaEnv || q.oandaEnv || "practice";
    const oandaToken = body.oandaToken || "";

    const feed = await getMarketFeed({ interval: timeframe, feedMode, oandaToken, oandaEnv });
    const ind = computeAll(feed.bars);
    const evalRes = evaluateAt(strategyId, feed.bars, ind, feed.bars.length - 1, timeframe);

    res.status(200).json({
      symbol: feed.symbol,
      feedMode: feed.feedMode,
      feedLabel: feed.feedLabel,
      basisOffset: feed.basisOffset,
      oandaConfigured: feed.oandaConfigured,
      oandaEnv,
      strategyId,
      strategyName: getStrategyName(strategyId),
      timeframe,
      lastScanUtc: new Date().toISOString().replace("T", " ").slice(0, 19) + " UTC",
      currentEvaluation: evalRes,
      signalLog: [],
      strategies: STRATEGY_IDS.map(id => ({ id, name: getStrategyName(id) })),
      backtestResults: loadBacktestResults()
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
};
