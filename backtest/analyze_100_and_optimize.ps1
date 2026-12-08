$ErrorActionPreference = "Stop"
$RootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
. (Join-Path $RootDir "src\GoldDataFetcher.ps1")

# Verify live monitor daemon
$st = $null
for ($k=0; $k -lt 15; $k++) {
    try { $st = Invoke-RestMethod -Uri "http://localhost:8765/api/state" -TimeoutSec 2; break } catch { Start-Sleep -Milliseconds 500 }
}
Write-Output ("Monitor live: " + ($null -ne $st) + " | 1h ATR=" + $st.currentEvaluation.Atr)

$d1h = Get-GoldBars -Symbol "GC=F" -Interval "1h" -Range "60d"
$d15 = Get-GoldBars -Symbol "GC=F" -Interval "15m" -Range "30d"
$ind1h = [GoldSignalMonitor.Indicators]::ComputeAll($d1h.Bars)
$ind15 = [GoldSignalMonitor.Indicators]::ComputeAll($d15.Bars)
$atr15 = [math]::Round($ind15.Atr14[$d15.Bars.Length - 1], 2)
Write-Output ("15m latest ATR=" + $atr15)

Write-Output "`n--- `$100 STARTING BALANCE COMPOUNDING SIMULATION ---"
foreach ($tf in @( @{name="1h (60d)"; bars=$d1h.Bars}, @{name="15m (30d)"; bars=$d15.Bars} )) {
    foreach ($risk in @(0.01, 0.02, 0.03)) {
        $m = [GoldSignalMonitor.Backtester]::Run("london_ny_breakout", $tf.bars, 100.0, $risk, 0.40)
        $endBal = [math]::Round(100.0 * (1.0 + $m.NetReturnPct / 100.0), 2)
        Write-Output ("`$100 | $($tf.name) | Risk=$($risk*100)% | End=`$$endBal | Ret=$($m.NetReturnPct)% | MaxDD=$($m.MaxDrawdownPct)% | WinRate=$($m.WinRatePct)% | PF=$($m.ProfitFactor)")
    }
}

