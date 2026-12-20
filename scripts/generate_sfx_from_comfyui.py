"""Batch-generate WildHunter game SFX from SoundDataSheet.xlsx via local ComfyUI Stable Audio Open API,
with automatic leading/trailing silence trimming, fade-in/out de-clicking, and peak normalization.

Features:
- Reads SFX entries directly from src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx
- Uses ComfyUI native Stable Audio Open 1.0 nodes (zero custom nodes required)
- Automatic DSP post-processing (leading silence trim + tail trim + MaxDuration cap + -1 dBFS peak norm)
- Exports Roblox-ready .ogg (via ffmpeg) or .wav files into assets/audio/sfx/
- --variants N to audition multiple seeds (_v1.._vN)
- --postprocess-file <path> standalone trimmer/normalizer for any .wav/.flac/.mp3/.ogg file

See docs/COMFYUI_AUDIO_RTX5060_SETUP.md for RTX 5060 setup instructions.
"""

from __future__ import annotations

import argparse
import array
import io
import json
import math
import random
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
import wave
from dataclasses import dataclass
from pathlib import Path

from openpyxl import load_workbook

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SOUND_XLSX = ROOT / "src" / "ReplicatedStorage" / "Shared" / "Table" / "SoundDataSheet.xlsx"
DEFAULT_OUT_DIR = ROOT / "assets" / "audio" / "sfx"

BASE_SFX_NEGATIVE = (
    "music, melody, song, singing, vocals, speech, talking, dialogue, crowd, applause, "
    "static hiss, clipping distortion, continuous drone, muddy reverb, low quality"
)

# Curated English text-to-SFX prompts tuned for Stable Audio Open 1.0, keyed by SoundDataSheet.SoundKey.
SFX_PROMPT_MAP: dict[str, str] = {
    "HitLight": "crisp melee weapon impact hit on monster hide, punchy mid thud and sharp slash crunch, single one-shot action RPG game SFX, dry studio foley",
    "HitHeavy": "massive heavy greatsword smash impact, powerful metallic crunch with deep sub bass punch, single one-shot action RPG game SFX, clean dry studio foley",
    "HitCrit": "explosive critical strike hit, sharp crystalline metallic ring layered with thunderous heavy impact crack, single one-shot fantasy RPG game SFX",
    "Dodge": "fast airy cloth and leather dash whoosh, swift hunter combat roll movement swoosh, short crisp one-shot game SFX, dry studio foley",
    "Evade": "perfect dodge time-slow shimmer whoosh with bright ethereal energy chime, crisp action game perfect evade SFX, clean studio sound design",
    "BossTelegraph": "ominous metallic warning horn chime with rising tension ping, clear boss attack telegraph alert cue, short sharp game SFX",
    "BossPartBreak": "heavy bone and stone armor shattering crash with resonant deep crack and debris scatter, triumphant boss part break impact SFX",
    "BossStun": "heavy dizzying metallic gong impact with sparkling crystalline stun chime burst, clear monster stunned status game SFX",
    "BossKnockdown": "colossal heavy monster body crashing onto stone floor, deep seismic thud and ground tremor rumble, single one-shot game SFX",
    "PlayerDamaged": "dull forceful blunt hit thud on leather armor with brief low impact groan, crisp player hurt feedback game SFX, dry foley",
    "CageOpen": "heavy iron beast cage latch unlocking and metallic gate swinging open followed by bright magical chime burst, fantasy game SFX",
    "UiClick": "clean tactile wooden and stone game UI button click tap, crisp short 150ms interface click sound effect, dry studio recording",
    "UiOpen": "soft parchment and airy wooden panel slide open swoosh, light warm fantasy RPG menu open UI sound effect",
    "UiClose": "soft brisk leather and wood panel close thump swoosh, gentle downward fantasy RPG menu close UI sound effect",
    "UiError": "short muted low double wooden buzz tone, clear gentle invalid action or insufficient gold UI error game sound effect",
    "Reward": "bright cheerful golden coin cascade and sparkling harp chime chord, satisfying loot reward pickup fantasy RPG UI SFX",
    "Upgrade": "crisp blacksmith anvil hammer ring followed by uplifting magical golden shimmer chord, weapon and pen upgrade success game SFX",
    "SwingLight": "quick sharp steel blade cutting through air, snappy light sword slash whoosh, short dry one-shot combat foley SFX",
    "SwingHeavy": "massive heavy greatsword sweeping through air, deep powerful low-pitched metallic whoosh, single one-shot combat foley SFX",
    "ChargeTick": "focused metallic energy power-up pulse rising in pitch, crisp weapon charge level tick sound effect, clean fantasy game SFX",
    "BossSwing": "gigantic monster claw swiping through air, deep howling wind whoosh with heavy weight, single one-shot boss combat SFX",
    "BossSlam": "colossal beast leap ground slam explosion, massive earth-shattering bass boom and cracking rock debris, single one-shot boss SFX",
    "BossRoar": "ferocious giant wyvern beast roar, powerful deep guttural monster bellow echoing slightly, single one-shot fantasy boss roar SFX",
    "Footstep": "crisp single boot footstep tap on packed dirt and cobblestone ground, short clean dry studio foley game SFX",
    "DummyHit": "solid resonant wooden training dummy impact whack, hollow hardwood strike with slight creak, crisp single one-shot foley SFX",
    "CageWobble": "wooden and iron animal trap cage rattling and shaking sharply on dirt ground, short crisp metallic rattle one-shot foley SFX",
    "CageRevealHigh": "epic triumphant orchestral brass and sparkling golden chime fanfare burst, legendary mythical beast reveal celebration game SFX",
    "SkillUnlock": "bright ascending magical crystal arpeggio with crisp energy bloom, exciting new combat skill unlock UI game SFX",
    "BossIntroWhoosh": "dramatic cinematic camera zoom bass drop whoosh with metallic shimmer, intense boss encounter intro transition SFX",
    "BossDefeatCrash": "heavy comedic giant monster falling backward flat onto stone floor with loud thud and rattle, boss knockout crash SFX",
    "BossDizzySpin": "playful sparkling cartoon dizzy stars swirling chime loop, bright comedic knockout shimmer sound effect, clean game SFX",
    "Common": "clean neutral soft tactile game UI click sound effect, short dry studio recording",
}


