#!/usr/bin/env python3
"""Makes sure this Mac can sign the game for a plugged-in iPhone or iPad, through the App Store
Connect API: no Xcode sign-in. ship/ios.sh runs it. Safe to run again, it only makes what is missing:

  1. the bundle id,
  2. the device, by its UDID,
  3. an Apple Development certificate, its private key made here and kept in the login keychain,
  4. a development profile with all three, saved where ship/ios.sh looks for it.

  ship/provision-device.py UDID [DEVICE_NAME]
"""

import sys

import apple

# Named after the bundle id: profile names are unique across an account.
PROFILE_NAME = f"{apple.PLAIN_NAME} development ({apple.BUNDLE_ID})"


def device(api, udid, name):
    for item in api.all(f"/devices?filter[udid]={udid}&limit=200"):
        if item["attributes"]["status"] != "ENABLED":
            api.call("PATCH", f"/devices/{item['id']}", {"data": {
                "type": "devices", "id": item["id"], "attributes": {"status": "ENABLED"}}})
        return item["id"]
    print(f"registering the device {name}")
    made = api.call("POST", "/devices", {"data": {"type": "devices", "attributes": {
        "name": name, "udid": udid, "platform": "IOS"}}})
    return made["data"]["id"]


def profile(api, bundle, device_id, cert):
    for item in api.all(f"/bundleIds/{bundle}/profiles?limit=200"):
        a = item["attributes"]
        if a["name"] != PROFILE_NAME:
            continue
        rel = lambda what: {x["id"] for x in api.all(f"/profiles/{item['id']}/{what}?limit=200")}
        if a["profileState"] == "ACTIVE" and device_id in rel("devices") and cert in rel("certificates"):
            return a
        print("replacing the old development profile (a device or certificate is missing from it)")
        api.call("DELETE", f"/profiles/{item['id']}")
    print("making the development profile")
    devices = [d["id"] for d in api.all("/devices?filter[platform]=IOS&filter[status]=ENABLED&limit=200")]
    made = api.call("POST", "/profiles", {"data": {
        "type": "profiles",
        "attributes": {"name": PROFILE_NAME, "profileType": "IOS_APP_DEVELOPMENT"},
        "relationships": {
            "bundleId": {"data": {"type": "bundleIds", "id": bundle}},
            "certificates": {"data": [{"type": "certificates", "id": cert}]},
            "devices": {"data": [{"type": "devices", "id": d} for d in devices]},
        }}})
    return made["data"]["attributes"]


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    udid, name = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else "iPhone")
    api = apple.Api()
    try:
        bundle = apple.bundle_id(api)
        device_id = device(api, udid, name)
        made = profile(api, bundle, device_id, apple.certificate(api))
    finally:
        api.p8.unlink()
    apple.save_profile(made, "mobileprovision")


if __name__ == "__main__":
    main()
