#requires -Version 5.1
<#
.SYNOPSIS
    Static review checks for the WitchFinder v0.3 QML UI <-> QmlBridge boundary.

.DESCRIPTION
    Complements tests/test_ui_smoke.ps1 (runtime screenshots) with cheap,
    deterministic static checks:
      * every `backend.<name>` reference in QML is a Q_PROPERTY / Q_INVOKABLE /
        signal declared on QmlBridge in src/ui/qml_bridge.h;
      * every `function onXxx(...)` inside a `Connections { target: backend }`
        block maps to a declared QmlBridge signal;
      * network is limited to the two fixed GitHub URLs (releases/latest API and
        releases page); QML has no XMLHttpRequest/fetch/WebSocket; the only QML
        update trigger is an explicit button click (plus the main.cpp QA env
        hook), so startup is offline;
      * placeholder features are visibly marked (preview / planned / not wired)
        and the batch SeedsPage neither reads backend.hits nor calls start();
      * Java results are populated only from SearchJob's SearchOutcome.hits;
        Bedrock rows come from SearchOutcome.coverage.huts (page.covHuts);
        version options come from the registry; the biome map uses biomeGrid();
      * copy /tp logic: tpOfRow() uses the bridge-provided hit.tp (built from
        tpCommand()) or the Bedrock /tp x ~ z form; copyRow()/copyAfkCenter()
        call backend.copyText(); row clicks and copy chips call copyRow();
      * the command terminal implements all nine documented commands;
      * all documented WITCHFINDER_* env hooks exist in src/main.cpp;
      * version is 0.3.0 in types.h / CMakeLists / CMake project.
#>
[CmdletBinding()]
param([string]$RepoRoot = "")

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest
if (-not $RepoRoot) { $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path }

$script:failures = 0
$script:checks = 0
function Pass([string]$message) { Write-Host "[PASS] $message" -ForegroundColor Green }
function Fail([string]$message) { Write-Host "[FAIL] $message" -ForegroundColor Red; $script:failures++ }
function Check([bool]$condition, [string]$message) {
    $script:checks++
    if ($condition) { Pass $message } else { Fail $message }
}

function Read-Text([string]$Path) { return Get-Content -LiteralPath $Path -Raw -Encoding UTF8 }

