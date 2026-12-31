# General Project Guidelines

- **No Hardcoded Translations / Multi-Language Support**: Never hardcode user-facing strings or texts. Always use the project's localization system / translation keys to support multiple languages.
- **Theme Support (Dark & Light Theme)**: Always account for both Dark Mode and Light Mode. Do not hardcode static colors; use theme-aware colors and styles.
- **No Emoji Icons**: Do not use emojis as icons or UI symbols. Always use standard vector icons (SVGs, Material Icons, CupertinoIcons, or designated icon assets).
- **Full End-to-End Integration (Shella Ecosystem)**: When developing or updating features, ensure full end-to-end integration across the ecosystem (Marketer App, Backend APIs, and Dashboards). Coordinate all requirements and dependencies across the stack.
- **No Dummy / Mock Data (Real Database & APIs)**: Never rely on dummy or mock data. All data must come from real backend endpoints and the actual database.

# Backend & Database Environment Note
- The Laravel backend database (MySQL 8.4) runs as a persistent Windows Service named `MySQL` on port `3306`. Do not open or require the Laragon GUI (`laragon.exe`).
- Backend API server runs via `php artisan serve --host=0.0.0.0 --port=8000` and WebSockets via `php artisan websockets:serve`.

# Flutter Development & Build Performance Policy (Mandatory)

- **Use `flutter run` + Hot Reload (NO Repeated `flutter build apk`)**: When developing, testing, or iterating on Flutter UI or Dart code on the emulator/device, **always** run a single `flutter run` session and use **Hot Reload (`r`)** or **Hot Restart (`R`)** instead of rebuilding the APK with `flutter build apk`.
- **Exceptions Only**: Only run `flutter build apk` in extreme cases where native code (`android/` / `ios/`), Gradle/dependencies, or a permanent standalone APK installation is strictly required.
- **No Concurrent Gradle/APK Builds**: Never run more than one `flutter build apk` simultaneously across parallel agents/sessions, as concurrent Gradle daemons saturate CPU and RAM.
