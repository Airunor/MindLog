# MindLog Flutter

Flutter MVP for MindLog, targeting Windows desktop and Android.

## Implemented

- Workspace create, select, and delete
- Module create, edit, delete, duplicate, pin, and drag reorder
- Module type, color, tags, and Markdown Lite plain text input
- Windows wide layout: modules / editor / mind map
- Android narrow layout: modules / editor / mind map bottom navigation
- Automatic mind map based on tags and keyword overlap
- Local JSON storage using pure Dart `dart:io`

## Run

```powershell
flutter pub get
flutter run
```

Run a specific platform:

```powershell
flutter run -d windows
flutter run -d android
```

## Build Outputs

Verified:

- `flutter doctor` has no issues.
- `flutter test` passes.
- Windows desktop and Android APK builds both succeed.

Deliverables copied to the workspace:

```text
../dist/windows/mindlog_flutter.exe
../dist/android/mindlog-release.apk
../dist/android/mindlog-debug.apk
```

Windows native builds hit path encoding issues under the Chinese workspace path, so build artifacts were generated from this ASCII-only build copy:

```text
C:\Users\w1224\mindlog-build\mindlog_flutter
```

The source of truth remains this project directory.

## Next Steps

1. Replace JSON storage with SQLite.
2. Add import/export and local backup.
3. Add module references such as `[[Module Title]]`.
4. Improve the mind map layout for larger graphs and weighted relations.
