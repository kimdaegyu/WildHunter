# WildHunter — Lightweight Agent Handoff (`Antigravity ↔ Codex ↔ Cursor`)

> **갱신 규칙 (토큰 절약)**: 매 티켓마다 갱신하지 않습니다. **오케스트레이터 전환(`Antigravity ↔ Codex`) 시**, 또는 **SSOT 문서 미반영 사항 / Studio 미해결 이슈가 생겼을 때만** 이 문서를 50줄 이내로 유지하며 덮어씁니다.
> 과거 상세 원장(`TASK-050`~`TASK-128`): `docs/archive/CURSOR_SOLO_LEDGER_050_128.md`

---

## 1. Current Snapshot
- **Last Updated**: `2026-12-20`
- **Latest Verified Code Commit**: `db5eb7c` (`TASK-129` Smooth Terrain 레거시 제거 완료, `PASS 729/729 (82 files, 668ms)`)
- **Latest Completed Ticket**: `TASK-129` (`DONE`)
- **Next Ticket ID**: `TASK-130`
- **Active Milestone**: **로비 · 튜토리얼 · B1F~B15F 던전 디자인 다양화 & 아트 퀄리티 업** (`docs/DUNGEON_ART_BIBLE.md` + `docs/Dungeon_Art_Production_Master.xlsx` + `docs/references/*`)

---

## 2. Active Art & Codex (GPT-6.3 Astra) Kickoff State
- **SSOT 확정 완료 (2026-12-20)**: `AGENTS.md`, `docs/GDD.md`, `docs/ASSET_SPEC.md`, `docs/DUNGEON_ART_BIBLE.md`, `docs/Dungeon_Art_Production_Master.xlsx` 동기화 완료.
  - 세계관: **Gymnimals** (덤벨 발견 → 근육 숭배·거만함으로 거대해진 꼬리 → 꼬리를 꺾어 조화로운 헬스 파트너 영입). 핵심 소재: **덤벨 & 단백질 파우더**.
  - 라인업: `Tutorial = 근육 병아리(Buff Chick)`, `B1F = 토끼` ~ `B15F = 귀여운 포메라니안 강아지(Supreme Cute Pomeranian)`.
  - 제작 파이프라인: 보스(`2D 3면 무꼬리 → Tripo3D → Studio 꼬리 부착`), 일반몹(`RigWrap R15 + 585×559 Classic Clothing + Studio MCP 무기`), 환경(`Blender MCP 전용 + Tripo3D + Studio MaterialVariant`, 평지 유지).
- **다음 즉시 실행 (Phase 1 & 2)**:
  1. **Codex (GPT-6.3 Astra)**로 `docs/Dungeon_Art_Production_Master.xlsx` 시트 기반 2D 컨셉 시안(Tutorial + Zone 2~5 배경 5장, Tutorial 근육 병아리 3면 A-Pose, 공용 덤벨/단백질 파우더 아이콘·배너, Stage1 일반몹 2~3 `585×559` 의상) 생성.
  2. **`TASK-130`** 티켓 발급: `DungeonDataSheet.xlsx` + `LegoTerrainRules.luau` + `DungeonLayoutRules.luau`에 3갈래 길 확장 레이아웃(`SteppingIsles`, `SunkenCourtyard`, `ZigZagCauseway`, `RingSanctuary`) 및 보스 아레나 3종 실루엣(`Circle`, `Octagon`, `SquareCourt`) 순수 로직 추가.

---

## 3. Open SSOT Doc Sync Queue & Studio Watchlist
- **`docs/DATA_SCHEMA.md`**: Schema v5 선택 필드(`TASK-113` `rolledGradeId`, `TASK-125` `tutorialCompleted`), `WeaponItemDataSheet` 9종, `DungeonDataSheet` 바이옴 열, 8칸 케이지 큐 추후 일괄 반영.
- **`TASK-128` MaterialVariant & Rojo**: `WildHunterLegoStuds`/`WildHunterCartoonWater`는 `build_lego_lobby.luau`로 `MaterialService`에 구워 저장(place v86). Rojo 재연결 시 `LegoTerrainRules`/`LegoMaterialUtil` 매핑 확인.
- **SFX 보류**: `stable-audio-open-1.0` 퀄리티 부족으로 보류(파이프라인 스크립트는 보존).

---

## 4. Agent Switch Prompt (`Antigravity ↔ Codex`)
```text
Read AGENTS.md, docs/HANDOFF.md, and docs/DUNGEON_ART_BIBLE.md (master asset table: docs/Dungeon_Art_Production_Master.xlsx, references: docs/references/).
Follow the active Gymnimals art pipeline (tailless Tripo3D bosses + Studio tail, RigWrap + 585x559 mobs + MCP weapons, Blender MCP only, flat walk planes).
Check `git log -n 5 --oneline` and proceed from the next step. Update docs/HANDOFF.md ONLY on agent switch or new SSOT/Studio watchlist items.
```
