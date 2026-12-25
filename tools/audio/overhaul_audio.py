#!/usr/bin/env python3
"""
Mirli (Stable Audio 3.0 SFX) Automated Game Audio Overhaul Pipeline
===================================================================
Reads `data/audio/sound_manifest.json`, renders realistic 44.1 kHz stereo foley
variations and seamless ambience loops via Mirli's local/tunneled HTTP API
(`http://127.0.0.1:17494`), applies studio DSP cleanup (leading-silence trim,
click-free micro-fades, peak/RMS normalization, equal-power circular loop
crossfades), writes Godot 4.3 `AudioStreamRandomizer` `.tres` banks, and
optionally triggers Godot headless `--import`.

Usage:
    python tools/audio/overhaul_audio.py --check
    python tools/audio/overhaul_audio.py --dry-run
    python tools/audio/overhaul_audio.py --category footsteps
    python tools/audio/overhaul_audio.py --filter sfx_step_cobble,sfx_door
    python tools/audio/overhaul_audio.py --force
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
import shutil
import struct
import subprocess
import sys
import time
import wave
from pathlib import Path
from typing import Any

import numpy as np
import requests
from scipy.signal import resample_poly

REPO_ROOT = Path(__file__).resolve().parents[2]
MANIFEST_PATH = REPO_ROOT / "data" / "audio" / "sound_manifest.json"
AUDIO_ROOT = REPO_ROOT / "assets" / "audio"
SFX_DIR = AUDIO_ROOT / "sfx"
MUSIC_DIR = AUDIO_ROOT / "music"
RAND_DIR = AUDIO_ROOT / "randomizers"
STATE_PATH = AUDIO_ROOT / ".mirli_manifest_state.json"

TARGET_SR = 44100


def _prompt_hash(entry: dict[str, Any], model_id: str) -> str:
    payload = json.dumps(
        {
            "id": entry["id"],
            "kind": entry["kind"],
            "model": model_id,
            "prompt": entry["prompt"],
            "negative_prompt": entry.get("negative_prompt", ""),
            "duration_s": entry.get("duration_s", 1.0),
            "variations": entry.get("variations", 1),
        },
        sort_keys=True,
    )
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()[:16]


def load_wav_bytes(raw: bytes) -> tuple[np.ndarray, int]:
    """Decode WAV bytes (16-bit PCM, 24-bit PCM, or 32-bit float) into float32 (N, C)."""
    bio = io.BytesIO(raw)
    if len(raw) < 44 or raw[:4] != b"RIFF" or raw[8:12] != b"WAVE":
        raise ValueError("Response is not a valid RIFF/WAVE file")

    pos = 12
    fmt_tag = 1
    channels = 1
    sample_rate = TARGET_SR
    bits_per_sample = 16
    data_chunk = b""

    while pos + 8 <= len(raw):
        cid = raw[pos : pos + 4]
        clen = struct.unpack_from("<I", raw, pos + 4)[0]
        cstart = pos + 8
        cend = min(len(raw), cstart + clen)
        if cid == b"fmt ":
            fmt_tag, channels, sample_rate, _, _, bits_per_sample = struct.unpack_from("<HHIIHH", raw, cstart)
        elif cid == b"data":
            data_chunk = raw[cstart:cend]
            break
        pos = cstart + clen + (clen % 2)

    if not data_chunk:
        raise ValueError("WAV file missing data chunk")

    if fmt_tag == 3 and bits_per_sample == 32:
        audio = np.frombuffer(data_chunk, dtype=np.float32).copy()
    elif fmt_tag == 1 and bits_per_sample == 16:
        audio = np.frombuffer(data_chunk, dtype=np.int16).astype(np.float32) / 32768.0
    elif fmt_tag == 1 and bits_per_sample == 24:
        b = np.frombuffer(data_chunk, dtype=np.uint8)
        n_samp = len(b) // 3
        b = b[: n_samp * 3].reshape(n_samp, 3)
        ints = (b[:, 0].astype(np.int32)) | (b[:, 1].astype(np.int32) << 8) | (b[:, 2].astype(np.int32) << 16)
        ints = np.where(ints >= 0x800000, ints - 0x1000000, ints)
        audio = ints.astype(np.float32) / 8388608.0
    elif fmt_tag == 1 and bits_per_sample == 32:
        audio = np.frombuffer(data_chunk, dtype=np.int32).astype(np.float32) / 2147483648.0
    else:
        # Fallback to standard wave module
        bio.seek(0)
        with wave.open(bio, "rb") as wf:
            channels = wf.getnchannels()
            sample_rate = wf.getframerate()
            frames = wf.readframes(wf.getnframes())
            audio = np.frombuffer(frames, dtype=np.int16).astype(np.float32) / 32768.0

    n_frames = len(audio) // channels
    audio = audio[: n_frames * channels].reshape(n_frames, channels)
    if sample_rate != TARGET_SR:
        from math import gcd

        g = gcd(sample_rate, TARGET_SR)
        audio = resample_poly(audio, TARGET_SR // g, sample_rate // g, axis=0).astype(np.float32)
        sample_rate = TARGET_SR
    return audio, sample_rate


def save_wav_16bit(path: Path, audio: np.ndarray, sample_rate: int = TARGET_SR) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    clipped = np.clip(audio, -0.9999, 0.9999)
    pcm = (clipped * 32767.0).astype(np.int16)
    channels = 1 if pcm.ndim == 1 else pcm.shape[1]
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(channels)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(pcm.tobytes())


def apply_micro_fades(audio: np.ndarray, sr: int, fade_in_ms: float = 3.0, fade_out_ms: float = 15.0) -> np.ndarray:
    out = audio.copy()
    n = out.shape[0]
    fi = min(n // 2, max(1, int(sr * fade_in_ms / 1000.0)))
    fo = min(n // 2, max(1, int(sr * fade_out_ms / 1000.0)))
    in_env = 0.5 * (1.0 - np.cos(np.linspace(0.0, np.pi, fi, dtype=np.float32)))[:, None]
    out_env = 0.5 * (1.0 + np.cos(np.linspace(0.0, np.pi, fo, dtype=np.float32)))[:, None]
    out[:fi] *= in_env
    out[-fo:] *= out_env
    return out


def remove_dc_offset(audio: np.ndarray) -> np.ndarray:
    return audio - np.mean(audio, axis=0, keepdims=True)


def process_sfx(
    audio: np.ndarray,
    sr: int,
    max_trimmed_s: float | None = None,
    target_peak_db: float = -2.0,
    lead_thresh_db: float = -40.0,
    tail_thresh_db: float = -52.0,
) -> np.ndarray:
    """Trim leading/trailing silence, normalize peak, and apply click-free cosine micro-fades."""
    audio = remove_dc_offset(audio)
    mono_abs = np.max(np.abs(audio), axis=1)
    peak = float(np.max(mono_abs)) if len(mono_abs) else 0.0
    if peak < 1e-6:
        return audio

    # Compute short sliding-window envelope (5 ms) relative to clip peak
    win = max(1, int(sr * 0.005))
    kernel = np.ones(win, dtype=np.float32) / float(win)
    env = np.convolve(mono_abs, kernel, mode="same")

    lead_thresh = peak * (10.0 ** (lead_thresh_db / 20.0))
    tail_thresh = peak * (10.0 ** (tail_thresh_db / 20.0))

    above_lead = np.where(env >= lead_thresh)[0]
    above_tail = np.where(env >= tail_thresh)[0]

    start_idx = max(0, int(above_lead[0]) - int(sr * 0.008)) if len(above_lead) else 0
    end_idx = min(audio.shape[0], int(above_tail[-1]) + int(sr * 0.065)) if len(above_tail) else audio.shape[0]
    min_samples = int(sr * 0.11)
    if end_idx - start_idx < min_samples:
        end_idx = min(audio.shape[0], start_idx + min_samples)
        if end_idx - start_idx < min_samples:
            start_idx = max(0, end_idx - min_samples)
    if end_idx <= start_idx + int(sr * 0.04):
        start_idx = 0
        end_idx = audio.shape[0]

    trimmed = audio[start_idx:end_idx]
    if max_trimmed_s is not None:
        max_samples = int(sr * max_trimmed_s)
        if trimmed.shape[0] > max_samples:
            trimmed = trimmed[:max_samples]

    # Normalize to target peak dBFS
    t_peak = float(np.max(np.abs(trimmed)))
    if t_peak > 1e-6:
        target_lin = 10.0 ** (target_peak_db / 20.0)
        trimmed = trimmed * (target_lin / t_peak)

    return apply_micro_fades(trimmed, sr, fade_in_ms=3.0, fade_out_ms=18.0)


def process_seamless_loop(
    audio: np.ndarray,
    sr: int,
    target_s: float = 16.0,
    crossfade_s: float = 2.0,
    target_rms_db: float = -20.0,
) -> np.ndarray:
    """Create a click-free seamless ambience loop using equal-power circular crossfade."""
    audio = remove_dc_offset(audio)
    edge_trim = int(sr * 0.45)
    if audio.shape[0] > int(sr * (target_s + crossfade_s)) + 2 * edge_trim:
        audio = audio[edge_trim:-edge_trim]

    xfade_n = int(sr * crossfade_s)
    target_n = int(sr * target_s)

    if audio.shape[0] < target_n + xfade_n:
        # Adjust target length to fit available audio while preserving crossfade
        target_n = max(int(sr * 4.0), audio.shape[0] - xfade_n)

    body = audio[:target_n].copy()
    tail = audio[target_n : target_n + xfade_n].copy()

    # Equal-power crossfade tail into beginning of body
    t = np.linspace(0.0, 0.5 * np.pi, xfade_n, dtype=np.float32)[:, None]
    fade_in = np.sin(t)
    fade_out = np.cos(t)
    body[:xfade_n] = body[:xfade_n] * fade_in + tail * fade_out

    # Normalize RMS safely with gentle soft-knee peak limiting so transient-heavy
    # loops (hearth crackles, forge embers, water splashes) stay warm and audible.
    rms = float(np.sqrt(np.mean(body**2)))
    if rms > 1e-6:
        gain = (10.0 ** (target_rms_db / 20.0)) / rms
        body = body * gain
        knee = 10.0 ** (-6.0 / 20.0)
        ceil = 10.0 ** (-2.0 / 20.0)
        mag = np.abs(body)
        over = mag > knee
        if np.any(over):
            headroom = ceil - knee
            body[over] = np.sign(body[over]) * (
                knee + headroom * np.tanh((mag[over] - knee) / headroom)
            )

    return body


def process_music_stinger(
    audio: np.ndarray,
    sr: int,
    max_trimmed_s: float | None = None,
    target_peak_db: float = -2.0,
) -> np.ndarray:
    """Cleanly trim and master a non-looping musical motif or stinger."""
    return process_sfx(
        audio,
        sr,
        max_trimmed_s=max_trimmed_s,
        target_peak_db=target_peak_db,
        lead_thresh_db=-48.0,
        tail_thresh_db=-58.0,
    )


def write_randomizer_tres(
    sound_id: str,
    rel_wav_paths: list[str],
    random_pitch: float = 1.08,
    random_volume_db: float = 1.5,
) -> Path:
    """Write a native Godot 4.3 AudioStreamRandomizer .tres pointing to all variations."""
    RAND_DIR.mkdir(parents=True, exist_ok=True)
    tres_path = RAND_DIR / f"{sound_id}.tres"
    load_steps = len(rel_wav_paths) + 1
    lines = [
        f'[gd_resource type="AudioStreamRandomizer" load_steps={load_steps} format=3]',
        "",
    ]
    for idx, res_path in enumerate(rel_wav_paths, start=1):
        lines.append(f'[ext_resource type="AudioStream" path="{res_path}" id="{idx}_v{idx}"]')
    lines.extend(
        [
            "",
            "[resource]",
            "playback_mode = 0",
            f"random_pitch = {random_pitch:.3f}",
            f"random_volume_offset_db = {random_volume_db:.3f}",
            f"streams_count = {len(rel_wav_paths)}",
        ]
    )
    for idx in range(len(rel_wav_paths)):
        lines.append(f'stream_{idx}/stream = ExtResource("{idx + 1}_v{idx + 1}")')
    lines.append("")
    tres_path.write_text("\n".join(lines), encoding="utf-8")
    return tres_path


def resolve_model_for_group(
    models: list[dict[str, Any]],
    preferred: list[str],
    forced_model: str | None,
    group: str = "sfx",
) -> str:
    by_id = {m["id"]: m for m in models}

    if forced_model:
        if forced_model not in by_id:
            raise RuntimeError(f"Requested model '{forced_model}' not found in Mirli catalog.")
        return forced_model

    ready_statuses = {"installed", "loaded", "ready"}
    for mid in preferred:
        if mid in by_id and by_id[mid].get("status") in ready_statuses:
            return mid

    target_cat = "music" if group == "music" else "sfx"
    candidates = [
        m
        for m in models
        if m.get("status") in ready_statuses and m.get("task") == "gen" and m.get("category") == target_cat
    ]
    if candidates:
        candidates.sort(key=lambda m: ("stable-audio-3" not in m["id"], "stable-audio" not in m["id"]))
        return candidates[0]["id"]

    for mid in preferred:
        if mid in by_id:
            return mid

    fallback = [m for m in models if m.get("category") == target_cat and m.get("task") == "gen"]
    if fallback:
        return fallback[0]["id"]

    raise RuntimeError(f"No {target_cat} generation models found in Mirli catalog.")


def fetch_models(base_url: str) -> list[dict[str, Any]]:
    r = requests.get(f"{base_url}/api/models", timeout=10)
    r.raise_for_status()
    return r.json()


def render_clip(
    base_url: str,
    model_id: str,
    prompt: str,
    negative_prompt: str,
    duration_s: float,
    seed: int | None = None,
    timeout_s: int = 300,
) -> tuple[bytes, str]:
    payload: dict[str, Any] = {
        "model": model_id,
        "prompt": prompt,
        "duration_s": float(duration_s),
        "keep": True,
    }
    if negative_prompt:
        payload["negative_prompt"] = negative_prompt
    if seed is not None:
        payload["seed"] = int(seed)

    for attempt in range(1, 7):
        resp = requests.post(f"{base_url}/api/render", json=payload, timeout=timeout_s)
        if resp.status_code == 200:
            sound_id = resp.headers.get("X-Soundbox-Sound-Id", "")
            return resp.content, sound_id
        if resp.status_code == 429 and attempt < 6:
            wait_s = 6 * attempt
            print(f"         [rate-limit 429] waiting {wait_s}s before retry {attempt}/5...", flush=True)
            time.sleep(wait_s)
            continue
        raise RuntimeError(f"Mirli /api/render failed ({resp.status_code}): {resp.text[:500]}")
    raise RuntimeError("Mirli /api/render exhausted retries.")


def run_godot_import() -> None:
    resolve_ps1 = REPO_ROOT / "tools" / "resolve_godot.ps1"
    if not resolve_ps1.exists():
        print("[warn] tools/resolve_godot.ps1 not found; skipping Godot headless import.")
        return
    print("\n[Godot] Triggering headless resource import so .wav and .tres files register cleanly...")
    cmd = [
        "powershell",
        "-ExecutionPolicy",
        "Bypass",
        "-Command",
        f". '{resolve_ps1}'; $g = Resolve-WotbGodot -RepoRoot '{REPO_ROOT}'; if ($g) {{ & $g --headless --path '{REPO_ROOT}' --import --quit }}",
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, timeout=180)
    if res.returncode != 0:
        print(f"[warn] Godot --import exited {res.returncode}: {res.stderr[:400]}")
    else:
        print("[Godot] Headless import complete.")


def main() -> int:
    parser = argparse.ArgumentParser(description="Mirli Stable Audio 3.0 SFX overhaul pipeline for Wings of the Brotherhood")
    parser.add_argument("--url", default="http://127.0.0.1:17494", help="Mirli base URL (default: http://127.0.0.1:17494)")
    parser.add_argument("--model", default=None, help="Explicit Mirli SFX model id override")
    parser.add_argument("--music-model", default=None, help="Explicit Mirli Music model id override")
    parser.add_argument("--category", default=None, help="Comma-separated categories (footsteps,combat,world,craft,dragon,ui,voices,ambience,motif,music,stinger,movement,sandbox)")
    parser.add_argument("--filter", default=None, help="Comma-separated sound IDs to render")
    parser.add_argument("--force", action="store_true", help="Re-render even if prompt hash matches existing state")
    parser.add_argument("--dry-run", action="store_true", help="Print plan without calling Mirli")
    parser.add_argument("--check", action="store_true", help="Check Mirli connectivity and available SFX/Music models, then exit")
    parser.add_argument("--no-import", action="store_true", help="Skip Godot headless --import after generation")
    args = parser.parse_args()

    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    sounds: list[dict[str, Any]] = manifest["sounds"]
    default_neg: str = manifest.get("negative_prompt_default", "")
    default_music_neg: str = manifest.get("negative_prompt_music", "vocals, singing, speech, electronic, synth, modern drums, hip-hop, distortion, clipping")

    if args.category:
        cats = {c.strip().lower() for c in args.category.split(",") if c.strip()}
        sounds = [s for s in sounds if s.get("category", "").lower() in cats]
    if args.filter:
        ids = {i.strip() for i in args.filter.split(",") if i.strip()}
        sounds = [s for s in sounds if s["id"] in ids]

    if args.dry_run:
        total_clips = sum(int(s.get("variations", 1)) for s in sounds)
        print(f"[DRY RUN] {len(sounds)} sound entries -> {total_clips} total neural renders:")
        for s in sounds:
            grp = s.get("model_group", "music" if s.get("kind") in ("music", "stinger", "motif") else "sfx")
            print(f"  - {s['id']:28s} [{s['kind']:8s}/{s['category']:10s}/{grp:5s}] x{s.get('variations',1)} ({s['duration_s']}s)")
        return 0

    try:
        models = fetch_models(args.url)
        sfx_model_id = resolve_model_for_group(models, manifest.get("preferred_models", []), args.model, "sfx")
        music_model_id = resolve_model_for_group(models, manifest.get("preferred_music_models", ["audiocpp-stable-audio-3-small-music"]), args.music_model, "music")
    except Exception as exc:
        print(f"[ERROR] Could not reach Mirli at {args.url}: {exc}")
        print("        Run: powershell -ExecutionPolicy Bypass -File tools\\audio\\connect_gpu_mirli.ps1")
        return 1

    by_id = {m["id"]: m for m in models}
    sfx_info = by_id.get(sfx_model_id, {})
    mus_info = by_id.get(music_model_id, {})
    print(f"[Mirli] Connected to {args.url}")
    print(f"[Mirli] SFX model:   {sfx_model_id} (status={sfx_info.get('status', '?')}, vram={sfx_info.get('vram_estimate_mb', '?')} MB)")
    print(f"[Mirli] Music model: {music_model_id} (status={mus_info.get('status', '?')}, vram={mus_info.get('vram_estimate_mb', '?')} MB)")

    if args.check:
        print("\nAvailable SFX / Music Stable Audio models:")
        for m in models:
            if m.get("category") in ("sfx", "music") or "stable-audio" in m.get("id", ""):
                lic = (m.get("license") or {}).get("commercial", "?")
                print(f"  - {m['id']:36s} status={m.get('status','?'):13s} vram={str(m.get('vram_estimate_mb','?')):6s}MB commercial={lic}")
        return 0

    # Group sounds by model_group so SFX finishes first and Music second (minimizing GPU model swaps)
    def _entry_group(e: dict[str, Any]) -> str:
        return e.get("model_group", "music" if e.get("kind") in ("music", "stinger", "motif") else "sfx")

    sounds_ordered = sorted(sounds, key=lambda e: 0 if _entry_group(e) == "sfx" else 1)

    state: dict[str, Any] = json.loads(STATE_PATH.read_text(encoding="utf-8")) if STATE_PATH.exists() else {}
    total_renders = sum(int(s.get("variations", 1)) for s in sounds_ordered)
    done_renders = 0
    generated_any = False

    print(f"\n[Overhaul] Processing {len(sounds_ordered)} entries ({total_renders} renders)...\n")
    t0 = time.time()

    for entry in sounds_ordered:
        sid = entry["id"]
        kind = entry["kind"]
        grp = _entry_group(entry)
        model_id = entry.get("model") or (music_model_id if grp == "music" else sfx_model_id)
        m_status = by_id.get(model_id, {}).get("status", "unknown")
        variations = int(entry.get("variations", 1))
        phash = _prompt_hash(entry, model_id)
        prev = state.get(sid)

        # Verify expected outputs exist before skipping
        outputs_present = False
        if prev and prev.get("hash") == phash and not args.force:
            if kind in ("sfx", "voice") and variations > 1:
                tres = RAND_DIR / f"{sid}.tres"
                wavs_ok = all((SFX_DIR / sid / f"{sid}_{v:02d}.wav").exists() for v in range(1, variations + 1))
                outputs_present = tres.exists() and wavs_ok
            elif kind in ("music", "stinger"):
                outputs_present = (MUSIC_DIR / f"{sid}.wav").exists()
            else:
                outputs_present = (AUDIO_ROOT / f"{sid}.wav").exists()

        if outputs_present:
            done_renders += variations
            print(f"  [skip] {sid:28s} (up to date, {done_renders}/{total_renders})")
            continue

        if m_status not in ("installed", "loaded", "ready"):
            print(f"[ERROR] Entry '{sid}' needs model '{model_id}' which has status '{m_status}'.")
            return 2

        prompt = entry["prompt"]
        neg = entry.get("negative_prompt", default_music_neg if grp == "music" else default_neg)
        dur = float(entry.get("duration_s", 1.2))
        mirli_ids: list[str] = []

        if kind == "ambience":
            print(f"  [gen]  {sid:28s} ({model_id}, seamless {entry.get('loop_target_s', 16.0)}s loop)...", flush=True)
            raw_bytes, mid = render_clip(args.url, model_id, prompt, neg, dur)
            mirli_ids.append(mid)
            audio, sr = load_wav_bytes(raw_bytes)
            loop_audio = process_seamless_loop(
                audio,
                sr,
                target_s=float(entry.get("loop_target_s", 16.0)),
                crossfade_s=float(entry.get("crossfade_s", 2.0)),
                target_rms_db=float(entry.get("target_rms_db", -20.0)),
            )
            out_wav = AUDIO_ROOT / f"{sid}.wav"
            save_wav_16bit(out_wav, loop_audio, sr)
            done_renders += 1
            generated_any = True
            print(f"         -> {out_wav.relative_to(REPO_ROOT)} ({loop_audio.shape[0]/sr:.2f}s, {loop_audio.shape[1]}ch)")

        elif kind == "music":
            print(f"  [gen]  {sid:28s} ({model_id}, soundtrack {entry.get('loop_target_s', 36.0)}s loop)...", flush=True)
            raw_bytes, mid = render_clip(args.url, model_id, prompt, neg, dur, timeout_s=420)
            mirli_ids.append(mid)
            audio, sr = load_wav_bytes(raw_bytes)
            loop_audio = process_seamless_loop(
                audio,
                sr,
                target_s=float(entry.get("loop_target_s", 36.0)),
                crossfade_s=float(entry.get("crossfade_s", 3.0)),
                target_rms_db=float(entry.get("target_rms_db", -17.0)),
            )
            out_wav = MUSIC_DIR / f"{sid}.wav"
            save_wav_16bit(out_wav, loop_audio, sr)
            done_renders += 1
            generated_any = True
            print(f"         -> {out_wav.relative_to(REPO_ROOT)} ({loop_audio.shape[0]/sr:.2f}s, {loop_audio.shape[1]}ch)")

        elif kind == "stinger":
            print(f"  [gen]  {sid:28s} ({model_id}, stinger {dur}s)...", flush=True)
            raw_bytes, mid = render_clip(args.url, model_id, prompt, neg, dur, timeout_s=300)
            mirli_ids.append(mid)
            audio, sr = load_wav_bytes(raw_bytes)
            clean = process_music_stinger(
                audio,
                sr,
                max_trimmed_s=entry.get("max_trimmed_s"),
                target_peak_db=float(entry.get("target_peak_db", -2.0)),
            )
            out_wav = MUSIC_DIR / f"{sid}.wav"
            save_wav_16bit(out_wav, clean, sr)
            done_renders += 1
            generated_any = True
            print(f"         -> {out_wav.relative_to(REPO_ROOT)} ({clean.shape[0]/sr:.2f}s, {clean.shape[1]}ch)")

        elif kind == "motif":
            print(f"  [gen]  {sid:28s} ({model_id}, musical motif {dur}s)...", flush=True)
            raw_bytes, mid = render_clip(args.url, model_id, prompt, neg, dur, timeout_s=300)
            mirli_ids.append(mid)
            audio, sr = load_wav_bytes(raw_bytes)
            clean = process_music_stinger(
                audio,
                sr,
                max_trimmed_s=entry.get("max_trimmed_s"),
                target_peak_db=float(entry.get("target_peak_db", -2.0)),
            )
            out_wav = AUDIO_ROOT / f"{sid}.wav"
            save_wav_16bit(out_wav, clean, sr)
            done_renders += 1
            generated_any = True
            print(f"         -> {out_wav.relative_to(REPO_ROOT)} ({clean.shape[0]/sr:.2f}s, {clean.shape[1]}ch)")

        else:
            # Multi-variation SFX or Voice -> assets/audio/sfx/<sid>/<sid>_01..0N.wav + AudioStreamRandomizer .tres
            rel_paths: list[str] = []
            saved_files: list[Path] = []
            for v in range(1, variations + 1):
                print(f"  [gen]  {sid:28s} var {v}/{variations} ({done_renders + 1}/{total_renders})...", flush=True)
                raw_bytes, mid = render_clip(args.url, model_id, prompt, neg, dur)
                mirli_ids.append(mid)
                audio, sr = load_wav_bytes(raw_bytes)
                clean = process_sfx(
                    audio,
                    sr,
                    max_trimmed_s=entry.get("max_trimmed_s"),
                    target_peak_db=float(entry.get("target_peak_db", -2.0)),
                )
                out_wav = SFX_DIR / sid / f"{sid}_{v:02d}.wav"
                save_wav_16bit(out_wav, clean, sr)
                saved_files.append(out_wav)
                rel_paths.append(f"res://assets/audio/sfx/{sid}/{sid}_{v:02d}.wav")
                done_renders += 1
                generated_any = True

            tres_path = write_randomizer_tres(
                sid,
                rel_paths,
                random_pitch=float(entry.get("random_pitch", 1.08)),
                random_volume_db=float(entry.get("random_volume_db", 1.5)),
            )

            # Sync legacy flat .wav aliases so fallback paths and older scenes immediately benefit too
            aliases: list[str] = entry.get("legacy_aliases", [f"{sid}.wav"])
            for idx, alias in enumerate(aliases):
                src = saved_files[idx % len(saved_files)]
                shutil.copy2(src, AUDIO_ROOT / alias)

            print(f"         -> {tres_path.relative_to(REPO_ROOT)} ({variations} variations)")

        state[sid] = {
            "hash": phash,
            "model": model_id,
            "mirli_ids": mirli_ids,
            "updated_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        }
        STATE_PATH.write_text(json.dumps(state, indent=2), encoding="utf-8")

    elapsed = time.time() - t0
    print(f"\n[Done] Overhaul pass completed in {elapsed:.1f}s ({done_renders}/{total_renders} clips).")
    if generated_any and not args.no_import:
        run_godot_import()
    return 0


if __name__ == "__main__":
    sys.exit(main())
