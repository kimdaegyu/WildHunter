# TASK-151 — 엄폐 중 필드 몬스터 추격 유지

- **Owner** Codex
- **Recommended Model** `Codex`
- **Status** DONE · verify.ps1 839/839 통과
- **Pillar** HackAndSlash

## 1. Goal
입구 깃발 뒤나 다리 건너로 이동해도 살아 있는 표적을 추격한다.

## 2. Scope & Files
- Server/Domain/FieldMobDomain.luau, Shared/Rules/FieldRouteRules.luau, tests/unit/FieldMobDomain.spec.luau 및 경로 테스트
- Shared/Rules/LegoTerrainRules.luau, Client/FieldMobController.client.luau

### Out of Scope
보스 AI·공격 수치·원격 프로토콜 제외. 저장 데이터·보상·튜토리얼 변경, 게시, 커밋과 push, HANDOFF 수정 제외.

## 3. Reference
사용자 던전 캡처와 docs/ARCHITECTURE.md, TASK-149. docs/kds-index.md에서 직접 이식할 모듈 없음.

## 4. Specification & Data Contracts
- stepSwarm의 기존 입출력 유지. 최초 인식은 기존 시야 반경과 안전 구역을 준수하고, 추격 중에는 홈 85스터드 제한을 적용하지 않는다.
- 워프·입구 보호권에서는 표적과 추격을 유지하되 새 공격 및 피해를 허용하지 않는다. 사망·이탈·비유한 좌표·보스장 진입 시 해제한다.
- nextPoint(map, x:number,z:number,tx:number,tz:number):(number,number)로 통로 이탈 시 다리를 거친다. 입구 깃발의 받침을 피해 이동한다. 보호 중 서버 추격 간격은 6스터드이며 클라이언트 밀어내기를 끈다.

## 5. Acceptance Criteria
- 기존 인식, 장거리 추격, 깃발 뒤 보호·재진입, 이탈, 다리 경유를 결정적으로 검증한다.
- 순수 모듈 엔진 접근 없음. 전체 scripts/verify.ps1 종료 코드 0.

## 검수 기록
[Studio 1인 검수 및 캡처](../references/environment-followup/README.md)

## 6. Handoff Prompt (Copy & Paste)
```text
Codex로 docs/tasks/TASK-151.md 한 장만 구현한다.
Scope & Files와 계약을 준수하고 Out of Scope는 변경하지 않는다. 다른 작업은 보존한다.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행해 종료 코드와 테스트 결과, 변경 파일을 보고한다.
```
