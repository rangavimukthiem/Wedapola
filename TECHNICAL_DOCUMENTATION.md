# Wedapola — Project Technical Documentation

## 1. System Overview

Wedapola is a dual-mode local-services marketplace connecting customers with verified technicians in Sri Lanka. Every non-admin user account can operate as both a **Customer** (explore technicians, post requests, accept quotes, track jobs, rate workers) and a **Worker** (complete KYC, receive nearby job leads, submit quotes, upload job photos, update progress, rate customers).

### Core Stack

| Layer | Technology | Entry / Location |
| --- | --- | --- |
| Mobile App | Flutter (Dart `^3.12.2`), Riverpod 3, GoRouter 18, Dio 5 | [mobile/lib/main.dart](mobile/lib/main.dart) |
| Backend API | Node.js 20, TypeScript, Express 5, `mysql2` | [src/index.ts](src/index.ts) |
| Database | MariaDB 10.11 | [database/init/01_schema.sql](database/init/01_schema.sql) |
| Push Notifications | Firebase Cloud Messaging (`firebase_messaging` + `firebase-admin`) | [NotificationService.ts](src/services/NotificationService.ts) |
| File Storage | Cloudflare R2 / S3-compatible with local disk backup & fallback | [StorageService.ts](src/services/storage/StorageService.ts) |
| Web Portals | Static HTML/JS served by Express (`/`, `/portal`, `/admin`) | [public/](public/) |
| Container Infra | Docker Compose (API, MariaDB 10.11, Redis 7) | [docker-compose.yml](docker-compose.yml) |

---

## 2. Repository Structure

```text
Wedapola/
├── database/
│   ├── init/01_schema.sql             # MariaDB schema & category seed data
│   └── migrations/                    # Incremental SQL migrations
├── mobile/                            # Flutter application
│   ├── android/                       # Gradle, manifest, MainActivity, google-services.json
│   ├── lib/
│   │   ├── main.dart                  # App bootstrap, Firebase init, push listener
│   │   ├── firebase_options.dart      # FlutterFire configuration (sevalink-76991)
│   │   ├── core/
│   │   │   ├── auth/account_scope.dart          # Account-scoped cache key helper
│   │   │   ├── location/location_service.dart   # Geolocator & reverse geocoding
│   │   │   ├── network/api_client.dart          # Dio instance, auth + refresh interceptor
│   │   │   ├── network/api_error.dart           # Shared Dio/API error formatter
│   │   │   ├── notifications/
│   │   │   │   ├── push_notification_service.dart
│   │   │   │   └── notifications_sheet.dart
│   │   │   ├── profile/user_profile_provider.dart
│   │   │   ├── router/app_router.dart           # GoRouter + auth redirect guard
│   │   │   ├── theme/app_theme.dart             # Material 3 theme
│   │   │   ├── utils/
│   │   │   │   ├── auto_refresh.dart            # Lifecycle-aware periodic refresh
│   │   │   │   └── date_format.dart             # ISO & display date helpers
│   │   │   └── widgets/                         # AccountTab, AccountAvatarButton, etc.
│   │   └── features/
│   │       ├── auth/                  # Google Sign-In, onboarding, app mode (client/worker)
│   │       ├── home/                  # Explore technicians, HomeHubScreen, FindJobsGate
│   │       ├── jobs/                  # PostJobScreen, ActiveJobScreen, job models/providers
│   │       └── worker/                # WorkerHomeScreen, WorkerKycScreen, KYC upload service
│   └── test/                          # Unit & widget test suite (39 tests)
│   │       └── worker/                # WorkerHomeScreen, WorkerKycScreen, KYC upload service, Monetization plans
│   └── test/                          # Unit & widget test suite (42 tests)
├── public/                            # Static landing, customer portal, admin UI
├── scripts/migrate.js                 # Database schema migration runner
└── src/                               # Express API (routes, controllers, services, middleware)
```

---

## 3. Authentication & Dual-Role Request Context

