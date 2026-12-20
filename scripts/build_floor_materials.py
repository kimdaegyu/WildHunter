"""Build seamless 512x512 stylized PBR floor textures (Albedo + Normal + Roughness)
from raw 1:1 hand-painted source images under assets/textures/materials/raw/.

Pure Pillow (no numpy required) so it runs cleanly in standard Windows Python.
Usage:
    python -B scripts/build_floor_materials.py
"""

from __future__ import annotations

import math
import pathlib
from PIL import Image, ImageChops, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
RAW_DIR = ROOT / "assets" / "textures" / "materials" / "raw"
OUT_DIR = ROOT / "assets" / "textures" / "materials"
SIZE = 512

# Per-texture tuning: (normal_strength, rough_min, rough_max, desaturate_ratio)
# desaturate_ratio keeps albedo bright & tint-friendly for Roblox Part.Color multiplication.
TUNING: dict[str, tuple[float, int, int, float]] = {
    "wh_lobby_grass": (1.1, 205, 240, 0.35),
    "wh_lobby_plaza": (1.6, 195, 232, 0.35),
    "wh_lobby_dirt": (1.4, 190, 228, 0.20),
    "wh_mire_moss": (1.5, 195, 235, 0.25),
    "wh_canyon_sand": (1.5, 200, 238, 0.20),
    "wh_basalt_tile": (1.7, 185, 228, 0.60),
    "wh_snow_studs": (1.3, 175, 218, 0.25),
}


def make_seamless(img: Image.Image, band: int = 8) -> Image.Image:
    """Only soften an edge axis if its wrap-around pixel delta exceeds threshold (> 6.0).
    Uses local opposite-edge cross-blend instead of interior overlay so tiles stay razor-sharp."""
    w, h = img.size
    rgb = img.convert("RGB")
    px = rgb.load()
    lr = sum(abs(px[0, y][c] - px[w - 1, y][c]) for y in range(h) for c in range(3)) / (h * 3)
    tb = sum(abs(px[x, 0][c] - px[x, h - 1][c]) for x in range(w) for c in range(3)) / (w * 3)
    if lr <= 6.0 and tb <= 6.0:
        return rgb

    out = rgb.copy()
    opx = out.load()
    if lr > 6.0:
        src_px = rgb.load()
        for y in range(h):
            for d in range(band):
                t = 0.5 * (1.0 - d / band)
                l_col = src_px[d, y]
                r_col = src_px[w - 1 - d, y]
                opx[d, y] = tuple(int(round(l_col[c] * (1.0 - t) + r_col[c] * t)) for c in range(3))
                opx[w - 1 - d, y] = tuple(int(round(r_col[c] * (1.0 - t) + l_col[c] * t)) for c in range(3))
    if tb > 6.0:
        src2 = out.copy()
        src_px = src2.load()
        for x in range(w):
            for d in range(band):
                t = 0.5 * (1.0 - d / band)
                t_col = src_px[x, d]
                b_col = src_px[x, h - 1 - d]
                opx[x, d] = tuple(int(round(t_col[c] * (1.0 - t) + b_col[c] * t)) for c in range(3))
                opx[x, h - 1 - d] = tuple(int(round(b_col[c] * (1.0 - t) + t_col[c] * t)) for c in range(3))
    return out


def lift_for_roblox_tint(img: Image.Image, desaturate: float) -> Image.Image:
    """Keep albedo bright and mildly desaturated so Roblox Part.Color multiplies cleanly
    without making the floor dark or muddy."""
    rgb = img.convert("RGB")
    px = rgb.load()
    w, h = rgb.size
    # Compute mean luminance so we lift average brightness toward ~212/255
    total_lum = 0.0
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            total_lum += 0.299 * r + 0.587 * g + 0.114 * b
    mean_lum = max(1.0, total_lum / (w * h))
    target_lum = 216.0
    gain = min(1.35, max(0.92, target_lum / mean_lum))

    out = Image.new("RGB", (w, h))
    opx = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            lum = 0.299 * r + 0.587 * g + 0.114 * b
            # Mild desaturation toward neutral luminance for crisp Part.Color tinting
            nr = r * (1.0 - desaturate) + lum * desaturate
            ng = g * (1.0 - desaturate) + lum * desaturate
            nb = b * (1.0 - desaturate) + lum * desaturate
            # Soft contrast compression around mean + brightness lift
            nr = (nr - mean_lum) * 0.88 + mean_lum
            ng = (ng - mean_lum) * 0.88 + mean_lum
            nb = (nb - mean_lum) * 0.88 + mean_lum
            opx[x, y] = (
                max(0, min(255, int(round(nr * gain)))),
                max(0, min(255, int(round(ng * gain)))),
                max(0, min(255, int(round(nb * gain)))),
            )
    return out


