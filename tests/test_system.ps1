$ErrorActionPreference = "Stop"
$TestsDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $TestsDir
. (Join-Path $RootDir "src\GoldDataFetcher.ps1")

$passed = 0
function Assert-True([bool]$Cond, [string]$Msg) {
    if (-not $Cond) { throw "ASSERTION FAILED: $Msg" }
    Write-Host "[PASS] $Msg" -ForegroundColor Green
    $script:passed++
}

Write-Host "1. Testing indicator & backtest engine on synthetic trending bars..." -ForegroundColor Cyan
$bars = New-Object System.Collections.Generic.List[GoldSignalMonitor.Bar]
$t0 = [datetime]::new(2026, 1, 1, 0, 0, 0, [System.DateTimeKind]::Utc)
$px = 3500.0
for ($i = 0; $i -lt 300; $i++) {
    $t = $t0.AddHours($i)
    $delta = if ($t.Hour -ge 7 -and $t.Hour -le 15) { 2.5 } else { 0.2 }
    $b = [GoldSignalMonitor.Bar]::new()
    $b.Timestamp = [long](($t - [datetime]::new(1970,1,1,0,0,0,[System.DateTimeKind]::Utc)).TotalSeconds)
    $b.TimeUtc = $t
    $b.Open = $px
    $b.High = $px + $delta + 1.2
    $b.Low = $px - 0.8
    $b.Close = $px + $delta
    $b.Volume = 1000
    $bars.Add($b)
    $px = $b.Close
}
$arr = $bars.ToArray()
$ind = [GoldSignalMonitor.Indicators]::ComputeAll($arr)
Assert-True ($ind.Ema20[250] -gt $ind.Ema50[250]) "EMA20 > EMA50 on uptrend"
Assert-True ($ind.Rsi14[250] -gt 50) "RSI > 50 on uptrend"
Assert-True ($ind.Atr14[250] -gt 0) "ATR > 0"
Assert-True ($ind.Adx14[250] -gt 20) "ADX > 20 on strong trend"

$bt = [GoldSignalMonitor.Backtester]::Run("london_ny_breakout", $arr, 10000, 0.01, 0.4, "1h")
Assert-True ($bt.TotalTrades -ge 0) "Backtester executed without error (Trades=$($bt.TotalTrades))"

$gradeWin = [GoldSignalMonitor.StrategyEvaluator]::GradeSignalOutcome($arr, $arr[240].Timestamp, "BUY", $arr[240].Close - 50.0, $arr[240].Close + 2.0)
Assert-True ($gradeWin -eq "WIN (TP)") "Outcome grader detected WIN (TP) on uptrend"

Write-Host "`n2. Testing live Gold (Spot XAUUSD & GC=F 15m) fetch & evaluation..." -ForegroundColor Cyan
$spotFeed = Get-GoldMarketFeed -Interval "15m" -FeedMode "spot_sync"
Assert-True ($spotFeed.Bars.Length -gt 50 -and $spotFeed.RegularMarketPrice -gt 1000) "Spot-synced XAUUSD feed returned $($spotFeed.Bars.Length) bars @ $($spotFeed.RegularMarketPrice)"
$live = Get-GoldBars -Symbol "GC=F" -Interval "15m" -Range "5d"
Assert-True ($live.Bars.Length -gt 50) "Fetched $($live.Bars.Length) live 15m GC=F bars"
$liveInd = [GoldSignalMonitor.Indicators]::ComputeAll($live.Bars)
$eval = [GoldSignalMonitor.StrategyEvaluator]::EvaluateAt("london_ny_breakout", $live.Bars, $liveInd, $live.Bars.Length - 1, "15m")
Assert-True ($eval.Price -gt 1000) "Evaluated latest Gold price: $($eval.Price)"
$hasGuard = ($eval.Checklist | Where-Object { $_.Name -eq "15m Anti-Exhaustion Guard" }).Count -eq 1
Assert-True $hasGuard "15m evaluation includes Anti-Exhaustion Guard checklist item"

$dualEval = [GoldSignalMonitor.StrategyEvaluator]::EvaluateAt("dual_gold_15m", $live.Bars, $liveInd, $live.Bars.Length - 1, "15m")
$hasDualBrk = ($dualEval.Checklist | Where-Object { $_.Name.StartsWith("[Breakout]") }).Count -ge 4
$hasDualPbk = ($dualEval.Checklist | Where-Object { $_.Name.StartsWith("[Pullback]") }).Count -ge 4
$hasQuality = ($dualEval.Checklist | Where-Object { $_.Name.StartsWith("[Quality]") }).Count -eq 3
Assert-True ($hasDualBrk -and $hasDualPbk -and $hasQuality) "Dual-Strategy includes Quality (Macro, ATR, London ADX), Breakout, and Pullback checks"
Assert-True ($dualEval.ProbabilityScore -ge 0 -and $dualEval.ProbabilityScore -le 100 -and @("HIGH","MEDIUM","LOW") -contains $dualEval.ProbabilityGrade) "Probability scoring returns $($dualEval.ProbabilityGrade) ($($dualEval.ProbabilityScore)/100)"
$pineText = Get-Content (Join-Path $RootDir "tradingview\gold_signal_strategy.pine") -Raw
Assert-True ($pineText.StartsWith("//@version=6") -and ($pineText -notmatch "when\s*=")) "Pine Script upgraded to v6 without deprecated v5 syntax"

