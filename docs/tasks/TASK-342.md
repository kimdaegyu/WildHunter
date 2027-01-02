# TASK-342: Preserve field weapon assemblies and show natural lob landings

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (automated checks passed, Studio visual confirmation pending)
- **Pillar**: HackAndSlash

## 1. Goal
Keep multipart weapons on the R15 hand and shot details on the projectile. Show the landing point at the end of a kettlebell arc.

## 2. Scope & Files
### Create / Modify
- src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau
- src/StarterPlayer/StarterPlayerScripts/Client/Systems/FieldVisualAssembly.luau
- src/StarterPlayer/StarterPlayerScripts/Client/Systems/FieldShotPool.luau
- tests/unit/FieldShotPool.spec.luau

### Out of Scope
No prefab edits, packet changes, combat tuning, terrain, HUD or animation publishing.

## 3. Reference
- SampleMovie/일반몹테스트1.mp4 at 00:15–00:17 and 00:49–00:50 shows red hammer weights and gold details far from hands. Distinguish the large stationary gym object on the illuminated pedestal.
- SampleMovie/일반몹테스트2.mp4 at 00:12–00:13 shows the same scattered shapes near the bank. At 00:04.5–00:05.5 the lob warning appears and disappears.
- docs/ARCHITECTURE.md, scripts/studio/build_field_armory.luau and docs/kds-index.md reviewed. Use the current field pool. No external port.

## 4. Specification & Data Contracts
- The previous hand joint preceded implicit accessory welds. Shots also moved their root to parking before activation. Assembly activation order is a suspected cause requiring Studio confirmation.
- FieldVisualAssembly.bind(root, parts, pose) records each relative frame as inverse(originalRoot) * originalPiece. Set explicit Weld offsets before exposing the clone. Mount the root at hand * handGrip * inverse(localGrip), including child grips and CSV fallback. Only assemble on creation.
- Natural projectile expiration is client timed. Release an active landing disk with its floor to request the existing pooled impact at the disk center once. Silent early cancellation and cleanup. A landing effect conveys no damage confirmation.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Rotated hammer and displaced hand preserve grip and head alignment.
- [x] Rotated fin keeps its explicit joint through 20 pool cycles without extra allocations.
- [x] Natural disk release requests a single burst. Cancellation, repeated release and straight shots do not.
- [x] Field 108/108 and full scripts/verify.ps1 1579/1579, exit 0.

Pending Studio check in a new B15 session. Approach the center pack, turn the camera during hammer swings, kill and re-enter. Look for any detached weights or floating fins. At the right shrine dodge the warning disk and confirm the landing effect at its center. Check that leaving before impact clears it silently.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex (GPT-6.3 Astra)에서 AGENTS.md와 docs/tasks/TASK-342.md를 읽고 B15 영상의 무기와 착탄 표시를 검수하세요.
Out of Scope를 지키고 서버 판정, 패킷, Studio 원본은 변경하지 마세요.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
자동 검증과 Studio 관찰 결과를 구분해서 보고하세요. git push 금지.
```
