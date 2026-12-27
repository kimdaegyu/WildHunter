# TASK-192: Stage 3A — Blender MCP Procedural UV Telegraph Meshes (`Disc` / `Donut` / `Cone` / `ShockwaveRing`) & Studio Upload

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(Blender MCP procedural 3D mesh generation, clean polar-UV unwrapping, and Roblox Studio mesh upload per `AGENTS.md`)*
- **Fallback Escalation**: Antigravity (`Gemini Neon`) for registry verification if needed.
- **Depends On**: `TASK-189` (`TelegraphVfxAssets.luau` with `Meshes` table)
- **Status**: DONE (4/4 meshes uploaded and verified with ForceField and TextureID, verify.ps1 exit 0, 1025/1025 tests passed across 110 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Use Blender MCP to procedurally generate 4 ultra-low-poly, polar-UV-mapped unit meshes (`Disc`, `Donut`, `Cone`, `ShockwaveRing`) designed for Roblox `Enum.Material.ForceField` + custom `TextureID` shaders, upload them to Roblox, and populate their `rbxassetid://` MeshIds in `TelegraphVfxAssets.Meshes` without touching Rojo-managed Studio folders.

## 2. Scope & Files
### Create / Modify
- `assets/meshes/vfx/telegraph/tg_mesh_disc.fbx` *(or `.glb` — source mesh exported via Blender MCP)*
- `assets/meshes/vfx/telegraph/tg_mesh_donut.fbx` *(source mesh exported via Blender MCP)*
- `assets/meshes/vfx/telegraph/tg_mesh_cone.fbx` *(source mesh exported via Blender MCP)*
- `assets/meshes/vfx/telegraph/tg_mesh_shockwave_ring.fbx` *(source mesh exported via Blender MCP)*
- `src/ReplicatedStorage/Core/TelegraphVfxAssets.luau` *(populate real positive `assetId`s inside `TelegraphVfxAssets.Meshes` for `Disc`, `Donut`, `Cone`, `ShockwaveRing`)*
- `tests/unit/TelegraphVfxAssets.spec.luau` *(assert all 4 `Meshes` entries return non-empty `"rbxassetid://<digits>"` strings from `getMeshUrl`)*

### Out of Scope (Do NOT touch)
- `BossTelegraphController.luau`, `TelegraphVisualRules.luau`, `default.project.json`, `ServerStorage.Prefabs`, or `docs/HANDOFF.md`.
- Runtime `ForceField` mesh instantiation & element theming — handled in `TASK-193`.

## 3. Reference (Existing Repo Conventions)
- `src/ReplicatedStorage/Core/TelegraphVfxAssets.luau` (`MeshKey = "Disc" | "Donut" | "Cone" | "ShockwaveRing"`).
- `AGENTS.md`: Developer NEVER edits Blender manually; all procedural geometry/UV generation runs via **Blender MCP**. Never put unmanaged Studio instances inside Rojo-synced `ReplicatedStorage` folders — registering MeshIds in `TelegraphVfxAssets.luau` allows `TASK-193` to instantiate them cleanly via `AssetService:CreateMeshPartAsync`.

## 4. Specification & Data Contracts

### 4.1 Procedural Mesh Geometry & UV Contracts (Blender MCP)
All 4 meshes MUST:
- Use **Y-up** Roblox orientation (flat on the XZ plane, normal facing `+Y`, centered at origin `(0, 0, 0)`), transforms applied (`Scale = 1, 1, 1`, `Rotation = 0, 0, 0`), clean outward normals, single UV map (`UVMap`), and zero unused materials/bones.
- Stay ultra-lightweight so dozens of simultaneous telegraphs cost almost zero vertices on mobile.

| `MeshKey` | Filename | Canonical Bounding Size (Studs / Units) | Topology Budget | Exact UV Mapping Contract |
|---|---|---|---|---|
| `Disc` | `tg_mesh_disc.fbx` | Diameter `2.0` (radius `1.0`), height `0.04` thin double-cap or single top face + tiny rim bevel | `<= 160` tris (`32` radial segments × `2` concentric rings) | **Planar centered `[0..1, 0..1]`** (`(x+1)/2, (z+1)/2`) so `DiscRadial` (`tg_disc_radial.png`) maps 1:1 with zero seam pinching |
| `Donut` | `tg_mesh_donut.fbx` | Outer diameter `2.0` (outer `R=1.0`), inner hole diameter `1.0` (inner `R=0.5`), height `0.04` | `<= 160` tris (`40` radial segments) | **Polar strip UV**: `U = angle / (2π)` tiled `4x` around circumference, `V = 0` at inner edge → `V = 1` at outer edge so radial gradient & scrolling energy textures wrap seamlessly |
| `Cone` | `tg_mesh_cone.fbx` | Unit radius `1.0` sector centered on `+Z` (`-45°..+45°` = `90°` total span, scalable in X/Z for arbitrary cone half-angles), height `0.04` | `<= 96` tris (`16` radial arc segments × `2` rings) | **Polar fan UV**: `U = normalized arc angle [0..1]`, `V = radius [0..1]` (apex `0` → outer arc `1`) so radial gradients and `ForceField` scanlines sweep cleanly outward |
| `ShockwaveRing` | `tg_mesh_shockwave_ring.fbx` | Outer diameter `2.0`, shallow flared skirt height `0.65` (flaring upward/outward like an Aion 2 ground shockwave dome-ring) | `<= 220` tris (`32` radial segments) | **Polar strip UV**: `U = angle / (2π)` tiled `3x`, `V = 0` at bottom floor edge → `V = 1` at flared upper lip so `JumpWaveWall` / `RimCurtain` fades cleanly to transparent at the lip |

### 4.2 Roblox Upload & Registration Rules
1. Import/upload all 4 meshes to Roblox (via Roblox Studio MCP / Studio Asset Manager) and verify each uploaded MeshId loads cleanly with `Enum.Material.ForceField` and a test `TextureID`.
2. Update `TelegraphVfxAssets.Meshes` in `src/ReplicatedStorage/Core/TelegraphVfxAssets.luau` with the 4 real positive numeric `assetId`s.
3. Keep `TelegraphVfxAssets.luau` 100% pure Luau (zero Roblox engine globals).

## 5. Acceptance Criteria (Automated Tests + Asset Verification)
- [x] All 4 mesh files exist under `assets/meshes/vfx/telegraph/` with verified Y-up orientation, triangle budgets, and UV layouts.
- [x] All 4 MeshIds uploaded and populated in `src/ReplicatedStorage/Core/TelegraphVfxAssets.luau`.
- [x] `tests/unit/TelegraphVfxAssets.spec.luau` verifies all 4 `Meshes` entries have positive numeric `assetId`s and valid `"rbxassetid://<digits>"` URLs.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`** *(Blender MCP 3D mesh generation + Roblox upload)*
```text
Read docs/tasks/TASK-192.md and implement strictly within its Scope & Files and Data Contracts.
Use Blender MCP to procedurally generate the 4 Y-up polar/planar UV-mapped telegraph meshes under assets/meshes/vfx/telegraph/ matching the exact triangle budgets and UV contracts in Section 4.1, upload them to Roblox, and register their MeshIds in src/ReplicatedStorage/Core/TelegraphVfxAssets.luau (updating tests/unit/TelegraphVfxAssets.spec.luau).
Do NOT modify BossTelegraphController.luau, default.project.json, or anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On exit 0, update `Status` in `docs/tasks/TASK-192.md` to `DONE` (with pass totals) and list the 4 uploaded MeshIds and triangle counts concisely.
```
