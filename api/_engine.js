const fs = require("fs");
const path = require("path");

const STRATEGY_IDS = [
  "dual_gold_15m",
  "london_ny_breakout",
  "ema_vwap_adx_rsi",
  "donchian_trend_breakout",
  "supertrend_ema_adx"
];

function getStrategyName(id) {
  const map = {
    dual_gold_15m: "Dual-Strategy: Asian Breakout + EMA/VWAP Pullback",
    ema_vwap_adx_rsi: "EMA 20/50 + VWAP + ADX + RSI Pullback",
    supertrend_ema_adx: "Supertrend (10,2.8) + EMA 200 + ADX",
    london_ny_breakout: "London/NY Asian-Range Breakout + EMA 50",
    donchian_trend_breakout: "Donchian 20 Breakout + EMA 50/200 + ADX"
  };
  return map[id] || id;
}

function ema(values, period) {
  const n = values.length;
  const out = new Array(n).fill(0);
  if (!n) return out;
  const k = 2.0 / (period + 1.0);
  out[0] = values[0];
  for (let i = 1; i < n; i++) out[i] = values[i] * k + out[i - 1] * (1.0 - k);
  return out;
}

function rsi(closes, period) {
  const n = closes.length;
  const out = new Array(n).fill(0);
  if (n <= period) return out;
  let gainSum = 0, lossSum = 0;
  for (let i = 1; i <= period; i++) {
    const chg = closes[i] - closes[i - 1];
    if (chg > 0) gainSum += chg;
    else lossSum += -chg;
  }
  let avgGain = gainSum / period;
  let avgLoss = lossSum / period;
  out[period] = avgLoss === 0 ? 100 : 100 - 100 / (1 + avgGain / avgLoss);
  for (let i = period + 1; i < n; i++) {
    const chg = closes[i] - closes[i - 1];
    avgGain = (avgGain * (period - 1) + (chg > 0 ? chg : 0)) / period;
    avgLoss = (avgLoss * (period - 1) + (chg < 0 ? -chg : 0)) / period;
    if (avgLoss === 0) out[i] = 100;
    else if (avgGain === 0) out[i] = 0;
    else out[i] = 100 - 100 / (1 + avgGain / avgLoss);
  }
  return out;
}

function atr(bars, period) {
  const n = bars.length;
  const out = new Array(n).fill(0);
  if (!n) return out;
  const tr = new Array(n).fill(0);
  tr[0] = bars[0].High - bars[0].Low;
  for (let i = 1; i < n; i++) {
    tr[i] = Math.max(
      bars[i].High - bars[i].Low,
      Math.abs(bars[i].High - bars[i - 1].Close),
      Math.abs(bars[i].Low - bars[i - 1].Close)
    );
  }
  if (n <= period) return tr;
  let sum = 0;
  for (let i = 0; i < period; i++) sum += tr[i];
  out[period - 1] = sum / period;
  for (let i = period; i < n; i++) out[i] = (out[i - 1] * (period - 1) + tr[i]) / period;
  for (let i = 0; i < period - 1; i++) out[i] = out[period - 1];
  return out;
}

function adxSeries(bars, period) {
  const n = bars.length;
  const adx = new Array(n).fill(0);
  const plusDi = new Array(n).fill(0);
  const minusDi = new Array(n).fill(0);
  if (n <= period * 2) return { adx, plusDi, minusDi };

  const tr = new Array(n).fill(0);
  const pdm = new Array(n).fill(0);
  const mdm = new Array(n).fill(0);
  for (let i = 1; i < n; i++) {
    tr[i] = Math.max(
      bars[i].High - bars[i].Low,
      Math.abs(bars[i].High - bars[i - 1].Close),
      Math.abs(bars[i].Low - bars[i - 1].Close)
    );
    const up = bars[i].High - bars[i - 1].High;
    const down = bars[i - 1].Low - bars[i].Low;
    pdm[i] = up > down && up > 0 ? up : 0;
    mdm[i] = down > up && down > 0 ? down : 0;
  }

  let trRma = 0, pdmRma = 0, mdmRma = 0;
  for (let i = 1; i <= period; i++) {
    trRma += tr[i];
    pdmRma += pdm[i];
    mdmRma += mdm[i];
  }
  const dx = new Array(n).fill(0);
  for (let i = period; i < n; i++) {
    if (i > period) {
      trRma = trRma - trRma / period + tr[i];
      pdmRma = pdmRma - pdmRma / period + pdm[i];
      mdmRma = mdmRma - mdmRma / period + mdm[i];
    }
    const pdi = trRma > 0 ? (100 * pdmRma) / trRma : 0;
    const mdi = trRma > 0 ? (100 * mdmRma) / trRma : 0;
    plusDi[i] = pdi;
    minusDi[i] = mdi;
    const s = pdi + mdi;
    dx[i] = s > 0 ? (100 * Math.abs(pdi - mdi)) / s : 0;
  }
  const adxStart = period * 2 - 1;
  let adxSum = 0;
  for (let i = period; i <= adxStart; i++) adxSum += dx[i];
  adx[adxStart] = adxSum / period;
  for (let i = adxStart + 1; i < n; i++) adx[i] = (adx[i - 1] * (period - 1) + dx[i]) / period;
  return { adx, plusDi, minusDi };
}

