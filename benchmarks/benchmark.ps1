#requires -Version 5.1
<#
.SYNOPSIS
    Reproducible v0.2 performance + determinism benchmark for witchfinder_tests (build-qa).

.DESCRIPTION
    Scenarios (defaults):
      * default config (regions -512..511, threshold -40) for the known seed,
        12 threads, 3 runs: time, throughput, hit and sorted output.
      * no-hit seed 123456789, default config, 12 threads, 3 runs.
      * thread consistency: known seed, patch -20..19, threshold 320, 1/4/12 threads:
        identical hit sets and ordering (33 hits).
      * scaling: known seed, regions -200..199, threshold -40, 1/4/12 threads once.
      * tiny single-region search x3: short-task latency regression check (v0.1
        had a fixed ~100 ms coordinator tick; v0.2 wakes the coordinator as soon
        as the last worker finishes, so 1 region should take well under 0.5 s).
    -Quick runs one repetition for the default/no-hit scenarios.
    -FullScaling additionally runs the full default range at 1/4/12 threads (slow:
    ~30 s single-threaded on the reference machine).

    Writes an optional machine-readable summary with -JsonPath.
#>
[CmdletBinding()]
param(
    [string]$Exe = "",
    [string]$JsonPath = "",
    [int]$Repeat = 3,
    [int]$NoHitRepeat = 3,
    [switch]$Quick,
    [switch]$SkipNoHit,
    [switch]$SkipScaling,
    [switch]$FullScaling
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$root = Split-Path -Parent $PSScriptRoot
if (-not $Exe) { $Exe = Join-Path $root "build-qa\bin\Release\witchfinder_tests.exe" }
if (-not (Test-Path -LiteralPath $Exe)) {
    throw "witchfinder_tests.exe not found at '$Exe'. Build it first: cmake --build build-qa --config Release --target witchfinder_tests"
}
$Exe = (Resolve-Path -LiteralPath $Exe).Path
if ($Quick) { $Repeat = 1; $NoHitRepeat = 1 }
if ($Repeat -lt 1) { $Repeat = 1 }
if ($NoHitRepeat -lt 1) { $NoHitRepeat = 1 }

$script:failures = 0
$script:checks = 0
function Pass([string]$message) { Write-Host "[PASS] $message" -ForegroundColor Green }
function Fail([string]$message) { Write-Host "[FAIL] $message" -ForegroundColor Red; $script:failures++ }
function Check([bool]$condition, [string]$message) {
    $script:checks++
    if ($condition) { Pass $message } else { Fail $message }
}
function Invariant([double]$value, [string]$format = "0.000") {
    return $value.ToString($format, [System.Globalization.CultureInfo]::InvariantCulture)
}

function Invoke-Native {
    param([string]$FilePath, [string[]]$Arguments)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $captured = @(& $FilePath @Arguments 2>&1 | ForEach-Object { [string]$_ })
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previous
    }
    return [pscustomobject]@{ Code = $exitCode; Output = $captured }
}

function Get-Median {
    param([double[]]$Values)
    $sorted = @($Values | Sort-Object)
    $n = $sorted.Count
    if ($n -eq 0) { return 0.0 }
    if (($n % 2) -eq 1) { return [double]$sorted[[int](($n - 1) / 2)] }
    return ([double]$sorted[$n / 2 - 1] + [double]$sorted[$n / 2]) / 2.0
}

function Invoke-Bench {
    param([string[]]$BenchArgs, [string]$Label)
    $result = Invoke-Native -FilePath $Exe -Arguments (@("--benchmark") + $BenchArgs)
    if ($result.Code -ne 0) {
        Fail "$Label exited with code $($result.Code)"
        $result.Output | ForEach-Object { Write-Host "    $_" }
        return $null
    }
    $runs = @()
    $hits = @()
    foreach ($line in $result.Output) {
        if ($line -match '^benchmark: seed=(-?\d+) regions=(\d+) threads=(-?\d+) threshold=(-?\d+) elapsed=([0-9.]+)s throughput=([0-9.]+)Mregions/s hits=(\d+) error=(\d+) cancelled=(\d+) completed=(\d+) processed=(\d+)$') {
            $runs += [pscustomobject]@{
                Seed       = [int64]$Matches[1]
                Regions    = [int64]$Matches[2]
                Threads    = [int]$Matches[3]
                Threshold  = [int]$Matches[4]
                Elapsed    = [double]$Matches[5]
                Throughput = [double]$Matches[6]
                Hits       = [int]$Matches[7]
                Error      = [int]$Matches[8]
                Cancelled  = [int]$Matches[9]
                Completed  = [int]$Matches[10]
                Processed  = [int64]$Matches[11]
            }
        } elseif ($line -match '^hit (-?\d+) (-?\d+) (-?\d+)$') {
            $hits += [pscustomobject]@{ Y = [int]$Matches[1]; X = [int]$Matches[2]; Z = [int]$Matches[3] }
        }
    }
    if ($runs.Count -eq 0) {
        Fail "$Label produced no parseable benchmark lines"
        $result.Output | ForEach-Object { Write-Host "    $_" }
        return $null
    }
    return [pscustomobject]@{ Label = $Label; Runs = $runs; Hits = $hits; Raw = $result.Output }
}

