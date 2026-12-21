# TASK-145 — 배경 충돌 박스 생성과 수명 관리

- **Owner** Cursor (Codex 검토)
- **Recommended Cursor Model** `Grok 4.7 High`
- **Status** DONE. verify 823/823, SceneryBoxRules 5/5.
- **Pillar** HackAndSlash
- **순서** [TASK-144](TASK-144.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
던전과 로비에서 같은 방식으로 보이지 않는 블록을 생성해 캐릭터 관통을 막는다.

## 2. Scope & Files
- `src/ServerScriptService/Server/Adapters/SceneryCollider.luau`
- `src/ReplicatedStorage/Shared/Rules/SceneryBoxRules.luau` (제외 인덱스 필터만)
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `tests/unit/SceneryBoxRules.spec.luau`

### Out of Scope
캐릭터 컨트롤러·물리 그룹 전역 변경, 메시 단위 정밀 충돌, 실시간 전체 탐색. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
TASK-137·140·144, `CombatController.client.luau`의 회피 Raycast, `TerrainFloorProbe.luau`. [Roblox 충돌 가이드](https://create.roblox.com/docs/workspace/collisions). `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- `SceneryCollider.attach(model:Model,name:string,pose:SceneryBoxRules.Pose,skip:{[number]:boolean}?):number`. 프로필 기반 worldBoxes만 적용한다. 해당 모델 직속 `SceneryColliders` 폴더만 멱등 교체한다. 반환값은 생성한 Part 개수. 원본에는 쓰지 않는다.
- 각 블록은 실제 월드 중심·yaw·치수를 사용한다. Anchored=true, Transparency=1, CastShadow=false, CanCollide=true, CanTouch=false. 통행 충돌과 회피 검사가 함께 인식하게 한다. 바닥 검사에서 제외할 때는 쿼리 필터로 구별한다. CanQuery=false에 의존하지 않는다. 기존 시각 메시는 비충돌 유지.
- 최종 ScaleTo/PivotTo 후 적용한다. `Present.placeEnvironment` 외에 별도 생성되는 게이트·제단, 로비 런타임 분수도 누락 없이 처리한다. 다리 난간·교각만 막는다. 게이트 문짝, 분수 중앙과 PortalPit, 제단 사용점, 보행판·얇은 층·작은 꽃은 제외한다. 빌드된 로비는 TASK-146이 동일 모듈을 사용한다.
- 미등록 모델은 빈 결과와 개발용 1회 진단을 반환한다. 유효한 고형물 누락은 검수 실패다. 프로필 단위 3개 상한, 기존 충돌체 중복 금지. 모델 삭제 시 동시 제거. Touched나 매 프레임 위치 보정 없음.

## 5. Acceptance Criteria
- [x] 순수 테스트로 skip 대상 제외 후 개수, 에셋의 양 기둥 사이 통행, 분수 사용 영역, 음수 층, 미등록·축소 모델을 검증한다. 필요 시 필터 함수만 `src/ReplicatedStorage/Shared/Rules/SceneryBoxRules.luau`에 추가한다.
- [x] 모델 1개당 0~3개, 동일 입력으로 박스 목록이 동일하고 장식용 바닥에는 0개다. 실제 관통·회피 검증은 TASK-149에서 한다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

### 완료 기록
- `SceneryBoxRules.keptBoxes`가 skip 인덱스를 제외한 고형 박스만 남긴다. 게이트 양 기둥 사이, 다리 난간 사이, 분수 중앙·PortalPit, 제단 사용점은 열린 채로 유지된다.
- `SceneryCollider.attach`가 모델 직속 `SceneryColliders`를 멱등 교체한다. 박스는 Anchored, Transparency 1, CanCollide, CanQuery이며 CanTouch는 끈다. 시각 메시는 비충돌을 유지한다.
- `Present.recordScenery`가 ScaleTo/PivotTo 이후 던전 장식·게이트·제단에 박스를 붙인다. 로비 런타임 분수와 대체 제단도 같은 모듈을 쓴다. 빌드된 로비 배치는 TASK-146이 동일 모듈을 사용한다.
- 실제 캐릭터 관통·회피·성능은 [TASK-149](TASK-149.md) 현장 검수 대상이다.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor / Grok 4.7 High로 docs/tasks/TASK-145.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. Studio 작업은 하지 않는다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter SceneryBox -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