function sessionVwap(bars) {
  const n = bars.length;
  const out = new Array(n).fill(0);
  let cumPv = 0, cumVol = 0, curDay = "";
  for (let i = 0; i < n; i++) {
    const day = bars[i].DateStr;
    if (day !== curDay) { curDay = day; cumPv = 0; cumVol = 0; }
    const tp = (bars[i].High + bars[i].Low + bars[i].Close) / 3;
    const vol = bars[i].Volume > 0 ? bars[i].Volume : 1;
    cumPv += tp * vol;
    cumVol += vol;
    out[i] = cumVol > 0 ? cumPv / cumVol : tp;
  }
  return out;
}

function supertrend(bars, atrPeriod, factor) {
  const n = bars.length;
  const dir = new Array(n).fill(1);
  const stVal = new Array(n).fill(0);
  const atrArr = atr(bars, atrPeriod);
  const ub = new Array(n).fill(0);
  const lb = new Array(n).fill(0);
  for (let i = 0; i < n; i++) {
    const hl2 = (bars[i].High + bars[i].Low) / 2;
    const bu = hl2 + factor * atrArr[i];
    const bl = hl2 - factor * atrArr[i];
    if (i === 0) { ub[i] = bu; lb[i] = bl; dir[i] = 1; stVal[i] = bl; continue; }
    ub[i] = bu < ub[i - 1] || bars[i - 1].Close > ub[i - 1] ? bu : ub[i - 1];
    lb[i] = bl > lb[i - 1] || bars[i - 1].Close < lb[i - 1] ? bl : lb[i - 1];
    if (dir[i - 1] === 1) {
      if (bars[i].Close < lb[i]) { dir[i] = -1; stVal[i] = ub[i]; }
      else { dir[i] = 1; stVal[i] = lb[i]; }
    } else {
      if (bars[i].Close > ub[i]) { dir[i] = 1; stVal[i] = lb[i]; }
      else { dir[i] = -1; stVal[i] = ub[i]; }
    }
  }
  return { dir, stVal };
}

function donchianPrev(bars, period) {
  const n = bars.length;
  const hiOut = new Array(n).fill(0);
  const loOut = new Array(n).fill(0);
  for (let i = 0; i < n; i++) {
    if (i < period) { hiOut[i] = bars[i].High; loOut[i] = bars[i].Low; continue; }
    let hi = -Infinity, lo = Infinity;
    for (let j = i - period; j < i; j++) {
      if (bars[j].High > hi) hi = bars[j].High;
      if (bars[j].Low < lo) lo = bars[j].Low;
    }
    hiOut[i] = hi; loOut[i] = lo;
  }
  return { hiOut, loOut };
}

function asianRange(bars) {
  const n = bars.length;
  const aHi = new Array(n).fill(NaN);
  const aLo = new Array(n).fill(NaN);
  let curDay = "", hi = NaN, lo = NaN;
  for (let i = 0; i < n; i++) {
    if (bars[i].DateStr !== curDay) { curDay = bars[i].DateStr; hi = NaN; lo = NaN; }
    if (bars[i].HourUtc >= 0 && bars[i].HourUtc < 7) {
      hi = Number.isNaN(hi) ? bars[i].High : Math.max(hi, bars[i].High);
      lo = Number.isNaN(lo) ? bars[i].Low : Math.min(lo, bars[i].Low);
    }
    aHi[i] = hi; aLo[i] = lo;
  }
  return { aHi, aLo };
}