@dataclass(frozen=True)
class SfxJob:
    sound_id: int
    sound_key: str
    category: str
    max_duration: float
    prompt: str
    negative: str
    notes: str
    output_path: Path


@dataclass(frozen=True)
class ProcessStats:
    raw_duration_s: float
    final_duration_s: float
    lead_trimmed_s: float
    tail_trimmed_s: float
    peak_before_db: float
    peak_after_db: float
    sample_rate: int
    channels: int


def parse_float(value: object, default: float) -> float:
    if value is None:
        return default
    try:
        parsed = float(value)
        if math.isfinite(parsed):
            return parsed
    except (TypeError, ValueError):
        pass
    return default


def parse_int(value: object, default: int) -> int:
    if value is None:
        return default
    try:
        return int(float(value))
    except (TypeError, ValueError):
        return default


def default_prompt_for(sound_key: str, category: str, notes: str) -> str:
    if sound_key in SFX_PROMPT_MAP:
        return SFX_PROMPT_MAP[sound_key]
    cat_hint = {
        "Combat": "action RPG combat foley",
        "UI": "clean stylized fantasy game UI",
        "System": "fantasy action RPG system feedback",
    }.get(category, "stylized fantasy game")
    return f"{sound_key} sound effect, {cat_hint}, single crisp one-shot game SFX, dry studio recording"


def load_sfx_jobs(
    xlsx_path: Path,
    out_dir: Path,
    ext: str,
    categories: list[str] | None,
    key_filter: str | None,
    include_bgm: bool,
) -> list[SfxJob]:
    if not xlsx_path.exists():
        raise FileNotFoundError(f"SoundDataSheet not found: {xlsx_path}")

    wb = load_workbook(xlsx_path, read_only=True, data_only=True)
    jobs: list[SfxJob] = []
    try:
        ws = wb.active
        assert ws is not None
        rows = iter(ws.values)
        header = [str(v).strip() if v is not None else "" for v in next(rows, ())]
        idx = {col: i for i, col in enumerate(header)}

        for row in rows:
            if all(v is None for v in row):
                continue
            enabled = parse_int(row[idx["Enabled"]], 1) if "Enabled" in idx else 1
            if enabled == 0:
                continue
            sound_id = parse_int(row[idx["Id"]], 0)
            sound_key = str(row[idx["SoundKey"]] or "").strip()
            category = str(row[idx["Category"]] or "").strip()
            notes = str(row[idx["Notes"]] or "").strip() if "Notes" in idx else ""
            max_dur = parse_float(row[idx["MaxDuration"]], 2.0) if "MaxDuration" in idx else 2.0

            if not sound_key:
                continue
            if not include_bgm and category.upper() == "BGM":
                continue
            if categories and category.lower() not in {c.lower() for c in categories}:
                continue
            if key_filter and key_filter.lower() not in sound_key.lower():
                continue

            safe_max_dur = max(0.3, max_dur if max_dur > 0 else 2.5)
            out_path = out_dir / f"{sound_id:02d}_{sound_key}.{ext}"
            jobs.append(
                SfxJob(
                    sound_id=sound_id,
                    sound_key=sound_key,
                    category=category,
                    max_duration=safe_max_dur,
                    prompt=default_prompt_for(sound_key, category, notes),
                    negative=BASE_SFX_NEGATIVE,
                    notes=notes,
                    output_path=out_path,
                )
            )
    finally:
        wb.close()

    jobs.sort(key=lambda j: (j.sound_id, j.sound_key))
    return jobs


