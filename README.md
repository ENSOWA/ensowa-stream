# ENSOWA Stream

One OBS encode, one local input, independent RTMPS outputs. Start the relay once. OBS controls when forwarding begins and ends. You control event visibility and publication in each provider dashboard.

```text
OBS  H.264 + AAC  ->  127.0.0.1:19350/live  ->  nginx-rtmp + publisher guard
                                                |-- FFmpeg -> YouTube
                                                |-- FFmpeg -> Telegram
                                                |-- FFmpeg -> Twitch (optional)
```

The guard admits one publisher named `master`. Each enabled output copies the same video and audio without transcoding. Nginx retries an exited worker independently after five seconds while publishing continues. A stalled connection can take longer to fail. The container runs as 33:33 with a read-only root, dropped capabilities and no automatic restart. Local clients can use the public stream name. Use a trusted workstation and an exclusive Docker project network.

## Daily operation

1. Start Docker Desktop. Double-click **Start.cmd** once. Check readiness with `.\stream.ps1 status`.
2. Prepare the events and check the audience on every enabled platform. Use a game scene that cannot show credentials. Set titles in each dashboard.
3. Click **Start Streaming** in OBS. Check viewer playback and audio sync on each platform.
4. Click **Stop Streaming** in OBS. End the provider events. Run `.\stream.ps1 logs`. Look for **relay ended** and **stopped** for each enabled destination. The relay stays ready for another broadcast.
5. Use **Stop.cmd** only to shut down the service. If workers remain, stop the service before another broadcast.

## Quick start on Windows

Use Docker Desktop in Linux container mode with Compose v2, PowerShell 5.1 or later and permission to run the reviewed scripts. The CLI targets the local Docker Desktop Linux pipe. Use a trusted local `local/streaming-poc:s07` image or follow the build section. Run PowerShell from the project folder. On a new PC, follow **Build or reuse** first.

```powershell
Set-Location D:\DOJO\ensowa-stream
.\offline.ps1
```

Run the offline suite **before customization** with S07 present. It checks titles, Compose defaults, public Perl syntax, synthetic input, generated routing and duplicate rejection. The fixture uses a dummy PEM and no host mounts, network or published ports. It also starts a synthetic publisher and three FFmpeg readers with local discard outputs. It runs two broadcasts on the same relay and checks the lease, each worker stop event and the process count after each stop. It cannot validate a real certificate or provider.

1. Copy compose.yaml to compose.local.yaml once. Never overwrite existing settings. The CLI selects the local file automatically. Prepare the two ignored files and edit the local YAML only. The Telegram placeholder deliberately blocks startup.
2. Run `.\stream.ps1 check`. Confirm the provider events and privacy settings. Complete any S08 cutover before starting.
3. Double-click **Start.cmd** or run `.\stream.ps1 start`, then `.\stream.ps1 status`.
4. In a separate OBS profile select **Custom**, server `rtmp://127.0.0.1:19350/live`, stream key `master`, authentication off. Use H.264 video and AAC audio. Keep provider keys out of OBS.
5. Start OBS streaming with a synthetic scene and tone. Check audio and video in each intended preview. Stop OBS immediately if visibility or routing is wrong. End provider events separately.

## Local inputs and migration

Keep one checkout in D:\DOJO\ensowa-stream. Use Git branches for versions and renames. Keep .local and compose.local.yaml out of Git. Do not run git clean -x or switch branches while the relay runs. Stop the relay before changing code.

Keep inputs out of Git, synced folders, editor history and backups. Restrict access to the operator and required Docker processes. Keep files unchanged while running. Docker administrators and trusted container code can access mounts.

| File relative to checkout | Purpose |
| --- | --- |
| `./.local/private/.env` | Human-managed key file mounted read-only at `/run/keys` |
| `./.local/trust/cacert.pem` | Reviewed public Mozilla CA bundle mounted read-only |

Use a private editor to create the external file from [the empty example](.env.example). Never overwrite an existing file. For S08 migration, manually transfer only the value following `rtmp_playpath=` from each matching preset into the corresponding field below. Keep the original S08 files intact.

