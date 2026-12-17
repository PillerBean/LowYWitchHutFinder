#requires -Version 5.1
<#
.SYNOPSIS
    Env-driven smoke matrix for the WitchFinder v0.2 QML UI (no CUA required).

.DESCRIPTION
    Launches a COPY of the GUI runtime (default build-qa\app-snapshot, or any directory
    containing WitchFinder.exe + Qt runtime + WitchFinder/ QML metadata + i18n/)
    once per scenario with the WITCHFINDER_* developer hooks from src/main.cpp:
      SEED, AUTOSTART, SHOT, SHOT_DELAY, PAGE, OVERLAY, DARK, LOCALE, MODE,
      PLATFORM, ACTIVITY, ACTIVITY_TAB, CHECK_UPDATES, WIDTH, HEIGHT.

    For every scenario it checks: exit code 0, empty stderr (no QML/binding
    warnings), empty stdout, screenshot exists with a valid PNG signature, size
    >= 20 KB, and expected dimensions (1280x860, or 1000x650 for the min-size
    scenario). It also checks that all screenshots are pairwise distinct, i.e.
    each env hook really changes the rendered UI.

    Scenarios cover: initial, running, known-seed completed (15008 / -55 /
    -2784), no-hit 123456789, invalid seed "abc", Bedrock preview, farm-planning
    preview, Seeds page, Settings page, help/about/update/gpu/more/lowY/validate
    overlays, dark theme, English done, zh_TW done, activity tabs (progress /
    feedback / log / command terminal), update check against GitHub (404 ->
    noRelease), dark completed, and the 1000x650 minimum window size.

    QSettings side effects (ui/theme, ui/language, preview/gpuEnabled) are
    snapshotted before and restored after the run. The script refuses to start
    while another WitchFinder process is running (e.g. Lead's screenshot round)
    and waits up to -WaitForNoGuiSeconds for it to exit.

    -SkipSlow skips scenarios with a WITCHFINDER_AUTOSTART search (which wait
    ~9.5 s for the ~5 s default search to finish). -Filter <regex> selects a
    subset by scenario name. -AppDir/-OutDir allow running the same matrix on an
    extracted distribution directory.
#>
[CmdletBinding()]
param(
    [string]$AppDir = "",
    [string]$OutDir = "",
    [string]$Filter = "",
    [string]$JsonPath = "",
    [switch]$SkipSlow,
    [switch]$AllowOtherGui,
    [int]$WaitForNoGuiSeconds = 90
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $AppDir) { $AppDir = Join-Path $repoRoot "build-qa\app-snapshot" }
if (-not $OutDir) { $OutDir = Join-Path $repoRoot "build-qa\ui-shots" }
if (-not (Test-Path -LiteralPath $AppDir)) { throw "AppDir not found: $AppDir" }
$AppDir = (Resolve-Path -LiteralPath $AppDir).Path
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path
$exe = Join-Path $AppDir "WitchFinder.exe"
if (-not (Test-Path -LiteralPath $exe)) { throw "WitchFinder.exe not found in $AppDir" }

$script:failures = 0
$script:checks = 0
function Pass([string]$message) { Write-Host "[PASS] $message" -ForegroundColor Green }
function Fail([string]$message) { Write-Host "[FAIL] $message" -ForegroundColor Red; $script:failures++ }
function Check([bool]$condition, [string]$message) {
    $script:checks++
    if ($condition) { Pass $message } else { Fail $message }
}

# ---- wait for other GUI instances (Lead's screenshot rounds) ----------------
if (-not $AllowOtherGui) {
    $waitStart = Get-Date
    while ($true) {
        $others = @(Get-Process -Name "WitchFinder" -ErrorAction SilentlyContinue)
        if ($others.Count -eq 0) { break }
        if (((Get-Date) - $waitStart).TotalSeconds -ge $WaitForNoGuiSeconds) {
            throw "Another WitchFinder process is still running after $WaitForNoGuiSeconds s; retry when it has exited (or pass -AllowOtherGui)."
        }
        Start-Sleep -Milliseconds 500
    }
}

# ---- QSettings snapshot -----------------------------------------------------
$regRoot = "HKCU:\Software\PillerBean\WitchFinder"
function Get-RegValue {
    param([string]$SubKey, [string]$Name)
    $keyPath = Join-Path $regRoot $SubKey
    if (-not (Test-Path -LiteralPath $keyPath)) { return $null }
    $item = Get-Item -LiteralPath $keyPath
    if ($item.GetValueNames() -notcontains $Name) { return $null }
    return $item.GetValue($Name)
}
function Set-RegValue {
    param([string]$SubKey, [string]$Name, $Value)
    $keyPath = Join-Path $regRoot $SubKey
    if ($null -eq $Value) {
        if (Test-Path -LiteralPath $keyPath) { Remove-ItemProperty -LiteralPath $keyPath -Name $Name -ErrorAction SilentlyContinue }
        return
    }
    New-Item -Path $keyPath -Force | Out-Null
    Set-ItemProperty -LiteralPath $keyPath -Name $Name -Value $Value
}
$prevTheme = Get-RegValue -SubKey "ui" -Name "theme"
$prevLanguage = Get-RegValue -SubKey "ui" -Name "language"
$prevGpu = Get-RegValue -SubKey "preview" -Name "gpuEnabled"

$hookNames = @(
    "WITCHFINDER_SEED", "WITCHFINDER_AUTOSTART", "WITCHFINDER_SHOT", "WITCHFINDER_SHOT_DELAY",
    "WITCHFINDER_PAGE", "WITCHFINDER_OVERLAY", "WITCHFINDER_DARK", "WITCHFINDER_LOCALE",
    "WITCHFINDER_MODE", "WITCHFINDER_PLATFORM", "WITCHFINDER_ACTIVITY", "WITCHFINDER_ACTIVITY_TAB",
    "WITCHFINDER_CHECK_UPDATES", "WITCHFINDER_WIDTH", "WITCHFINDER_HEIGHT",
    "WITCHFINDER_LOCALE_AFTER", "WITCHFINDER_LOCALE_AFTER_MS"
)
function Clear-Hooks {
    foreach ($h in $hookNames) { Remove-Item -Path "env:$h" -ErrorAction SilentlyContinue }
}

# ---- scenarios --------------------------------------------------------------
$knownSeed = "-143551518615525778"
$scenarios = @(
    @{ Name = "smoke-01-initial"; Delay = 1800; Env = @{} },
    @{ Name = "smoke-02-running"; Delay = 3000; Timeout = 35000; Slow = $true; Env = @{ WITCHFINDER_SEED = $knownSeed; WITCHFINDER_AUTOSTART = "1" } },
    @{ Name = "smoke-03-done-known"; Delay = 9500; Timeout = 45000; Slow = $true; Env = @{ WITCHFINDER_SEED = $knownSeed; WITCHFINDER_AUTOSTART = "1" } },
    @{ Name = "smoke-04-nohit-123456789"; Delay = 9500; Timeout = 45000; Slow = $true; Env = @{ WITCHFINDER_SEED = "123456789"; WITCHFINDER_AUTOSTART = "1" } },
    @{ Name = "smoke-05-invalid-seed-abc"; Delay = 2600; Timeout = 35000; Env = @{ WITCHFINDER_SEED = "abc"; WITCHFINDER_AUTOSTART = "1" } },
    @{ Name = "smoke-06-bedrock"; Delay = 1800; Env = @{ WITCHFINDER_PLATFORM = "1" } },
    @{ Name = "smoke-07-farm-mode"; Delay = 1800; Env = @{ WITCHFINDER_MODE = "1" } },
    @{ Name = "smoke-08-seeds-page"; Delay = 1800; Env = @{ WITCHFINDER_PAGE = "1" } },
    @{ Name = "smoke-09-settings-page"; Delay = 1800; Env = @{ WITCHFINDER_PAGE = "2" } },
    @{ Name = "smoke-10-overlay-help"; Delay = 1800; Env = @{ WITCHFINDER_OVERLAY = "help" } },
    @{ Name = "smoke-11-overlay-about"; Delay = 1800; Env = @{ WITCHFINDER_OVERLAY = "about" } },
    @{ Name = "smoke-12-overlay-update"; Delay = 1800; Env = @{ WITCHFINDER_OVERLAY = "update" } },
    @{ Name = "smoke-13-overlay-gpu"; Delay = 1800; Env = @{ WITCHFINDER_OVERLAY = "gpu" } },
    @{ Name = "smoke-14-overlay-more"; Delay = 1800; Env = @{ WITCHFINDER_OVERLAY = "more" } },
    @{ Name = "smoke-15-overlay-lowy"; Delay = 1800; Env = @{ WITCHFINDER_OVERLAY = "lowY" } },
    @{ Name = "smoke-16-overlay-validate"; Delay = 1800; Env = @{ WITCHFINDER_OVERLAY = "validate" } },
    @{ Name = "smoke-17-dark"; Delay = 1800; Env = @{ WITCHFINDER_DARK = "1" } },
    @{ Name = "smoke-18-english-done"; Delay = 9500; Timeout = 45000; Slow = $true; Env = @{ WITCHFINDER_LOCALE = "en"; WITCHFINDER_SEED = $knownSeed; WITCHFINDER_AUTOSTART = "1" } },
    @{ Name = "smoke-19-zh-tw-done"; Delay = 9500; Timeout = 45000; Slow = $true; Env = @{ WITCHFINDER_LOCALE = "zh_TW"; WITCHFINDER_SEED = $knownSeed; WITCHFINDER_AUTOSTART = "1" } },
    @{ Name = "smoke-20-activity-progress"; Delay = 9500; Timeout = 45000; Slow = $true; Env = @{ WITCHFINDER_ACTIVITY = "1"; WITCHFINDER_ACTIVITY_TAB = "0"; WITCHFINDER_SEED = $knownSeed; WITCHFINDER_AUTOSTART = "1" } },
    @{ Name = "smoke-21-activity-feedback"; Delay = 1800; Env = @{ WITCHFINDER_ACTIVITY = "1"; WITCHFINDER_ACTIVITY_TAB = "1" } },
    @{ Name = "smoke-22-activity-log"; Delay = 1800; Env = @{ WITCHFINDER_ACTIVITY = "1"; WITCHFINDER_ACTIVITY_TAB = "2" } },
    @{ Name = "smoke-23-activity-terminal"; Delay = 1800; Env = @{ WITCHFINDER_ACTIVITY = "1"; WITCHFINDER_ACTIVITY_TAB = "3" } },
    @{ Name = "smoke-24-update-check"; Delay = 8000; Timeout = 40000; Slow = $true; Env = @{ WITCHFINDER_OVERLAY = "update"; WITCHFINDER_CHECK_UPDATES = "1" } },
    @{ Name = "smoke-25-dark-done"; Delay = 9500; Timeout = 45000; Slow = $true; Env = @{ WITCHFINDER_DARK = "1"; WITCHFINDER_SEED = $knownSeed; WITCHFINDER_AUTOSTART = "1" } },
    @{ Name = "smoke-26-min-size"; Delay = 1800; Width = 1000; Height = 650; Env = @{ WITCHFINDER_WIDTH = "1000"; WITCHFINDER_HEIGHT = "650" } },
    @{ Name = "smoke-27-locale-switch-en"; Delay = 4200; Timeout = 35000; Env = @{ WITCHFINDER_LOCALE_AFTER = "en"; WITCHFINDER_LOCALE_AFTER_MS = "2000" } },
    @{ Name = "smoke-28-locale-switch-running"; Delay = 5200; Timeout = 40000; Slow = $true; Env = @{ WITCHFINDER_SEED = $knownSeed; WITCHFINDER_AUTOSTART = "1"; WITCHFINDER_LOCALE_AFTER = "en"; WITCHFINDER_LOCALE_AFTER_MS = "3000" } },
    # Extra final-rebuild checks: English narrow layout / overlays + runtime switch to zh_TW.
    @{ Name = "smoke-29-min-size-en-done"; Delay = 9500; Timeout = 45000; Width = 1000; Height = 650; Slow = $true; Env = @{ WITCHFINDER_LOCALE = "en"; WITCHFINDER_WIDTH = "1000"; WITCHFINDER_HEIGHT = "650"; WITCHFINDER_SEED = $knownSeed; WITCHFINDER_AUTOSTART = "1" } },
    @{ Name = "smoke-30-settings-en-min"; Delay = 1800; Width = 1000; Height = 650; Env = @{ WITCHFINDER_LOCALE = "en"; WITCHFINDER_PAGE = "2"; WITCHFINDER_WIDTH = "1000"; WITCHFINDER_HEIGHT = "650" } },
    @{ Name = "smoke-31-about-en"; Delay = 1800; Env = @{ WITCHFINDER_LOCALE = "en"; WITCHFINDER_OVERLAY = "about" } },
    @{ Name = "smoke-32-validate-en-min"; Delay = 1800; Width = 1000; Height = 650; Env = @{ WITCHFINDER_LOCALE = "en"; WITCHFINDER_OVERLAY = "validate"; WITCHFINDER_WIDTH = "1000"; WITCHFINDER_HEIGHT = "650" } },
    @{ Name = "smoke-33-locale-switch-zh-tw"; Delay = 4200; Timeout = 35000; Env = @{ WITCHFINDER_LOCALE_AFTER = "zh_TW"; WITCHFINDER_LOCALE_AFTER_MS = "2000" } }
)
foreach ($s in $scenarios) {
    if (-not $s.ContainsKey("Env")) { $s["Env"] = @{} }
    if (-not $s["Env"].ContainsKey("WITCHFINDER_DARK")) { $s["Env"]["WITCHFINDER_DARK"] = "0" }
    if (-not $s["Env"].ContainsKey("WITCHFINDER_LOCALE")) { $s["Env"]["WITCHFINDER_LOCALE"] = "zh_CN" }
    if (-not $s.ContainsKey("Timeout")) { $s["Timeout"] = 30000 }
    if (-not $s.ContainsKey("Width")) { $s["Width"] = 1280 }
    if (-not $s.ContainsKey("Height")) { $s["Height"] = 860 }
    if (-not $s.ContainsKey("Slow")) { $s["Slow"] = $false }
}
$selected = @($scenarios)
if ($Filter) { $selected = @($selected | Where-Object { $_.Name -match $Filter }) }
if ($SkipSlow) { $selected = @($selected | Where-Object { -not $_.Slow }) }
if ($selected.Count -eq 0) { throw "no scenarios selected (filter '$Filter')" }

function Get-PngInfo {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -lt 24) { return $null }
    $sig = @(137, 80, 78, 71, 13, 10, 26, 10)
    for ($i = 0; $i -lt 8; $i++) { if ($bytes[$i] -ne $sig[$i]) { return $null } }
    $w = ([int]$bytes[16] -shl 24) -bor ([int]$bytes[17] -shl 16) -bor ([int]$bytes[18] -shl 8) -bor [int]$bytes[19]
    $h = ([int]$bytes[20] -shl 24) -bor ([int]$bytes[21] -shl 16) -bor ([int]$bytes[22] -shl 8) -bor [int]$bytes[23]
    return [pscustomobject]@{ Bytes = $bytes.Length; Width = $w; Height = $h; Hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash }
}