# ---------------------------------------------------------------------------
# Pure stdlib WAV DSP post-processing + optional ffmpeg decode/encode
# ---------------------------------------------------------------------------


def find_ffmpeg() -> str | None:
    return shutil.which("ffmpeg")


def decode_to_pcm16_wav(raw_bytes: bytes, source_hint: str = ".flac") -> bytes:
    """Return 16-bit PCM WAV bytes from raw .flac/.wav/.mp3/.ogg bytes."""
    if raw_bytes[:4] == b"RIFF" and raw_bytes[8:12] == b"WAVE":
        try:
            with wave.open(io.BytesIO(raw_bytes), "rb") as wf:
                if wf.getsampwidth() == 2 and wf.getcomptype() == "NONE":
                    return raw_bytes
        except wave.Error:
            pass

    ffmpeg = find_ffmpeg()
    if not ffmpeg:
        raise RuntimeError(
            f"ffmpeg is required to decode '{source_hint}' audio from ComfyUI. "
            "Install ffmpeg (e.g. `winget install Gyan.FFmpeg`) and restart PowerShell."
        )

    with tempfile.TemporaryDirectory(prefix="wh_sfx_dec_") as tmp:
        in_path = Path(tmp) / f"in{source_hint}"
        out_path = Path(tmp) / "out.wav"
        in_path.write_bytes(raw_bytes)
        proc = subprocess.run(
            [
                ffmpeg,
                "-y",
                "-v",
                "error",
                "-i",
                str(in_path),
                "-acodec",
                "pcm_s16le",
                "-ar",
                "44100",
                str(out_path),
            ],
            capture_output=True,
            text=True,
        )
        if proc.returncode != 0 or not out_path.exists():
            raise RuntimeError(f"ffmpeg decode failed: {proc.stderr.strip()}")
        return out_path.read_bytes()


def encode_pcm16_wav(wav_bytes: bytes, dest: Path, fmt: str) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if fmt == "wav":
        dest.write_bytes(wav_bytes)
        return

    ffmpeg = find_ffmpeg()
    if not ffmpeg:
        raise RuntimeError(f"ffmpeg is required to export '.{fmt}' audio. Pass --format wav or install ffmpeg.")

    with tempfile.TemporaryDirectory(prefix="wh_sfx_enc_") as tmp:
        in_path = Path(tmp) / "trimmed.wav"
        in_path.write_bytes(wav_bytes)
        codec_args = ["-c:a", "libvorbis", "-q:a", "6"] if fmt == "ogg" else ["-c:a", "libmp3lame", "-q:a", "2"]
        proc = subprocess.run(
            [ffmpeg, "-y", "-v", "error", "-i", str(in_path), *codec_args, str(dest)],
            capture_output=True,
            text=True,
        )
        if proc.returncode != 0 or not dest.exists():
            raise RuntimeError(f"ffmpeg encode to .{fmt} failed: {proc.stderr.strip()}")


def db_to_amp(db: float) -> float:
    return 10.0 ** (db / 20.0)


def amp_to_db(amp: float) -> float:
    if amp <= 1e-9:
        return -96.0
    return 20.0 * math.log10(amp)