```text
YOUTUBE_KEY=
TELEGRAM_KEY=
TWITCH_KEY=
```

Use one assignment per line. Enabled fields require a nonempty value. Leave disabled fields empty. Use printable ASCII without spaces or BOM, LF or CRLF, no comments, duplicate fields or blank lines. Maximum 4096 bytes total and 1024 bytes per generated preset including directive and LF. Matching outer single or double quotes are stripped. Embedded quotes are rejected. Other punctuation, including `:+./=$#`, stays literal.

This file is data. Never source it, paste keys into commands or pass it to Compose as an env file. The worker creates an unlinked tmpfs preset and passes its descriptor path to FFmpeg. Only public flags, URLs and the CA pin belong in Compose. Keep account-specific edits local. Review diffs before staging.

### First setup

1. In the project folder, create the folders .local/private and .local/trust. Copy .env.example to .local/private/.env only if the destination does not exist. Keep the example empty.
2. Enter the YouTube Studio stream key, Telegram event key and Twitch Creator Dashboard primary stream key in the matching fields of the private file. Leave unused fields empty. Save as UTF-8 without BOM. Close the editor before screen capture.
3. Copy compose.yaml to compose.local.yaml once. Keep an existing local file. In the local copy replace the entire TELEGRAM_URL value with the keyless server from Telegram. Keep the quotes and trailing slash.
4. Verify the CA bundle below. To add Twitch, run .\stream.ps1 enable twitch while the release is stopped. Check the audience before starting OBS. Twitch can publish immediately.

### Local settings in compose.local.yaml

The template supports YOUTUBE_URL, TELEGRAM_URL, TWITCH_URL and matching *_ENABLED environment variables (0 or 1). Compose uses the default after :- when the variable is unset or empty. An explicit local value replaces that placeholder. The CLI writes a literal flag only in the ignored local copy. Keep stream keys in the mounted file. Never export them or use Compose interpolation for secrets. The loopback binding and trusted certificate digest stay fixed.

Before a push, run git status --short and git diff --cached --name-only. Verify that git check-ignore .env .local/private/.env compose.local.yaml lists all three paths. Never force-add local files. If a key is published, stop streaming and revoke or rotate it at the provider immediately.

| Destination | Default | Keyless server |
| --- | --- | --- |
| YouTube | On | `rtmps://a.rtmps.youtube.com/live2/` (also accepts the b host) |
| Telegram | On | Replace `rtmps://replace.invalid/s/` with the assigned server matching `rtmps://<label>.rtmp.t.me/s/` or disable it |
| Twitch | Off | `rtmps://ingest.global-contribute.live-video.net/app/` |

Use the official S08 keyless server where applicable. Keep the trailing slash. Only optional port 443 is supported. Never append a key, query or fragment. At least one destination must be enabled. If a provider gives a different shape, stop and review compatibility.

### Verify trust

