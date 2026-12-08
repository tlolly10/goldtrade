param(
    [int]$Port = 8765,
    [string]$Symbol = "XAUUSD (Spot)",
    [string]$StrategyId = "dual_gold_15m",
    [string]$Timeframe = "15m",
    [int]$PollSeconds = 60,
    [switch]$NoOpenBrowser
)

$ErrorActionPreference = "Stop"
$MonitorDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $MonitorDir
. (Join-Path $RootDir "src\GoldDataFetcher.ps1")

$DashboardPath = Join-Path $MonitorDir "dashboard.html"
$JournalPath = Join-Path $MonitorDir "journal.html"
$DocsPath = Join-Path $MonitorDir "docs.html"
$BacktestJsonPath = Join-Path $RootDir "backtest\backtest_results.json"
$SignalLogPath = Join-Path $MonitorDir "signals_log.json"
$FeedConfigPath = Join-Path $MonitorDir "feed_config.json"

$State = [hashtable]::Synchronized(@{
    Symbol = $Symbol
    FeedMode = "spot_sync"
    FeedLabel = "Spot XAU/USD Synced (OANDA/MT5 Aligned)"
    BasisOffset = 0.0
    OandaEnv = "practice"
    OandaToken = if ($env:OANDA_API_TOKEN) { $env:OANDA_API_TOKEN } else { "" }
    StrategyId = $StrategyId
    Timeframe = $Timeframe
    LastScanUtc = "Never"
    CurrentEvaluation = $null
    SignalLog = New-Object System.Collections.ArrayList
    LastAutoSignalKey = ""
})

if (Test-Path $FeedConfigPath) {
    try {
        $fc = Get-Content $FeedConfigPath -Raw | ConvertFrom-Json
        if ($fc.feedMode) { $State.FeedMode = [string]$fc.feedMode }
        if ($fc.oandaEnv) { $State.OandaEnv = [string]$fc.oandaEnv }
        if ($fc.oandaToken) { $State.OandaToken = [string]$fc.oandaToken }
    } catch {}
}

function Save-FeedConfig {
    @{
        feedMode = $State.FeedMode
        oandaEnv = $State.OandaEnv
        oandaToken = $State.OandaToken
    } | ConvertTo-Json | Set-Content -Path $FeedConfigPath -Encoding UTF8
}

if (Test-Path $SignalLogPath) {
    try {
        $existing = Get-Content $SignalLogPath -Raw | ConvertFrom-Json
        if ($existing) {
            foreach ($item in $existing) { [void]$State.SignalLog.Add($item) }
        }
    } catch {}
}

function Save-SignalLog {
    $arr = @($State.SignalLog)
    if ($arr.Count -gt 100) { $arr = $arr[($arr.Count - 100)..($arr.Count - 1)] }
    $arr | ConvertTo-Json -Depth 5 | Set-Content -Path $SignalLogPath -Encoding UTF8
}

