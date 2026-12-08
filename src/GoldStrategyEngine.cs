using System;
using System.Collections.Generic;

namespace GoldSignalMonitor
{
    public class Bar
    {
        public long Timestamp { get; set; }
        public DateTime TimeUtc { get; set; }
        public double Open { get; set; }
        public double High { get; set; }
        public double Low { get; set; }
        public double Close { get; set; }
        public double Volume { get; set; }
    }

    public class ConditionCheck
    {
        public string Name { get; set; }
        public bool Passed { get; set; }
        public string Detail { get; set; }
    }

    public class SignalEvaluation
    {
        public string Action { get; set; } // "BUY", "SELL", "NONE"
        public string StrategyId { get; set; }
        public string StrategyName { get; set; }
        public long Timestamp { get; set; }
        public string TimeUtc { get; set; }
        public double Price { get; set; }
        public double StopLoss { get; set; }
        public double TakeProfit { get; set; }
        public double RunnerTakeProfit { get; set; }
        public double RiskReward { get; set; }
        public double Atr { get; set; }
        public double Adx { get; set; }
        public double Rsi { get; set; }
        public double EmaFast { get; set; }
        public double EmaSlow { get; set; }
        public double EmaTrend { get; set; }
        public double Vwap { get; set; }
        public string MacroRegime { get; set; }
        public int ProbabilityScore { get; set; }
        public string ProbabilityGrade { get; set; }
        public string Reason { get; set; }
        public List<ConditionCheck> Checklist { get; set; }
    }

    public class SignalGradeResult
    {
        public string Outcome { get; set; }
        public double ExitPrice { get; set; }
        public string ExitTimeUtc { get; set; }
        public double RMultiple { get; set; }
        public double PnlPct { get; set; }
    }

    public class TradeRecord
    {
        public string Side { get; set; }
        public string EntryTimeUtc { get; set; }
        public string ExitTimeUtc { get; set; }
        public double EntryPrice { get; set; }
        public double ExitPrice { get; set; }
        public double StopLoss { get; set; }
        public double TakeProfit { get; set; }
        public double PnlDollars { get; set; }
        public double RMultiple { get; set; }
        public string Outcome { get; set; }
    }

    public class BacktestMetrics
    {
        public string StrategyId { get; set; }
        public string StrategyName { get; set; }
        public int TotalTrades { get; set; }
        public int Wins { get; set; }
        public int Losses { get; set; }
        public double WinRatePct { get; set; }
        public double ProfitFactor { get; set; }
        public double NetReturnPct { get; set; }
        public double MaxDrawdownPct { get; set; }
        public double ExpectancyR { get; set; }
        public double OutOfSampleReturnPct { get; set; }
        public double OutOfSampleProfitFactor { get; set; }
        public int OutOfSampleTrades { get; set; }
        public double CompositeScore { get; set; }
        public List<TradeRecord> RecentTrades { get; set; }
    }

    public class IndicatorSeries
    {
        public double[] Ema20 { get; set; }
        public double[] Ema50 { get; set; }
        public double[] Ema200 { get; set; }
        public double[] Rsi14 { get; set; }
        public double[] Atr14 { get; set; }
        public double[] Adx14 { get; set; }
        public double[] PlusDi14 { get; set; }
        public double[] MinusDi14 { get; set; }
        public double[] Vwap { get; set; }
        public int[] SupertrendDir { get; set; }
        public double[] SupertrendVal { get; set; }
        public double[] DonchianHigh20 { get; set; }
        public double[] DonchianLow20 { get; set; }
        public double[] AsianHigh { get; set; }
        public double[] AsianLow { get; set; }
    }

    public static class Indicators
    {
        public static double[] Ema(double[] values, int period)
        {
            int n = values.Length;
            double[] result = new double[n];
            if (n == 0) return result;
            double k = 2.0 / (period + 1.0);
            result[0] = values[0];
            for (int i = 1; i < n; i++)
            {
                result[i] = values[i] * k + result[i - 1] * (1.0 - k);
            }
            return result;
        }

        public static double[] Rsi(double[] closes, int period)
        {
            int n = closes.Length;
            double[] rsi = new double[n];
            if (n <= period) return rsi;

            double gainSum = 0.0;
            double lossSum = 0.0;
            for (int i = 1; i <= period; i++)
            {
                double chg = closes[i] - closes[i - 1];
                if (chg > 0) gainSum += chg;
                else lossSum += -chg;
            }
            double avgGain = gainSum / period;
            double avgLoss = lossSum / period;
            rsi[period] = avgLoss == 0 ? 100.0 : 100.0 - (100.0 / (1.0 + avgGain / avgLoss));

            for (int i = period + 1; i < n; i++)
            {
                double chg = closes[i] - closes[i - 1];
                double gain = chg > 0 ? chg : 0.0;
                double loss = chg < 0 ? -chg : 0.0;
                avgGain = (avgGain * (period - 1) + gain) / period;
                avgLoss = (avgLoss * (period - 1) + loss) / period;
                if (avgLoss == 0) rsi[i] = 100.0;
                else if (avgGain == 0) rsi[i] = 0.0;
                else rsi[i] = 100.0 - (100.0 / (1.0 + avgGain / avgLoss));
            }
            return rsi;
        }

