"""What the App Store scripts share: ship.conf, .env, and the App Store Connect API. The key
is only ever in a private temporary file, and nothing secret is printed."""

import atexit
import base64
import hashlib
import json
import os
import pathlib
import re
import secrets
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
API = "https://api.appstoreconnect.apple.com/v1"
PROFILES = pathlib.Path.home() / "Library/MobileDevice/Provisioning Profiles"
# Only this user can read it, and it goes whatever happens.
WORK = pathlib.Path(tempfile.mkdtemp())
atexit.register(shutil.rmtree, WORK, ignore_errors=True)


def conf(key):
    """A value of ship.conf."""
    found = re.search(rf'^{key}="(.*?)"', (ROOT / "ship.conf").read_text(), re.M)
    if not found:
        sys.exit(f"{key} is not in ship.conf")
    return found[1]


def env(key):
    """A secret: from the environment, or .env."""
    if os.environ.get(key):
        return os.environ[key]
    file = ROOT / ".env"
    for line in file.read_text().splitlines() if file.exists() else []:
        line = line.strip().removeprefix("export ")
        if line.startswith(key + "=") and line.split("=", 1)[1].strip():
            return line.split("=", 1)[1].strip().strip("'\"")
    sys.exit(f"{key} is not in .env (see env.example)")


APP_NAME, BUNDLE_ID = conf("APP_NAME"), conf("BUNDLE_ID")
if BUNDLE_ID.startswith("com.example."):
    sys.exit("BUNDLE_ID in ship.conf is still the example's: set your own first.")


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(der):
    """An ECDSA signature from openssl (DER) as JWT wants it: r and s, 32 bytes each."""
    def integer(at):
        assert der[at] == 2
        length = der[at + 1]
        return der[at + 2 : at + 2 + length], at + 2 + length
    at = 2 if der[1] & 0x80 == 0 else 3
    r, at = integer(at)
    s, _ = integer(at)
    return r.lstrip(b"\0").rjust(32, b"\0") + s.lstrip(b"\0").rjust(32, b"\0")


class Api:
    """The App Store Connect API, signed with openssl: nothing to install."""

    def __init__(self):
        self.key_id = env("APPLE_KEY_ID")
        self.issuer = env("APPLE_ISSUER_ID")
        self.p8 = WORK / "key.p8"
        self.p8.touch(mode=0o600)
        self.p8.write_bytes(base64.b64decode(env("APPLE_KEY_P8_BASE64")))
        self.token, self.expires = None, 0

    def jwt(self):
        if time.time() < self.expires - 60:
            return self.token
        now = int(time.time())
        head = b64url(json.dumps({"alg": "ES256", "kid": self.key_id, "typ": "JWT"}).encode())
        body = b64url(json.dumps({"iss": self.issuer, "iat": now, "exp": now + 1200,
                                  "aud": "appstoreconnect-v1"}).encode())
        der = subprocess.run(["/usr/bin/openssl", "dgst", "-sha256", "-sign", str(self.p8)],
                             input=f"{head}.{body}".encode(), capture_output=True, check=True).stdout
        self.token, self.expires = f"{head}.{body}.{b64url(der_to_raw(der))}", now + 1200
        return self.token

    def call(self, method, path, body=None):
        request = urllib.request.Request(
            path if path.startswith("http") else API + path, method=method,
            data=json.dumps(body).encode() if body else None,
            headers={"Authorization": f"Bearer {self.jwt()}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(request) as response:
                text = response.read()
                return json.loads(text) if text else None
        except urllib.error.HTTPError as e:
            errors = json.loads(e.read() or b"{}").get("errors", [])
            detail = "; ".join(f"{x.get('title')}: {x.get('detail')}" for x in errors)
            sys.exit(f"App Store Connect said no to {method} {path.split('?')[0]} ({e.code}): {detail}")

    def all(self, path):
        page = self.call("GET", path)
        items = page["data"]
        while page.get("links", {}).get("next"):
            page = self.call("GET", page["links"]["next"])
            items += page["data"]
        return items


# Names in Apple's developer portal may only have letters, digits and spaces.
PLAIN_NAME = re.sub(r"[^A-Za-z0-9 ]+", "", APP_NAME).strip() or "Game"


def bundle_id(api):
    for item in api.all(f"/bundleIds?filter[identifier]={BUNDLE_ID}&limit=200"):
        if item["attributes"]["identifier"] == BUNDLE_ID:
            return item["id"]
    print(f"registering the bundle id {BUNDLE_ID}")
    made = api.call("POST", "/bundleIds", {"data": {"type": "bundleIds", "attributes": {
        "identifier": BUNDLE_ID, "name": PLAIN_NAME, "platform": "IOS"}}})
    return made["data"]["id"]


def keychain_hashes():
    """SHA-1s of the identities (certificate plus private key) here: code signing
    and installer signing alike."""
    out = subprocess.run(["security", "find-identity", "-v"], capture_output=True, text=True).stdout
    return {line.split()[1] for line in out.splitlines() if line.strip()[:1].isdigit()}


def certificate(api, kinds="DEVELOPMENT,IOS_DEVELOPMENT", make="DEVELOPMENT",
                label="an Apple Development"):
    """One of the `kinds` whose key is in the keychain here, or a new `make`."""
    have = keychain_hashes()
    for item in api.all(f"/certificates?filter[certificateType]={kinds}&limit=200"):
        der = base64.b64decode(item["attributes"]["certificateContent"])
        if hashlib.sha1(der).hexdigest().upper() in have:
            return item["id"]
    print(f"making {label} certificate (its key stays in the login keychain)")
    key, csr = WORK / "dev.key", WORK / "dev.csr"
    subprocess.run(["/usr/bin/openssl", "req", "-new", "-newkey", "rsa:2048", "-nodes",
                    "-keyout", key, "-out", csr, "-subj", f"/CN={PLAIN_NAME}"],
                   check=True, capture_output=True)
    key.chmod(0o600)
    made = api.call("POST", "/certificates", {"data": {"type": "certificates", "attributes": {
        "certificateType": make, "csrContent": csr.read_text()}}})
    cer = WORK / "dev.cer"
    cer.write_bytes(base64.b64decode(made["data"]["attributes"]["certificateContent"]))
    pem, p12, password = WORK / "dev.pem", WORK / "dev.p12", secrets.token_hex(16)
    subprocess.run(["/usr/bin/openssl", "x509", "-inform", "DER", "-in", cer, "-out", pem], check=True)
    subprocess.run(["/usr/bin/openssl", "pkcs12", "-export", "-inkey", key, "-in", pem,
                    "-out", p12, "-passout", f"pass:{password}"], check=True)
    subprocess.run(["security", "import", p12, "-P", password,
                    "-T", "/usr/bin/codesign", "-T", "/usr/bin/productbuild", "-T", "/usr/bin/security"],
                   check=True, capture_output=True)
    for path in (key, p12):
        path.unlink()
    return made["data"]["id"]


def save_profile(attributes, extension):
    PROFILES.mkdir(parents=True, exist_ok=True)
    path = PROFILES / f"{attributes['uuid']}.{extension}"
    path.write_bytes(base64.b64decode(attributes["profileContent"]))
    print(f"profile ready: {attributes['name']} ({path.name})")
