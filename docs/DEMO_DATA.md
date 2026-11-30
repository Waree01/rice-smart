# Demo data (seeded accounts and a simulated outbreak)

RiceSmart has no real users yet, but the thesis demo has to show every
feature: farmer accounts, the surveillance map, the outbreak alert banner, the
notifications inbox and the community feed. `functions/src/scripts/seed-demo.ts`
writes a realistic, fully reversible data set for that.

> **WARNING** — the script writes to the *real* Firebase project
> (`ricesmart-2b10d`, from `.firebaserc`), not to the emulator. It always
> starts as a dry run; nothing is written until you pass `--yes`.

## What it creates

| Where | Count | Notes |
|---|---|---|
| Firebase Auth | 8 accounts | `demo.farmer1@ricesmart.demo` … `demo.farmer8@ricesmart.demo`, uid `demo-farmer-01` … `08`, `emailVerified: true`, one shared random password |
| `users/{uid}` | 8 | Thai display names, `role: farmer`, `provinceTh`, `geohash5`/`geohash4` from real paddy coordinates: 5 in อ.กงไกรลาศ จ.สุโขทัย, 2 in อ.ชุมแสง จ.นครสวรรค์, 1 in อ.ศรีประจันต์ จ.สุพรรณบุรี |
| `reports/` | 16 | 13 **rice blast** (`rice_blast`) reports from 5 Sukhothai farmers within ~5 km over the last 7 days, confidence 0.80–0.95, plus 3 **brown planthopper** reports from only 2 Nakhon Sawan farmers (below the outbreak threshold) |
| `clusters/` | 2 | Computed with the same `computeCluster` the Cloud Function uses: one `hot` rice-blast cluster (5 distinct farmers) and one `watch` planthopper cluster (2 farmers), so the map shows a red and a yellow marker |
| `alerts/` | 1 | `demo_alert_rice_blast`, as if the admin had broadcast the hot cluster yesterday: radius 5 km, province สุโขทัย, 14-day expiry, `createdBy` = the existing admin uid |
| `posts/` | 6 | Thai posts about the season, the blast outbreak and the planthoppers, with likes and comments from other demo farmers; no images |

Every Firestore document carries `demo: true`, and every Auth account uses the
`demo-farmer-` uid prefix and the `@ricesmart.demo` domain, so the whole set can
be removed again.

The shared password is written to `functions/.env.demo-accounts` (mode 600,
matched by the `.env.*` rule in `.gitignore`). Never commit it; `--undo`
deletes it. A re-run reuses the password from that file.

## Prerequisites

1. Credentials, exactly as for `bootstrap-admin.ts` (see `docs/FIREBASE_SETUP.md`):
   `gcloud auth application-default login`, or
   `GOOGLE_APPLICATION_CREDENTIALS=<key outside the repo>`.
2. The current `firestore.rules` and `firestore.indexes.json` must be deployed.
   The committed/deployed rules before 2026-11-25 had no `posts` rules at all,
   which shows up in the app as `cloud_firestore/permission-denied` on the
   community screen, and the feed query needs the `posts` composite index:

   ```bash
   firebase deploy --only firestore:rules,firestore:indexes
   ```

   The rules also whitelist the `demo` marker on `users/{uid}`; without that,
   demo farmers could not edit their profile and the admin could not suspend
   them (the `hasOnly` key check rejects the whole document).
3. Cloud Functions deployed (`onReportWritten`, `onAlertCreated`), so the
   seeded reports keep the clusters consistent and the alert is pushed over FCM.
   As of 2026-11-25 the deployed functions run as the default compute service
   account (`<project-number>-compute@developer.gserviceaccount.com`), which has
   no Firestore or FCM role, so every trigger logs `PERMISSION_DENIED` and
   clusters are never recomputed from real scans. The seed does not depend on
   this (it writes the cluster docs itself), but the live pipeline does. Grant
   the roles once (project owner):

   ```bash
   gcloud projects add-iam-policy-binding ricesmart-2b10d --member=serviceAccount:593220017068-compute@developer.gserviceaccount.com --role=roles/datastore.user
   gcloud projects add-iam-policy-binding ricesmart-2b10d --member=serviceAccount:593220017068-compute@developer.gserviceaccount.com --role=roles/firebasecloudmessaging.admin
   gcloud projects add-iam-policy-binding ricesmart-2b10d --member=serviceAccount:593220017068-compute@developer.gserviceaccount.com --role=roles/firebaseauth.admin
   ```

   (`firebaseauth.admin` is for `setAdminRole`, which sets custom claims.)
   Check with `firebase functions:log` after the next report write.

## Run

```bash
cd functions
npm run seed:demo            # dry run: prints the plan, writes nothing
npm run seed:demo -- --yes   # seed
```

Sign in with any demo e-mail and the password from `functions/.env.demo-accounts`.

## Demo walkthrough

- **Community feed** (`/community`): visible to every signed-in account.
- **Admin map** (`/admin/map`, admin account): red marker + 5 km circle for
  rice blast around กงไกรลาศ, yellow marker for the planthopper watch cluster
  near ชุมแสง; tap the red card for the detail/broadcast screen.
- **Outbreak banner and notifications** (`/`, `/notifications`): the farmer
  side filters active alerts by the phone's *local* profile, which is not
  synced from Firestore. After signing in as a demo farmer, open profile →
  edit and either type the province `สุโขทัย` or use the current location with
  the simulator set to a custom location inside the alert (for example
  `16.955, 99.985`, Features → Location → Custom Location). Accounts outside
  the alert radius/province (นครสวรรค์, สุพรรณบุรี) correctly see nothing.
- **User management** (`/admin/users`): the 8 farmers appear as normal accounts.

## Limits

- **Diagnosis history** lives in the on-device SQLite database and cannot be
  seeded from the server. Scan a few leaf photos on the demo device instead.
- **FCM push**: `onAlertCreated` publishes to the `alerts_<geohash4>` topics of
  the Sukhothai cells; only devices subscribed to those cells (a demo farmer
  who synced a location there) receive a notification.
- **Review queue / training dataset**: not seeded; they need real images in
  Storage.
- Re-running the seed overwrites the same document ids (idempotent) and does
  not re-send the FCM push (the alert document already exists).

## Undo

```bash
cd functions
npm run seed:demo -- --undo          # dry run: counts what would be deleted
npm run seed:demo -- --undo --yes    # delete demo docs, demo accounts and the .env file
```

The undo deletes every document with `demo == true` in `alerts`, `clusters`,
`reports`, `posts` and `users`, then the demo Auth accounts. `onReportWritten`
re-evaluates the clusters as the reports disappear and removes anything it
recreated, so allow a minute before checking the console.
