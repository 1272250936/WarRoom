# WarRoom

The working app of Team Aarohan, MIT-WPU: permissions, finance, sponsors, PR work, and letters written by speaking. One Flutter project makes the Android and the iPhone app.

## Set up the server (once, about an hour)

Use a **club-owned email** for every account here, so it all passes to next year's team.

1. Make a project at [supabase.com](https://supabase.com). Choose the Mumbai region.
2. In **Authentication**:
   - Switch off **Allow new users to sign up**.
   - Set the shortest password to 8 characters.
3. Put the tables, rules and functions on the server. With [Node.js](https://nodejs.org) installed, run in this folder:

   ```
   npx supabase login
   npx supabase link --project-ref YOUR_PROJECT_REF
   npx supabase db push --remote
   npx supabase config push --remote
   npx supabase functions deploy --use-api
   ```

   `config push` sets sign-ups off and 8-character passwords, as in step 2. Read what it lists before saying yes.

   Before adding people, run `node tools/live-check.mjs YOUR_PROJECT_REF`. It tries every role on the real server with test accounts and removes them again.
4. Make the super admin:

   ```
   node tools/super-admin.mjs YOUR_PROJECT_REF username "Full Name"
   ```

   The temporary password is in `.local/first-login.txt`. The app asks for a new one at the first login.

   Everyone else is added inside the app, under the photo on Home > **Users**.

### Logging in

People log in with a **username** and a password. No email is used or sent. Supabase needs an address inside, so `riya` is kept there as `riya@warroom.invalid`; do not change it in the dashboard.

- **Someone forgot their password:** the super admin opens Users, taps the person and types a new one. The app asks them to choose their own at the next login.
- **The super admin forgot theirs:** on a computer signed in to Supabase, run `node tools/super-admin.mjs YOUR_PROJECT_REF username --new-password`.

## What it costs

Nothing. The records run on Supabase's free plan, and documents are written by free tools.

- The free plan holds a 500 MB database and 1 GB of files. See [supabase.com/pricing](https://supabase.com/pricing). Do not add a card, and it cannot charge you.
- Supabase pauses a free project that nobody uses for about a week. Open the project's page and press **Restore**.
- The free plan keeps no backups you can download later. Export the tables now and then from the **Table Editor**.
- The stores are not free: Google asks for one payment, Apple for a yearly one. Sending the APK straight to phones costs nothing.

## Writing documents

Two writers, both free:

1. **Online AI (Groq's free plan).** Used when there is internet and a key is set. It understands any language and writes better. It allows about 100 documents a day. When that is used up it refuses, and the bot takes over.
2. **The bot on the phone.** Used at all other times. No key or account.

To switch the online AI on:

1. Make an account at [console.groq.com](https://console.groq.com). **Do not add a payment method**: without one it cannot charge.
2. In Settings > Data Controls, switch on **Zero Data Retention**.
3. Make a key under API Keys. In Supabase, open Edge Functions > Secrets and save it as `GROQ_API_KEY`. Never put it in the app or this folder.

What goes to Groq: the spoken words, the names of events, brands and deliverables, and the text of a document being changed. Contacts, phone numbers, emails and finance records are not sent, unless someone says them or they are in that document. Terms and conditions are never sent. If a reply has an amount, date or time nobody said, the app drops it and the bot writes instead. For Hindi and Marathi, figures that may have been spoken as words are marked yellow to check.

The bot is in `lib/bot`. It learns from the example sentences in `lib/bot/lessons.dart` and writes with the wording in `lib/bot/wording.dart`. To teach it, add lines there and build again. `flutter test test/bot_test.dart` shows whether it still understands sentences it has not seen. It knows English only.

Read every document before sending it. Yellow gaps are facts that were not said.

## Connect the app

Copy `env.example.json` to `env.json`. Fill in the project URL and the **anon** (publishable) key from **Project Settings > API**.

Never put the service role key in this file. Anyone can read what is inside an app.

## Android

Try it on a phone connected by USB:

```
flutter run --dart-define-from-file=env.json
```

To share the app, first make the club's signing key, **once**:

```
keytool -genkey -v -keystore warroom.jks -keyalg RSA -keysize 2048 -validity 10000 -alias warroom
```

Keep `warroom.jks` and its password somewhere safe that the whole core team can reach. Without it nobody can update the app. Then create `android/key.properties`:

```
storeFile=C:/path/to/warroom.jks
storePassword=...
keyAlias=warroom
keyPassword=...
```

Build:

| For | Command | File |
|---|---|---|
| Sending directly to phones | `flutter build apk --dart-define-from-file=env.json` | `build/app/outputs/flutter-apk/app-release.apk` |
| Play Store | `flutter build appbundle --dart-define-from-file=env.json` | `build/app/outputs/bundle/release/app-release.aab` |

Raise `version` in `pubspec.yaml` for each release, for example `1.0.1+2`.

## iPhone

Apple allows iPhone apps to be built only on a Mac. On a Mac with Xcode, or a cloud build service such as Codemagic:

1. Join the Apple Developer Program (paid yearly).
2. Open `ios/Runner.xcworkspace` and choose the club's team under **Signing**.
3. Run `flutter build ipa --dart-define-from-file=env.json` and upload it with Transporter. TestFlight is the easiest way to give it to the team.

The iPhone settings are written, but this version has not been built or tried on an iPhone yet.

## Try it without a server

This runs the real database rules and server functions on your computer, with made-up people and records. Nothing is kept.

```
cd tools
npm install
npm run server
```

Set `SUPABASE_URL` to `http://10.0.2.2:54321` in a separate file such as `local.json`, with any text as the key, and run the app in an Android emulator. The logins are printed when the server starts.

## Checks

| Command | What it checks |
|---|---|
| `flutter test` | Screens per role, login, offline copy, the editor, the drafting bot, documents, reminders |
| `cd tools && npm test` | Each role against the database rules and the server API |
| `flutter test -t shots` | Saves a picture of every screen in light, dark and large text to `test/shots` |

## Where things are

| To change | Go to |
|---|---|
| App name | `lib/config.dart`, `android/app/src/main/AndroidManifest.xml`, `ios/Runner/Info.plist` |
| Fest and marathon dates for the countdown | `lib/config.dart` |
| MOU terms and proposal text | `lib/docs/fixed.dart` |
| House wording, usual proposal points, terms for paying sponsors | `lib/docs/house.dart` and `HOUSE` in `supabase/functions/write-document/index.ts` |
| Letterhead and who signs | In the app: photo on Home > **Who signs** |
| Colours | `lib/ui/theme.dart` |
| Who may see and do what | `supabase/migrations` (add a new file, do not edit an old one) |

The app id `com.aarohan.warroom` can never change once the app is in a store.

Reminders are set by each phone for its own person's open work, at 9 am the day before and on the day. Work given to someone reaches their phone when they next open the app.
