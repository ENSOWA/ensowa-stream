# ENSOWA Stream

**Send one OBS stream to YouTube, Telegram and Twitch from your own PC.** Start and stop in OBS. Keep the routing rules, keys and diagnostics on your machine.

🟢 **Live playback verified on three platforms** · 🔵 **One Docker service** · 🟣 **No OBS multistream plugin** · [MIT](LICENSE)

## 🟢 Why use a local relay?

A plugin can be simpler to install. This setup is useful when you want to update OBS independently, recover one failed output at a time and troubleshoot outside the game.

| When you need to… | What the relay does |
| --- | --- |
| Keep the game responsive | OBS encodes H.264 and AAC once. FFmpeg copies the encoded packets for each output. The relay runs no additional video encoders. |
| Update OBS | The integration uses a standard local RTMP connection. There is no multistream plugin to rebuild or match to the new OBS version. |
| Recover a failed destination | NGINX retries an exited worker after **5 seconds** while the publisher is active. A stalled connection can take longer to fail. |
| Keep control of delivery | Your PC sends each RTMPS output directly. No hosted relay, subscription or additional server is required. |

### Live measurements

**One input at 7.42 Mbps → three outputs at 21.98 Mbps combined.** The relay used 2.96 times the incoming bandwidth on this PC.

| Docker relay | Average | Observed range |
| --- | ---: | ---: |
| CPU | **10.68%** | 8.51–12.57% |
| Memory | **131.1 MiB** | 130.7–131.5 MiB |

We sampled Docker ten times over **22.54 seconds** during a live broadcast. Three FFmpeg workers and three established connections to port 443 were present at both endpoints. No worker failures appeared in the event log during this window.

> [!IMPORTANT]
> **Budget upload first.** Add the video and audio bitrates, then multiply by the number of destinations. At 6 Mbps video and 160 kbps audio, three outputs need **18.48 Mbps** before protocol overhead. Leave spare capacity. Every destination receives the same encoded settings.

<details>
<summary>Measurement method and limits</summary>

- **Traffic** — The container’s eth0 counters increased by 20,892,985 bytes received and 61,929,122 bytes sent over 22.536 seconds. Multiply bytes by 8 and divide by seconds and 1,000,000 for Mbps. This includes network overhead.
- **Reliability** — The interface error and drop counters did not increase. Check OBS Stats separately for dropped frames, encoding lag and rendering lag.
- **Scope** — CPU and memory cover the relay container only. These samples cannot establish a speed advantage over a plugin, game FPS impact, or viewer delay.
- **Playback** — In a separate 19 min 03 s broadcast, the operator confirmed synchronized audio and video on all three platforms. After a shutdown fix, two offline broadcasts each ended with zero remaining FFmpeg processes.

</details>

## 🔵 Configure OBS and add destinations

### Find the right control