        public static double[] Atr(Bar[] bars, int period)
        {
            int n = bars.Length;
            double[] atr = new double[n];
            if (n == 0) return atr;
            double[] tr = new double[n];
            tr[0] = bars[0].High - bars[0].Low;
            for (int i = 1; i < n; i++)
            {
                double hl = bars[i].High - bars[i].Low;
                double hc = Math.Abs(bars[i].High - bars[i - 1].Close);
                double lc = Math.Abs(bars[i].Low - bars[i - 1].Close);
                tr[i] = Math.Max(hl, Math.Max(hc, lc));
            }
            if (n <= period) return tr;
            double sum = 0.0;
            for (int i = 0; i < period; i++) sum += tr[i];
            atr[period - 1] = sum / period;
            for (int i = period; i < n; i++)
            {
                atr[i] = (atr[i - 1] * (period - 1) + tr[i]) / period;
            }
            for (int i = 0; i < period - 1; i++) atr[i] = atr[period - 1];
            return atr;
        }

        public static void Adx(Bar[] bars, int period, out double[] adx, out double[] plusDi, out double[] minusDi)
        {
            int n = bars.Length;
            adx = new double[n];
            plusDi = new double[n];
            minusDi = new double[n];
            if (n <= period * 2) return;

            double[] tr = new double[n];
            double[] pdm = new double[n];
            double[] mdm = new double[n];

            for (int i = 1; i < n; i++)
            {
                double hl = bars[i].High - bars[i].Low;
                double hc = Math.Abs(bars[i].High - bars[i - 1].Close);
                double lc = Math.Abs(bars[i].Low - bars[i - 1].Close);
                tr[i] = Math.Max(hl, Math.Max(hc, lc));

                double up = bars[i].High - bars[i - 1].High;
                double down = bars[i - 1].Low - bars[i].Low;
                pdm[i] = (up > down && up > 0) ? up : 0.0;
                mdm[i] = (down > up && down > 0) ? down : 0.0;
            }

            double trRma = 0.0, pdmRma = 0.0, mdmRma = 0.0;
            for (int i = 1; i <= period; i++)
            {
                trRma += tr[i];
                pdmRma += pdm[i];
                mdmRma += mdm[i];
            }

            double[] dx = new double[n];
            for (int i = period; i < n; i++)
            {
                if (i > period)
                {
                    trRma = trRma - (trRma / period) + tr[i];
                    pdmRma = pdmRma - (pdmRma / period) + pdm[i];
                    mdmRma = mdmRma - (mdmRma / period) + mdm[i];
                }
                double pdi = trRma > 0 ? 100.0 * pdmRma / trRma : 0.0;
                double mdi = trRma > 0 ? 100.0 * mdmRma / trRma : 0.0;
                plusDi[i] = pdi;
                minusDi[i] = mdi;
                double sum = pdi + mdi;
                dx[i] = sum > 0 ? 100.0 * Math.Abs(pdi - mdi) / sum : 0.0;
            }

            double adxSum = 0.0;
            int adxStart = period * 2 - 1;
            for (int i = period; i <= adxStart; i++) adxSum += dx[i];
            adx[adxStart] = adxSum / period;
            for (int i = adxStart + 1; i < n; i++)
            {
                adx[i] = (adx[i - 1] * (period - 1) + dx[i]) / period;
            }
        }

        public static double[] SessionVwap(Bar[] bars)
        {
            int n = bars.Length;
            double[] vwap = new double[n];
            double cumPv = 0.0;
            double cumVol = 0.0;
            DateTime currentDay = DateTime.MinValue;

            for (int i = 0; i < n; i++)
            {
                DateTime day = bars[i].TimeUtc.Date;
                if (day != currentDay)
                {
                    currentDay = day;
                    cumPv = 0.0;
                    cumVol = 0.0;
                }
                double tp = (bars[i].High + bars[i].Low + bars[i].Close) / 3.0;
                double vol = bars[i].Volume > 0 ? bars[i].Volume : 1.0;
                cumPv += tp * vol;
                cumVol += vol;
                vwap[i] = cumVol > 0 ? cumPv / cumVol : tp;
            }
            return vwap;
        }

        public static void Supertrend(Bar[] bars, int atrPeriod, double factor, out int[] dir, out double[] stVal)
        {
            int n = bars.Length;
            dir = new int[n];
            stVal = new double[n];
            double[] atr = Atr(bars, atrPeriod);
            double[] upperBand = new double[n];
            double[] lowerBand = new double[n];

            for (int i = 0; i < n; i++)
            {
                double hl2 = (bars[i].High + bars[i].Low) / 2.0;
                double basicUpper = hl2 + factor * atr[i];
                double basicLower = hl2 - factor * atr[i];

                if (i == 0)
                {
                    upperBand[i] = basicUpper;
                    lowerBand[i] = basicLower;
                    dir[i] = 1;
                    stVal[i] = lowerBand[i];
                    continue;
                }

                upperBand[i] = (basicUpper < upperBand[i - 1] || bars[i - 1].Close > upperBand[i - 1])
                    ? basicUpper : upperBand[i - 1];
                lowerBand[i] = (basicLower > lowerBand[i - 1] || bars[i - 1].Close < lowerBand[i - 1])
                    ? basicLower : lowerBand[i - 1];

                if (dir[i - 1] == 1)
                {
                    if (bars[i].Close < lowerBand[i])
                    {
                        dir[i] = -1;
                        stVal[i] = upperBand[i];
                    }
                    else
                    {
                        dir[i] = 1;
                        stVal[i] = lowerBand[i];
                    }
                }
                else
                {
                    if (bars[i].Close > upperBand[i])
                    {
                        dir[i] = 1;
                        stVal[i] = lowerBand[i];
                    }
                    else
                    {
                        dir[i] = -1;
                        stVal[i] = upperBand[i];
                    }
                }
            }
        }

