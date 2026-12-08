$ErrorActionPreference = "Stop"
$RootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
. (Join-Path $RootDir "src\GoldDataFetcher.ps1")

function Score-Trade {
    param($Bars, $Ind, [int]$Idx, [string]$Action, [string]$SubStrategy, [string]$Tf)
    $b = $Bars[$Idx]
    $atr = $Ind.Atr14[$Idx]; $adx = $Ind.Adx14[$Idx]; $e50 = $Ind.Ema50[$Idx]; $e200 = $Ind.Ema200[$Idx]
    $macro = if ($b.Close -gt $e200 -and $e50 -gt $e200) { "Uptrend" }
             elseif ($b.Close -lt $e200 -and $e50 -lt $e200) { "Downtrend" }
             else { "Mixed" }
    $withMacro = (($Action -eq "BUY" -and $macro -eq "Uptrend") -or ($Action -eq "SELL" -and $macro -eq "Downtrend"))

    $score = 0
    # 1. Macro Regime Alignment (30 pts)
    if ($withMacro) { $score += 30 }
    elseif ($macro -ne "Mixed") { $score += 10 }

    # 2. Setup Quality (25 pts)
    if ($SubStrategy -eq "Breakout") { $score += 25 }
    elseif ($adx -ge 28.0) { $score += 20 }
    else { $score += 10 }

    # 3. Volatility Health (25 pts)
    if ($Tf -eq "15m") {
        if ($atr -le 10.5) { $score += 25 }
        elseif ($atr -le 12.5) { $score += 12 }
    } else {
        if ($atr -le 22.0) { $score += 25 }
        elseif ($atr -le 28.0) { $score += 12 }
    }

    # 4. Session Window (20 pts)
    if ($b.TimeUtc.Hour -ge 11 -and $b.TimeUtc.Hour -le 17) { $score += 20 }
    else { $score += 8 }

    $grade = if ($score -ge 75) { "HIGH" } elseif ($score -ge 55) { "MEDIUM" } else { "LOW" }
    return @{ Score = $score; Grade = $grade; Macro = $macro; WithMacro = $withMacro; ATR = $atr }
}

