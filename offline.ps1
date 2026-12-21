# No host mounts, service ports, pulls or external connections.
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
if ((Get-Content .env.example -Raw).Replace("`r","").TrimEnd("`n") -cne "YOUTUBE_KEY=`nTELEGRAM_KEY=`nTWITCH_KEY=") { throw 'Key template must contain empty fields only.' }
$sample = 'Playing Path of Exile new ignite flicker build!'
if ((& .\stream.ps1 title $sample) -cne "ENSOWA Streaming - $sample") { throw 'Title mismatch' }
$literal = 'A & B | $(throw) %PATH% !'
if ((& .\stream.ps1 title $literal) -cne "ENSOWA Streaming - $literal") { throw 'Title expansion' }
$blocked = $false
try { & .\stream.ps1 title ("one"+[char]10+"two") } catch { $blocked = $true }
if (!$blocked) { throw 'Multiline title accepted' }

$env:COMPOSE_DISABLE_ENV_FILE = '1'
$env:RELAY_ACTION = 'check'
cmd.exe /d /c 'docker --config NUL --host npipe:////./pipe/dockerDesktopLinuxEngine compose -p ensowa-stream -f compose.yaml --profile manual config -q >NUL 2>&1'
if ($LASTEXITCODE) { throw 'Compose validation failed' }
$yaml = Get-Content compose.yaml -Raw
foreach ($expected in @('127.0.0.1:19350:1935','YOUTUBE_ENABLED: "${YOUTUBE_ENABLED:-1}"','TELEGRAM_ENABLED: "${TELEGRAM_ENABLED:-1}"','TWITCH_ENABLED: "${TWITCH_ENABLED:-0}"','logging: {driver: none}')) {
    if (!$yaml.Contains($expected)) { throw 'Unexpected release defaults. Run from a clean checkout.' }
}
'Title and Compose defaults passed'

# Stream only the public implementation to a disposable tmpfs.
$script = "set -eu" + [char]10
foreach ($name in @('nginx.conf','relay.pl','gate.pl')) {
    $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot $name))
    $source = $source.Replace("'/nginx.conf'","'/tmp/nginx.conf'")
    $script += "cat >/tmp/$name <<'FILE_END'" + [char]10 + $source + "FILE_END" + [char]10
}
$fixtures = @'
perl -c /tmp/relay.pl
perl -c /tmp/gate.pl
printf 'YOUTUBE_KEY=fake\nTELEGRAM_KEY="demo:Z.a/b+c=="\r\nTWITCH_KEY=fake\n' >/run/keys
perl -e 'print "-----BEGIN CERTIFICATE-----\n", "A"x300, "\n-----END CERTIFICATE-----\n"' >/run/ca.pem
export CA_SHA256=$(sha256sum /run/ca.pem | cut -d' ' -f1)
export YOUTUBE_ENABLED=1 TELEGRAM_ENABLED=1 TWITCH_ENABLED=1
export YOUTUBE_URL=rtmps://a.rtmps.youtube.com/live2/ TELEGRAM_URL=rtmps://example.rtmp.t.me/s/ TWITCH_URL=rtmps://ingest.global-contribute.live-video.net/app/
perl /tmp/relay.pl check
test "$(grep -c exec_push /tmp/relay.conf)" = 3
export TWITCH_ENABLED=0
perl /tmp/relay.pl check
test "$(grep -c exec_push /tmp/relay.conf)" = 2
if grep -q 'demo:' /tmp/relay.conf; then exit 71; fi
printf 'TELEGRAM_KEY=duplicate\n' >>/run/keys
if perl /tmp/relay.pl check; then exit 72; else test "$?" = 10; fi
perl /tmp/relay.pl logs | grep -Eq ' relay invalid seconds=0$'
echo FIXTURES_OK
exit 0
'@
$script = ($script + $fixtures).Replace([string][char]13,'') + [char]10
$script | cmd.exe /d /c 'docker --config NUL --host npipe:////./pipe/dockerDesktopLinuxEngine run --rm -i --pull never --network none --read-only --user 33:33 --cap-drop ALL --security-opt no-new-privileges --log-driver none --ulimit core=0 --tmpfs /tmp:mode=1777 --tmpfs /run:mode=1777 --tmpfs /var/log/nginx:uid=33,gid=33,mode=0700 --entrypoint /bin/sh local/streaming-poc:s07 -s 2>NUL'
if ($LASTEXITCODE) { throw 'Offline fixtures failed' }