def postprocess_pcm16_wav(
    wav_bytes: bytes,
    trim_db: float = -38.0,
    tail_db: float = -48.0,
    target_peak_db: float = -1.0,
    max_duration_s: float | None = None,
    pre_roll_ms: float = 4.0,
    tail_pad_ms: float = 45.0,
    fade_in_ms: float = 3.0,
    fade_out_ms: float = 45.0,
) -> tuple[bytes, ProcessStats]:
    """Trim leading & trailing silence, cap duration, de-click fade, and peak-normalize 16-bit PCM WAV."""
    with wave.open(io.BytesIO(wav_bytes), "rb") as wf:
        channels = wf.getnchannels()
        sampwidth = wf.getsampwidth()
        sample_rate = wf.getframerate()
        n_frames = wf.getnframes()
        raw_pcm = wf.readframes(n_frames)

    if sampwidth != 2:
        raise ValueError(f"Expected 16-bit PCM WAV, got {sampwidth * 8}-bit")

    samples = array.array("h")
    samples.frombytes(raw_pcm)
    if sys.byteorder != "little":
        samples.byteswap()

    raw_duration_s = n_frames / float(sample_rate) if sample_rate > 0 else 0.0
    if n_frames == 0:
        return wav_bytes, ProcessStats(0.0, 0.0, 0.0, 0.0, -96.0, -96.0, sample_rate, channels)

    # Measure peak amplitude in 5ms windows across all channels.
    win_frames = max(1, int(sample_rate * 0.005))
    n_windows = (n_frames + win_frames - 1) // win_frames
    win_peaks: list[float] = [0.0] * n_windows
    global_peak = 0.0

    for w_idx in range(n_windows):
        f_start = w_idx * win_frames
        f_end = min(n_frames, f_start + win_frames)
        s_start = f_start * channels
        s_end = f_end * channels
        peak_int = 0
        for val in samples[s_start:s_end]:
            av = -val if val < 0 else val
            if av > peak_int:
                peak_int = av
        norm_peak = peak_int / 32768.0
        win_peaks[w_idx] = norm_peak
        if norm_peak > global_peak:
            global_peak = norm_peak

    peak_before_db = amp_to_db(global_peak)

    # Leading silence detection: threshold is absolute trim_db, capped relative to clip peak so quiet hits aren't erased.
    lead_thresh = min(db_to_amp(trim_db), global_peak * 0.25) if global_peak > 1e-5 else db_to_amp(trim_db)
    tail_thresh = min(db_to_amp(tail_db), global_peak * 0.08) if global_peak > 1e-5 else db_to_amp(tail_db)

    first_active_win = 0
    found_lead = False
    for w_idx, wp in enumerate(win_peaks):
        if wp >= lead_thresh:
            first_active_win = w_idx
            found_lead = True
            break

    last_active_win = n_windows - 1
    if found_lead:
        for w_idx in range(n_windows - 1, first_active_win - 1, -1):
            if win_peaks[w_idx] >= tail_thresh:
                last_active_win = w_idx
                break

    pre_roll_frames = int(sample_rate * (pre_roll_ms / 1000.0))
    tail_pad_frames = int(sample_rate * (tail_pad_ms / 1000.0))

    start_frame = max(0, first_active_win * win_frames - pre_roll_frames) if found_lead else 0
    end_frame = min(n_frames, (last_active_win + 1) * win_frames + tail_pad_frames) if found_lead else n_frames

    if max_duration_s is not None and max_duration_s > 0:
        max_frames = max(1, int(sample_rate * max_duration_s))
        if end_frame - start_frame > max_frames:
            end_frame = start_frame + max_frames

    if end_frame <= start_frame:
        start_frame = 0
        end_frame = n_frames

    lead_trimmed_s = start_frame / float(sample_rate)
    tail_trimmed_s = max(0.0, (n_frames - end_frame) / float(sample_rate))

    sliced = samples[start_frame * channels : end_frame * channels]
    out_frames = end_frame - start_frame

    # Recompute peak on sliced segment for accurate normalization.
    sliced_peak_int = 0
    for val in sliced:
        av = -val if val < 0 else val
        if av > sliced_peak_int:
            sliced_peak_int = av
    sliced_peak = sliced_peak_int / 32768.0

    target_amp = db_to_amp(target_peak_db)
    gain = (target_amp / sliced_peak) if sliced_peak > 1e-5 else 1.0
    # Prevent absurd amplification on near-silent clips (> +24 dB).
    gain = min(gain, db_to_amp(24.0))

    fade_in_frames = min(out_frames // 4, max(0, int(sample_rate * (fade_in_ms / 1000.0))))
    fade_out_frames = min(out_frames // 2, max(0, int(sample_rate * (fade_out_ms / 1000.0))))

    out_samples = array.array("h", [0] * (out_frames * channels))
    final_peak_int = 0

    for f in range(out_frames):
        env = gain
        if fade_in_frames > 0 and f < fade_in_frames:
            env *= f / float(fade_in_frames)
        if fade_out_frames > 0 and f >= out_frames - fade_out_frames:
            rem = out_frames - 1 - f
            # Smooth half-cosine fade-out for zero tail click.
            t = rem / float(fade_out_frames)
            env *= 0.5 - 0.5 * math.cos(math.pi * t)

        base = f * channels
        for ch in range(channels):
            scaled = int(round(sliced[base + ch] * env))
            if scaled > 32767:
                scaled = 32767
            elif scaled < -32767:
                scaled = -32767
            out_samples[base + ch] = scaled
            av = -scaled if scaled < 0 else scaled
            if av > final_peak_int:
                final_peak_int = av

    if sys.byteorder != "little":
        out_samples.byteswap()

    buf = io.BytesIO()
    with wave.open(buf, "wb") as wf_out:
        wf_out.setnchannels(channels)
        wf_out.setsampwidth(2)
        wf_out.setframerate(sample_rate)
        wf_out.writeframes(out_samples.tobytes())

    stats = ProcessStats(
        raw_duration_s=raw_duration_s,
        final_duration_s=out_frames / float(sample_rate),
        lead_trimmed_s=lead_trimmed_s,
        tail_trimmed_s=tail_trimmed_s,
        peak_before_db=peak_before_db,
        peak_after_db=amp_to_db(final_peak_int / 32768.0),
        sample_rate=sample_rate,
        channels=channels,
    )
    return buf.getvalue(), stats


# ---------------------------------------------------------------------------
# ComfyUI Native Stable Audio Open 1.0 API Client
# ---------------------------------------------------------------------------


def http_json(url: str, payload: dict | None = None, timeout: float = 30.0) -> dict:
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    headers = {"Content-Type": "application/json"} if payload is not None else {}
    req = urllib.request.Request(url, data=data, headers=headers, method="POST" if data is not None else "GET")
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def get_node_input_options(base_url: str, node_name: str, input_key: str) -> list[str]:
    info = http_json(f"{base_url}/object_info/{node_name}")
    node = info.get(node_name, {})
    required = node.get("input", {}).get("required", {})
    raw_entry = required.get(input_key)
    if isinstance(raw_entry, list) and raw_entry and isinstance(raw_entry[0], list):
        return [str(x) for x in raw_entry[0]]
    return []


def detect_stable_audio_checkpoint(base_url: str) -> str:
    choices = get_node_input_options(base_url, "CheckpointLoaderSimple", "ckpt_name")
    for name in choices:
        low = name.lower()
        if "stable-audio" in low or "stable_audio" in low or "stableaudio" in low:
            return name
    raise RuntimeError(
        "No Stable Audio checkpoint found in ComfyUI/models/checkpoints/. "
        f"Available: {choices}. See docs/COMFYUI_AUDIO_RTX5060_SETUP.md."
    )


def detect_t5_clip(base_url: str) -> str:
    choices = get_node_input_options(base_url, "CLIPLoader", "clip_name")
    for token in ("t5-base", "t5_base", "t5base", "t5"):
        for name in choices:
            if token in name.lower():
                return name
    raise RuntimeError(
        "No T5 text encoder found in ComfyUI/models/clip/ (or text_encoders/). "
        f"Available: {choices}. See docs/COMFYUI_AUDIO_RTX5060_SETUP.md."
    )


def build_stable_audio_graph(
    checkpoint: str,
    clip_name: str,
    positive: str,
    negative: str,
    seconds: float,
    seed: int,
    steps: int,
    cfg: float,
    sampler: str,
    scheduler: str,
) -> dict:
    return {
        "4": {
            "class_type": "CheckpointLoaderSimple",
            "inputs": {"ckpt_name": checkpoint},
        },
        "10": {
            "class_type": "CLIPLoader",
            "inputs": {"clip_name": clip_name, "type": "stable_audio"},
        },
        "5": {
            "class_type": "EmptyLatentAudio",
            "inputs": {"seconds": float(seconds), "batch_size": 1},
        },
        "6": {
            "class_type": "CLIPTextEncode",
            "inputs": {"text": positive, "clip": ["10", 0]},
        },
        "7": {
            "class_type": "CLIPTextEncode",
            "inputs": {"text": negative, "clip": ["10", 0]},
        },
        "11": {
            "class_type": "ConditioningStableAudio",
            "inputs": {
                "positive": ["6", 0],
                "negative": ["7", 0],
                "seconds_start": 0.0,
                "seconds_total": float(seconds),
            },
        },
        "3": {
            "class_type": "KSampler",
            "inputs": {
                "seed": seed,
                "steps": steps,
                "cfg": cfg,
                "sampler_name": sampler,
                "scheduler": scheduler,
                "denoise": 1.0,
                "model": ["4", 0],
                "positive": ["11", 0],
                "negative": ["11", 1],
                "latent_image": ["5", 0],
            },
        },
        "8": {
            "class_type": "VAEDecodeAudio",
            "inputs": {"samples": ["3", 0], "vae": ["4", 2]},
        },
        "9": {
            "class_type": "SaveAudio",
            "inputs": {"filename_prefix": "WildHunter_SFX_Batch", "audio": ["8", 0]},
        },
    }


def run_comfy_audio_job(base_url: str, graph: dict, poll_timeout: float = 300.0) -> tuple[bytes, str]:
    client_id = uuid.uuid4().hex
    queued = http_json(f"{base_url}/prompt", {"prompt": graph, "client_id": client_id})
    prompt_id = queued["prompt_id"]

    deadline = time.monotonic() + poll_timeout
    while time.monotonic() < deadline:
        history = http_json(f"{base_url}/history/{prompt_id}")
        if prompt_id in history:
            entry = history[prompt_id]
            status = entry.get("status", {})
            if status.get("status_str") == "error":
                raise RuntimeError(f"ComfyUI audio execution failed: {status}")
            outputs = entry.get("outputs", {})
            save_node = outputs.get("9") or next(iter(outputs.values()), None)
            audio_list = (save_node or {}).get("audio") or (save_node or {}).get("audios")
            if not audio_list:
                raise RuntimeError(f"ComfyUI finished with no output audio for prompt {prompt_id}: {outputs}")
            info = audio_list[0]
            filename = str(info["filename"])
            params = urllib.parse.urlencode(
                {
                    "filename": filename,
                    "subfolder": info.get("subfolder", ""),
                    "type": info.get("type", "output"),
                }
            )
            with urllib.request.urlopen(f"{base_url}/view?{params}", timeout=30.0) as resp:
                ext = Path(filename).suffix.lower() or ".flac"
                return resp.read(), ext
        time.sleep(0.5)

    raise TimeoutError(f"ComfyUI audio job {prompt_id} timed out after {poll_timeout}s")


def variant_path(base: Path, variant_idx: int, total_variants: int) -> Path:
    if total_variants <= 1:
        return base
    return base.with_name(f"{base.stem}_v{variant_idx}{base.suffix}")


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate & auto-trim WildHunter SFX via local ComfyUI Stable Audio Open 1.0 API."
    )
    parser.add_argument("--xlsx", type=Path, default=DEFAULT_SOUND_XLSX, help="Path to SoundDataSheet.xlsx")
    parser.add_argument("--out-dir", type=Path, default=DEFAULT_OUT_DIR, help="Output folder (default: assets/audio/sfx)")
    parser.add_argument("--category", action="append", help="Filter by Category (e.g. Combat, UI, System)")
    parser.add_argument("--key", type=str, default=None, help="Case-insensitive substring filter on SoundKey")
    parser.add_argument("--include-bgm", action="store_true", help="Include BGM rows (skipped by default)")
    parser.add_argument("--custom-name", type=str, default=None, help="Generate a single ad-hoc SFX file (ignores SoundDataSheet)")
    parser.add_argument("--prompt", type=str, default=None, help="Override SFX text prompt (used with --custom-name or filtered --key)")
    parser.add_argument("--negative", type=str, default=BASE_SFX_NEGATIVE, help="Negative prompt")
    parser.add_argument("--checkpoint", type=str, default=None, help="Stable Audio checkpoint filename inside ComfyUI")
    parser.add_argument("--clip", type=str, default=None, help="T5 CLIP filename inside ComfyUI/models/clip/")
    parser.add_argument("--gen-seconds", type=float, default=4.0, help="Raw generation canvas length in seconds (default: 4.0)")
    parser.add_argument("--max-duration", type=float, default=None, help="Override trimmed MaxDuration cap in seconds")
    parser.add_argument("--steps", type=int, default=50, help="KSampler steps (default: 50)")
    parser.add_argument("--cfg", type=float, default=7.0, help="KSampler CFG (default: 7.0)")
    parser.add_argument("--sampler", type=str, default="dpmpp_3m_sde", help="KSampler sampler_name (default: dpmpp_3m_sde)")
    parser.add_argument("--scheduler", type=str, default="exponential", help="KSampler scheduler (default: exponential)")
    parser.add_argument("--variants", type=int, default=1, help="Number of seed candidates per SFX (_v1.._vN)")
    parser.add_argument("--seed", type=int, default=None, help="Fixed starting seed")
    parser.add_argument("--format", choices=("ogg", "wav"), default=None, help="Output format (default: ogg if ffmpeg exists else wav)")
    parser.add_argument("--trim-db", type=float, default=-38.0, help="Leading silence threshold in dBFS (default: -38.0)")
    parser.add_argument("--tail-db", type=float, default=-48.0, help="Trailing silence threshold in dBFS (default: -48.0)")
    parser.add_argument("--target-db", type=float, default=-1.0, help="Target peak normalization level in dBFS (default: -1.0)")
    parser.add_argument("--keep-raw", action="store_true", help="Also save untrimmed raw audio beside final output")
    parser.add_argument("--postprocess-file", action="append", type=Path, help="Trim & normalize existing audio file(s) without calling ComfyUI")
    parser.add_argument("--url", type=str, default="http://127.0.0.1:8188", help="ComfyUI server URL")
    parser.add_argument("--force", action="store_true", help="Overwrite existing output files")
    parser.add_argument("--dry-run", action="store_true", help="Print planned SFX jobs without calling ComfyUI")
    args = parser.parse_args()

    out_fmt = args.format or ("ogg" if find_ffmpeg() else "wav")

    # Standalone trim + normalize utility mode (works offline, zero ComfyUI needed)
    if args.postprocess_file:
        for raw_path in args.postprocess_file:
            src = raw_path if raw_path.is_absolute() else (ROOT / raw_path)
            if not src.exists():
                print(f"[ERROR] File not found: {src}", file=sys.stderr)
                return 1
            pcm_wav = decode_to_pcm16_wav(src.read_bytes(), src.suffix.lower() or ".wav")
            processed_wav, stats = postprocess_pcm16_wav(
                pcm_wav,
                trim_db=args.trim_db,
                tail_db=args.tail_db,
                target_peak_db=args.target_db,
                max_duration_s=args.max_duration,
            )
            dest = src.with_name(f"{src.stem}_trimmed.{out_fmt}") if not args.force else src.with_suffix(f".{out_fmt}")
            encode_pcm16_wav(processed_wav, dest, out_fmt)
            print(
                f"Postprocessed {src.name} -> {dest.name} | "
                f"{stats.raw_duration_s:.2f}s -> {stats.final_duration_s:.2f}s "
                f"(lead -{stats.lead_trimmed_s:.2f}s, tail -{stats.tail_trimmed_s:.2f}s) | "
                f"peak {stats.peak_before_db:.1f} -> {stats.peak_after_db:.1f} dBFS"
            )
        return 0

    variants = max(1, args.variants)

    if args.custom_name:
        if not args.prompt:
            print("[ERROR] --prompt is required when using --custom-name.", file=sys.stderr)
            return 1
        jobs = [
            SfxJob(
                sound_id=0,
                sound_key=args.custom_name,
                category="Custom",
                max_duration=args.max_duration or args.gen_seconds,
                prompt=args.prompt,
                negative=args.negative,
                notes="Custom ad-hoc SFX",
                output_path=args.out_dir / f"{args.custom_name}.{out_fmt}",
            )
        ]
    else:
        jobs = load_sfx_jobs(
            xlsx_path=args.xlsx,
            out_dir=args.out_dir,
            ext=out_fmt,
            categories=args.category,
            key_filter=args.key,
            include_bgm=args.include_bgm,
        )
        if args.prompt:
            jobs = [
                SfxJob(
                    sound_id=j.sound_id,
                    sound_key=j.sound_key,
                    category=j.category,
                    max_duration=args.max_duration or j.max_duration,
                    prompt=args.prompt,
                    negative=args.negative,
                    notes=j.notes,
                    output_path=j.output_path,
                )
                for j in jobs
            ]
        elif args.max_duration is not None:
            jobs = [
                SfxJob(
                    sound_id=j.sound_id,
                    sound_key=j.sound_key,
                    category=j.category,
                    max_duration=args.max_duration,
                    prompt=j.prompt,
                    negative=j.negative,
                    notes=j.notes,
                    output_path=j.output_path,
                )
                for j in jobs
            ]

    if not jobs:
        print("No matching SFX jobs found.")
        return 0

    pending: list[SfxJob] = []
    skipped = 0
    for job in jobs:
        if job.output_path.exists() and not args.force and variants == 1:
            skipped += 1
            continue
        pending.append(job)

    print(
        f"Matched {len(jobs)} SFX job(s): {len(pending)} queued x{variants} variant(s), "
        f"{skipped} skipped | format=.{out_fmt} | gen={args.gen_seconds:.1f}s | trim={args.trim_db:.0f} dBFS | norm={args.target_db:.1f} dBFS"
    )
    for idx, job in enumerate(pending, 1):
        rel_out = job.output_path.relative_to(ROOT).as_posix() if job.output_path.is_relative_to(ROOT) else str(job.output_path)
        print(
            f"  [{idx:02d}/{len(pending):02d}] #{job.sound_id:02d} {job.sound_key} ({job.category}, max {job.max_duration:.2f}s) -> {rel_out}"
        )
        if args.dry_run:
            print(f"          prompt: {job.prompt}")

    if args.dry_run or not pending:
        return 0

    base_url = args.url.rstrip("/")
    try:
        checkpoint = args.checkpoint or detect_stable_audio_checkpoint(base_url)
        clip_name = args.clip or detect_t5_clip(base_url)
    except urllib.error.URLError as exc:
        print(f"[ERROR] Cannot connect to ComfyUI at {base_url}: {exc}", file=sys.stderr)
        print("Start ComfyUI via run_nvidia_gpu.bat first (see docs/COMFYUI_AUDIO_RTX5060_SETUP.md).", file=sys.stderr)
        return 1
    except RuntimeError as exc:
        print(f"[ERROR] {exc}", file=sys.stderr)
        return 1

    print(
        f"Using checkpoint={checkpoint} | clip={clip_name} | "
        f"steps={args.steps} | cfg={args.cfg} | sampler={args.sampler}/{args.scheduler}"
    )

    base_seed = args.seed if args.seed is not None else random.randint(1, 2**31 - 1)
    seed_cursor = base_seed

    for idx, job in enumerate(pending, 1):
        gen_secs = max(args.gen_seconds, job.max_duration + 0.8)
        for v in range(1, variants + 1):
            dest = variant_path(job.output_path, v, variants)
            if dest.exists() and not args.force:
                print(f"  [SKIP] {dest.name} exists")
                continue
            started = time.monotonic()
            tag = f" v{v}/{variants}" if variants > 1 else ""
            print(f"[{idx}/{len(pending)}{tag}] Generating {job.sound_key} (seed={seed_cursor}, {gen_secs:.1f}s)...", flush=True)
            graph = build_stable_audio_graph(
                checkpoint=checkpoint,
                clip_name=clip_name,
                positive=job.prompt,
                negative=job.negative,
                seconds=gen_secs,
                seed=seed_cursor,
                steps=args.steps,
                cfg=args.cfg,
                sampler=args.sampler,
                scheduler=args.scheduler,
            )
            raw_bytes, raw_ext = run_comfy_audio_job(base_url, graph)
            if args.keep_raw:
                raw_dest = dest.with_name(f"{dest.stem}_raw{raw_ext}")
                raw_dest.parent.mkdir(parents=True, exist_ok=True)
                raw_dest.write_bytes(raw_bytes)

            pcm_wav = decode_to_pcm16_wav(raw_bytes, raw_ext)
            processed_wav, stats = postprocess_pcm16_wav(
                pcm_wav,
                trim_db=args.trim_db,
                tail_db=args.tail_db,
                target_peak_db=args.target_db,
                max_duration_s=job.max_duration,
            )
            encode_pcm16_wav(processed_wav, dest, out_fmt)
            elapsed = time.monotonic() - started
            rel_dest = dest.relative_to(ROOT).as_posix() if dest.is_relative_to(ROOT) else str(dest)
            print(
                f"    -> Saved {rel_dest} ({elapsed:.1f}s) | "
                f"{stats.raw_duration_s:.2f}s -> {stats.final_duration_s:.2f}s "
                f"(lead -{stats.lead_trimmed_s:.2f}s) | peak {stats.peak_before_db:.1f} -> {stats.peak_after_db:.1f} dBFS"
            )
            seed_cursor += 1

    print("Done.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