        public static void DonchianPrev(Bar[] bars, int period, out double[] highOut, out double[] lowOut)
        {
            int n = bars.Length;
            highOut = new double[n];
            lowOut = new double[n];
            for (int i = 0; i < n; i++)
            {
                if (i < period)
                {
                    highOut[i] = bars[i].High;
                    lowOut[i] = bars[i].Low;
                    continue;
                }
                double hi = double.MinValue;
                double lo = double.MaxValue;
                for (int j = i - period; j < i; j++)
                {
                    if (bars[j].High > hi) hi = bars[j].High;
                    if (bars[j].Low < lo) lo = bars[j].Low;
                }
                highOut[i] = hi;
                lowOut[i] = lo;
            }
        }

        public static void AsianRange(Bar[] bars, out double[] asianHi, out double[] asianLo)
        {
            int n = bars.Length;
            asianHi = new double[n];
            asianLo = new double[n];
            DateTime curDay = DateTime.MinValue;
            double hi = double.NaN;
            double lo = double.NaN;

            for (int i = 0; i < n; i++)
            {
                DateTime utc = bars[i].TimeUtc;
                if (utc.Date != curDay)
                {
                    curDay = utc.Date;
                    hi = double.NaN;
                    lo = double.NaN;
                }
                if (utc.Hour >= 0 && utc.Hour < 7)
                {
                    hi = double.IsNaN(hi) ? bars[i].High : Math.Max(hi, bars[i].High);
                    lo = double.IsNaN(lo) ? bars[i].Low : Math.Min(lo, bars[i].Low);
                }
                asianHi[i] = hi;
                asianLo[i] = lo;
            }
        }

        public static IndicatorSeries ComputeAll(Bar[] bars)
        {
            int n = bars.Length;
            double[] closes = new double[n];
            for (int i = 0; i < n; i++) closes[i] = bars[i].Close;

            double[] adx, pdi, mdi;
            Adx(bars, 14, out adx, out pdi, out mdi);

            int[] stDir;
            double[] stVal;
            Supertrend(bars, 10, 2.8, out stDir, out stVal);

            double[] dHi, dLo;
            DonchianPrev(bars, 20, out dHi, out dLo);

            double[] aHi, aLo;
            AsianRange(bars, out aHi, out aLo);

            return new IndicatorSeries
            {
                Ema20 = Ema(closes, 20),
                Ema50 = Ema(closes, 50),
                Ema200 = Ema(closes, 200),
                Rsi14 = Rsi(closes, 14),
                Atr14 = Atr(bars, 14),
                Adx14 = adx,
                PlusDi14 = pdi,
                MinusDi14 = mdi,
                Vwap = SessionVwap(bars),
                SupertrendDir = stDir,
                SupertrendVal = stVal,
                DonchianHigh20 = dHi,
                DonchianLow20 = dLo,
                AsianHigh = aHi,
                AsianLow = aLo
            };
        }
    }

    public static class StrategyEvaluator
    {
        public static string[] StrategyIds = new string[]
        {
            "dual_gold_15m",
            "london_ny_breakout",
            "ema_vwap_adx_rsi",
            "donchian_trend_breakout",
            "supertrend_ema_adx"
        };

        public static string GetStrategyName(string id)
        {
            switch (id)
            {
                case "dual_gold_15m": return "Dual-Strategy: Asian Breakout + EMA/VWAP Pullback";
                case "ema_vwap_adx_rsi": return "EMA 20/50 + VWAP + ADX + RSI Pullback";
                case "supertrend_ema_adx": return "Supertrend (10,2.8) + EMA 200 + ADX";
                case "london_ny_breakout": return "London/NY Asian-Range Breakout + EMA 50";
                case "donchian_trend_breakout": return "Donchian 20 Breakout + EMA 50/200 + ADX";
                default: return id;
            }
        }

