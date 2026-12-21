# TASK-148 — 보이는 수면에만 흐름 적용

- **Owner** Cursor (Codex 검토)
- **Recommended Cursor Model** `Grok 4.7 High`
- **Status** DONE · WaterFlowRules 9/9 및 [TASK-149 수면 재검수](../ENVIRONMENT_REVIEW.md#water) 통과.
- **Pillar** HackAndSlash
- **순서** [TASK-147](TASK-147.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
로비와 현재 던전의 물결을 클라이언트에서 갱신하고 전환 시 정리한다.

## 2. Scope & Files
- `src/StarterPlayer/StarterPlayerScripts/Client/EnvironmentController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/WaterFlowController.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `tests/unit/WaterFlowRules.spec.luau`

### Out of Scope
서버 프레임 갱신, 전체 지면에 Texture 재도입, 수면 높이·용암 재질·조명 설정 변경. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
TASK-147, `Present.buildCoast`·`WildHunterEnvironment` 태그, `LegoMaterialUtil.applyCartoonWater`. [Roblox 텍스처 가이드](https://create.roblox.com/docs/parts/textures-decals). `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- `WaterFlowController.bind(root:Instance?,biome:string,reduced:boolean):() -> ()`은 정리 함수를 반환한다. `syncScenery`에서 현재 슬롯의 보이는 루트 1개만 넘긴다. 활성 층 번호로 Y를 환산하지 않는다. 서버는 필요하면 scenery에 `EnvironmentBiome`과 튜토리얼 제외용 속성만 기록한다. 로비는 originY=0으로 식별한다.
- `WaterPlane/WaterTile` 4개 윗면에만 로컬 Texture 두 장을 사용한다. `CartoonWaterTextureId`를 공유하고 서로 다른 크기·명도·흐름을 준다. 용암은 기존 Neon과 주황색을 유지하고 느린 열 흐름 한 장만 사용한다. 원본 MaterialVariant는 유지한다. 로드 실패 시 정적 바탕으로 돌아간다.
- 공통 시간으로 OffsetStudsU/V를 계산한다. Top 면의 축·시작 모서리를 월드 좌표에 맞춰 타일 경계를 잇는다. 갱신은 활성 연결 최대 1개, 20Hz 이하, 프레임 누적 오차 방지. 루프 안에서 탐색·생성하지 않는다.
- 같은 루트·설정 동기화는 중복 생성을 막고 늦게 들어오는 타일도 등록한다. 리스폰·태그 해제·층 이동·설정 변경·스크립트 종료 시 기존 연결과 자체 Texture만 회수한다. `ClientSettingsStore.get().reducedVfx`가 켜지면 갱신 0개다.

## 5. Acceptance Criteria
- [x] Lune에서 활성→숨김→재활성·축소·용암 상태별 타일 수×레이어 수(8/0/8/0/4), 시간차에 따른 이동량을 검증한다.
- [x] 기존 설정·조명·태그 수명 테스트 통과. 실제 경계·가림과 정리 여부는 TASK-149에서 검수한다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

### 완료 기록
- 2026-12-21 재검증에서 WaterFlowRules 9/9, 전체 92개 파일 837/837 통과. `scripts/verify.ps1` 종료 코드 0.
- 재개 후 같은 `CartoonWaterTextureId`로 Play에서 비교했다. `PreloadAsync`에 URI만 넘기면 Failure, Texture를 넘기면 Success였다. 로드 확인용 Texture를 생성해 성공한 세션에만 리스너를 연결한다. 전환 시 대기 작업과 임시 객체를 회수하고 타일 이탈 시 해당 타일의 레이어만 제거한다.
- 기존 7건에 실제 컨트롤러를 실행하는 Lune 테스트 2건을 추가했다. 로드 실패·시간 초과·취소, 중복 바인딩, 늦은 타일, 20Hz, 기존 텍스처 보존과 연결 해제를 검증한다.
- `WaterFlowController.bind`가 보이는 `WaterPlane/WaterTile` 윗면에만 로컬 Texture를 붙인다. 일반 물은 2장, 용암은 Neon·주황을 유지한 채 1장이다. MaterialVariant는 유지하고, 로드 실패 시 Texture를 걷어 정적 바탕으로 돌아간다.
- `EnvironmentController.syncScenery`가 현재 슬롯의 보이는 루트 1개만 넘긴다. 로비는 `EnvironmentOriginY == 0`, 던전은 `EnvironmentBiome`, 튜토리얼은 `EnvironmentTutorial`로 구분한다. 갱신은 Heartbeat 1개, 20Hz, `os.clock` 기준 공통 시간이다.
- 서버는 `LegoEnvironment`에 `EnvironmentBiome`과 `EnvironmentTutorial`만 기록한다. 수면 높이·용암 재질·조명 설정은 바꾸지 않았다.
- Play에서 로비 및 15층 일반 물 8개·용암 4개, 숨은 환경 0개, 효과 축소 8→0→8을 확인했다. 로비·B1·B10F에서 각각 5초간 텍스처당 U 오프셋 100회 갱신을 관측했다. Studio 게시와 git push는 하지 않았다.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor / Grok 4.7 High로 docs/tasks/TASK-148.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. Studio 작업은 하지 않는다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter WaterFlow -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
