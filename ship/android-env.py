#!/usr/bin/env python3
"""Prints `export` lines for ship/android.sh, which evals them: where Java and the SDK are, and the
upload key's settings from .env. What is already in the environment wins. It prints the key's
password, so it is not for looking at."""

import os
import pathlib
import shlex

HOMEBREW = {
    "JAVA_HOME": "/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home",
    "ANDROID_HOME": "/opt/homebrew/share/android-commandlinetools",
}
out = {key: os.environ.get(key, there) for key, there in HOMEBREW.items()}
ndks = pathlib.Path(out["ANDROID_HOME"]) / "ndk"
newest = sorted(ndks.glob("*"), key=lambda p: [int(n) for n in p.name.split(".") if n.isdigit()])
if newest:
    out["ANDROID_NDK_HOME"] = os.environ.get("ANDROID_NDK_HOME", str(newest[-1]))
env = pathlib.Path(__file__).resolve().parent.parent / ".env"
for line in env.read_text().splitlines() if env.exists() else []:
    line = line.strip().removeprefix("export ")
    if line.startswith("ANDROID_UPLOAD_") and "=" in line:
        key, value = line.split("=", 1)
        out[key.strip()] = os.environ.get(key.strip(), value.strip().strip("'\""))
for key, value in out.items():
    print(f"export {key}={shlex.quote(value)}")
