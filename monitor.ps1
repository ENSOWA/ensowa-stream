# Read-only rendering boundary. Accept only known enums and numeric values.
function ConvertTo-RelaySnapshot([string[]]$Lines) {
    $session = $null
    $rows = @(foreach ($line in $Lines) {
        if ($line -cmatch '^Session (live|idle) (\d+)$') {
            $session = $Matches[1]
            $seconds = [int]$Matches[2]
        } elseif ($line -cmatch '^(youtube|telegram|twitch|custom[1-4]) +(waiting|idle|starting|sending|stalled|stopping) +(-|\d+\.\d{2}) (-|\d+\.\d{2}) (\d+)$') {
            [pscustomobject]@{ Name=$Matches[1]; State=$Matches[2]; Rate=$Matches[3]; Average=$Matches[4]; Retries=$Matches[5] }
        }
    })
    if (!$session -or !$rows.Count) { throw 'No compatible telemetry. Check the relay version.' }
    $label = if ($session -eq 'live') { 'LIVE' } elseif ($seconds) { 'IDLE / last session' } else { 'IDLE' }
    $duration = '{0:00}:{1:00}:{2:00}' -f [Math]::Floor($seconds/3600),[Math]::Floor($seconds%3600/60),($seconds%60)
    [pscustomobject]@{ Label=$label; Duration=$duration; Rows=$rows; Time=(Get-Date -Format HH:mm:ss) }
}

function Show-RelaySnapshot($Snapshot) {
    Write-Host "ENSOWA  /  $($Snapshot.Label)  $($Snapshot.Duration)    $($Snapshot.Time)" -ForegroundColor Cyan
    Write-Host 'Destination  State         Mbps      Avg   Retries'
    foreach ($row in $Snapshot.Rows) {
        $color = switch ($row.State) {
            sending { 'Green' }
            stalled { 'Red' }
            idle { 'Gray' }
            default { 'Yellow' }
        }
        Write-Host ('{0,-12} {1,-10} {2,7} {3,8} {4,9}' -f $row.Name,$row.State,$row.Rate,$row.Average,$row.Retries) -ForegroundColor $color
    }
    Write-Host 'Local media only. Confirm playback on each platform.'
}

function New-DockPage($Snapshot) {
    $body = foreach ($row in $Snapshot.Rows) {
        "<tr class='$($row.State)'><td>$($row.Name)</td><td>$($row.State)</td><td>$($row.Rate)</td><td>$($row.Average)</td><td>$($row.Retries)</td></tr>"
    }
    $game = ''
    $hintPath = Join-Path $PSScriptRoot 'obs/detected.txt'
    try {
        if ([IO.File]::Exists($hintPath) -and
            ([DateTime]::UtcNow - [IO.File]::GetLastWriteTimeUtc($hintPath)).TotalSeconds -lt 10) {
            $hint = [IO.File]::ReadAllText($hintPath)
            if ($hint -cmatch '\A[a-z0-9_-]{1,32}\z') { $game = $hint }
        }
    } catch { $game = '' }
    $stamp = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    @"
<!doctype html><html lang="en"><meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>ENSOWA Stream</title>
<style>
body{background:#12161e;color:#eef3fb;font:13px 'Segoe UI',sans-serif;margin:12px}
header,footer{display:flex;justify-content:space-between;color:#9caec6;font-size:11px}
strong{letter-spacing:2px;color:#89baff}h2{font-size:16px;margin:12px 0}
table{width:100%;font-variant-numeric:tabular-nums;border-collapse:collapse;text-align:right}
td,th{padding:7px 2px;border-bottom:1px solid #303a48}th{font-weight:500;color:#acbdd1}
:is(td,th):nth-child(-n+2){text-align:left}td:first-child{text-transform:capitalize}
td:nth-child(2){color:#ffc46a}.sending td:nth-child(2){color:#64eec3}
.stalled td:nth-child(2),aside{color:#ff8888}.idle td:nth-child(2){color:#bcc4d1}
footer,aside{margin-top:12px}aside{font-weight:600}
@media(max-width:350px){body{margin:6px;font-size:12px}tr>:nth-child(4){display:none}}
</style>
<header><strong>ENSOWA</strong><span>RELAY &middot; $($Snapshot.Time)</span></header>
<aside>STALE &middot; Check Dashboard.cmd</aside>
<main hidden><h2>$($Snapshot.Label) &nbsp; $($Snapshot.Duration)</h2>
<table><thead><tr><th>Output</th><th>State</th><th>Mbps</th><th>Avg</th><th>Retries</th></tr></thead>
<tbody>$body</tbody></table></main>
<footer>Local output only &middot; Verify playback separately</footer>
<script>
function check(){
  const stale = Math.abs(Date.now() - $stamp) >= 10000;
  document.querySelector('main').hidden = stale;
  document.querySelector('aside').hidden = !stale;
}
check();
if (parent !== window) parent.postMessage({preset:'$game', stamp:$stamp,
  clock:'$($Snapshot.Time)', label:'$($Snapshot.Label)', duration:'$($Snapshot.Duration)',
  rows:Array.from(document.querySelectorAll('tbody tr'),tr=>Array.from(tr.cells,td=>td.textContent))}, '*');
setInterval(check,500);
if (parent === window) setTimeout(()=>location.reload(),2500);
</script></html>
"@
}

function New-ComposerPage {
    $templates = [ordered]@{}
    foreach ($file in Get-ChildItem -LiteralPath "$PSScriptRoot/templates" -Filter '*.md' -File) {
        if ($file.BaseName -cmatch '^[a-z][a-z0-9_-]{0,31}$') {
            $templates[$file.BaseName] = [IO.File]::ReadAllText($file.FullName).Trim()
        }
    }
    $profile = Join-Path $PSScriptRoot '.local/profile.json'
    if (![IO.File]::Exists($profile)) { $profile = Join-Path $PSScriptRoot 'profile.example.json' }
    try {
        $settings = [IO.File]::ReadAllText($profile) | ConvertFrom-Json -ErrorAction Stop
        $public = $settings | Select-Object brand,template,links,hashtags,games
        $json = ConvertTo-Json -InputObject @{templates=$templates; profile=$public} -Depth 8 -Compress
    } catch { throw 'Check the public composer profile JSON.' }
    # Text data cannot close the inert JSON block or add HTML.
    [IO.File]::ReadAllText("$PSScriptRoot/composer.html").Replace('COMPOSER_DATA', $json.Replace('<','\u003c'))
}

function Write-DockPage($Snapshot) {
    $path = Join-Path $PSScriptRoot 'ensowa-status.html'
    $tmp = "$path.$PID.tmp"
    try {
        [IO.File]::WriteAllText($tmp,(New-DockPage $Snapshot),[Text.Encoding]::UTF8)
        if ([IO.File]::Exists($path)) { [IO.File]::Replace($tmp,$path,($path + ".previous"))
            [IO.File]::Delete($path + ".previous") }
        else { [IO.File]::Move($tmp,$path) }
    } finally { [IO.File]::Delete($tmp) }
}