def build_normal_and_roughness(
    albedo: Image.Image, strength: float, rough_min: int, rough_max: int
) -> tuple[Image.Image, Image.Image]:
    """Generate wrap-around tangent-space NormalMap and matte cartoon RoughnessMap."""
    gray = albedo.convert("L").filter(ImageFilter.GaussianBlur(radius=1.0))
    w, h = gray.size
    gpx = gray.load()

    # Find gentle 5th-95th luminance range for roughness normalization
    vals = [gpx[x, y] for y in range(0, h, 2) for x in range(0, w, 2)]
    vals.sort()
    lo = vals[int(len(vals) * 0.05)]
    hi = max(lo + 1, vals[int(len(vals) * 0.95)])

    normal = Image.new("RGB", (w, h))
    rough = Image.new("L", (w, h))
    npx = normal.load()
    rpx = rough.load()

    for y in range(h):
        ym = (y - 1) % h
        yp = (y + 1) % h
        for x in range(w):
            xm = (x - 1) % w
            xp = (x + 1) % w
            # 3x3 Sobel gradient on toroidal wrap
            tl, t, tr = gpx[xm, ym], gpx[x, ym], gpx[xp, ym]
            l, c, r = gpx[xm, y], gpx[x, y], gpx[xp, y]
            bl, b, br = gpx[xm, yp], gpx[x, yp], gpx[xp, yp]
            dx = ((tr + 2 * r + br) - (tl + 2 * l + bl)) / (255.0 * 4.0)
            dy = ((bl + 2 * b + br) - (tl + 2 * t + tr)) / (255.0 * 4.0)
            nx = -dx * strength
            ny = -dy * strength
            nz = 1.0
            inv_len = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
            npx[x, y] = (
                max(0, min(255, int(round((nx * inv_len * 0.5 + 0.5) * 255)))),
                max(0, min(255, int(round((ny * inv_len * 0.5 + 0.5) * 255)))),
                max(0, min(255, int(round((nz * inv_len * 0.5 + 0.5) * 255)))),
            )
            # Higher height (brighter stone top) -> slightly smoother; mortar/recess -> rougher
            t_norm = max(0.0, min(1.0, (c - lo) / (hi - lo)))
            rv = int(round(rough_max - t_norm * (rough_max - rough_min)))
            rpx[x, y] = max(0, min(255, rv))

    return normal, rough


def process_one(raw_path: pathlib.Path) -> str:
    stem = raw_path.stem
    if stem.endswith("_raw"):
        stem = stem[:-4]
    strength, rmin, rmax, desat = TUNING.get(stem, (1.4, 195, 232, 0.25))

    src = Image.open(raw_path).convert("RGB").resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    seamless = make_seamless(src, band=28)
    albedo = lift_for_roblox_tint(seamless, desaturate=desat)
    normal, rough = build_normal_and_roughness(albedo, strength, rmin, rmax)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    albedo.save(OUT_DIR / f"{stem}_albedo.png", optimize=True)
    normal.save(OUT_DIR / f"{stem}_normal.png", optimize=True)
    rough.save(OUT_DIR / f"{stem}_roughness.png", optimize=True)
    return f"{stem}: albedo + normal + roughness ({SIZE}x{SIZE})"


def main() -> int:
    if not RAW_DIR.exists():
        print(f"No raw folder: {RAW_DIR}")
        return 1
    files = sorted(
        p for p in RAW_DIR.iterdir() if p.is_file() and p.suffix.lower() in {".png", ".jpg", ".jpeg"}
    )
    if not files:
        print(f"No raw textures found in {RAW_DIR}")
        return 0
    for p in files:
        print(process_one(p))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