# ---- preconditions ----------------------------------------------------------
Write-Host "== WitchFinder v0.2 env-driven UI smoke =="
Write-Host "[INFO] app=$exe"
Write-Host "[INFO] out=$OutDir; scenarios=$($selected.Count); skipSlow=$SkipSlow"
Check (Test-Path -LiteralPath (Join-Path $AppDir "WitchFinder\qmldir")) "runtime has WitchFinder/qmldir next to exe"
$i18nOk = $true
foreach ($loc in @("en", "zh_CN", "zh_TW")) {
    if (-not (Test-Path -LiteralPath (Join-Path $AppDir "i18n\$loc.qm"))) { $i18nOk = $false }
}
Check $i18nOk "runtime has external i18n/{en,zh_CN,zh_TW}.qm next to exe"

$results = New-Object System.Collections.Generic.List[object]
try {
    foreach ($s in $selected) {
        $name = [string]$s.Name
        $delay = [int]$s.Delay
        $timeout = [int]$s.Timeout
        $pngPath = Join-Path $OutDir ($name + ".png")
        $errPath = Join-Path $OutDir ($name + ".stderr.txt")
        $outPath = Join-Path $OutDir ($name + ".stdout.txt")
        foreach ($p in @($pngPath, $errPath, $outPath)) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }

        Clear-Hooks
        foreach ($k in $s["Env"].Keys) { Set-Item -Path "env:$k" -Value ([string]$s["Env"][$k]) }
        $env:WITCHFINDER_SHOT = $pngPath
        $env:WITCHFINDER_SHOT_DELAY = "$delay"

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $exe
        $psi.WorkingDirectory = $AppDir
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.CreateNoWindow = $true

        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $proc = [System.Diagnostics.Process]::Start($psi)
        $finished = $proc.WaitForExit($timeout)
        $timedOut = $false
        if (-not $finished) {
            $timedOut = $true
            try { $proc.Kill() } catch { }
            $proc.WaitForExit(5000) | Out-Null
        } else {
            $proc.WaitForExit()
        }
        $sw.Stop()
        $stderr = ""
        $stdout = ""
        try { $stderr = $proc.StandardError.ReadToEnd() } catch { }
        try { $stdout = $proc.StandardOutput.ReadToEnd() } catch { }
        $exitCode = $null
        try { if ($finished) { $exitCode = $proc.ExitCode } } catch { }
        [System.IO.File]::WriteAllText($errPath, $stderr, [System.Text.UTF8Encoding]::new($false))
        [System.IO.File]::WriteAllText($outPath, $stdout, [System.Text.UTF8Encoding]::new($false))
        $wall = $sw.Elapsed.TotalSeconds

        $png = Get-PngInfo -Path $pngPath
        $label = $name
        Check (-not $timedOut) "${label}: process exited within ${timeout} ms"
        Check ($exitCode -eq 0) "${label}: exit code 0 (got $exitCode)"
        Check ([string]::IsNullOrWhiteSpace($stderr)) "${label}: stderr empty (no QML/binding warnings; got $($stderr.Length) chars)"
        Check ([string]::IsNullOrWhiteSpace($stdout)) "${label}: stdout empty (got $($stdout.Length) chars)"
        Check ($null -ne $png) "${label}: screenshot is a valid PNG"
        if ($null -ne $png) {
            Check ($png.Bytes -ge 20000) "${label}: screenshot size $($png.Bytes) bytes >= 20 KB"
            Check ($png.Width -eq [int]$s.Width -and $png.Height -eq [int]$s.Height) "${label}: screenshot is $($s.Width)x$($s.Height) (got $($png.Width)x$($png.Height))"
        }
        $hashText = if ($null -ne $png) { $png.Hash.Substring(0, 12) } else { "-" }
        $pngBytes = if ($null -ne $png) { $png.Bytes } else { 0 }
        Write-Host ("  {0,-30} exit={1} wall={2,5:N1}s png={3,7} stderr={4} sha={5}" -f $name, $exitCode, $wall, $pngBytes, $stderr.Length, $hashText)
        if (-not [string]::IsNullOrWhiteSpace($stderr)) {
            ($stderr -split "`n" | Select-Object -First 6) | ForEach-Object { Write-Host "    stderr: $($_.Trim())" }
        }
        $results.Add([pscustomobject]@{
            name = $name
            env = $s["Env"]
            delayMs = $delay
            wallSeconds = [double]$wall
            exitCode = $exitCode
            stderrLength = $stderr.Length
            stdoutLength = $stdout.Length
            pngBytes = $pngBytes
            width = if ($null -ne $png) { $png.Width } else { 0 }
            height = if ($null -ne $png) { $png.Height } else { 0 }
            sha256 = if ($null -ne $png) { $png.Hash } else { "" }
        })
    }
} finally {
    Clear-Hooks
    Set-RegValue -SubKey "ui" -Name "theme" -Value $prevTheme
    Set-RegValue -SubKey "ui" -Name "language" -Value $prevLanguage
    Set-RegValue -SubKey "preview" -Name "gpuEnabled" -Value $prevGpu
}