Obtain the unchanged [curl Mozilla bundle](https://curl.se/docs/caextract.html) and independently verify its published SHA-256 on a trusted device. Check the local public file from the checkout.

```powershell
(Get-FileHash .\.local\trust\cacert.pem -Algorithm SHA256).Hash.ToLowerInvariant()
```

Require an exact match with the independently approved digest and `CA_SHA256` in Compose. For updates, review the new release and update the public pin while stopped. Never trust a value derived only from the local file. The relay checks the digest and PEM structure. FFmpeg verifies TLS and hostname at connection time. Never disable verification.

## Build or reuse

The default image is S07. The read-only release scripts and nginx configuration replace its entrypoint behavior for this project. Start never pulls or builds. To build separately on an approved connected machine, use a fresh tag and keep S07 intact.

```powershell
docker --host npipe:////./pipe/dockerDesktopLinuxEngine build --no-cache -t local/ensowa-stream:1.0.0 .
```

Set `image: local/ensowa-stream:1.0.0` in compose.local.yaml and run check. The build uses Debian repositories and needs network access. Review package versions before release. For a fresh build run `.\offline.ps1 -Image local/ensowa-stream:1.0.0`. Builds use the Debian packages available at build time. Retain the tested image for rollback.

## Operate

```powershell
.\stream.ps1 check
.\stream.ps1 start
.\stream.ps1 status
.\stream.ps1 logs
# Stop OBS output first
.\stream.ps1 stop
# Examples while stopped
.\stream.ps1 enable twitch
.\stream.ps1 disable twitch
.\stream.ps1 disable telegram
.\stream.ps1 enable telegram
```

Check mounts real inputs in a temporary container without publishing ports. Start checks first and verifies the Docker mapping and admission listener. Status checks readiness only. Stop removes the release project containers and project network. **Stop.cmd** does the same. For normal pauses, stop OBS only. For changes, stop the relay, edit, check and start again. Enable and disable rewrite the corresponding flag in the ignored local Compose file.

### Cutover and rollback

S08 and this release share port 19350. Never run both on that port. Stop OBS and close the old provider events. After explicit cutover approval, use the original S08 operator procedure to bring down only `ensowa-stream-s08`. Confirm no listener remains.

```powershell
Get-NetTCPConnection -State Listen -LocalPort 19350 -ErrorAction SilentlyContinue
```

If occupied, identify the owner before proceeding. Never terminate an unknown listener. Start the new project and verify private playback. To roll back, stop OBS, close the events, run `.\stream.ps1 stop`, verify the port is free and leave the release down. Restore S08 only through its separate approved preflight and activation. Neither launcher starts S08.

### Troubleshooting

The last 100 events live in container tmpfs and disappear on teardown. Read them before stopping. Each line contains UTC time, destination or relay, state and elapsed seconds (zero when inapplicable). Docker logging is disabled. Avoid raw inspection, process arguments and configuration dumps.

| Symptom | Action |
| --- | --- |
| Check fails | Verify Docker, image, mount access, CA pin, key file grammar, flags and Telegram placeholder. A failed temporary check leaves no persistent event log. |
| Stopped or admission missing | Confirm Docker Desktop is ready and the port is available. Check then start. |
| Repeated denied events | Verify the public name and stop duplicate senders. A missed disconnect can leave a stale lease. Stop OBS, take the project down and start fresh. |
| Worker failed or invalid | Check official endpoint, current event, key, public trust and common codec settings. Stop before correcting inputs. |
| Accepted or worker but no playback | These events describe local activity. Check each dashboard, viewer playback, audio, bandwidth and privacy. |

## Titles, events and delay

```powershell
.\stream.ps1 title 'Playing Path of Exile new ignite flicker build!'
```

**ENSOWA Streaming - Playing Path of Exile new ignite flicker build!**

The formatter prints one local line. Use a single-quoted PowerShell argument for literal text and double any embedded apostrophe. Paste the result into each provider UI. The relay does not create events, change titles, select audiences or end broadcasts. Check YouTube auto-start and auto-stop, Telegram group or channel permissions and Twitch visibility before publishing. Leave Twitch disabled for private rehearsals unless its visibility is explicitly suitable.

Future integration references supplied for review include [YouTube liveBroadcasts.update](https://developers.google.com/youtube/data/reference/rest/v3/liveBroadcasts/update), [Twitch Modify Channel Information](https://dev.twitch.tv/docs/api/reference/channels) and [Telegram phone.editGroupCallTitle (user accounts only)](https://core.telegram.org/method/phone.editGroupCallTitle). No API sign-in is required for local formatting.

For interactive events, review [YouTube Ultra Low latency](https://support.google.com/youtube/answer/7444635) and [Twitch low latency](https://help.twitch.tv/s/article/low-latency-video) in the respective dashboards. Telegram has no guaranteed delay here. Compare a running timecode and synchronized flash and beep in OBS with each viewer on a second device. Record the offset several times under the same network conditions. Lower buffering can increase stalls.

Budget roughly **3× the combined video and audio bitrate** for three active outputs, plus protocol overhead and spare capacity. At 6 Mbps video and 160 kbps audio, allow more than 18.48 Mbps sustained upload. All destinations receive the same encoded settings.
