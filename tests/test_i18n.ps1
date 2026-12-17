#requires -Version 5.1
<#
.SYNOPSIS
    QA checks for WitchFinder v0.3 external i18n (Chinese source text = key).

.DESCRIPTION
    v0.3 i18n model (597 source strings; count is derived dynamically):
      * QML: qsTranslate("WitchFinder", "<Chinese source>")
      * C++: I18n::t("<Chinese source>")
      * i18n/{zh_CN,zh_TW,en}.ts use the Chinese source text as <source> (key),
        with context "WitchFinder". zh_CN translations equal the source.

    Checks:
      1. Extract every literal source string from src/ui/qml/**/*.qml and
         src/ui/**/*.cpp (excluding i18n.cpp), mirroring scripts/i18n_extract.py.
         Flag non-literal qsTranslate / I18n::t calls.
      2. Parse the three .ts catalogs (context WitchFinder): identical key sets,
         same set as the extracted sources, no missing/unused keys, no duplicates.
      3. Non-empty translations; zh_CN == source; placeholder (%N) multiset and
         contiguous numbering consistent across source and locales; C++
         I18n::t("...").arg(...) and QML qsTranslate(...).arg(...) chains match
         the placeholder count of their source strings.
      4. Compile the .ts with Qt lrelease to external .qm files.
      5. Build and run the standalone Qt probe (links the product's own
         src/ui/i18n.cpp loader) and compare all keys of all locales against the
         .ts; verify locale switching and failed-load state retention.
      6. Compare fresh .qm against build\bin\Release\i18n and dist\WitchFinder\i18n
         (byte-identical expected when present); scan the GUI exe for embedded
         English / Traditional translations (external-only requirement).
      7. If the .ts files are still the old v0.1 dotted-key catalogs, exit 3 with
         a [PENDING] message instead of a misleading failure.

    Exit codes: 0 = all passed; 3 = v0.1 old .ts still present (waiting for the
    v0.2 catalogs); 1 = real check failure.
