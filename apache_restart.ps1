$ErrorActionPreference = 'Stop'

$xamppDir = 'c:\xampp'
$httpdExe = Join-Path $xamppDir 'apache\bin\httpd.exe'
$phpIniPath = Join-Path $xamppDir 'php\php.ini'
$modeFile = Join-Path $xamppDir '.apache-mode'
$startMarker = '; HS_XDEBUG_TOGGLE_START'
$endMarker = '; HS_XDEBUG_TOGGLE_END'

function Ensure-XdebugToggleBlock {
    param(
        [string]$Path,
        [string]$StartMarker,
        [string]$EndMarker
    )

    $content = Get-Content -Path $Path
    if (($content -contains $StartMarker) -and ($content -contains $EndMarker)) {
        return
    }

    $block = @(
        '',
        $StartMarker,
        ';[XDebug]',
        ';zend_extension=xdebug',
        ';xdebug.mode=debug,develop',
        ';xdebug.start_with_request=trigger',
        ';xdebug.client_port=9003',
        ';xdebug.log_level=0',
        ';xdebug.idekey=VSCODE',
        ';xdebug.var_display_max_depth=10',
        ';xdebug.var_display_max_children=256',
        $EndMarker
    )

    Add-Content -Path $Path -Value $block
}

function Set-XdebugEnabled {
    param(
        [string]$Path,
        [string]$StartMarker,
        [string]$EndMarker,
        [bool]$Enabled
    )

    $content = Get-Content -Path $Path
    $inside = $false
    $updated = New-Object System.Collections.Generic.List[string]

    foreach ($line in $content) {
        if ($line -eq $StartMarker) {
            $inside = $true
            $updated.Add($line)
            continue
        }

        if ($line -eq $EndMarker) {
            $inside = $false
            $updated.Add($line)
            continue
        }

        if (-not $inside) {
            $updated.Add($line)
            continue
        }

        if ([string]::IsNullOrWhiteSpace($line)) {
            $updated.Add($line)
            continue
        }

        if ($Enabled) {
            $updated.Add(($line -replace '^\s*;\s?', ''))
        }
        else {
            if ($line -match '^\s*;') {
                $updated.Add($line)
            }
            else {
                $updated.Add(';' + $line)
            }
        }
    }

    Set-Content -Path $Path -Value $updated
}

function Stop-Apache {
    param([string]$HttpdPath)

    $running = Get-Process -Name httpd -ErrorAction SilentlyContinue
    if (-not $running) {
        Write-Output 'Apache is not running.'
        return
    }

    $httpdName = [System.IO.Path]::GetFileName($HttpdPath)
    $apacheService = Get-CimInstance -ClassName Win32_Service -ErrorAction SilentlyContinue |
        Where-Object {
            $_.PathName -and ($_.PathName.ToLower().Contains($httpdName.ToLower()))
        } |
        Sort-Object -Property @{Expression = { if ($_.State -eq 'Running') { 0 } else { 1 } } }, Name |
        Select-Object -First 1

    if ($apacheService) {
        Write-Output "Stopping Apache gracefully via service '$($apacheService.Name)'..."
        & $HttpdPath -k stop -n $apacheService.Name | Out-Null
        Start-Sleep -Seconds 2
    }
    else {
        Write-Output 'Apache is running in process mode (no Apache service found); stopping process directly...'
    }

    $running = Get-Process -Name httpd -ErrorAction SilentlyContinue
    if ($running) {
        if ($apacheService) {
            Write-Warning "Apache service '$($apacheService.Name)' did not stop gracefully; force stopping httpd..."
        }
        else {
            Write-Output 'Force stopping httpd process...'
        }
        $running | Stop-Process -Force
        Start-Sleep -Seconds 1
    }
}

function Confirm-ApacheListening {
    param(
        [int]$Port,
        [int[]]$ProcessIds
    )

    if (-not (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue)) {
        return $true
    }

    $listeners = Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue |
        Where-Object { $_.OwningProcess -in $ProcessIds }

    return ($null -ne $listeners)
}

Push-Location $xamppDir
try {
    Write-Output 'Preparing php.ini for normal mode (Xdebug OFF)...'
    Ensure-XdebugToggleBlock -Path $phpIniPath -StartMarker $startMarker -EndMarker $endMarker
    Set-XdebugEnabled -Path $phpIniPath -StartMarker $startMarker -EndMarker $endMarker -Enabled $false

    Write-Output 'Stopping Apache if currently running...'
    Stop-Apache -HttpdPath $httpdExe

    Write-Output 'Validating Apache configuration...'
    & $httpdExe -t
    if ($LASTEXITCODE -ne 0) {
        throw 'Apache configuration test failed.'
    }

    Write-Output 'Starting Apache using standard httpd.conf...'
    Start-Process -FilePath $httpdExe -NoNewWindow
    Start-Sleep -Seconds 2

    $running = Get-Process -Name httpd -ErrorAction SilentlyContinue
    if (-not $running) {
        throw 'Apache start failed: no running httpd process found.'
    }

    if (-not (Confirm-ApacheListening -Port 80 -ProcessIds $running.Id)) {
        throw 'Apache process started but is not listening on port 80.'
    }

    Set-Content -Path $modeFile -Value 'normal'
    Write-Output 'Apache started without debugger. Mode saved to .apache-mode'
}
catch {
    Write-Output ''
    Write-Output "Apache could not be started in normal mode: $($_.Exception.Message)"
    Read-Host 'Press Enter to continue'
    exit 1
}
finally {
    Pop-Location
}
