# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Pasadee chat and RAG embeddings now go through `pasadeeChat` / `pasadeeEmbed` callables; Typhoon, HuggingFace and OpenAI keys live in Secret Manager and no longer ship in the app
- Firebase backend: Firestore (`users`, `reports`, `clusters`, `alerts`), Firebase Auth (email/password, admin custom claim), Cloud Messaging topics per geohash-4 cell, Cloud Functions v2 (`onReportWritten` clustering with anchor-cell rule, `onAlertCreated` FCM fan-out, `expireStale`, `setAdminRole`) — see `docs/BACKEND_DESIGN.md`
- Real sign-up / sign-in / password reset and admin login verified by token claim
- GPS capture on profile setup; only a geohash-5 cell leaves the device
- Real outbreak surveillance map (flutter_map + OpenStreetMap) with per-cluster circles
- Location-filtered outbreak banner and notification inbox for farmers
- Firestore security rules, composite indexes, emulator config and `docs/FIREBASE_SETUP.md`

- Comprehensive unit tests for AI/ML services (RAG, embedding, benchmark, multimodal vision, voice)
- Extended LLM gateway test coverage with 15+ new test cases
- Artifact auto-cleanup workflow triggered on PR close

### Changed

- Chatbot renamed for users from "พัสดี" to "น้องข้าวหอม" and described everywhere as a virtual farmer (ชาวนาเสมือน) to ask about rice; persona now speaks as น้องข้าวหอม with "ค่ะ". Internal code name stays `Pasadee`
- Pasadee chatbot now uses Typhoon only: Claude, GPT and Gemini removed from the LLM gateway, the provider picker removed from the chat and settings screens, and `Env.providerKeys` reduced to `typhoon`
- Typhoon model updated to `typhoon-v2.5-30b-a3b-instruct` (the 70B model was retired on 2025-08-20)
- `.env` is now a bundled asset (alongside `.env.example`) so local keys are actually read; CI copies `.env.example` to `.env` before building
- FlutterFire packages aligned on firebase-ios-sdk 13.2.0 (core 5.2, auth 7.1, firestore 7.2, functions 7.1, messaging 17.1) to resolve the SwiftPM conflict with `firebase_storage` 14.1
- Outbreak reports, clusters and alerts moved from SharedPreferences to Firestore; demo seeds for reports removed
- Hard-coded admin access code removed; admin role now requires a server-side custom claim
- Dropped unused Hive init; stale weather/yield tests removed
- Raised CI test coverage threshold from 15% to 80%
- Improved multimodal vision service: provider validation before file I/O


## [0.1.0] - 2026-04-25

### Added

- On-device disease detection using TFLite (EfficientNet-B0)
- Pest identification with image classification
- Pasadee Thai-native chatbot for rice farming advice
- Weather integration with device GPS detection and 77-province offline lookup
- Encrypted local storage for GPS coordinates and farmer data

### Fixed

- **Weather**: Use device GPS instead of hardcoded Sukhothai default location ([#15](https://github.com/nenoteerawat/rice-smart/pull/15), closes [#14](https://github.com/nenoteerawat/rice-smart/issues/14))
  - Added fallback chain: saved location → GPS detection → manual province picker
  - Encrypted GPS coordinates at rest using flutter_secure_storage
  - Added privacy redaction of coordinates in logs
  - Added lat/lon bounds validation

### Security

- LLM and embedding provider keys moved out of the app bundle into Secret Manager behind authenticated Cloud Function callables
- GPS coordinates encrypted at rest and redacted from logs to protect farmer privacy
