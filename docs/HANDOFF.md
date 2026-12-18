# WildHunter — Lightweight Agent Handoff (`Antigravity ↔ Codex ↔ Cursor`)

> **갱신 규칙 (토큰 절약)**: 매 티켓마다 갱신하지 않습니다. **오케스트레이터 전환(`Antigravity ↔ Codex`) 시**, 또는 **SSOT 문서 미반영 사항 / Studio 미해결 이슈가 생겼을 때만** 이 문서를 50줄 이내로 유지하며 덮어씁니다.
> 과거 상세 원장(`TASK-050`~`TASK-128`): `docs/archive/CURSOR_SOLO_LEDGER_050_128.md`

---

## 1. Current Snapshot
- **Last Updated**: `2026-12-19`
- **Latest Commit (`origin/main`)**: `db5eb7c` (`TASK-129`)
- **Latest Completed Ticket**: `TASK-129`
- **Next Ticket ID**: `TASK-130`
- **Latest `verify.ps1`**: `PASS 729/729 (82 files)` | Localization: `614 keys`

---

## 2. Open SSOT Doc Sync Queue (Code Ahead of Docs)
*(필요 시 일괄 문서 동기화 대상 — 코드 구현은 이미 완료됨)*
- **`docs/DATA_SCHEMA.md`**: Schema v5 선택 필드 추가분 (`TASK-113` `rolledGradeId`, `TASK-125` `tutorialCompleted: boolean?`), `WeaponItemDataSheet` 9종 (`TASK-105`), `DungeonDataSheet` 바이옴 6열 (`TASK-124`), 8칸 케이지 큐 (`TASK-082`).
- **`docs/GDD.md`**: 1F 로비 플롯 `50×100` & 더미 로컬 `X=+16` / 출구 `-14` (`TASK-080`, `TASK-127`), 12스탯 장비 v2 (`TASK-102`), 5허브 13노드 스킬 트리 (`TASK-109`), 레고 섬 지형 및 튜토리얼 보스전 (`TASK-123`~`128`).
- **`docs/ASSET_SPEC.md`**: `TrainingDummy_Lv1..10` (`TASK-084`), `PenFence_Lv1..10` (`TASK-091`), Gym 보스 소품·클립 4종 (`TASK-120`), 저폴리 환경 프리팹 9종 (`TASK-126`), `MaterialService` 레고/물 `MaterialVariant` (`TASK-128`).

---

## 3. Active Studio / Rojo Watchlist
- **`TASK-128` MaterialVariant & Rojo**: `WildHunterLegoStuds` / `WildHunterCartoonWater`는 `scripts/studio/build_lego_lobby.luau`로 `MaterialService`에 구워 저장됨(`MaterialVariant.ColorMap`은 Plugin 전용이라 런타임 쓰기 불가). Studio place v86에서 Rojo 재연결 시 `LegoTerrainRules`, `LegoMaterialUtil` 매핑 확인 필요.
- **미리보기/실기 확인 대기**: 최근 UI·컷신·레고 지형(`TASK-110`~`128`) 변경분은 필요 시 Studio Playtest로 최종 확인.

---

## 4. Agent Switch Prompt (Antigravity ↔ Codex)
```text
Read AGENTS.md and docs/HANDOFF.md, then check `git log -n 5 --oneline`.
Continue orchestration/ticket issuance from Next Ticket ID (or implement the requested ticket strictly within Scope & Files and run scripts/verify.ps1).
Update docs/HANDOFF.md ONLY when handing off to another agent or adding a new SSOT/Studio watchlist item.
```
