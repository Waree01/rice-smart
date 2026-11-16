# RiceSmart Backend Design (Firebase)

Status: authoritative spec for the production backend. Every service that
holds shared state (reports, clusters, alerts, users) reads/writes Firestore;
the device keeps only a cache plus private data (exact GPS, read-state).

## Stack

- Firebase Auth (email/password). Admin = custom claim `admin: true`.
- Cloud Firestore with offline persistence enabled (writes queue offline).
- Firebase Cloud Messaging, topic based. Topic name: `alerts_<geohash4>`.
- Cloud Functions v2 (TypeScript, Node 22) in `functions/`.
- Client: Flutter (`firebase_core`, `firebase_auth`, `cloud_firestore`,
  `firebase_messaging`, `cloud_functions`, `flutter_local_notifications`,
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
| createdAt / updatedAt | timestamp | serverTimestamp |

Rules: read own doc, or admin reads any. Create/update own doc but `role`
may not be changed by the client (keep `farmer`). Admin may update others.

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
4. `setAdminRole` (callable): caller must have `admin` claim; sets/unsets
   the claim for a target uid and mirrors `users/{uid}.role`.
5. `scripts/bootstrap-admin.ts`: one-off script run with a service account
   to grant the first admin (documented in docs/FIREBASE_SETUP.md).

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

## Out of scope for this phase (phase 2)

Community feed, review queue, training dataset, user directory move to
Firestore later. Their demo seeds remain for now and are listed in
docs/BACKEND_DESIGN.md as technical debt.
