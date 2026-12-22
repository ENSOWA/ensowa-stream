"""Optional one-shot publisher. Never reads relay credentials or changes OBS."""
import contextlib
import io
import argparse
import getpass
import http.client
import json
import logging
import re
import sys
import warnings

PREFIX = "ENSOWA Streaming - "


def secret(prompt):
    if not sys.stdin.isatty():
        raise RuntimeError("Interactive terminal required")
    with warnings.catch_warnings():
        warnings.simplefilter("error", getpass.GetPassWarning)
        value = getpass.getpass(prompt + ": ", stream=sys.stderr).strip()
    if not value or not value.isprintable():
        raise ValueError
    return value


def request(host, method, path, headers, payload=None):
    # Fixed HTTPS hosts only. Do not follow redirects with bearer credentials.
    conn = http.client.HTTPSConnection(host, timeout=15)
    try:
        body = None if payload is None else json.dumps(payload)
        conn.request(method, path, body, {**headers, "Content-Type": "application/json"})
        response = conn.getresponse()
        if response.status not in (200, 204):
            raise RuntimeError
        return None if response.status == 204 else json.load(response)
    finally:
        conn.close()


def youtube(title, broadcast):
    host = "youtube.googleapis.com"
    headers = {"Authorization": "Bearer " + secret("YouTube user access token")}
    path = "/youtube/v3/liveBroadcasts?part=snippet"
    item, = request(host, "GET", path + "&id=" + broadcast, headers)["items"]
    if item["id"] != broadcast or not item["snippet"].get("scheduledStartTime"):
        raise ValueError
    # Preserve mutable schedule and description. Omit status and contentDetails.
    snippet = {k: v for k, v in item["snippet"].items()
               if k in ("scheduledStartTime", "scheduledEndTime", "description", "categoryId")}
    snippet["title"] = title
    result = request(host, "PUT", path, headers, {"id": broadcast, "snippet": snippet})
    if result["id"] != broadcast or result["snippet"]["title"] != title:
        raise ValueError


def twitch(title, broadcaster):
    headers = {"Client-Id": secret("Twitch client ID"),
               "Authorization": "Bearer " + secret("Twitch user access token")}
    request("api.twitch.tv", "PATCH", "/helix/channels?broadcaster_id=" + broadcaster,
            headers, {"title": title})


def telegram(title, channel):
    from telethon import functions
    from telethon.sessions import MemorySession
    from telethon.sync import TelegramClient

    client = TelegramClient(MemorySession(), int(secret("Telegram API ID")),
                            secret("Telegram API hash"), request_retries=0, flood_sleep_threshold=0)
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            client.start(phone=lambda: secret("Telegram phone with country code"),
                         code_callback=lambda: secret("Login code"),
                         password=lambda: secret("Two-step verification password"),
                         max_attempts=1)
        peer = client.get_entity(channel)
        if not getattr(peer, "broadcast", False):
            raise ValueError
        call = client(functions.channels.GetFullChannelRequest(peer)).full_chat.call
        if not call:
            raise ValueError
        client(functions.phone.EditGroupCallTitleRequest(call=call, title=title))
    finally:
        try:
            if client.is_connected() and client.is_user_authorized() and not client.log_out():
                print("Telegram logout failed. Check Settings > Devices.")
        finally:
            client.disconnect()


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--youtube", metavar="BROADCAST_ID")
    parser.add_argument("--twitch", metavar="BROADCASTER_ID")
    parser.add_argument("--telegram", metavar="@CHANNEL")
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args(argv)
    routes = [(youtube, args.youtube, r"[\w-]{11}"),
              (twitch, args.twitch, r"[1-9][0-9]{0,19}"),
              (telegram, args.telegram, r"@[A-Za-z][A-Za-z0-9_]{3,31}")]
    selected = []
    for handler, target, pattern in routes:
        if target is not None:
            if not re.fullmatch(pattern, target, re.ASCII):
                parser.error("Check the public destination identifier.")
            selected.append((handler, target))
    text = input("Title without prefix: ").strip()
    title = PREFIX + text
    if not text or not title.isprintable() or set("<>") & set(title) or len(title.encode("utf-16-le")) > 200:
        parser.error("Use 1-82 printable characters without angle brackets. Emoji may count twice.")
    print(title)
    for handler, target in selected:
        print(handler.__name__, target)
    if not args.apply:
        print("Preview only.")
        return 0
    if not selected or not sys.stdin.isatty() or input("Type APPLY to publish: ") != "APPLY":
        return 1
    logging.disable(logging.CRITICAL)
    failed = False
    for handler, target in selected:
        try:
            handler(title, target)
            print(handler.__name__, "accepted")
        except Exception:
            failed = True
            print(handler.__name__, "unconfirmed. Check the platform before retrying.")
    return int(failed)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (KeyboardInterrupt, EOFError):
        sys.exit("Cancelled. Check any previously submitted updates.")
