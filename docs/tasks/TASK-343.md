# TASK-343: Keep hunters as chase targets and bound crowd spacing

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (full 1581/1581, exit 0)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-342 DONE and reviewed

## 1. Goal
Stop long flanking routes on open ground without removing bridge navigation or rotating the attack queue.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `src/ReplicatedStorage/Shared/Rules/FieldFormationRules.luau`
- `tests/sim/FieldSwarmScale.spec.luau`
- `tests/unit/FieldFormationRules.spec.luau`
- This ticket for verification results.

### Out of Scope
No changes to global spacing, per-target and room caps, routes across water, damage, aggro, content or client presentation. No Studio edits or docs/HANDOFF.md updates.

## 3. Reference
See docs/ARCHITECTURE.md (Field Mobs), docs/ASSET_SPEC.md and docs/kds-index.md. Use existing WildHunter modules. No external port.

## 4. Specification & Data Contracts
- Observed D:/OBSRecoding/전투테스트.mp4 at 00:06.8–00:08.8. Mobs on the right diverge on an open lane. The old code sent every chasing mob toward a world-axis slot, including overflow points outside weapon range.
- For authored packs only, send out-of-range pursuit to the hunter through routeToward. Candidate.bearing: number? carries atan2(dx,dz) at contact. Within range a denied attacker may choose its nearest open sector or neighbor on its own side within 60 degrees. Hold the approach bearing on overflow. Preserve desiredRadius inside attack reach. Missing bearing retains legacy callers.
- Adjust only on a common walkable plate. Face the hunter and reset stale route progress during local spacing. Preserve collision separation, protected pads and retreat behavior. Do not allocate extra attackers.
- B15 probe, 18 mobs, 100 ticks at 0.1 s with zeroRng. Hunter x=0, z=130+min(step,35)*0.9. Among chase samples with an intent and distance > range+1, far-side intentions fell from 294/1008 to 0/784. Out-of-reach intentions fell from 669 to 0. Unique attackers rose from 14 to 16. Peak mobs within eight studs rose from 12 to 14. Check pressure in Studio. These counts describe the simulation, not the video.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Moving hunter regression (range+2 margin), mixed melee and ranged, no far pursuit slot.
- [x] 24-candidate crowd on the angular seam keeps bounded local positions and both flanks. Existing B12 rotation and bridge tests pass.
- [x] Full scripts/verify.ps1 exits 0. Keep Studio visual checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex (GPT-6.3 Astra)에서 AGENTS.md 및 docs/tasks/TASK-343.md를 읽고 TASK-343만 진행하세요.
TASK-342 완료 및 검수 후 시작하세요. 기존 미커밋 변경을 보존하고 Scope & Files와 Out of Scope를 준수하세요.
회귀 테스트 및 구현 범위만 확인하세요.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
완료 조건과 exit 0 확인 후 해당 문서만 DONE 처리하고 변경 파일, 테스트 수, 남은 Studio 확인 사항을 보고하세요.
다음 티켓 착수, Cursor CLI 위임, git push 금지.
```