function computeAll(bars) {
  const closes = bars.map(b => b.Close);
  const { adx, plusDi, minusDi } = adxSeries(bars, 14);
  const { dir, stVal } = supertrend(bars, 10, 2.8);
  const { hiOut, loOut } = donchianPrev(bars, 20);
  const { aHi, aLo } = asianRange(bars);
  return {
    Ema20: ema(closes, 20),
    Ema50: ema(closes, 50),
    Ema200: ema(closes, 200),
    Rsi14: rsi(closes, 14),
    Atr14: atr(bars, 14),
    Adx14: adx,
    PlusDi14: plusDi,
    MinusDi14: minusDi,
    Vwap: sessionVwap(bars),
    SupertrendDir: dir,
    SupertrendVal: stVal,
    DonchianHigh20: hiOut,
    DonchianLow20: loOut,
    AsianHigh: aHi,
    AsianLow: aLo
  };
}

function r2(x) { return Math.round(x * 100) / 100; }

function computeProbabilityScore(b, atrVal, adxVal, ema50Val, ema200Val, action, isBreakout, timeframe) {
  let macro = "Mixed";
  if (b.Close > ema200Val && ema50Val > ema200Val) macro = "Uptrend";
  else if (b.Close < ema200Val && ema50Val < ema200Val) macro = "Downtrend";

  const withMacro = action === "AUTO"
    ? macro !== "Mixed"
    : (action === "BUY" && macro === "Uptrend") || (action === "SELL" && macro === "Downtrend");

  let score = 0;
  if (withMacro) score += 30;
  else if (macro !== "Mixed") score += 10;

  if (isBreakout) score += 25;
  else if (adxVal >= 28) score += 20;
  else score += 10;

  const is15m = String(timeframe).toLowerCase() === "15m";
  if (is15m) {
    if (atrVal <= 10.5) score += 25;
    else if (atrVal <= 12.5) score += 12;
  } else {
    if (atrVal <= 22.0) score += 25;
    else if (atrVal <= 28.0) score += 12;
  }

  if (b.HourUtc >= 11 && b.HourUtc <= 17) score += 20;
  else score += 8;

  const grade = score >= 75 ? "HIGH" : score >= 55 ? "MEDIUM" : "LOW";
  return { score, grade, macro };
}

