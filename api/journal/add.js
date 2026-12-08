module.exports = async function handler(req, res) {
  const b = typeof req.body === "string" ? JSON.parse(req.body || "{}") : (req.body || {});
  const act = String(b.action || "BUY").toUpperCase();
  const px = Number(b.price || 0);
  const sl = Number(b.sl || 0);
  const tp = Number(b.tp || 0);
  const out = b.outcome || "OPEN";
  const exPx = Number(b.exitPrice || (out === "WIN (TP)" ? tp : out === "LOSS (SL)" ? sl : 0));
  const now = new Date().toISOString();
  const stopDist = Math.abs(px - sl);
  let rMult = 0, pnlPct = 0;
  if (out !== "OPEN" && exPx > 0 && stopDist > 0) {
    const raw = act === "BUY" ? exPx - px : px - exPx;
    rMult = Math.round((raw / stopDist) * 100) / 100;
    pnlPct = Math.round(rMult * 200) / 100;
  }
  res.status(200).json({
    ok: true,
    trade: {
      id: Math.random().toString(36).slice(2, 10),
      date: now.slice(0, 10),
      entryTimeUtc: `${now.slice(0, 10)} ${now.slice(11, 19)} UTC`,
      exitTimeUtc: out !== "OPEN" ? `${now.slice(0, 10)} ${now.slice(11, 16)} UTC` : "--",
      source: "Manual Journal",
      action: act,
      strategy: b.strategy || "Manual Journal Entry",
      probability: b.probability || "HIGH (85/100)",
      price: px,
      stopLoss: sl,
      takeProfit: tp,
      exitPrice: exPx,
      outcome: out,
      rMultiple: rMult,
      pnlPct,
      reason: b.reason || "Logged from Trade Journal"
    }
  });
};
