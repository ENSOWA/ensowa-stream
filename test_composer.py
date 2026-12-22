"""Use a fresh browser profile, synthetic telemetry and a mock clipboard."""
import re
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parent
chrome = shutil.which("google-chrome") or str(Path(os.environ.get("ProgramFiles", "")) /
                                             "Google/Chrome/Application/chrome.exe")
with tempfile.TemporaryDirectory() as tmp:
    out = Path(tmp)
    env = dict(os.environ, COMPOSER_TEST=tmp)
    subprocess.run(["pwsh", "-NoProfile", "-Command", """
        $ErrorActionPreference = 'Stop'
        . ./monitor.ps1
        $snapshot = ConvertTo-RelaySnapshot @('Session live 32','youtube sending 6.00 6.20 0')
        $page = (New-DockPage $snapshot).Replace("preset:''","preset:'poe2'")
        [IO.File]::WriteAllText("$env:COMPOSER_TEST/ensowa-status.html",$page)
        [IO.File]::WriteAllText("$env:COMPOSER_TEST/test.html",(New-ComposerPage))
    """], env=env, cwd=root, check=True)
    # A cold CI browser can start after the synthetic sample has expired.
    status = out / "ensowa-status.html"
    frame = status.read_text(encoding="utf-8")
    status.write_text(re.sub(r"stamp:\d+", "stamp:Date.now()", frame), encoding="utf-8")
    page = out / "test.html"
    tests = (root / "composer-tests.js").read_text(encoding="utf-8")
    script = "window.addEventListener('message',()=>{\n" + tests + "\n},{once:true});"
    page.write_text(page.read_text(encoding="utf-8").replace("select(current);", "select(current);\n"+script),
                    encoding="utf-8")
    result = subprocess.run([chrome, "--headless", "--disable-gpu", "--no-first-run",
                             "--disable-background-networking", "--disable-sync",
                             "--host-resolver-rules=MAP * ~NOTFOUND", "--user-data-dir="+str(out/"profile"),
                             "--virtual-time-budget=1500", "--dump-dom", page.as_uri()],
                            capture_output=True, timeout=25, check=True)
    if b">COMPOSER_PASS</body>" not in result.stdout:
        print(result.stdout.split(b"<body>")[-1][:100])
        raise SystemExit("Composer browser test failed")
    print("Composer browser checks passed")
