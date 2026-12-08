$ErrorActionPreference = "Stop"
$RootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
. (Join-Path $RootDir "src\GoldDataFetcher.ps1")

function Analyze-DualScenarios {
    param([string]$Label, $Bars, [string]$Tf)
    $ind = [GoldSignalMonitor.Indicators]::ComputeAll($Bars)
    $n = $Bars.Length
    $inPos = $false; $side = ""; $entry = 0.0; $sl = 0.0; $tp = 0.0; $feat = $null
    $records = @()

    for ($i = 205; $i -lt $n; $i++) {
        $b = $Bars[$i]
        if ($inPos) {
            $out = ""
            if ($side -eq "BUY") {
                if ($b.Low -le $sl) { $out = "LOSS" }
                elseif ($b.High -ge $tp) { $out = "WIN" }
            } else {
                if ($b.High -ge $sl) { $out = "LOSS" }
                elseif ($b.Low -le $tp) { $out = "WIN" }
            }
            if ($out -ne "") {
                $feat | Add-Member -NotePropertyName "Outcome" -NotePropertyValue $out
                $records += $feat
                $inPos = $false
                continue
            }
        }
        if (-not $inPos) {
            $sig = [GoldSignalMonitor.StrategyEvaluator]::EvaluateAt("dual_gold_15m", $Bars, $ind, $i, $Tf)
            if ($sig.Action -eq "BUY" -or $sig.Action -eq "SELL") {
                $sub = if ($sig.Reason.StartsWith("[Breakout]")) { "Breakout" } else { "Pullback" }
                $e50 = $ind.Ema50[$i]; $e200 = $ind.Ema200[$i]; $atr = $ind.Atr14[$i]
                $macro = if ($b.Close -gt $e200 -and $e50 -gt $e200) { "Uptrend" }
                         elseif ($b.Close -lt $e200 -and $e50 -lt $e200) { "Downtrend" }
                         else { "Mixed/Transition" }
                $alignedWithMacro = (($sig.Action -eq "BUY" -and $macro -eq "Uptrend") -or ($sig.Action -eq "SELL" -and $macro -eq "Downtrend"))

                # 14-bar Kaufman Efficiency Ratio (0 = pure chop, 1 = straight trend)
                $netMove = [math]::Abs($Bars[$i].Close - $Bars[$i - 14].Close)
                $sumMove = 0.0
                for ($k = $i - 13; $k -le $i; $k++) { $sumMove += [math]::Abs($Bars[$k].Close - $Bars[$k - 1].Close) }
                $er = if ($sumMove -gt 0) { [math]::Round($netMove / $sumMove, 2) } else { 0.0 }

                $sess = if ($b.TimeUtc.Hour -le 10) { "London (07-10)" }
                        elseif ($b.TimeUtc.Hour -le 12) { "Midday (11-12)" }
                        else { "NY Overlap (13-17)" }

                $inPos = $true; $side = $sig.Action; $entry = $sig.Price; $sl = $sig.StopLoss; $tp = $sig.TakeProfit
                $feat = [pscustomobject]@{
                    SubStrategy = $sub
                    Side = $side
                    Time = $b.TimeUtc.ToString("MM-dd HH:mm")
                    Session = $sess
                    Macro = $macro
                    WithMacro = $alignedWithMacro
                    ADX = [math]::Round($ind.Adx14[$i], 1)
                    RSI = [math]::Round($ind.Rsi14[$i], 1)
                    ATR = [math]::Round($atr, 2)
                    EffRatio = $er
                }
            }
        }
    }

    Write-Output "`n==================== $Label (Total=$($records.Count)) ===================="
    $records | Format-Table Outcome, SubStrategy, Side, Time, Session, Macro, WithMacro, ADX, RSI, ATR, EffRatio -AutoSize

    function Show-Bucket($title, $groupProp) {
        Write-Output "--- $title ---"
        $groups = $records | Group-Object $groupProp
        foreach ($g in $groups) {
            $tot = $g.Count
            $w = @($g.Group | Where-Object { $_.Outcome -eq "WIN" }).Count
            $wr = if ($tot -gt 0) { [math]::Round($w * 100.0 / $tot, 1) } else { 0 }
            Write-Output ("  {0,-22}: {1,2}/{2,2} wins ({3,5}%)" -f $g.Name, $w, $tot, $wr)
        }
    }

    Show-Bucket "By Sub-Strategy" "SubStrategy"
    Show-Bucket "By Macro Regime (EMA50 vs EMA200)" "Macro"
    Show-Bucket "With Macro vs Counter-Trend" "WithMacro"
    Show-Bucket "By Market Session (UTC)" "Session"

    foreach ($sub in @("Breakout", "Pullback")) {
        $subRecs = @($records | Where-Object { $_.SubStrategy -eq $sub })
        $subWins = @($subRecs | Where-Object { $_.Outcome -eq "WIN" })
        $subLoss = @($subRecs | Where-Object { $_.Outcome -eq "LOSS" })
        $avgW_adx = if ($subWins.Count) { [math]::Round(($subWins | Measure-Object ADX -Average).Average, 1) } else { 0 }
        $avgL_adx = if ($subLoss.Count) { [math]::Round(($subLoss | Measure-Object ADX -Average).Average, 1) } else { 0 }
        $avgW_er = if ($subWins.Count) { [math]::Round(($subWins | Measure-Object EffRatio -Average).Average, 2) } else { 0 }
        $avgL_er = if ($subLoss.Count) { [math]::Round(($subLoss | Measure-Object EffRatio -Average).Average, 2) } else { 0 }
        $avgW_atr = if ($subWins.Count) { [math]::Round(($subWins | Measure-Object ATR -Average).Average, 2) } else { 0 }
        $avgL_atr = if ($subLoss.Count) { [math]::Round(($subLoss | Measure-Object ATR -Average).Average, 2) } else { 0 }
        Write-Output ("  [$sub] WIN ($($subWins.Count)): Avg ADX=$avgW_adx, EffRatio=$avgW_er, ATR=$avgW_atr | LOSS ($($subLoss.Count)): Avg ADX=$avgL_adx, EffRatio=$avgL_er, ATR=$avgL_atr")
    }
}

$d15 = Get-GoldBars -Symbol "GC=F" -Interval "15m" -Range "30d"
Analyze-DualScenarios -Label "15M DUAL-STRATEGY (30D)" -Bars $d15.Bars -Tf "15m"