function Add-SignalEntry {
    param(
        [string]$Source, [string]$Action, [string]$Strategy, [double]$Price, [double]$Sl, [double]$Tp,
        [string]$Reason, [long]$Timestamp = 0, [string]$Probability = "HIGH",
        [string]$Outcome = "OPEN", [double]$ExitPrice = 0.0, [string]$ExitTimeUtc = "--"
    )
    $ts = if ($Timestamp -gt 0) { $Timestamp } else { [long][datetimeOffset]::UtcNow.ToUnixTimeSeconds() }
    $nowUtc = [datetime]::UtcNow
    $rMult = 0.0
    $pnlPct = 0.0
    if ($Outcome -ne "OPEN" -and $ExitPrice -gt 0 -and $Sl -gt 0) {
        $stopDist = [math]::Abs($Price - $Sl)
        if ($stopDist -gt 0) {
            $raw = if ($Action -eq "BUY") { $ExitPrice - $Price } else { $Price - $ExitPrice }
            $rMult = [math]::Round($raw / $stopDist, 2)
            $rPct = if ($Probability.StartsWith("HIGH")) { 3.0 } else { 2.0 }
            $pnlPct = [math]::Round($rMult * $rPct, 2)
        }
    }
    $entry = [pscustomobject]@{
        id = [guid]::NewGuid().ToString("N").Substring(0, 8)
        timestamp = $ts
        date = $nowUtc.ToString("yyyy-MM-dd")
        timeUtc = $nowUtc.ToString("yyyy-MM-dd HH:mm:ss 'UTC'")
        exitTimeUtc = $ExitTimeUtc
        source = $Source
        action = $Action
        strategy = $Strategy
        probability = $Probability
        price = [math]::Round($Price, 2)
        stopLoss = [math]::Round($Sl, 2)
        takeProfit = [math]::Round($Tp, 2)
        exitPrice = [math]::Round($ExitPrice, 2)
        outcome = $Outcome
        rMultiple = $rMult
        pnlPct = $pnlPct
        reason = $Reason
    }
    [void]$State.SignalLog.Add($entry)
    Save-SignalLog
    $color = if ($Action -eq "BUY") { "Green" } else { "Red" }
    Write-Host ("`n[SIGNAL CALLOUT] {0} {1} [{2}] @ `${3} | SL `${4} | TP `${5} | ({6}) - {7}" -f `
        $Action, $State.Symbol, $Probability, $entry.price, $entry.stopLoss, $entry.takeProfit, $Source, $Reason) -ForegroundColor $color
    return $entry
}

function Update-SignalOutcomes {
    param($Bars)
    $changed = $false
    foreach ($item in $State.SignalLog) {
        if (-not $item.PSObject.Properties["id"]) {
            $item | Add-Member -NotePropertyName "id" -NotePropertyValue ([guid]::NewGuid().ToString("N").Substring(0, 8))
            $changed = $true
        }
        if (-not $item.PSObject.Properties["date"]) {
            $dStr = if ($item.timeUtc -and $item.timeUtc.Length -ge 10) { $item.timeUtc.Substring(0, 10) } else { [datetime]::UtcNow.ToString("yyyy-MM-dd") }
            $item | Add-Member -NotePropertyName "date" -NotePropertyValue $dStr
            $changed = $true
        }
        foreach ($propVal in @(
            @{ n = "exitTimeUtc"; v = "--" },
            @{ n = "exitPrice"; v = 0.0 },
            @{ n = "rMultiple"; v = 0.0 },
            @{ n = "pnlPct"; v = 0.0 },
            @{ n = "outcome"; v = "OPEN" }
        )) {
            if (-not $item.PSObject.Properties[$propVal.n]) {
                $item | Add-Member -NotePropertyName $propVal.n -NotePropertyValue $propVal.v
                $changed = $true
            }
        }
        if ($item.outcome -eq "OPEN" -and $item.PSObject.Properties["timestamp"] -and $item.timestamp -gt 0) {
            $rPct = if ($item.probability -and ([string]$item.probability).StartsWith("HIGH")) { 0.03 } else { 0.02 }
            $res = [GoldSignalMonitor.StrategyEvaluator]::GradeSignalDetailed($Bars, [long]$item.timestamp, [string]$item.action, [double]$item.price, [double]$item.stopLoss, [double]$item.takeProfit, $rPct)
            if ($res.Outcome -ne "OPEN") {
                $item.outcome = $res.Outcome
                $item.exitPrice = $res.ExitPrice
                $item.exitTimeUtc = $res.ExitTimeUtc
                $item.rMultiple = $res.RMultiple
                $item.pnlPct = $res.PnlPct
                $changed = $true
            }
        }
    }
    if ($changed) { Save-SignalLog }
}

function Invoke-GoldScan {
    $data = Get-GoldMarketFeed -Interval $State.Timeframe -FeedMode $State.FeedMode -OandaToken $State.OandaToken -OandaEnv $State.OandaEnv
    $State.Symbol = $data.Symbol
    $State.FeedLabel = $data.FeedLabel
    $State.BasisOffset = $data.BasisOffset
    $bars = $data.Bars
    $ind = [GoldSignalMonitor.Indicators]::ComputeAll($bars)
    $lastIdx = $bars.Length - 1
    $eval = [GoldSignalMonitor.StrategyEvaluator]::EvaluateAt($State.StrategyId, $bars, $ind, $lastIdx, $State.Timeframe)

    $State.CurrentEvaluation = $eval
    $State.LastScanUtc = [datetime]::UtcNow.ToString("yyyy-MM-dd HH:mm:ss 'UTC'")

    if ($eval.Action -eq "BUY" -or $eval.Action -eq "SELL") {
        $sigKey = "$($eval.Timestamp)-$($eval.Action)-$($eval.StrategyId)-$($State.Timeframe)"
        if ($sigKey -ne $State.LastAutoSignalKey) {
            $State.LastAutoSignalKey = $sigKey
            $probLabel = "$($eval.ProbabilityGrade) ($($eval.ProbabilityScore)/100)"
            Add-SignalEntry -Source "Auto-Monitor ($($State.Timeframe))" -Action $eval.Action `
                -Strategy $eval.StrategyName -Price $eval.Price -Sl $eval.StopLoss -Tp $eval.TakeProfit -Reason $eval.Reason -Timestamp $eval.Timestamp -Probability $probLabel | Out-Null
        }
    }
    Update-SignalOutcomes -Bars $bars
}

