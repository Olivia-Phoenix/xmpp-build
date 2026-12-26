param(
    [switch]$Force
)

# Provision the pinned mbedTLS 3.6.4 and Expat 2.7.1 static libraries for the
# Windows MSVC ARM64 CMake presets into ..\deps\msvc-arm64.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Show-Usage {
    $lines = @(
        'Usage: provision-deps.ps1 [-Force]',
        '',
        'Downloads and builds pinned mbedTLS 3.6.4 and Expat 2.7.1 (Debug and Release,',
        'static) with Visual Studio 2022 MSVC ARM64 and installs them into',
        '..\deps\msvc-arm64. Downloads, sources and build trees live under',
        'xmpp-build\build\deps.',
        '',
        '  -Force    rebuild even when both dependency CMake config files exist'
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

function Invoke-Native {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Command
    )

    $exe = $Command[0]
    $rest = @()
    if ($Command.Length -gt 1) {
        $rest = $Command[1..($Command.Length - 1)]
    }
    & $exe @rest
    if ($LASTEXITCODE -ne 0) {
        throw "$exe failed with exit code $LASTEXITCODE"
    }
}

function Get-Pinned {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Url,

        [Parameter(Mandatory = $true)]
        [string]$Destination,

        [Parameter(Mandatory = $true)]
        [string]$Sha256
    )

    $name = Split-Path -Leaf $Destination
    if (Test-Path -PathType Leaf $Destination) {
        $existingHash = (Get-FileHash -Algorithm SHA256 -Path $Destination).Hash
        if ($existingHash -eq $Sha256) {
            Write-Output "using cached $name"
            return
        }
        Write-Output "cached $name has wrong SHA-256; re-downloading"
    }

    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Destination) | Out-Null
    $tmp = "$Destination.tmp-" + [guid]::NewGuid().ToString('N')
    try {
        Invoke-WebRequest -Uri $Url -OutFile $tmp -UseBasicParsing
        $actualHash = (Get-FileHash -Algorithm SHA256 -Path $tmp).Hash
        if ($actualHash -ne $Sha256) {
            throw "SHA-256 mismatch for $Url`: expected $Sha256, got $actualHash"
        }
        Move-Item -Force -Path $tmp -Destination $Destination
        Write-Output "downloaded and verified $name"
    }
    finally {
        if (Test-Path -PathType Leaf $tmp) {
            Remove-Item -Force -Path $tmp
        }
    }
}

function Expand-Tar {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Archive,

        [Parameter(Mandatory = $true)]
        [string]$Destination
    )

    if (Test-Path -PathType Container $Destination) {
        Remove-Item -Recurse -Force -Path $Destination
    }
    New-Item -ItemType Directory -Force -Path $Destination | Out-Null
    Invoke-Native -Command @('tar', '-xf', $Archive, '-C', $Destination, '--strip-components=1')
}

function Reset-Dir {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (Test-Path -PathType Container $Path) {
        Remove-Item -Recurse -Force -Path $Path
    }
}

$repo = Split-Path -Parent $PSScriptRoot
$workspace = Split-Path -Parent $repo
$cache = Join-Path $repo 'build\deps'
$downloads = Join-Path $cache 'downloads'
$srcRoot = Join-Path $cache 'src'
$buildRoot = Join-Path $cache 'build'
$prefix = Join-Path $workspace 'deps\msvc-arm64'

$mbedtlsVersion = '3.6.4'
$mbedtlsArchiveName = "mbedtls-$mbedtlsVersion.tar.bz2"
$mbedtlsUrl = "https://github.com/Mbed-TLS/mbedtls/releases/download/mbedtls-$mbedtlsVersion/$mbedtlsArchiveName"
$mbedtlsSha256 = 'ec35b18a6c593cf98c3e30db8b98ff93e8940a8c4e690e66b41dfc011d678110'

$expatVersion = '2.7.1'
$expatArchiveName = "expat-$expatVersion.tar.gz"
$expatUrl = "https://github.com/libexpat/libexpat/releases/download/R_2_7_1/$expatArchiveName"
$expatSha256 = '0cce2e6e69b327fc607b8ff264f4b66bdf71ead55a87ffd5f3143f535f15cfa2'

