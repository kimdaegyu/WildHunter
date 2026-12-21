# TASK-138 — 얇은 바닥 조각과 경계 계산

- **Owner** Cursor (Codex 검토)
- **Recommended Cursor Model** `Grok 4.7 High`
- **Status** DONE. verify 808/808, GroundPatchRules 4/4.
- **Pillar** HackAndSlash
- **순서** [TASK-137](TASK-137.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
사각 판의 모서리를 완화할 원판·사선·띠의 공용 계산을 만든다.

## 2. Scope & Files
- `src/ReplicatedStorage/Shared/Rules/GroundPatchRules.luau`
- `tests/unit/GroundPatchRules.spec.luau`

### Out of Scope
Instance 생성, 실제 3D 배치, 레인 판정 변경. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
`LegoTerrainRules.dungeonSurface`와 `getLobbyLegoSpec`, TASK-128의 원거리 겹침 방지. `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- 순수 `export type Point = {x:number,z:number}`, `export type Patch = {shape:"Disc"|"Strip"|"Wedge",role:"Path"|"Rim"|"Patch",x:number,z:number,w:number,d:number,yaw:number,topY:number,thickness:number}`.
- `segment(a:Point,b:Point,width:number,baseY:number,layer:number,role:PatchRole): Patch?`, `cap(p:Point,diameter:number,baseY:number,layer:number,role:PatchRole): Patch?`, `corner(p:Point,w:number,d:number,yaw:number,baseY:number,layer:number,role:PatchRole): Patch?`. `PatchRole`은 위 role의 union을 export. Strip 장축은 로컬 Z, 중심 (a+b)/2, d=거리, yaw=atan2(dx,dz). Disc는 w=d=지름. Wedge는 XZ 직각삼각형으로 로컬 (-w/2,-d/2)에 직각, 윗면 수평.
- layer는 1~3 정수, topY=baseY+0.035×layer, thickness=0.05. 유한하지 않은 입력, 0 이하 크기, 거리 <0.1은 nil. 표면별 baseY를 호출자가 주입한다.
- `footprint(p:Patch):{Point}`는 Strip 4점, Wedge 3점, Disc 16점의 외곽을 반환한다. 배치 검사용이며 충돌 판정에는 사용하지 않는다.

## 5. Acceptance Criteria
- [x] 직선·대각선·역방향의 양 끝 복원 오차 ≤ 0.001. 음수 층과 로비에서 동일한 상대 높이, 세 레이어의 topY가 서로 다르다.
- [x] NaN, ±Inf, 중복점, 0폭, 잘못된 layer, 90도 회전과 원판 반경을 검증한다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor / Grok 4.7 High로 docs/tasks/TASK-138.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. Studio 작업은 하지 않는다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter GroundPatch -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
