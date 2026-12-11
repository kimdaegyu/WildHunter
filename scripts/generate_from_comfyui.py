"""Batch-generate WildHunter concept art & 2D icons from assets/AssetProductionSheet.xlsx via local ComfyUI API.

Features:
- Default transparent background removal via ComfyUI-RMBG (auto-falls back if RMBG node not installed;
  pass --keep-bg to keep solid studio background)
- --rmbg-file <path> utility to strip backgrounds from already-generated concept PNGs via ComfyUI-RMBG
- --lightning preset for DreamShaperXL Turbo-Lightning (steps=6, cfg=2.0, dpmpp_sde, karras)
- --variants N to generate N seed candidates (_v1.._vN)
- Bust/head portrait framing for MonsterIcons (focuses on head/horns/upper torso rather than full body)
- Category-aware negative prompts (blocks scenery/forest/pedestal/quadruped/extra limbs/anime girls)

See docs/COMFYUI_RTX5060_SETUP.md for RTX 5060 (cu128) setup instructions.
"""

from __future__ import annotations

import argparse
import io
import json
import mimetypes
import random
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from dataclasses import dataclass
from pathlib import Path

from openpyxl import load_workbook
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SHEET_XLSX = ROOT / "assets" / "AssetProductionSheet.xlsx"
PORTRAIT_CROPS_JSON = ROOT / "assets" / "atlases" / "portrait-crops.json"
DEFAULT_R15_GUIDE = ROOT / "assets" / "comfyui_workflows" / "r15_apose_template.png"
BABY_R15_GUIDE = ROOT / "assets" / "comfyui_workflows" / "r15_baby_apose_template.png"

BASE_NEGATIVE = (
    "text, letters, numbers, watermark, signature, logo, emblem, badge, medal, ui frame, border, "
    "multiple objects, split panels, cropped, blurry, low quality, photorealistic, hyperrealistic, "
    "gritty realism, horror, gore, blood, wounds, scars, skull, demonic, scary, terrifying, grotesque, "
    "naked, nude, shirtless, bare chest, nipples, underwear, lingerie, cleavage, scarf, neckerchief, bandana, "
    "ripped abs, six-pack, veins, ugly, 2d flat painting, oil painting, sketch, anime, "
    "forest, trees, foliage, grass, landscape, outdoor scenery, environment, ground pedestal, "
    "moss base, rock base, floor, sky, clouds, complex background, busy background"
)
PROP_ONLY_NEGATIVE = "human hands, person holding, character"
BIPED_R15_NEGATIVE = (
    "bad hands, malformed hands, deformed hands, fused fingers, mutated hands, missing fingers, "
    "extra fingers, open palms, spread fingers, slender fingers, human hands, lobster claw, crab claw, pincer hands, "
    "weird fingers, floating parts, detached parts, "
    "quadruped, four legs, 4 legs, six limbs, extra legs, extra arms, extra limbs, mutated limbs, "
    "crawling, on all fours, sitting, crouching, squatting, kneeling, 3/4 view, side view, profile view, turned body, "
    "T-pose, horizontal arms, arms raised horizontally, arms stretched high, arms up, raised arms, waving, "
    "hands on belly, hands on hips, hands on chest, paws on chest, paws together, hands together, praying hands, begging pose, "
    "crossed arms, arms folded, arms touching torso, arms glued to sides, narrow armpits, "
    "thighs touching, legs touching, knees together, closed legs, "
    "open mouth, wide smile, grinning, laughing, showing teeth, yelling, shouting, angry scream, "
    "cape, cloak, robe, long coat, long skirt, dress, dangling straps, "
    "human ears, monkey ears, side ears, extra ears, four ears, asymmetrical ears, "
    "long neck, swan neck, serpentine neck, anime girl, human face, waifu, cute girl"
)
WINGLESS_BOSS_NEGATIVE = (
    "wings, huge wings, bat wings, dragon wings, feathered wings, flying, "
    "gorilla face, ape face, monkey face, human mouth, human nose"
)
MONSTER_NEGATIVE = "anime girl, human face, waifu, cute girl, human person, sword, weapon"

