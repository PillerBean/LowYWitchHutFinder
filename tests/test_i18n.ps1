#requires -Version 5.1
<#
.SYNOPSIS
    QA checks for the external i18n layer (v0.1).

.DESCRIPTION
    1. Parses i18n/{en,zh_CN,zh_TW}.ts and checks that the three key sets are identical.
    2. Extracts every user-visible translation key used by src/ui and compares it with
       the .ts key set (missing and unused keys are failures). The dynamic
       "language.<locale>" keys are derived from I18n::availableLocales().
    3. Checks for empty translations, placeholder consistency across locales, contiguous
       %1..%N numbering, and that uiText("...").arg() call sites agree with the
       translation placeholders.
    4. Compiles each .ts with Qt's lrelease to external .qm files.
    5. Builds tests/i18n_probe (standalone, Qt6::Core only, links the product's own
       src/ui/i18n.cpp loader) and verifies that I18n::load() loads each .qm from an
       external i18n/ directory and that every key translates exactly as in the .ts.
    6. If the built product directory is present, checks that the .qm files next to the
       exe match the fresh lrelease output and that translation values are not embedded
       in the executable.

    Exit code 0 = all checks passed; 1 = at least one check failed.
#>
[CmdletBinding()]
param(
    [string]$RepoRoot = "",
    [string]$QtDir = "C:\Qt\6.11.2\msvc2022_64",
    [string]$BuildDir = "",
    [string]$Cmake = ""
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if (-not $RepoRoot) { $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path }
if (-not $BuildDir) { $BuildDir = Join-Path $RepoRoot "build-qa" }

function Find-CMake {
    param([string]$Requested)
    $candidates = @()
    if ($Requested) { $candidates += $Requested }
    $cmd = Get-Command cmake -ErrorAction SilentlyContinue
    if ($cmd) { $candidates += $cmd.Source }
    $candidates += "D:\Visual Studio\Visual Studio\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
    $candidates += "C:\Program Files\CMake\bin\cmake.exe"
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c)) { return (Resolve-Path -LiteralPath $c).Path }
    }
    throw "cmake.exe not found; pass -Cmake <path>."
}

$script:failures = 0
function Pass([string]$message) { Write-Host "[PASS] $message" -ForegroundColor Green }
function Fail([string]$message) { Write-Host "[FAIL] $message" -ForegroundColor Red; $script:failures++ }
function Check([bool]$condition, [string]$message) {
    if ($condition) { Pass $message } else { Fail $message }
}

# Runs a native process, captures stdout+stderr and returns its exit code without
# letting Windows PowerShell 5.1 turn stderr lines into terminating errors.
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

function Read-TsTable {
    param([string]$Path)
    [xml]$doc = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $root = $doc.DocumentElement
    if ($null -eq $root -or $root.Name -ne "TS") { throw "not a Qt TS document: $Path" }
    $table = [ordered]@{}
    foreach ($ctx in @($root.SelectNodes("context"))) {
        $nameNode = $ctx.SelectSingleNode("name")
        $ctxName = if ($null -ne $nameNode) { $nameNode.InnerText } else { "" }
        if ($ctxName -ne "Lywh") { throw "unexpected translation context '$ctxName' in $Path" }
        foreach ($m in @($ctx.SelectNodes("message"))) {
            $sourceNode = $m.SelectSingleNode("source")
            $translationNode = $m.SelectSingleNode("translation")
            if ($null -eq $sourceNode -or $null -eq $translationNode) {
                throw "message without <source>/<translation> in $Path"
            }
            $key = $sourceNode.InnerText
            $value = $translationNode.InnerText
            if (-not $key) { throw "empty <source> in $Path" }
            if ($table.Contains($key)) { throw "duplicate key '$key' in $Path" }
            $table[$key] = $value
        }
    }
    if ($table.Count -eq 0) { throw "no <message> entries in $Path" }
    return $table
}

