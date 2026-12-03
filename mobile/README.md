# Cat Food Tracker mobile app

Flutter Android client for the private cat feeding tracker. The user interface is in Spanish.

## Run

```bash
flutter pub get
flutter run
```

Configure the HTTPS backend URL and bearer token in the in-app settings screen. The app does not allow cleartext HTTP because the bearer token is sent with every request.

## Checks

```bash
flutter analyze
flutter test
flutter build apk --debug
```
