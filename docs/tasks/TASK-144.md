# TASK-144 — 다리·게이트 접합과 지역별 3D 배치

- **Owner** Codex
- **Recommended Model** `Codex`
- **Status** DONE. verify 822/822, EnvironmentPlacementRules 5/5. Studio Edit B1~15F 검수 완료.
- **Pillar** HackAndSlash
- **순서** [TASK-143](TASK-143.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
기존 다리 장식을 교체하고 양쪽 입구와 랜드마크 주변을 다시 배치한다.

## 2. Scope & Files
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau`
- `src/ReplicatedStorage/Shared/Rules/EnvironmentPlacementRules.luau`
- `tests/unit/LegoTerrainRules.spec.luau`
- `tests/unit/EnvironmentPlacementRules.spec.luau`

### Out of Scope
원본 공용 프리팹 파괴, 물리 다리 제거, 문 개폐·프롬프트·룬·폰트·전투 변경. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
`assets/ZoneImage/Zone1.png`~`Zone5.png`, TASK-137·139·140의 실측·접합·금지 영역과 TASK-132의 B3F 전환 다리. `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- Codex가 Studio에서 5종 복제본의 실제 접합부를 확인한다. `EnvironmentPlacementRules.plan(layout:DungeonLayoutRules.FloorLayout,map:LegoTerrainRules.DungeonWalkableMap,bridgeName:string):{Placement}`, `export type Placement = {id:string,name:string,pose:SceneryBoxRules.Pose,kind:"Bridge"|"Landing"|"Prop"}`. 어댑터가 resolveBridgePrefabName과 실제 존재 여부를 확인한 뒤 선택한 이름을 넘긴다.
- 각 Bridge의 양 끝에서 육지와 중복되는 길이와 게이트 기둥의 보호 범위를 진행축에 투영한다. 같은 쪽 겹침은 합집합 길이만큼 trim한다. TASK-139로 피팅한다. 기존 `computeBridgeDecorPlacements` 호출과 중복 생성 경로를 대체하고 참조가 없으면 폐기한다. 옛 18×scale 반올림을 고정한 테스트도 새 불변식으로 교체한다.
- 상판을 물리판 상단에 맞춘다. 장식이 덮는 곳은 기존 물리판의 가시 면 중복을 제거하고 양쪽 노출부는 낮은 접속판으로 마감한다. 짧은 구간은 기둥 없는 동일 계열 포장으로 잇는다. 연결부 난간·기둥이 겹치면 복제본에서 한쪽만 남기고 TASK-145에 실제 남은 부위만 전달한다. 누락 시 목교를 재실측값으로 피팅하고 둘 다 없으면 원래 통행판을 표시한다.
- 좌우 랜드마크 주변과 수변 굴곡에 시안별 군집을 배치한다. 일렬 외곽 배치를 대체하고 고형물 후보는 TASK-140으로 검사한다. 판 바깥, 워프·문·제단·몹 스폰, 아레나·컷신 영역을 피한다. TASK-145용으로 복제본·실제 프로필명·최종 pose·제외 박스 인덱스를 생성 시점에 유지한다. 추가 광원 없이 기존 화로·문 조명의 중첩을 줄인다.

## 5. Acceptance Criteria
- [x] 15층 모두 다리 ID별 설치 또는 접속판 중 한 경로만 존재한다. 보호 영역과 고형물의 교차 0, B3F 전환, 누락 프리팹, B15F 왕관 회귀 테스트 통과.
- [x] 기존 테스트의 회전·높이·개수 검사를 실제 진행축과 양쪽 끝점 검증으로 대체한다. 영구 안전벽은 남는다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

### Codex 현장 확인
B4~15F에서 시작 좌우, 보스 양옆, 분할 섬 다리를 근접·탑뷰로 확인한다. 접합부에 겹친 기둥, 중복 바닥, 떠 있는 난간, 보이는 물 틈이 없어야 한다. Z1과 B3F도 비교한다.

### 완료 기록
- Studio Edit에서 현재 어댑터의 지형·게이트 생성 함수를 임시 모듈로 실행했다. 15층의 시작 좌우와 보스 양옆, B5F·B13F의 분할 섬을 탑뷰와 근접 화면으로 확인했다. B1~2F 목교, B3F 이끼석 전환, B15F 왕관을 비교했다. B4F·B9F는 어긋난 접안부 포장을 문 안쪽으로 옮기고 기둥 받침을 보강했다. 재검수에서 접합부의 기둥 겹침·중복 상판·떠 있는 난간·물 틈이 보이지 않았다. 임시 모델을 제거하고 카메라를 복원했다.
- 통행판 72개 중 40개는 다리 복제본 76개로 연결하고 32개는 낮은 포장으로 이었다. 양 끝 144곳과 내부 이음의 위치 및 상판 높이 최대 오차는 0.001 stud 미만이었다. 통행판과 안전벽 1,090개의 충돌·쿼리 속성을 확인했다.
- B5F에서 원본을 변경하지 않고 조회 실패를 모의했다. 이끼석 누락 시 목교 10개를 피팅하고 중앙 스폰 구간은 포장으로 남겼다. 목교까지 누락하면 통행판 10개가 모두 노출됐다. 실제 시트로 활성화한 몹의 생성 위치와 배치 박스 간 교차도 검사했다.
- TASK-145는 `Present.sceneryProfiles[clone]`에서 실제 `name`, 최종 `pose`, `skip`을 읽을 수 있다. 기둥과 상판이 같은 재질 메시로 묶여 있어 `endInset`만큼 접속판을 두고 난간 두 쪽을 모두 살렸다. 이 경우 `skip`은 비어 있다. 포장에는 고형 프로필이 없다.
- 15층 지형·게이트 복제본 합계는 BasePart 16,571개(포함된 MeshPart 6,738개), CanCollide 8,840개, 광원 465개, Texture 인스턴스 0개다. Play에서의 캐릭터 충돌·회피, 4인 통과와 성능은 이번 검수에 포함하지 않았다. TASK-145·149에서 확인한다.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex로 docs/tasks/TASK-144.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. 명시된 Studio 검수 결과와 미확인 항목을 구분한다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter EnvironmentPlacement -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