function Test-HitSort {
    param($Hits)
    for ($i = 1; $i -lt $Hits.Count; $i++) {
        $a = $Hits[$i - 1]
        $b = $Hits[$i]
        $ok = ($a.Y -lt $b.Y) -or
              ($a.Y -eq $b.Y -and $a.X -lt $b.X) -or
              ($a.Y -eq $b.Y -and $a.X -eq $b.X -and $a.Z -lt $b.Z)
        if (-not $ok) { return $false }
    }
    return $true
}

function Hit-Key {
    param($Hit)
    return "$($Hit.Y) $($Hit.X) $($Hit.Z)"
}

$logicalCpus = [Environment]::ProcessorCount
Write-Host "== WitchFinder v0.2 benchmark =="
Write-Host "[INFO] exe=$Exe"
Write-Host "[INFO] logical CPUs=$logicalCpus; repeat=$Repeat; noHitRepeat=$NoHitRepeat"
Write-Host "[INFO] date=$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))"
$summary = [ordered]@{
    exe = $Exe
    logicalCpus = $logicalCpus
    date = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    scenarios = @()
}

# ---------------------------------------------------------------------------
# 1. Default config, known seed, 12 threads.
# ---------------------------------------------------------------------------
Write-Host "`n-- 1) default config: seed=-143551518615525778, regions -512..511, threshold -40, threads 12, x$Repeat --"
$default = Invoke-Bench -Label "default known seed" -BenchArgs @(
    "--radius", "512", "--threads", "12", "--threshold", "-40", "--repeat", "$Repeat", "--dump")