BIPED_R15_PREFABS = {"Boss_AshWyvern", "Mob_CaveStalker", "Mob_FangBoar", "Mob_MossSlime"}
BABY_R15_PREFABS = {"Mob_MossSlime"}
PREFERRED_CHECKPOINT_TOKENS = ("samaritan", "disney", "pixar", "dreamshaper", "juggernaut", "albedobase", "realvis", "proteus")

CONCEPT_SHEETS = (
    "01_Weapons",
    "02_CaptureCages",
    "03_Monsters_Boss",
    "04_Lobby_Map_Props",
)
ICON_SHEET = "06_Icons_2D_Atlases"
SUPPORTED_SHEETS = CONCEPT_SHEETS + (ICON_SHEET,)


@dataclass(frozen=True)
class AssetJob:
    sheet: str
    priority: str
    name: str
    prompt: str
    negative: str
    output_path: Path
    resize_px: int | None
    concept_source: Path | None
    is_portrait: bool
    atlas_category: str | None = None
    entity_id: str | None = None


def parse_cell_size(raw: str) -> int | None:
    text = (raw or "").strip().lower()
    if "x" in text:
        part = text.split("x", 1)[0].strip()
        if part.isdigit() and int(part) > 0:
            return int(part)
    return None


def negative_for(sheet_name: str, name: str) -> str:
    parts = [BASE_NEGATIVE]
    if any(prefab in name for prefab in BIPED_R15_PREFABS):
        parts.append(BIPED_R15_NEGATIVE)
    elif sheet_name == "03_Monsters_Boss" or "MonsterIcons_" in name:
        parts.append(MONSTER_NEGATIVE)
    else:
        parts.append(PROP_ONLY_NEGATIVE)
    if "Boss_AshWyvern" in name:
        parts.append(WINGLESS_BOSS_NEGATIVE)
    return ", ".join(parts)


def load_jobs(xlsx_path: Path, sheets: list[str], pilot_only: bool, name_filter: str | None) -> list[AssetJob]:
    if not xlsx_path.exists():
        raise FileNotFoundError(f"Asset sheet not found: {xlsx_path}")

    wb = load_workbook(xlsx_path, read_only=True, data_only=True)
    jobs: list[AssetJob] = []
    try:
        for sheet_name in sheets:
            if sheet_name not in wb.sheetnames:
                raise ValueError(f"Sheet '{sheet_name}' not found in {xlsx_path.name}. Available: {wb.sheetnames}")
            ws = wb[sheet_name]
            rows = iter(ws.values)
            header = [str(v).strip() if v is not None else "" for v in next(rows, ())]
            idx = {col: i for i, col in enumerate(header)}

            for row in rows:
                if all(v is None for v in row):
                    continue
                prio = str(row[idx["Priority"]] or "").strip()
                if pilot_only and prio != "PILOT":
                    continue

                if sheet_name in CONCEPT_SHEETS:
                    name = str(row[idx["PrefabName"]] or "").strip()
                    work_folder = str(row[idx["WorkFolder"]] or "").strip()
                    prompt = str(row[idx["1) Concept Prompt (01_concept.png)"]] or "").strip()
                    out_path = ROOT / work_folder / "01_concept.png"
                    resize_px = None
                    concept_src = None
                    is_portrait = False
                    atlas_cat = None
                    ent_id = None
                elif sheet_name == ICON_SHEET:
                    cat = str(row[idx["AtlasCategory"]] or "").strip()
                    entity_id = str(row[idx["Id"]] or "").strip()
                    label = str(row[idx["NameKey / Code"]] or "").strip()
                    name = f"{cat}_{entity_id}_{label}"
                    rel_path = str(row[idx["Atlas Source PNG Path"]] or "").strip()
                    prompt = str(row[idx["2D Icon / Portrait Prompt (EN)"]] or "").strip()
                    out_path = ROOT / rel_path
                    resize_px = parse_cell_size(str(row[idx["CellSize"]] or ""))
                    ref_text = str(row[idx["Source Reference (Concept)"]] or "").strip()
                    concept_src = (ROOT / ref_text) if ref_text.endswith(".png") else None
                    is_portrait = cat == "MonsterIcons"
                    atlas_cat = cat
                    ent_id = entity_id
                else:
                    continue

                if not name or not prompt:
                    continue
                if name_filter and name_filter.lower() not in name.lower():
                    continue
                jobs.append(
                    AssetJob(
                        sheet=sheet_name,
                        priority=prio,
                        name=name,
                        prompt=prompt,
                        negative=negative_for(sheet_name, name),
                        output_path=out_path,
                        resize_px=resize_px,
                        concept_source=concept_src,
                        is_portrait=is_portrait,
                        atlas_category=atlas_cat,
                        entity_id=ent_id,
                    )
                )
    finally:
        wb.close()

    return jobs


