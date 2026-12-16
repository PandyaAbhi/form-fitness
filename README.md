# Form

An iPhone-first personal fitness web app with a Mac-hosted backend and an iPhone Health Bridge. It brings training, Oura sleep/recovery, Apple Health activity, optional food logging, private progress photos, and contextual AI coaching together.

This repository contains source code and instructions. It does **not** contain the owner's health records, photos, credentials, signed iPhone app, local AI models, or database backups. Cloning it creates a separate installation; it does not connect to the owner's running app.

## Start here

- [Set up the Mac app and AI](docs/SETUP.md)
- [Build, install, and pair the iPhone Health Bridge](docs/IPHONE-BRIDGE.md)
- [Daily usage guide](docs/USER-GUIDE.md)
- [Architecture, known limits, and developer handoff](docs/ARCHITECTURE.md)
- [Share this private repository](docs/SHARING.md)

## Included

| Component | Location |
| --- | --- |
| Current Mac app, backend, and frontend | `work/form-local/` |
| Original hosted web-app source, shared API modules, and database migrations | `work/form-server/` |
| Native iPhone Health Bridge and Watch workout scheduling | `outputs/FormHealthBridge/` |
| Setup helper | `scripts/setup-local.mjs` |
| Backend and security tests | `work/form-local/tests/` |

The current application entry point is **`work/form-local/unified-server.mjs`**. The older `server.mjs` and original hosted app are retained as source/reference; do not confuse their data stores with the unified app.

## Quick local development

Requirements: Node.js 22.16 or newer. macOS with Xcode command-line tools is required for the native screenshot reader. Full iPhone setup additionally needs Xcode, an Apple signing account, a physical iPhone, and Health permissions.

```sh
npm run setup
npm test
npm start
```

Open `http://127.0.0.1:5780`. The server prints a newly generated private pairing code. This loopback HTTP mode is for development on the Mac; use the HTTPS setup guide for iPhone access.

Local AI requires a separately installed Ollama service and models. Oura and Apple Health require explicit authorization. The app can launch without these integrations; their availability must not be inferred from sample/demo UI content.

## Privacy and operational limits

- Private code access does not grant access to the running app or its health records.
- Keep `data/`, environment files, tokens, certificates, model caches, signing material, and exports out of Git.
- Photos are stored on the Mac and included in AI requests only when explicitly selected for a question. The selected provider determines whether AI processing stays local.
- Browser speech recognition may use the browser/platform speech service. Actual iPhone microphone permission and dictation require on-device testing.
- Nutrition and image-derived output are estimates requiring review. Photos do not measure body composition.
- The Mac must stay awake and online for phone access. iOS controls background Health delivery; exact intervals are not guaranteed.
- Optional vision-model responses can be slow or time out. Workout screenshots use the Mac's native text reader instead.

No license grant has been added. Third-party dependencies retain their own licenses and notices.