function evaluateAt(strategyId, bars, ind, i, timeframe = "1h") {
  const b = bars[i];
  const close = b.Close;
  const atrVal = ind.Atr14[i];
  const adxVal = ind.Adx14[i];
  const pdi = ind.PlusDi14[i];
  const mdi = ind.MinusDi14[i];
  const rsiVal = ind.Rsi14[i];
  const ema20Val = ind.Ema20[i];
  const ema50Val = ind.Ema50[i];
  const ema200Val = ind.Ema200[i];
  const vwapVal = ind.Vwap[i];

  const evalObj = {
    Action: "NONE",
    StrategyId: strategyId,
    StrategyName: getStrategyName(strategyId),
    Timestamp: b.Timestamp,
    TimeUtc: b.TimeUtcStr,
    Price: r2(close),
    StopLoss: 0,
    TakeProfit: 0,
    RunnerTakeProfit: 0,
    RiskReward: 0,
    Atr: r2(atrVal),
    Adx: r2(adxVal),
    Rsi: r2(rsiVal),
    EmaFast: r2(ema20Val),
    EmaSlow: r2(ema50Val),
    EmaTrend: r2(ema200Val),
    Vwap: r2(vwapVal),
    MacroRegime: "Mixed",
    ProbabilityScore: 0,
    ProbabilityGrade: "LOW",
    Reason: "Waiting for setup criteria",
    Checklist: []
  };

  if (i < 205 || atrVal <= 0) return evalObj;

  const baseProb = computeProbabilityScore(b, atrVal, adxVal, ema50Val, ema200Val, "AUTO", true, timeframe);
  evalObj.MacroRegime = baseProb.macro;
  evalObj.ProbabilityScore = baseProb.score;
  evalObj.ProbabilityGrade = baseProb.grade;

  if (strategyId === "dual_gold_15m") {
    const is15m = String(timeframe).toLowerCase() === "15m";
    const brk = evaluateAt("london_ny_breakout", bars, ind, i, timeframe);
    const pbk = evaluateAt("ema_vwap_adx_rsi", bars, ind, i, timeframe);

    const macroOk = !is15m || baseProb.macro !== "Mixed";
    const atrOk = !is15m || atrVal <= 12.5;
    const londonAdxOk = !is15m || b.HourUtc > 10 || adxVal >= 22.0;

    evalObj.Checklist.push({
      Name: "[Quality] Macro Regime (Non-Mixed)",
      Passed: macroOk,
      Detail: `${baseProb.macro} (EMA50=${evalObj.EmaSlow}, EMA200=${evalObj.EmaTrend})`
    });
    if (is15m) {
      evalObj.Checklist.push({ Name: "[Quality] 15m Volatility Cap (ATR <= $12.50)", Passed: atrOk, Detail: `ATR = $${evalObj.Atr}` });
      evalObj.Checklist.push({ Name: "[Quality] London Open Guard (ADX >= 22 if <11 UTC)", Passed: londonAdxOk, Detail: `${b.HmUtc} UTC, ADX=${evalObj.Adx}` });
    }
    for (const c of brk.Checklist) evalObj.Checklist.push({ Name: "[Breakout] " + c.Name, Passed: c.Passed, Detail: c.Detail });
    for (const c of pbk.Checklist) evalObj.Checklist.push({ Name: "[Pullback] " + c.Name, Passed: c.Passed, Detail: c.Detail });

    let chosen = null, isBreak = false;
    if (brk.Action === "BUY" || brk.Action === "SELL") { chosen = brk; isBreak = true; }
    else if (pbk.Action === "BUY" || pbk.Action === "SELL") { chosen = pbk; isBreak = false; }

    if (chosen) {
      const sigProb = computeProbabilityScore(b, atrVal, adxVal, ema50Val, ema200Val, chosen.Action, isBreak, timeframe);
      evalObj.MacroRegime = sigProb.macro;
      evalObj.ProbabilityScore = sigProb.score;
      evalObj.ProbabilityGrade = sigProb.grade;
      if (is15m && (!macroOk || !atrOk || !londonAdxOk || sigProb.score < 55)) {
        evalObj.Action = "NONE";
        evalObj.Reason = `Filtered setup (Score=${sigProb.score}/100, Macro=${sigProb.macro}, ATR=$${evalObj.Atr}, ADX=${evalObj.Adx})`;
      } else {
        evalObj.Action = chosen.Action;
        evalObj.StopLoss = chosen.StopLoss;
        evalObj.TakeProfit = chosen.TakeProfit;
        evalObj.RunnerTakeProfit = sigProb.score >= 75 ? r2(chosen.Action === "BUY" ? close + 4.5 * atrVal : close - 4.5 * atrVal) : 0;
        evalObj.RiskReward = chosen.RiskReward;
        evalObj.Reason = `[${isBreak ? "Breakout" : "Pullback"} • ${sigProb.grade} ${sigProb.score}/100] ${chosen.Reason}`;
      }
    } else {
      evalObj.Reason = `Monitoring Breakout + Pullback (${baseProb.macro} regime • Current Score ${baseProb.score}/100 ${baseProb.grade})`;
    }
    return evalObj;
  }

  if (strategyId === "ema_vwap_adx_rsi") {
    const inSession = b.HourUtc >= 7 && b.HourUtc <= 17;
    const adxOk = adxVal > 20;
    const bullTrend = ema20Val > ema50Val && close > vwapVal && pdi > mdi;
    const bearTrend = ema20Val < ema50Val && close < vwapVal && mdi > pdi;
    const bullPb = rsiVal >= 38 && rsiVal <= 56 && close > b.Open;
    const bearPb = rsiVal >= 44 && rsiVal <= 62 && close < b.Open;
    evalObj.Checklist.push({ Name: "Active Session (07-17 UTC)", Passed: inSession, Detail: `${b.HmUtc} UTC` });
    evalObj.Checklist.push({ Name: "Trend Strength (ADX > 20)", Passed: adxOk, Detail: `ADX = ${evalObj.Adx}` });
    evalObj.Checklist.push({ Name: "EMA20 vs EMA50 + VWAP", Passed: bullTrend || bearTrend, Detail: bullTrend ? "Bullish alignment" : bearTrend ? "Bearish alignment" : "Mixed" });
    evalObj.Checklist.push({ Name: "RSI Pullback & Candle Trigger", Passed: (bullTrend && bullPb) || (bearTrend && bearPb), Detail: `RSI = ${evalObj.Rsi}` });
    if (inSession && adxOk && bullTrend && bullPb) {
      evalObj.Action = "BUY"; evalObj.StopLoss = r2(close - 1.5 * atrVal); evalObj.TakeProfit = r2(close + 3.0 * atrVal); evalObj.RiskReward = 2.0;
      evalObj.Reason = `Bullish EMA20>EMA50 & above VWAP, ADX=${evalObj.Adx}, RSI pullback=${evalObj.Rsi}`;
    } else if (inSession && adxOk && bearTrend && bearPb) {
      evalObj.Action = "SELL"; evalObj.StopLoss = r2(close + 1.5 * atrVal); evalObj.TakeProfit = r2(close - 3.0 * atrVal); evalObj.RiskReward = 2.0;
      evalObj.Reason = `Bearish EMA20<EMA50 & below VWAP, ADX=${evalObj.Adx}, RSI pullback=${evalObj.Rsi}`;
    }
  } else if (strategyId === "london_ny_breakout") {
    const is15m = String(timeframe).toLowerCase() === "15m";
    const inWin = b.HourUtc >= 7 && b.HourUtc <= 15;
    const aHi = ind.AsianHigh[i], aLo = ind.AsianLow[i];
    const hasRange = !Number.isNaN(aHi) && !Number.isNaN(aLo) && aHi - aLo > 0.5 * atrVal;
    const rngAtr = hasRange ? (aHi - aLo) / atrVal : 0;
    const distEma = Math.abs(close - ema50Val) / atrVal;
    const adxOk = adxVal > 18;
    const antiEx = !is15m || (adxVal <= 45 && rngAtr <= 9.0 && distEma <= 4.5);
    const bullBreak = hasRange && bars[i - 1].Close <= aHi && close > aHi && close > ema50Val;
    const bearBreak = hasRange && bars[i - 1].Close >= aLo && close < aLo && close < ema50Val;
    const tpMult = is15m ? 3.0 : 3.75;
    const rrr = is15m ? 2.0 : 2.5;
    evalObj.Checklist.push({ Name: "London/NY Window (07-15 UTC)", Passed: inWin, Detail: `${b.HmUtc} UTC` });
    evalObj.Checklist.push({ Name: "Valid Asian Range", Passed: hasRange, Detail: hasRange ? `${r2(aLo)} - ${r2(aHi)}` : "No range yet" });
    evalObj.Checklist.push({ Name: "Trend Strength (ADX > 18)", Passed: adxOk, Detail: `ADX = ${evalObj.Adx}` });
    if (is15m) evalObj.Checklist.push({ Name: "15m Anti-Exhaustion Guard", Passed: antiEx, Detail: `Rng=${rngAtr.toFixed(1)}x, DistEMA=${distEma.toFixed(1)}x, ADX=${adxVal.toFixed(1)}` });
    evalObj.Checklist.push({ Name: "Range Breakout + EMA50 Filter", Passed: bullBreak || bearBreak, Detail: bullBreak ? "Broke Asian High" : bearBreak ? "Broke Asian Low" : "Inside range" });
    if (inWin && hasRange && adxOk && antiEx && bullBreak) {
      evalObj.Action = "BUY"; evalObj.StopLoss = r2(close - 1.5 * atrVal); evalObj.TakeProfit = r2(close + tpMult * atrVal); evalObj.RiskReward = rrr;
      evalObj.Reason = `London/NY breakout above Asian High ${r2(aHi)} with EMA50 & ADX=${evalObj.Adx}`;
    } else if (inWin && hasRange && adxOk && antiEx && bearBreak) {
      evalObj.Action = "SELL"; evalObj.StopLoss = r2(close + 1.5 * atrVal); evalObj.TakeProfit = r2(close - tpMult * atrVal); evalObj.RiskReward = rrr;
      evalObj.Reason = `London/NY breakdown below Asian Low ${r2(aLo)} with EMA50 & ADX=${evalObj.Adx}`;
    }
  } else if (strategyId === "supertrend_ema_adx") {
    const d = ind.SupertrendDir[i], pd = ind.SupertrendDir[i - 1];
    const flipBull = pd === -1 && d === 1, flipBear = pd === 1 && d === -1;
    const adxOk = adxVal > 18;
    const bullMacro = close > ema200Val && ema50Val > ema200Val;
    const bearMacro = close < ema200Val && ema50Val < ema200Val;
    evalObj.Checklist.push({ Name: "Trend Strength (ADX > 18)", Passed: adxOk, Detail: `ADX = ${evalObj.Adx}` });
    evalObj.Checklist.push({ Name: "Macro Filter (Price & EMA50 vs EMA200)", Passed: bullMacro || bearMacro, Detail: bullMacro ? "Bullish macro" : bearMacro ? "Bearish macro" : "Counter-trend / flat" });
    evalObj.Checklist.push({ Name: "Supertrend(10,2.8) Flip", Passed: flipBull || flipBear, Detail: `Dir=${d === 1 ? "BULL" : "BEAR"} @ ${r2(ind.SupertrendVal[i])}` });
    if (adxOk && bullMacro && flipBull) {
      evalObj.Action = "BUY"; evalObj.StopLoss = r2(close - 1.5 * atrVal); evalObj.TakeProfit = r2(close + 3.0 * atrVal); evalObj.RiskReward = 2.0;
      evalObj.Reason = `Supertrend flipped BULL above EMA200 with ADX=${evalObj.Adx}`;
    } else if (adxOk && bearMacro && flipBear) {
      evalObj.Action = "SELL"; evalObj.StopLoss = r2(close + 1.5 * atrVal); evalObj.TakeProfit = r2(close - 3.0 * atrVal); evalObj.RiskReward = 2.0;
      evalObj.Reason = `Supertrend flipped BEAR below EMA200 with ADX=${evalObj.Adx}`;
    }
  } else if (strategyId === "donchian_trend_breakout") {
    const dHi = ind.DonchianHigh20[i], dLo = ind.DonchianLow20[i];
    const adxOk = adxVal > 20;
    const bullTrend = ema50Val > ema200Val && pdi > mdi;
    const bearTrend = ema50Val < ema200Val && mdi > pdi;
    const bullBreak = close > dHi && bars[i - 1].Close <= ind.DonchianHigh20[i - 1];
    const bearBreak = close < dLo && bars[i - 1].Close >= ind.DonchianLow20[i - 1];
    evalObj.Checklist.push({ Name: "Trend Strength (ADX > 20)", Passed: adxOk, Detail: `ADX = ${evalObj.Adx}` });
    evalObj.Checklist.push({ Name: "EMA50 vs EMA200 + DI", Passed: bullTrend || bearTrend, Detail: bullTrend ? "Bullish trend" : bearTrend ? "Bearish trend" : "No trend alignment" });
    evalObj.Checklist.push({ Name: "Donchian 20 Breakout", Passed: bullBreak || bearBreak, Detail: `Channel ${r2(dLo)} - ${r2(dHi)}` });
    if (adxOk && bullTrend && bullBreak) {
      evalObj.Action = "BUY"; evalObj.StopLoss = r2(close - 1.5 * atrVal); evalObj.TakeProfit = r2(close + 3.0 * atrVal); evalObj.RiskReward = 2.0;
      evalObj.Reason = `Donchian 20 high breakout (${r2(dHi)}) with EMA50>EMA200 & ADX=${evalObj.Adx}`;
    } else if (adxOk && bearTrend && bearBreak) {
      evalObj.Action = "SELL"; evalObj.StopLoss = r2(close + 1.5 * atrVal); evalObj.TakeProfit = r2(close - 3.0 * atrVal); evalObj.RiskReward = 2.0;
      evalObj.Reason = `Donchian 20 low breakdown (${r2(dLo)}) with EMA50<EMA200 & ADX=${evalObj.Adx}`;
    }
  }
  return evalObj;
}

