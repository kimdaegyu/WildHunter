# TASK-140 — 경량 충돌 박스와 배치 금지 영역 계산

- **Owner** Cursor (Codex 검토)
- **Recommended Cursor Model** `Grok 4.7 High`
- **Status** DONE. verify 816/816, SceneryBoxRules 4/4.
- **Pillar** HackAndSlash
- **순서** [TASK-139](TASK-139.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
실제 고형물만 막고 통로와 상호작용 영역은 비운다.

## 2. Scope & Files
- `src/ReplicatedStorage/Shared/Rules/SceneryBoxRules.luau`
- `tests/unit/SceneryBoxRules.spec.luau`

### Out of Scope
물리 인스턴스, 캐릭터 제어, 모든 메시의 충돌 활성화. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
TASK-137의 EnvironmentProfiles.Box, `LobbyLayoutRules.computeAllPlots`, `DungeonLayoutRules.bossDoorways`. `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- `export type Pose = {x:number,y:number,z:number,yaw:number,scale:number}`, `export type Box = EnvironmentProfiles.Box`. `worldBoxes(profile:EnvironmentProfiles.Profile?,pose:Pose):{Box}`, `overlaps(a:Box,b:Box,clearance:number):boolean`, `allowed(boxes:{Box},reserved:{Box},clearance:number):boolean`.
- 로컬 중심 (u,v)=(x,z)×scale을 (u cosθ+v sinθ, −u sinθ+v cosθ)로 회전 후 평행 이동한다. y도 scale 후 이동한다. 길이 3축에 같은 scale을 곱하고 yaw는 합산한다. 잘못된 pose·비양수 크기·비유한 값·프로필 누락은 빈 배열이다.
- XZ 회전 직사각형의 네 축에 투영한다. 한 축에서 중심 간격 ≥ 양쪽 투영 반폭 합 + clearance이면 분리된다. Y는 통행 예약에서 무시한다. clearance 기본 호출값 2 studs. NaN/Inf·음수 여백은 배치 거부. 빈 고형물 목록은 고형물 후보로 승인하지 않는다.
- reserved에는 이미 배치한 고형물과 보호할 동선·상호작용 구역을 넣는다. 교차 시 장식 전체를 옮기거나 생략한다. 박스만 빼서 관통 가능한 고형물을 남기지 않는다. 고정물은 프로필을 보정한다.

## 5. Acceptance Criteria
- [x] 회전 0·45·90도, 절반·1.5배 스케일, 음수 위치, 경계 접촉과 0.01 침범을 검증한다.
- [x] 문·난간 사이 통과, 수관 아래 빈 공간, 대각선에서 축 정렬 박스만 겹치는 경우와 유효하지 않은 박스를 검사한다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor / Grok 4.7 High로 docs/tasks/TASK-140.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. Studio 작업은 하지 않는다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter SceneryBox -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