### Sign-In & Token Lifecycle
1. **Google Sign-In**: [AuthRepository.signInWithGoogle](mobile/lib/features/auth/data/auth_repository.dart) obtains a Google ID token and posts it to `POST /api/auth/google`. If the backend rejects an expired Google ID token (`GOOGLE_ID_TOKEN_EXPIRED`), the client forces a fresh Google sign-in and retries.
2. **Account Provisioning**: [AuthService.findOrCreateUser](src/services/AuthService.ts) creates a `users` row (`role = 'USER'`) along with both `customer_profiles` and `technician_profiles` rows in a transaction, seeding the Google avatar if missing.
3. **JWT Issuance**: Access tokens (`15m` expiry) and refresh tokens (`7d` expiry) are stored in `FlutterSecureStorage` (`access_token`, `refresh_token`).
4. **Automatic Refresh**: [dioProvider](mobile/lib/core/network/api_client.dart) attaches `Authorization: Bearer <access_token>` and `X-App-Mode: client | worker`. On `401` (or `403` with `invalid or expired token`), `_AccessTokenRefresher` deduplicates concurrent refresh calls against `POST /api/auth/refresh`, updates secure storage, and retries the original request once. If refresh fails with `401`/`403`, tokens are cleared and `authSessionExpiredProvider` moves the user back to `/login`.

### Mode Context (`X-App-Mode`)
- [authenticateToken](src/middleware/auth.ts) maps `X-App-Mode: worker` to `req.user.activeRole = 'TECHNICIAN'` and `client` to `'CUSTOMER'`.
- `X-App-Mode` only switches workflow context; it never elevates privileges to `ADMIN` or bypasses worker KYC approval.
- Account-specific preferences (selected role, language, cached active job) are isolated per user ID via `accountScopeFromToken` in [account_scope.dart](mobile/lib/core/auth/account_scope.dart).

---

## 4. Mobile App Architecture (`mobile/`)

### Routing ([app_router.dart](mobile/lib/core/router/app_router.dart))
`routerProvider` listens to `authStateProvider` and `appModeProvider.select((m) => m.role)` and enforces redirects:
- `AuthProfileSetupRequired` → `/profile-setup`
- Unauthenticated (`AuthUnauthenticated`, `AuthInitial`, `AuthError`, etc.) → `/login`
- `AuthAuthenticated` → `/` (`HomeHubScreen`), with sub-routes `/find-workers`, `/find-jobs` (`FindJobsGate`), `/verification-pending`, `/post-job`, `/active-job`, `/worker-kyc`.
- `AuthAuthenticated` → `/` (`HomeHubScreen`), with sub-routes `/find-workers`, `/find-jobs` (`FindJobsGate`), `/verification-pending`, `/post-job`, `/active-job`, `/worker-kyc`, `/worker-plans`.

### Key Screens & Features
- **Explore & Worker Discovery** ([customer_home_screen.dart](mobile/lib/features/home/presentation/customer_home_screen.dart)):
  - Debounced search (`Autocomplete<ServiceCategory>`) + horizontal category filter chips (`All services` / individual categories).
  - Passes user coordinates (when available in `userProfileProvider`) to `/api/technicians/available` for distance calculation.
  - Worker detail bottom sheet and direct quotation inquiry modal (`POST /api/technicians/inquiry`).
- **Job Posting** ([post_job_screen.dart](mobile/lib/features/jobs/presentation/post_job_screen.dart)):
  - Captures GPS coordinates (`LocationService`) and reverse-geocoded area label.
  - Supports category selection, urgency (`LOW`, `MEDIUM`, `HIGH`, `EMERGENCY`), start/end dates, equipment provided, and hazard warning flags.
- **Customer & Worker Job Tabs**:
  - Both [customer_home_screen.dart](mobile/lib/features/home/presentation/customer_home_screen.dart) and [worker_home_screen.dart](mobile/lib/features/worker/presentation/worker_home_screen.dart) organize **My jobs** into three `TabBar` tabs: **Active**, **Completed**, and **Cancelled** (expired customer requests also appear under Cancelled).
- **Active Job Execution** ([active_job_screen.dart](mobile/lib/features/jobs/presentation/active_job_screen.dart)):
  - Live progress bar across `JobStatus` stages.
  - Incoming quotes list & `Accept Quote` (`PUT /api/quotes/:id/accept`).
  - 4-digit Start PIN display (client) and entry/verification (worker).
  - Before/after job photo capture (`POST /api/jobs/:id/photos`).
  - Final bill confirmation (`CUSTOMER_CONFIRMED`) and 2-way one-time rating with bilingual behavior chips & comment (`POST /api/jobs/:id/reviews`).
