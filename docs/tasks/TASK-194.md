# TASK-194: Fix B5/B6/B11/B12 Boss Mesh & Skinning Tears (Blender + FBX Re-export)

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(3D asset cleanup, Blender MCP / automated Blender Python script, FBX re-export)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) if Blender pipeline or Studio re-import contract conflicts with `scripts/studio/normalize_stage_bosses.luau`.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Eliminate visible mesh tearing/gaps during bend and stride animations on 4 Tripo-rigged bosses (B5 Crocodile, B6 Gorilla, B11 Bear, B12 Dragon) by welding split boundary vertices, smoothing waist/thigh skin weights in Blender, and re-exporting clean FBX files ready for Roblox Studio re-import.

## 2. Scope & Files
### Create / Modify
- `scripts/blender/fix_boss_skinning_tears.py` *(new reusable headless Blender Python script)*
- `assets/meshes/Boss/stage5boss/tripo_convert_2f428d42-c87a-424f-87ee-6276b53c487f.fbx` *(B5 악어 — waist / upper-butt tear when bending forward)*
- `assets/meshes/Boss/stage6boss/tripo_convert_add3f48c-87e9-4b4a-ad35-18175f7d376d.fbx` *(B6 고릴라 — waist / upper-butt + thigh tears)*
- `assets/meshes/Boss/stage11boss/tripo_convert_3fbf79d1-2493-48f1-a5f4-718757fe5c22.fbx` *(B11 곰 — thigh tears)*
- `assets/meshes/Boss/stage12boss/tripo_convert_a7b43c39-5e6f-4f56-bac3-db93835380e3.fbx` *(B12 드래곤 — waist / upper-butt + thigh tears)*

### Out of Scope (Do NOT touch)
- Any Luau code under `src/` or `tests/`.
- Other boss FBX files (`stage2..4`, `stage7..10`, `stage13`, `StageTutorial`).
- Tail attachment / `HumanoidRigDescription` normalization logic inside `scripts/studio/normalize_stage_bosses.luau` (only run it after Studio re-import if Studio MCP is explicitly invoked).

## 3. Reference (Optional — KDS Reuse)
- Boss Studio normalization contract: `scripts/studio/normalize_stage_bosses.luau` (requires `mixamorig:*` 19-bone hierarchy intact, single or intact skinned MeshPart hierarchy, upright A-pose, tailless body).

## 4. Specification & Data Contracts
- **Per-Boss Target Regions**:
  | Boss | FBX Path | Tear Zones | Target Bones |
  |---|---|---|---|
  | B5 악어 | `assets/meshes/Boss/stage5boss/tripo_convert_2f428d42-c87a-424f-87ee-6276b53c487f.fbx` | 상체 숙일 때 엉덩이 위쪽(허리) | `mixamorig:Hips`, `mixamorig:Spine`, `mixamorig:Spine1` |
  | B6 고릴라 | `assets/meshes/Boss/stage6boss/tripo_convert_add3f48c-87e9-4b4a-ad35-18175f7d376d.fbx` | 엉덩이 위쪽(허리) + 허벅지 | `mixamorig:Hips`, `mixamorig:Spine`, `mixamorig:Spine1`, `mixamorig:LeftUpLeg`, `mixamorig:RightUpLeg` |
  | B11 곰 | `assets/meshes/Boss/stage11boss/tripo_convert_3fbf79d1-2493-48f1-a5f4-718757fe5c22.fbx` | 허벅지 | `mixamorig:Hips`, `mixamorig:LeftUpLeg`, `mixamorig:RightUpLeg` |
  | B12 드래곤 | `assets/meshes/Boss/stage12boss/tripo_convert_a7b43c39-5e6f-4f56-bac3-db93835380e3.fbx` | 엉덩이 위쪽(허리) + 허벅지 | `mixamorig:Hips`, `mixamorig:Spine`, `mixamorig:Spine1`, `mixamorig:LeftUpLeg`, `mixamorig:RightUpLeg` |

