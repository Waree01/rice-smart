# RiceSmart Backend Design (Firebase)

Status: authoritative spec for the production backend. Every service that
holds shared state (reports, clusters, alerts, users, review queue, training
dataset, community feed) reads/writes Firestore/Storage; the device keeps only
a cache plus private data (exact GPS, read-state, diagnosis history).

## Stack

- Firebase Auth (email/password). Admin = custom claim `admin: true`.
- Cloud Firestore with offline persistence enabled (writes queue offline).
- Firebase Cloud Messaging, topic based. Topic name: `alerts_<geohash4>`.
- Cloud Storage for Firebase (JPEG photos, default bucket, asia-southeast1).
- Cloud Functions v2 (TypeScript, Node 22) in `functions/`.
- Client: Flutter (`firebase_core`, `firebase_auth`, `cloud_firestore`,
  `firebase_messaging`, `firebase_storage`, `cloud_functions`, `flutter_local_notifications`,
  `flutter_map` + `latlong2`, `dart_geohash`, `geolocator`).

## Privacy rule

Exact farmer coordinates never leave the phone. Server-side location is a
geohash-5 cell (~4.9 km x 4.9 km). `geohash4` (~39 km x 19.5 km) is derived
from it for FCM topic routing.

## Firestore collections

### users/{uid}
| field | type | notes |
|---|---|---|
| displayName | string | |
| email | string | |
| role | 'farmer' \| 'admin' | mirror of custom claim; only functions write 'admin' |
| provinceTh | string? | |
| geohash5 | string? | from profile location |
| geohash4 | string? | prefix of geohash5 |
| status | 'active' \| 'suspended' | missing = active; only admins write it |
| labelCount | int | review samples labeled; only Cloud Functions write it |
| createdAt / updatedAt | timestamp | serverTimestamp |

Rules: read own doc, or admin reads any. Create own doc as `farmer` without
`status`/`labelCount`. An owner update may not touch `role`, `status` or
`labelCount` (checked via `affectedKeys`). Admin may update others. The
`notSuspended()` helper (a missing user doc counts as active) gates creating
posts, comments and review samples.

### reports/{uid}_{conditionId}_{utcDay}
Deterministic id = one report per user per condition per UTC day (dedup).
`utcDay = floor(nowUtcMillis / 86400000)`. Rules accept today's or yesterday's
day number so writes queued offline across midnight still land. Reports are
create-only (no client update/delete).
| field | type |
|---|---|
| uid | string |
| kind | 'disease' \| 'pest' |
| conditionId, conditionNameTh | string |
| confidence | number 0..1 |
| geohash5, geohash4 | string |
| provinceTh | string? |
| reportedAt | timestamp (serverTimestamp) |

Rules: create only, `uid == request.auth.uid`, id == `uid_conditionId_day`
(day or day-1), strict key set and type/length checks, `reportedAt ==
request.time`. Read: admin only. Never written for `healthy` results, never
when confidence < 0.55, and never when the farmer has no coordinates
(province-only profiles do not contribute to clustering).

### clusters/{geohash5}_{conditionId}
Written ONLY by Cloud Functions. Read: admin.
| field | type | notes |
|---|---|---|
| conditionId, conditionNameTh, kind | | |
| geohash5 | string | cell |
| centerLat, centerLng | number | decoded cell centre |
| provinceTh | string? | most common among reports |
| cellCount | int | distinct uids in this cell, 14-day window |
| reportCount | int | distinct uids in cell + 8 neighbours, 14-day window |
| firstReport, lastReport | timestamp | |
| level | 'watch' \| 'hot' | hot: reportCount >= 3; watch: reportCount == 2 |
| alertId | string? | set when an alert was broadcast for this cluster |
| updatedAt | timestamp | |

Clusters with reportCount < 2 are deleted.

