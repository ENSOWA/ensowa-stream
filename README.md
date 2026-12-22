# ENSOWA Stream

**Stream from OBS to YouTube, Telegram and Twitch at the same time.** Your PC encodes the scene once. A single Docker service sends a copy to each destination. No OBS multistream plugin or hosted relay is required.

[Set up](#setup) · [Add a destination](#destinations) · [Dashboard](#dashboard) · [Commands](#commands) · [Engineering Highlights](#engineering-highlights)

| 🟢 Live playback | 🔵 Measured traffic | 🟣 Relay resources |
| --- | --- | --- |
| Audio and video in sync on three platforms | 7.42 Mbps in → 21.98 Mbps out | 10.68% CPU · 131.1 MiB memory |

These are observations on one PC. **Allow enough upload for each copy.** At 6 Mbps video and 160 kbps audio, three outputs need 18.48 Mbps plus overhead and spare capacity.

**Maintenance mode · v1.3.0** — Security fixes, compatibility and regressions take priority. [Monitor inside OBS](#dashboard) · [Stream Composer](#stream-composer)

## Setup

**Already configured?** Start Docker Desktop, double-click **[Start.cmd](Start.cmd)** and use **Start Streaming** and **Stop Streaming** in OBS. End each provider event separately. The relay stays ready until you run **[Stop.cmd](Stop.cmd)**.

> [!WARNING]
> Check the audience on each platform before starting. Twitch can go live immediately. Close your key editor and use a scene that cannot show credentials.

| I want to… | Where to go |
| --- | --- |
| 🎮 Add a game, camera or microphone | **OBS → Sources → +**. Every output receives this scene. |
| 🔑 Change a stream key | Edit `.local/private/.env` while the service is stopped. |
| 📡 Add a platform | [Destinations](#destinations) · edit `compose.local.yaml` |
| 📊 Check output health | [Dashboard](#dashboard) · [logs and commands](#commands) |
| 📝 Set titles and audience | [Stream information](#stream-information) |

<details>
<summary><strong>First installation on Windows</strong> — expand for setup and verification</summary>

Use Docker Desktop with Linux containers, Compose v2 and PowerShell 5.1 or later. Open PowerShell in the project folder. Use one checkout. The example path is `D:\DOJO\ensowa-stream`.

1. Build and test the image. The build downloads Debian packages. The test uses synthetic audio and video without host mounts or external connections.

```powershell
docker --host npipe:////./pipe/dockerDesktopLinuxEngine build -t local/ensowa-stream:1.3.0 .
.\offline.ps1 -Image local/ensowa-stream:1.3.0
```

2. Create missing local files. The copy operations refuse to overwrite existing files.

```powershell
New-Item -ItemType Directory -Force .local\private, .local\trust | Out-Null
[IO.File]::Copy("$PWD\.env.example", "$PWD\.local\private\.env", $false)
[IO.File]::Copy("$PWD\compose.yaml", "$PWD\compose.local.yaml", $false)
```

3. Set `image: local/ensowa-stream:1.3.0` in `compose.local.yaml`. The template retains the original S07 image for existing installations.
4. Save the [Mozilla CA bundle](https://curl.se/docs/caextract.html) as `.local/trust/cacert.pem`. Compare its SHA-256 with the independently published digest. After verification, set `CA_SHA256` in the local YAML to the approved lowercase digest. Never disable TLS checks.

```powershell
(Get-FileHash .\.local\trust\cacert.pem -Algorithm SHA256).Hash.ToLowerInvariant()
```

5. Configure [destinations](#destinations). In **OBS → Settings → Stream**, select **Custom**. Enter server `rtmp://127.0.0.1:19350/live` and local stream name `master` in the stream key field. Leave authentication off. Use H.264 and AAC.
6. Run `.\stream.ps1 check`. After it passes, run **Start.cmd**. Confirm playback on each intended platform with a safe test scene.

</details>

<details>
<summary><strong>Upgrade from v1.x or roll back</strong></summary>

Stop OBS output, end provider events and read the logs. Run **Stop.cmd** before changing versions. Keep your local files and tested image. Never run `git clean -x` here.

Update the checkout to the selected release. The original keys and routing still work. For custom destinations, add only the required fields below. Test the selected image with `.\offline.ps1` for S07 or use the explicit image command above. Run `.\stream.ps1 check`, then **Start.cmd**. To roll back, stop again, restore the matching local settings and previous tag, check and restart. Remove custom key fields before using v1.0.

</details>

## Destinations

Stop OBS and the service before editing. Put each key on its own line in the private file. **Never put keys in URLs, YAML, OBS, commits or commands.**

| Platform | Default | Private field | Server setup |
| --- | --- | --- | --- |
| 🔴 YouTube | On | `YOUTUBE_KEY` | Use the YouTube Studio key. Server is preset. |
| 🔵 Telegram | On | `TELEGRAM_KEY` | Set `TELEGRAM_URL` to the assigned keyless event server, including the final slash. Otherwise disable Telegram. |
| 🟣 Twitch | Off | `TWITCH_KEY` | Copy the primary key from Creator Dashboard → Settings → Stream. Run `.\stream.ps1 enable twitch`. |
| ⚪ Other RTMPS | Off | `CUSTOM1_KEY` … `CUSTOM4_KEY` | Use a separate slot and key for each provider. |

<details>
<summary><strong>Add an RTMPS destination without changing code</strong></summary>

1. In `compose.local.yaml`, edit the slot under `services → relay → environment`. On older installations add these lines at the same indentation as `TWITCH_URL`. Replace the sample with your provider’s **trusted keyless server**.

```yaml
      CUSTOM1_ENABLED: "0"
      CUSTOM1_URL: "rtmps://ingest.example.org/live/"
```

2. Enter the value for `CUSTOM1_KEY=` in `.local/private/.env`. Never reuse another platform’s key. The server receives this key and your media. Verify the domain yourself.
3. Run these commands in order. Start only after the check passes.

```powershell
.\stream.ps1 enable custom1
.\stream.ps1 check
.\stream.ps1 start
```

Use `disable custom1` while stopped to remove it from routing. Keep at least one destination enabled. Supported custom addresses use RTMPS, a lowercase DNS name, optional port 443 and one application segment ending in a slash. IP literals, user information, queries and fragments are rejected. Some providers require incompatible formats.

</details>

<details>
<summary>Key format and privacy</summary>

Use the [empty template](.env.example). Save as UTF-8 without BOM. Use printable ASCII without spaces, comments, duplicates or blank lines. Matching outer quotes are optional. Leave unused fields empty. Limit the file to 4,096 bytes and each generated preset to 1,024 bytes including its directive and line ending.

Git ignores `.local/` and `compose.local.yaml`. Never force-add them, export secrets, source the file or pass it as a Compose environment file. Docker administrators can read mounted files. Rotate any exposed key immediately.

</details>

## Dashboard

### Monitor inside OBS

1. Start the relay. Double-click **[Dashboard.cmd](Dashboard.cmd)** and leave it running. It generates a local page every two seconds.
2. In OBS, open **Docks → Custom Browser Docks**. Name it **ENSOWA Stream**.
3. Enter the file URL for your checkout, for example `file:///D:/DOJO/ensowa-stream/ensowa-dock.html`. Select **Apply** and position the panel. Use a dock, not a scene source.

The dock uses OBS's built-in browser. It opens no ports. Restart Dashboard.cmd and refresh the dock once after upgrading. **STALE** hides old readings after ten seconds without updates. If your OBS build blocks local pages, use the console. Keep browser security settings enabled.

```text
ENSOWA / LIVE  00:03:12
Destination  State         Mbps      Avg   Retries
youtube      sending       6.31     6.20         0
telegram     stalled          -     6.10         1
twitch       sending       6.23     6.19         0
```

**Avg** covers the current worker. **Retries** counts worker restarts since OBS connected. On disconnect, the dashboard retains the duration, averages and retry counts until the next broadcast or relay restart. Idle confirms local inactivity. Check the platform to confirm an event has ended.

Run `.\stream.ps1 dashboard` for one snapshot or `.\stream.ps1 dashboard watch` to run the monitor. **Ctrl+C** closes the monitor and leaves the relay running.

Synthetic example. **Sending** means FFmpeg output bytes increased. Mbps estimates local media output before network overhead. Check the provider dashboard to confirm delivery.

| State | What to do |
| --- | --- |
| 🟢 sending | Check playback and audio sync. |
| 🔵 idle / stopping | Normal before or after OBS streaming. |
| 🟡 waiting / starting | A publisher is present. Check logs if the worker does not start. |
| 🟠 stalled | No output progress for more than five seconds. Check the provider and available upload. |

## Stream Composer

**Choose a template → enter a topic → review → copy and paste.** No account access, OAuth, or external service is needed.

1. Open the [OBS dock](#dashboard). Choose **Gaming**, **Coding**, **Chatting** or **Default**.
2. Enter a game or category and a topic. Example output — **ENSOWA Stream - Path of Exile 2 | Testing Ignite Flicker**.
3. Expand **Edit template** to change the description pattern. **Save locally** keeps this template in this browser if storage is available. **Restore original** loads the Markdown file bundled at startup.
4. Edit the title or description directly. Manual edits stay in place when switching templates. **Regenerate both** replaces them. The counters show title length and description size in UTF-8 bytes.
5. Select **Copy title**, **Copy description** or **Copy both**. If copying is blocked, press **Ctrl+C** on the selected text. Paste in the platform dashboard and check the audience before publishing.

The status panel refreshes separately. Unsaved drafts last until you reload or close the dock. Keep passwords and stream keys out of all fields.

<details>
<summary>Optional game detection and template customization</summary>

- Between broadcasts, open **OBS → Tools → Scripts → +**. Load [obs/metadata.lua](obs/metadata.lua). Select the source name, initially `GAME`. Use Game Capture with **Capture specific window**.
- The script checks the configured executable of a visible source. It exports only a preset ID to the ignored `obs/detected.txt`. Unknown apps export nothing. This identifies the selected capture target, not the currently running process. The default maps `PathOfExile.exe` to `poe2`. The dock suggests a new game when a draft already exists.
- To customize, copy [profile.example.json](profile.example.json) to `.local/profile.json`. Use public values only. Add a lowercase executable mapping in the Lua preset table and a matching ID under `games` in the profile. Put public channel URLs under `links`.
- Edit [templates](templates) or add a lowercase Markdown filename such as `challenge.md`. Use `{{brand}}`, `{{game}}`, `{{topic}}`, `{{links}}` and `{{hashtags}}`. The result is plain text. Restart Dashboard.cmd and refresh the dock. For saved overrides, restore the original to see disk changes.
- To disable detection, remove the script from OBS. Manual composition works without Lua. The [legacy CLI](titles.md) remains optional and separate.

</details>

## Commands

Run one command at a time from the project folder. Start Docker Desktop first.

| Command | Effect |
| --- | --- |
| `.\stream.ps1 doctor` | Check Docker, Compose and the running relay. No stream starts. |
| `.\stream.ps1 check` | Validate local files and routing without publishing. This does not authenticate provider keys. |
| `.\stream.ps1 start` | Check and start the service. Same as **Start.cmd**. |
| `.\stream.ps1 status` | Check the local port and admission listener. Verify playback separately. |
| `.\stream.ps1 logs` | Show up to 100 recent events. |
| `.\stream.ps1 title 'Path of Exile'` | Print a prefixed title for manual use. |
| `.\stream.ps1 stop` | Remove the service and project network. Same as **Stop.cmd**. Stop OBS first. |
| `.\stream.ps1 enable twitch` | Enable a destination while the service is stopped. |
| `.\stream.ps1 disable telegram` | Disable a destination while the service is stopped. |

<details>
<summary>Logs, recovery and troubleshooting</summary>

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

### Troubleshooting

The last 100 events live in container tmpfs and disappear on teardown. Read them before stopping. Each line contains UTC time, destination or relay, state and elapsed seconds (zero when inapplicable). Docker logging is disabled. Avoid raw inspection, process arguments and configuration dumps.

| Symptom | Action |
| --- | --- |
| Check fails | Verify Docker, image, mount access, CA pin, key file grammar, flags and Telegram placeholder. A failed temporary check leaves no persistent event log. |
| Stopped or admission missing | Confirm Docker Desktop is ready and the port is available. Check then start. |
| Repeated denied events | Verify the public name and stop duplicate senders. A missed disconnect can leave a stale lease. Stop OBS, take the project down and start fresh. |
| Worker failed or invalid | Check official endpoint, current event, key, public trust and common codec settings. Stop before correcting inputs. |
| Accepted or worker but no playback | These events describe local activity. Check each dashboard, viewer playback, audio, bandwidth and privacy. |

</details>

## Stream information

`.\stream.ps1 title 'Playing Path of Exile'` prints **ENSOWA Streaming - Playing Path of Exile**. Paste the result into each provider dashboard. Set categories, audiences and event timing there. For optional API updates, see [One title for multiple platforms](titles.md). Preview first. Separate user authorization is required. The local relay works without API access.

<details>
<summary>Measure and reduce viewer delay</summary>

For interactive events, review [YouTube Ultra Low latency](https://support.google.com/youtube/answer/7444635) and [Twitch low latency](https://help.twitch.tv/s/article/low-latency-video) in the respective dashboards. Telegram has no guaranteed delay here. Compare a running timecode and synchronized flash and beep in OBS with each viewer on a second device. Record the offset several times under the same network conditions. Lower buffering can increase stalls.

</details>

## Engineering Highlights

**v1.3** — The local composer stays open while a separate status frame refreshes. Preset IDs cross the boundary. Window titles and platform credentials stay out of the composer. Browser tests cover manual edits, templates and clipboard fallback. Lua tests use synthetic OBS settings.

**v1.2 lesson** — During a live v1.1 check, all three outputs stopped after 183 seconds. OBS reconnected eight seconds later. A snapshot missed the idle interval. We added a last-session summary for the idle period and kept the event log for earlier transitions. Offline tests now exercise two broadcasts separated by two seconds, check for zero remaining workers and simulate stalled telemetry. Title tests use mock APIs.

**ENSOWA_FDE_SKILL** guided the work from risk checks and a local prototype to a human playback test. **Codex** coordinated implementation and review. **Dot** ran isolated experiments with synthetic credentials and checked recovery. The operator verified synchronized playback on YouTube, Telegram and Twitch.

**The key lesson came after Stop.** Network connections closed but three FFmpeg processes survived. We changed reader shutdown and added a two-broadcast test that checks the publisher lease, individual stop events and zero remaining readers.

<details>
<summary>Architecture, design choices and source map</summary>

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

### Where the logic lives

| Task | Files and entry points |
| --- | --- |
| Routing and key validation | [Compose defaults](compose.yaml), [empty key template](.env.example), [relay.pl](relay.pl) - `@targets`, `read_keys`, `%allowed` and generated `exec_push` lines |
| CLI commands and title prefix | [stream.ps1](stream.ps1) - `ValidateSet`, the `title` handler and `switch ($Action)` |
| Diagnostics | [relay.pl](relay.pl) - `event` and `logs`. [stream.ps1](stream.ps1) filters output a second time. |
| Publisher admission and release | [nginx.conf](nginx.conf) - callbacks. [gate.pl](gate.pl) - publisher lease. |

The dashboard samples FFmpeg’s numeric output counters through a pipe. It stores the latest worker ID, time and rate in memory-backed files. It does not collect provider URLs or keys. NGINX retries an exited worker after five seconds while OBS is active. A stalled worker can take longer to exit.

</details>

<details>
<summary>Measurements and timeline · 29 h 08 min 59 s from requirements to v1.0.0</summary>

- **Traffic** - The container's eth0 counters increased by 20,892,985 bytes received and 61,929,122 bytes sent over 22.536 seconds. Multiply bytes by 8 and divide by seconds and 1,000,000 for Mbps. This includes network overhead.
- **Reliability** - The interface error and drop counters did not increase. Check OBS Stats separately for dropped frames, encoding lag and rendering lag.
- **Scope** - CPU and memory cover the relay container only. These samples cannot establish a speed advantage over a plugin, game FPS impact, or viewer delay.
- **Playback** - In a separate 19 min 03 s broadcast, the operator confirmed synchronized audio and video on all three platforms. After a shutdown fix, two offline broadcasts each ended with zero remaining FFmpeg processes.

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

</details>

<details>
<summary>Continuous integration and test limits</summary>

[GitHub Actions](.github/workflows/relay.yml) checks private file paths, common token patterns, container defaults and build inputs. It builds the image and runs [offline tests](offline.ps1) with synthetic keys. The suite exercises routing, rejected URLs, progress and shutdown. These checks do not prove provider acceptance, absence of all secrets or viewer playback.

</details>

## 🟣 License and attribution

[ENSOWA](https://github.com/ENSOWA) develops [ENSOWA Stream](https://github.com/ENSOWA/ensowa-stream). The original project code and documentation use the [MIT License](LICENSE). Keep the copyright and permission notices in copies or substantial portions of the software.

For a README credit, use **Based on [ENSOWA Stream by ENSOWA](https://github.com/ENSOWA/ensowa-stream).**

OBS, Docker, NGINX, the RTMP module, FFmpeg and other dependencies retain their own licenses.