function makeBar(tsSec, o, h, l, c, v) {
  const dt = new Date(tsSec * 1000);
  const iso = dt.toISOString();
  return {
    Timestamp: tsSec,
    DateStr: iso.slice(0, 10),
    HmUtc: iso.slice(11, 16),
    HourUtc: dt.getUTCHours(),
    TimeUtcStr: `${iso.slice(0, 10)} ${iso.slice(11, 16)} UTC`,
    Open: Number(o),
    High: Number(h),
    Low: Number(l),
    Close: Number(c),
    Volume: Number(v || 0)
  };
}

async function fetchYahooBars(interval) {
  const range = interval === "15m" ? "30d" : "60d";
  const url = `https://query1.finance.yahoo.com/v8/finance/chart/GC=F?interval=${interval}&range=${range}`;
  const resp = await fetch(url, { headers: { "User-Agent": "Mozilla/5.0" } });
  if (!resp.ok) throw new Error(`Yahoo fetch failed: ${resp.status}`);
  const data = await resp.json();
  const res = data.chart.result[0];
  const ts = res.timestamp || [];
  const q = res.indicators.quote[0];
  const bars = [];
  for (let i = 0; i < ts.length; i++) {
    if (q.open[i] == null || q.high[i] == null || q.low[i] == null || q.close[i] == null) continue;
    bars.push(makeBar(ts[i], q.open[i], q.high[i], q.low[i], q.close[i], q.volume ? q.volume[i] : 0));
  }
  return bars;
}