### alerts/{autoId}
| field | type | notes |
|---|---|---|
| conditionId, conditionNameTh, kind | | |
| areaLabel | string | Thai label shown to farmers |
| provinceTh | string? | |
| geohash5 | string | cluster cell |
| centerLat, centerLng | number | |
| radiusKm | number | default 5 |
| targetGeohash4 | string[] | 1–9 cells whose topics receive the push: centre cell + only those neighbours whose bounding box intersects the alert circle |
| pointCount | int | reportCount at broadcast time |
| message | string | Thai |
| broadcastAt | timestamp | serverTimestamp |
| expiresAt | timestamp | broadcastAt + 14 days |
| active | bool | |
| createdBy | string | admin uid |

Rules: read any signed-in user. Create: admin only with type/length checks.
Update: admin only and only the `active` field may change.

### review_samples/{uuid}
Active-learning queue: written by the farmer app when confidence < 0.75.
| field | type | notes |
|---|---|---|
| uid | string | == auth uid |
| kind | 'disease' \| 'pest' | |
| aiGuessId, aiGuessTh | string | `^[a-z0-9_]+$` (<= 40), Thai name (<= 60) |
| confidence | number | 0..1, < 0.75 on create |
| imagePath | string? | `review_images/{uid}/{id}.jpg`; null if the upload failed |
| status | 'pending' \| 'labeled' \| 'skipped' | `pending` on create |
| correctedLabelId | string? | null until labeled |
| createdAt | timestamp | == request.time |
| reviewedAt, reviewedBy | timestamp?, string? | set by the admin who labels |

Rules: create by a signed-in, non-suspended user with a strict shape; read
and update admin only (update may change only `status`, `correctedLabelId`,
`reviewedAt`, `reviewedBy`; `reviewedBy == auth.uid`); no delete.
Index: `status ASC, createdAt ASC`.

### training_samples/{uuid or review id}
Admin-curated dataset. The id is a uuid for manual entries, or the review
sample id when the Cloud Function creates it (idempotent).
| field | type |
|---|---|
| kind | 'disease' \| 'pest' |
| labelId | string (`^[a-z0-9_]+$`, <= 40) |
| imagePath | string? (`training_images/{id}.jpg`, or a `review_images/...` path when source is `review`) |
| note | string? (<= 500) |
| source | 'manual' \| 'review' \| 'community' |
| createdAt, updatedAt | timestamp |

Rules: admin only for read/create/update/delete; `updatedAt == request.time`,
`createdAt` unchanged on update.

### posts/{uuid}
Community feed. Likes and comments live inside the post document.
| field | type | notes |
|---|---|---|
| authorId | string | == auth uid |
| authorName | string | 1..80 |
| provinceTh | string? | <= 40 |
| text | string | 0..1000; text or image is required |
| imagePath | string? | `post_images/{uid}/{id}.jpg` |
| isOfficial | bool | true only when the author is an admin |
| createdAt | timestamp | == request.time |
| updatedAt | timestamp? | set on author edits |
| likedBy | string[] | uids; empty on create; <= 5000 |
| comments | map[] | `{id, authorId, authorName, text 1..500, createdAt}`; <= 200 |

Derived client-side: like count = `likedBy.length`, liked-by-me =
`likedBy.contains(myUid)`, comment count = `comments.length`.

Rules: read any signed-in user. Create: non-suspended, strict shape. Update,
one of three shapes:
- like toggle: only `likedBy` changes, and the set difference between new
  and old (one direction) is exactly `{auth.uid}`, the other direction is empty;
- comment append: only `comments` changes, exactly one element is appended
  (`new[0:old.size] == old`, list-slice equality, since rules cannot loop),
  its `authorId == auth.uid`, text/name length checked, user not suspended;
- author edit: author only, only `text`, `imagePath`, `updatedAt`.

Delete: the author (not for official posts) or an admin.
Index: `isOfficial DESC, createdAt DESC`. Client query orders by both fields,
limit 100, as a stream.

