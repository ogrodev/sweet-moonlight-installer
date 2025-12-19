# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Moonlight streaming setup tool - a portable Tauri desktop application with a dark gaming-themed UI. Automatically configures Windows machines as either HOST (streaming server with NVIDIA GPU) or CLIENT (receiver).

## Technology Stack

- **Backend**: Tauri 1.6 (Rust)
- **Frontend**: SvelteKit 2 + TypeScript
- **Styling**: Custom CSS with dark gaming theme
- **Build Output**: Single portable Windows .exe (~5-10MB)

## Project Structure

```
moonlight-setup/
├── initial_scripts/          # Archived PowerShell scripts (reference only)
├── src-tauri/                # Rust backend
│   ├── src/
│   │   ├── main.rs          # Tauri entry point, command registration
│   │   └── commands.rs      # All Tauri commands (GPU, download, install, etc.)
│   ├── Cargo.toml           # Rust dependencies
│   ├── build.rs             # Admin manifest embedding
│   └── tauri.conf.json      # Tauri configuration
├── src/                     # Svelte frontend
│   ├── lib/
│   │   ├── components/      # UI components (MainMenu, HostSetup, etc.)
│   │   └── stores/          # Svelte stores (appState.ts)
│   ├── routes/              # SvelteKit routes
│   └── app.css              # Dark gaming theme
└── package.json
```

## Build Commands

```bash
# Install dependencies
npm install

# Development mode (hot reload)
npm run tauri:dev

# Production build (creates portable .exe)
npm run tauri:build
```

## Key Features

- **GPU Detection**: WMI query for NVIDIA GPU presence
- **Download Manager**: Streaming downloads with progress events, retry logic (3 attempts), file validation
- **Silent Installation**: MSI (via msiexec) and EXE installers
- **ZeroTier Integration**: Service management, network joining, device ID extraction
- **NVIDIA Update Blocking**: Creates read-only gfeupdate.json

## Menu Options

1. **Configure as HOST** (only if NVIDIA GPU detected) - GeForce Experience, ZeroTier, Internet Hosting Tool
2. **Configure as CLIENT** - Moonlight, ZeroTier
3. **Disable NVIDIA Updates** - Standalone update blocking
4. **Join ZeroTier Network** - Standalone network joining

## Tauri Commands (src-tauri/src/commands.rs)

| Command | Description |
|---------|-------------|
| `get_system_info()` | Windows build, admin check |
| `detect_nvidia_gpu()` | WMI GPU detection |
| `check_existing_installation(path)` | File existence check |
| `download_installer(name, url, dest)` | Streaming download with progress |
| `install_software(name, path, args)` | Silent installation |
| `find_zerotier_cli()` | Locate ZeroTier CLI |
| `join_zerotier_network(cli, network_id)` | Join network |
| `disable_nvidia_updates()` | Block GFE updates |
| `launch_application(path)` | Open external app |

## Frontend State (src/lib/stores/appState.ts)

Central Svelte store managing:
- Current view/phase
- GPU detection results
- Installation status per component
- ZeroTier network/device IDs
- Error tracking

## Language

All user-facing text is in Portuguese (Brazilian).

## Admin Privileges

The app requires administrator privileges. This is configured via Windows manifest in `build.rs` which triggers UAC prompt on launch.