function Test-BreakoutVariant {
    param([string]$Label, $Bars, $Ind, [double]$SlMult, [double]$TpMult, [bool]$UseVwap, [bool]$MoveBeAt1R)
    $n = $Bars.Length
    $equity = 100.0; $peak = 100.0; $maxDd = 0.0
    $inPos = $false; $side = ""; $entry = 0.0; $sl = 0.0; $tp = 0.0; $initRisk = 0.0; $qty = 0.0
    $wins = 0; $losses = 0; $bes = 0; $gw = 0.0; $gl = 0.0

    for ($i = 205; $i -lt $n; $i++) {
        $b = $Bars[$i]
        if ($inPos) {
            if ($MoveBeAt1R) {
                if ($side -eq "BUY" -and $b.High -ge ($entry + $initRisk) -and $sl -lt $entry) { $sl = $entry + 0.40 }
                if ($side -eq "SELL" -and $b.Low -le ($entry - $initRisk) -and $sl -gt $entry) { $sl = $entry - 0.40 }
            }
            $exited = $false; $exitPx = 0.0
            if ($side -eq "BUY") {
                if ($b.Low -le $sl) { $exitPx = $sl; $exited = $true }
                elseif ($b.High -ge $tp) { $exitPx = $tp; $exited = $true }
            } else {
                if ($b.High -ge $sl) { $exitPx = $sl; $exited = $true }
                elseif ($b.Low -le $tp) { $exitPx = $tp; $exited = $true }
            }
            if ($exited) {
                $raw = if ($side -eq "BUY") { ($exitPx - $entry) * $qty } else { ($entry - $exitPx) * $qty }
                $pnl = $raw - 0.40 * $qty
                $equity += $pnl
                if ($equity -gt $peak) { $peak = $equity }
                $dd = ($peak - $equity) / $peak * 100.0
                if ($dd -gt $maxDd) { $maxDd = $dd }
                if ($pnl -gt 0.05) { $wins++; $gw += $pnl }
                elseif ($pnl -lt -0.05) { $losses++; $gl += [math]::Abs($pnl) }
                else { $bes++ }
                $inPos = $false
                continue
            }
        }
        if (-not $inPos) {
            $atr = $Ind.Atr14[$i]; $adx = $Ind.Adx14[$i]; $ema50 = $Ind.Ema50[$i]; $vwap = $Ind.Vwap[$i]
            $aHi = $Ind.AsianHigh[$i]; $aLo = $Ind.AsianLow[$i]
            $inWin = ($b.TimeUtc.Hour -ge 7 -and $b.TimeUtc.Hour -le 15)
            $hasRng = (-not [double]::IsNaN($aHi)) -and (-not [double]::IsNaN($aLo)) -and (($aHi - $aLo) -gt 0.5 * $atr)
            if (-not $inWin -or -not $hasRng -or $adx -le 18.0 -or $atr -le 0) { continue }
            $bull = ($Bars[$i-1].Close -le $aHi) -and ($b.Close -gt $aHi) -and ($b.Close -gt $ema50) -and ((-not $UseVwap) -or ($b.Close -gt $vwap))
            $bear = ($Bars[$i-1].Close -ge $aLo) -and ($b.Close -lt $aLo) -and ($b.Close -lt $ema50) -and ((-not $UseVwap) -or ($b.Close -lt $vwap))
            if ($bull -or $bear) {
                $inPos = $true
                $side = if ($bull) { "BUY" } else { "SELL" }
                $entry = $b.Close
                $initRisk = $SlMult * $atr
                $sl = if ($bull) { $entry - $initRisk } else { $entry + $initRisk }
                $tp = if ($bull) { $entry + $TpMult * $atr } else { $entry - $TpMult * $atr }
                $qty = ($equity * 0.02) / $initRisk
            }
        }
    }
    $total = $wins + $losses + $bes
    $wr = if ($total -gt 0) { [math]::Round($wins * 100.0 / $total, 1) } else { 0 }
    $pf = if ($gl -gt 0) { [math]::Round($gw / $gl, 2) } else { 0 }
    $ret = [math]::Round($equity - 100.0, 2)
    return ("{0,-32} | Trades={1,2} (W={2},BE={3},L={4}) | Win%={5,5}% | PF={6,4} | `$100->`${7,6} (+{8,5}%) | MaxDD={9,4}%" -f `
        $Label, $total, $wins, $bes, $losses, $wr, $pf, [math]::Round($equity,2), $ret, [math]::Round($maxDd,2))
}

Write-Output "`n--- IMPROVEMENT VARIANTS ON `$100 @ 2% RISK (1H, 60D) ---"
Write-Output (Test-BreakoutVariant "Baseline (1:2 RRR)" $d1h.Bars $ind1h 1.5 3.0 $false $false)
Write-Output (Test-BreakoutVariant "+ VWAP Alignment (1:2 RRR)" $d1h.Bars $ind1h 1.5 3.0 $true $false)
Write-Output (Test-BreakoutVariant "+ Breakeven at +1R (1:2 RRR)" $d1h.Bars $ind1h 1.5 3.0 $false $true)
Write-Output (Test-BreakoutVariant "+ Higher RRR (1:2.5)" $d1h.Bars $ind1h 1.5 3.75 $false $false)
Write-Output (Test-BreakoutVariant "+ Higher WinRate RRR (1:1.5)" $d1h.Bars $ind1h 1.5 2.25 $false $false)

Write-Output "`n--- IMPROVEMENT VARIANTS ON `$100 @ 2% RISK (15M, 30D) ---"
Write-Output (Test-BreakoutVariant "Baseline (1:2 RRR)" $d15.Bars $ind15 1.5 3.0 $false $false)
Write-Output (Test-BreakoutVariant "+ VWAP Alignment (1:2 RRR)" $d15.Bars $ind15 1.5 3.0 $true $false)
Write-Output (Test-BreakoutVariant "+ Breakeven at +1R (1:2 RRR)" $d15.Bars $ind15 1.5 3.0 $false $true)
Write-Output (Test-BreakoutVariant "+ Higher RRR (1:2.5)" $d15.Bars $ind15 1.5 3.75 $false $false)
Write-Output (Test-BreakoutVariant "+ Higher WinRate RRR (1:1.5)" $d15.Bars $ind15 1.5 2.25 $false $false)
