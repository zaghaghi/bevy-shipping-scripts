//! GameActivity calls `android_main`, which `bevy_main` makes out of this.
#[bevy::prelude::bevy_main]
fn main() {
    hello_ship::run();
}
