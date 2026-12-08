param(
    [string]$Symbol = "GC=F",
    [double]$InitialCapital = 10000.0,
    [double]$RiskPct = 0.01,
    [double]$SpreadCost = 0.40
)

$ErrorActionPreference = "Stop"
$RootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
. (Join-Path $RootDir "src\GoldDataFetcher.ps1")

$timeframes = @(
    @{ Interval = "1h"; Range = "60d" },
    @{ Interval = "15m"; Range = "30d" }
)

$allResults = @()

foreach ($tf in $timeframes) {
    Write-Host "`nFetching $($Symbol) [$($tf.Interval), $($tf.Range)]..." -ForegroundColor Cyan
    $data = Get-GoldBars -Symbol $Symbol -Interval $tf.Interval -Range $tf.Range
    $bars = $data.Bars
    Write-Host "Loaded $($bars.Length) valid bars. Latest price: $($data.RegularMarketPrice)" -ForegroundColor Gray

    foreach ($stratId in [GoldSignalMonitor.StrategyEvaluator]::StrategyIds) {
        $m = [GoldSignalMonitor.Backtester]::Run($stratId, $bars, $InitialCapital, $RiskPct, $SpreadCost, $tf.Interval)
        $allResults += [pscustomobject]@{
            Timeframe = $tf.Interval
            Range = $tf.Range
            Bars = $bars.Length
            StrategyId = $m.StrategyId
            StrategyName = $m.StrategyName
            Trades = $m.TotalTrades
            WinRatePct = $m.WinRatePct
            ProfitFactor = $m.ProfitFactor
            NetReturnPct = $m.NetReturnPct
            MaxDrawdownPct = $m.MaxDrawdownPct
            ExpectancyR = $m.ExpectancyR
            OosTrades = $m.OutOfSampleTrades
            OosReturnPct = $m.OutOfSampleReturnPct
            OosProfitFactor = $m.OutOfSampleProfitFactor
            CompositeScore = $m.CompositeScore
            RecentTrades = $m.RecentTrades
        }
    }
}

$ranked = $allResults | Sort-Object -Property CompositeScore -Descending

Write-Host "`n=== GOLD STRATEGY BACKTEST BENCHMARK ($Symbol, 1% risk/trade, `$$SpreadCost/oz spread) ===" -ForegroundColor Yellow
$ranked | Format-Table Timeframe, StrategyId, Trades, WinRatePct, ProfitFactor, NetReturnPct, MaxDrawdownPct, OosReturnPct, OosProfitFactor, CompositeScore -AutoSize

$best = $ranked[0]
Write-Host ("BEST OVERALL: {0} [{1}] -> Return: {2}% | PF: {3} | OOS Return: {4}% | WinRate: {5}% | MaxDD: {6}%" -f `
    $best.StrategyName, $best.Timeframe, $best.NetReturnPct, $best.ProfitFactor, $best.OosReturnPct, $best.WinRatePct, $best.MaxDrawdownPct) -ForegroundColor Green

$outFile = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) "backtest_results.json"
$ranked | ConvertTo-Json -Depth 6 | Set-Content -Path $outFile -Encoding UTF8
Write-Host "Saved full results to $outFile" -ForegroundColor Gray
