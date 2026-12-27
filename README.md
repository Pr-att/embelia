# Embelia

A cross-platform **Flutter** application with Firebase authentication, a Cloud
Firestore backend, and an AI assistant powered by **Google Gemini**. It runs on iPhone and
Android from a single codebase.

> **Forking this repo?** It's set up so you can fork, plug in your own Firebase
> project and Gemini key, and run. No secrets or build artifacts are committed —
> see [Getting started](#getting-started) below.

---

## Features

- 🔐 **Authentication** — email/password and Google Sign-In via Firebase Auth.
- ☁️ **Cloud data** — user data stored in Cloud Firestore.
- 🤖 **AI chatbot** — conversational assistant built on `google_generative_ai`
  (`gemini-3.5-flash-lite`). Short answers built on the user's scores, test results,
  streak and check-ins. Refuses anything that isn't about health. The
  rules are in `lib/features/assistant/prompt.dart`; test them against the real
  AI with `flutter test test/assistant_live.dart`.
- 🗣️ **Voice** — speech-to-text input and text-to-speech responses.
- ❓ **FAQ search** — on-device search over a FAQ knowledge base.
- 🌼 **Health score** — five everyday habits, scored with the published Life's
  Essential 8 points, with every point explained.
- 🫀 **Heart model** — our own model, trained on real survey data, estimates the
  full heart score until you add your test results. See [below](#the-heart-model).
- ☀️ **Daily check-in** — three taps for sleep, activity and mood. Four in a week
  and the health score uses your real days instead of a one-time guess.
- ⌚ **Apple Health / Health Connect** — optional. Fills in sleep and activity
  from Apple Health on iPhone or Health Connect on Android, so the check-in is
  one tap. This data is never sent to Gemini or OpenAI.
- 🌷 **Garden** — every check-in grows a flower, and a guest visits it: twenty
  bees, birds and others found in India, some only in their season. A bad day
  grows as good a flower as a great one, and nothing ever wilts.
- 💐 **Flower Post** — send a flower and a short note to family or a friend.
  They see your name, the flower and the note, never your health data.
- 🔎 **Cases** — "Does late coffee cost me sleep?" One yes or no a day, and after
  21 days your own check-ins give a hint, or say that they can't tell.
- 📈 **Progress** — the last 30 days of your score, sleep, activity and mood.
  Days without data stay a gap.
- 🗑️ **Account deletion** — from settings, with everything stored for you.
- 🎨 **Bloom design** — one font family, colour blocks and a daisy that opens as
  your health score rises. Shared pieces live in `lib/core/bloom.dart`.

## Tech stack

| Area              | Choice                                              |
| ----------------- | --------------------------------------------------- |
| Framework         | Flutter (Dart SDK `>=3.3.1 <4.0.0`)                 |
| State management  | `flutter_bloc` (cubits and repository providers)    |
| Backend           | Firebase Auth, Cloud Firestore                      |
| AI                | Google Generative AI (Gemini)                       |
| Routing           | `go_router`                                         |

---

## Getting started

### 1. Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (Dart `>=3.3.1`).
  Verify with `flutter doctor`.
- Xcode for iPhone (iOS 15 or newer). The Android SDK with JDK 17 for Android
  (Android 8 / API 26 or newer).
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

# iPhone only: lets Google sign-in come back to the app. Without it, the app
# closes when you tap "Continue with Google". The file is git-ignored.
echo "GOOGLE_REVERSED_CLIENT_ID = $(/usr/libexec/PlistBuddy -c 'Print :REVERSED_CLIENT_ID' ios/Runner/GoogleService-Info.plist)" > ios/Flutter/Google.xcconfig
```

Then, in the [Firebase console](https://console.firebase.google.com/):

- **Authentication → Sign-in method**: enable **Email/Password** and **Google**.
- **Firestore Database**: create a database.
- **Android only, for Google sign-in**: add the SHA-1 of your signing key to the
  Android app (`com.pratyush.embelia`) in **Project settings**. Get it with
  `cd android && ./gradlew signingReport`.
- *(Optional)* Deploy the included security rules to your project:
  ```bash
  firebase use --add        # select your project
  firebase deploy --only firestore
  ```
  (`firestore.rules` and `firestore.indexes.json` are included in this repo.)

### 4. Add your Gemini API key

```bash
cp lib/features/assistant/secrets.dart.example lib/features/assistant/secrets.dart
```

Open `lib/features/assistant/secrets.dart` and replace the placeholder with your key.
This file is git-ignored, so your key is never committed. The app builds and
runs without it — only the AI features require a valid key.

Users can also add their own OpenAI key in the app's settings. It stays in the
phone's secure storage, and their chats then go to OpenAI instead of Gemini.

### Sign in with Apple (optional)

This needs a paid Apple Developer Program membership, so it is off by default.

1. In Xcode, add the **Sign in with Apple** capability to the Runner target.
2. In the Apple Developer portal, create a Services ID and a Sign in with Apple
   key.
3. In the Firebase console, enable **Apple** under **Sign-in method** and enter
   the Services ID, team ID, key ID and key. Deleting an account needs these.
4. Build with `--dart-define=APPLE_SIGN_IN=true`.

The button shows only on iPhone, so an account made with Apple can't be opened on
Android.

### 5. Run

```bash
flutter run                       # the connected phone, simulator or emulator
flutter test                      # no Firebase project or device needed
```

---

## Project structure

```
lib/
├── app/              # go_router routes, tab shell
├── core/             # Bloom theme and widgets, local storage, logger
├── features/
│   ├── account/      # Sign-in, settings, account deletion
│   ├── assistant/    # Chat, Gemini and OpenAI (secrets.dart lives here, ignored)
│   ├── cases/        # Questions about yourself, and their verdicts
│   ├── garden/       # Flowers, guests and the garden tab
│   ├── health/       # Scores, check-ins, streak, progress, phone health data
│   ├── help/         # FAQ search
│   ├── home/         # Home tab
│   ├── post/         # Flowers between two people
│   ├── reminders/    # Daily notifications
│   └── user/         # User record, questionnaire, all Firestore access
└── main.dart         # Creates the services once and provides them
art/                  # Drawings of the guests, and the script that exports them
ml/
└── train.py          # Trains the heart model
```

Classes get what they need through their constructors, so tests can pass fakes
(by `implements`) without Firebase. Firestore is used only in
`features/user/user_repository.dart` and `features/post/flower_post.dart`, and `FirebaseAuth` is used through
`features/account/auth_service.dart`.

The phone's health data comes over the `embelia/health` channel, implemented in
`ios/Runner/AppDelegate.swift` and
`android/app/src/main/kotlin/com/pratyush/embelia/HealthReader.kt`.

## The heart model

The habits score can't see blood pressure, cholesterol or blood sugar. For those
three, `ml/train.py` trains a small linear model on 6,439 US adults from
[NHANES](https://wwwn.cdc.gov/nchs/nhanes/), a public CDC health survey. It uses
age, sex, BMI and what a doctor has already told the person, and runs on the phone as plain Dart.

| Tested on people it had not seen | Average error, full score out of 100 |
| -------------------------------- | ------------------------------------ |
| Assuming everyone is average     | 6.3                                  |
| Without the doctor question      | 5.0                                  |
| **This model**                   | **4.5**                              |
| Boosted trees                    | 4.5                                  |

Know its limits:

- It explains under half of the differences in the three tests, so the app
  shows a range, never a predicted reading, and asks people to get tested.
- The errors above cover only the three estimated tests, not mistakes in
  someone's answers.
- It was trained in the US. It scores Asian adults about 2 points too high and
  has not been tested on people in India.
- It is not a medical device.

To train it again: `uv run ml/train.py`. This rewrites
`lib/features/health/heart_model.dart` and the cases the Dart tests check it against.

## Files you must provide locally

These are intentionally **git-ignored** (secrets / per-project config). Create
them from the steps above after forking:

| File                                         | How to create it                          |
| -------------------------------------------- | ----------------------------------------- |
| `lib/firebase_options.dart`                  | `flutterfire configure`                   |
| `android/app/google-services.json`           | `flutterfire configure` / Firebase console|
| `ios/Runner/GoogleService-Info.plist`        | `flutterfire configure` / Firebase console|
| `lib/features/assistant/secrets.dart`        | copy from `secrets.dart.example`          |

## License

No license file is included yet. Without a license, default copyright applies
and others may not reuse the code. Add a `LICENSE` file (e.g. MIT) if you intend
this to be openly reusable.
