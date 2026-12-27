# Embelia

A cross-platform **Flutter** application with Firebase authentication, a Cloud
Firestore backend, and an AI assistant powered by **Google Gemini**. It runs on
Android, iOS, macOS, Web, Windows, and Linux from a single codebase.

> **Forking this repo?** It's set up so you can fork, plug in your own Firebase
> project and Gemini key, and run. No secrets or build artifacts are committed —
> see [Getting started](#getting-started) below.

---

## Features

- 🔐 **Authentication** — email/password and Google Sign-In via Firebase Auth.
- ☁️ **Cloud data** — user data stored in Cloud Firestore.
- 🤖 **AI chatbot** — conversational assistant built on `google_generative_ai`
  (`gemini-2.5-flash`).
- 🗣️ **Voice** — speech-to-text input and text-to-speech responses.
- ❓ **FAQ search** — on-device search over a FAQ knowledge base.
- 🎨 **Bloom design** — one font family, colour blocks and a daisy that opens as
  your wellness score rises. Shared pieces live in `lib/ui/bloom.dart`.

## Tech stack

| Area              | Choice                                              |
| ----------------- | --------------------------------------------------- |
| Framework         | Flutter (Dart SDK `>=3.3.1 <4.0.0`)                 |
| State management  | `flutter_bloc` / `cubit` + `provider`               |
| Backend           | Firebase Auth, Cloud Firestore                      |
| AI                | Google Generative AI (Gemini)                       |
| Routing           | `go_router`                                         |

---

## Getting started

### 1. Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (Dart `>=3.3.1`).
  Verify with `flutter doctor`.
- A [Firebase project](https://console.firebase.google.com/).
- A [Google Gemini API key](https://aistudio.google.com/app/apikey).

### 2. Fork & clone

```bash
# Fork on GitHub first, then:
git clone https://github.com/<your-username>/embelia.git
cd embelia
flutter pub get
```

### 3. Configure Firebase (generates your own config)

Firebase config files are **not** committed — you connect the app to *your own*
Firebase project:

```bash
# One-time tooling install
dart pub global activate flutterfire_cli

# Generates lib/firebase_options.dart and the per-platform config
# (GoogleService-Info.plist / google-services.json) for your project
flutterfire configure
```

Then, in the [Firebase console](https://console.firebase.google.com/):

- **Authentication → Sign-in method**: enable **Email/Password** and **Google**.
- **Firestore Database**: create a database.
- *(Optional)* Deploy the included security rules to your project:
  ```bash
  firebase use --add        # select your project
  firebase deploy --only firestore:rules,database
  ```
  (`firestore.rules`, `firestore.indexes.json`, and `database.rules.json` are
  included in this repo.)

### 4. Add your Gemini API key

```bash
cp lib/geminiAI/secrets.dart.example lib/geminiAI/secrets.dart
```

Open `lib/geminiAI/secrets.dart` and replace the placeholder with your key.
This file is git-ignored, so your key is never committed. The app builds and
runs without it — only the AI features require a valid key.

### 5. Run

```bash
flutter run                       # default device
flutter run -d chrome             # web
flutter run -d macos              # macOS desktop
```

---

## Project structure

```
lib/
├── authentication/   # Auth flows (email/password, Google) + cubits
├── geminiAI/         # Gemini chatbot logic (secrets.dart lives here, ignored)
├── screens/          # App screens (initial, home, FAQ, ...)
├── server/           # Backend/data access
├── routes/           # go_router configuration
├── ui/               # Bloom theme, shared widgets, tab bar, add-task sheet
├── utils/            # Helpers (e.g. FAQ search)
├── localStorage/     # SharedPreferences wrappers
├── constants.dart    # String helpers
└── main.dart         # App entry point
```

## Files you must provide locally

These are intentionally **git-ignored** (secrets / per-project config). Create
them from the steps above after forking:

| File                                         | How to create it                          |
| -------------------------------------------- | ----------------------------------------- |
| `lib/firebase_options.dart`                  | `flutterfire configure`                   |
| `android/app/google-services.json`           | `flutterfire configure` / Firebase console|
| `ios/Runner/GoogleService-Info.plist`        | `flutterfire configure` / Firebase console|
| `macos/Runner/GoogleService-Info.plist`      | `flutterfire configure` / Firebase console|
| `lib/geminiAI/secrets.dart`                  | copy from `secrets.dart.example`          |

## License

No license file is included yet. Without a license, default copyright applies
and others may not reuse the code. Add a `LICENSE` file (e.g. MIT) if you intend
this to be openly reusable.
