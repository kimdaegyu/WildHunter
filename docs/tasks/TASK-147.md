# TASK-147 — 바이옴별 물결 속도와 타일 이음 계산

- **Owner** Cursor (Codex 검토)
- **Recommended Cursor Model** `Grok 4.7 High`
- **Status** DONE. verify 832/832, WaterFlowRules 5/5.
- **Pillar** HackAndSlash
- **순서** [TASK-146](TASK-146.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
같은 시각에 모든 수면 타일의 무늬가 경계에서 이어지도록 두 레이어의 위상을 계산한다.

## 2. Scope & Files
- `src/ReplicatedStorage/Shared/Rules/WaterFlowRules.luau`
- `tests/unit/WaterFlowRules.spec.luau`

### Out of Scope
Texture 생성·업로드, 재질 변경, 프레임 이벤트 연결. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
`LegoTerrainRules.waterTileSpans`의 2×2 타일, `EnvironmentRules.resolveBiomeId`. [Roblox 텍스처 가이드](https://create.roblox.com/docs/parts/textures-decals). `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- `export type Layer = {period:number,u:number,v:number,alpha:number}`. `layers(biome:string,reduced:boolean):{Layer}`, `offset(layer:Layer,timeSec:number,startU:number,startV:number):(number,number)`. start는 타일 텍스처 기준 모서리의 공통 UV축 투영 거리다.
- 일반 물 A=(24,0.8,0.32,0.74), B=(36,−0.27,0.48,0.86). alpha는 Transparency다. 속도만 로비 0.6, 숲 1, 늪 0.55, 협곡 1.2, 빙하 0.35를 곱한다. 용암은 전용 저속 1층 (36,0.12,0.06,0.9). ReducedVfx, 미등록 지역과 튜토리얼은 빈 목록이다.
- `offsetU=(u*timeSec−startU)%period`, V도 동일하다. 공통 기준에서 무늬 위상은 (localUV−offset)/period의 소수부로 비교한다. 잘못된 period, 비유한 인수·음수 시간은 (0,0)으로 처리한다. 실제 Top 면의 방향은 어댑터에서 변환한다.

## 5. Acceptance Criteria
- [x] 실제 waterTileSpans 경계 양쪽에서 두 레이어의 위상 차 ≤ 1e-5. 0초·5초·1시간, 음수 방향과 주기 경계, 30/60fps 동일 시각을 비교한다.
- [x] 정상 물 2층, 용암 1층, 축소·미등록 0층이고 NaN·Inf·0 주기를 처리한다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

### 완료 기록
- `WaterFlowRules.layers`가 로비·숲·늪·협곡·빙하에 물 2층을, 용암에 저속 1층을 반환한다. ReducedVfx, 튜토리얼, 미등록 바이옴은 빈 목록이다. 속도 배율은 `u`·`v`에만 곱한다.
- `WaterFlowRules.offset`은 `(u*timeSec−startU)%period`로 타일 모서리 위상을 맞춘다. 잘못된 주기, 비유한 인수, 음수 시간은 `(0,0)`이다.
- 실제 `waterTileSpans` 2×2 경계에서 0초·5초·1시간, 음수 흐름, 주기 경계, 30/60fps 동일 시각의 위상 차를 검사했다. Texture 적용과 프레임 갱신은 [TASK-148](TASK-148.md)에서 한다.
- 전체 검증 92개 파일 832/832 통과, 종료 코드 0. Studio 게시와 git push는 하지 않았다.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor / Grok 4.7 High로 docs/tasks/TASK-147.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. Studio 작업은 하지 않는다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter WaterFlow -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
