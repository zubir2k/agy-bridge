# agy-bridge

[![GitHub Release](https://img.shields.io/github/release/zubir2k/agy-bridge.svg)](https://github.com/zubir2k/agy-bridge/releases/)

Local HTTP bridge connecting [Home Assistant Antigravity Assist](https://github.com/zubir2k/homeassistant-agy-assist) to your running **Antigravity Desktop** app or **`agy` CLI** (`agy -p`).

> [!IMPORTANT]
> **Co-Location Requirement:** `agy-bridge` (whether `AgyAssistBridge.exe` on Windows or the `ghcr.io/zubir2k/agy-bridge` Docker container) **must run on the same machine** as Antigravity Desktop or `agy` CLI, because it communicates over `localhost` and reads local daemon/transcript files.

## Option A: Windows System Tray (`AgyAssistBridge.exe`)

1. Download `AgyAssistBridge-windows.zip` from [GitHub Releases](https://github.com/zubir2k/agy-bridge/releases/) (requires Node.js 18+ in `PATH`) and extract it.
2. Run `AgyAssistBridge.exe` (runs silently in the Windows System Tray—no console window).
3. Right-click the tray icon to:
   - **Copy Bridge URL & Token** (auto-generated in `~/.agy-assist-bridge.json`)
   - **Start with Windows**
   - **Reset Bearer Token**
4. Allow inbound TCP port `8766` in Windows Firewall from your Home Assistant IP.

## Option B: macOS Menu Bar App (`AgyAssistBridge-macos.dmg`)

1. Download `AgyAssistBridge-macos.dmg` from [GitHub Releases](https://github.com/zubir2k/agy-bridge/releases/) (requires Node.js 18+ installed via Homebrew or `nodejs.org`).
2. Open the `.dmg` and drag **Antigravity Assist Bridge** (`AgyAssistBridge.app`) into **Applications**.
3. On first launch, if macOS Gatekeeper warns about an unsigned developer, right-click `AgyAssistBridge.app` → **Open** (or run `xattr -cr /Applications/AgyAssistBridge.app`).
4. Click the **A** icon in your macOS menu bar to copy the **Bridge URL & Token**.

## Option C: Docker (`ghcr.io/zubir2k/agy-bridge`) for `agy` CLI

> [!IMPORTANT]
> The container **must** be deployed on the **same host** where `agy` CLI and `~/.gemini` live, mounting the binary and state directory into the container.

```yaml
services:
  agy-bridge:
    image: ghcr.io/zubir2k/agy-bridge:latest
    container_name: agy-bridge
    restart: unless-stopped
    ports:
      - "8766:8766"
    environment:
      - AGY_BRIDGE_BACKEND=cli
      - AGY_BRIDGE_TOKEN=change-me-to-a-long-random-secret
      - AGY_BRIDGE_CONFIG=/root/.agy-assist-bridge.json
    volumes:
      - /usr/local/bin/agy:/usr/local/bin/agy:ro
      - ~/.gemini:/root/.gemini
```

## Endpoints

| Method | Path | Auth | Description |
| :--- | :--- | :--- | :--- |
| `GET` | `/health` | No | Bridge & Antigravity Desktop status |
| `GET` | `/v1/ping` | Bearer | Authenticated connectivity check + model list |
| `GET` | `/v1/models` | Bearer | List available Desktop & CLI models |
| `POST` | `/v1/assist` | Bearer | Conversation / AI Data Task (`desktop`, `cli`, or `auto`) |
| `POST` | `/v1/generate-image` | Bearer | AI Image Task (returns base64 image) |

## Environment Variables

| Variable | Default | Description |
| :--- | :--- | :--- |
| `AGY_BRIDGE_PORT` | `8766` | HTTP listening port |
| `AGY_BRIDGE_HOST` | `0.0.0.0` | Bind address |
| `AGY_BRIDGE_TOKEN` | *(auto-generated)* | Bearer token for `/v1/*` endpoints |
| `AGY_BRIDGE_BACKEND` | `auto` | Default backend (`auto`, `desktop`, `cli`) |
| `AGY_BRIDGE_MODEL` | `default` | Default model |
| `AGY_CLI_EXE` | `agy` / `agy.exe` | Path to `agy` CLI executable |

## License

[MIT License](LICENSE)