- **Account & Ratings** ([account_tab.dart](mobile/lib/core/widgets/account_tab.dart)):
  - Profile avatar upload (`POST /api/users/me/avatar`), name editing (`PUT /api/users/me/profile`), phone/email display, **Customer rating** and **Worker rating** cards, language selector (`en`, `si`, `ta`), role switch, and sign-out.
- **Auto-Refresh** ([auto_refresh.dart](mobile/lib/core/utils/auto_refresh.dart)):
  - `AutoRefreshController` uses `WidgetsBindingObserver` + `Timer.periodic` to poll active listings while foregrounded (`CustomerHomeScreen` 25s, `WorkerHomeScreen` 20s, `ActiveJobScreen` 15s, `NotificationsBellButton` 20s, `VerificationPendingScreen` 15s), pause when backgrounded, and refresh on app resume with a cooldown.

---

## 5. Backend API Reference

Base URL: `/api` (configurable in Flutter via `--dart-define=API_BASE_URL=...`, default `https://wedapola.ekafy.com/api`).

### Public & Health
| Method | Endpoint | Purpose |
| --- | --- | --- |
| `GET` | `/health` | Health check (`200 OK`) |
| `GET` | `/api/categories` | List ordered `service_categories` |
| `GET` | `/api/technicians/available` | Search/filter available verified technicians (`categoryId`, `latitude`, `longitude`, `radius`, `search`, `status`) |
| `POST` | `/api/technicians/inquiry` | Submit public customer inquiry |

### Auth & User Profile
| Method | Endpoint | Auth | Purpose |
| --- | --- | --- | --- |
| `POST` | `/api/auth/google` | Public | Verify Google ID token, provision user/profiles, issue JWTs |
| `POST` | `/api/auth/refresh` | Public | Exchange `refreshToken` for a new `accessToken` |
| `GET` | `/api/users/me` | JWT | Fetch user info, `customerProfile` (with `total_reviews`), and `workerProfile` |
| `PUT` | `/api/users/me/onboarding` | JWT | Save initial `name`, `phone`, `latitude`, `longitude` |
| `PUT` | `/api/users/me/profile` | JWT | Update profile `name` across profiles |
| `PUT` | `/api/users/me/availability` | JWT | Toggle worker `isAvailable` |
| `POST` | `/api/users/me/avatar` | JWT | Upload JPEG/PNG/WebP avatar (`5 MB` limit, signature-validated) |

### KYC & Notifications (`/api/kyc`)
### KYC, Notifications & Worker Monetization (`/api/kyc`, `/api/monetization`)
| Method | Endpoint | Auth | Purpose |
| --- | --- | --- | --- |
| `GET` | `/api/kyc/status` | JWT | Fetch `verification_status`, `kyc_rejection_reason`, `is_available`, and doc flags |
| `GET` | `/api/kyc/status` | JWT | Fetch `verification_status`, `kyc_rejection_reason`, `is_available`, doc flags, and monetization summary |
| `POST` | `/api/kyc/upload` | JWT | Upload private KYC document (`nic_front`, `nic_back`, `selfie`, etc., `10 MB` limit) |
| `PUT` | `/api/kyc/details` | JWT | Submit NIC, skills, bio, qualifications, HTTPS references, radius (`5–50 km`), guarantor |
| `POST` | `/api/kyc/fcm-token` | JWT | Register or update device FCM token (`worker_devices`) |
| `GET` | `/api/kyc/notifications` | JWT | Fetch latest 50 notifications for current user |
| `PATCH` | `/api/kyc/notifications/read-all` | JWT | Mark all unread notifications as read |
| `PATCH` | `/api/kyc/notifications/:id/read` | JWT | Mark a single notification as read |
| `GET` | `/api/monetization/plans` | JWT | List active credit bundles, visibility boosts, and monthly plans |
| `GET` | `/api/monetization/wallet` | JWT | Fetch worker quote credits, boost/subscription status, and recent transactions |
| `POST` | `/api/monetization/purchase` | JWT | Purchase a credit bundle, featured boost, or monthly subscription (`LANKA_QR`, `CARD`, `BANK_TRANSFER`) |

