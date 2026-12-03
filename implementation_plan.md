# Wedapola Implementation Plan

## Product behavior

- Every signed-in non-admin account can use both client and worker features. The
  selected app mode changes the current workflow, not the user's account role.
- `ADMIN` remains a separate privileged role. Worker KYC approval is an explicit
  gate for worker marketplace actions; client job posting remains available.
- Workers complete basic profile details, niche skills, qualifications, and
  references, then submit a selfie and NIC images captured in-app for admin
  review. KYC files must remain private.
- R2 is the preferred KYC storage provider. If its upload fails, retry using
  the configured private Kamatera/local volume and report a failure if neither
  provider accepts the file.
- New accounts use the Google profile image as their initial avatar. Users can
  later upload a clear replacement.
- The app collects GPS coordinates with permission and computes job distances
  locally/server-side using geospatial distance calculations; Google Maps is
  not required.

## Delivery sequence

| Phase | Status | Deliverables |
| --- | --- | --- |
| 1. Unified account roles | Implemented; migration blocked because the local database is missing | Replace `CUSTOMER`/`TECHNICIAN` account roles with `USER`; keep `ADMIN` privileged; initialize both client and worker profiles; preserve worker/client mode in the app; migrate existing role data safely. |
| 2. Worker onboarding and KYC | Implemented in code; database verification blocked by missing local database | Server-side quote submission requires approved worker status. Worker profile, skills, qualifications, references, camera capture for selfie/NIC front/back, submission validation, and admin review/approval are implemented. |
| 3. Private KYC storage | Implemented in code; deployment verification pending | KYC paths are blocked from static public storage. Private R2 upload with Kamatera/local-volume fallback records the actual provider and storage key; admin review uses authenticated document access. Verify configured storage and fallback in deployment. |
| 4. Avatars | Implemented in code; database verification blocked by missing local database | Google avatar is seeded at sign-in. Authenticated users can replace it from either app mode; uploaded images are validated, stored publicly, and synchronized across both profiles. |
| 5. GPS and distance | Implemented in code; device launch verified, GPS flow pending | Job posting captures current GPS coordinates and stores an optional landmark. Workers grant location permission to fetch nearby requests; the backend calculates Haversine distance and returns jobs within the requested radius without map services. |
| 6. Verification and rollout | Partial | Backend TypeScript build, local API health, focused nearby-job model tests, and Android debug build/install/launch pass. Database-backed KYC, avatar, and GPS flows, live quote/job lifecycle integration, and deployment migration/configuration checks remain. The local app account authenticates, but the configured database is missing and cannot be created by that account. The existing Flutter widget smoke test still fails on its stale counter expectation. |

## Implementation notes and constraints

- Existing accounts need a data-preserving role migration; profile creation must
  not overwrite names, contact details, or KYC status already on file.
- The mobile app's selected client/worker mode is request context only; it must
  never grant admin privileges or bypass KYC.
- Camera capture is required for KYC identity images. Gallery upload is not an
  acceptable substitute for those documents.
- Private KYC files must never be exposed through the static `/storage` route or
  public object URLs.
- Deployment still needs confirmed Kamatera volume settings, Cloudflare R2
  credentials, and admin KYC-review access policy before production rollout.
- `scripts/migrate.js` must be run during deployment. The local migration has
  not run because `db_tenant_wedapola` does not exist. The app account
  authenticates but has no global database-creation privilege.
- Flutter analysis has no errors in the changed worker screens; it reports
  deprecated-import infos. The existing widget smoke test still expects a
  counter value not rendered by the app and was not changed as part of this
  work.
- Local API health responds successfully without a database. MariaDB is
  running and the app account authenticates, but the configured database is
  missing; create it with a MariaDB admin account before running migrations or
  database-backed flows. The debug app is installed on the connected Android
  phone with USB API forwarding; no app-specific Android runtime crash was
  detected.
  Camera, location, KYC, avatar, and GPS workflows still need end-to-end
  verification after database access is restored. Android location permissions
  are declared for foreground use only.
- Job creation and nearby-job discovery now use the API, but quote submission,
  quote acceptance, and subsequent job lifecycle actions still include
  demo-only mobile behavior and need a separate integration pass.
