# Mac app setup

## 1. Clone and prepare

Clone this private repository using your GitHub account after accepting the collaborator invitation. In its root:

```sh
npm run setup
npm test
```

`setup` compiles the native screenshot reader into the ignored `work/form-local/bin/` directory. It does not download AI models or sign the iPhone app.

For local development:

```sh
npm start
```

Open `http://127.0.0.1:5780` and enter the code printed by the server. The first start creates a fresh SQLite database and credentials under `work/form-local/data/unified/`. These are ignored by Git. Do not reuse another installation's database encryption keys or browser pairing code.

## 2. Local AI

Install Ollama from its official distribution separately. Run its local service on `127.0.0.1:11434` and download the configured models:

```sh
ollama pull qwen2.5:3b
ollama pull qwen3-vl:4b
```

If needed, start `ollama serve` in another terminal. The default text model is `qwen2.5:3b`. Before starting the Form server, set `FORM_OLLAMA_VISION_MODEL=qwen3-vl:4b` to enable optional image requests. `FORM_OLLAMA_MODEL` can select another compatible text model. Vision requests may take much longer than text.

The optional Hermes adapter expects a separately installed and authenticated Hermes gateway at `127.0.0.1:8642`, with `API_SERVER_KEY` in the `.env` inside `HERMES_HOME`. Hermes, its sessions, and its Python environments are not bundled. Local Ollama works independently; there is no automatic paid fallback.

## 3. HTTPS for iPhone

Stop the development server. Set `FORM_PHONE_HOST` to your Mac's actual LAN IPv4 address, then create fresh local TLS material:

```sh
export FORM_PHONE_HOST=YOUR_LAN_IP
sh work/form-local/scripts/create-local-https.sh
sh work/form-local/scripts/start-unified.sh
```

For LAN-only access, the iPhone must trust the generated Form CA and be on the same network. The `setup-server.mjs` service provides the certificate instructions/profile. Never distribute the CA private key.

The existing remote-access helper supports a private Tailscale HTTPS origin. Install and sign into Tailscale on both devices, keep them connected, and configure Serve using:

```sh
node work/form-local/scripts/enable-remote-access.mjs
```

This helper is designed for the installed LaunchAgent runtime and may require enabling HTTPS/Serve in Tailscale. Read the code before using it in a different service arrangement. It does not enable public Funnel access. A Tailscale HTTPS address does not need the local CA trusted on the phone.

For a manual service arrangement, set `FORM_PUBLIC_ORIGIN` to the exact HTTPS origin and reverse proxy it to the configured app port. Do not expose the service publicly without separately reviewing access and deployment requirements.

## 4. Oura

Copy `work/form-server/.env.example` to the ignored `work/form-server/.env.oura.local`. Set your own Oura application client ID and secret. The Mac backend creates its own token encryption key in its private secrets file.

Register the exact redirect in your Oura developer application:

```text
https://YOUR_FORM_HOST/api/oura/callback
```

Keep any old redirect needed by a previous installation. Restart Form after changing server credentials, open Data & privacy → Oura sleep & recovery, and authorize. On the return page, choose **Finish connecting Oura** when shown, then refresh recovery. Tokens are stored encrypted on your Mac; never commit them.

## 5. Background runtime

The original app uses `~/Library/Application Support/Form/runtime/` because macOS may block background jobs that execute in Documents. `work/form-local/scripts/install-runtime.py` copies the source there while preserving an existing installed database. Its LaunchAgent templates use placeholders expanded by the installer.

Before using this advanced installer, compile the screenshot reader and configure TLS, the app address, model locations, and any optional Hermes integration. The installer prepares LaunchAgent files; service loading/bootstrapping must be done for the current user. Do not overwrite an existing runtime with another person's data.

Start with foreground local development first. Avoid changing the owner's running installation simply to review this repository.