        public static SignalEvaluation EvaluateAt(string strategyId, Bar[] bars, IndicatorSeries ind, int i, string timeframe = "1h")
        {
            Bar b = bars[i];
            double close = b.Close;
            double atr = ind.Atr14[i];
            double adx = ind.Adx14[i];
            double pdi = ind.PlusDi14[i];
            double mdi = ind.MinusDi14[i];
            double rsi = ind.Rsi14[i];
            double ema20 = ind.Ema20[i];
            double ema50 = ind.Ema50[i];
            double ema200 = ind.Ema200[i];
            double vwap = ind.Vwap[i];

            var eval = new SignalEvaluation
            {
                Action = "NONE",
                StrategyId = strategyId,
                StrategyName = GetStrategyName(strategyId),
                Timestamp = b.Timestamp,
                TimeUtc = b.TimeUtc.ToString("yyyy-MM-dd HH:mm 'UTC'"),
                Price = Math.Round(close, 2),
                Atr = Math.Round(atr, 2),
                Adx = Math.Round(adx, 2),
                Rsi = Math.Round(rsi, 2),
                EmaFast = Math.Round(ema20, 2),
                EmaSlow = Math.Round(ema50, 2),
                EmaTrend = Math.Round(ema200, 2),
                Vwap = Math.Round(vwap, 2),
                MacroRegime = "Mixed",
                ProbabilityScore = 0,
                ProbabilityGrade = "LOW",
                Checklist = new List<ConditionCheck>(),
                Reason = "Waiting for setup criteria"
            };

            if (i < 205 || atr <= 0) return eval;

            string baseMacro;
            string baseGrade;
            int baseScore = ComputeProbabilityScore(b, atr, adx, ema50, ema200, "AUTO", true, timeframe, out baseMacro, out baseGrade);
            eval.MacroRegime = baseMacro;
            eval.ProbabilityScore = baseScore;
            eval.ProbabilityGrade = baseGrade;

            if (strategyId == "dual_gold_15m")
            {
                bool is15m = string.Equals(timeframe, "15m", StringComparison.OrdinalIgnoreCase);
                var brk = EvaluateAt("london_ny_breakout", bars, ind, i, timeframe);
                var pbk = EvaluateAt("ema_vwap_adx_rsi", bars, ind, i, timeframe);

                bool macroOk = !is15m || baseMacro != "Mixed";
                bool atrOk = !is15m || atr <= 12.5;
                bool londonAdxOk = !is15m || b.TimeUtc.Hour > 10 || adx >= 22.0;

                eval.Checklist.Add(new ConditionCheck { Name = "[Quality] Macro Regime (Non-Mixed)", Passed = macroOk, Detail = baseMacro + " (EMA50=" + eval.EmaSlow + ", EMA200=" + eval.EmaTrend + ")" });
                if (is15m)
                {
                    eval.Checklist.Add(new ConditionCheck { Name = "[Quality] 15m Volatility Cap (ATR <= $12.50)", Passed = atrOk, Detail = "ATR = $" + eval.Atr });
                    eval.Checklist.Add(new ConditionCheck { Name = "[Quality] London Open Guard (ADX >= 22 if <11 UTC)", Passed = londonAdxOk, Detail = b.TimeUtc.ToString("HH:mm") + " UTC, ADX=" + eval.Adx });
                }

                foreach (var c in brk.Checklist)
                {
                    eval.Checklist.Add(new ConditionCheck { Name = "[Breakout] " + c.Name, Passed = c.Passed, Detail = c.Detail });
                }
                foreach (var c in pbk.Checklist)
                {
                    eval.Checklist.Add(new ConditionCheck { Name = "[Pullback] " + c.Name, Passed = c.Passed, Detail = c.Detail });
                }

                string candAction = "NONE";
                bool isBreak = false;
                SignalEvaluation chosen = null;

                if (brk.Action == "BUY" || brk.Action == "SELL")
                {
                    candAction = brk.Action;
                    isBreak = true;
                    chosen = brk;
                }
                else if (pbk.Action == "BUY" || pbk.Action == "SELL")
                {
                    candAction = pbk.Action;
                    isBreak = false;
                    chosen = pbk;
                }

                if (chosen != null)
                {
                    string sigMacro, sigGrade;
                    int sigScore = ComputeProbabilityScore(b, atr, adx, ema50, ema200, candAction, isBreak, timeframe, out sigMacro, out sigGrade);
                    eval.MacroRegime = sigMacro;
                    eval.ProbabilityScore = sigScore;
                    eval.ProbabilityGrade = sigGrade;

                    if (is15m && (!macroOk || !atrOk || !londonAdxOk || sigScore < 55))
                    {
                        eval.Action = "NONE";
                        eval.Reason = "Filtered setup (Score=" + sigScore + "/100, Macro=" + sigMacro + ", ATR=$" + eval.Atr + ", ADX=" + eval.Adx + ")";
                    }
                    else
                    {
                        eval.Action = chosen.Action;
                        eval.StopLoss = chosen.StopLoss;
                        eval.TakeProfit = chosen.TakeProfit;
                        eval.RunnerTakeProfit = sigScore >= 75
                            ? Math.Round(candAction == "BUY" ? close + 4.5 * atr : close - 4.5 * atr, 2)
                            : 0.0;
                        eval.RiskReward = chosen.RiskReward;
                        eval.Reason = "[" + (isBreak ? "Breakout" : "Pullback") + " • " + sigGrade + " " + sigScore + "/100] " + chosen.Reason;
                    }
                }
                else
                {
                    eval.Reason = "Monitoring Breakout + Pullback (" + baseMacro + " regime • Current Score " + baseScore + "/100 " + baseGrade + ")";
                }
                return eval;
            }

            if (strategyId == "ema_vwap_adx_rsi")
            {
                bool inSession = b.TimeUtc.Hour >= 7 && b.TimeUtc.Hour <= 17;
                bool adxOk = adx > 20.0;
                bool bullTrend = ema20 > ema50 && close > vwap && pdi > mdi;
                bool bearTrend = ema20 < ema50 && close < vwap && mdi > pdi;
                bool bullPullback = rsi >= 38.0 && rsi <= 56.0 && close > b.Open;
                bool bearPullback = rsi >= 44.0 && rsi <= 62.0 && close < b.Open;

                eval.Checklist.Add(new ConditionCheck { Name = "Active Session (07-17 UTC)", Passed = inSession, Detail = b.TimeUtc.ToString("HH:mm 'UTC'") });
                eval.Checklist.Add(new ConditionCheck { Name = "Trend Strength (ADX > 20)", Passed = adxOk, Detail = "ADX = " + eval.Adx });
                eval.Checklist.Add(new ConditionCheck { Name = "EMA20 vs EMA50 + VWAP", Passed = bullTrend || bearTrend, Detail = bullTrend ? "Bullish alignment" : (bearTrend ? "Bearish alignment" : "Mixed") });
                eval.Checklist.Add(new ConditionCheck { Name = "RSI Pullback & Candle Trigger", Passed = (bullTrend && bullPullback) || (bearTrend && bearPullback), Detail = "RSI = " + eval.Rsi });

                if (inSession && adxOk && bullTrend && bullPullback)
                {
                    eval.Action = "BUY";
                    eval.StopLoss = Math.Round(close - 1.5 * atr, 2);
                    eval.TakeProfit = Math.Round(close + 3.0 * atr, 2);
                    eval.RiskReward = 2.0;
                    eval.Reason = "Bullish EMA20>EMA50 & above VWAP, ADX=" + eval.Adx + ", RSI pullback=" + eval.Rsi;
                }
                else if (inSession && adxOk && bearTrend && bearPullback)
                {
                    eval.Action = "SELL";
                    eval.StopLoss = Math.Round(close + 1.5 * atr, 2);
                    eval.TakeProfit = Math.Round(close - 3.0 * atr, 2);
                    eval.RiskReward = 2.0;
                    eval.Reason = "Bearish EMA20<EMA50 & below VWAP, ADX=" + eval.Adx + ", RSI pullback=" + eval.Rsi;
                }
            }
            else if (strategyId == "supertrend_ema_adx")
            {
                int dir = ind.SupertrendDir[i];
                int prevDir = ind.SupertrendDir[i - 1];
                bool flipBull = prevDir == -1 && dir == 1;
                bool flipBear = prevDir == 1 && dir == -1;
                bool adxOk = adx > 18.0;
                bool bullMacro = close > ema200 && ema50 > ema200;
                bool bearMacro = close < ema200 && ema50 < ema200;

                eval.Checklist.Add(new ConditionCheck { Name = "Trend Strength (ADX > 18)", Passed = adxOk, Detail = "ADX = " + eval.Adx });
                eval.Checklist.Add(new ConditionCheck { Name = "Macro Filter (Price & EMA50 vs EMA200)", Passed = bullMacro || bearMacro, Detail = bullMacro ? "Bullish macro" : (bearMacro ? "Bearish macro" : "Counter-trend / flat") });
                eval.Checklist.Add(new ConditionCheck { Name = "Supertrend(10,2.8) Flip", Passed = flipBull || flipBear, Detail = "Dir=" + (dir == 1 ? "BULL" : "BEAR") + " @ " + Math.Round(ind.SupertrendVal[i], 2) });

                if (adxOk && bullMacro && flipBull)
                {
                    eval.Action = "BUY";
                    eval.StopLoss = Math.Round(close - 1.5 * atr, 2);
                    eval.TakeProfit = Math.Round(close + 3.0 * atr, 2);
                    eval.RiskReward = 2.0;
                    eval.Reason = "Supertrend flipped BULL above EMA200 with ADX=" + eval.Adx;
                }
                else if (adxOk && bearMacro && flipBear)
                {
                    eval.Action = "SELL";
                    eval.StopLoss = Math.Round(close + 1.5 * atr, 2);
                    eval.TakeProfit = Math.Round(close - 3.0 * atr, 2);
                    eval.RiskReward = 2.0;
                    eval.Reason = "Supertrend flipped BEAR below EMA200 with ADX=" + eval.Adx;
                }
            }
            else if (strategyId == "london_ny_breakout")
            {
                bool is15m = string.Equals(timeframe, "15m", StringComparison.OrdinalIgnoreCase);
                bool inBreakWindow = b.TimeUtc.Hour >= 7 && b.TimeUtc.Hour <= 15;
                double aHi = ind.AsianHigh[i];
                double aLo = ind.AsianLow[i];
                double rngAtr = (!double.IsNaN(aHi) && !double.IsNaN(aLo) && atr > 0) ? (aHi - aLo) / atr : 0.0;
                double distEmaAtr = atr > 0 ? Math.Abs(close - ema50) / atr : 0.0;
                bool hasRange = !double.IsNaN(aHi) && !double.IsNaN(aLo) && (aHi - aLo) > 0.5 * atr;
                bool adxOk = adx > 18.0;
                bool antiExhaustionOk = !is15m || (adx <= 45.0 && rngAtr <= 9.0 && distEmaAtr <= 4.5);
                bool bullBreak = hasRange && bars[i - 1].Close <= aHi && close > aHi && close > ema50;
                bool bearBreak = hasRange && bars[i - 1].Close >= aLo && close < aLo && close < ema50;
                double tpMult = is15m ? 3.0 : 3.75;
                double rrr = is15m ? 2.0 : 2.5;

                eval.Checklist.Add(new ConditionCheck { Name = "London/NY Window (07-15 UTC)", Passed = inBreakWindow, Detail = b.TimeUtc.ToString("HH:mm 'UTC'") });
                eval.Checklist.Add(new ConditionCheck { Name = "Valid Asian Range", Passed = hasRange, Detail = hasRange ? (Math.Round(aLo, 2) + " - " + Math.Round(aHi, 2)) : "No range yet" });
                eval.Checklist.Add(new ConditionCheck { Name = "Trend Strength (ADX > 18)", Passed = adxOk, Detail = "ADX = " + eval.Adx });
                if (is15m)
                {
                    eval.Checklist.Add(new ConditionCheck
                    {
                        Name = "15m Anti-Exhaustion Guard",
                        Passed = antiExhaustionOk,
                        Detail = string.Format("Rng={0:F1}x, DistEMA={1:F1}x, ADX={2:F1}", rngAtr, distEmaAtr, adx)
                    });
                }
                eval.Checklist.Add(new ConditionCheck { Name = "Range Breakout + EMA50 Filter", Passed = bullBreak || bearBreak, Detail = bullBreak ? "Broke Asian High" : (bearBreak ? "Broke Asian Low" : "Inside range") });

                if (inBreakWindow && hasRange && adxOk && antiExhaustionOk && bullBreak)
                {
                    eval.Action = "BUY";
                    eval.StopLoss = Math.Round(close - 1.5 * atr, 2);
                    eval.TakeProfit = Math.Round(close + tpMult * atr, 2);
                    eval.RiskReward = rrr;
                    eval.Reason = "London/NY breakout above Asian High " + Math.Round(aHi, 2) + " with EMA50 & ADX=" + eval.Adx;
                }
                else if (inBreakWindow && hasRange && adxOk && antiExhaustionOk && bearBreak)
                {
                    eval.Action = "SELL";
                    eval.StopLoss = Math.Round(close + 1.5 * atr, 2);
                    eval.TakeProfit = Math.Round(close - tpMult * atr, 2);
                    eval.RiskReward = rrr;
                    eval.Reason = "London/NY breakdown below Asian Low " + Math.Round(aLo, 2) + " with EMA50 & ADX=" + eval.Adx;
                }
            }
            else if (strategyId == "donchian_trend_breakout")
            {
                double dHi = ind.DonchianHigh20[i];
                double dLo = ind.DonchianLow20[i];
                bool adxOk = adx > 20.0;
                bool bullTrend = ema50 > ema200 && pdi > mdi;
                bool bearTrend = ema50 < ema200 && mdi > pdi;
                bool bullBreak = close > dHi && bars[i - 1].Close <= ind.DonchianHigh20[i - 1];
                bool bearBreak = close < dLo && bars[i - 1].Close >= ind.DonchianLow20[i - 1];

                eval.Checklist.Add(new ConditionCheck { Name = "Trend Strength (ADX > 20)", Passed = adxOk, Detail = "ADX = " + eval.Adx });
                eval.Checklist.Add(new ConditionCheck { Name = "EMA50 vs EMA200 + DI", Passed = bullTrend || bearTrend, Detail = bullTrend ? "Bullish trend" : (bearTrend ? "Bearish trend" : "No trend alignment") });
                eval.Checklist.Add(new ConditionCheck { Name = "Donchian 20 Breakout", Passed = bullBreak || bearBreak, Detail = "Channel " + Math.Round(dLo, 2) + " - " + Math.Round(dHi, 2) });

                if (adxOk && bullTrend && bullBreak)
                {
                    eval.Action = "BUY";
                    eval.StopLoss = Math.Round(close - 1.5 * atr, 2);
                    eval.TakeProfit = Math.Round(close + 3.0 * atr, 2);
                    eval.RiskReward = 2.0;
                    eval.Reason = "Donchian 20 high breakout (" + Math.Round(dHi, 2) + ") with EMA50>EMA200 & ADX=" + eval.Adx;
                }
                else if (adxOk && bearTrend && bearBreak)
                {
                    eval.Action = "SELL";
                    eval.StopLoss = Math.Round(close + 1.5 * atr, 2);
                    eval.TakeProfit = Math.Round(close - 3.0 * atr, 2);
                    eval.RiskReward = 2.0;
                    eval.Reason = "Donchian 20 low breakdown (" + Math.Round(dLo, 2) + ") with EMA50<EMA200 & ADX=" + eval.Adx;
                }
            }

            return eval;
        }

