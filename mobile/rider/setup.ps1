# Setup FTrack Rider Flutter app (Windows)
# 1) Install Flutter from https://docs.flutter.dev/get-started/install/windows
# 2) Ensure `flutter` is on PATH
# 3) Run this script from mobile/rider

$ErrorActionPreference = "Stop"

Write-Host "Fetching packages..."
flutter pub get

if (-not (Test-Path "android")) {
    Write-Host "Generating Android/iOS platform folders..."
    flutter create . --project-name ftrack_rider --org com.ftrack.rider
}

Write-Host ""
Write-Host "Next:"
Write-Host " 1. Edit lib/config/app_config.dart with your Laravel URL"
Write-Host " 2. flutter run"
Write-Host " 3. Or: flutter build apk"
