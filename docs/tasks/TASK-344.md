# TASK-344: Synchronize readable enemy windups with field motion

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (full 1584/1584, exit 0)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-343 DONE and reviewed

## 1. Goal
Show which weapon is about to strike without changing animation IDs or server authority.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/FieldWeaponCue.luau`
- `src/ReplicatedStorage/Shared/Util/MobMotionBuffer.luau`
- `tests/unit/MobMotionBuffer.spec.luau`
- `tests/unit/FieldWeaponCue.spec.luau`
- This ticket for verification results.

### Out of Scope
No packet or damage changes, new assets, published clips, HUD, projectile tuning or camera effects. No Studio edits or docs/HANDOFF.md updates.

## 3. Reference
See docs/ARCHITECTURE.md (Field Mobs), docs/ASSET_SPEC.md and docs/kds-index.md. Use existing WildHunter modules. No external port.

## 4. Specification & Data Contracts
- MobMotionBuffer records attackObservedAt: number? from the first observed Attack snapshot per sequence, including 255 to 0. Preserve across history eviction and interpolation. A lost first packet may delay the estimate. Never infer damage from this cue.
- MobMotionBuffer.inWindup(pose, serverNow, hitTimingSec): boolean ends at observed time plus loaded hit timing. Local Telegraph raises emphasis, HitStart ends the cue. Markerless fallbacks use tint only. Reduced VFX skips Neon.
- FieldWeaponCue caches original colors and materials at mount. Accent hammer weights, wand tip, bell seals, crossbow limbs and spear blade. Charge includes shaft in red, thrust uses cyan blade only. Restore on death, release, LOD and state changes. AnimationDriver owns marker connections. No per-frame descendants scan.
- Check the video’s crowded 00:07–00:10 exchange again in Studio after sync. Verify both marker clips and fallback playback.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] History eviction, interpolation, stale time, sequence wrap and respawn keep a bounded warning.
- [x] Material restoration, refresh on hit flash and separate charge/thrust accents pass. Field 112/112.
- [x] Full scripts/verify.ps1 exits 0. Keep Studio visual checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex (GPT-6.3 Astra)에서 AGENTS.md 및 docs/tasks/TASK-344.md를 읽고 TASK-344만 진행하세요.
TASK-343 완료 및 검수 후 시작하세요. 기존 미커밋 변경을 보존하고 Scope & Files와 Out of Scope를 준수하세요.
회귀 테스트 및 구현 범위만 확인하세요.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
완료 조건과 exit 0 확인 후 해당 문서만 DONE 처리하고 변경 파일, 테스트 수, 남은 Studio 확인 사항을 보고하세요.
다음 티켓 착수, Cursor CLI 위임, git push 금지.
```
