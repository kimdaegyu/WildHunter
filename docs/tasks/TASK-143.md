# TASK-143 — 던전 바닥 레이어 렌더링

- **Owner** Cursor (Codex 검토)
- **Recommended Cursor Model** `Grok 4.7 High`
- **Status** DONE. verify 833/833, BiomePathRules 5/5.
- **Pillar** HackAndSlash
- **순서** [TASK-142](TASK-142.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
공용 렌더러로 지면에만 불투명한 얇은 장식층을 입힌다.

## 2. Scope & Files
- `src/ServerScriptService/Server/Adapters/GroundPatchRenderer.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `tests/unit/BiomePathRules.spec.luau`

### Out of Scope
다리 프리팹·로비 배치, 물 흐름, 충돌판 추가·제거, 조명. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
TASK-128, 132, 138, 142. `Present.buildLegoIsland` 및 `LegoMaterialUtil.applyBiomeSurface`. `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- `GroundPatchRenderer.render(parent:Instance,patches:{GroundPatchRules.Patch},variant:string,colors:{[string]:Color3}): Model`. 호출당 소유자 직속 `GroundDetails` 1개를 생성·교체한다. 로비 빌더에서도 같은 모듈을 호출할 수 있게 서비스 시작이나 Remote 의존성을 두지 않는다.
- Disc는 두께축이 Y를 향하게 회전한 Cylinder, Strip은 Part, Wedge는 삼각면이 수평인 WedgePart. 중심 Y=topY−thickness/2. 회전된 꼭짓점이 TASK-138 규약과 일치해야 한다. Anchored=true, CastShadow·CanCollide·CanTouch·CanQuery=false. 불투명 재질을 사용한다.
- `Present.buildLegoIsland`의 물리 지면 생성 직후 `BiomePathRules.plan` 결과를 한 번 그린다. Path는 palette.path, Rim은 floor:Lerp(path,0.45), Patch는 floor:Lerp(path,0.22). 재질은 기존 Ground/Path resolver에 위임한다. 없는 변형은 native 재질로 처리한다. 레거시 바닥 Texture 복원 금지.
- scenery가 파괴되면 함께 제거한다. 프레임 루프나 개별 이벤트 연결 없음. Tutorial 생성 경로는 호출하지 않는다.

## 5. Acceptance Criteria
- [x] 층별 계획 크기와 한 조각당 한 Part 산정, 기본 높이·두께·회전 후 꼭짓점 기대값을 Lune으로 검사한다.
- [x] 기존 판·룬·벽 예산 회귀 없음. Instance 속성과 재생성은 TASK-149 현장 검수 대상으로 명시한다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

### 완료 기록
- `GroundPatchRenderer.render`가 호출마다 부모 직속 `GroundDetails` 하나를 교체한다. Disc는 두께축이 Y인 Cylinder, Strip은 Part, Wedge는 삼각면이 수평인 WedgePart이고 중심 Y는 `topY - thickness/2`다.
- `Present.buildLegoIsland`가 물리 판을 만든 직후 `BiomePathRules.plan`을 한 번 그린다. Path는 `palette.path`, Rim은 `floor:Lerp(path, 0.45)`, Patch는 `floor:Lerp(path, 0.22)`. 재질은 Ground/Path resolver에 맡기고, 없는 MaterialVariant는 네이티브 재질로 남긴다. 튜토리얼 경로는 호출하지 않는다. scenery가 파괴되면 장식도 함께 사라진다.
- Instance 속성·재생성·화면 겹침은 [TASK-149](TASK-149.md) 현장 검수 대상이다. 판·룬·벽 예산 산식은 바꾸지 않았다.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor / Grok 4.7 High로 docs/tasks/TASK-143.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. Studio 작업은 하지 않는다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BiomePath -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
