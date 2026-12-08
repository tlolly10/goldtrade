$ErrorActionPreference = "Stop"
$RootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
. (Join-Path $RootDir "src\GoldDataFetcher.ps1")

function Test-Filtered {
    param([string]$Label, $Bars, [double]$TpMult, [double]$MaxRngAtr, [double]$MaxDistEma, [double]$MaxAdx)
    $ind = [GoldSignalMonitor.Indicators]::ComputeAll($Bars)
    $eq = 100.0; $pk = 100.0; $dd = 0.0; $inPos = $false; $side = ""; $en = 0.0; $sl = 0.0; $tp = 0.0; $qty = 0.0
    $w = 0; $l = 0; $gw = 0.0; $gl = 0.0
    $n = $Bars.Length; $oosIdx = 205 + [int](($n - 205) * 0.65); $oosEq = 100.0; $oosSet = $false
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
                if ($pnl -gt 0) { $w++; $gw += $pnl } else { $l++; $gl += [math]::Abs($pnl) }
                $inPos = $false; continue
            }
        }
        if (-not $inPos) {
            $atr = $ind.Atr14[$i]; $adx = $ind.Adx14[$i]; $ema50 = $ind.Ema50[$i]
            $aHi = $ind.AsianHigh[$i]; $aLo = $ind.AsianLow[$i]
            $inWin = ($b.TimeUtc.Hour -ge 7 -and $b.TimeUtc.Hour -le 15)
            $hasRng = (-not [double]::IsNaN($aHi)) -and (-not [double]::IsNaN($aLo)) -and (($aHi - $aLo) -gt 0.5 * $atr)
            if (-not $inWin -or -not $hasRng -or $adx -le 18.0 -or $adx -gt $MaxAdx -or $atr -le 0) { continue }
            if ((($aHi - $aLo) / $atr) -gt $MaxRngAtr) { continue }
            if (([math]::Abs($b.Close - $ema50) / $atr) -gt $MaxDistEma) { continue }
            $bull = ($Bars[$i - 1].Close -le $aHi) -and ($b.Close -gt $aHi) -and ($b.Close -gt $ema50)
            $bear = ($Bars[$i - 1].Close -ge $aLo) -and ($b.Close -lt $aLo) -and ($b.Close -lt $ema50)
            if ($bull -or $bear) {
                $inPos = $true; $side = if ($bull) { "BUY" } else { "SELL" }; $en = $b.Close
                $sl = if ($bull) { $en - 1.5 * $atr } else { $en + 1.5 * $atr }
                $tp = if ($bull) { $en + $TpMult * $atr } else { $en - $TpMult * $atr }
                $qty = ($eq * 0.02) / (1.5 * $atr)
            }
        }
    }
    $tot = $w + $l
    $wr = if ($tot -gt 0) { [math]::Round($w * 100.0 / $tot, 1) } else { 0 }
    $pf = if ($gl -gt 0) { [math]::Round($gw / $gl, 2) } else { 0 }
    $oosRet = [math]::Round(($eq - $oosEq) / $oosEq * 100.0, 2)
    Write-Output ("{0,-24} | Trades={1,2} (W={2},L={3}) | Win%={4,5}% | PF={5,4} | `$100->`${6,6} (+{7,5}%) | MaxDD={8,4}% | OOS={9}%" -f `
        $Label, $tot, $w, $l, $wr, $pf, [math]::Round($eq,2), [math]::Round($eq-100,2), [math]::Round($dd,2), $oosRet)
}

$d1h = Get-GoldBars -Symbol "GC=F" -Interval "1h" -Range "60d"
$d15 = Get-GoldBars -Symbol "GC=F" -Interval "15m" -Range "30d"

Test-Filtered "1H Baseline (1:2.5)" $d1h.Bars 3.75 999 999 999
Test-Filtered "1H + Anti-Exhaustion" $d1h.Bars 3.75 5.0 4.5 45.0
Test-Filtered "15M Baseline (1:2)" $d15.Bars 3.0 999 999 999
Test-Filtered "15M + Anti-Exhaustion" $d15.Bars 3.0 9.0 4.5 45.0
