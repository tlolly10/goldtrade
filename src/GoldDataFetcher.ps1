# Shared data fetching and engine loader for Gold Signal Monitor

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$EnginePath = Join-Path $ScriptDir "GoldStrategyEngine.cs"

if (-not ("GoldSignalMonitor.Backtester" -as [type])) {
    Add-Type -Path $EnginePath -ReferencedAssemblies @("System.Core")
}

function Get-GoldBars {
    param(
        [string]$Symbol = "GC=F",
        [string]$Interval = "1h",
        [string]$Range = "60d"
    )

    $url = "https://query1.finance.yahoo.com/v8/finance/chart/${Symbol}?interval=${Interval}&range=${Range}"
    $headers = @{ "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)" }
    $resp = Invoke-RestMethod -Uri $url -Headers $headers -TimeoutSec 20

    $res = $resp.chart.result[0]
    $timestamps = $res.timestamp
    $quote = $res.indicators.quote[0]
    $opens = $quote.open
    $highs = $quote.high
    $lows = $quote.low
    $closes = $quote.close
    $volumes = $quote.volume

    $bars = New-Object System.Collections.Generic.List[GoldSignalMonitor.Bar]
    $epoch = [datetime]::new(1970, 1, 1, 0, 0, 0, [System.DateTimeKind]::Utc)

    for ($i = 0; $i -lt $timestamps.Count; $i++) {
        if ($null -eq $opens[$i] -or $null -eq $highs[$i] -or $null -eq $lows[$i] -or $null -eq $closes[$i]) {
            continue
        }
        $ts = [long]$timestamps[$i]
        $bar = [GoldSignalMonitor.Bar]::new()
        $bar.Timestamp = $ts
        $bar.TimeUtc = $epoch.AddSeconds($ts)
        $bar.Open = [double]$opens[$i]
        $bar.High = [double]$highs[$i]
        $bar.Low = [double]$lows[$i]
        $bar.Close = [double]$closes[$i]
        $bar.Volume = if ($null -ne $volumes[$i]) { [double]$volumes[$i] } else { 0.0 }
        $bars.Add($bar)
    }

    return @{
        Symbol = $res.meta.symbol
        RegularMarketPrice = [double]$res.meta.regularMarketPrice
        Interval = $Interval
        Range = $Range
        Bars = $bars.ToArray()
    }
}

function Get-SpotXauUsdPrice {
    try {
        $resp = Invoke-RestMethod -Uri "https://api.gold-api.com/price/XAU" -TimeoutSec 8
        if ($resp -and $resp.price -gt 100) {
            return [double]$resp.price
        }
    } catch {}
    return $null
}

function Get-OandaGoldBars {
    param(
        [string]$Token,
        [string]$Environment = "practice",
        [string]$Interval = "15m",
        [int]$Count = 500
    )
    if ([string]::IsNullOrWhiteSpace($Token)) {
        throw "OANDA API token is required for native OANDA v20 candle feed."
    }
    $baseUrl = if ($Environment -eq "live") { "https://api-fxtrade.oanda.com" } else { "https://api-fxpractice.oanda.com" }
    $gran = if ($Interval -eq "15m") { "M15" } elseif ($Interval -eq "1h") { "H1" } else { "M15" }
    $uri = "${baseUrl}/v3/instruments/XAU_USD/candles?granularity=${gran}&count=${Count}&price=M"
    $headers = @{
        "Authorization" = "Bearer $Token"
        "Content-Type" = "application/json"
    }
    $resp = Invoke-RestMethod -Uri $uri -Headers $headers -TimeoutSec 20
    $bars = New-Object System.Collections.Generic.List[GoldSignalMonitor.Bar]
    foreach ($c in $resp.candles) {
        if (-not $c.mid) { continue }
        $dt = [datetimeOffset]::Parse($c.time).UtcDateTime
        $bar = [GoldSignalMonitor.Bar]::new()
        $bar.Timestamp = [long]([datetimeOffset]$dt).ToUnixTimeSeconds()
        $bar.TimeUtc = $dt
        $bar.Open = [double]$c.mid.o
        $bar.High = [double]$c.mid.h
        $bar.Low = [double]$c.mid.l
        $bar.Close = [double]$c.mid.c
        $bar.Volume = [double]$c.volume
        $bars.Add($bar)
    }
    $arr = $bars.ToArray()
    $lastPx = if ($arr.Length -gt 0) { $arr[$arr.Length - 1].Close } else { 0.0 }
    return @{
        Symbol = "OANDA:XAU_USD"
        RegularMarketPrice = $lastPx
        Interval = $Interval
        Range = "$Count bars"
        Bars = $arr
    }
}

function Get-GoldMarketFeed {
    param(
        [string]$Interval = "15m",
        [string]$FeedMode = "spot_sync",
        [string]$OandaToken = "",
        [string]$OandaEnv = "practice"
    )
    if ($FeedMode -eq "oanda" -and -not [string]::IsNullOrWhiteSpace($OandaToken)) {
        $odata = Get-OandaGoldBars -Token $OandaToken -Environment $OandaEnv -Interval $Interval -Count 500
        return @{
            Symbol = "OANDA:XAU_USD"
            FeedMode = "oanda"
            FeedLabel = "Native OANDA REST v20 ($OandaEnv)"
            BasisOffset = 0.0
            RegularMarketPrice = $odata.RegularMarketPrice
            Bars = $odata.Bars
        }
    }

    $range = if ($Interval -eq "15m") { "30d" } else { "60d" }
    $data = Get-GoldBars -Symbol "GC=F" -Interval $Interval -Range $range
    $bars = $data.Bars
    $basis = 0.0
    $label = "COMEX Futures (GC=F)"
    $sym = "GC=F"

    if ($FeedMode -ne "futures" -and $bars.Length -gt 0) {
        $spot = Get-SpotXauUsdPrice
        if ($null -ne $spot) {
            $lastClose = $bars[$bars.Length - 1].Close
            $basis = [math]::Round($spot - $lastClose, 2)
            foreach ($b in $bars) {
                $b.Open = [math]::Round($b.Open + $basis, 2)
                $b.High = [math]::Round($b.High + $basis, 2)
                $b.Low = [math]::Round($b.Low + $basis, 2)
                $b.Close = [math]::Round($b.Close + $basis, 2)
            }
            $label = "Spot XAU/USD Synced (OANDA/MT5 Aligned, Basis $basis)"
            $sym = "XAUUSD (Spot)"
        }
    }

    $lastPx = if ($bars.Length -gt 0) { $bars[$bars.Length - 1].Close } else { $data.RegularMarketPrice }
    return @{
        Symbol = $sym
        FeedMode = $FeedMode
        FeedLabel = $label
        BasisOffset = $basis
        RegularMarketPrice = $lastPx
        Bars = $bars
    }
}