Design limit: arrays keep reads cheap (one doc per post) but a document is
capped at 1 MiB and rules cannot loop. The caps (5000 likes, 200 comments)
are acceptable for a thesis-scale deployment; if it ever grows, move to
`likes`/`comments` subcollections with counters.

## Storage layout

Default bucket, rules in `storage.rules`. Only JPEG, compressed on device
(longest side 1024 px).
| path | create | read | delete |
|---|---|---|---|
| `review_images/{uid}/{file}` | owner, < 1 MB | owner or admin | admin |
| `post_images/{uid}/{file}` | owner, < 1 MB | any signed-in user | owner or admin |
| `training_images/{file}` | admin, < 2 MB | admin | admin |

Objects are never updated; everything else is denied.

## Cloud Functions

1. `onReportWritten` (Firestore trigger on `reports/{id}`): recompute the
   cluster doc for the report's (geohash5, conditionId) AND for the 8
   neighbouring geohash5 cells of that condition (their reportCount
   includes this cell). Window: reports with reportedAt >= now-14d. Count
   distinct uids.
2. `onAlertCreated` (Firestore trigger on `alerts/{id}`): send one FCM
   message per topic in `targetGeohash4`. Notification title
   `เตือน{conditionNameTh}ระบาด`, body = `message`; data payload
   `{type:'outbreak_alert', alertId, conditionId}`. Also set
   `clusters/{geohash5}_{conditionId}.alertId`.
3. `expireStale` (scheduled, every 24h, Asia/Bangkok): set `active=false`
   on alerts past `expiresAt`; delete clusters whose `lastReport` is older
   than 14 days.
4. `onReviewSampleLabeled` (Firestore trigger on `review_samples/{id}`
   update): when `status` goes `pending` -> `labeled`, create
   `training_samples/{id}` (source `review`, same image path) with `create()`
   so a duplicate event is a no-op (ALREADY_EXISTS is ignored and the counter
   is not incremented twice), then increment `users/{reviewedBy}.labelCount`.
   The decision logic is the pure function `trainingFromReview`
   (`functions/src/training-from-review.ts`).
5. `setAdminRole` (callable): caller must have the `admin` claim. Input
   `{uid, admin: boolean}`; sets the custom claim, mirrors
   `users/{uid}.role` (`admin` / `farmer`) and, on demote, revokes the
   target's refresh tokens. Admins cannot demote themselves
   (`failed-precondition`). Returns `{uid, admin}`.
6. `pasadeeChat` (callable, 60 s, 256 MiB): server-side proxy to Typhoon
   (`typhoon-v2.5-30b-a3b-instruct`, OpenAI-compatible chat completions).
   Requires sign-in (`unauthenticated`).
   - Request: `{messages: [{role: 'system'|'user'|'assistant', content}],
     maxTokens?: int 1..2048 (default 1024), temperature?: 0..1 (default 0.4)}`.
     1..60 messages, non-empty content, system <= 12000 chars, user/assistant
     <= 8000 chars, total <= 40000, at least one user message.
   - Response: `{content, model, provider: 'typhoon', latencyMs}`.
   - Errors: `invalid-argument` (bad request), `failed-precondition` (secret
     unset, or upstream 401/403), `resource-exhausted` (upstream 429),
     `unavailable` (other non-2xx, timeout after 45 s, network, bad reply).
7. `pasadeeEmbed` (callable, 60 s): server-side embeddings for RAG. Requires
   sign-in.
   - Request: `{text: string (1..4000 chars after trim), backend:
     'wangchanberta' | 'openai'}`.
   - `wangchanberta`: HuggingFace feature-extraction
     (`airesearch/wangchanberta-base-att-spm-uncased`, `wait_for_model`),
     mean-pooled over the sequence. `openai`: `text-embedding-3-small`.
   - Response: `{embedding: number[], backend, dim}`. The vector is raw (not
     normalised); the client normalises.
   - Errors as `pasadeeChat`. `failed-precondition` "Embedding backend not
     configured" means the chosen key is unset; the client treats it as
     "RAG unavailable".