        public static int ComputeProbabilityScore(Bar b, double atr, double adx, double ema50, double ema200, string action, bool isBreakout, string timeframe, out string macro, out string grade)
        {
            if (b.Close > ema200 && ema50 > ema200) macro = "Uptrend";
            else if (b.Close < ema200 && ema50 < ema200) macro = "Downtrend";
            else macro = "Mixed";

            bool withMacro = false;
            if (action == "AUTO")
            {
                withMacro = (macro != "Mixed");
            }
            else
            {
                withMacro = (action == "BUY" && macro == "Uptrend") || (action == "SELL" && macro == "Downtrend");
            }

            int score = 0;
            // 1. Macro Regime Alignment (30 pts)
            if (withMacro) score += 30;
            else if (macro != "Mixed") score += 10;

            // 2. Setup Quality & Momentum (25 pts)
            if (isBreakout) score += 25;
            else if (adx >= 28.0) score += 20;
            else score += 10;

            // 3. Volatility Health (25 pts)
            bool is15m = string.Equals(timeframe, "15m", StringComparison.OrdinalIgnoreCase);
            if (is15m)
            {
                if (atr <= 10.5) score += 25;
                else if (atr <= 12.5) score += 12;
            }
            else
            {
                if (atr <= 22.0) score += 25;
                else if (atr <= 28.0) score += 12;
            }

            // 4. Session Timing (20 pts)
            if (b.TimeUtc.Hour >= 11 && b.TimeUtc.Hour <= 17) score += 20;
            else score += 8;

            grade = score >= 75 ? "HIGH" : (score >= 55 ? "MEDIUM" : "LOW");
            return score;
        }

