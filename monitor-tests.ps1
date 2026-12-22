$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/monitor.ps1"
$live = ConvertTo-RelaySnapshot @('Session live 3661','youtube   sending  6.31 6.20 2','telegram stalled - 4.00 0','raw <script>private</script>')
$page = New-DockPage $live
if ($live.Duration -ne '01:01:01' -or $live.Rows.Count -ne 2 -or $live.Rows[0].Retries -ne 2 -or $page.Contains('private') -or !$page.Contains('STALE')) { throw 'Unsafe or incomplete snapshot' }
$idle = ConvertTo-RelaySnapshot @('Session idle 3662','youtube idle - 6.20 2')
if ($idle.Label -ne 'IDLE / last session' -or $idle.Rows[0].Rate -ne '-') { throw 'Bad summary' }
$blocked = $false
try { ConvertTo-RelaySnapshot @('Session live 42','youtube sending <invalid>') } catch { $blocked = $true }
if (!$blocked) { throw 'Malformed output accepted' }
'Dashboard tests passed.'
$composer = New-ComposerPage
if ($composer.Contains('COMPOSER_DATA') -or !$composer.Contains('ensowa-status.html') -or
    !$composer.Contains('Copy description')) { throw 'Composer bundle incomplete' }
