# One title for multiple platforms

This optional tool runs separately from OBS. It makes one update per selected platform. It cannot start or stop a broadcast. It needs Python 3.10+ and a private interactive terminal. **Keep this window out of screen capture.** Never paste tokens into chat, files or commands. The relay stream keys cannot authorize API changes.

## Preview

From the project folder run `python titles.py`. Enter the title without the prefix.

> ENSOWA Streaming - Playing Path of Exile new ignite flicker build!

Keep the complete title within 100 UTF-16 units. Avoid angle brackets and control characters.

## Choose destinations

Supply only the public identifiers you need. Replace the example values.

```powershell
python titles.py --youtube ABCdef12345 --twitch 123456 --telegram @example
```

Preview does not connect to any platform. For publishing, prepare the following access yourself.

- **YouTube** — Copy the 11-character video ID of your scheduled or live broadcast. Enable YouTube Data API v3 in your Google Cloud project. Use your own [desktop OAuth client](https://developers.google.com/identity/protocols/oauth2/native-app) and authorize the channel with scope `https://www.googleapis.com/auth/youtube.force-ssl`. Supply a short-lived user access token. The tool reads the [broadcast snippet](https://developers.google.com/youtube/v3/live/docs/liveBroadcasts/update) first to keep the required schedule and description. Avoid concurrent edits.
- **Twitch** — Use the numeric broadcaster ID. Register your app in the developer console. Generate a [user access token](https://dev.twitch.tv/docs/authentication/getting-tokens-oauth/) with `channel:manage:broadcast` for the same broadcaster. Enter the matching client ID and token when prompted. [Modify Channel Information](https://dev.twitch.tv/docs/api/reference/channels) updates the channel title even when offline.
- **Telegram** — Use the public channel username. You need a current channel call, an administrator account with video chat management rights and your own [Telegram API ID and hash](https://core.telegram.org/api/obtaining_api_id). The [call title method](https://core.telegram.org/method/phone.editGroupCallTitle) requires a user account. It changes the call title only. Bot tokens do not work.

### Optional Telegram dependency

Telegram requires a full user session. Skip this option if you prefer to edit the title manually. Use a dedicated virtual environment and review the [Telethon library](https://docs.telethon.dev/en/stable/concepts/sessions.html) before installing it.

```powershell
python -m venv .local\title-tools
.\.local\title-tools\Scripts\python.exe -m pip install "Telethon>=1.40,<2"
```

Use that interpreter in place of `python` below. The tool prompts privately for phone, login code and two-step password if enabled. It uses an in-memory session and attempts logout on exit. After interruptions or errors check **Telegram → Settings → Devices** and terminate any leftover tool session.

## Publish

Repeat the preview command with `--apply`. Check every target and the exact title. Type `APPLY` and enter access details at the hidden prompts. Use access tokens only, never refresh tokens or client secrets. The tool does not handle OAuth login or renewal.

Check each platform. Updates are independent. If one fails, verify its permissions and retry only that destination. To undo an update, restore the previous title in the platform UI. Revoke unused permissions.

**Verification** — Run `python -B -m unittest test_titles` for offline checks. Provider calls were simulated for this release. Test on channels you control before relying on this workflow.