function Run-FilteredTest {
    param([string]$Label, $Bars, [string]$Tf, [int]$MinScore, [bool]$BlockMixed, [double]$MaxAtr)
    $ind = [GoldSignalMonitor.Indicators]::ComputeAll($Bars)
    $eq = 100.0; $pk = 100.0; $dd = 0.0; $inPos = $false; $side = ""; $en = 0.0; $sl = 0.0; $tp = 0.0; $qty = 0.0
    $w = 0; $l = 0; $gw = 0.0; $gl = 0.0; $curGrade = ""
    $n = $Bars.Length; $oosIdx = 205 + [int](($n - 205) * 0.65); $oosEq = 100.0; $oosSet = $false
    $gradeStats = @{ HIGH = @{w=0;l=0}; MEDIUM = @{w=0;l=0}; LOW = @{w=0;l=0} }

    for ($i = 205; $i -lt $n; $i++) {
        if (-not $oosSet -and $i -ge $oosIdx) { $oosEq = $eq; $oosSet = $true }
        $b = $Bars[$i]
        if ($inPos) {
            $ex = $false; $px = 0.0
            if ($side -eq "BUY") { if ($b.Low -le $sl) { $px = $sl; $ex = $true } elseif ($b.High -ge $tp) { $px = $tp; $ex = $true } }
            else { if ($b.High -ge $sl) { $px = $sl; $ex = $true } elseif ($b.Low -le $tp) { $px = $tp; $ex = $true } }
            if ($ex) {
                $raw = if ($side -eq "BUY") { ($px - $en) * $qty } else { ($en - $px) * $qty }
                $pnl = $raw - 0.40 * $qty
                $eq += $pnl; if ($eq -gt $pk) { $pk = $eq }
                $d = ($pk - $eq) / $pk * 100.0; if ($d -gt $dd) { $dd = $d }
                if ($pnl -gt 0) { $w++; $gw += $pnl; $gradeStats[$curGrade].w++ }
                else { $l++; $gl += [math]::Abs($pnl); $gradeStats[$curGrade].l++ }
                $inPos = $false; continue
            }
        }
        if (-not $inPos) {
            $sig = [GoldSignalMonitor.StrategyEvaluator]::EvaluateAt("dual_gold_15m", $Bars, $ind, $i, $Tf)
            if ($sig.Action -eq "BUY" -or $sig.Action -eq "SELL") {
                $sub = if ($sig.Reason.StartsWith("[Breakout]")) { "Breakout" } else { "Pullback" }
                $sc = Score-Trade $Bars $ind $i $sig.Action $sub $Tf
                if ($BlockMixed -and $sc.Macro -eq "Mixed") { continue }
                if ($sc.ATR -gt $MaxAtr) { continue }
                if ($sc.Score -lt $MinScore) { continue }

                $inPos = $true; $side = $sig.Action; $en = $sig.Price; $sl = $sig.StopLoss; $tp = $sig.TakeProfit
                $curGrade = $sc.Grade
                $qty = ($eq * 0.02) / [math]::Abs($en - $sl)
            }
        }
    }
    $tot = $w + $l
    $wr = if ($tot -gt 0) { [math]::Round($w * 100.0 / $tot, 1) } else { 0 }
    $pf = if ($gl -gt 0) { [math]::Round($gw / $gl, 2) } else { 0 }
    $oosRet = [math]::Round(($eq - $oosEq) / $oosEq * 100.0, 2)
    Write-Output ("{0,-36} | Trades={1,2} (W={2,2},L={3,2}) | Win%={4,5}% | PF={5,4} | `$100->`${6,6} (+{7,5}%) | DD={8,4}% | OOS={9}%" -f `
        $Label, $tot, $w, $l, $wr, $pf, [math]::Round($eq,2), [math]::Round($eq-100,2), [math]::Round($dd,2), $oosRet)
    if ($MinScore -eq 0 -and -not $BlockMixed) {
        foreach ($g in @("HIGH","MEDIUM","LOW")) {
            $gwCnt = $gradeStats[$g].w; $glCnt = $gradeStats[$g].l; $gtot = $gwCnt + $glCnt
            $gwr = if ($gtot -gt 0) { [math]::Round($gwCnt * 100.0 / $gtot, 1) } else { 0 }
            Write-Output ("    Grade {0,-6}: {1}/{2} wins ({3}%)" -f $g, $gwCnt, $gtot, $gwr)
        }
    }
}

$d15 = Get-GoldBars -Symbol "GC=F" -Interval "15m" -Range "30d"
$d1h = Get-GoldBars -Symbol "GC=F" -Interval "1h" -Range "60d"

Write-Output "=== 15M DUAL-STRATEGY (30D, 2% RISK ON `$100) ==="
Run-FilteredTest "Unfiltered Dual (Grade Breakdown)" $d15.Bars "15m" 0 $false 999
Run-FilteredTest "Block Mixed + ATR<=12.5" $d15.Bars "15m" 0 $true 12.5
Run-FilteredTest "Block Mixed + ATR<=12.5 + MinScore>=55" $d15.Bars "15m" 55 $true 12.5
Run-FilteredTest "HIGH PROBABILITY ONLY (Score>=75)" $d15.Bars "15m" 75 $true 12.5

Write-Output "`n=== 1H DUAL-STRATEGY (60D, 2% RISK ON `$100) ==="
Run-FilteredTest "Unfiltered Dual (Grade Breakdown)" $d1h.Bars "1h" 0 $false 999
Run-FilteredTest "Block Mixed + ATR<=28" $d1h.Bars "1h" 0 $true 28.0
Run-FilteredTest "HIGH+MEDIUM (Score>=55)" $d1h.Bars "1h" 55 $true 28.0
Run-FilteredTest "HIGH PROBABILITY ONLY (Score>=75)" $d1h.Bars "1h" 75 $true 28.0