$mbedConfig = Join-Path $prefix 'lib\cmake\MbedTLS\MbedTLSConfig.cmake'
$expatConfigDir = Join-Path $prefix "lib\cmake\expat-$expatVersion"
$expatConfig = Join-Path $expatConfigDir 'expat-config.cmake'

if (-not $Force -and (Test-Path -PathType Leaf $mbedConfig) -and (Test-Path -PathType Leaf $expatConfig)) {
    Write-Output "xmpp-deps already provisioned at $prefix (use -Force to rebuild)"
    exit 0
}

$mbedArchive = Join-Path $downloads $mbedtlsArchiveName
$expatArchive = Join-Path $downloads $expatArchiveName
$mbedSrc = Join-Path $srcRoot "mbedtls-$mbedtlsVersion"
$expatSrc = Join-Path $srcRoot "expat-$expatVersion"
$mbedBuild = Join-Path $buildRoot 'mbedtls'
$expatBuild = Join-Path $buildRoot 'expat'

New-Item -ItemType Directory -Force -Path $downloads, $srcRoot, $buildRoot, $prefix | Out-Null

Get-Pinned -Url $mbedtlsUrl -Destination $mbedArchive -Sha256 $mbedtlsSha256
Get-Pinned -Url $expatUrl -Destination $expatArchive -Sha256 $expatSha256

Expand-Tar -Archive $mbedArchive -Destination $mbedSrc
Expand-Tar -Archive $expatArchive -Destination $expatSrc

Write-Output "configuring mbedTLS $mbedtlsVersion"
Reset-Dir -Path $mbedBuild
Invoke-Native -Command @(
    'cmake', '-S', $mbedSrc, '-B', $mbedBuild, '-G', 'Visual Studio 17 2022', '-A', 'ARM64',
    "-DCMAKE_INSTALL_PREFIX=$prefix",
    '-DCMAKE_DEBUG_POSTFIX=d',
    '-DENABLE_PROGRAMS=OFF',
    '-DENABLE_TESTING=OFF',
    '-DUSE_SHARED_MBEDTLS_LIBRARY=OFF'
)
Invoke-Native -Command @('cmake', '--build', $mbedBuild, '--config', 'Release')
Invoke-Native -Command @('cmake', '--install', $mbedBuild, '--config', 'Release')
Invoke-Native -Command @('cmake', '--build', $mbedBuild, '--config', 'Debug')
Invoke-Native -Command @('cmake', '--install', $mbedBuild, '--config', 'Debug')

Write-Output "configuring Expat $expatVersion"
Reset-Dir -Path $expatBuild
Invoke-Native -Command @(
    'cmake', '-S', $expatSrc, '-B', $expatBuild, '-G', 'Visual Studio 17 2022', '-A', 'ARM64',
    "-DCMAKE_INSTALL_PREFIX=$prefix",
    '-DEXPAT_BUILD_TOOLS=OFF',
    '-DEXPAT_BUILD_TESTS=OFF',
    '-DEXPAT_BUILD_EXAMPLES=OFF',
    '-DEXPAT_BUILD_DOCS=OFF',
    '-DEXPAT_SHARED_LIBS=OFF',
    '-DEXPAT_MSVC_STATIC_CRT=OFF'
)
Invoke-Native -Command @('cmake', '--build', $expatBuild, '--config', 'Release')
Invoke-Native -Command @('cmake', '--install', $expatBuild, '--config', 'Release')
Invoke-Native -Command @('cmake', '--build', $expatBuild, '--config', 'Debug')
Invoke-Native -Command @('cmake', '--install', $expatBuild, '--config', 'Debug')

foreach ($path in @($mbedConfig, $expatConfig)) {
    if (-not (Test-Path -PathType Leaf $path)) {
        throw "provisioning failed: missing $path"
    }
}
foreach ($path in @((Join-Path $expatConfigDir 'expat-release.cmake'), (Join-Path $expatConfigDir 'expat-debug.cmake'))) {
    if (-not (Test-Path -PathType Leaf $path)) {
        throw "provisioning failed: missing $path"
    }
}

Write-Output "xmpp-deps installed at $prefix"