        public static SignalGradeResult GradeSignalDetailed(Bar[] bars, long signalTimestamp, string action, double entryPrice, double sl, double tp, double riskPct = 0.02)
        {
            var res = new SignalGradeResult { Outcome = "OPEN", ExitPrice = 0.0, ExitTimeUtc = "--", RMultiple = 0.0, PnlPct = 0.0 };
            if (bars == null || bars.Length == 0 || sl <= 0 || tp <= 0 || signalTimestamp <= 0) return res;
            double stopDist = Math.Abs(entryPrice - sl);

            for (int i = 0; i < bars.Length; i++)
            {
                if (bars[i].Timestamp <= signalTimestamp) continue;
                double exitPx = 0.0;
                string outcome = "";
                if (action == "BUY")
                {
                    if (bars[i].Low <= sl) { exitPx = sl; outcome = "LOSS (SL)"; }
                    else if (bars[i].High >= tp) { exitPx = tp; outcome = "WIN (TP)"; }
                }
                else if (action == "SELL")
                {
                    if (bars[i].High >= sl) { exitPx = sl; outcome = "LOSS (SL)"; }
                    else if (bars[i].Low <= tp) { exitPx = tp; outcome = "WIN (TP)"; }
                }
                if (outcome != "")
                {
                    double rawDiff = action == "BUY" ? (exitPx - entryPrice) : (entryPrice - exitPx);
                    double rMult = stopDist > 0 ? Math.Round(rawDiff / stopDist, 2) : (outcome == "WIN (TP)" ? 2.0 : -1.0);
                    res.Outcome = outcome;
                    res.ExitPrice = Math.Round(exitPx, 2);
                    res.ExitTimeUtc = bars[i].TimeUtc.ToString("yyyy-MM-dd HH:mm 'UTC'");
                    res.RMultiple = rMult;
                    res.PnlPct = Math.Round(rMult * riskPct * 100.0, 2);
                    return res;
                }
            }
            return res;
        }

