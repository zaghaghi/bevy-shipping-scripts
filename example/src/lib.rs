//! The smallest game the scripts can ship: a paper boat, loaded from `assets/`, rocking on the
//! screen. A tap or a click turns it round. What a real game needs on each platform is marked.
use bevy::prelude::*;
use bevy::window::WindowMode;

pub fn run() -> AppExit {
    let window = Window {
        title: "Hello Ship".into(),
        // iOS: fills the screen, with no status bar
        mode: if cfg!(target_os = "ios") {
            WindowMode::BorderlessFullscreen(MonitorSelection::Primary)
        } else {
            WindowMode::Windowed
        },
        prefers_status_bar_hidden: true,
        // web: draws in the page's canvas, whatever its size
        canvas: Some("#game".into()),
        fit_canvas_to_parent: true,
        ..default()
    };
    let mut app = App::new();
    app.add_plugins(DefaultPlugins.set(WindowPlugin {
        primary_window: Some(window),
        ..default()
    }))
    .insert_resource(ClearColor(Color::srgb_u8(0x10, 0x18, 0x20)))
    .add_systems(Startup, setup)
    .add_systems(Update, (rock, turn));
    #[cfg(target_os = "ios")]
    app.add_systems(Update, hold_landscape);
    app.run()
}

#[derive(Component)]
struct Boat;

fn setup(mut commands: Commands, assets: Res<AssetServer>) {
    commands.spawn(Camera2d);
    commands.spawn((Boat, Sprite::from_image(assets.load("boat.png"))));
}

fn rock(time: Res<Time>, mut boats: Query<&mut Transform, With<Boat>>) {
    for mut boat in &mut boats {
        boat.rotation = Quat::from_rotation_z((time.elapsed_secs() * 1.5).sin() * 0.12);
        boat.translation.y = (time.elapsed_secs() * 1.1).sin() * 12.0;
    }
}

fn turn(
    mouse: Res<ButtonInput<MouseButton>>,
    touches: Res<Touches>,
    mut boats: Query<&mut Sprite, With<Boat>>,
) {
    if mouse.just_pressed(MouseButton::Left) || touches.any_just_pressed() {
        for mut boat in &mut boats {
            boat.flip_x = !boat.flip_x;
        }
    }
}

/// winit lets an iPhone's screen turn every way unless it is told, whatever Info.plist says, and
/// Bevy has no setting for it. For a portrait game, `ValidOrientations::Portrait`.
#[cfg(target_os = "ios")]
fn hold_landscape(
    windows: Query<Entity, With<bevy::window::PrimaryWindow>>,
    _main_thread: bevy::ecs::system::NonSendMarker,
    mut done: Local<bool>,
) {
    use winit::platform::ios::{ValidOrientations, WindowExtIOS};
    if *done {
        return;
    }
    let Ok(entity) = windows.single() else { return };
    bevy::winit::WINIT_WINDOWS.with_borrow(|all| {
        if let Some(window) = all.get_window(entity) {
            window.set_valid_orientations(ValidOrientations::Landscape);
            *done = true;
        }
    });
}
