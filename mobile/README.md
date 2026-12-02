# Cat Food Tracker mobile app

Flutter Android client for the private cat feeding tracker. The user interface is in Spanish.

## Run

```bash
flutter pub get
flutter run
```

Configure the backend URL and bearer token in the in-app settings screen. On an Android emulator, `http://10.0.2.2:8080` points to a backend running on the host machine.

## Checks

```bash
flutter analyze
flutter test
flutter build apk --debug
```
