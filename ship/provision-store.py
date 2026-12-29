#!/usr/bin/env python3
"""Makes sure this Mac can sign the game for the App Store and TestFlight, through the App Store
Connect API. ship/ios.sh and ship/macos.sh run it with STORE=1. Safe to run again, it only makes
what is missing:

  1. an Apple Distribution certificate, which signs the iPhone and iPad app and the Mac app,
  2. a Mac Installer Distribution certificate, which signs the Mac's .pkg,
     both with their private keys made here and kept in the login keychain,
  3. an App Store profile for each platform.

  ship/provision-store.py
"""

import apple

PROFILES = {
    # profile type: (name, file extension)
    "IOS_APP_STORE": (f"{apple.PLAIN_NAME} App Store iOS ({apple.BUNDLE_ID})", "mobileprovision"),
    "MAC_APP_STORE": (f"{apple.PLAIN_NAME} App Store Mac ({apple.BUNDLE_ID})", "provisionprofile"),
}


def profile(api, bundle, cert, kind, name):
    for item in api.all(f"/bundleIds/{bundle}/profiles?limit=200"):
        a = item["attributes"]
        if a["name"] != name:
            continue
        certs = {x["id"] for x in api.all(f"/profiles/{item['id']}/certificates?limit=200")}
        if a["profileState"] == "ACTIVE" and cert in certs:
            return a
        print(f"replacing the old profile '{name}' (its certificate is missing from it)")
        api.call("DELETE", f"/profiles/{item['id']}")
    print(f"making the profile '{name}'")
    made = api.call("POST", "/profiles", {"data": {
        "type": "profiles",
        "attributes": {"name": name, "profileType": kind},
        "relationships": {
            "bundleId": {"data": {"type": "bundleIds", "id": bundle}},
            "certificates": {"data": [{"type": "certificates", "id": cert}]},
        }}})
    return made["data"]["attributes"]


def main():
    api = apple.Api()
    try:
        bundle = apple.bundle_id(api)
        cert = apple.certificate(api, "DISTRIBUTION,IOS_DISTRIBUTION", "DISTRIBUTION", "an Apple Distribution")
        apple.certificate(api, "MAC_INSTALLER_DISTRIBUTION", "MAC_INSTALLER_DISTRIBUTION",
                          "a Mac Installer Distribution")
        made = {kind: profile(api, bundle, cert, kind, name) for kind, (name, _) in PROFILES.items()}
    finally:
        api.p8.unlink()
    for kind, attributes in made.items():
        apple.save_profile(attributes, PROFILES[kind][1])


if __name__ == "__main__":
    main()
