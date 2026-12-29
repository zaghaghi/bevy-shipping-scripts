#!/usr/bin/env python3
"""Sends an .aab to Google Play's internal testing track, through the Play Developer API, with the
service account's key from .env. Nothing changes on Play until the edit is committed. The notes are
release-notes.txt's, if there is one.

  ship/play-upload.py target/dist/android/NAME-VERSION-CODE.aab [track]
"""

import base64
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
PACKAGE = re.search(r'^BUNDLE_ID="(.*?)"', (ROOT / "ship.conf").read_text(), re.M)[1]
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}"
UPLOAD = f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PACKAGE}"


def env(key):
    file = ROOT / ".env"
    for line in file.read_text().splitlines() if file.exists() else []:
        line = line.strip().removeprefix("export ")
        if line.startswith(key + "=") and line.split("=", 1)[1].strip():
            return line.split("=", 1)[1].strip().strip("'\"")
    return os.environ.get(key) or sys.exit(f"{key} is not in .env (see env.example)")


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def token():
    account = json.loads(base64.b64decode(env("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON_BASE64")))
    now = int(time.time())
    head = b64url(json.dumps({"alg": "RS256", "typ": "JWT"}).encode())
    claims = b64url(json.dumps({"iss": account["client_email"], "scope": "https://www.googleapis.com/auth/androidpublisher",
                                "aud": "https://oauth2.googleapis.com/token", "iat": now, "exp": now + 3000}).encode())
    with tempfile.NamedTemporaryFile("w", suffix=".pem", delete=False) as f:
        os.chmod(f.name, 0o600)
        f.write(account["private_key"])
    try:
        sig = subprocess.run(["/usr/bin/openssl", "dgst", "-sha256", "-sign", f.name], input=f"{head}.{claims}".encode(),
                             capture_output=True, check=True).stdout
    finally:
        os.unlink(f.name)
    body = urllib.parse.urlencode({"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
                                   "assertion": f"{head}.{claims}.{b64url(sig)}"}).encode()
    with urllib.request.urlopen("https://oauth2.googleapis.com/token", body) as r:
        return json.load(r)["access_token"]


class Play:
    def __init__(self):
        self.auth = {"Authorization": f"Bearer {token()}"}

    def call(self, method, url, body=None, data=None, content_type="application/json"):
        if body is not None:
            data = json.dumps(body).encode()
        req = urllib.request.Request(url if url.startswith("http") else API + url, data=data, method=method,
                                     headers={**self.auth, "Content-Type": content_type})
        try:
            with urllib.request.urlopen(req, timeout=600) as r:
                text = r.read()
                return json.loads(text) if text else {}
        except urllib.error.HTTPError as e:
            raise SystemExit(f"{method} {url}: {e.code} {e.read().decode()[:600]}")

    def edit(self):
        return self.call("POST", "/edits", {})["id"]

    def commit(self, edit):
        return self.call("POST", f"/edits/{edit}:commit")


def release(api, aab, track, status):
    """In one edit: the bundle uploaded, the track's release set, committed."""
    edit = api.edit()
    print(f"uploading {aab.name} ({aab.stat().st_size // 1_000_000} MB)", flush=True)
    bundle = api.call("POST", f"{UPLOAD}/edits/{edit}/bundles?uploadType=media", data=aab.read_bytes(),
                      content_type="application/octet-stream")
    code = str(bundle["versionCode"])
    made = {"versionCodes": [code], "status": status}
    notes = ROOT / "release-notes.txt"
    if notes.exists():
        made["releaseNotes"] = [{"language": "en-US", "text": notes.read_text().strip()}]
    api.call("PUT", f"/edits/{edit}/tracks/{track}", {"track": track, "releases": [made]})
    api.commit(edit)
    print(f"versionCode {code} is on the {track} track ({status})")


def main():
    if len(sys.argv) < 2 or not pathlib.Path(sys.argv[1]).is_file():
        sys.exit(__doc__)
    aab, track = pathlib.Path(sys.argv[1]), (sys.argv[2] if len(sys.argv) > 2 else "internal")
    api = Play()
    try:
        release(api, aab, track, "completed")
    except SystemExit as e:
        # An app never published yet takes draft releases only.
        if "draft" not in str(e).lower():
            raise
        release(api, aab, track, "draft")


if __name__ == "__main__":
    main()