async function fetchSpotPrice() {
  try {
    const resp = await fetch("https://api.gold-api.com/price/XAU");
    if (!resp.ok) return null;
    const data = await resp.json();
    return data && data.price > 100 ? Number(data.price) : null;
  } catch { return null; }
}

async function fetchOandaBars(token, env, interval) {
  const base = env === "live" ? "https://api-fxtrade.oanda.com" : "https://api-fxpractice.oanda.com";
  const gran = interval === "15m" ? "M15" : "H1";
  const resp = await fetch(`${base}/v3/instruments/XAU_USD/candles?granularity=${gran}&count=500&price=M`, {
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" }
  });
  if (!resp.ok) throw new Error(`OANDA API error ${resp.status}`);
  const data = await resp.json();
  return (data.candles || [])
    .filter(c => c.mid)
    .map(c => makeBar(Math.floor(Date.parse(c.time) / 1000), c.mid.o, c.mid.h, c.mid.l, c.mid.c, c.volume));
}

async function getMarketFeed({ interval = "15m", feedMode = "spot_sync", oandaToken = "", oandaEnv = "practice" }) {
  const tok = oandaToken || process.env.OANDA_API_TOKEN || "";
  if (feedMode === "oanda" && tok) {
    const bars = await fetchOandaBars(tok, oandaEnv, interval);
    return {
      symbol: "OANDA:XAU_USD",
      feedMode: "oanda",
      feedLabel: `Native OANDA REST v20 (${oandaEnv})`,
      basisOffset: 0,
      oandaConfigured: true,
      bars
    };
  }
  const bars = await fetchYahooBars(interval);
  let basis = 0, label = "COMEX Futures (GC=F)", symbol = "GC=F";
  if (feedMode !== "futures" && bars.length > 0) {
    const spot = await fetchSpotPrice();
    if (spot !== null) {
      basis = r2(spot - bars[bars.length - 1].Close);
      for (const b of bars) {
        b.Open = r2(b.Open + basis);
        b.High = r2(b.High + basis);
        b.Low = r2(b.Low + basis);
        b.Close = r2(b.Close + basis);
      }
      label = `Spot XAU/USD Synced (OANDA/MT5 Aligned, Basis ${basis})`;
      symbol = "XAUUSD (Spot)";
    }
  }
  return { symbol, feedMode, feedLabel: label, basisOffset: basis, oandaConfigured: Boolean(tok), bars };
}

function loadBacktestResults() {
  try {
    const p = path.join(process.cwd(), "public", "backtest_results.json");
    if (fs.existsSync(p)) return JSON.parse(fs.readFileSync(p, "utf8"));
  } catch {}
  return [];
}

module.exports = {
  STRATEGY_IDS,
  getStrategyName,
  computeAll,
  evaluateAt,
  getMarketFeed,
  loadBacktestResults
};
