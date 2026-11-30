# Firebase Setup (project owner)

Backend spec: `docs/BACKEND_DESIGN.md`. Run everything from the Flutter project
root unless stated otherwise.

## 1. Create the Firebase project (console)

1. https://console.firebase.google.com -> Add project (e.g. `rice-smart`).
2. Build -> Authentication -> Get started -> enable **Email/Password**.
3. Build -> Firestore Database -> Create database -> location
   **asia-southeast1**, **production mode**.
4. Build -> Storage -> **Get started**, **production mode**, location
   **asia-southeast1** (must match Firestore). The default bucket must exist
   before the app can upload: `firebase_storage` fails on a project that has
   not completed this step.
5. Cloud Messaging is on by default; no extra toggle is needed (topics are used).
6. Upgrade to the **Blaze** plan (Project settings -> Usage and billing).
   Cloud Functions v2 cannot be deployed on the free Spark plan.

## 2. Link the CLI

```bash
firebase login
firebase use --add          # pick the project, alias it "default"
```

## 3. Connect the Flutter app

```bash
dart pub global activate flutterfire_cli
flutterfire configure --project=<project-id> --platforms=android,ios
```

This writes `lib/firebase_options.dart`, `android/app/google-services.json` and
`ios/Runner/GoogleService-Info.plist`. Do NOT commit the last two;
`lib/firebase_options.dart` is safe to commit. Never commit service-account
keys (`**/service-account*.json` is git-ignored).

## 4. iOS push (APNs)

1. Apple Developer -> Keys -> create a key with **Apple Push Notifications
   service (APNs)**; download the `.p8`.
2. Firebase console -> Project settings -> Cloud Messaging -> Apple app
   configuration -> upload the `.p8` with the Key ID and Team ID.
3. In Xcode enable the Push Notifications and Background Modes (Remote
   notifications) capabilities for the Runner target.

## 5. Set function secrets

The Pasadee callables (`pasadeeChat`, `pasadeeEmbed`) read provider keys from
Secret Manager; no key ships in the app.

```bash
firebase functions:secrets:set TYPHOON_API_KEY
printf 'unset' | firebase functions:secrets:set HUGGINGFACE_API_KEY --data-file -
printf 'unset' | firebase functions:secrets:set OPENAI_API_KEY --data-file -
```

`unset` disables that embedding backend (RAG off) until a real key is set
(re-run the command with the key). The Secret Manager API is enabled on first
use (accept the prompt).

## 6. Grant the functions runtime roles

```bash
gcloud projects add-iam-policy-binding ricesmart-2b10d --member=serviceAccount:593220017068-compute@developer.gserviceaccount.com --role=roles/datastore.user
gcloud projects add-iam-policy-binding ricesmart-2b10d --member=serviceAccount:593220017068-compute@developer.gserviceaccount.com --role=roles/firebasecloudmessaging.admin
gcloud projects add-iam-policy-binding ricesmart-2b10d --member=serviceAccount:593220017068-compute@developer.gserviceaccount.com --role=roles/firebaseauth.admin
gcloud projects add-iam-policy-binding ricesmart-2b10d --member=serviceAccount:593220017068-compute@developer.gserviceaccount.com --role=roles/secretmanager.secretAccessor
```

Without these, triggers log `PERMISSION_DENIED`; without `secretAccessor` the
Pasadee callables cannot read their keys.

## 7. Deploy rules, indexes, storage and functions

```bash
npm --prefix functions install
firebase deploy --only firestore:rules,firestore:indexes,storage,functions
```

The deploy prompts for any function secret that is still missing. This also deploys `storage.rules`. Indexes take a few minutes to build; the cluster, review-queue and feed
queries fail until they are ready.

## 8. Bootstrap the first admin

1. Register a normal account in the app (or Auth console -> Add user). Its
   email must be verified; the script refuses unverified accounts unless you
   pass `--force` (only use it if you control that address).
2. Authenticate the script. Preferred: your own Google account via the
   gcloud CLI (no key file; works even when the organization policy
   `iam.disableServiceAccountKeyCreation` blocks key downloads):

```bash
brew install --cask google-cloud-sdk
gcloud auth application-default login
```

   Alternative, only if key creation is allowed: Console -> Project
   settings -> Service accounts -> Generate new private key, saved OUTSIDE
   the repo, and export `GOOGLE_APPLICATION_CREDENTIALS=<path>`.
3. Run (the project id comes from `.firebaserc`; override with
   `GOOGLE_CLOUD_PROJECT=<id>` if needed). With gcloud login the script
   also sets that project as the ADC quota project; if Google still
   reports a missing quota project, run
   `gcloud auth application-default set-quota-project <id>` once.

```bash
cd functions
npx ts-node src/scripts/bootstrap-admin.ts admin@example.com
```

4. Sign out and in again in the app so the new token carries `admin: true`.
   If you used a key file, delete it when finished. Further admins can be
   granted from the app via the `setAdminRole` callable function.

## 9. Local emulator suite

```bash
npm --prefix functions run build
firebase emulators:start      # Auth 9099, Firestore 8080, Functions 5001, UI 4000
```

Point the Flutter app at the emulators in debug builds with
`useFirestoreEmulator('localhost', 8080)` and
`useAuthEmulator('localhost', 9099)` (use `10.0.2.2` on the Android emulator).

Unit tests (no emulator needed): `npm --prefix functions test`.

Security-rules tests (**requires Java and the Firestore emulator**; not part
of `npm test`):

```bash
npm --prefix functions run test:rules
```

This runs `test/rules.test.ts` against the Firestore emulator via
`firebase emulators:exec`. Known limitation: rules cannot loop, so only the
first element of an alert's `targetGeohash4` is type/size checked.
Storage rules are not covered by this harness (it needs the Storage
emulator); verify them manually after deploy.
