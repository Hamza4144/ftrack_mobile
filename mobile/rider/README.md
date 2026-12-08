# FTrack Rider (Flutter)

Mobile app for riders (Android + iOS). Uses the Laravel API at `/api/v1/rider/*`.

The existing rider **website** at `/rider/*` stays fully available — same database, same jobs.

## What is already built

- Login / logout (Sanctum token)
- Dashboard (active / delivered counts, recent jobs)
- Jobs list + detail
- Accept job, status updates, proof photo
- Online / offline toggle
- Foreground GPS while online

## Tooling (this machine)

- Flutter: `I:\flutter\bin`
- Android SDK: `I:\Android\Sdk` (command-line tools; Android Studio not required)
- JDK: `C:\Program Files\Eclipse Adoptium\jdk-17.0.20.101-hotspot`

Set these in the same PowerShell session before build/run:

```powershell
$env:JAVA_HOME = "C:\Program Files\Eclipse Adoptium\jdk-17.0.20.101-hotspot"
$env:ANDROID_HOME = "I:\Android\Sdk"
$env:Path = "$env:JAVA_HOME\bin;I:\flutter\bin;I:\Android\Sdk\platform-tools;" + $env:Path
```

## First-time project setup

```powershell
cd I:\wamp64\www\ftrack-web\mobile\rider
.\setup.ps1
```

Or manually:

```powershell
flutter pub get
flutter create . --project-name ftrack_rider --org com.ftrack.rider
```

`flutter create` adds the `android/` and `ios/` folders without overwriting your `lib/` code.

### Allow HTTP for local WAMP (Android debug)

After `flutter create`, open `android/app/src/main/AndroidManifest.xml` and add to `<application>`:

```xml
android:usesCleartextTraffic="true"
```

Also ensure these permissions exist:

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
<uses-permission android:name="android.permission.CAMERA"/>
```

## Configure API URL

The app reads `API_BASE_URL` at **build time** (not after install). Changing the live site URL later means you must rebuild the APK.

| Target | Example `API_BASE_URL` |
|--------|------------------------|
| Android emulator | `http://10.0.2.2/ftrack-web/public` |
| Phone + local WAMP (Wi‑Fi) | `http://192.168.x.x/ftrack-web/public` |
| Phone + USB tunnel | `http://127.0.0.1:8080/ftrack-web/public` (+ `adb reverse tcp:8080 tcp:80`) |
| **Live website** | `https://your-domain.com` |

Rules for the live URL:

- Use **HTTPS** (`https://…`), not `http://`.
- No trailing slash.
- Point at the **Laravel app root** (same origin you open in a browser), **not** `/api/...`.
- If the site is in a subdirectory, include that path, e.g. `https://example.com/ftrack-web/public`.
- If the site is at the domain root (typical production), use `https://example.com` only.

The app then calls: `{API_BASE_URL}/api/v1/rider/login`, etc.

---

## Rebuild APK for the live website (production)

Use this when FTrack is deployed online and you want riders to log in against that server.

### 1) Confirm the live API works

In a browser or with curl, replace with your real domain:

```text
https://YOUR-DOMAIN.com/api/v1/rider/login
```

A `POST` with JSON `email` / `password` / `device_name` should return `200` and a `token` for a real rider account.

Also check:

- Site uses a valid HTTPS certificate (phone will reject bad/self-signed certs).
- Rider accounts exist and are **active** in Admin.
- Server has Sanctum / API routes deployed (same code as this repo’s `/api/v1/rider/*`).
- CORS is not required for the native app (it is not a browser), but the API must be reachable from the internet.

### 2) Open PowerShell and set tools

```powershell
$env:JAVA_HOME = "C:\Program Files\Eclipse Adoptium\jdk-17.0.20.101-hotspot"
$env:ANDROID_HOME = "I:\Android\Sdk"
$env:GRADLE_USER_HOME = "C:\Users\NEC\.gradle"
$env:Path = "$env:JAVA_HOME\bin;I:\flutter\bin;I:\Android\Sdk\platform-tools;" + $env:Path

cd I:\wamp64\www\ftrack-web\mobile\rider
```

### 3) Build the release APK with the live URL

Replace the URL with your real site (examples below).