function Get-BalancedBlocks {
    param([string]$Text, [string]$Pattern)
    $result = New-Object System.Collections.Generic.List[string]
    foreach ($m in [regex]::Matches($Text, $Pattern)) {
        $i = $Text.IndexOf('{', $m.Index)
        if ($i -lt 0) { continue }
        $depth = 0
        $inString = $false
        $escaped = $false
        $end = -1
        for ($j = $i; $j -lt $Text.Length; $j++) {
            $ch = $Text[$j]
            if ($inString) {
                if ($escaped) { $escaped = $false }
                elseif ($ch -eq '\') { $escaped = $true }
                elseif ($ch -eq '"') { $inString = $false }
                continue
            }
            if ($ch -eq '"') { $inString = $true; continue }
            if ($ch -eq '{') { $depth++ }
            elseif ($ch -eq '}') {
                $depth--
                if ($depth -eq 0) { $end = $j; break }
            }
        }
        if ($end -gt $i) { $result.Add($Text.Substring($i, $end - $i + 1)) }
    }
    return $result
}

$qmlDir = Join-Path $RepoRoot "src\ui\qml"
$qmlFiles = @(Get-ChildItem -LiteralPath $qmlDir -Recurse -Filter "*.qml" -File | Sort-Object FullName)
$qmlText = (@($qmlFiles | ForEach-Object { Read-Text $_.FullName }) -join "`n")
$bridgePath = Join-Path $RepoRoot "src\ui\qml_bridge.cpp"
$headerPath = Join-Path $RepoRoot "src\ui\qml_bridge.h"
$mainPath = Join-Path $RepoRoot "src\main.cpp"
$bridgeText = Read-Text $bridgePath
$headerText = Read-Text $headerPath
$mainText = Read-Text $mainPath

Write-Host "== WitchFinder v0.3 UI static checks =="
Write-Host "[INFO] QML files=$($qmlFiles.Count)"

# 1. backend.* references vs QmlBridge declarations -------------------------
$backendRefs = @([regex]::Matches($qmlText, 'backend\.([A-Za-z_][A-Za-z0-9_]*)') |
        ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$propNames = @([regex]::Matches($headerText, 'Q_PROPERTY\(\s*[A-Za-z0-9_:<>]+\s+(\w+)\s+READ') |
        ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$invokableNames = @([regex]::Matches($headerText, 'Q_INVOKABLE\s+[A-Za-z0-9_:<>]+\s+(\w+)\s*\(') |
        ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$signalsBlock = [regex]::Match($headerText, '(?s)signals:\s*(.*?)\bprivate:').Groups[1].Value
$signalNames = @([regex]::Matches($signalsBlock, 'void\s+(\w+)\s*\(') |
        ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$declared = @($propNames + $invokableNames + $signalNames | Sort-Object -Unique)
$unknownRefs = @($backendRefs | Where-Object { $_ -notin $declared })
Check ($backendRefs.Count -ge 40) "QML references $($backendRefs.Count) distinct backend.* members"
Check ($unknownRefs.Count -eq 0) ("all backend.<name> references exist on QmlBridge (properties=$($propNames.Count), invokables=$($invokableNames.Count), signals=$($signalNames.Count))" + $(if ($unknownRefs.Count -gt 0) { "; unknown: " + ($unknownRefs -join ", ") } else { "" }))

# 2. Connections { target: backend } signal handlers ------------------------
$connBlocks = @(Get-BalancedBlocks -Text $qmlText -Pattern 'Connections\s*\{' | Where-Object { $_ -match 'target:\s*backend' })
$handlers = New-Object System.Collections.Generic.List[string]
foreach ($b in $connBlocks) {
    foreach ($hm in [regex]::Matches($b, 'function\s+on([A-Z][A-Za-z0-9_]*)\s*\(')) {
        $h = $hm.Groups[1].Value
        $handlers.Add($h.Substring(0, 1).ToLower() + $h.Substring(1))
    }
}
$unknownHandlers = @($handlers | Sort-Object -Unique | Where-Object { $_ -notin $signalNames })
Check ($connBlocks.Count -ge 2) "$($connBlocks.Count) QML Connections blocks target backend"
Check ($handlers.Count -ge 4) "$($handlers.Count) backend signal handlers found in Connections blocks"
Check ($unknownHandlers.Count -eq 0) ("all backend Connections handlers map to declared signals" + $(if ($unknownHandlers.Count -gt 0) { "; unknown: " + ($unknownHandlers -join ", ") } else { "" }))

# 3. Network is GitHub-only and only triggered by an explicit action ---------
$urls = @([regex]::Matches($bridgeText, 'https?://[^"\s]+') | ForEach-Object { $_.Value } | Sort-Object -Unique)
$expectedUrls = @(
    "https://api.github.com/repos/PillerBean/WitchFinder/releases/latest",
    "https://github.com/PillerBean/WitchFinder/releases"
)
$urlsOk = ($urls.Count -eq 2) -and (@($urls | Where-Object { $_ -notin $expectedUrls }).Count -eq 0)
Check $urlsOk "QmlBridge contains exactly the two fixed GitHub URLs: api releases/latest + releases page"
$qmlNet = @([regex]::Matches($qmlText, 'XMLHttpRequest|WebSocket|fetch\s*\('))
Check ($qmlNet.Count -eq 0) "QML has no XMLHttpRequest / fetch / WebSocket network calls"
$updateCalls = @(Get-ChildItem -LiteralPath $qmlDir -Recurse -Filter "*.qml" -File | ForEach-Object {
        $file = $_
        Select-String -LiteralPath $file.FullName -Pattern 'checkForUpdates' -Encoding UTF8 | ForEach-Object {
            [pscustomobject]@{ File = $file.Name; Line = $_.Line.Trim(); LineNo = $_.LineNumber }
        }
    })
$badUpdateCalls = @($updateCalls | Where-Object { $_.Line -notmatch 'onPrimaryClicked|onClicked' })
Check ($updateCalls.Count -ge 1 -and $badUpdateCalls.Count -eq 0) "update check is triggered only from an explicit update button click in QML ($($updateCalls.Count) call site(s))"
if ($badUpdateCalls.Count -gt 0) { Write-Host "[INFO] non-click update trigger: $($badUpdateCalls | ForEach-Object { $_.File + ':' + $_.LineNo + ' ' + $_.Line } | Out-String)" }
Check ($bridgeText -match 'scheme\(\)\s*==\s*QStringLiteral\("https"\)\s*\|\|\s*u\.scheme\(\)\s*==\s*QStringLiteral\("http"\)') "openUrl() restricts links to http/https URLs"
Check ($bridgeText -match 'status\s*==\s*404[\s\S]{0,120}noRelease') "HTTP 404 (no GitHub Release) maps to updateState = noRelease"
Check ($bridgeText -match 'api\.github\.com/repos/PillerBean/WitchFinder/releases/latest') "update check uses the GitHub Releases latest API"

# 4. Placeholder features are explicitly marked and do not fake data --------
$kwPlanned = '\u89c4\u5212\u4e2d'      # planned
$kwPreview = '\u9884\u89c8'             # preview
$kwNotWired = '\u5c1a\u672a\u63a5\u5165' # not wired yet
$kwNotConnected = '\u672a\u63a5\u5165'   # not connected
$markerCount = 0
foreach ($kw in @($kwPlanned, $kwPreview, $kwNotWired, $kwNotConnected)) {
    $markerCount += ([regex]::Matches($qmlText, $kw)).Count
}
Check ($markerCount -ge 40) "placeholder/preview markers appear $markerCount times across QML (preview / planned / not wired)"
$seedsText = Read-Text (Join-Path $qmlDir "pages\SeedsPage.qml")
$searchText = Read-Text (Join-Path $qmlDir "pages\SearchPage.qml")
$settingsText = Read-Text (Join-Path $qmlDir "pages\SettingsPage.qml")
$moreText = Read-Text (Join-Path $qmlDir "components\MoreOptionsOverlay.qml")
$validateText = Read-Text (Join-Path $qmlDir "components\ValidateCandidateOverlay.qml")
$aboutText = Read-Text (Join-Path $qmlDir "components\AboutOverlay.qml")
$fieldText = Read-Text (Join-Path $qmlDir "components\Field.qml")
Check (([regex]::IsMatch($seedsText, $kwPreview)) -and ([regex]::IsMatch($seedsText, $kwNotWired))) "SeedsPage marks batch filtering as preview / not wired"
Check (([regex]::IsMatch($searchText, $kwPlanned)) -and ([regex]::IsMatch($searchText, $kwNotConnected))) "SearchPage marks unimplemented gates/options as planned / not connected"
Check (([regex]::IsMatch($moreText, $kwPlanned)) -or ([regex]::IsMatch($moreText, $kwPreview))) "MoreOptionsOverlay marks all options as planned/preview"
Check (([regex]::IsMatch($validateText, $kwPlanned)) -or ([regex]::IsMatch($validateText, $kwNotWired))) "ValidateCandidateOverlay marks verification as planned/not wired"
Check (([regex]::IsMatch($settingsText, $kwPlanned)) -or ([regex]::IsMatch($settingsText, $kwPreview))) "SettingsPage marks planned settings"
Check ([regex]::IsMatch($aboutText, $kwPreview)) "AboutOverlay states v0.2 is a preview"
Check ($seedsText -notmatch 'backend\.hits') "SeedsPage does not read backend.hits (no fake batch results)"
Check ($seedsText -notmatch 'backend\.start\s*\(') "SeedsPage does not call backend.start() (batch search is preview only)"

# 5. Real results only come from SearchOutcome.hits --------------------------
$appendCount = ([regex]::Matches($bridgeText, 'hits_\.append\(')).Count
$clearCount = ([regex]::Matches($bridgeText, 'hits_\.clear\(')).Count
Check ($appendCount -eq 1) "QmlBridge appends to hits_ in exactly one place (pollJob); count=$appendCount"
Check ($clearCount -ge 3) "QmlBridge clears hits_ on reset/start/finish (count=$clearCount)"
Check ($bridgeText -match 'for \(const SearchHit& h : outcome\.hits\)') "QmlBridge converts only outcome.hits from SearchJob into QML rows"
Check ($bridgeText -match 'item\.insert\(QStringLiteral\("approxY"\), h\.approxY\)') "QML row approxY comes from the SearchHit field"
Check ($bridgeText -notmatch '15008') "QmlBridge contains no hard-coded example hit (15008)"
Check (($searchText -match 'return \(!page\.isBedrock && backend\.mode === 0\) \? backend\.hits : \[\]') -and ($searchText -match 'model:\s*page\.activeHits')) "SearchPage Java result list is bound to backend.hits (gated to Java + low-Y/coverage mode)"
Check (($searchText -match 'readonly property var covHuts: \(page\.isBedrock && page\.coverage && page\.coverage\.huts\) \? page\.coverage\.huts : \[\]') -and ($searchText -match 'model:\s*page\.covHuts')) "SearchPage Bedrock rows derive from backend.coverage.huts (model: page.covHuts)"
Check ($bridgeText -match 'coverageToVariant\(outcome\.coverage\)') "QmlBridge converts only SearchOutcome.coverage into the Bedrock coverage map"
Check ($bridgeText -match 'versionsForPlatform\(' -and $bridgeText -match 'versionOptions') "QmlBridge derives versionOptions from the version registry for the current platform"
Check ($bridgeText -match 'sampleBiomeGrid\(' -and $qmlText -match 'backend\.biomeGrid\(') "biome map only calls QmlBridge::biomeGrid -> sampleBiomeGrid (no hard-coded map data)"
Check ($qmlText -notmatch 'ListElement\s*\{\s*[^}]*approxY') "no hard-coded ListElement result rows in QML"

# 6. COPY /tp logic ----------------------------------------------------------
Check ($searchText -match 'function tpOfRow\(row\)' -and $searchText -match 'if \(row\.tp && row\.tp\.length > 0\) return row\.tp') "SearchPage tpOfRow() prefers the bridge-provided hit.tp (with /tp x y z fallback)"
Check ($searchText -match 'function copyRow\(row\)[\s\S]{0,220}backend\.copyText\(tp\)' -and $searchText -match 'function copyAfkCenter\(\)[\s\S]{0,220}backend\.copyText\(tp\)') "copyRow()/copyAfkCenter() write the /tp command through backend.copyText()"
Check ($searchText -match 'function tpAfk\(\)[\s\S]{0,200}"/tp " \+ c\.centerX \+ " ~ " \+ c\.centerZ') "Bedrock AFK copy uses the coverage center (/tp x ~ z)"
Check ($bridgeText -match 'item\.insert\(QStringLiteral\("tp"\), QString::fromStdString\(tpCommand\(h\)\)\)') "QmlBridge builds hit.tp with tpCommand(h)"
Check (([regex]::Matches($searchText, 'page\.selectedIndex = index\s*page\.copyRow\(modelData\)')).Count -ge 2) "both Java and Bedrock row copy chips call copyRow(modelData)"
Check ($searchText -match 'onClicked: page\.activateRow\(index\)' -and $searchText -match 'function activateRow\(index\)[\s\S]{0,220}page\.copyRow\(page\.rowForIndex\(index\)\)') "clicking a result row selects it and copies /tp (Java + Bedrock rowForIndex)"
Check ($bridgeText -match 'clipboard\(\)\)\s*clipboard->setText\(text\)') "QmlBridge::copyText writes to QGuiApplication::clipboard()"
Check ($searchText -notmatch 'copyText\("') "QML never calls copyText with a hard-coded command"

# 6b. Seed input: Enter/Return only (Lead fix after QA found focus-loss auto-start) ----
Check ($fieldText -match 'onAccepted:\s*root\.editingFinished\(\)') "Field.qml emits its editingFinished signal from TextInput.onAccepted (Enter/Return only)"
Check ($fieldText -notmatch 'onEditingFinished\s*:') "Field.qml no longer uses TextInput.onEditingFinished (focus loss must not start a search)"
Check ($searchText -match 'onEditingFinished:\s*if \(backend\.canStart\) backend\.start\(\)') "SearchPage seed field starts the search from the Field Enter signal"

# 7. Command terminal commands ----------------------------------------------
$terminalCommands = @("help", "status", "version", "seed", "start", "cancel", "clear", "theme", "language")
$missingCmds = @($terminalCommands | Where-Object { $bridgeText -notmatch ('cmd == QStringLiteral\("' + [regex]::Escape($_) + '"\)') })
Check ($missingCmds.Count -eq 0) ("runCommand() implements all 9 documented commands (missing: " + ($missingCmds -join ", ") + ")")
Check ($bridgeText -match 'QStringLiteral\("__CLEAR__"\)' -and $bridgeText -match 'terminalBuffer_\.clear\(\)') "runCommand(clear) clears results + terminal buffer"

# 8. Env hooks documented for QA must exist in main.cpp ---------------------
$hooks = @("WITCHFINDER_SEED", "WITCHFINDER_AUTOSTART", "WITCHFINDER_SHOT", "WITCHFINDER_SHOT_DELAY",
    "WITCHFINDER_PAGE", "WITCHFINDER_OVERLAY", "WITCHFINDER_DARK", "WITCHFINDER_LOCALE",
    "WITCHFINDER_MODE", "WITCHFINDER_PLATFORM", "WITCHFINDER_ACTIVITY", "WITCHFINDER_ACTIVITY_TAB",
    "WITCHFINDER_CHECK_UPDATES", "WITCHFINDER_WIDTH", "WITCHFINDER_HEIGHT",
    "WITCHFINDER_LOCALE_AFTER", "WITCHFINDER_LOCALE_AFTER_MS",
    "WITCHFINDER_VERSION", "WITCHFINDER_CENTER_X", "WITCHFINDER_CENTER_Z",
    "WITCHFINDER_RADIUS", "WITCHFINDER_SIM_DISTANCE", "WITCHFINDER_RESET_SETTINGS")
$missingHooks = @($hooks | Where-Object { $mainText -notmatch [regex]::Escape($_) })
Check ($missingHooks.Count -eq 0) ("main.cpp implements all $($hooks.Count) WITCHFINDER_* QA env hooks (missing: " + ($missingHooks -join ", ") + ")")
Check ($mainText -match 'WITCHFINDER_RESET_SETTINGS[\s\S]{0,300}settings\.clear\(\)') "WITCHFINDER_RESET_SETTINGS clears QSettings before the bridge is constructed"
Check ([regex]::IsMatch($mainText, 'connect\(\s*&bridge,\s*&(?:witchfinder::)?QmlBridge::localeChanged,\s*&engine,\s*&QQmlEngine::retranslate\s*\)', [System.Text.RegularExpressions.RegexOptions]::Singleline)) "main.cpp retranslates QML on runtime locale change (QQmlEngine::retranslate)"
Check ($mainText -match 'engine\.loadFromModule\(QStringLiteral\("WitchFinder"\),\s*QStringLiteral\("Main"\)\)') "main.cpp loads the compiled WitchFinder/Main QML module"

# 9. Version / branding ------------------------------------------------------
$typesText = Read-Text (Join-Path $RepoRoot "src\core\model\types.h")
$cmakeText = Read-Text (Join-Path $RepoRoot "CMakeLists.txt")
Check ($typesText -match 'kAppVersion\s*=\s*"0\.3\.0"') "kAppVersion is 0.3.0"
Check ($cmakeText -match 'project\(WitchFinder VERSION 0\.3\.0') "CMake project is WitchFinder 0.3.0"
Check ($cmakeText -match 'WITCHFINDER_BUILD_GUI' -and $cmakeText -match 'WITCHFINDER_BUILD_TESTS') "CMake uses WITCHFINDER_BUILD_GUI / WITCHFINDER_BUILD_TESTS options"

if ($script:failures -eq 0) {
    Write-Host "`nUI STATIC CHECKS PASSED ($($script:checks) checks)" -ForegroundColor Green
    exit 0
}
Write-Host "`n$($script:failures) UI static check(s) FAILED ($($script:checks) checks)" -ForegroundColor Red
exit 1