- **Processing Pipeline (Automated via Blender MCP or `scripts/blender/fix_boss_skinning_tears.py`)**:
  1. **Import FBX** preserving armature, bone names (`mixamorig:*`), scale, UV maps, vertex groups, and packed textures (`use_custom_normals=True`, `automatic_bone_orientation=False`).
  2. **Weld Split Boundary Vertices (`Merge by Distance`)**:
     - Enter Edit Mode on each skinned mesh and run `bpy.ops.mesh.remove_doubles(threshold=0.002, use_unselected=False)` (or tune `0.001..0.003` only on non-manifold / open boundary edges first so UV seams don't collapse unrelated geometry).
     - Recalculate consistent outside normals only if flipped; preserve UVs and material slots.
     - Log before/after vertex count and open boundary edge count per boss.
  3. **Skin Weight Smoothing on Waist & Thigh Seams**:
     - Select vertices belonging to the target bone groups for each boss (`Hips`/`Spine`/`Spine1` for waist; `Hips`/`LeftUpLeg`/`RightUpLeg` for thighs), specifically focusing on vertices within the transition band around the joint planes.
     - Run `bpy.ops.object.vertex_group_smooth(group_select_mode='ALL', factor=0.5, repeat=3, expand=0.25)` (tune `repeat=2..4` so bending torso forward ~45° and raising/spreading thighs ~45° shows zero splits or harsh creases).
     - Enforce Roblox skinning limits: `bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=4)` followed by `bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)`.
  4. **Pose Verification (Before Export)**:
     - Temporarily pose `mixamorig:Spine` + `mixamorig:Spine1` forward pitch (~35°–45°) and `mixamorig:LeftUpLeg` / `mixamorig:RightUpLeg` (~35°–45°) in Blender, inspect/render verification frames (waist rear + thigh inner/outer), confirm zero holes/tears, then **reset all pose bones to rest pose (`loc=0, rot=identity, scale=1`)** before export.
  5. **FBX Re-Export**:
     - Export back to each exact source FBX path with `path_mode='COPY'`, `embed_textures=True`, `add_leaf_bones=False`, `bake_anim=False`, `use_mesh_modifiers=False` (keep Armature modifier live, do not apply it).
     - Verify bone names still match all 19 `mixamorig:*` bones required by `scripts/studio/normalize_stage_bosses.luau`.

## 5. Acceptance Criteria
- [x] `scripts/blender/fix_boss_skinning_tears.py` is committed and runs cleanly across all 4 boss FBX files.
- [x] All 4 FBX files preserve exact `mixamorig:*` bone names, embedded textures, rest pose, and <= 4 bone weights per vertex (normalized to 1.0).
- [x] Blender posed check confirms zero mesh gaps on upper-butt/waist (B5, B6, B12) and thighs (B6, B11, B12).
- [x] Provide a short Studio handoff checklist for the user to re-import the 4 FBX files into `Workspace.boss5 / boss6 / boss11 / boss12` and run `scripts/studio/normalize_stage_bosses.luau` (or execute via Studio MCP if connected and requested).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** *(Codex — 3D / Blender MCP)*
```text
Read docs/tasks/TASK-194.md and implement strictly within its Scope & Files and Specification.
Use Blender MCP or run a headless Blender Python script (`scripts/blender/fix_boss_skinning_tears.py`) to fix the 4 boss FBX files (B5, B6, B11, B12): Merge by Distance on split seam vertices, smooth waist (Hips/Spine/Spine1) and thigh (Hips/LeftUpLeg/RightUpLeg) skinning weights, limit to 4 bones & normalize, verify under bent-waist and raised-thigh test poses, reset to rest pose, and re-export FBX with embedded textures intact.
Do NOT modify any Luau files under src/ or tests/. Do NOT update docs/HANDOFF.md.
Update Status in docs/tasks/TASK-194.md to DONE and report per-boss vertex weld counts, weight smoothing params, and Studio re-import checklist.
```

## 7. Blender 5.3.1 results

| Boss | Welded pairs | Vertices before → after | Open edges before → after | Smoothing selection |
|---|---:|---:|---:|---:|
| B5 | 34 | 5601 → 5575 | 400 → 340 | 599 |
| B6 | 76 | 5291 → 5233 | 170 → 28 | 688 |
| B11 | 48 | 5225 → 5179 | 154 → 60 | 683 |
| B12 | 64 | 5377 → 5336 | 225 → 135 | 696 |

The original rims were offset and had unequal vertex counts. Subdividing the coarser edges and aligning corresponding pairs before Merge by Distance (0.002) accounts for the difference between welds and net vertex reduction. Removed the internal B12 waistband fan and filled small openings in B6 and B12 shorts. Smoothing used factor 0.5, repeat 3, expand 0.25 in the specified bands, followed by a four-influence limit and normalization.

Rear and thigh views at 44° total spine bend and 40° thigh lift with 20° spread showed no gaps at the specified seams. Unrelated open edges remain, including a small opening below the B6 knee. FBX round trips retained all 65 bones including the 19 Studio bindings, hierarchy, rest geometry, UV layer and material counts, and embedded texture bytes. The full gate passed 1030/1030 tests.

### Studio handoff (pending)

1. Back up the four existing Boss prefabs. Import the skinned FBXs as Workspace.boss5, boss6, boss11 and boss12. Check upright rest pose, textures and scale.
2. In Edit mode, use scripts/studio/normalize_stage_bosses.luau. In the Command Bar copy only, replace the final return with the loop below. This replaces only the four target Boss prefabs and retains the Workspace sources.
   ```luau
   for _, n in ipairs({5, 6, 11, 12}) do
       print(normalizeStageBosses(n, n, false))
   end
   ```
3. Inspect ServerStorage.Prefabs.Stage<N>.Boss for 19 rig bindings and the Hips tail constraint. Preview bend and stride animations from behind and both sides before saving.