$vercelFiles = @("vercel.json","package.json",".gitignore","api\_engine.js","api\state.js","api\scan.js","api\config.js","api\journal.js","api\webhook.js","public\index.html","public\journal.html","public\docs.html","public\backtest_results.json")
$allVercelExist = ($vercelFiles | Where-Object { -not (Test-Path (Join-Path $RootDir $_)) }).Count -eq 0
Assert-True $allVercelExist "All Vercel serverless API and static public/ deployment files present"

Write-Host "`n3. Testing live HTTP monitor server & TradingView webhook endpoint..." -ForegroundColor Cyan
$testPort = 18765
$sigLog = Join-Path $RootDir "monitor\signals_log.json"
$hadLog = Test-Path $sigLog
$origLog = if ($hadLog) { Get-Content $sigLog -Raw } else { $null }

$serverScript = Join-Path $RootDir "monitor\gold_monitor_server.ps1"
$proc = Start-Process -FilePath "powershell.exe" -ArgumentList @("-ExecutionPolicy", "Bypass", "-File", "`"$serverScript`"", "-Port", "$testPort", "-NoOpenBrowser") -PassThru -WindowStyle Hidden

try {
    $ready = $false
    for ($k = 0; $k -lt 25; $k++) {
        Start-Sleep -Milliseconds 500
        try {
            $st = Invoke-RestMethod -Uri "http://localhost:${testPort}/api/state" -TimeoutSec 2
            if ($st.symbol -match "XAUUSD|GC=F|OANDA") { $ready = $true; break }
        } catch {}
    }
    Assert-True $ready "HTTP monitor server started and responded on /api/state ($($st.symbol))"

    $htmlResp = Invoke-WebRequest -Uri "http://localhost:${testPort}/" -UseBasicParsing -TimeoutSec 5
    Assert-True ($htmlResp.StatusCode -eq 200 -and $htmlResp.Content -match "GOLD SIGNAL MONITOR" -and $htmlResp.Content -match 'href="/journal"' -and $htmlResp.Content -match 'href="/docs"' -and $htmlResp.Content -match "OANDA:XAUUSD" -and $htmlResp.Content -match "max-width: 768px" -and $htmlResp.Content -match "table-wrap") "Dashboard HTML served at / with Journal, Docs, OANDA chart, and mobile layout"

    $docsResp = Invoke-WebRequest -Uri "http://localhost:${testPort}/docs" -UseBasicParsing -TimeoutSec 5
    Assert-True ($docsResp.StatusCode -eq 200 -and $docsResp.Content -match "DOCUMENTATION" -and $docsResp.Content -match "How to Take a Trade") "Documentation guide served at /docs"

    $jHtml = Invoke-WebRequest -Uri "http://localhost:${testPort}/journal" -UseBasicParsing -TimeoutSec 5
    Assert-True ($jHtml.StatusCode -eq 200 -and $jHtml.Content -match "GOLD TRADE JOURNAL" -and $jHtml.Content -match "Export CSV" -and $jHtml.Content -match "Export PDF") "Trade Journal page served at /journal with CSV & PDF export"

    $jAdd = Invoke-RestMethod -Uri "http://localhost:${testPort}/api/journal/add" -Method Post -ContentType "application/json" -Body '{"action":"BUY","price":3800.0,"sl":3785.0,"tp":3830.0,"outcome":"OPEN","reason":"Journal test"}' -TimeoutSec 5
    Assert-True ($jAdd.ok -eq $true -and $jAdd.trade.outcome -eq "OPEN") "Manual journal trade logged at /api/journal/add"

    $jUpd = Invoke-RestMethod -Uri "http://localhost:${testPort}/api/journal/update" -Method Post -ContentType "application/json" -Body (@{ id = $jAdd.trade.id; outcome = "WIN (TP)" } | ConvertTo-Json) -TimeoutSec 5
    Assert-True ($jUpd.ok -eq $true -and $jUpd.trade.outcome -eq "WIN (TP)" -and $jUpd.trade.exitPrice -eq 3830.0) "Journal trade updated to WIN (TP) with ExitPrice=3830"

    $jState = Invoke-RestMethod -Uri "http://localhost:${testPort}/api/journal" -TimeoutSec 5
    Assert-True ($jState.liveTrades.Count -ge 1 -and $jState.backtestTrades.Count -ge 20) "Journal API returns liveTrades and >=20 backtestTrades for pagination"

    $hookBody = @{
        action = "BUY"
        symbol = "XAUUSD"
        price = 3805.25
        sl = 3790.00
        tp = 3835.75
        strategy = "Test Pine Alert"
        reason = "Automated test webhook"
    } | ConvertTo-Json
    $hookResp = Invoke-RestMethod -Uri "http://localhost:${testPort}/webhook" -Method Post -ContentType "application/json" -Body $hookBody -TimeoutSec 5
    Assert-True ($hookResp.ok -eq $true -and $hookResp.signal.action -eq "BUY") "Webhook POST accepted and logged BUY callout"

    $cfgResp = Invoke-RestMethod -Uri "http://localhost:${testPort}/api/config" -Method Post -ContentType "application/json" -Body '{"strategyId":"ema_vwap_adx_rsi","timeframe":"1h"}' -TimeoutSec 10
    Assert-True ($cfgResp.strategyId -eq "ema_vwap_adx_rsi" -and $cfgResp.timeframe -eq "1h") "Config switch to ema_vwap_adx_rsi [1h] succeeded"
}
finally {
    if ($proc -and -not $proc.HasExited) { Stop-Process -Id $proc.Id -Force }
    if ($hadLog) { Set-Content -Path $sigLog -Value $origLog -Encoding UTF8 }
    elseif (Test-Path $sigLog) { Remove-Item $sigLog -Force }
}

Write-Host "`nALL $passed TESTS PASSED!" -ForegroundColor Green
