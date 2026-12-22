param([ValidateSet('local/streaming-poc:s07','local/ensowa-stream:1.0.0','local/ensowa-stream:1.1.0','local/ensowa-stream:1.2.0','local/ensowa-stream:1.3.0')][string]$Image='local/streaming-poc:s07')
# No host mounts, service ports, pulls or external connections.
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
if ((Get-Content .env.example -Raw).Replace("`r","").TrimEnd("`n") -cne "YOUTUBE_KEY=`nTELEGRAM_KEY=`nTWITCH_KEY=`nCUSTOM1_KEY=`nCUSTOM2_KEY=`nCUSTOM3_KEY=`nCUSTOM4_KEY=") { throw 'Key template must contain empty fields only.' }
& "$PSScriptRoot/monitor-tests.ps1"
$sample = 'Playing Path of Exile new ignite flicker build!'
if ((& .\stream.ps1 title $sample) -cne "ENSOWA Streaming - $sample") { throw 'Title mismatch' }
$literal = 'A & B | $(throw) %PATH% !'
if ((& .\stream.ps1 title $literal) -cne "ENSOWA Streaming - $literal") { throw 'Title expansion' }
$blocked = $false
try { & .\stream.ps1 title ("one"+[char]10+"two") } catch { $blocked = $true }
if (!$blocked) { throw 'Multiline title accepted' }

$env:COMPOSE_DISABLE_ENV_FILE = '1'
$env:RELAY_ACTION = 'check'
$engine = @()
if ($env:OS -eq 'Windows_NT') { $engine = @('--host','npipe:////./pipe/dockerDesktopLinuxEngine') }
elseif ($env:GITHUB_ACTIONS -ne 'true') { throw 'Use Docker Desktop on Windows or the isolated CI job.' }
docker @engine compose -p ensowa-stream -f compose.yaml --profile manual config -q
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
export CUSTOM1_ENABLED=1 CUSTOM1_URL=rtmps://video.example.org/live/
if perl /tmp/relay.pl check; then exit 73; fi
printf 'CUSTOM1_KEY=dummy\n' >>/run/keys
perl /tmp/relay.pl check
test "$(grep -c exec_push /tmp/relay.conf)" = 4
for url in 'rtmp://video.example.org/live/' 'rtmps://127.0.0.1/live/' 'rtmps://replace.invalid/live/' 'rtmps://user@video.example.org/live/' 'rtmps://video.example.org/app/?token=demo'; do
    if CUSTOM1_URL="$url" perl /tmp/relay.pl check; then exit 74; fi
done
export CUSTOM1_ENABLED=0
# Keep input and worker supervision real. Discard media locally instead of publishing.
sed -i 's|/relay\.pl|/tmp/relay.pl|g; s|/gate\.pl|/tmp/gate.pl|g; /protocol_whitelist/,/fileno(.*dest/d' /tmp/relay.pl
sed -i 's|-c copy -f flv),|-c copy -f flv -y /dev/null);|' /tmp/relay.pl
perl -c /tmp/relay.pl
sed -i 's|/relay\.pl|/tmp/relay.pl|g' /tmp/nginx.conf
perl /tmp/relay.pl start &
sleep 1
for cycle in 1 2; do
echo "Broadcast $cycle"
ffmpeg -loglevel error -nostdin -re -f lavfi -i testsrc2=size=160x90:rate=15 -f lavfi -i sine -t 9 -c:v libx264 -preset ultrafast -g 15 -c:a aac -f flv rtmp://127.0.0.1:1935/live/master &
publisher=$!
sleep 7
count_ffmpeg() { grep -h '^ffmpeg$' /proc/[0-9]*/comm 2>/dev/null | wc -l; }
perl /tmp/relay.pl logs
echo "Publisher plus workers: $(count_ffmpeg)"
test "$(count_ffmpeg)" = 4
perl /tmp/relay.pl dashboard
test "$(perl /tmp/relay.pl dashboard | grep -Ec 'sending +[0-9]+\.[0-9]+')" = 3
wait "$publisher"
sleep 2
perl /tmp/relay.pl dashboard | grep -E '^Session idle [1-9][0-9]*$'
test "$(perl /tmp/relay.pl dashboard | grep -Ec 'idle +- [0-9]+\.[0-9]+ 0$')" = 3
perl /tmp/relay.pl logs
echo "Remaining FFmpeg: $(count_ffmpeg)"
test "$(count_ffmpeg)" = 0
test ! -e /tmp/stream.owner
test "$(perl /tmp/relay.pl dashboard | grep -Ec '^(youtube|telegram|twitch) +idle ')" = 3
for target in youtube telegram twitch; do
    test "$(grep -c " $target worker " /tmp/stream.events)" = "$cycle"
    test "$(grep -c " $target stopped " /tmp/stream.events)" = "$cycle"
done
test "$(grep -c ' relay ended ' /tmp/stream.events)" = "$cycle"
done
touch /tmp/stream.owner
sleep 3 &
echo "$! 1 3.5000 3.4000 1" >/tmp/youtube.progress
perl /tmp/relay.pl dashboard | grep -E '^youtube +stalled +- 3.40 1$'
rm /tmp/stream.owner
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
$script | docker @engine run --rm -i --pull never --network none --read-only --user 33:33 --cap-drop ALL --security-opt no-new-privileges --log-driver none --ulimit core=0 --tmpfs /tmp:mode=1777 --tmpfs /run:mode=1777 --tmpfs /var/log/nginx:uid=33,gid=33,mode=0700 --entrypoint /bin/sh $Image -s
if ($LASTEXITCODE) { throw 'Offline fixtures failed' }
