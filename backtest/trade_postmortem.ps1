$ErrorActionPreference = "Stop"
$RootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
. (Join-Path $RootDir "src\GoldDataFetcher.ps1")

function Analyze-Trades {
    param([string]$Label, $Bars, [double]$TpMult)
    $ind = [GoldSignalMonitor.Indicators]::ComputeAll($Bars)
    $n = $Bars.Length
    $inPos = $false; $side = ""; $entry = 0.0; $sl = 0.0; $tp = 0.0; $entryIdx = 0
    $feat = $null
    $records = @()

    for ($i = 205; $i -lt $n; $i++) {
        $b = $Bars[$i]
        if ($inPos) {
            $outcome = ""
            if ($side -eq "BUY") {
                if ($b.Low -le $sl) { $outcome = "LOSS" }
                elseif ($b.High -ge $tp) { $outcome = "WIN" }
            } else {
                if ($b.High -ge $sl) { $outcome = "LOSS" }
                elseif ($b.Low -le $tp) { $outcome = "WIN" }
            }
            if ($outcome -ne "") {
                $feat | Add-Member -NotePropertyName "Outcome" -NotePropertyValue $outcome
                $feat | Add-Member -NotePropertyName "ExitTime" -NotePropertyValue $b.TimeUtc.ToString("yyyy-MM-dd HH:mm")
                $feat | Add-Member -NotePropertyName "BarsHeld" -NotePropertyValue ($i - $entryIdx)
                $records += $feat
                $inPos = $false
                continue
            }
        }
        if (-not $inPos) {
            $sig = [GoldSignalMonitor.StrategyEvaluator]::EvaluateAt("london_ny_breakout", $Bars, $ind, $i)
            if ($sig.Action -eq "BUY" -or $sig.Action -eq "SELL") {
                $atr = $ind.Atr14[$i]
                $aHi = $ind.AsianHigh[$i]; $aLo = $ind.AsianLow[$i]
                $rngAtr = [math]::Round(($aHi - $aLo) / $atr, 2)
                $distEma = [math]::Round([math]::Abs($b.Close - $ind.Ema50[$i]) / $atr, 2)
                $bodyPct = if (($b.High - $b.Low) -gt 0) { [math]::Round([math]::Abs($b.Close - $b.Open) / ($b.High - $b.Low) * 100, 0) } else { 0 }

                $inPos = $true
                $side = $sig.Action
                $entry = $sig.Price
                $sl = if ($side -eq "BUY") { $entry - 1.5 * $atr } else { $entry + 1.5 * $atr }
                $tp = if ($side -eq "BUY") { $entry + $TpMult * $atr } else { $entry - $TpMult * $atr }
                $entryIdx = $i

                $feat = [pscustomobject]@{
                    Side = $side
                    EntryTime = $b.TimeUtc.ToString("MM-dd HH:mm")
                    HourUtc = $b.TimeUtc.Hour
                    Entry = [math]::Round($entry, 1)
                    ADX = [math]::Round($ind.Adx14[$i], 1)
                    RSI = [math]::Round($ind.Rsi14[$i], 1)
                    RngATR = $rngAtr
                    DistEmaATR = $distEma
                    BodyPct = $bodyPct
                }
            }
        }
    }

    Write-Output "`n=== $Label (Total=$($records.Count)) ==="
    $records | Format-Table Outcome, Side, EntryTime, HourUtc, Entry, ADX, RSI, RngATR, DistEmaATR, BodyPct, BarsHeld -AutoSize

    $wins = @($records | Where-Object { $_.Outcome -eq "WIN" })
    $losses = @($records | Where-Object { $_.Outcome -eq "LOSS" })

    function Avg($arr, $prop) {
        if ($arr.Count -eq 0) { return 0 }
        return [math]::Round((($arr | Measure-Object -Property $prop -Average).Average), 2)
    }

    Write-Output "SUMMARY ($Label):"
    Write-Output ("  WINNERS ({0}): Avg ADX={1}, Avg RSI={2}, Avg AsianRng/ATR={3}, Avg DistEMA/ATR={4}, Avg Body%={5}, Avg BarsHeld={6}" -f `
        $wins.Count, (Avg $wins "ADX"), (Avg $wins "RSI"), (Avg $wins "RngATR"), (Avg $wins "DistEmaATR"), (Avg $wins "BodyPct"), (Avg $wins "BarsHeld"))
    Write-Output ("  LOSERS  ({0}): Avg ADX={1}, Avg RSI={2}, Avg AsianRng/ATR={3}, Avg DistEMA/ATR={4}, Avg Body%={5}, Avg BarsHeld={6}" -f `
        $losses.Count, (Avg $losses "ADX"), (Avg $losses "RSI"), (Avg $losses "RngATR"), (Avg $losses "DistEmaATR"), (Avg $losses "BodyPct"), (Avg $losses "BarsHeld"))

    $buyWins = @($wins | Where-Object { $_.Side -eq "BUY" }).Count
    $buyTot = @($records | Where-Object { $_.Side -eq "BUY" }).Count
    $sellWins = @($wins | Where-Object { $_.Side -eq "SELL" }).Count
    $sellTot = @($records | Where-Object { $_.Side -eq "SELL" }).Count
    Write-Output ("  SIDE BREAKDOWN: BUY={0}/{1} wins | SELL={2}/{3} wins" -f $buyWins, $buyTot, $sellWins, $sellTot)
}

$d1h = Get-GoldBars -Symbol "GC=F" -Interval "1h" -Range "60d"
$d15 = Get-GoldBars -Symbol "GC=F" -Interval "15m" -Range "30d"

Analyze-Trades -Label "1H (1:2.5 RRR)" -Bars $d1h.Bars -TpMult 3.75
Analyze-Trades -Label "15M (1:2 RRR)" -Bars $d15.Bars -TpMult 3.0
