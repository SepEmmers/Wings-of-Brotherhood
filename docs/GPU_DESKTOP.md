# GPU Desktop Remote Offload Guide (`gpu-desktop`)

Use this guide whenever an agent needs heavy GPU compute (neural audio generation via **Mirli / Stable Audio 3.0**, **ComfyUI / AI 3D mesh generation**, **Blender Cycles baking/rendering**, local LLMs, etc.) without saturating the dev laptop.

## 1. Topology & SSH Access

| Role | Hostname / Alias | LAN IP | Tailscale IP / MagicDNS | User | Hardware / Notes |
|---|---|---|---|---|---|
| Dev Laptop (Repo + Godot + Antigravity) | local | `192.168.68.59` | — | `seppi` | Primary workspace (`Temeraire game`) |
| **GPU Desktop** | `gpu-desktop` / `gpu-desktop-ts` (`DESKTOP-SKRU4SD`) | `192.168.68.58` | `100.80.94.2` (`gpu-desktop.tailb1e64f.ts.net`) | `seppi` | **RTX 3070 Ti (8 GB VRAM)**, Node v24.14, Python 3.10, Docker, OpenSSH Server (LAN `192.168.68.0/22` + Tailscale `100.64.0.0/10`), Tailscale unattended service. Mirli installed at `C:\Users\seppi\mirli-server`. |

SSH aliases are configured in `C:\Users\seppi\.ssh\config` using key `C:\Users\seppi\.ssh\id_ed25519`:
- **`gpu-desktop`** / **`gpu-desktop-ts`** — remote command execution, `nvidia-smi`, `scp`, installing/launching GPU services (LAN vs. Tailscale from outside the home network).
- **`gpu-mirli-tunnel`** / **`gpu-mirli-tunnel-ts`** — dedicated encrypted local port-forward (`127.0.0.1:17494` → `gpu-desktop:127.0.0.1:17494`).

### Quick Health Check (Run First)
```powershell
ssh -o BatchMode=yes -o ConnectTimeout=5 gpu-desktop "hostname; nvidia-smi --query-gpu=name,memory.total,memory.free --format=csv,noheader"
# Or from outside the home LAN (over Tailscale):
ssh -o BatchMode=yes -o ConnectTimeout=5 gpu-desktop-ts "hostname; nvidia-smi --query-gpu=name,memory.total,memory.free --format=csv,noheader"
```
If SSH times out or is refused (port 22 closed), the one-time desktop bootstrap has not been run yet — run `tools\audio\setup_gpu_desktop.ps1` in an **Administrator PowerShell** on the GPU desktop.

## 2. Security & Port-Forwarding Pattern (For Any GPU Service)

Keep all AI/GPU services bound to **`127.0.0.1`** on the GPU desktop (no `0.0.0.0` exposure, no token/CORS/DNS-rebinding headaches), and tunnel only what you need over encrypted SSH:

```powershell
# Generic ad-hoc tunnel pattern
ssh -N -L 127.0.0.1:<LOCAL_PORT>:127.0.0.1:<REMOTE_PORT> gpu-desktop
```

| Service | Remote Port | Purpose | Helper / Entry Point |
|---|---|---|---|
| **Mirli (Soundbox)** | `17494` | Local Stable Audio 3.0 SFX + Stable Audio 3.0 Small Music + 53-tool MCP (`/mcp`) & HTTP API (`/api/render`) | `tools\audio\connect_gpu_mirli.ps1` |
| **ComfyUI / AI 3D** | `8188` | AI 3D mesh & texture generation (`tools/ai_3d_pipeline/`) | `ssh -N -L 8188:127.0.0.1:8188 gpu-desktop` |
| **Ollama / Local LLM** | `11434` | Local inference if needed | `ssh -N -L 11434:127.0.0.1:11434 gpu-desktop` |
| **Blender Cycles / Bake** | SSH/SCP | Heavy Cycles lightmap/normal bakes | Copy `.blend` via `scp`, run `blender -b`, `scp` outputs back |

## 3. Mirli AI Audio Workflow (MCP + Batch Pipeline)

1. **Antigravity MCP Config:** `~/.gemini/config/mcp_config.json` already registers:
   ```json
   "mirli": { "url": "http://127.0.0.1:17494/mcp" }
   ```
2. **Bring Up the Tunnel & Verify Mirli:**
   ```powershell
   powershell -ExecutionPolicy Bypass -File tools\audio\connect_gpu_mirli.ps1
   ```
   To tear down the background tunnel later:
   ```powershell
   powershell -ExecutionPolicy Bypass -File tools\audio\connect_gpu_mirli.ps1 -StopTunnel
   ```
3. **Batch Foley & Ambience Overhaul (`data/audio/sound_manifest.json`):**
   ```powershell
   # Check connected Mirli models and commercial licenses
   python tools/audio/overhaul_audio.py --check

   # Generate a single category (footsteps, combat, world, craft, dragon, movement, sandbox, ui, voices, ambience, motif, music, stinger)
   python tools/audio/overhaul_audio.py --category footsteps

   # Full overhaul (resumable; uses Stable Audio 3.0 SFX for foley/ambience and Stable Audio 3.0 Small Music for soundtrack/stingers)
   python tools/audio/overhaul_audio.py
   ```
   - Outputs 44.1 kHz 16-bit stereo WAVs (leading-silence trimmed, normalized, seamless equal-power crossfaded loops for ambience & full soundtrack tracks) into `assets/audio/sfx/<id>/`, `assets/audio/music/`, and `assets/audio/`.
   - Auto-generates Godot 4.3 **`AudioStreamRandomizer`** `.tres` banks in `assets/audio/randomizers/<id>.tres` (`playback_mode = 0` = `PLAYBACK_RANDOM_NO_REPEATS`, subtle pitch & volume jitter), loaded automatically by `scripts/SoundManager.gd`.

## 4. Agent Best Practices & Gotchas
- **Serialize VRAM-Heavy Jobs:** Do not run Mirli audio diffusion, ComfyUI 3D generation, and Blender Cycles concurrently on the GPU desktop — check `nvidia-smi` free VRAM before starting a second job.
- **No Unattended Remote File Paths:** Mirli MCP tools return filesystem paths on the *desktop* (`C:\Users\seppi\.mirli\...`). Either fetch WAVs over the tunnel (`POST /api/render` or `GET http://127.0.0.1:17494/files/<SOUND_ID>.wav`) or pull via `scp gpu-desktop:"<path>" <local_dest>`.
- **DHCP IP Drift:** If the LAN IP (`192.168.68.58`) changes after a router reboot, update `HostName` in `C:\Users\seppi\.ssh\config` (or use `gpu-desktop-ts` / `100.80.94.2` over Tailscale, which never changes with DHCP).
- **Always Sync Into Repo & Verify:** After pulling generated audio/3D/texture assets onto the laptop, run Godot headless `--import` and `powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1`.
