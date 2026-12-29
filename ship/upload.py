#!/usr/bin/env python3
"""Validates a build and uploads it to App Store Connect. The app must already be there: the API
cannot make one (docs/APPLE.md).

  ship/upload.py target/dist/ios/NAME-VERSION-BUILD.ipa
  ship/upload.py target/dist/macos/NAME-VERSION-BUILD.pkg
  VALIDATE_ONLY=1 ship/upload.py FILE
"""

import base64
import os
import pathlib
import subprocess
import sys
import tempfile

import apple


def main():
    if len(sys.argv) != 2 or not pathlib.Path(sys.argv[1]).is_file():
        sys.exit(__doc__)
    package, key_id = sys.argv[1], apple.env("APPLE_KEY_ID")
    with tempfile.TemporaryDirectory() as work:
        p8 = pathlib.Path(work) / f"AuthKey_{key_id}.p8"
        p8.touch(mode=0o600)
        p8.write_bytes(base64.b64decode(apple.env("APPLE_KEY_P8_BASE64")))
        auth = ["--api-key", key_id, "--api-issuer", apple.env("APPLE_ISSUER_ID"), "--p8-file-path", str(p8)]
        env = {"DEVELOPER_DIR": "/Applications/Xcode.app/Contents/Developer", **os.environ}
        steps = [["--validate-app", package]]
        if os.environ.get("VALIDATE_ONLY") != "1":
            steps.append(["--upload-package", package, "--wait"])
        for step in steps:
            print(f"altool {step[0]} {package}", flush=True)
            done = subprocess.run(["xcrun", "altool", *step, *auth, "--show-progress"], env=env)
            if done.returncode:
                sys.exit(f"altool {step[0]} failed ({done.returncode})")


if __name__ == "__main__":
    main()
