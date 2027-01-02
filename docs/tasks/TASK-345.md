# TASK-345: Differentiate ranged shots at the combat camera

- **Owner**: Cursor (Grok 4.7 High)
- **Recommended Model**: Cursor (Grok 4.7 High)
- **Status**: DONE (Field 122/122, full 1594/1594, exit 0)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-344 DONE and reviewed

## 1. Goal
Distinguish a protein orb, bolt and lob at the zoom shown near 00:05–00:09 of D:/OBSRecoding/전투테스트.mp4.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/FieldMobLodRules.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/FieldShotPool.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
- `tests/unit/FieldMobLodRules.spec.luau`
- `tests/unit/FieldShotPool.spec.luau`
- This ticket for verification results.

### Out of Scope
Keep TASK-342 explicit joints, disk center impact, TASK-343 movement and TASK-344 attack markers intact. No hit feedback redesign, shot speed, hitbox, warning radius, packet, prefab or table edits. Stop before TASK-346. No Studio edits or docs/HANDOFF.md updates.

## 3. Reference
See docs/ARCHITECTURE.md (Field Mobs), docs/ASSET_SPEC.md and docs/kds-index.md. Use existing WildHunter modules. No external port.

## 4. Specification & Data Contracts
1. Add pure FieldMobLodRules.shotStyle(path: string?, reduced: boolean): { accentHex: string?, trailStuds: number, widthScale: number }. Select by resolved path. Use MonsterWeapon/ShotProtein cyan 61EEFF (short rounded tail 3.8 studs, width 1.25), MonsterWeapon/ShotBolt amber FFBE46 (straight narrow 6 studs, width 1.05), MonsterWeapon/ShotKettlebell coral FF536D (arc 3 studs, width 1.15). Unknown and empty paths preserve fallback. These are initial presentation targets.
2. Apply via existing shot pool after acquisition and before enabling trails. Keep white core, gold arrowheads and dark weight. Blend from white through weapon accent to existing floor accent at the tip. Preserve floor tint on fins. Use Trail.Lifetime = clamp(trailStuds / speed, 0.05, 0.18) for finite speed > 0. Restore authored defaults otherwise. Apply width via cached NumberSequence, no cumulative scaling. Reduced VFX halves decorative length and retains the body and full danger disk.
3. Cache authored trail properties once and restore before reuse. No new RenderStepped connections, per-frame allocations, extra Parts or descendant scans for styling. Keep 75/140 stud thresholds, pooling cap, early cancellation, one landing burst and Trail:Clear. Preserve existing method callers with optional args or a dedicated method. Read existing tests first.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Test each path, fallback, reduced mode, invalid speed, 75/140 boundaries and floor switches.
- [x] Repeat 100 mixed acquire/release cycles, no growing joint/part count or leaked color, width or lifetime. Spin, trajectory and disk radius unchanged.
- [x] Full scripts/verify.ps1 exits 0. Keep Studio visual checks separate.

Pending Studio check: on B15 at the combat-camera zoom from 전투테스트.mp4 00:05–00:09, fire ProteinWand, WristCrossbow and Kettlebell shots. Confirm cyan rounded protein trails, amber long bolts and coral lob arcs, white cores, floor-tinted fins, gold arrowheads, dark kettlebell weight, and the landing disk. Toggle Reduced VFX and confirm shorter trails with the disk still visible. Leave and re-enter so pooled shots keep the same size and colors.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor (Grok 4.7 High)에서 AGENTS.md 및 docs/tasks/TASK-345.md를 읽고 TASK-345만 진행하세요.
TASK-344 완료 및 검수 후 시작하세요. 기존 미커밋 변경을 보존하고 Scope & Files와 Out of Scope를 준수하세요.
프로틴 완드·석궁·케틀벨의 색상과 궤적을 구분하고 재사용 시 스타일 복원과 LOD를 검증하세요.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
완료 조건과 exit 0 확인 후 해당 문서만 DONE 처리하고 변경 파일, 테스트 수, 남은 Studio 확인 사항을 보고하세요.
다음 티켓 착수, Cursor CLI 위임, git push 금지.
```
