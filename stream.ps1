param(
    [Parameter(Position=0,Mandatory=$true)]
    [ValidateSet('check','doctor','start','stop','status','logs','dashboard','enable','disable','title')]
    [string]$Action,
    [Parameter(Position=1)][string]$Value
)
$ErrorActionPreference = 'Stop'
if ($Action -eq 'title') {
    if ($args.Count -or [string]::IsNullOrWhiteSpace($Value) -or $Value -match '[\p{Cc}\p{Zl}\p{Zp}]') { throw 'Supply a single line.' }
    "ENSOWA Streaming - $($Value.Trim())"
    return
}
Set-Location -LiteralPath $PSScriptRoot
$env:COMPOSE_DISABLE_ENV_FILE = '1'
$env:RELAY_ACTION = 'check'
$engine = @('--host','npipe:////./pipe/dockerDesktopLinuxEngine')
$configFile = if (Test-Path -LiteralPath ./compose.local.yaml) { "compose.local.yaml" } else { "compose.yaml" }
$project = $engine + @('compose','--progress','quiet','-p','ensowa-stream',
    '-f',$configFile,'--profile','manual')

function Invoke-LocalDocker {
    # Windows PowerShell can report Compose progress as an error.
    $ErrorActionPreference = 'Continue'
    $result = @(docker.exe @args 2>$null)
    if ($LASTEXITCODE -ne 0) { throw 'Local Docker operation failed.' }
    $result
}
function Get-ReleaseRelay {
    Invoke-LocalDocker @project ps --status running -q relay
}
function Test-ReleaseRelay {
    $id = @(Get-ReleaseRelay)
    if ($id.Count -ne 1) { throw 'Relay is not running.' }
    $ports = @(Invoke-LocalDocker @engine port $id[0])
    if ($ports.Count -ne 1 -or $ports[0] -ne '1935/tcp -> 127.0.0.1:19350') {
        throw 'Unexpected relay binding.'
    }
    Invoke-LocalDocker @engine exec $id[0] grep -Eq '0100007F:1F90 +00000000:0000 +0A' /proc/net/tcp | Out-Null
    'Relay running. Admission listening. Loopback port 19350.'
}
function Confirm-ReleaseInputs {
    Invoke-LocalDocker @project config -q | Out-Null
    Invoke-LocalDocker @project run --rm --no-deps --pull never -T relay check | Out-Null
    'Input and configuration check passed.'
}
switch ($Action) {
    'doctor' {
        Invoke-LocalDocker @engine version --format '{{.Server.Version}}' | Out-Null
        'Docker engine reachable.'
        Invoke-LocalDocker @project config -q | Out-Null
        'Compose syntax valid.'
        if (Get-ReleaseRelay) {
            Test-ReleaseRelay
            & "$PSScriptRoot/stream.ps1" dashboard
        } else {
            'Relay stopped. Use check before start.'
        }
    }
    'check' { Confirm-ReleaseInputs }
    'start' {
        if (Get-ReleaseRelay) { Test-ReleaseRelay; break }
        $listeners = Get-CimInstance -Namespace root/StandardCimv2 -ClassName MSFT_NetTCPConnection -Filter 'LocalPort=19350 AND State=2'
        if ($listeners) { throw 'Port 19350 occupied. Existing service left untouched.' }
        Confirm-ReleaseInputs
        try {
            $env:RELAY_ACTION = 'start'
            Invoke-LocalDocker @project up -d --no-build --pull never --force-recreate relay | Out-Null
            Start-Sleep -Seconds 2
            Test-ReleaseRelay
        } catch {
            Invoke-LocalDocker @project stop relay | Out-Null
            throw 'Startup failed. Release relay stopped.'
        } finally { $env:RELAY_ACTION = 'check' }
    }
    'stop' {
        Invoke-LocalDocker @project down | Out-Null
        'Release relay down.'
    }
    'status' {
        if (Get-ReleaseRelay) { Test-ReleaseRelay } else { 'Release relay stopped.' }
    }
    'dashboard' {
        if ($Value -and $Value -ne 'watch') { throw 'Use dashboard or dashboard watch.' }
        . "$PSScriptRoot/monitor.ps1"
        Test-ReleaseRelay
        if ($Value) {
            [IO.File]::WriteAllText("$PSScriptRoot/ensowa-dock.html",(New-ComposerPage),[Text.Encoding]::UTF8)
        }
        do {
            $lines = @(Invoke-LocalDocker @project exec -T relay /usr/bin/perl /relay.pl dashboard)
            $snapshot = ConvertTo-RelaySnapshot $lines
            if ($Value) {
                Clear-Host
                Write-DockPage $snapshot
            }
            Show-RelaySnapshot $snapshot
            if ($Value) { Start-Sleep -Seconds 2 }
        } while ($Value)
    }
    'logs' {
        Invoke-LocalDocker @project exec -T relay /usr/bin/perl /relay.pl logs |
            Where-Object { $_ -cmatch '^[0-9TZ:-]{20} (relay|youtube|telegram|twitch|custom[1-4]) (starting|worker|accepted|denied|ended|stopped|failed|invalid) seconds=\d+$' }
    }
    default {
        if ($Value -notmatch '^(youtube|telegram|twitch|custom[1-4])$') { throw 'Choose youtube, telegram, twitch or custom1 through custom4.' }
        if (Get-ReleaseRelay) { throw 'Stop the release relay before changing routing.' }
        if ($configFile -ne 'compose.local.yaml') { throw 'Copy compose.yaml to compose.local.yaml before editing routes.' }
        $path = Join-Path $PSScriptRoot $configFile
        $file = [IO.File]::ReadAllText($path)
        $flag = $Value.ToUpperInvariant() + '_ENABLED'
        if (Test-Path "Env:$flag") { throw 'Clear the routing environment override before using the CLI.' }
        $pattern = '(?m)^      ' + $flag + ': "(?:[01]|\$\{' + $flag + ':-[01]\})"(?=\r?$)'
        if ($Value -match '^custom[1-4]$' -and !$file.Contains($flag)) {
            throw 'Add the matching CUSTOMn_ENABLED and CUSTOMn_URL lines under environment in compose.local.yaml first.'
        }
        if ([regex]::Matches($file,$pattern).Count -ne 1) { throw 'Unexpected routing configuration.' }
        $bit = [int]($Action -eq 'enable')
        $line = '      ' + $flag + ': "' + $bit + '"'
        [IO.File]::WriteAllText($path,($file -replace $pattern,$line),(New-Object System.Text.UTF8Encoding($false)))
        "$flag = $bit. Run check before start."
    }
}
