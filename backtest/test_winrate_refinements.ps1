$ErrorActionPreference = "Stop"
$RootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
. (Join-Path $RootDir "src\GoldDataFetcher.ps1")

$d15 = Get-GoldBars -Symbol "GC=F" -Interval "15m" -Range "30d"
$bars = $d15.Bars
$ind = [GoldSignalMonitor.Indicators]::ComputeAll($bars)

function Test-Refinement {
    param([string]$Label, [double]$MinBodyPct, [double]$LondonMinAdx, [bool]$RsiConfirm)
    $eq = 100.0; $pk = 100.0; $dd = 0.0; $inPos = $false; $side = ""; $en = 0.0; $sl = 0.0; $tp = 0.0; $qty = 0.0
    $w = 0; $l = 0; $gw = 0.0; $gl = 0.0; $n = $bars.Length
    $oosIdx = 205 + [int](($n - 205) * 0.65); $oosEq = 100.0; $oosSet = $false

    for ($i = 205; $i -lt $n; $i++) {
        if (-not $oosSet -and $i -ge $oosIdx) { $oosEq = $eq; $oosSet = $true }
        $b = $bars[$i]
        if ($inPos) {
            $ex = $false; $px = 0.0
            if ($side -eq "BUY") { if ($b.Low -le $sl) { $px = $sl; $ex = $true } elseif ($b.High -ge $tp) { $px = $tp; $ex = $true } }
            else { if ($b.High -ge $sl) { $px = $sl; $ex = $true } elseif ($b.Low -le $tp) { $px = $tp; $ex = $true } }
            if ($ex) {
                $raw = if ($side -eq "BUY") { ($px - $en) * $qty } else { ($en - $px) * $qty }
                $pnl = $raw - 0.40 * $qty
                $eq += $pnl; if ($eq -gt $pk) { $pk = $eq }
                $d = ($pk - $eq) / $pk * 100.0; if ($d -gt $dd) { $dd = $d }
                if ($pnl -gt 0) { $w++; $gw += $pnl } else { $l++; $gl += [math]::Abs($pnl) }
                $inPos = $false; continue
            }
        }
        if (-not $inPos) {
            $sig = [GoldSignalMonitor.StrategyEvaluator]::EvaluateAt("dual_gold_15m", $bars, $ind, $i, "15m")
            if ($sig.Action -eq "BUY" -or $sig.Action -eq "SELL") {
                $rng = $b.High - $b.Low
                $bodyPct = if ($rng -gt 0) { [math]::Abs($b.Close - $b.Open) / $rng * 100.0 } else { 0 }
                if ($bodyPct -lt $MinBodyPct) { continue }
                if ($b.TimeUtc.Hour -le 10 -and $ind.Adx14[$i] -lt $LondonMinAdx) { continue }
                if ($RsiConfirm) {
                    if ($sig.Action -eq "BUY" -and ($ind.Rsi14[$i] -lt 48 -or $ind.Rsi14[$i] -gt 72)) { continue }
                    if ($sig.Action -eq "SELL" -and ($ind.Rsi14[$i] -gt 52 -or $ind.Rsi14[$i] -lt 25)) { continue }
                }
                $inPos = $true; $side = $sig.Action; $en = $sig.Price; $sl = $sig.StopLoss; $tp = $sig.TakeProfit
                $rPct = if ($sig.ProbabilityScore -ge 75) { 0.03 } else { 0.02 }
                $qty = ($eq * $rPct) / [math]::Abs($en - $sl)
            }
        }
    }
    $tot = $w + $l
    $wr = if ($tot -gt 0) { [math]::Round($w * 100.0 / $tot, 1) } else { 0 }
    $pf = if ($gl -gt 0) { [math]::Round($gw / $gl, 2) } else { 0 }
    $oosR = [math]::Round(($eq - $oosEq) / $oosEq * 100.0, 2)
    Write-Output ("{0,-36} | Trades={1,2} (W={2,2},L={3,2}) | Win%={4,5}% | PF={5,4} | `$100->`${6,6} (+{7,5}%) | DD={8,4}% | OOS={9}%" -f `
        $Label, $tot, $w, $l, $wr, $pf, [math]::Round($eq,2), [math]::Round($eq-100,2), [math]::Round($dd,2), $oosR)
}

Test-Refinement "Baseline Mixed (Med 2% / High 3%)" 0 18 $false
Test-Refinement "+ Candle Body >= 35%" 35 18 $false
Test-Refinement "+ London Open (07-10) ADX >= 22" 0 22 $false
Test-Refinement "+ RSI Momentum Guard" 0 18 $true
Test-Refinement "+ Body>=35% + LondonADX>=22" 35 22 $false
