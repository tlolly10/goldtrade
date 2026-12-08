module.exports = async function handler(req, res) {
  const h = typeof req.body === "string" ? JSON.parse(req.body || "{}") : (req.body || {});
  const now = new Date().toISOString();
  res.status(200).json({
    ok: true,
    signal: {
      id: Math.random().toString(36).slice(2, 10),
      date: now.slice(0, 10),
      timeUtc: `${now.slice(0, 10)} ${now.slice(11, 19)} UTC`,
      source: "TradingView Webhook",
      action: String(h.action || "BUY").toUpperCase(),
      strategy: h.strategy || "TradingView Webhook",
      probability: h.probability || "WEBHOOK",
      price: Number(h.price || 0),
      stopLoss: Number(h.sl || 0),
      takeProfit: Number(h.tp || 0),
      outcome: "OPEN",
      reason: h.reason || "Received from TradingView alert"
    }
  });
};
