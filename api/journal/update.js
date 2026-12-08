module.exports = async function handler(req, res) {
  const b = typeof req.body === "string" ? JSON.parse(req.body || "{}") : (req.body || {});
  res.status(200).json({ ok: true, id: b.id, outcome: b.outcome });
};