function Get-StatePayloadJson {
    $btResults = @()
    if (Test-Path $BacktestJsonPath) {
        try { $btResults = Get-Content $BacktestJsonPath -Raw | ConvertFrom-Json } catch {}
    }
    $stratList = @()
    foreach ($id in [GoldSignalMonitor.StrategyEvaluator]::StrategyIds) {
        $stratList += @{ id = $id; name = [GoldSignalMonitor.StrategyEvaluator]::GetStrategyName($id) }
    }
    $payload = @{
        symbol = $State.Symbol
        feedMode = $State.FeedMode
        feedLabel = $State.FeedLabel
        basisOffset = $State.BasisOffset
        oandaConfigured = (-not [string]::IsNullOrWhiteSpace($State.OandaToken))
        oandaEnv = $State.OandaEnv
        strategyId = $State.StrategyId
        strategyName = [GoldSignalMonitor.StrategyEvaluator]::GetStrategyName($State.StrategyId)
        timeframe = $State.Timeframe
        lastScanUtc = $State.LastScanUtc
        currentEvaluation = $State.CurrentEvaluation
        signalLog = @($State.SignalLog)
        strategies = $stratList
        backtestResults = $btResults
    }
    return ($payload | ConvertTo-Json -Depth 8)
}

function Get-JournalPayloadJson {
    $liveList = New-Object System.Collections.ArrayList
    foreach ($item in $State.SignalLog) {
        $dStr = if ($item.PSObject.Properties["date"] -and $item.date) { [string]$item.date }
                elseif ($item.timeUtc -and $item.timeUtc.Length -ge 10) { $item.timeUtc.Substring(0, 10) }
                else { [datetime]::UtcNow.ToString("yyyy-MM-dd") }
        [void]$liveList.Add([pscustomobject]@{
            id = if ($item.PSObject.Properties["id"]) { $item.id } else { "" }
            date = $dStr
            entryTimeUtc = $item.timeUtc
            exitTimeUtc = if ($item.PSObject.Properties["exitTimeUtc"]) { $item.exitTimeUtc } else { "--" }
            source = $item.source
            action = $item.action
            strategy = $item.strategy
            probability = if ($item.PSObject.Properties["probability"]) { $item.probability } else { "--" }
            price = [double]$item.price
            stopLoss = [double]$item.stopLoss
            takeProfit = [double]$item.takeProfit
            exitPrice = if ($item.PSObject.Properties["exitPrice"]) { [double]$item.exitPrice } else { 0.0 }
            outcome = if ($item.PSObject.Properties["outcome"]) { $item.outcome } else { "OPEN" }
            rMultiple = if ($item.PSObject.Properties["rMultiple"]) { [double]$item.rMultiple } else { 0.0 }
            pnlPct = if ($item.PSObject.Properties["pnlPct"]) { [double]$item.pnlPct } else { 0.0 }
            reason = $item.reason
        })
    }

    $btList = New-Object System.Collections.ArrayList
    if (Test-Path $BacktestJsonPath) {
        try {
            $btAll = Get-Content $BacktestJsonPath -Raw | ConvertFrom-Json
            $btRows = @($btAll | Where-Object { $_.StrategyId -eq "dual_gold_15m" -or $_.StrategyId -eq "london_ny_breakout" })
            foreach ($b in $btRows) {
                foreach ($tr in $b.RecentTrades) {
                    $dStr = if ($tr.EntryTimeUtc -and $tr.EntryTimeUtc.Length -ge 10) { $tr.EntryTimeUtc.Substring(0, 10) } else { "" }
                    $outTxt = if ($tr.Outcome -eq "TP") { "WIN (TP)" } elseif ($tr.Outcome -eq "SL") { "LOSS (SL)" } else { [string]$tr.Outcome }
                    [void]$btList.Add([pscustomobject]@{
                        id = "bt-" + $b.Timeframe + "-" + $tr.EntryTimeUtc
                        date = $dStr
                        entryTimeUtc = $tr.EntryTimeUtc + " UTC"
                        exitTimeUtc = $tr.ExitTimeUtc + " UTC"
                        source = "Backtest (" + $b.Timeframe + ")"
                        action = $tr.Side
                        strategy = $b.StrategyName
                        probability = "BACKTEST"
                        price = [double]$tr.EntryPrice
                        stopLoss = [double]$tr.StopLoss
                        takeProfit = [double]$tr.TakeProfit
                        exitPrice = [double]$tr.ExitPrice
                        outcome = $outTxt
                        rMultiple = [double]$tr.RMultiple
                        pnlPct = [math]::Round([double]$tr.RMultiple * 1.0, 2)
                        reason = "Verified historical " + $b.Timeframe + " backtest trade"
                    })
                }
            }
        } catch {}
    }

    return (@{
        symbol = $State.Symbol
        liveTrades = $liveList
        backtestTrades = $btList
    } | ConvertTo-Json -Depth 6)
}