| I want to… | Go here | What to change |
| --- | --- | --- |
| 🎮 Add a game, camera or microphone | [OBS sources](#connect-obs-once) | **Sources → +** in the scene. All outputs get the same mix. |
| 📡 Add or remove a platform | [Destinations](#change-a-destination) | Use `enable` or `disable` and the platform name. |
| 🔑 Enter or rotate a key | [Credentials](#credentials) | Edit only `.local/private/.env` while stopped. |
| ⚙️ Change a server address | [Local routing](#local-routing) | Edit `compose.local.yaml`. Keep keys out of URLs. |
| ▶️ Start the service or check readiness | [Command reference](#command-reference) | Run the launcher or use PowerShell. |
| 📊 Check activity and errors | [Logs and metrics](#logs-and-metrics) | Read sanitized events and Docker counters. |
| 📝 Set titles, audience or latency | [Stream information](#stream-information) | Format a title locally. Apply it in each platform dashboard. |

**First installation?** Start below. **Already configured?** Go to [daily operation](#daily-operation).

### First setup on Windows

Use Docker Desktop with Linux containers, Compose v2 and PowerShell 5.1 or later. Run commands from the project folder. The scripts use the local Docker Desktop Linux pipe.

1. Open PowerShell in the checkout. On a new PC, [build the image](#build-or-reuse) first. If you already have the tested S07 image, run `.\offline.ps1`.
2. Create the files below once. **Skip any file that already exists.** The commands refuse to overwrite files.

```powershell
Set-Location D:\DOJO\ensowa-stream
New-Item -ItemType Directory -Force .local\private, .local\trust | Out-Null
[IO.File]::Copy("$PWD\.env.example", "$PWD\.local\private\.env", $false)
[IO.File]::Copy("$PWD\compose.yaml", "$PWD\compose.local.yaml", $false)
```

3. In a private editor, enter keys only in `.local/private/.env`. Keep [the template](.env.example) empty. Save as UTF-8 without BOM. Close the editor before screen capture.
4. Edit only `compose.local.yaml` for routing. Use the image tag you tested. Replace the entire Telegram URL value with the assigned **keyless** server or disable Telegram. Keep the quotes and trailing slash.
5. Save the verified CA bundle as `.local/trust/cacert.pem`. [Check its digest](#verify-trust). Run `.\stream.ps1 check` before starting the service.

| Destination | Template | Private field | Server or setup action |
| --- | --- | --- | --- |
| 🔴 YouTube | On | `YOUTUBE_KEY` | Use the YouTube Studio key. Default server is `rtmps://a.rtmps.youtube.com/live2/`. |
| 🔵 Telegram | On | `TELEGRAM_KEY` | Use the current event key. Set `TELEGRAM_URL` to the assigned `rtmps://<label>.rtmp.t.me/s/` address. |
| 🟣 Twitch | Off | `TWITCH_KEY` | In Creator Dashboard open **Settings → Stream**. Copy the primary key. The server is already configured. |

> [!WARNING]
> Never put a platform key in a URL, YAML file, command or screenshot. Twitch can go live immediately. Check each audience before you start.

### Change a destination

Stop streaming in OBS and close the provider events. Stop the relay before editing files. For example, to add Twitch after initial setup, enter its key in the private file while the service is stopped.

```powershell
.\stream.ps1 stop
# Save the private key in your editor before continuing.
.\stream.ps1 enable twitch
.\stream.ps1 check
# Continue only after the check passes.
.\stream.ps1 start
```

Use `disable twitch` to turn it off. The same commands accept `youtube` and `telegram`. Keep at least one output enabled. The CLI changes only the local YAML flag. **A fourth platform requires code changes** described in [engineering notes](#engineering-notes).

### Connect OBS once

In **Settings → Stream**, choose **Custom**. Use a separate OBS profile if you want to keep your previous service.

| Setting | Value |
| --- | --- |
| Server | `rtmp://127.0.0.1:19350/live` |
| Stream key | `master` (local stream name) |
| Authentication | Off |
| Video and audio | H.264 and AAC |

To add a **source** such as a game, camera or microphone, add it to the OBS scene. Every enabled destination receives that scene. The relay accepts one publisher at a time.

## Daily operation

1. Start Docker Desktop. Double-click **Start.cmd** once. Check readiness with `.\stream.ps1 status`.
2. Prepare the events and check the audience on every enabled platform. Use a game scene that cannot show credentials. Set titles in each dashboard.
3. Click **Start Streaming** in OBS. Check viewer playback and audio sync on each platform.
4. Click **Stop Streaming** in OBS. End the provider events. Run `.\stream.ps1 logs`. Look for **relay ended** and **stopped** for each enabled destination. The relay stays ready for another broadcast.
5. Use **Stop.cmd** only to shut down the service. If workers remain, stop the service before another broadcast.

## Credentials

Keep one checkout in D:\DOJO\ensowa-stream. Use Git branches for versions and renames. Keep .local and compose.local.yaml out of Git. Do not run git clean -x or switch branches while the relay runs. Stop the relay before changing code.

Keep inputs out of Git, synced folders, editor history and backups. Restrict access to the operator and required Docker processes. Keep files unchanged while running. Docker administrators and trusted container code can access mounts.

| File relative to checkout | Purpose |
| --- | --- |
| `./.local/private/.env` | Human-managed key file mounted read-only at `/run/keys` |
| `./.local/trust/cacert.pem` | Reviewed public Mozilla CA bundle mounted read-only |

Use a private editor to fill the private file from [the empty example](.env.example). Never overwrite an existing file. For S08 migration, manually transfer only the value following `rtmp_playpath=` from each matching preset into the corresponding field below. Keep the original S08 files intact.

```text
YOUTUBE_KEY=
TELEGRAM_KEY=
TWITCH_KEY=
```

Use one assignment per line. Enabled fields require a nonempty value. Leave disabled fields empty. Use printable ASCII without spaces or BOM, LF or CRLF, no comments, duplicate fields or blank lines. Maximum 4096 bytes total and 1024 bytes per generated preset including directive and LF. Matching outer single or double quotes are stripped. Embedded quotes are rejected. Other punctuation, including `:+./=$#`, stays literal.

This file is data. Never source it, paste keys into commands or pass it to Compose as an env file. The worker creates an unlinked tmpfs preset and passes its descriptor path to FFmpeg. Only public flags, URLs and the CA pin belong in Compose. Keep account-specific edits local. Review diffs before staging.

### Local routing

The template supports YOUTUBE_URL, TELEGRAM_URL, TWITCH_URL and matching *_ENABLED environment variables (0 or 1). Compose uses the default after :- when the variable is unset or empty. An explicit local value replaces that placeholder. The CLI writes a literal flag only in the ignored local copy. Keep stream keys in the mounted file. Never export them or use Compose interpolation for secrets. The loopback binding and trusted certificate digest stay fixed.

Before a push, run git status --short and git diff --cached --name-only. Verify that git check-ignore .env .local/private/.env compose.local.yaml lists all three paths. Never force-add local files. If a key is published, stop streaming and revoke or rotate it at the provider immediately.

## Verify trust

Obtain the unchanged [curl Mozilla bundle](https://curl.se/docs/caextract.html) and independently verify its published SHA-256 on a trusted device. Check the local public file from the checkout.

```powershell
(Get-FileHash .\.local\trust\cacert.pem -Algorithm SHA256).Hash.ToLowerInvariant()
```

Require an exact match with the independently approved digest and `CA_SHA256` in Compose. For updates, review the new release and update the public pin while stopped. Never trust a value derived only from the local file. The relay checks the digest and PEM structure. FFmpeg verifies TLS and hostname at connection time. Never disable verification.

## Build or reuse

The default image is `local/streaming-poc:s07`. The read-only release scripts and nginx configuration replace its entrypoint behavior for this project. Start never pulls or builds. To build separately on an approved connected machine, use a fresh tag and keep S07 intact.

```powershell
docker --host npipe:////./pipe/dockerDesktopLinuxEngine build --no-cache -t local/ensowa-stream:1.0.0 .
```

After copying the local YAML, set `image: local/ensowa-stream:1.0.0` in it. Run the configuration check after you prepare the keys and CA bundle. The build uses Debian repositories and needs network access. Review package versions before release. For a fresh build run `.\offline.ps1 -Image local/ensowa-stream:1.0.0`. Builds use the Debian packages available at build time. Retain the tested image for rollback.

## Command reference

Run one command at a time from the project folder. Start Docker Desktop first.

| Command | Effect |
| --- | --- |
| `.\stream.ps1 check` | Validate local files and routing without publishing. This does not authenticate provider keys. |
| `.\stream.ps1 start` | Check and start the service. Same as **Start.cmd**. |
| `.\stream.ps1 status` | Check the local port and admission listener. Verify playback separately. |
| `.\stream.ps1 logs` | Show up to 100 recent events. |
| `.\stream.ps1 title 'Path of Exile'` | Print a prefixed title for manual use. |
| `.\stream.ps1 stop` | Remove the service and project network. Same as **Stop.cmd**. Stop OBS first. |
| `.\stream.ps1 enable twitch` | Enable a destination while the service is stopped. |
| `.\stream.ps1 disable telegram` | Disable a destination while the service is stopped. |

### Logs and metrics

**While live**, these commands only read status. The Docker command shows a single sample and cumulative traffic totals.

```powershell
.\stream.ps1 status
.\stream.ps1 logs | Select-Object -Last 12
docker --host npipe:////./pipe/dockerDesktopLinuxEngine stats --no-stream ensowa-stream-relay-1
```

| Event | Meaning | Next check |
| --- | --- | --- |
| 🟢 `accepted` → `worker` | OBS connected and local workers started. | Confirm audio and video at each destination. |
| 🟠 `failed` → `worker` | A worker exited and restarted. | Check the affected provider and available upload. |
| 🔴 `denied` or `invalid` | A publisher or configuration failed validation. | See [troubleshooting](#troubleshooting). |
| 🔵 `ended` and `stopped` | The publisher disconnected and workers exited. | Check for one stop per enabled destination. |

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

## Stream information

| Setting | Where to set it |
| --- | --- |
| Title | Format it below. Paste it into YouTube Studio, Twitch Stream Manager and the Telegram live event where available. |
| Category, game and tags | Set them in each provider dashboard. OBS sends the same media to all destinations. |
| Audience and event state | Check the provider event before starting OBS. End each event separately. |
| Delay | Check OBS stream delay, then each provider’s latency settings. Measure with a second device. |

```powershell
.\stream.ps1 title 'Playing Path of Exile new ignite flicker build!'
```

**ENSOWA Streaming - Playing Path of Exile new ignite flicker build!**

The formatter prints one local line. Use a single-quoted PowerShell argument for literal text and double any embedded apostrophe. Paste the result into each provider UI. The relay does not create events, change titles, select audiences or end broadcasts. Check YouTube auto-start and auto-stop, Telegram group or channel permissions and Twitch visibility before publishing. Leave Twitch disabled for private rehearsals unless its visibility is explicitly suitable.

Future integration references supplied for review include [YouTube liveBroadcasts.update](https://developers.google.com/youtube/data/reference/rest/v3/liveBroadcasts/update), [Twitch Modify Channel Information](https://dev.twitch.tv/docs/api/reference/channels) and [Telegram phone.editGroupCallTitle (user accounts only)](https://core.telegram.org/method/phone.editGroupCallTitle). No API sign-in is required for local formatting.

For interactive events, review [YouTube Ultra Low latency](https://support.google.com/youtube/answer/7444635) and [Twitch low latency](https://help.twitch.tv/s/article/low-latency-video) in the respective dashboards. Telegram has no guaranteed delay here. Compare a running timecode and synchronized flash and beep in OBS with each viewer on a second device. Record the offset several times under the same network conditions. Lower buffering can increase stalls.

## Engineering notes

### ⏱️ From requirements to v1.0.0

**29 h 08 min 59 s elapsed** from the first requirements discussion to publication. This includes breaks and waiting time. It measures calendar time, not hours of active development.

| Milestone | UTC | Evidence |
| --- | --- | --- |
| Project start and requirements refinement | 2026-12-20 18:22:36 | Initial planning session |
| Local proof of concept | 2026-12-20 21:26:28 | Original Compose and Dockerfile creation times |
| Release repository initialized | 2026-12-21 18:58:54 | [First commit](https://github.com/ENSOWA/ensowa-stream/commit/d87f507) |
| Live acceptance test | 2026-12-21 22:56:48 – 23:15:51 | Three destinations, operator-confirmed audio and video |
| Shutdown refinement | 2026-12-21 23:19:28 | [Worker lifecycle fix](https://github.com/ENSOWA/ensowa-stream/commit/5f7099a) |
| Release published | 2026-12-21 23:31:35 | [GitHub release v1.0.0](https://github.com/ENSOWA/ensowa-stream/releases/tag/v1.0.0) |

The first Git commit came after the prototype. Counting from that commit alone would omit most of the project timeline.


### 🧩 How one stream becomes three

```mermaid
flowchart LR
    OBS["OBS · one encode"] -->|Local RTMP| N["NGINX RTMP"]
    N --> Y["FFmpeg · copy"] -->|RTMPS| YT["YouTube"]
    N --> T["FFmpeg · copy"] -->|RTMPS| TG["Telegram"]
    N --> W["FFmpeg · copy"] -->|RTMPS| TW["Twitch"]
    style OBS fill:#334155,color:#fff
    style N fill:#047857,color:#fff
    style YT fill:#b91c1c,color:#fff
    style TG fill:#0369a1,color:#fff
    style TW fill:#6d28d9,color:#fff
```

| Pattern | Implementation | Why it matters |
| --- | --- | --- |
| Fan-out | [NGINX](nginx.conf) routes one input to independent [workers](relay.pl). | A worker can restart without restarting OBS. The host and uplink remain shared points of failure. |
| Admission control | [The guard](gate.pl) uses an exclusive lease for the publisher named `master`. | A second sender cannot replace the active stream. The name is public. Use a trusted PC. |
| Least privilege | [Compose](compose.yaml) binds the host port to loopback, drops capabilities and mounts inputs read-only. | Secrets stay outside the image. Docker administrators can still access mounted files. |
| Data minimization | FFmpeg receives a descriptor for an unlinked preset. The [CLI](stream.ps1) displays only approved event fields. | Stream keys stay out of FFmpeg arguments and routine logs. |
| Regression testing | [The offline suite](offline.ps1) runs synthetic video and audio inside a network-isolated container. | A developer can check routing and shutdown without credentials or a public broadcast. |

### 🧪 What the live test taught us

We started with a local proof of concept, tested individual output failures and then checked real playback with a human operator. During the first three-platform run, OBS disconnected and the outbound connections closed, but three FFmpeg readers remained alive. Connection counts alone missed the defect.

We disabled idle RTMP readers and added a bounded wait for worker shutdown. The regression test starts and stops two broadcasts on the same relay. Each cycle checks for three worker starts, three stops, release of the publisher lease and zero remaining FFmpeg processes. Local discard outputs replace the provider connections. A live check of the fix is still pending.

### Where the logic lives

| Task | Files and entry points |
| --- | --- |
| Routing and key validation | [Compose defaults](compose.yaml), [empty key template](.env.example), [relay.pl](relay.pl) — `@targets`, `read_keys`, `%allowed` and generated `exec_push` lines |
| CLI commands and title prefix | [stream.ps1](stream.ps1) — `ValidateSet`, the `title` handler and `switch ($Action)` |
| Diagnostics | [relay.pl](relay.pl) — `event` and `logs`. [stream.ps1](stream.ps1) filters output a second time. |
| Publisher admission and release | [nginx.conf](nginx.conf) — callbacks. [gate.pl](gate.pl) — publisher lease. |

### Extend the relay

For a new provider, start a feature branch. Add an empty key field to the template, a disabled routing flag and a keyless URL to Compose. Update the target list, key parser, exact TLS host and path rules, event filters and CLI validation. Extend the offline fixtures before testing provider playback. Never accept arbitrary destinations from a stream name.

## 🟣 License and attribution

[ENSOWA](https://github.com/ENSOWA) develops [ENSOWA Stream](https://github.com/ENSOWA/ensowa-stream). The original project code and documentation use the [MIT License](LICENSE). Keep the copyright and permission notices in copies or substantial portions of the software.

For a README credit, use **Based on [ENSOWA Stream by ENSOWA](https://github.com/ENSOWA/ensowa-stream).**

OBS, Docker, NGINX, the RTMP module, FFmpeg and other dependencies retain their own licenses.
