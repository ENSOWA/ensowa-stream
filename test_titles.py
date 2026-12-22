import unittest
from unittest.mock import patch, MagicMock
import titles


@patch("titles.request")
class Titles(unittest.TestCase):
    @patch("builtins.input", return_value="Example")
    def test_preview(self, prompt, request):
        self.assertEqual(titles.main(["--twitch", "123"]), 0)
        request.assert_not_called()

    @patch("titles.secret", return_value="synthetic")
    def test_youtube(self, secret, request):
        snippet = {"description": "keep", "scheduledStartTime": "start", "scheduledEndTime": "end"}
        request.side_effect = [{"items": [{"id": "a", "snippet": {**snippet, "channelId": "remove"}}]},
                               {"id": "a", "snippet": {"title": "new"}}]
        titles.youtube("new", "a")
        self.assertEqual(request.call_args.args[-1], {"id": "a", "snippet": {**snippet, "title": "new"}})

    @patch("titles.secret", return_value="synthetic")
    def test_twitch(self, secret, request):
        titles.twitch("new", "123")
        self.assertEqual(request.call_args.args[1:3], ("PATCH", "/helix/channels?broadcaster_id=123"))
        self.assertEqual(request.call_args.args[-1], {"title": "new"})

    @patch("titles.secret", return_value="123")
    def test_telegram(self, secret, request):
        api, sync = MagicMock(), MagicMock()
        client = sync.TelegramClient.return_value
        with patch.dict("sys.modules", {"telethon": api, "telethon.sync": sync, "telethon.sessions": MagicMock()}):
            titles.telegram("new", "@example")
        api.functions.phone.EditGroupCallTitleRequest.assert_called_once_with(
            call=client.return_value.full_chat.call, title="new")
        client.log_out.assert_called_once()
        client.disconnect.assert_called_once()

    @patch("sys.stdin.isatty", return_value=True)
    @patch("builtins.input", side_effect=["Example", "no"])
    def test_cancel(self, prompt, tty, request):
        self.assertEqual(titles.main(["--twitch", "123", "--apply"]), 1)
        request.assert_not_called()