Write-Host "Running initial Gold market scan ($Symbol [$Timeframe] - $StrategyId)..." -ForegroundColor Cyan
Invoke-GoldScan

$listener = New-Object System.Net.HttpListener
$prefix = "http://localhost:${Port}/"
$listener.Prefixes.Add($prefix)
$listener.Start()

Write-Host "Gold Signal Monitor running at $prefix" -ForegroundColor Green
Write-Host "TradingView Webhook Endpoint: ${prefix}webhook" -ForegroundColor Yellow
Write-Host "Press Ctrl+C to stop." -ForegroundColor Gray

if (-not $NoOpenBrowser) {
    Start-Process $prefix | Out-Null
}

$lastPoll = [datetime]::UtcNow

try {
    while ($listener.IsListening) {
        $ctxTask = $listener.GetContextAsync()
        while (-not $ctxTask.AsyncWaitHandle.WaitOne(500)) {
            if (([datetime]::UtcNow - $lastPoll).TotalSeconds -ge $PollSeconds) {
                $lastPoll = [datetime]::UtcNow
                try { Invoke-GoldScan } catch { Write-Host "Scan warning: $_" -ForegroundColor DarkYellow }
            }
        }

        $ctx = $ctxTask.GetAwaiter().GetResult()
        $req = $ctx.Request
        $res = $ctx.Response

        try {
            $path = $req.Url.AbsolutePath.ToLower()
            $bodyText = ""
            if ($req.HasEntityBody) {
                $reader = New-Object System.IO.StreamReader($req.InputStream, $req.ContentEncoding)
                $bodyText = $reader.ReadToEnd()
                $reader.Close()
            }

            if ($path -eq "/" -or $path -eq "/index.html") {
                $html = Get-Content $DashboardPath -Raw -Encoding UTF8
                $buf = [System.Text.Encoding]::UTF8.GetBytes($html)
                $res.ContentType = "text/html; charset=utf-8"
                $res.OutputStream.Write($buf, 0, $buf.Length)
            }
            elseif ($path -eq "/journal" -or $path -eq "/journal.html") {
                $html = Get-Content $JournalPath -Raw -Encoding UTF8
                $buf = [System.Text.Encoding]::UTF8.GetBytes($html)
                $res.ContentType = "text/html; charset=utf-8"
                $res.OutputStream.Write($buf, 0, $buf.Length)
            }
            elseif ($path -eq "/docs" -or $path -eq "/docs.html") {
                $html = Get-Content $DocsPath -Raw -Encoding UTF8
                $buf = [System.Text.Encoding]::UTF8.GetBytes($html)
                $res.ContentType = "text/html; charset=utf-8"
                $res.OutputStream.Write($buf, 0, $buf.Length)
            }
            elseif ($path -eq "/api/journal") {
                $json = Get-JournalPayloadJson
                $buf = [System.Text.Encoding]::UTF8.GetBytes($json)
                $res.ContentType = "application/json; charset=utf-8"
                $res.OutputStream.Write($buf, 0, $buf.Length)
            }
            elseif ($path -eq "/api/journal/add" -and $req.HttpMethod -eq "POST") {
                $jt = $bodyText | ConvertFrom-Json
                $act = ([string]$jt.action).ToUpper()
                if ($act -ne "BUY" -and $act -ne "SELL") { $act = "BUY" }
                $px = [double]$jt.price
                $sl = [double]$jt.sl
                $tp = [double]$jt.tp
                $exPx = if ($null -ne $jt.exitPrice) { [double]$jt.exitPrice } else { 0.0 }
                $out = if ($jt.outcome) { [string]$jt.outcome } else { "OPEN" }
                $exTime = if ($out -ne "OPEN") { [datetime]::UtcNow.ToString("yyyy-MM-dd HH:mm 'UTC'") } else { "--" }
                $prob = if ($jt.probability) { [string]$jt.probability } else { "HIGH (85/100)" }
                $strat = if ($jt.strategy) { [string]$jt.strategy } else { "Manual Journal Entry" }
                $rsn = if ($jt.reason) { [string]$jt.reason } else { "Logged from Trade Journal" }
                $entry = Add-SignalEntry -Source "Manual Journal" -Action $act -Strategy $strat -Price $px -Sl $sl -Tp $tp -Reason $rsn -Probability $prob -Outcome $out -ExitPrice $exPx -ExitTimeUtc $exTime
                $respJson = @{ ok = $true; trade = $entry } | ConvertTo-Json -Depth 4
                $buf = [System.Text.Encoding]::UTF8.GetBytes($respJson)
                $res.ContentType = "application/json; charset=utf-8"
                $res.OutputStream.Write($buf, 0, $buf.Length)
            }
            elseif ($path -eq "/api/journal/update" -and $req.HttpMethod -eq "POST") {
                $ju = $bodyText | ConvertFrom-Json
                $updated = $null
                foreach ($item in $State.SignalLog) {
                    if ($item.PSObject.Properties["id"] -and $item.id -eq $ju.id) {
                        $out = [string]$ju.outcome
                        $exPx = if ($out -eq "WIN (TP)") { [double]$item.takeProfit } elseif ($out -eq "LOSS (SL)") { [double]$item.stopLoss } else { [double]$ju.exitPrice }
                        $stopDist = [math]::Abs([double]$item.price - [double]$item.stopLoss)
                        $raw = if ($item.action -eq "BUY") { $exPx - [double]$item.price } else { [double]$item.price - $exPx }
                        $rMult = if ($stopDist -gt 0) { [math]::Round($raw / $stopDist, 2) } else { 0.0 }
                        $rPct = if ($item.probability -and ([string]$item.probability).StartsWith("HIGH")) { 3.0 } else { 2.0 }
                        $item.outcome = $out
                        $item.exitPrice = [math]::Round($exPx, 2)
                        $item.exitTimeUtc = [datetime]::UtcNow.ToString("yyyy-MM-dd HH:mm 'UTC'")
                        $item.rMultiple = $rMult
                        $item.pnlPct = [math]::Round($rMult * $rPct, 2)
                        $updated = $item
                        Save-SignalLog
                        break
                    }
                }
                $respJson = @{ ok = ($null -ne $updated); trade = $updated } | ConvertTo-Json -Depth 4
                $buf = [System.Text.Encoding]::UTF8.GetBytes($respJson)
                $res.ContentType = "application/json; charset=utf-8"
                $res.OutputStream.Write($buf, 0, $buf.Length)
            }
            elseif ($path -eq "/api/state") {
                $json = Get-StatePayloadJson
                $buf = [System.Text.Encoding]::UTF8.GetBytes($json)
                $res.ContentType = "application/json; charset=utf-8"
                $res.OutputStream.Write($buf, 0, $buf.Length)
            }
            elseif ($path -eq "/api/scan" -and $req.HttpMethod -eq "POST") {
                Invoke-GoldScan
                $lastPoll = [datetime]::UtcNow
                $json = Get-StatePayloadJson
                $buf = [System.Text.Encoding]::UTF8.GetBytes($json)
                $res.ContentType = "application/json; charset=utf-8"
                $res.OutputStream.Write($buf, 0, $buf.Length)
            }
            elseif ($path -eq "/api/config" -and $req.HttpMethod -eq "POST") {
                $cfg = $bodyText | ConvertFrom-Json
                if ($cfg.strategyId) { $State.StrategyId = [string]$cfg.strategyId }
                if ($cfg.timeframe) { $State.Timeframe = [string]$cfg.timeframe }
                $saveFeed = $false
                if ($cfg.feedMode) { $State.FeedMode = [string]$cfg.feedMode; $saveFeed = $true }
                if ($cfg.oandaEnv) { $State.OandaEnv = [string]$cfg.oandaEnv; $saveFeed = $true }
                if ($null -ne $cfg.oandaToken) { $State.OandaToken = [string]$cfg.oandaToken; $saveFeed = $true }
                if ($saveFeed) { Save-FeedConfig }
                Invoke-GoldScan
                $json = Get-StatePayloadJson
                $buf = [System.Text.Encoding]::UTF8.GetBytes($json)
                $res.ContentType = "application/json; charset=utf-8"
                $res.OutputStream.Write($buf, 0, $buf.Length)
            }
            elseif ($path -eq "/webhook" -and $req.HttpMethod -eq "POST") {
                $hook = $bodyText | ConvertFrom-Json
                $act = ([string]$hook.action).ToUpper()
                if ($act -ne "BUY" -and $act -ne "SELL") { $act = "BUY" }
                $px = if ($null -ne $hook.price) { [double]$hook.price } else { $State.CurrentEvaluation.Price }
                $sl = if ($null -ne $hook.sl) { [double]$hook.sl } else { 0.0 }
                $tp = if ($null -ne $hook.tp) { [double]$hook.tp } else { 0.0 }
                $strat = if ($hook.strategy) { [string]$hook.strategy } else { "TradingView Webhook" }
                $prob = if ($hook.probability) { [string]$hook.probability } else { "WEBHOOK" }
                $rsn = if ($hook.reason) { [string]$hook.reason } else { "Received from TradingView alert" }

                $entry = Add-SignalEntry -Source "TradingView Webhook" -Action $act -Strategy $strat -Price $px -Sl $sl -Tp $tp -Reason $rsn -Probability $prob
                $respJson = @{ ok = $true; signal = $entry } | ConvertTo-Json -Depth 4
                $buf = [System.Text.Encoding]::UTF8.GetBytes($respJson)
                $res.ContentType = "application/json; charset=utf-8"
                $res.OutputStream.Write($buf, 0, $buf.Length)
            }
            else {
                $res.StatusCode = 404
                $buf = [System.Text.Encoding]::UTF8.GetBytes('{"error":"Not found"}')
                $res.ContentType = "application/json"
                $res.OutputStream.Write($buf, 0, $buf.Length)
            }
        }
        catch {
            $res.StatusCode = 500
            $errJson = (@{ error = $_.Exception.Message } | ConvertTo-Json)
            $buf = [System.Text.Encoding]::UTF8.GetBytes($errJson)
            $res.ContentType = "application/json"
            $res.OutputStream.Write($buf, 0, $buf.Length)
        }
        finally {
            $res.Close()
        }
    }
}
finally {
    $listener.Stop()
    $listener.Close()
}