def find_subject_bbox(img: Image.Image) -> tuple[int, int, int, int, bool, tuple[int, int, int, int]]:
    """Return (min_x, min_y, max_x, max_y, has_alpha_bg, fill_rgba)."""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    alpha = rgba.getchannel("A")
    alpha_min, _alpha_max = alpha.getextrema()
    if alpha_min < 240:
        bbox = alpha.point(lambda a: 255 if a > 24 else 0).getbbox()
        if bbox is not None:
            return bbox[0], bbox[1], bbox[2] - 1, bbox[3] - 1, True, (0, 0, 0, 0)
        return 0, 0, w - 1, h - 1, True, (0, 0, 0, 0)

    px = rgba.load()
    corners = [px[0, 0], px[w - 1, 0], px[0, h - 1], px[w - 1, h - 1]]
    bg = (
        sum(c[0] for c in corners) // 4,
        sum(c[1] for c in corners) // 4,
        sum(c[2] for c in corners) // 4,
        255,
    )
    # Check if corners are reasonably uniform (studio backdrop vs full scenery)
    corner_spread = max(
        abs(c[0] - bg[0]) + abs(c[1] - bg[1]) + abs(c[2] - bg[2]) for c in corners
    )
    if corner_spread > 90:
        # Full scene background (e.g. forest); treat whole frame as content
        return 0, 0, w - 1, h - 1, False, bg

    min_x, min_y, max_x, max_y = w, h, 0, 0
    tol = 28
    step = max(1, min(w, h) // 256)
    for y in range(0, h, step):
        for x in range(0, w, step):
            r, g, b, _ = px[x, y]
            if abs(r - bg[0]) + abs(g - bg[1]) + abs(b - bg[2]) > tol:
                if x < min_x:
                    min_x = x
                if y < min_y:
                    min_y = y
                if x > max_x:
                    max_x = x
                if y > max_y:
                    max_y = y

    if max_x <= min_x or max_y <= min_y:
        return 0, 0, w - 1, h - 1, False, bg
    return min_x, min_y, max_x, max_y, False, bg


def load_portrait_crops() -> dict:
    if not PORTRAIT_CROPS_JSON.exists():
        return {}
    try:
        return json.loads(PORTRAIT_CROPS_JSON.read_text(encoding="utf-8"))
    except Exception:
        return {}


def derive_icon_from_concept(
    concept_path: Path,
    dest: Path,
    size_px: int,
    is_portrait: bool,
    crop_override: dict | None = None,
) -> None:
    """Create a 1:1 icon (whole item) or bust/face portrait (MonsterIcons) from 01_concept.png."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(concept_path) as raw:
        rgba = raw.convert("RGBA")
        w, h = rgba.size
        min_x, min_y, max_x, max_y, has_alpha, fill_rgba = find_subject_bbox(rgba)
        bw = max_x - min_x + 1
        bh = max_y - min_y + 1

        if crop_override is not None:
            cx = int(w * float(crop_override["cx"]))
            cy = int(h * float(crop_override["cy"]))
            side = int(min(w, h) * float(crop_override["side"]))
        elif is_portrait:
            # Focus tightly on face + horns + upper shoulders/chest (never full legs/wingspan)
            upper_y0 = min_y
            upper_y1 = min_y + int(bh * 0.54)
            # Restrict horizontal scan to central core to ignore wide wings/outstretched arms
            core_x0 = min_x + int(bw * 0.22)
            core_x1 = min_x + int(bw * 0.78)
            core_crop = rgba.crop((core_x0, upper_y0, max(core_x0 + 1, core_x1), max(upper_y0 + 1, upper_y1)))
            cmin_x, cmin_y, cmax_x, cmax_y, _, _ = find_subject_bbox(core_crop)

            head_x0 = core_x0 + cmin_x
            head_x1 = core_x0 + cmax_x
            head_y0 = upper_y0 + cmin_y
            head_y1 = upper_y0 + cmax_y
            head_w = max(1, head_x1 - head_x0 + 1)
            head_h = max(1, head_y1 - head_y0 + 1)

            side = int(max(head_w * 1.12, head_h * 1.08, bh * 0.48))
            side = min(side, int(min(w, h) * 0.78))
            cx = (head_x0 + head_x1) // 2
            # Anchor near top of head/horns with slight headroom so face & upper chest fill the icon
            cy = head_y0 + int(side * 0.46)
            # Keep crop inside vertical bounds when background is opaque scenery
            if not has_alpha:
                cx = max(side // 2, min(w - side // 2, cx))
                cy = max(side // 2, min(h - side // 2, cy))
        else:
            side = int(max(bw, bh) * 1.14)
            cx = (min_x + max_x) // 2
            cy = (min_y + max_y) // 2

        side = max(16, side)
        canvas = Image.new("RGBA", (side, side), fill_rgba)
        src_x0 = cx - side // 2
        src_y0 = cy - side // 2
        crop_x0 = max(0, src_x0)
        crop_y0 = max(0, src_y0)
        crop_x1 = min(w, src_x0 + side)
        crop_y1 = min(h, src_y0 + side)
        cropped = rgba.crop((crop_x0, crop_y0, crop_x1, crop_y1))
        canvas.paste(cropped, (crop_x0 - src_x0, crop_y0 - src_y0), cropped)

        out = canvas.resize((size_px, size_px), Image.Resampling.LANCZOS)
        if not has_alpha:
            out = out.convert("RGB")
        out.save(dest, format="PNG")


def http_json(url: str, data: dict | None = None, timeout: float = 30.0) -> dict:
    body = json.dumps(data).encode("utf-8") if data is not None else None
    headers = {"Content-Type": "application/json"} if body is not None else {}
    req = urllib.request.Request(url, data=body, headers=headers, method="POST" if body else "GET")
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def has_comfy_node(base_url: str, class_type: str) -> bool:
    try:
        info = http_json(f"{base_url}/object_info/{class_type}", timeout=10.0)
        return class_type in info
    except Exception:
        return False


def upload_image(base_url: str, image_path: Path) -> str:
    boundary = f"----WildHunterBoundary{uuid.uuid4().hex}"
    mime = mimetypes.guess_type(image_path.name)[0] or "image/png"
    raw = image_path.read_bytes()
    payload = (
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="image"; filename="{image_path.name}"\r\n'
        f"Content-Type: {mime}\r\n\r\n"
    ).encode("utf-8") + raw + (
        f"\r\n--{boundary}\r\n"
        f'Content-Disposition: form-data; name="overwrite"\r\n\r\ntrue\r\n'
        f"--{boundary}--\r\n"
    ).encode("utf-8")

    req = urllib.request.Request(
        f"{base_url}/upload/image",
        data=payload,
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=30.0) as resp:
        info = json.loads(resp.read().decode("utf-8"))
    return str(info["name"])


def detect_default_checkpoint(base_url: str) -> str:
    info = http_json(f"{base_url}/object_info/CheckpointLoaderSimple")
    choices: list[str] = [str(c) for c in info["CheckpointLoaderSimple"]["input"]["required"]["ckpt_name"][0]]
    if not choices:
        raise RuntimeError(
            "No checkpoints found in ComfyUI/models/checkpoints/. "
            "Place an SDXL .safetensors checkpoint there first (see docs/COMFYUI_RTX5060_SETUP.md)."
        )
    for token in PREFERRED_CHECKPOINT_TOKENS:
        for choice in choices:
            if token in choice.lower():
                return choice
    return choices[0]


def build_rmbg_only_graph(uploaded_name: str) -> dict:
    return {
        "1": {"class_type": "LoadImage", "inputs": {"image": uploaded_name}},
        "13": {
            "class_type": "RMBG",
            "inputs": {
                "image": ["1", 0],
                "model": "RMBG-2.0",
                "sensitivity": 1.0,
                "process_res": 1024,
                "mask_blur": 0,
                "mask_offset": 0,
                "invert_output": False,
                "background": "Alpha",
            },
        },
        "9": {"class_type": "SaveImage", "inputs": {"filename_prefix": "WildHunter_RMBG", "images": ["13", 0]}},
    }


def build_prompt_graph(
    checkpoint: str,
    positive: str,
    negative: str,
    seed: int,
    steps: int,
    cfg: float,
    sampler: str,
    scheduler: str,
    width: int,
    height: int,
    uploaded_style_ref: str | None,
    style_weight: float,
    remove_bg: bool,
    uploaded_pose_guide: str | None = None,
    pose_denoise: float = 0.78,
) -> dict:
    graph: dict[str, dict] = {
        "4": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": checkpoint}},
        "6": {"class_type": "CLIPTextEncode", "inputs": {"text": positive, "clip": ["4", 1]}},
        "7": {"class_type": "CLIPTextEncode", "inputs": {"text": negative, "clip": ["4", 1]}},
    }

    if uploaded_pose_guide:
        graph["14"] = {"class_type": "LoadImage", "inputs": {"image": uploaded_pose_guide}}
        graph["5"] = {"class_type": "VAEEncode", "inputs": {"pixels": ["14", 0], "vae": ["4", 2]}}
        denoise = pose_denoise
    else:
        graph["5"] = {"class_type": "EmptyLatentImage", "inputs": {"width": width, "height": height, "batch_size": 1}}
        denoise = 1.0

    model_ref: list = ["4", 0]
    if uploaded_style_ref:
        graph["10"] = {"class_type": "LoadImage", "inputs": {"image": uploaded_style_ref}}
        graph["11"] = {
            "class_type": "IPAdapterUnifiedLoader",
            "inputs": {"model": ["4", 0], "preset": "PLUS (high strength)"},
        }
        graph["12"] = {
            "class_type": "IPAdapterAdvanced",
            "inputs": {
                "model": ["11", 0],
                "ipadapter": ["11", 1],
                "image": ["10", 0],
                "weight": style_weight,
                "weight_type": "style transfer",
                "combine_embeds": "concat",
                "start_at": 0.0,
                "end_at": 1.0,
                "embeds_scaling": "V only",
            },
        }
        model_ref = ["12", 0]

    graph["3"] = {
        "class_type": "KSampler",
        "inputs": {
            "seed": seed,
            "steps": steps,
            "cfg": cfg,
            "sampler_name": sampler,
            "scheduler": scheduler,
            "denoise": denoise,
            "model": model_ref,
            "positive": ["6", 0],
            "negative": ["7", 0],
            "latent_image": ["5", 0],
        },
    }
    graph["8"] = {"class_type": "VAEDecode", "inputs": {"samples": ["3", 0], "vae": ["4", 2]}}

    image_ref: list = ["8", 0]
    if remove_bg:
        graph["13"] = {
            "class_type": "RMBG",
            "inputs": {
                "image": ["8", 0],
                "model": "RMBG-2.0",
                "sensitivity": 1.0,
                "process_res": 1024,
                "mask_blur": 0,
                "mask_offset": 0,
                "invert_output": False,
                "background": "Alpha",
            },
        }
        image_ref = ["13", 0]

    graph["9"] = {"class_type": "SaveImage", "inputs": {"filename_prefix": "WildHunter_Batch", "images": image_ref}}
    return graph


def run_comfy_job(base_url: str, graph: dict, poll_timeout: float = 300.0) -> bytes:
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
                raise RuntimeError(f"ComfyUI execution failed: {status}")
            outputs = entry.get("outputs", {})
            save_node = outputs.get("9") or next(iter(outputs.values()), None)
            if not save_node or not save_node.get("images"):
                raise RuntimeError(f"ComfyUI finished with no output image for prompt {prompt_id}")
            img_info = save_node["images"][0]
            params = urllib.parse.urlencode({
                "filename": img_info["filename"],
                "subfolder": img_info.get("subfolder", ""),
                "type": img_info.get("type", "output"),
            })
            with urllib.request.urlopen(f"{base_url}/view?{params}", timeout=30.0) as resp:
                return resp.read()
        time.sleep(0.5)

    raise TimeoutError(f"ComfyUI job {prompt_id} timed out after {poll_timeout}s")


def save_output_png(raw_bytes: bytes, dest: Path, resize_px: int | None) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(io.BytesIO(raw_bytes)) as img:
        converted = img.convert("RGBA") if img.mode in ("RGBA", "LA", "P") else img.convert("RGB")
        if resize_px is not None:
            converted = converted.resize((resize_px, resize_px), Image.Resampling.LANCZOS)
        converted.save(dest, format="PNG")


def variant_path(base: Path, variant_idx: int, total_variants: int) -> Path:
    if total_variants <= 1:
        return base
    return base.with_name(f"{base.stem}_v{variant_idx}{base.suffix}")


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate WildHunter art assets via local ComfyUI API.")
    parser.add_argument("--xlsx", type=Path, default=DEFAULT_SHEET_XLSX, help="Path to AssetProductionSheet.xlsx")
    parser.add_argument("--sheet", action="append", choices=SUPPORTED_SHEETS, help="Sheet(s) to process (default: all)")
    parser.add_argument("--pilot-only", action="store_true", help="Only process rows with Priority == PILOT")
    parser.add_argument("--name", type=str, default=None, help="Case-insensitive substring filter on asset name")
    parser.add_argument("--checkpoint", type=str, default=None, help="SDXL checkpoint filename inside ComfyUI")
    parser.add_argument("--lightning", action="store_true", help="Preset for DreamShaperXL Turbo-Lightning (steps=6, cfg=2.0, dpmpp_sde, karras)")
    parser.add_argument("--variants", type=int, default=1, help="Number of seed variants per job (e.g. --variants 4 saves _v1.._v4)")
    parser.add_argument("--style-ref", type=Path, default=None, help="Optional reference PNG for IP-Adapter style transfer (use same category only)")
    parser.add_argument("--style-weight", type=float, default=0.55, help="IP-Adapter style weight (default: 0.55)")
    parser.add_argument("--r15-pose", action="store_true", help="Anchor character silhouette to front-facing symmetric R15 A-Pose template")
    parser.add_argument("--r15-denoise", type=float, default=0.78, help="Denoise strength when --r15-pose is active (0.74=strict A-pose, 0.82=freer; default: 0.78)")
    parser.add_argument("--keep-bg", action="store_true", help="Keep background instead of removing it with ComfyUI-RMBG")
    parser.add_argument("--remove-bg", action="store_true", help="(Deprecated: now enabled by default when ComfyUI-RMBG is installed)")
    parser.add_argument("--rmbg-file", action="append", type=Path, help="Strip background in-place from existing PNG file(s) using ComfyUI-RMBG")
    parser.add_argument("--sync-from-concepts", action="store_true", help="Only derive icons/portraits from existing 01_concept.png without calling ComfyUI")
    parser.add_argument("--regenerate-icons", action="store_true", help="Force ComfyUI generation for icons even when 01_concept.png exists")
    parser.add_argument("--steps", type=int, default=None, help="KSampler steps (default: 25, or 6 with --lightning)")
    parser.add_argument("--cfg", type=float, default=None, help="KSampler CFG (default: 7.0, or 2.0 with --lightning)")
    parser.add_argument("--sampler", type=str, default=None, help="KSampler sampler_name (default: dpmpp_2m, or dpmpp_sde with --lightning)")
    parser.add_argument("--scheduler", type=str, default="karras", help="KSampler scheduler (default: karras)")
    parser.add_argument("--seed", type=int, default=None, help="Fixed starting seed")
    parser.add_argument("--url", type=str, default="http://127.0.0.1:8188", help="ComfyUI server URL")
    parser.add_argument("--force", action="store_true", help="Overwrite existing output PNG files")
    parser.add_argument("--dry-run", action="store_true", help="Print planned jobs without generating")
    args = parser.parse_args()

    base_url = args.url.rstrip("/")

    # Direct background-removal utility mode for already-generated files
    if args.rmbg_file:
        if not has_comfy_node(base_url, "RMBG"):
            print("[ERROR] ComfyUI-RMBG node is not available at " + base_url, file=sys.stderr)
            return 1
        for raw_path in args.rmbg_file:
            target = raw_path if raw_path.is_absolute() else (ROOT / raw_path)
            if not target.exists():
                print(f"[ERROR] File not found: {target}", file=sys.stderr)
                return 1
            uploaded = upload_image(base_url, target)
            out_bytes = run_comfy_job(base_url, build_rmbg_only_graph(uploaded))
            save_output_png(out_bytes, target, None)
            print(f"Removed background (RGBA PNG): {target.relative_to(ROOT).as_posix()}")
        return 0

    variants = max(1, args.variants)
    steps = args.steps if args.steps is not None else (6 if args.lightning else 25)
    cfg = args.cfg if args.cfg is not None else (2.0 if args.lightning else 7.0)
    sampler = args.sampler if args.sampler is not None else ("dpmpp_sde" if args.lightning else "dpmpp_2m")
    scheduler = args.scheduler
    want_remove_bg = not args.keep_bg

    target_sheets = args.sheet if args.sheet else list(SUPPORTED_SHEETS)
    jobs = load_jobs(args.xlsx, target_sheets, args.pilot_only, args.name)
    if not jobs:
        print("No matching jobs found.")
        return 0

    crop_jobs: list[AssetJob] = []
    comfy_jobs: list[AssetJob] = []
    skipped = 0
    for job in jobs:
        if job.output_path.exists() and not args.force and variants == 1:
            skipped += 1
            continue
        if (
            not args.regenerate_icons
            and job.resize_px is not None
            and job.concept_source is not None
            and job.concept_source.exists()
        ):
            crop_jobs.append(job)
        elif not args.sync_from_concepts:
            comfy_jobs.append(job)

    print(
        f"Matched {len(jobs)} job(s): {len(crop_jobs)} concept-crop icon(s), "
        f"{len(comfy_jobs)} ComfyUI job(s) x{variants} variant(s), {skipped} skipped."
    )
    for job in crop_jobs:
        rel_src = job.concept_source.relative_to(ROOT).as_posix() if job.concept_source else ""
        rel_out = job.output_path.relative_to(ROOT).as_posix()
        mode = "BUST PORTRAIT" if job.is_portrait else "ICON"
        print(f"  [CROP {mode}] {job.name}: {rel_src} -> {rel_out} [{job.resize_px}x{job.resize_px}]")
    for idx, job in enumerate(comfy_jobs, 1):
        size_label = f"{job.resize_px}x{job.resize_px}" if job.resize_px else "1024x1024"
        rel_out = job.output_path.relative_to(ROOT).as_posix()
        bg_label = "transparent" if want_remove_bg else "studio-bg"
        print(f"  [COMFY {idx}/{len(comfy_jobs)}] ({job.sheet} | {job.priority}) {job.name} -> {rel_out} [{size_label}, {bg_label}, x{variants}]")

    if args.dry_run:
        return 0

    portrait_crops = load_portrait_crops()
    for job in crop_jobs:
        assert job.concept_source is not None and job.resize_px is not None
        cat_map = portrait_crops.get(job.atlas_category or "", {}) if isinstance(portrait_crops, dict) else {}
        override = cat_map.get(job.entity_id or "") if isinstance(cat_map, dict) else None
        derive_icon_from_concept(job.concept_source, job.output_path, job.resize_px, job.is_portrait, override)
        tag = " (tuned box)" if override else ""
        print(f"  -> Cropped {job.output_path.relative_to(ROOT).as_posix()} from {job.concept_source.name}{tag}")

    if not comfy_jobs:
        print("Done.")
        return 0

    try:
        checkpoint = args.checkpoint or detect_default_checkpoint(base_url)
    except urllib.error.URLError as exc:
        print(f"[ERROR] Cannot connect to ComfyUI at {base_url}: {exc}", file=sys.stderr)
        print("Start ComfyUI via run_nvidia_gpu.bat first (see docs/COMFYUI_RTX5060_SETUP.md).", file=sys.stderr)
        return 1

    remove_bg = want_remove_bg
    if remove_bg and not has_comfy_node(base_url, "RMBG"):
        print("[WARN] ComfyUI-RMBG node not detected; falling back to --keep-bg. Install ComfyUI-RMBG via Manager for transparent PNGs.")
        remove_bg = False

    ckpt_lower = checkpoint.lower()
    if not args.lightning and args.steps is None and ("lightning" in ckpt_lower or "turbo" in ckpt_lower):
        steps = 6
        cfg = 2.0
        if args.sampler is None:
            sampler = "dpmpp_sde"
        print(f"[Auto] Detected Lightning/Turbo checkpoint '{checkpoint}' -> steps={steps}, cfg={cfg}, sampler={sampler}")

    uploaded_ref: str | None = None
    if args.style_ref is not None:
        ref_path = args.style_ref if args.style_ref.is_absolute() else (ROOT / args.style_ref)
        if not ref_path.exists():
            print(f"[ERROR] Style reference file not found: {ref_path}", file=sys.stderr)
            return 1
        uploaded_ref = upload_image(base_url, ref_path)
        print(f"Uploaded style reference: {ref_path.name} -> {uploaded_ref} (weight={args.style_weight})")

    uploaded_pose: str | None = None
    uploaded_baby_pose: str | None = None
    if args.r15_pose:
        if not DEFAULT_R15_GUIDE.exists():
            print(f"[ERROR] R15 pose guide not found: {DEFAULT_R15_GUIDE}", file=sys.stderr)
            return 1
        uploaded_pose = upload_image(base_url, DEFAULT_R15_GUIDE)
        print(f"Uploaded R15 low A-Pose guide: {DEFAULT_R15_GUIDE.name} (denoise={args.r15_denoise})")
        if BABY_R15_GUIDE.exists():
            uploaded_baby_pose = upload_image(base_url, BABY_R15_GUIDE)
            print(f"Uploaded Baby R15 low A-Pose guide: {BABY_R15_GUIDE.name} (denoise={args.r15_denoise})")

    print(f"Using checkpoint: {checkpoint} | steps={steps} | cfg={cfg} | sampler={sampler}/{scheduler} | remove_bg={remove_bg} | r15_pose={args.r15_pose}")
    base_seed = args.seed if args.seed is not None else random.randint(1, 2**31 - 1)
    seed_cursor = base_seed

    for idx, job in enumerate(comfy_jobs, 1):
        job_pose = uploaded_baby_pose if (uploaded_baby_pose and any(p in job.name for p in BABY_R15_PREFABS)) else uploaded_pose
        for v in range(1, variants + 1):
            dest = variant_path(job.output_path, v, variants)
            if dest.exists() and not args.force:
                print(f"  [SKIP] {dest.relative_to(ROOT).as_posix()} exists")
                continue
            started = time.monotonic()
            tag = f" v{v}/{variants}" if variants > 1 else ""
            print(f"[{idx}/{len(comfy_jobs)}{tag}] Generating {job.name} (seed={seed_cursor})...", flush=True)
            graph = build_prompt_graph(
                checkpoint=checkpoint,
                positive=job.prompt,
                negative=job.negative,
                seed=seed_cursor,
                steps=steps,
                cfg=cfg,
                sampler=sampler,
                scheduler=scheduler,
                width=1024,
                height=1024,
                uploaded_style_ref=uploaded_ref,
                style_weight=args.style_weight,
                remove_bg=remove_bg,
                uploaded_pose_guide=job_pose,
                pose_denoise=args.r15_denoise,
            )
            raw = run_comfy_job(base_url, graph)
            save_output_png(raw, dest, job.resize_px)
            elapsed = time.monotonic() - started
            print(f"    -> Saved {dest.relative_to(ROOT).as_posix()} ({elapsed:.1f}s)")
            seed_cursor += 1

    print("Done.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
