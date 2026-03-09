$ErrorActionPreference = 'Stop'

$xamppDir = 'c:\xampp'
$phpIniPath = Join-Path $xamppDir 'php\php.ini'
$modeFile = Join-Path $xamppDir '.apache-mode'
$startMarker = '; HS_XDEBUG_TOGGLE_START'
$endMarker = '; HS_XDEBUG_TOGGLE_END'

function Get-XdebugBlockState {
    param(
        [string]$Path,
        [string]$StartMarker,
        [string]$EndMarker
    )

    if (-not (Test-Path $Path)) {
        return 'php.ini not found'
    }

    $content = Get-Content -Path $Path
    $startIndex = [array]::IndexOf($content, $StartMarker)
    $endIndex = [array]::IndexOf($content, $EndMarker)

    if ($startIndex -lt 0 -or $endIndex -lt 0 -or $endIndex -le $startIndex) {
        return 'marker block missing'
    }

    $block = $content[($startIndex + 1)..($endIndex - 1)]
    $activeLines = $block |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
        Where-Object { $_ -notmatch '^\s*;' }

    if ($activeLines.Count -gt 0) {
        return 'enabled'
    }

    return 'disabled'
}

function Get-ApacheListenState {
    if (-not (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue)) {
        return 'unknown (Get-NetTCPConnection unavailable)'
    }

    $httpd = Get-Process -Name httpd -ErrorAction SilentlyContinue
    if (-not $httpd) {
        return 'not running'
    }

    $listeners = Get-NetTCPConnection -State Listen -LocalPort 80 -ErrorAction SilentlyContinue |
        Where-Object { $_.OwningProcess -in $httpd.Id }

    if ($listeners) {
        return 'running and listening on :80'
    }

    return 'running but not listening on :80'
}

$mode = if (Test-Path $modeFile) { (Get-Content -Path $modeFile -Raw).Trim() } else { 'unknown (mode file missing)' }
$xdebugState = Get-XdebugBlockState -Path $phpIniPath -StartMarker $startMarker -EndMarker $endMarker
$apacheState = Get-ApacheListenState

Write-Output "Mode file: $mode"
Write-Output "Xdebug block: $xdebugState"
Write-Output "Apache: $apacheState"