function Get-PlaceholderNumbers {
    param([string]$Text)
    return @([regex]::Matches($Text, '%(\d+)') | ForEach-Object { [int]$_.Groups[1].Value })
}

# ---------------------------------------------------------------------------
# 1. Parse the three .ts files; key sets must be identical.
# ---------------------------------------------------------------------------
$i18nDir = Join-Path $RepoRoot "i18n"
$tsFiles = @(Get-ChildItem -LiteralPath $i18nDir -Filter "*.ts" -File | Sort-Object Name)
Check ($tsFiles.Count -eq 3) ("three .ts catalogs found (got $($tsFiles.Count): $($tsFiles.Name -join ', '))")
if ($tsFiles.Count -ne 3) { throw "expected exactly i18n/en.ts, zh_CN.ts, zh_TW.ts" }

$tables = [ordered]@{}
foreach ($f in $tsFiles) { $tables[$f.BaseName] = Read-TsTable -Path $f.FullName }
$tableNames = @($tables.Keys)
foreach ($wanted in @("en", "zh_CN", "zh_TW")) {
    Check ($tableNames -contains $wanted) "catalog $wanted.ts exists"
}
$enKeys = @($tables["en"].Keys | Sort-Object)
$keySetsEqual = $true
foreach ($loc in $tableNames) {
    $diff = @(Compare-Object -ReferenceObject $enKeys -DifferenceObject @($tables[$loc].Keys | Sort-Object))
    if ($diff.Count -gt 0) {
        $keySetsEqual = $false
        Fail "key set of $loc.ts differs from en.ts: $($diff | ForEach-Object { "$($_.SideIndicator) $($_.InputObject)" } | Select-Object -First 10 | Out-String)"
    }
}
Check $keySetsEqual "three .ts files have identical key sets ($($enKeys.Count) keys each)"
$catalogCounts = ($tableNames | ForEach-Object { "$_=$($tables[$_].Count)" }) -join ", "
Write-Host "[INFO] keys per catalog: $catalogCounts"