### Requests, Quotes, Jobs & Reviews (`/api`)
| Method | Endpoint | Role Context | Purpose |
| --- | --- | --- | --- |
| `POST` | `/api/requests` | `CUSTOMER` | Create service request (`startDate`/`endDate` validated) & notify nearby workers |
| `GET` | `/api/requests` | Both | Customer: own requests; Technician: open nearby requests within `radius` (1–100 km) |
| `GET` | `/api/requests/:id/quotes` | `CUSTOMER` | List quotes for a customer's request |
| `POST` | `/api/requests/:id/quotes` | `TECHNICIAN` | Submit quote (requires KYC status in `BASIC_VERIFIED`, `TRUSTED`, `PRO`) |
| `PUT` | `/api/quotes/:id/accept` | `CUSTOMER` | Accept quote, reject competing quotes, create job with 4-digit `start_pin` |
| `GET` | `/api/jobs` | Both | List jobs for current role including `client_reviewed` and `worker_reviewed` flags |
| `PATCH` | `/api/jobs/:id/status` | Both | Transition job status (`startPin` verified when moving `ARRIVED` → `IN_PROGRESS`) |
| `POST` | `/api/jobs/:id/photos` | `TECHNICIAN` | Upload private `before` or `after` job photo |
| `POST` | `/api/jobs/:id/reviews` | Both | Submit one-time rating (`1–5`), `behaviorTags`, and optional `comment` |

### Admin (`/api/admin`)
Requires `POST /api/admin/login` and `ADMIN` JWT role:
- `GET /stats`, `GET /jobs`, `GET /technicians`, `POST /technicians`, `PATCH /technicians/:id/status`
- `GET /kyc`, `GET /kyc/:id/documents/:docType` (authenticated private doc stream), `PATCH /kyc/:id/review`
- `GET /inquiries`, `PATCH /inquiries/:id/status`
- `GET /reviews/quarantine`, `PATCH /reviews/:id/status`

---

## 6. Job Lifecycle & One-Time Rating Rules

```text
REQUESTED ─▶ QUOTED ─▶ ACCEPTED ─▶ TECHNICIAN_ON_THE_WAY ─▶ ARRIVED ─▶ IN_PROGRESS ─▶ COMPLETED ─▶ CUSTOMER_CONFIRMED ─▶ REVIEWED
                          │                                                                ▲
                          └────────────────── (Customer & Worker can cancel/dispute)       │
                                            Worker marks completed; Customer confirms cash/LankaQR
```

- **Start PIN Gate**: Moving `ARRIVED` → `IN_PROGRESS` requires matching the server-generated 4-digit `start_pin`.
- **One-Time 2-Way Rating**:
  - [JobService.submitReview](src/services/JobService.ts) verifies job membership, ensures the job is `COMPLETED`, `CUSTOMER_CONFIRMED`, or `REVIEWED`, and checks `reviews` for `(job_id, reviewer_role)` so each party (customer and worker) can rate the other **at most once** per job (returns HTTP `409` on duplicate attempts).
  - Ratings `<= 2` are placed in `QUARANTINED` status for admin review; ratings `>= 3` are `PUBLISHED` immediately and update `technician_profiles` (rating, `total_reviews`, `completed_jobs_count`) or `customer_profiles.rating`.

---

## 7. Worker KYC & Private Storage