**Domain root (most common):**

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://YOUR-DOMAIN.com
```

**Site in a subdirectory:**

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://YOUR-DOMAIN.com/ftrack-web/public
```

Output file:

```text
I:\wamp64\www\ftrack-web\mobile\rider\build\app\outputs\flutter-apk\app-release.apk
```

### 4) Install on a phone

**USB (phone connected, USB debugging on):**

```powershell
adb devices
flutter install -d <DEVICE_ID> --release
```

Or copy `app-release.apk` to the phone and open it to install (allow “Install unknown apps” if asked).

**Important:** Uninstall the old local/dev build first if Android blocks the update, or use the same signing key (debug/release keystore you already use).

### 5) Smoke-test login on the phone

1. Open **FTrack Rider**.
2. Confirm the small API URL under the subtitle shows your **https://** live URL (if you kept that debug line on the login screen).
3. Sign in with a real rider email/password from the live database.
4. Check dashboard / jobs load.

If login fails:

| Symptom | Likely cause |
|---------|----------------|
| Unable to connect | Wrong URL, no internet, or DNS |
| Certificate / SSL error | Invalid or incomplete HTTPS on the server |
| 401 / invalid credentials | Wrong rider account or password on **live** DB |
| 404 / HTML error page | URL missing subdirectory, or API not deployed |
| 500 | Server/DB error — check Laravel logs on the host |

### 6) Optional: make live the default in code

So you do not need `--dart-define` every time, edit `lib/config/app_config.dart`:

```dart
defaultValue: 'https://YOUR-DOMAIN.com',
```

Then:

```powershell
flutter build apk --release
```

You can still override anytime with `--dart-define=API_BASE_URL=...`.

### 7) Local WAMP vs live (do not mix)

| Build | API URL | Phone needs |
|-------|---------|-------------|
| Local USB | `http://127.0.0.1:8080/ftrack-web/public` | USB + `adb reverse tcp:8080 tcp:80` + WAMP |
| Local Wi‑Fi | `http://YOUR-PC-IP/ftrack-web/public` | Same Wi‑Fi + firewall allows port 80 |
| **Live** | `https://YOUR-DOMAIN.com` | Normal mobile data / Wi‑Fi only |

After switching from local → live, always **rebuild** the APK. Reinstalling an old APK keeps the old baked-in URL.

### 8) Cleartext HTTP note

`android:usesCleartextTraffic="true"` is enabled so **local HTTP** works. Live should use **HTTPS**. For a stricter Play Store / production build later, you can turn cleartext off and use HTTPS only.

### Quick copy-paste (live rebuild)

```powershell
$env:JAVA_HOME = "C:\Program Files\Eclipse Adoptium\jdk-17.0.20.101-hotspot"
$env:ANDROID_HOME = "I:\Android\Sdk"
$env:GRADLE_USER_HOME = "C:\Users\NEC\.gradle"
$env:Path = "$env:JAVA_HOME\bin;I:\flutter\bin;I:\Android\Sdk\platform-tools;" + $env:Path

cd I:\wamp64\www\ftrack-web\mobile\rider

flutter build apk --release --dart-define=API_BASE_URL=https://YOUR-DOMAIN.com

# APK:
# build\app\outputs\flutter-apk\app-release.apk
```

---

## Run / install on phone (local development)

```powershell
# USB debugging enabled on phone
flutter run

# Or build an APK (uses defaultValue in app_config.dart unless you pass --dart-define)
flutter build apk --release
```

APK path: `build/app/outputs/flutter-apk/app-release.apk`

## Laravel API (already in this repo)

| Method | Path |
|--------|------|
| POST | `/api/v1/rider/login` |
| POST | `/api/v1/rider/logout` |
| GET | `/api/v1/rider/me` |
| GET | `/api/v1/rider/dashboard` |
| GET | `/api/v1/rider/jobs` |
| GET | `/api/v1/rider/jobs/{id}` |
| POST | `/api/v1/rider/jobs/{id}/accept` |
| POST | `/api/v1/rider/jobs/{id}/status` |
| POST | `/api/v1/rider/jobs/{id}/proof` |
| POST | `/api/v1/rider/location` |
| PUT | `/api/v1/rider/profile` |
| POST | `/api/v1/rider/online-status` |

Use a normal rider account from Admin (active status).
