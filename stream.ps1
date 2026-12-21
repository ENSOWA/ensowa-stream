param(
    [Parameter(Position=0,Mandatory=$true)]
    [ValidateSet('check','start','stop','status','logs','enable','disable','title')]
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
    'logs' {
        Invoke-LocalDocker @project exec -T relay /usr/bin/perl /relay.pl logs |
            Where-Object { $_ -cmatch '^[0-9TZ:-]{20} (relay|youtube|telegram|twitch) (starting|worker|accepted|denied|ended|stopped|failed|invalid) seconds=\d+$' }
    }
    default {
        if ($Value -notmatch '^(youtube|telegram|twitch)$') { throw 'Choose youtube, telegram or twitch.' }
        if (Get-ReleaseRelay) { throw 'Stop the release relay before changing routing.' }
        if ($configFile -ne 'compose.local.yaml') { throw 'Copy compose.yaml to compose.local.yaml before editing routes.' }
        $path = Join-Path $PSScriptRoot $configFile
        $file = [IO.File]::ReadAllText($path)
        $flag = $Value.ToUpperInvariant() + '_ENABLED'
        if (Test-Path "Env:$flag") { throw 'Clear the routing environment override before using the CLI.' }
        $pattern = '(?m)^      ' + $flag + ': "(?:[01]|\$\{' + $flag + ':-[01]\})"(?=\r?$)'
        if ([regex]::Matches($file,$pattern).Count -ne 1) { throw 'Unexpected routing configuration.' }
        $bit = [int]($Action -eq 'enable')
        $line = '      ' + $flag + ': "' + $bit + '"'
        [IO.File]::WriteAllText($path,($file -replace $pattern,$line),(New-Object System.Text.UTF8Encoding($false)))
        "$flag = $bit. Run check before start."
    }
}