- **Document Capture**: [WorkerKycScreen](mobile/lib/features/worker/presentation/worker_kyc_screen.dart) allows both **camera capture** and **attaching existing gallery images** for `nic_front` and `nic_back` (JPEG/PNG/WebP), while `selfie` requires live camera capture.
- **Resilient Uploads**: [uploadKycDocument](mobile/lib/features/worker/data/kyc_upload_service.dart) probes `/health` and retries transient network/5xx errors up to 3 times (`kycUploadMaxAttempts = 3`) using the same local `XFile`.
- **Private Storage**: [StorageService.ts](src/services/storage/StorageService.ts) stores KYC files with `visibility = 'PRIVATE'`. Static serving on `/storage` explicitly returns `404` for any path segment starting with `kyc_` ([src/index.ts](src/index.ts#L37-L43)).

---

## 8. Push & In-App Notifications

- **Registration**: [PushNotificationService](mobile/lib/core/notifications/push_notification_service.dart) initializes automatically for authenticated users in [main.dart](mobile/lib/main.dart), requests notification permission (`POST_NOTIFICATIONS` declared in [AndroidManifest.xml](mobile/android/app/src/main/AndroidManifest.xml)), and registers the FCM registration token via `POST /api/kyc/fcm-token`. Token refresh and sign-out resets are handled automatically.
- **Android Notification Channel & Foreground Display**:
  - [MainActivity.kt](mobile/android/app/src/main/kotlin/com/ekafy/wedapola/mobile/MainActivity.kt) creates the high-importance channel `wedapola_notifications` on Android 8+ and exposes a `MethodChannel` (`com.ekafy.wedapola.mobile/notifications`) so foreground FCM messages also appear as system notifications in addition to an in-app `SnackBar` and provider invalidation.
  - [AndroidManifest.xml](mobile/android/app/src/main/AndroidManifest.xml) sets `com.google.firebase.messaging.default_notification_channel_id` to `wedapola_notifications`, and [NotificationService.ts](src/services/NotificationService.ts) dispatches Android messages with `priority: 'high'` and `channelId: 'wedapola_notifications'`.
- **In-App Center**: [NotificationsBellButton](mobile/lib/core/notifications/notifications_sheet.dart) displays an unread count badge, auto-refreshes every 20s, and opens a bottom sheet supporting single-item mark-read and **Mark all read**.

---

## 9. Database Schema Summary ([01_schema.sql](database/init/01_schema.sql))

| Table | Purpose |
| --- | --- |
| `users` | Core auth identity (`google_user_id`, `email`, `phone`, `role` `USER`/`ADMIN`, `status`) |
| `customer_profiles` | Customer display name, phone, avatar, GPS coordinates, `rating` |
| `technician_profiles` | Worker profile, bio, qualifications, NIC/KYC keys, `verification_status`, `service_radius`, `rating`, `total_reviews`, `completed_jobs_count`, `is_available` |
| `worker_devices` | FCM device tokens (`fcm_token`, `device_type`) linked to `technician_profiles` |
| `service_categories` | Localized (`en` / `si`) service taxonomy & display order |
| `technician_services` | Many-to-many link between workers and categories |
| `customer_inquiries` | Public/direct quote inquiry submissions |
| `service_requests` | Customer job requests with GPS, `start_date`/`end_date`, `urgency`, `equipment_provided`, `near_hazard` |
| `quotes` | Worker labor/material cost quotes (`PENDING`, `ACCEPTED`, `REJECTED`) |
| `jobs` | Active & historical jobs (`start_pin`, `before_photo_key`, `after_photo_key`, timestamps) |
| `job_status_history` | Audit trail of job status transitions |
| `reviews` | 2-way ratings (`CUSTOMER` / `TECHNICIAN`), `behavior_tags` JSON, `comment`, `status` (`PUBLISHED`, `QUARANTINED`, `DISPUTED`) |
| `storage_files` | File metadata (`storage_provider`, `storage_key`, `visibility`) |
| `notifications` | Persisted user notifications (`PUSH`, `IN_APP`, `is_read`) |
| `monetization_plans` | Worker credit bundles, featured search boosts, and monthly subscription plans |
| `monetization_transactions` | Starter credit grants, purchases, quote credit deductions, and admin adjustments |

---

## 10. Configuration, Build & Testing

### Environment Variables (Backend)
- **Database**: `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`
- **Auth**: `GOOGLE_CLIENT_ID`, `JWT_SECRET`, `JWT_REFRESH_SECRET`
- **Firebase Admin (FCM)**: `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY`
- **Storage**: `STORAGE_PROVIDER` (`local` | `r2` | `s3`), `LOCAL_STORAGE_PATH`, `PUBLIC_STORAGE_BASE_URL`, `R2_ACCOUNT_ID`, `S3_ENDPOINT`, `S3_BUCKET_NAME`, `S3_KYC_BUCKET_NAME`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, `S3_PUBLIC_DOMAIN`

### Android Release Signing ([build.gradle.kts](mobile/android/app/build.gradle.kts))
- Uses `mobile/android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`) when present; otherwise falls back to the debug keystore for local `flutter build apk` builds.
- Both `key.properties` and `*.jks`/`*.keystore` are excluded via [mobile/android/.gitignore](mobile/android/.gitignore).

### Verification Commands
```powershell
# Backend TypeScript build & DB migration
npm run build
npm run migrate

# Flutter static analysis & unit/widget tests
Set-Location mobile
flutter analyze
flutter test -j 1

# Android APK build
flutter build apk
```
