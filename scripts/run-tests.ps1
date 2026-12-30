param(
    [string[]]$Preset = @(),
    [string[]]$Repo = @()
)

# Run the win-debug CMake configure, build and test presets across the sibling
# XMPP repositories on Windows in dependency order.
$ErrorActionPreference = 'Stop'

function Show-Usage {
    $lines = @(
        'Usage: run-tests.ps1 [-Preset NAME[,NAME...]] [-Repo NAME[,NAME...]]',
        '',
        'Runs cmake --preset / cmake --build --preset / ctest --preset for the chosen',
        '(labels, presets) in dependency order. Without -Preset or -Repo, every',
        'supported preset of every item runs. -Preset and -Repo accept comma-separated',
        'values; -Repo keeps only items with a matching label and -Preset intersects the',
        "requested presets with each item's supported presets (items with an empty",
        'intersection are skipped). The Windows MSVC ARM64 dependency prefix is',
        'provisioned first if missing.',
        '',
        'Items, in dependency order:',
        '  regionq, xmpp-platform, op_hashtable, xmpp-i18n, xmpp-sqlite, xmpp-crypto,',
        '  xmpp-persistence, xmpp-auth, StanzaParser, StanzaGenerator,',
        '  XmppConnection, consumers, madrigal',
        '',
        'Presets:',
        '  win-debug'
    )
    foreach ($line in $lines) {
        [Console]::Error.WriteLine($line)
    }
}

if ($args.Count -gt 0) {
    [Console]::Error.WriteLine(("error: unexpected arguments: {0}" -f ($args -join ' ')))
    Show-Usage
    exit 2
}

# Accept comma-separated values both as in-session arrays (-Repo a,b) and as
# literal strings passed through powershell -File ("a,b").
function ConvertTo-List {
    param(
        [string[]]$Values
    )

    $result = @()
    foreach ($value in $Values) {
        foreach ($part in ($value -split ',')) {
            $trimmed = $part.Trim()
            if ($trimmed -ne '') {
                $result += $trimmed
            }
        }
    }
    return $result
}

$Preset = @(ConvertTo-List -Values $Preset)
$Repo = @(ConvertTo-List -Values $Repo)

$root = Split-Path -Parent $PSScriptRoot
$workspace = Split-Path -Parent $root
$prefix = Join-Path $workspace 'deps\msvc-arm64'

$items = @(
    [pscustomobject]@{ Label = 'regionq';         Dir = 'regionq';                   Presets = @('win-debug') },
    [pscustomobject]@{ Label = 'xmpp-platform';   Dir = 'xmpp-platform';              Presets = @('win-debug') },
    [pscustomobject]@{ Label = 'op_hashtable';   Dir = 'op_hashtable';               Presets = @('win-debug') },
    [pscustomobject]@{ Label = 'xmpp-i18n';       Dir = 'xmpp-i18n';                  Presets = @('win-debug') },
    [pscustomobject]@{ Label = 'xmpp-sqlite';     Dir = 'xmpp-sqlite';                Presets = @('win-debug') },
    [pscustomobject]@{ Label = 'xmpp-crypto';     Dir = 'xmpp-crypto';                Presets = @('win-debug') },
    [pscustomobject]@{ Label = 'xmpp-persistence'; Dir = 'xmpp-persistence';          Presets = @('win-debug') },
    [pscustomobject]@{ Label = 'xmpp-auth';       Dir = 'xmpp-auth';                  Presets = @('win-debug') },
    [pscustomobject]@{ Label = 'StanzaParser';    Dir = 'StanzaParser';               Presets = @('win-debug') },
    [pscustomobject]@{ Label = 'StanzaGenerator'; Dir = 'StanzaGenerator';            Presets = @('win-debug') },
    [pscustomobject]@{ Label = 'XmppConnection';  Dir = 'XmppConnection';             Presets = @('win-debug') },
    [pscustomobject]@{ Label = 'consumers';       Dir = 'xmpp-sqlite\tests\consumers'; Presets = @('win-debug') },
    [pscustomobject]@{ Label = 'madrigal';        Dir = 'madrigal';                   Presets = @('win-debug') }
)

$knownPresets = @('win-debug')
$knownLabels = @($items | ForEach-Object { $_.Label })

foreach ($p in $Preset) {
    if ($knownPresets -notcontains $p) {
        [Console]::Error.WriteLine(("error: unknown preset: {0}" -f $p))
        Show-Usage
        exit 2
    }
}
foreach ($r in $Repo) {
    if ($knownLabels -notcontains $r) {
        [Console]::Error.WriteLine(("error: unknown repo: {0}" -f $r))
        Show-Usage
        exit 2
    }
}

$mbedConfig = Join-Path $prefix 'lib\cmake\MbedTLS\MbedTLSConfig.cmake'
$expatConfig = Join-Path $prefix 'lib\cmake\expat-2.7.1\expat-config.cmake'

if (-not (Test-Path -PathType Leaf $mbedConfig) -or -not (Test-Path -PathType Leaf $expatConfig)) {
    Write-Output "xmpp-deps missing under $prefix; provisioning"
    try {
        & (Join-Path $root 'scripts\provision-deps.ps1')
    }
    catch {
        Write-Output "error: provisioning failed: $_"
        exit 1
    }
}

$passed = 0
$failed = 0
$failedPairs = @()

foreach ($item in $items) {
    if ($Repo.Count -gt 0 -and ($Repo -notcontains $item.Label)) {
        continue
    }

    if ($Preset.Count -gt 0) {
        $chosen = @($item.Presets | Where-Object { $Preset -contains $_ })
    }
    else {
        $chosen = @($item.Presets)
    }
    if ($chosen.Count -eq 0) {
        continue
    }

    foreach ($p in $chosen) {
        Write-Output ''
        Write-Output ("=== {0} [{1}] ===" -f $item.Label, $p)

        $ok = $true
        $pushed = $false
        try {
            Push-Location -LiteralPath (Join-Path $workspace $item.Dir)
            $pushed = $true

            & cmake --preset $p
            if ($LASTEXITCODE -ne 0) {
                $ok = $false
            }
            if ($ok) {
                & cmake --build --preset $p
                if ($LASTEXITCODE -ne 0) {
                    $ok = $false
                }
            }
            if ($ok) {
                & ctest --preset $p --output-on-failure
                if ($LASTEXITCODE -ne 0) {
                    $ok = $false
                }
            }
        }
        catch {
            $ok = $false
            Write-Output ("error: {0}" -f $_)
        }
        finally {
            if ($pushed) {
                Pop-Location
            }
        }

        if ($ok) {
            $passed++
            Write-Output ("PASS {0} {1}" -f $item.Label, $p)
        }
        else {
            $failed++
            $failedPairs += ("{0} {1}" -f $item.Label, $p)
            Write-Output ("FAIL {0} {1}" -f $item.Label, $p)
        }
    }
}

Write-Output ''
Write-Output ("Summary: {0} passed, {1} failed" -f $passed, $failed)
if ($failed -gt 0) {
    Write-Output 'Failed:'
    foreach ($pair in $failedPairs) {
        Write-Output ("  {0}" -f $pair)
    }
    exit 1
}
exit 0