if ($null -ne $default) {
    foreach ($run in $default.Runs) {
        Write-Host ("  run: {0} s  {1} M regions/s  hits={2}  processed={3}/{4}" -f `
            (Invariant $run.Elapsed), (Invariant $run.Throughput "0.00"), $run.Hits, $run.Processed, $run.Regions)
    }
    Check ($default.Runs.Count -eq $Repeat) "default: $Repeat run(s) completed"
    Check (@($default.Runs | Where-Object { $_.Error -ne 0 -or $_.Cancelled -ne 0 -or $_.Completed -ne 1 -or $_.Processed -ne $_.Regions }).Count -eq 0) "default: every run completed cleanly, all 1,048,576 regions processed"
    Check (@($default.Runs | Where-Object { $_.Regions -ne 1048576 -or $_.Threads -ne 12 -or $_.Threshold -ne -40 }).Count -eq 0) "default: all runs used regions=1048576, threads=12, threshold=-40"
    Check ($default.Hits.Count -eq 1) "default: exactly 1 hit"
    if ($default.Hits.Count -eq 1) {
        $h = $default.Hits[0]
        Check ($h.Y -eq -55 -and $h.X -eq 15008 -and $h.Z -eq -2784) "default: hit is approxY=-55 x=15008 z=-2784"
    }
    $times = @($default.Runs | ForEach-Object { [double]$_.Elapsed })
    $best = ($times | Measure-Object -Minimum).Minimum
    $median = Get-Median $times
    Write-Host ("  best={0} s ({1} M regions/s); median={2} s ({3} M regions/s)" -f `
        (Invariant $best), (Invariant (1048576.0 / $best / 1e6) "0.00"), (Invariant $median), (Invariant (1048576.0 / $median / 1e6) "0.00"))
    $summary.scenarios += [pscustomobject]@{
        name = "default-known-seed"
        seed = -143551518615525778
        regions = 1048576
        threads = 12
        threshold = -40
        repeats = $Repeat
        elapsed = $times
        bestSeconds = [double]$best
        medianSeconds = [double]$median
        bestMregionsPerSec = [double](1048576.0 / $best / 1e6)
        medianMregionsPerSec = [double](1048576.0 / $median / 1e6)
        hits = $default.Hits
    }
}

# ---------------------------------------------------------------------------
# 2. No-hit seed, default config, 12 threads.
# ---------------------------------------------------------------------------
if (-not $SkipNoHit) {
    Write-Host "`n-- 2) no-hit seed: 123456789, regions -512..511, threshold -40, threads 12, x$NoHitRepeat --"
    $noHit = Invoke-Bench -Label "default no-hit seed" -BenchArgs @(
        "--seed", "123456789", "--radius", "512", "--threads", "12", "--threshold", "-40", "--repeat", "$NoHitRepeat", "--dump")
    if ($null -ne $noHit) {
        foreach ($run in $noHit.Runs) {
            Write-Host ("  run: {0} s  {1} M regions/s  hits={2}  processed={3}/{4}" -f `
                (Invariant $run.Elapsed), (Invariant $run.Throughput "0.00"), $run.Hits, $run.Processed, $run.Regions)
        }
        Check ($noHit.Runs.Count -eq $NoHitRepeat) "no-hit: $NoHitRepeat run(s) completed"
        Check (@($noHit.Runs | Where-Object { $_.Error -ne 0 -or $_.Cancelled -ne 0 -or $_.Completed -ne 1 -or $_.Processed -ne $_.Regions }).Count -eq 0) "no-hit: every run completed cleanly"
        Check ($noHit.Hits.Count -eq 0) "no-hit: 0 hits returned for seed 123456789"
        $times = @($noHit.Runs | ForEach-Object { [double]$_.Elapsed })
        $best = ($times | Measure-Object -Minimum).Minimum
        $median = Get-Median $times
        Write-Host ("  best={0} s ({1} M regions/s); median={2} s ({3} M regions/s)" -f `
            (Invariant $best), (Invariant (1048576.0 / $best / 1e6) "0.00"), (Invariant $median), (Invariant (1048576.0 / $median / 1e6) "0.00"))
        $summary.scenarios += [pscustomobject]@{
            name = "default-nohit-seed"
            seed = 123456789
            regions = 1048576
            threads = 12
            threshold = -40
            repeats = $NoHitRepeat
            elapsed = $times
            bestSeconds = [double]$best
            medianSeconds = [double]$median
            bestMregionsPerSec = [double](1048576.0 / $best / 1e6)
            medianMregionsPerSec = [double](1048576.0 / $median / 1e6)
            hits = @()
        }
    }
}

# ---------------------------------------------------------------------------
# 3+4. Thread consistency (patch) and thread scaling (region -200..199).
# ---------------------------------------------------------------------------
if (-not $SkipScaling) {
    Write-Host "`n-- 3) thread consistency: known seed, regions -20..19, threshold 320, threads 1/4/12 --"
    $patchRuns = @()
    $patchHits = $null
    foreach ($t in @(1, 4, 12)) {
        $run = Invoke-Bench -Label "consistency threads=$t" -BenchArgs @(
            "--radius", "20", "--threads", "$t", "--threshold", "320", "--dump")
        if ($null -eq $run) { continue }
        $patchRuns += $run
        $keys = @($run.Hits | ForEach-Object { Hit-Key $_ })
        Write-Host ("  threads={0}: hits={1} elapsed={2} s" -f $t, $run.Hits.Count, (Invariant $run.Runs[0].Elapsed))
        Check ($run.Hits.Count -eq 33) "consistency threads=${t}: 33 hits at threshold 320"
        Check (Test-HitSort $run.Hits) "consistency threads=${t}: hits sorted by (approxY, x, z)"
        if ($null -eq $patchHits) {
            $patchHits = $keys
        } else {
            $same = (($keys -join "|") -eq ($patchHits -join "|"))
            Check $same "consistency threads=${t}: hit set and order identical to threads=1"
        }
    }
    $summary.scenarios += [pscustomobject]@{
        name = "thread-consistency-patch"
        seed = -143551518615525778
        regions = 1600
        threshold = 320
        threads = @(1, 4, 12)
        hits = $patchHits
    }

    Write-Host "`n-- 4) thread scaling: known seed, regions -200..199, threshold -40, threads 1/4/12 (single run) --"
    $scaleRows = @()
    $scaleHit = $null
    foreach ($t in @(1, 4, 12)) {
        $run = Invoke-Bench -Label "scaling threads=$t" -BenchArgs @(
            "--radius", "200", "--threads", "$t", "--threshold", "-40", "--dump")
        if ($null -eq $run) { continue }
        $r = $run.Runs[0]
        $scaleRows += [pscustomobject]@{
            threads = $t
            seconds = [double]$r.Elapsed
            mregionsPerSec = [double]$r.Throughput
            hits = $run.Hits
        }
        Write-Host ("  threads={0,2}: {1} s  {2} M regions/s  hits={3}" -f $t, (Invariant $r.Elapsed), (Invariant $r.Throughput "0.00"), $run.Hits.Count)
        Check ($run.Hits.Count -eq 1 -and $run.Hits[0].Y -eq -55 -and $run.Hits[0].X -eq 15008 -and $run.Hits[0].Z -eq -2784) "scaling threads=${t}: same hit (15008, -55, -2784)"
        $scaleHit = @($run.Hits | ForEach-Object { Hit-Key $_ })
    }
    if ($scaleRows.Count -ge 2) {
        $base = $scaleRows[0].seconds
        foreach ($row in $scaleRows) {
            $row | Add-Member -NotePropertyName speedupVs1 -NotePropertyValue ([double]($base / $row.seconds)) -Force
        }
    }
    $summary.scenarios += [pscustomobject]@{
        name = "thread-scaling-radius200"
        seed = -143551518615525778
        regions = 160000
        threshold = -40
        rows = $scaleRows
    }

    Write-Host "`n-- 5) tiny search latency: known seed, region (29,-6), threshold -40, single thread, x3 --"
    $tiny = Invoke-Bench -Label "tiny single region" -BenchArgs @(
        "--min-x", "29", "--max-x", "29", "--min-z", "-6", "--max-z", "-6",
        "--threads", "1", "--threshold", "-40", "--repeat", "3", "--dump")
    if ($null -ne $tiny) {
        foreach ($run in $tiny.Runs) {
            Write-Host ("  run: {0} s  hits={1}" -f (Invariant $run.Elapsed), $run.Hits)
        }
        Check ($tiny.Hits.Count -eq 1 -and $tiny.Hits[0].Y -eq -55 -and $tiny.Hits[0].X -eq 15008 -and $tiny.Hits[0].Z -eq -2784) "tiny: still finds the hit"
        $tinySlow = @($tiny.Runs | Where-Object { $_.Elapsed -ge 0.5 })
        Check ($tinySlow.Count -eq 0) "tiny: every 1-region run completes in < 0.5 s (no fixed 100 ms coordinator-tick floor)"
        $summary.scenarios += [pscustomobject]@{
            name = "tiny-single-region"
            seed = -143551518615525778
            regions = 1
            threads = 1
            threshold = -40
            elapsed = @($tiny.Runs | ForEach-Object { [double]$_.Elapsed })
            hits = $tiny.Hits
        }
    }
}

# ---------------------------------------------------------------------------
# Optional: full default range at 1/4/12 threads.
# ---------------------------------------------------------------------------
if ($FullScaling) {
    Write-Host "`n-- 6) full default range scaling: regions -512..511, threshold -40, threads 1/4/12 (single run each) --"
    $fullRows = @()
    foreach ($t in @(1, 4, 12)) {
        $run = Invoke-Bench -Label "full scaling threads=$t" -BenchArgs @(
            "--radius", "512", "--threads", "$t", "--threshold", "-40", "--dump")
        if ($null -eq $run) { continue }
        $r = $run.Runs[0]
        $fullRows += [pscustomobject]@{
            threads = $t
            seconds = [double]$r.Elapsed
            mregionsPerSec = [double]$r.Throughput
        }
        Write-Host ("  threads={0,2}: {1} s  {2} M regions/s  hits={3}" -f $t, (Invariant $r.Elapsed), (Invariant $r.Throughput "0.00"), $run.Hits.Count)
        Check ($run.Hits.Count -eq 1 -and $run.Hits[0].Y -eq -55 -and $run.Hits[0].X -eq 15008 -and $run.Hits[0].Z -eq -2784) "full scaling threads=${t}: same hit"
    }
    if ($fullRows.Count -ge 2) {
        $base = $fullRows[0].seconds
        foreach ($row in $fullRows) {
            $row | Add-Member -NotePropertyName speedupVs1 -NotePropertyValue ([double]($base / $row.seconds)) -Force
        }
    }
    $summary.scenarios += [pscustomobject]@{
        name = "thread-scaling-full"
        seed = -143551518615525778
        regions = 1048576
        threshold = -40
        rows = $fullRows
    }
}

if ($JsonPath) {
    $json = $summary | ConvertTo-Json -Depth 8
    $fullJsonPath = [System.IO.Path]::GetFullPath($JsonPath)
    $parent = Split-Path -Parent $fullJsonPath
    if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    [System.IO.File]::WriteAllText($fullJsonPath, $json, [System.Text.UTF8Encoding]::new($false))
    Write-Host "`n[INFO] JSON summary written to $fullJsonPath"
}

if ($script:failures -eq 0) {
    Write-Host "`nBENCHMARK PASSED ($($script:checks) checks)" -ForegroundColor Green
    exit 0
}
Write-Host "`n$($script:failures) benchmark check(s) FAILED ($($script:checks) checks)" -ForegroundColor Red
exit 1
