# Developer handoff

## Current runtime

`work/form-local/unified-server.mjs` serves `public/unified.html`, the frontend modules, and the same-origin API. `unified-backend.mjs` applies SQL migrations from the sibling `work/form-server/drizzle/` directory and adapts shared API handlers to SQLite and private disk photo storage.

Browser pairing uses Secure/HttpOnly cookies on HTTPS and SameSite=Strict. Remembered browser sessions store token hashes and expiration in SQLite and survive service restarts. Oura's cross-site return uses an explicit same-site continuation rather than relaxing cookie protection. Native Health requests use separately paired bearer authentication. Host/origin checks remain enabled.

Private runtime data defaults to `work/form-local/data/unified/` for development and lives in the installed Application Support runtime for background services. `FORM_DATA_DIR` can select another private location. Optimistic revisions and merge-conflict retention protect concurrent browser saves.

## AI and images

`ai-provider.mjs` selects local Ollama or optional separately authenticated Hermes. `fitness-ai.mjs` validates image uploads and structured nutrition estimates. `workout-ocr.mjs` invokes the compiled Mac Vision text reader with a deadline and single-reader guard. Its source is `native/workout-text.swift`; rebuild it on the target Mac. Uploaded screenshot bytes are passed to the reader and are not retained as workout images.

Progress photos use the private `/api/photos` API. Selected coach photo IDs are resolved server-side; arbitrary image URLs are not fetched. Coach context is user-controlled and bounded, and completed conversation turns are stored in SQLite. Optional vision-model requests can time out; native OCR is the reliable screenshot path.

## Source layout and limits

- `work/form-server/` retains the original Sites/Vinext application, dependency lockfile, shared backend modules, assets and migrations. Hosted deployment requires its own environment, private identity/access configuration and storage bindings; existing Site IDs and credentials are intentionally omitted.
- `outputs/FormHealthBridge/` contains the SwiftUI/HealthKit app and WorkoutKit queue/scheduling support. Signing, background delivery, Watch scheduling and real microphone permissions require physical-device validation.
- The original bundled training-program definitions remain source content. Imported personal records and precise route catalogs are omitted.
- This handoff does not vendor the Hermes codebase, Python environments, model weights, or previously generated deployment archives.

## Verification

Run `npm test` from the repository root. It covers input validation, nutrition bounds, embedded image restrictions, browser pairing and expiry, Oura return continuation, remembered sessions, SQLite persistence, merge conflicts, native authentication and photos. Additional hosted backend tests are under `work/form-server/tests/`.

The source was exercised in isolated mobile browser workflows for reviewed screenshot imports, voice transcription events, meal estimation/review, cross-browser photos and explicit coach context. Real Mac screenshot recognition, a local text-model meal estimate, the private installed dashboard, and existing wearable connections were checked. Synthetic browser tests do not prove actual microphone permission or every Watch/device behavior. No personal data is bundled as a test fixture.
