# TASK-153 — 물결 대비와 화산 지대 채광 개선

- **Owner** Codex
- **Recommended Model** `Codex`
- **Status** DONE · verify.ps1 839/839 통과
- **Pillar** HackAndSlash

## 1. Goal
백색 격자 반복을 줄이고 B10~B12 전투 지형을 밝힌다.

## 2. Scope & Files
- Shared/Rules/{WaterFlowRules,EnvironmentRules}.luau, Client/WaterFlowController.luau, Server/Adapters/DungeonRuntimeAdapter.luau
- tests/unit/{WaterFlowRules,EnvironmentRules}.spec.luau

### Out of Scope
외부 업로드, 영구 글로벌 Lighting 변경 제외. 저장 데이터·보상·튜토리얼 변경, 게시, 커밋과 push, HANDOFF 수정 제외.

## 3. Reference
사용자 던전 캡처와 docs/ARCHITECTURE.md, TASK-149. docs/kds-index.md에서 직접 이식할 모듈 없음.

## 4. Specification & Data Contracts
- 던전 수면의 불투명 격자 재질을 지역색 기반으로 교체하고 흐름 2장의 색상·강도·반복 간격을 조정한다. WaterFlowRules.layers(biome:string,reduced:boolean):{Layer}의 이음새와 정리 계약 유지.
- applyLightingTier는 VolcanicDepths의 세 단계 모두 clockTime=12, brightness>=2.0. 어두운 바닥과 용암 색을 구분하도록 주변광과 안개를 조정한다. Zone 2·3은 늦은 층에서도 16.8시를 넘기지 않는다.

## 5. Acceptance Criteria
- 세 층 정오, 물결 강도, 타일 이음, 축소 모드와 용암 회귀 테스트.
- 순수 모듈 엔진 접근 없음. 전체 scripts/verify.ps1 종료 코드 0.

## 검수 기록
[Studio 1인 검수 및 캡처](../references/environment-followup/README.md)

## 6. Handoff Prompt (Copy & Paste)
```text
Codex로 docs/tasks/TASK-153.md 한 장만 구현한다.
Scope & Files와 계약을 준수하고 Out of Scope는 변경하지 않는다. 다른 작업은 보존한다.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행해 종료 코드와 테스트 결과, 변경 파일을 보고한다.
```