# ---- cross-scenario checks --------------------------------------------------
$withPng = @($results | Where-Object { $_.pngBytes -gt 0 -and $_.sha256 })
if ($withPng.Count -eq $results.Count) {
    $dupes = @($withPng | Group-Object sha256 | Where-Object { $_.Count -gt 1 })
    if ($dupes.Count -gt 0) {
        $desc = @($dupes | ForEach-Object { ($_.Group | ForEach-Object { $_.name }) -join " == " })
        Check $false ("all scenario screenshots are pairwise distinct; duplicates: " + ($desc -join " ; "))
    } else {
        Check $true "all $($withPng.Count) scenario screenshots are pairwise distinct (each env hook changes the rendered UI)"
    }
}

# Quick content sanity from the scenario names that were actually run:
$hasInitial = @($results | Where-Object { $_.name -eq "smoke-01-initial" }).Count -gt 0
$hasDone = @($results | Where-Object { $_.name -eq "smoke-03-done-known" }).Count -gt 0
if ($hasInitial -and $hasDone) {
    $a = @($results | Where-Object { $_.name -eq "smoke-01-initial" })[0]
    $b = @($results | Where-Object { $_.name -eq "smoke-03-done-known" })[0]
    Check ($a.sha256 -ne $b.sha256) "initial vs completed-known screenshots differ"
}

if (-not $JsonPath) { $JsonPath = Join-Path $OutDir "ui-smoke-results.json" }
$json = [ordered]@{
    appDir = $AppDir
    exe = $exe
    date = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    filter = $Filter
    skipSlow = [bool]$SkipSlow
    scenarioCount = $results.Count
    results = $results
} | ConvertTo-Json -Depth 6
[System.IO.File]::WriteAllText($JsonPath, $json, [System.Text.UTF8Encoding]::new($false))
Write-Host "[INFO] JSON summary written to $JsonPath"

if ($script:failures -eq 0) {
    Write-Host "`nUI SMOKE PASSED ($($script:checks) checks, $($results.Count) scenarios)" -ForegroundColor Green
    exit 0
}
Write-Host "`n$($script:failures) UI smoke check(s) FAILED ($($script:checks) checks)" -ForegroundColor Red
exit 1