        public static string GradeSignalOutcome(Bar[] bars, long signalTimestamp, string action, double sl, double tp)
        {
            return GradeSignalDetailed(bars, signalTimestamp, action, sl > 0 && tp > 0 ? (sl + tp) / 2.0 : 0.0, sl, tp).Outcome;
        }
    }

    public static class Backtester
    {
        public static BacktestMetrics Run(string strategyId, Bar[] bars, double initialCapital = 10000.0, double riskPct = 0.01, double spreadCostPerOz = 0.40, string timeframe = "1h")
        {
            var ind = Indicators.ComputeAll(bars);
            int n = bars.Length;
            int startIdx = 205;
            int oosStartIdx = startIdx + (int)((n - startIdx) * 0.65);

            double equity = initialCapital;
            double peakEquity = initialCapital;
            double maxDd = 0.0;

            bool inPos = false;
            string side = "";
            double entryPrice = 0.0;
            double sl = 0.0;
            double tp = 0.0;
            double qtyOz = 0.0;
            string entryTime = "";
            int entryIdx = 0;

            double grossWin = 0.0;
            double grossLoss = 0.0;
            int wins = 0;
            int losses = 0;
            double totalR = 0.0;

            // Out of sample tracking
            double oosStartEq = initialCapital;
            bool oosCaptured = false;
            double oosGrossWin = 0.0;
            double oosGrossLoss = 0.0;
            int oosTrades = 0;

            var trades = new List<TradeRecord>();

            for (int i = startIdx; i < n; i++)
            {
                if (!oosCaptured && i >= oosStartIdx)
                {
                    oosStartEq = equity;
                    oosCaptured = true;
                }

                Bar b = bars[i];
                if (inPos)
                {
                    bool exited = false;
                    double exitPx = 0.0;
                    string outcome = "";

                    if (side == "BUY")
                    {
                        // Conservative: check Stop Loss before Take Profit if both hit same bar
                        if (b.Low <= sl)
                        {
                            exitPx = sl;
                            outcome = "SL";
                            exited = true;
                        }
                        else if (b.High >= tp)
                        {
                            exitPx = tp;
                            outcome = "TP";
                            exited = true;
                        }
                    }
                    else
                    {
                        if (b.High >= sl)
                        {
                            exitPx = sl;
                            outcome = "SL";
                            exited = true;
                        }
                        else if (b.Low <= tp)
                        {
                            exitPx = tp;
                            outcome = "TP";
                            exited = true;
                        }
                    }

                    if (exited)
                    {
                        double rawPnl = side == "BUY" ? (exitPx - entryPrice) * qtyOz : (entryPrice - exitPx) * qtyOz;
                        double cost = spreadCostPerOz * qtyOz;
                        double pnl = rawPnl - cost;
                        double riskDollars = Math.Abs(entryPrice - sl) * qtyOz;
                        double rMult = riskDollars > 0 ? pnl / riskDollars : 0.0;

                        equity += pnl;
                        if (equity > peakEquity) peakEquity = equity;
                        double dd = peakEquity > 0 ? ((peakEquity - equity) / peakEquity) * 100.0 : 0.0;
                        if (dd > maxDd) maxDd = dd;

                        if (pnl > 0) { wins++; grossWin += pnl; }
                        else { losses++; grossLoss += Math.Abs(pnl); }
                        totalR += rMult;

                        if (entryIdx >= oosStartIdx)
                        {
                            oosTrades++;
                            if (pnl > 0) oosGrossWin += pnl;
                            else oosGrossLoss += Math.Abs(pnl);
                        }

                        trades.Add(new TradeRecord
                        {
                            Side = side,
                            EntryTimeUtc = entryTime,
                            ExitTimeUtc = b.TimeUtc.ToString("yyyy-MM-dd HH:mm"),
                            EntryPrice = Math.Round(entryPrice, 2),
                            ExitPrice = Math.Round(exitPx, 2),
                            StopLoss = Math.Round(sl, 2),
                            TakeProfit = Math.Round(tp, 2),
                            PnlDollars = Math.Round(pnl, 2),
                            RMultiple = Math.Round(rMult, 2),
                            Outcome = outcome
                        });

                        inPos = false;
                        continue;
                    }
                }

                if (!inPos)
                {
                    var sig = StrategyEvaluator.EvaluateAt(strategyId, bars, ind, i, timeframe);
                    if (sig.Action == "BUY" || sig.Action == "SELL")
                    {
                        double stopDist = Math.Abs(sig.Price - sig.StopLoss);
                        if (stopDist > 0.1)
                        {
                            inPos = true;
                            side = sig.Action;
                            entryPrice = sig.Price;
                            sl = sig.StopLoss;
                            tp = sig.TakeProfit;
                            qtyOz = (equity * riskPct) / stopDist;
                            entryTime = b.TimeUtc.ToString("yyyy-MM-dd HH:mm");
                            entryIdx = i;
                        }
                    }
                }
            }

            int total = wins + losses;
            double pf = grossLoss > 0 ? grossWin / grossLoss : (grossWin > 0 ? 9.99 : 0.0);
            double oosPf = oosGrossLoss > 0 ? oosGrossWin / oosGrossLoss : (oosGrossWin > 0 ? 9.99 : 0.0);
            double netRet = ((equity - initialCapital) / initialCapital) * 100.0;
            double oosRet = oosStartEq > 0 ? ((equity - oosStartEq) / oosStartEq) * 100.0 : 0.0;
            double winRate = total > 0 ? (wins * 100.0 / total) : 0.0;
            double expR = total > 0 ? (totalR / total) : 0.0;

            // Composite score favors profit factor, positive OOS performance, low drawdown, and sufficient sample size (>=12 trades)
            double sampleFactor = total < 12 ? (total / 25.0) : 1.0;
            double cappedPf = Math.Min(pf, 4.0);
            double cappedOosPf = Math.Min(oosPf, 4.0);
            double score = ((cappedPf * 25.0) + (cappedOosPf * 20.0) + (netRet * 1.5) + (oosRet * 1.5) - (maxDd * 1.2)) * sampleFactor;

            int recentCount = Math.Min(100, trades.Count);
            var recent = trades.GetRange(trades.Count - recentCount, recentCount);

            return new BacktestMetrics
            {
                StrategyId = strategyId,
                StrategyName = StrategyEvaluator.GetStrategyName(strategyId),
                TotalTrades = total,
                Wins = wins,
                Losses = losses,
                WinRatePct = Math.Round(winRate, 1),
                ProfitFactor = Math.Round(pf, 2),
                NetReturnPct = Math.Round(netRet, 2),
                MaxDrawdownPct = Math.Round(maxDd, 2),
                ExpectancyR = Math.Round(expR, 2),
                OutOfSampleReturnPct = Math.Round(oosRet, 2),
                OutOfSampleProfitFactor = Math.Round(oosPf, 2),
                OutOfSampleTrades = oosTrades,
                CompositeScore = Math.Round(score, 2),
                RecentTrades = recent
            };
        }
    }
}