8. `scripts/bootstrap-admin.ts`: one-off script run with a service account
   to grant the first admin (documented in docs/FIREBASE_SETUP.md).

### Secrets

The Pasadee functions read three Secret Manager secrets (Firebase `defineSecret`):
`TYPHOON_API_KEY`, `HUGGINGFACE_API_KEY`, `OPENAI_API_KEY`. A provider with no
key yet stores the literal sentinel `unset`; the functions treat `unset`,
empty or whitespace as "not configured" and return `failed-precondition`
instead of calling the provider. Privacy: the client never holds provider
keys and the app bundle ships none; keys and request bodies are never logged
(only status codes and latency). The `.env` keys are now a developer-only
direct-call override.

## Client services (Flutter)

- `AuthService` (`lib/core/services/auth_service.dart`): signUp, signIn,
  signOut, sendPasswordReset, `authStateChanges`, `isAdmin` (reads claims,
  `getIdTokenResult(true)` after login). Admin login = signIn then claim
  check; non-admin is signed out with a Thai error.
- `LocationService` (`lib/core/services/location_service.dart`): permission
  + `getCurrentPosition`; returns lat/lon. Caller stores exact coords locally
  (profile_repository, encrypted) and writes geohash5/geohash4/provinceTh to
  `users/{uid}`, then calls `NotificationService.instance.subscribeToArea(geohash4)`.
- `CommunityReportsService`: `submit(...)` writes `reports/{deterministic id}`;
  `watchClusters()` / `clusters()` read `clusters` (admin). No local store,
  no demo seed.
- Phase 2 services read/write the collections above with the same DI rule:
  review queue (`review_samples` + `review_images/`), training dataset
  (`training_samples` + `training_images/`), community feed (`posts` +
  `post_images/`), user directory (`users` stream; role changes go through
  the `setAdminRole` callable, status through a direct update).
- `AlertService`: `broadcast(...)` writes `alerts`; `active()` queries
  `active == true && expiresAt > now`; `activeFor(lat, lon)` filters by
  haversine distance <= radiusKm + 1 km margin; `activeForProvince(p)`
  fallback when the farmer has no coordinates. Read/unread ids stay local.
- Admin gate in the router is driven by the ID-token `admin` claim
  (`AuthService.adminClaim`, refreshed from `idTokenChanges`), never by the
  local profile role, which is UI state only.
- `NotificationService` (singleton):
  - `initialize()` requests permission, sets up flutter_local_notifications,
    shows foreground FCM messages locally, routes taps to `/notifications`.
  - `subscribeToArea(String geohash4)` subscribes to the device's own
    `alerts_<cell>` topic only (the alert fan-out covers neighbours), and
    unsubscribes from previously stored cells (SharedPreferences
    `fcm_topics_v1`). Called after GPS sync and after every sign-in.
  - `unsubscribeAll()` on sign-out and when the farmer switches to a
    province-only profile (server geohash fields are deleted too).
- Geo helpers (`lib/core/utils/geo.dart`): `haversineKm`, `geohashNeighbors`,
  `geohashCenter`, `coverageGeohash4(lat, lon, radiusKm)`.

## Service DI rule

Every service takes optional `FirebaseFirestore?` / `FirebaseAuth?` /
`FirebaseMessaging?` constructor parameters so tests inject
`fake_cloud_firestore` / `firebase_auth_mocks` without `Firebase.initializeApp`.

## Known limits

- Dashboard stats are computed client-side from the latest 500 review samples.
- Storage objects can be orphaned if the Firestore write after an upload is
  rejected.

Both are acceptable at thesis scale.

## Out of scope

Diagnosis history stays on the farmer's phone (personal data). No weather.