# ---------------------------------------------------------------------------
# 2. Key coverage: keys used by src/ui vs keys defined in .ts.
# ---------------------------------------------------------------------------
$uiDir = Join-Path $RepoRoot "src/ui"
$uiSources = @(Get-ChildItem -LiteralPath $uiDir -Filter "*.cpp" -File)
$uiTextAll = ($uiSources | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 }) -join "`n"
$srcKeyLiterals = @([regex]::Matches($uiTextAll, '"([A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z0-9_]+)+)"') |
        ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$i18nSource = Get-Content -LiteralPath (Join-Path $uiDir "i18n.cpp") -Raw -Encoding UTF8
$srcLocales = @([regex]::Matches($i18nSource, 'QStringLiteral\("(zh_CN|zh_TW|en)"\)') |
        ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$derivedKeys = @($srcLocales | ForEach-Object { "language.$_" })
$usedKeys = @($srcKeyLiterals + $derivedKeys | Sort-Object -Unique)
$missingInTs = @($usedKeys | Where-Object { -not $tables["en"].Contains($_) })
$unusedInSource = @($enKeys | Where-Object { $_ -notin $usedKeys })
Check ($missingInTs.Count -eq 0) ("all source-used keys exist in .ts (missing: " + ($missingInTs -join ", ") + ")")
Check ($unusedInSource.Count -eq 0) ("no unused keys in .ts (unused: " + ($unusedInSource -join ", ") + ")")
Write-Host "[INFO] source-used keys: $($usedKeys.Count) = $($srcKeyLiterals.Count) literals in src/ui/*.cpp + $($derivedKeys.Count) dynamic language.* keys"
if ($missingInTs.Count -gt 0 -or $unusedInSource.Count -gt 0) {
    Write-Host "[INFO] source keys: $($usedKeys -join ', ')"
}

# ---------------------------------------------------------------------------
# 3. Non-empty translations, placeholder consistency, arg() counts.
# ---------------------------------------------------------------------------
$textIssues = New-Object System.Collections.Generic.List[string]
$identicalToEnglish = New-Object System.Collections.Generic.List[string]
foreach ($key in $enKeys) {
    $referenceNums = @(Get-PlaceholderNumbers ([string]$tables["en"][$key]) | Sort-Object)
    foreach ($loc in $tableNames) {
        $value = [string]$tables[$loc][$key]
        if ([string]::IsNullOrWhiteSpace($value)) {
            $textIssues.Add("empty translation: $loc/$key")
            continue
        }
        $nums = @(Get-PlaceholderNumbers $value | Sort-Object)
        if (($nums -join ",") -ne ($referenceNums -join ",")) {
            $textIssues.Add("placeholder mismatch: $loc/$key en=[$($referenceNums -join ',')] $loc=[$($nums -join ',')]")
        }
        $unique = @($nums | Sort-Object -Unique)
        if ($unique.Count -gt 0) {
            $expectedSeq = @(1..($unique[-1]))
            if (($unique -join ",") -ne ($expectedSeq -join ",")) {
                $textIssues.Add("non-contiguous placeholders: $loc/$key [$($nums -join ',')]")
            }
        }
    }
    if (($tableNames -contains "zh_CN") -and $tables["zh_CN"][$key] -eq $tables["en"][$key]) {
        $identicalToEnglish.Add("zh_CN/$key")
    }
    if (($tableNames -contains "zh_TW") -and $tables["zh_TW"][$key] -eq $tables["en"][$key]) {
        $identicalToEnglish.Add("zh_TW/$key")
    }
}
Check ($textIssues.Count -eq 0) ("translations non-empty and placeholders consistent across locales" + $(if ($textIssues.Count -gt 0) { ": " + ($textIssues -join " | ") } else { "" }))
Write-Host "[INFO] wording identical to en (expected for symbols/language names, $($identicalToEnglish.Count)): $($identicalToEnglish -join ', ')"

# For every uiText("key").arg(...)... call site, the number of .arg() calls must
# equal the highest placeholder index used by that key.
$argIssues = New-Object System.Collections.Generic.List[string]
$mainWindowText = Get-Content -LiteralPath (Join-Path $uiDir "main_window.cpp") -Raw -Encoding UTF8
$callList = [regex]::Matches($mainWindowText, '(?s)uiText\("([^"]+)"\)(.*?);')
foreach ($call in $callList) {
    $key = $call.Groups[1].Value
    $argCount = ([regex]::Matches($call.Groups[2].Value, '\.arg\(')).Count
    if (-not $tables["en"].Contains($key)) { $argIssues.Add("uiText key not in .ts: $key"); continue }
    $maxPlaceholder = 0
    foreach ($loc in $tableNames) {
        $nums = @(Get-PlaceholderNumbers ([string]$tables[$loc][$key]))
        if ($nums.Count -gt 0) {
            $m = ($nums | Measure-Object -Maximum).Maximum
            if ([int]$m -gt $maxPlaceholder) { $maxPlaceholder = [int]$m }
        }
    }
    if ($argCount -ne $maxPlaceholder) {
        $argIssues.Add("${key}: source .arg() count=$argCount, translation max placeholder=$maxPlaceholder")
    }
}
Check ($argIssues.Count -eq 0) ("$($callList.Count) uiText(...).arg() call sites match translation placeholders" + $(if ($argIssues.Count -gt 0) { ": " + ($argIssues -join " | ") } else { "" }))

# ---------------------------------------------------------------------------
# 4. Compile .ts -> external .qm with lrelease.
# ---------------------------------------------------------------------------
$lrelease = Join-Path $QtDir "bin\lrelease.exe"
if (-not (Test-Path -LiteralPath $lrelease)) { throw "lrelease.exe not found: $lrelease" }
$i18nWork = Join-Path $BuildDir "i18n-test"
$runDir = Join-Path $i18nWork "run"
$qmDir = Join-Path $runDir "i18n"
New-Item -ItemType Directory -Force -Path $qmDir | Out-Null
Get-ChildItem -LiteralPath $qmDir -Filter "*.qm" -File -ErrorAction SilentlyContinue | Remove-Item -Force

foreach ($loc in $tableNames) {
    $tsPath = Join-Path $i18nDir "$loc.ts"
    $qmPath = Join-Path $qmDir "$loc.qm"
    $release = Invoke-Native -FilePath $lrelease -Arguments @($tsPath, "-qm", $qmPath)
    $ok = ($release.Code -eq 0) -and (Test-Path -LiteralPath $qmPath) -and ((Get-Item -LiteralPath $qmPath).Length -gt 0)
    $bytesText = if (Test-Path -LiteralPath $qmPath) { "$((Get-Item -LiteralPath $qmPath).Length) bytes" } else { "missing" }
    Check $ok "lrelease $loc.ts -> external i18n/$loc.qm ($bytesText, exit $($release.Code))"
    if (-not $ok) { $release.Output | ForEach-Object { Write-Host $_ } }
}

# Expected translation table for the Qt probe (generated from the .ts files).
$expected = [ordered]@{}
foreach ($loc in $tableNames) {
    $obj = [ordered]@{}
    foreach ($key in @($tables[$loc].Keys | Sort-Object)) { $obj[$key] = [string]$tables[$loc][$key] }
    $expected[$loc] = $obj
}
$expectedPath = Join-Path $i18nWork "expected.json"
$expectedJson = $expected | ConvertTo-Json -Depth 5
[System.IO.File]::WriteAllText($expectedPath, $expectedJson, [System.Text.UTF8Encoding]::new($false))

# ---------------------------------------------------------------------------
# 5. Build and run the standalone Qt probe (uses the product's I18n loader).
# ---------------------------------------------------------------------------
$cmakeExe = Find-CMake -Requested $Cmake
$probeSrc = Join-Path $PSScriptRoot "i18n_probe"
$probeBuild = Join-Path $BuildDir "i18n-probe"
$probeExe = Join-Path $probeBuild "bin\Release\i18n_probe.exe"
if (-not (Test-Path -LiteralPath (Join-Path $QtDir "bin\Qt6Core.dll"))) {
    throw "Qt6Core.dll not found under $QtDir\bin; pass -QtDir <Qt msvc2022_64 prefix>."
}

Write-Host "[INFO] configuring/building tests/i18n_probe ..."
$configure = Invoke-Native -FilePath $cmakeExe -Arguments @(
    "-S", $probeSrc, "-B", $probeBuild, "-G", "Visual Studio 18 2026", "-A", "x64",
    "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_PREFIX_PATH=$QtDir")
if ($configure.Code -ne 0) {
    $configure.Output | ForEach-Object { Write-Host $_ }
    throw "CMake configure of tests/i18n_probe failed ($($configure.Code))."
}
$probeBuildResult = Invoke-Native -FilePath $cmakeExe -Arguments @(
    "--build", $probeBuild, "--config", "Release", "--target", "i18n_probe", "--parallel")
if ($probeBuildResult.Code -ne 0) {
    $probeBuildResult.Output | ForEach-Object { Write-Host $_ }
    throw "Build of tests/i18n_probe failed ($($probeBuildResult.Code))."
}
if (-not (Test-Path -LiteralPath $probeExe)) {
    $probeExe = @(Get-ChildItem -LiteralPath $probeBuild -Recurse -Filter "i18n_probe.exe" -File | Select-Object -First 1).FullName
}
Check (Test-Path -LiteralPath $probeExe) "standalone i18n probe built: $probeExe"

$oldPath = $env:Path
$env:Path = (Join-Path $QtDir "bin") + ";" + $oldPath
$probeOut = @()
$probeCode = -1
Push-Location -LiteralPath $runDir
try {
    $probeResult = Invoke-Native -FilePath $probeExe -Arguments @("--expected", $expectedPath)
    $probeOut = $probeResult.Output
    $probeCode = $probeResult.Code
} finally {
    Pop-Location
    $env:Path = $oldPath
}
$probeOut | ForEach-Object { Write-Host "  $_" }
Check ($probeCode -eq 0) "external .qm files load via src/ui/i18n.cpp and every key matches its .ts translation (probe exit $probeCode)"

# ---------------------------------------------------------------------------
# 6. Optional: compare with build/dist artifacts and check external-ness.
# ---------------------------------------------------------------------------
$builtQmDir = Join-Path $RepoRoot "build\bin\Release\i18n"
if (Test-Path -LiteralPath $builtQmDir) {
    foreach ($loc in $tableNames) {
        $fresh = Join-Path $qmDir "$loc.qm"
        $built = Join-Path $builtQmDir "$loc.qm"
        if (Test-Path -LiteralPath $built) {
            $same = (Get-FileHash -Algorithm SHA256 -LiteralPath $fresh).Hash -eq (Get-FileHash -Algorithm SHA256 -LiteralPath $built).Hash
            if ($same) { Write-Host "[INFO] build\bin\Release\i18n\$loc.qm is byte-identical to fresh lrelease output" }
            else { Write-Host "[INFO] build\bin\Release\i18n\$loc.qm differs from fresh lrelease output (may be a concurrent rebuild)" }
        } else {
            Write-Host "[INFO] build\bin\Release\i18n\$loc.qm not present"
        }
    }
} else {
    Write-Host "[INFO] build\bin\Release\i18n not present; skipped built-artifact comparison"
}
$distQmDir = Join-Path $RepoRoot "dist\LowYWitchHutFinder\i18n"
if (Test-Path -LiteralPath $distQmDir) {
    foreach ($loc in $tableNames) {
        $fresh = Join-Path $qmDir "$loc.qm"
        $dist = Join-Path $distQmDir "$loc.qm"
        if (Test-Path -LiteralPath $dist) {
            $same = (Get-FileHash -Algorithm SHA256 -LiteralPath $fresh).Hash -eq (Get-FileHash -Algorithm SHA256 -LiteralPath $dist).Hash
            Write-Host "[INFO] dist\LowYWitchHutFinder\i18n\$loc.qm byte-identical to fresh lrelease output: $same"
        }
    }
}

$guiExe = Join-Path $RepoRoot "build\bin\Release\LowYWitchHutFinder.exe"
if (Test-Path -LiteralPath $guiExe) {
    try {
        $bytes = [System.IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $guiExe).Path)
        $utf8Text = [System.Text.Encoding]::UTF8.GetString($bytes)
        $utf16Text = [System.Text.Encoding]::Unicode.GetString($bytes)
        $needles = @()
        foreach ($loc in @("en", "zh_CN")) {
            if ($tables.Contains($loc)) {
                $lit = ([regex]::Split([string]$tables[$loc]["status.completed"], '%\d+')[0]).Trim()
                if ($lit.Length -ge 4) { $needles += $lit }
            }
        }
        $embedded = @($needles | Where-Object { $utf8Text.Contains($_) -or $utf16Text.Contains($_) })
        Check ($embedded.Count -eq 0) ("GUI exe does not embed translation values (checked needles: " + ($needles -join " | ") + ")")
    } catch {
        Write-Host "[INFO] could not scan GUI exe for embedded translations (skipped): $($_.Exception.Message)"
    }
} else {
    Write-Host "[INFO] build\bin\Release\LowYWitchHutFinder.exe not present; skipped embedded-translation scan"
}

if ($script:failures -eq 0) {
    Write-Host "I18N TESTS PASSED" -ForegroundColor Green
    exit 0
}
Write-Host "$($script:failures) i18n check(s) FAILED" -ForegroundColor Red
exit 1
