#!/bin/zsh
# The game for a browser, as the zip itch.io takes.
#   ship/web.sh            # target/dist/web, and target/dist/NAME-web.zip
#   SERVE=1 ship/web.sh    # ... and served on http://localhost:8000
#   FAST=1 ship/web.sh     # skips wasm-opt, for trying things
# The first run fetches the wasm target, wasm-bindgen (the version Cargo.lock has: any other refuses the
# file) and wasm-opt, into target/tools. A [profile.web] in your Cargo.toml is used if there is one.
source "${0:A:h}/common.sh"
set -e
out=target/dist/web; zip=target/dist/$SLUG-web.zip; tools=$PWD/target/tools
profile=$(grep -q '^\[profile\.web\]' Cargo.toml && echo web || echo release)
rustup target add wasm32-unknown-unknown 2>/dev/null
want=$(grep -A1 '^name = "wasm-bindgen"$' Cargo.lock | sed -n 's/version = "\(.*\)"/\1/p')
if [[ $($tools/bin/wasm-bindgen --version 2>/dev/null) != "wasm-bindgen $want" ]]; then
  cargo install wasm-bindgen-cli --version $want --locked --force --root $tools --target-dir $tools/build
fi

# rustc writes the paths of your source files into the binary, your user name among them
export RUSTFLAGS="$RUSTFLAGS --remap-path-prefix=$PWD= --remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=cargo --remap-path-prefix=$HOME="
cargo build -p $CARGO_PACKAGE --bin $CARGO_BIN $features --target wasm32-unknown-unknown --profile $profile
rm -rf $out && mkdir -p $out
$tools/bin/wasm-bindgen --target web --no-typescript --remove-name-section --remove-producers-section \
  --out-name game --out-dir $out "$TARGET/wasm32-unknown-unknown/$profile/$CARGO_BIN.wasm"
wasm=$out/game_bg.wasm
if [[ -z $FAST ]]; then
  [[ -x $tools/bin/wasm-opt ]] || RUSTFLAGS= cargo install wasm-opt --locked --root $tools --target-dir $tools/build
  # only what Rust itself uses, so that nothing newer is asked of a browser
  allowed=(--enable-bulk-memory --enable-multivalue --enable-mutable-globals --enable-nontrapping-float-to-int
           --enable-reference-types --enable-sign-ext)
  $tools/bin/wasm-opt -Os --strip-debug --strip-producers $allowed $wasm -o $wasm.small
  mv $wasm.small $wasm
fi
if grep -aq "$HOME" $wasm; then echo "a path of this computer is in the binary" >&2; exit 1; fi

[[ -z $ASSETS ]] || cp -R "$ASSETS" $out/assets
# the size unpacked, for the loading bar: a server sends it compressed and tells only that size
python3 - ship/web/index.html $out/index.html "$APP_NAME" $(stat -f %z $wasm) <<'PY'
import html, pathlib, sys
page, out, name, size = sys.argv[1:]
text = pathlib.Path(page).read_text()
pathlib.Path(out).write_text(text.replace("@NAME@", html.escape(name)).replace("@WASM_BYTES@", size))
PY
rm -f $zip && (cd $out && zip -qr -9 ../${zip:t} .)
ls -lh $wasm $zip
if [[ -n $SERVE ]]; then echo "http://localhost:8000"; python3 -m http.server 8000 -d $out; fi
