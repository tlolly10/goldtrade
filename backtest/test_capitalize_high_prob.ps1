$ErrorActionPreference = "Stop"
$RootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
. (Join-Path $RootDir "src\GoldDataFetcher.ps1")

$d15 = Get-GoldBars -Symbol "GC=F" -Interval "15m" -Range "30d"
$bars = $d15.Bars
$ind = [GoldSignalMonitor.Indicators]::ComputeAll($bars)

function Run-CapitalizeTest {
    param([string]$Label, [double]$MedRisk, [double]$HighRisk, [double]$EliteRisk, [double]$HighTpMult, [bool]$UsePartialRunner)
    $eq = 100.0; $pk = 100.0; $dd = 0.0; $inPos = $false
    $side = ""; $en = 0.0; $sl = 0.0; $tp1 = 0.0; $tp2 = 0.0; $qty = 0.0; $qtyRem = 0.0; $partialHit = $false
    $w = 0; $l = 0; $gw = 0.0; $gl = 0.0
    $n = $bars.Length

    for ($i = 205; $i -lt $n; $i++) {
        $b = $bars[$i]
        if ($inPos) {
            if ($UsePartialRunner -and -not $partialHit) {
                if ($side -eq "BUY" -and $b.Low -le $sl) {
                    $pnl = ($sl - $en) * $qty - 0.40 * $qty
                    $eq += $pnl; $l++; $gl += [math]::Abs($pnl); $inPos = $false
                } elseif ($side -eq "BUY" -and $b.High -ge $tp1) {
                    $half = $qty * 0.5
                    $pnl1 = ($tp1 - $en) * $half - 0.40 * $half
                    $eq += $pnl1; $gw += $pnl1
                    $qtyRem = $qty - $half; $partialHit = $true; $sl = $en + 0.5 # move runner SL to breakeven+spread
                } elseif ($side -eq "SELL" -and $b.High -ge $sl) {
                    $pnl = ($en - $sl) * $qty - 0.40 * $qty
                    $eq += $pnl; $l++; $gl += [math]::Abs($pnl); $inPos = $false
                } elseif ($side -eq "SELL" -and $b.Low -le $tp1) {
                    $half = $qty * 0.5
                    $pnl1 = ($en - $tp1) * $half - 0.40 * $half
                    $eq += $pnl1; $gw += $pnl1
                    $qtyRem = $qty - $half; $partialHit = $true; $sl = $en - 0.5
                }
            }
            if ($inPos) {
                $qUse = if ($UsePartialRunner -and $partialHit) { $qtyRem } else { $qty }
                $tgt = if ($UsePartialRunner -and $partialHit) { $tp2 } else { $tp1 }
                $ex = $false; $px = 0.0
                if ($side -eq "BUY") { if ($b.Low -le $sl) { $px = $sl; $ex = $true } elseif ($b.High -ge $tgt) { $px = $tgt; $ex = $true } }
                else { if ($b.High -ge $sl) { $px = $sl; $ex = $true } elseif ($b.Low -le $tgt) { $px = $tgt; $ex = $true } }
                if ($ex) {
                    $raw = if ($side -eq "BUY") { ($px - $en) * $qUse } else { ($en - $px) * $qUse }
                    $pnl = $raw - 0.40 * $qUse
                    $eq += $pnl
                    if ($pnl -gt 0 -or $partialHit) { $w++; if ($pnl -gt 0) { $gw += $pnl } else { $gl += [math]::Abs($pnl) } }
                    else { $l++; $gl += [math]::Abs($pnl) }
                    $inPos = $false
                }
            }
            if ($eq -gt $pk) { $pk = $eq }
            $d = ($pk - $eq) / $pk * 100.0; if ($d -gt $dd) { $dd = $d }
            if (-not $inPos) { continue }
        }

        if (-not $inPos) {
            $sig = [GoldSignalMonitor.StrategyEvaluator]::EvaluateAt("dual_gold_15m", $bars, $ind, $i, "15m")
            if ($sig.Action -eq "BUY" -or $sig.Action -eq "SELL") {
                $sc = $sig.ProbabilityScore
                $rPct = if ($sc -ge 85) { $EliteRisk } elseif ($sc -ge 75) { $HighRisk } else { $MedRisk }
                $atr = $ind.Atr14[$i]
                $tpMult = if ($sc -ge 75) { $HighTpMult } else { 3.0 }

                $inPos = $true; $side = $sig.Action; $en = $sig.Price; $sl = $sig.StopLoss
                $tp1 = if ($side -eq "BUY") { $en + $tpMult * $atr } else { $en - $tpMult * $atr }
                $tp2 = if ($side -eq "BUY") { $en + 4.5 * $atr } else { $en - 4.5 * $atr }
                $qty = ($eq * $rPct) / [math]::Abs($en - $sl)
                $qtyRem = $qty; $partialHit = $false
            }
        }
    }
    $tot = $w + $l
    $wr = if ($tot -gt 0) { [math]::Round($w * 100.0 / $tot, 1) } else { 0 }
    $pf = if ($gl -gt 0) { [math]::Round($gw / $gl, 2) } else { 0 }
    Write-Output ("{0,-42} | Trades={1,2} (W={2,2},L={3,2}) | Win%={4,5}% | PF={5,4} | `$100->`${6,6} (+{7,5}%) | MaxDD={8,4}%" -f `
        $Label, $tot, $w, $l, $wr, $pf, [math]::Round($eq,2), [math]::Round($eq-100,2), [math]::Round($dd,2))
}

# Print individual HIGH (>=75) trades first so user sees exact 80-100% score breakdown
Write-Output "=== INDIVIDUAL SCORE TIER PERFORMANCE (15M FILTERED DUAL, 30D) ==="
$t85w=0;$t85l=0;$t75w=0;$t75l=0;$t55w=0;$t55l=0
$inP=$false;$sd="";$slv=0;$tpv=0;$scv=0
for ($i=205;$i -lt $bars.Length;$i++) {
    $b=$bars[$i]
    if ($inP) {
        $o=""
        if ($sd -eq "BUY") { if ($b.Low -le $slv){$o="L"} elseif ($b.High -ge $tpv){$o="W"} }
        else { if ($b.High -ge $slv){$o="L"} elseif ($b.Low -le $tpv){$o="W"} }
        if ($o -ne "") {
            if ($scv -ge 85) { if($o -eq "W"){$t85w++}else{$t85l++} }
            elseif ($scv -ge 75) { if($o -eq "W"){$t75w++}else{$t75l++} }
            else { if($o -eq "W"){$t55w++}else{$t55l++} }
            $inP=$false; continue
        }
    }
    if (-not $inP) {
        $sg = [GoldSignalMonitor.StrategyEvaluator]::EvaluateAt("dual_gold_15m", $bars, $ind, $i, "15m")
        if ($sg.Action -eq "BUY" -or $sg.Action -eq "SELL") { $inP=$true;$sd=$sg.Action;$slv=$sg.StopLoss;$tpv=$sg.TakeProfit;$scv=$sg.ProbabilityScore }
    }
}
Write-Output ("  Score 85-100 (Elite): {0}/{1} wins ({2}%)" -f $t85w, ($t85w+$t85l), [math]::Round($t85w*100/($t85w+$t85l),1))
Write-Output ("  Score 75-84  (High) : {0}/{1} wins ({2}%)" -f $t75w, ($t75w+$t75l), [math]::Round($t75w*100/([math]::Max(1,$t75w+$t75l)),1))
Write-Output ("  Score 55-74  (Med)  : {0}/{1} wins ({2}%)" -f $t55w, ($t55w+$t55l), [math]::Round($t55w*100/([math]::Max(1,$t55w+$t55l)),1))

Write-Output "`n=== CAPITALIZATION STRATEGIES ON `$100 (15M, 30D) ==="
Run-CapitalizeTest "Flat 1% Risk (1:2 RRR)"                0.01 0.01 0.01 3.0 $false
Run-CapitalizeTest "Flat 2% Risk (1:2 RRR)"                0.02 0.02 0.02 3.0 $false
Run-CapitalizeTest "Tiered Risk: Med 1% | High 2% | 85+ 3%" 0.01 0.02 0.03 3.0 $false
Run-CapitalizeTest "Tiered Risk: Med 1% | High 3% | 85+ 4%" 0.01 0.03 0.04 3.0 $false
Run-CapitalizeTest "Tiered (1/2/3%) + 1:2.5 TP on High"    0.01 0.02 0.03 3.75 $false
Run-CapitalizeTest "Tiered (1/2/3%) + 50% TP@1:2 & Runner" 0.01 0.02 0.03 3.0 $true
