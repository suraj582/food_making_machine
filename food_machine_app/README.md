# Food Machine tablet app

Flutter/Dart touchscreen client for the Food Making Machine System. The app uses Riverpod for state and Linux secure storage for the session token and theme preference.

## Development

From this directory, fetch dependencies and run on a Linux desktop:

    flutter pub get
    flutter run -d linux --dart-define=FOOD_MACHINE_API=http://127.0.0.1:8080/api/v1

Format, analyze, test and build the Linux bundle:

    dart format lib test
    flutter analyze
    flutter test
    flutter build linux --release --dart-define=FOOD_MACHINE_API=http://127.0.0.1:8080/api/v1

The default API URL is loopback. For a separate tablet/backend deployment, configure the API URL at build time and deploy the API behind an approved TLS and network trust boundary. Do not put broker credentials in the client.

## Release bundle

After building, run `deploy/package-linux.sh` from the repository root. It creates a versioned tarball under `dist/` containing the Flutter Linux release bundle and a launcher script. Extract it on a compatible Linux distribution with the Flutter Linux GTK and Secret Service runtime dependencies installed, then run `./run-food-machine.sh`.

The package does not include the C backend, PostgreSQL or MQTT broker. Follow the root operations guide for those services. Physical machine controls remain disabled until the vendor protocol and safety decisions are approved.
