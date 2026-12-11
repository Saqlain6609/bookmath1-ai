# BookMath AI Flutter app
This folder is the Android Flutter client.

## Build
Run `flutter create --platforms=android --project-name bookmath_ai .`, then `flutter pub get`, then `flutter build apk --release`.

## Connect backend
Open the app settings and enter your deployed backend URL. Android emulator default is `http://10.0.2.2:8000`; a physical phone needs a reachable server address.

The AI key must stay on the backend. Do not put it in Flutter source code.