#>
[CmdletBinding()]
param(
    [string]$RepoRoot = "",
    [string]$QtDir = "C:\Qt\6.11.2\msvc2022_64",
    [string]$BuildDir = "",
    [string]$Cmake = "",
    [string]$GuiExe = "",
    [string]$DistDir = ""
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if (-not $RepoRoot) { $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path }
if (-not $BuildDir) { $BuildDir = Join-Path $RepoRoot "build-qa" }
if (-not $GuiExe) { $GuiExe = Join-Path $RepoRoot "build\bin\Release\WitchFinder.exe" }
if (-not $DistDir) { $DistDir = Join-Path $RepoRoot "dist\WitchFinder" }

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
$script:checks = 0
function Pass([string]$message) { Write-Host "[PASS] $message" -ForegroundColor Green }
function Fail([string]$message) { Write-Host "[FAIL] $message" -ForegroundColor Red; $script:failures++ }
function Check([bool]$condition, [string]$message) {
    $script:checks++
    if ($condition) { Pass $message } else { Fail $message }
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

function ConvertFrom-CLiteral {
    param([string]$Text)
    $sb = New-Object System.Text.StringBuilder
    $map = @{ "n" = "`n"; "t" = "`t"; "r" = "`r"; '"' = '"'; '\' = '\' }
    $i = 0
    while ($i -lt $Text.Length) {
        if ($Text[$i] -eq '\' -and ($i + 1) -lt $Text.Length) {
            $n = [string]$Text[$i + 1]
            if ($map.ContainsKey($n)) {
                [void]$sb.Append($map[$n]); $i += 2; continue
            }
            if ($n -eq "u" -and ($i + 5) -lt $Text.Length) {
                try {
                    $code = [Convert]::ToInt32($Text.Substring($i + 2, 4), 16)
                    [void]$sb.Append([char]$code); $i += 6; continue
                } catch { }
            }
        }
        [void]$sb.Append($Text[$i]); $i++
    }
    return $sb.ToString()
}

function Read-TsTable {
    param([string]$Path)
    [xml]$doc = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $root = $doc.DocumentElement
    if ($null -eq $root -or $root.Name -ne "TS") { throw "not a Qt TS document: $Path" }
    $table = [ordered]@{}
    foreach ($ctx in @($root.SelectNodes("context"))) {
        foreach ($m in @($ctx.SelectNodes("message"))) {
            $sourceNode = $m.SelectSingleNode("source")
            $translationNode = $m.SelectSingleNode("translation")
            if ($null -eq $sourceNode -or $null -eq $translationNode) {
                throw "message without <source>/<translation> in $Path"
            }
            $key = $sourceNode.InnerText
            $value = $translationNode.InnerText
            if (-not $key) { throw "empty <source> in $Path" }
            if ($table.Contains($key)) { throw "duplicate key in $Path (length $($key.Length))" }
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

function Test-CppCommentAt {
    # True when the offset is inside a // line comment or /* ... */ block comment.
    # Keeps ordinary code strings (e.g. URLs) from being mistaken for calls while
    # allowing comments such as "are I18n::t() values" to be ignored.
    param([string]$Text, [int]$Index)
    $lineStart = $Text.LastIndexOf("`n", [Math]::Max(0, $Index - 1))
    if ($lineStart -lt 0) { $lineStart = 0 } else { $lineStart++ }
    $prefix = $Text.Substring($lineStart, $Index - $lineStart)
    if ($prefix.Contains("//")) { return $true }
    $before = $Text.Substring(0, $Index)
    $open = $before.LastIndexOf("/*")
    $close = $before.LastIndexOf("*/")
    if ($open -gt $close) { return $true }
    return $false
}

# ---------------------------------------------------------------------------
# 1. Extract source strings from QML + C++ (same literal rules as the extractor).
# ---------------------------------------------------------------------------
$qmlDir = Join-Path $RepoRoot "src\ui\qml"
$uiDir = Join-Path $RepoRoot "src\ui"
$qmlPattern = 'qsTranslate\s*\(\s*["'']WitchFinder["'']\s*,\s*"((?:[^"\\]|\\.)*)"\s*\)'
$cppPattern = 'I18n::t\s*\(\s*"((?:[^"\\]|\\.)*)"\s*\)'
$regexOpts = [System.Text.RegularExpressions.RegexOptions]::Singleline

$sources = New-Object System.Collections.Generic.List[string]
$origin = @{}
$sourceIssues = New-Object System.Collections.Generic.List[string]
$qmlFiles = @(Get-ChildItem -LiteralPath $qmlDir -Recurse -Filter "*.qml" -File | Sort-Object FullName)
$qmlLiteralCount = 0
$qmlCalls = 0
foreach ($f in $qmlFiles) {
    $text = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8
    foreach ($call in [regex]::Matches($text, 'qsTranslate\s*\(')) {
        $qmlCalls++
        $sub = $text.Substring($call.Index)
        if (-not ([regex]::Match($sub, '^' + $qmlPattern, $regexOpts)).Success) {
            $sourceIssues.Add("non-literal qsTranslate in $($f.Name) near offset $($call.Index)")
        }
    }
    foreach ($m in [regex]::Matches($text, $qmlPattern, $regexOpts)) {
        $qmlLiteralCount++
        $src = ConvertFrom-CLiteral $m.Groups[1].Value
        if (-not $origin.ContainsKey($src)) {
            $origin[$src] = "qml"
            $sources.Add($src)
        }
    }
    if ([regex]::IsMatch($text, '\bqsTr\s*\(|\bqsTrId\s*\(')) {
        $sourceIssues.Add("qsTr()/qsTrId() used in $($f.Name); v0.2 requires qsTranslate(""WitchFinder"", ...)")
    }
}

$cppFiles = @()
$cppFiles += @(Get-ChildItem -LiteralPath $uiDir -Filter "*.cpp" -File | Where-Object { $_.Name -ne "i18n.cpp" })
$mainCpp = Join-Path $RepoRoot "src\main.cpp"
if (Test-Path -LiteralPath $mainCpp) { $cppFiles += (Get-Item -LiteralPath $mainCpp) }
$cppLiteralCount = 0
$cppCalls = 0
foreach ($f in $cppFiles) {
    $text = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8
    $calls = @([regex]::Matches($text, 'I18n::t\s*\(') | Where-Object { -not (Test-CppCommentAt $text $_.Index) }).Count
    $lits = @([regex]::Matches($text, $cppPattern, $regexOpts) | Where-Object { -not (Test-CppCommentAt $text $_.Index) })
    $cppCalls += $calls
    $cppLiteralCount += $lits.Count
    if ($calls -ne $lits.Count) {
        $sourceIssues.Add("non-literal I18n::t(...) in $($f.Name): calls=$calls literals=$($lits.Count)")
    }
    foreach ($m in $lits) {
        $src = ConvertFrom-CLiteral $m.Groups[1].Value
        if (-not $origin.ContainsKey($src)) {
            $origin[$src] = "cpp"
            $sources.Add($src)
        } elseif ($origin[$src] -ne "cpp") {
            $origin[$src] = "both"
        }
    }
}
Write-Host "[INFO] QML files=$($qmlFiles.Count), qsTranslate calls=$qmlCalls (literal=$qmlLiteralCount); C++ I18n::t calls=$cppCalls (literal=$cppLiteralCount); unique source strings=$($sources.Count)"
Check ($qmlLiteralCount -eq $qmlCalls) "all qsTranslate(...) calls use the literal qsTranslate(""WitchFinder"", ""..."") form ($qmlCalls calls)"
Check ($cppCalls -eq $cppLiteralCount) "all I18n::t(...) calls in C++ use a literal Chinese source string ($cppCalls calls)"
Check ($sourceIssues.Count -eq 0) ("no non-literal translation calls / qsTr bypass found" + $(if ($sourceIssues.Count -gt 0) { ": " + ($sourceIssues -join " | ") } else { "" }))

# ---------------------------------------------------------------------------
# 2. Parse .ts catalogs; detect the old v0.1 dotted-key catalogs.
# ---------------------------------------------------------------------------
$i18nDir = Join-Path $RepoRoot "i18n"
$tsFiles = @(Get-ChildItem -LiteralPath $i18nDir -Filter "*.ts" -File | Sort-Object Name)
Check ($tsFiles.Count -eq 3) "three .ts catalogs found (got $($tsFiles.Count): $($tsFiles.Name -join ', '))"
if ($tsFiles.Count -ne 3) { throw "expected exactly i18n/en.ts, zh_CN.ts, zh_TW.ts" }
$tables = [ordered]@{}
foreach ($f in $tsFiles) { $tables[$f.BaseName] = Read-TsTable -Path $f.FullName }
$tableNames = @($tables.Keys)
foreach ($wanted in @("en", "zh_CN", "zh_TW")) {
    Check ($tableNames -contains $wanted) "catalog $wanted.ts exists"
}
$allTsKeys = @($tableNames | ForEach-Object { @($tables[$_].Keys) } | Sort-Object -Unique)
$oldStyle = @($allTsKeys | Where-Object { $_ -match '^[a-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$' }).Count
if ($oldStyle -gt ($allTsKeys.Count / 2)) {
    Write-Host "[PENDING] i18n/*.ts still look like the v0.1 dotted-key catalogs ($($allTsKeys.Count) keys, $oldStyle dotted). Waiting for the v0.2 Chinese-source catalogs from Lead/i18n agents." -ForegroundColor Yellow
    exit 3
}

$ctxOk = $true
foreach ($f in $tsFiles) {
    $raw = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8
    $ctxNames = @([regex]::Matches($raw, '<name>([^<]*)</name>') | ForEach-Object { $_.Groups[1].Value })
    if ($ctxNames.Count -ne 1 -or $ctxNames[0] -ne "WitchFinder") {
        $ctxOk = $false
        Write-Host "[INFO] $($f.Name) contexts: $($ctxNames -join ', ')"
    }
}
Check $ctxOk "all .ts catalogs use the single translation context WitchFinder"

$srcSet = @($sources | Sort-Object -Unique)
$srcKeySet = @{}
foreach ($s in $srcSet) { $srcKeySet[$s] = $true }
$enKeys = @($tables["en"].Keys | Sort-Object)
$keySetsEqual = $true
foreach ($loc in $tableNames) {
    $diff = @(Compare-Object -ReferenceObject $enKeys -DifferenceObject @($tables[$loc].Keys | Sort-Object))
    if ($diff.Count -gt 0) {
        $keySetsEqual = $false
        Fail "key set of $loc.ts differs from en.ts (first differences): $($diff | ForEach-Object { $_.InputObject.Substring(0, [Math]::Min(50, $_.InputObject.Length)) } | Select-Object -First 5 | Out-String)"
    }
}
Check $keySetsEqual "three .ts files have identical key sets ($($enKeys.Count) keys each)"
$catalogCounts = ($tableNames | ForEach-Object { "$_=$($tables[$_].Count)" }) -join ", "
Write-Host "[INFO] keys per catalog: $catalogCounts; extracted source strings: $($srcSet.Count)"

$missingInTs = @($srcSet | Where-Object { -not $tables["en"].Contains($_) })
$extraInTs = @($enKeys | Where-Object { -not $srcKeySet.ContainsKey($_) })
Check ($missingInTs.Count -eq 0) ("every QML/C++ source string exists in the .ts catalogs (missing $($missingInTs.Count))" + $(if ($missingInTs.Count -gt 0) { ": " + (($missingInTs | Select-Object -First 8 | ForEach-Object { $_.Substring(0, [Math]::Min(60, $_.Length)) }) -join " | ") } else { "" }))
Check ($extraInTs.Count -eq 0) ("no unused keys in the .ts catalogs (extra $($extraInTs.Count))" + $(if ($extraInTs.Count -gt 0) { ": " + (($extraInTs | Select-Object -First 8 | ForEach-Object { $_.Substring(0, [Math]::Min(60, $_.Length)) }) -join " | ") } else { "" }))
Check ($enKeys.Count -eq $srcSet.Count) "catalog key count equals extracted unique source count ($($enKeys.Count) == $($srcSet.Count))"

# ---------------------------------------------------------------------------
# 3. Translation structure: non-empty, placeholders, zh_CN, en CJK, .arg().
# ---------------------------------------------------------------------------
$textIssues = New-Object System.Collections.Generic.List[string]
$identical = @{ zh_TW = [System.Collections.Generic.List[string]]::new(); en = [System.Collections.Generic.List[string]]::new() }
$cjkInEnglish = New-Object System.Collections.Generic.List[string]
$zhCnMismatch = New-Object System.Collections.Generic.List[string]

foreach ($key in $srcSet) {
    if (-not $tables["en"].Contains($key)) { continue }
    $sourceNums = @(Get-PlaceholderNumbers $key | Sort-Object)
    $sourceUnique = @($sourceNums | Sort-Object -Unique)
    if ($sourceUnique.Count -gt 0) {
        $expectedSeq = @(1..($sourceUnique[-1]))
        if (($sourceUnique -join ",") -ne ($expectedSeq -join ",")) {
            $textIssues.Add("non-contiguous placeholders in source (length $($key.Length)): [$($sourceNums -join ',')]")
        }
    }
    foreach ($loc in $tableNames) {
        $value = [string]$tables[$loc][$key]
        if ([string]::IsNullOrWhiteSpace($value)) {
            $textIssues.Add("empty translation: $loc (source length $($key.Length))")
            continue
        }
        $nums = @(Get-PlaceholderNumbers $value | Sort-Object)
        if (($nums -join ",") -ne ($sourceNums -join ",")) {
            $textIssues.Add("placeholder mismatch: $loc (source length $($key.Length)) source=[$($sourceNums -join ',')] $loc=[$($nums -join ',')]")
        }
        $unique = @($nums | Sort-Object -Unique)
        if ($unique.Count -gt 0) {
            $expectedSeq = @(1..($unique[-1]))
            if (($unique -join ",") -ne ($expectedSeq -join ",")) {
                $textIssues.Add("non-contiguous placeholders: $loc (length $($key.Length)) [$($nums -join ',')]")
            }
        }
    }
    if ([string]$tables["zh_CN"][$key] -ne $key) { $zhCnMismatch.Add("length $($key.Length)") }
    if ([string]$tables["zh_TW"][$key] -eq $key) { $identical["zh_TW"].Add($key) }
    if ([string]$tables["en"][$key] -eq $key) { $identical["en"].Add($key) }
    if ([regex]::IsMatch([string]$tables["en"][$key], '[\u3400-\u4DBF\u4E00-\u9FFF\uF900-\uFAFF]')) {
        $cjkInEnglish.Add("length $($key.Length) -> " + [string]$tables["en"][$key])
    }
}
Check ($zhCnMismatch.Count -eq 0) ("zh_CN translations equal the Chinese source text (mismatches: $($zhCnMismatch.Count))")
Check ($textIssues.Count -eq 0) ("translations non-empty and placeholder sets consistent with source" + $(if ($textIssues.Count -gt 0) { ": " + (($textIssues | Select-Object -First 8) -join " | ") } else { "" }))
Check ($cjkInEnglish.Count -eq 0) ("en translations contain no CJK characters (remaining: $($cjkInEnglish.Count))" + $(if ($cjkInEnglish.Count -gt 0) { ": " + (($cjkInEnglish | Select-Object -First 8) -join " | ") } else { "" }))
Write-Host "[INFO] identical to Chinese source: zh_TW=$($identical['zh_TW'].Count), en=$($identical['en'].Count) (expected: brand/technical terms, symbols, some shared CJK words)"
if ($identical["en"].Count -gt 0) {
    $samples = @($identical["en"] | Select-Object -First 10 | ForEach-Object { if ($_.Length -gt 36) { $_.Substring(0, 36) + "..." } else { $_ } })
    Write-Host "[INFO] en entries identical to source (first 10): $($samples -join ' | ')"
}

# C++ .arg() counts for literal I18n::t("...") calls that carry placeholders.
$argIssues = New-Object System.Collections.Generic.List[string]
$argChecked = 0
foreach ($f in $cppFiles) {
    $text = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8
    foreach ($m in [regex]::Matches($text, $cppPattern, $regexOpts)) {
        $src = ConvertFrom-CLiteral $m.Groups[1].Value
        $tail = $text.Substring($m.Index + $m.Length)
        $semi = $tail.IndexOf(';')
        $chunk = if ($semi -ge 0) { $tail.Substring(0, $semi) } else { $tail.Substring(0, [Math]::Min(300, $tail.Length)) }
        $argCount = ([regex]::Matches($chunk, '\.arg\(')).Count
        $nums = @(Get-PlaceholderNumbers $src)
        $maxPh = 0
        if ($nums.Count -gt 0) { $maxPh = [int](($nums | Measure-Object -Maximum).Maximum) }
        if ($argCount -ne $maxPh) {
            $argIssues.Add("$($f.Name): .arg() count=$argCount, max placeholder=$maxPh (source length $($src.Length))")
        }
        if ($maxPh -gt 0) { $argChecked++ }
    }
}
Check ($argIssues.Count -eq 0) "C++ I18n::t() placeholder messages have matching .arg() calls ($argChecked placeholder messages checked)"
if ($argIssues.Count -gt 0) { Write-Host "[INFO] $($argIssues -join ' | ')" }

# QML .arg() chains for qsTranslate() sources with %N placeholders.
$qmlArgIssues = New-Object System.Collections.Generic.List[string]
$qmlArgChecked = 0
foreach ($f in $qmlFiles) {
    $text = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8
    foreach ($m in [regex]::Matches($text, $qmlPattern, $regexOpts)) {
        $src = ConvertFrom-CLiteral $m.Groups[1].Value
        $nums = @(Get-PlaceholderNumbers $src)
        $maxPh = 0
        if ($nums.Count -gt 0) { $maxPh = [int](($nums | Measure-Object -Maximum).Maximum) }
        $tail = $text.Substring($m.Index + $m.Length)
        $argCount = 0
        $pos = 0
        while ($true) {
            # Allow closing grouping parens before a shared .arg() chain
            # (ternary branches such as `(cond ? qsTranslate(...) : qsTranslate(...)).arg(x)`).
            while ($pos -lt $tail.Length -and ([char]::IsWhiteSpace($tail[$pos]) -or $tail[$pos] -eq ')')) { $pos++ }
            if ($pos + 4 -gt $tail.Length -or $tail.Substring($pos, 4) -ne ".arg") { break }
            $j = $pos + 4
            while ($j -lt $tail.Length -and [char]::IsWhiteSpace($tail[$j])) { $j++ }
            if ($j -ge $tail.Length -or $tail[$j] -ne '(') { break }
            $depth = 0
            $inStr = $false
            $quote = [char]0
            $escaped = $false
            $k = $j
            while ($k -lt $tail.Length) {
                $ch = $tail[$k]
                if ($inStr) {
                    if ($escaped) { $escaped = $false }
                    elseif ($ch -eq '\') { $escaped = $true }
                    elseif ($ch -eq $quote) { $inStr = $false }
                } else {
                    if ($ch -eq '"' -or $ch -eq "'") { $inStr = $true; $quote = $ch }
                    elseif ($ch -eq '(') { $depth++ }
                    elseif ($ch -eq ')') {
                        $depth--
                        if ($depth -eq 0) { break }
                    }
                }
                $k++
            }
            if ($k -ge $tail.Length -or $depth -ne 0) { break }
            $argCount++
            $pos = $k + 1
        }
        if ($maxPh -gt 0) { $qmlArgChecked++ }
        # Some v0.3.1 QML strings are ternary branches with a shared `.arg(...)`
        # chain after the closing ")" of the ternary (e.g. "exact Y" vs
        # "approx Y" empty-state messages). If there is no immediate chain,
        # allow the `.arg()` calls in the rest of the statement when their
        # count exactly matches the source placeholder count.
        if ($argCount -ne $maxPh -and $maxPh -gt 0) {
            # First branch of a ternary: the shared .arg() chain follows the
            # whole parenthesised ternary; find the next .arg() and count the
            # chain on that same line.
            $apos = $tail.IndexOf('.arg(')
            if ($apos -ge 0) {
                $lineEnd = $tail.IndexOf("`n", $apos)
                if ($lineEnd -lt 0) { $lineEnd = $tail.Length }
                $sameLine = $tail.Substring($apos, $lineEnd - $apos)
                $fallback = ([regex]::Matches($sameLine, '\.arg\(')).Count
                if ($fallback -eq $maxPh) { $argCount = $fallback }
            }
        }
        if ($argCount -ne $maxPh) {
            $qmlArgIssues.Add("$($f.Name): .arg() count=$argCount, max placeholder=$maxPh (source length $($src.Length))")
        }
    }
}
Check ($qmlArgIssues.Count -eq 0) ("QML qsTranslate() placeholder messages have matching .arg() chains ($qmlArgChecked placeholder messages checked)" + $(if ($qmlArgIssues.Count -gt 0) { ": " + (($qmlArgIssues | Select-Object -First 8) -join " | ") } else { "" }))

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
    else { $warnLines = @($release.Output | Where-Object { $_ -match 'Warning|Error' }); if ($warnLines.Count -gt 0) { Write-Host "[INFO] lrelease $loc output: $($warnLines -join ' | ')" } }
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
    $found = @(Get-ChildItem -LiteralPath $probeBuild -Recurse -Filter "i18n_probe.exe" -File | Select-Object -First 1)
    if ($found.Count -gt 0) { $probeExe = $found[0].FullName }
}
Check (Test-Path -LiteralPath $probeExe) "standalone i18n probe built"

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
# 6. Compare with build/dist .qm and verify translations are external.
# ---------------------------------------------------------------------------
$qmHashes = @{}
foreach ($loc in $tableNames) {
    $fresh = Join-Path $qmDir "$loc.qm"
    $qmHashes[$loc] = (Get-FileHash -Algorithm SHA256 -LiteralPath $fresh).Hash
}

$builtQmDir = Join-Path $RepoRoot "build\bin\Release\i18n"
if (Test-Path -LiteralPath $builtQmDir) {
    $builtAllSame = $true
    $builtFound = 0
    foreach ($loc in $tableNames) {
        $built = Join-Path $builtQmDir "$loc.qm"
        if (Test-Path -LiteralPath $built) {
            $builtFound++
            $same = (Get-FileHash -Algorithm SHA256 -LiteralPath $built).Hash -eq $qmHashes[$loc]
            if (-not $same) { $builtAllSame = $false; Write-Host "[INFO] build\bin\Release\i18n\$loc.qm differs from fresh lrelease output (stale build?)" }
        } else { $builtAllSame = $false }
    }
    if ($builtFound -eq $tableNames.Count) {
        Check $builtAllSame "build\bin\Release\i18n\*.qm are byte-identical to fresh lrelease output"
    } else {
        Write-Host "[INFO] build\bin\Release\i18n has only $builtFound/$($tableNames.Count) .qm files; skipped byte comparison"
    }
} else {
    Write-Host "[INFO] build\bin\Release\i18n not present; skipped built-artifact comparison"
}

if (Test-Path -LiteralPath (Join-Path $DistDir "i18n")) {
    $distAllSame = $true
    $distFound = 0
    foreach ($loc in $tableNames) {
        $dist = Join-Path $DistDir "i18n\$loc.qm"
        $same = $false
        if (Test-Path -LiteralPath $dist) {
            $distFound++
            $same = (Get-FileHash -Algorithm SHA256 -LiteralPath $dist).Hash -eq $qmHashes[$loc]
            if (-not $same) { $distAllSame = $false }
        } else { $distAllSame = $false }
        Write-Host "[INFO] dist i18n/$loc.qm = fresh: $same"
    }
    if ($distFound -eq $tableNames.Count) {
        Check $distAllSame "dist i18n/*.qm are byte-identical to fresh lrelease output"
    } else {
        Fail "dist i18n is missing .qm files ($distFound/$($tableNames.Count))"
    }
    # Dist exe should also not embed translation values.
    $distExe = Join-Path $DistDir "WitchFinder.exe"
    if (Test-Path -LiteralPath $distExe) { $GuiExe = $distExe }
} else {
    Write-Host "[INFO] $DistDir not present; skipped dist i18n comparison"
}

if (Test-Path -LiteralPath $GuiExe) {
    try {
        $bytes = [System.IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $GuiExe).Path)
        $utf8Text = [System.Text.Encoding]::UTF8.GetString($bytes)
        $utf16Text = [System.Text.Encoding]::Unicode.GetString($bytes)

        # Pick long translations that differ from the Chinese source. QML source
        # strings may legitimately be embedded (they are the keys), but actual
        # English / Traditional translations must not be baked into the exe.
        $needles = @()
        foreach ($loc in @("en", "zh_TW")) {
            $candidates = @()
            foreach ($key in $enKeys) {
                $value = [string]$tables[$loc][$key]
                if ($value.Length -ge 30 -and $value -ne $key) { $candidates += $value }
            }
            $candidates = @($candidates | Sort-Object Length -Descending)
            if ($candidates.Count -gt 0) { $needles += $candidates[0] }
        }
        $embedded = @()
        foreach ($n in $needles) {
            if ($utf8Text.Contains($n) -or $utf16Text.Contains($n)) { $embedded += $n }
        }
        Check ($embedded.Count -eq 0) "GUI exe ($(Split-Path -Leaf $GuiExe)) does not embed long English/zh_TW translation values (external .qm only; $($needles.Count) needles, lengths $((@($needles | ForEach-Object { $_.Length })) -join ','))"
        if ($embedded.Count -gt 0) {
            foreach ($n in $embedded) { Write-Host "[INFO] embedded needle: $($n.Substring(0, [Math]::Min(80, $n.Length)))" }
        }
    } catch {
        Write-Host "[INFO] could not scan GUI exe for embedded translations (skipped): $($_.Exception.Message)"
    }
} else {
    Write-Host "[INFO] GUI exe not present at $GuiExe; skipped embedded-translation scan"
}

if ($script:failures -eq 0) {
    Write-Host "I18N TESTS PASSED ($($script:checks) checks)" -ForegroundColor Green
    exit 0
}
Write-Host "$($script:failures) i18n check(s) FAILED ($($script:checks) checks)" -ForegroundColor Red
exit 1
