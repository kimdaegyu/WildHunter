# TASK-150 — 도착 포털 복귀 제거와 던전 단위 제단 버프

- **Owner** Cursor
- **Recommended Model** `Grok 4.7 High`
- **Status** DONE · verify.ps1 839/839 통과
- **Pillar** HackAndSlash

## 1. Goal
던전 도착지 E 복귀와 두 네온 사각형을 제거한다. 제단은 획득 후 클리어 또는 퇴장까지 지속한다.

## 2. Scope & Files
- Shared/Rules/DungeonShrineRules.luau, tests/unit/DungeonShrineRules.spec.luau
- Server/Adapters/{DungeonRuntimeAdapter,CombatRuntimeAdapter}.luau, Client/CombatController.client.luau
- src/localization/WildHunter.csv 및 sync 출력

### Out of Scope
시트, 지형, 몬스터 AI, 문서 편집 금지. 저장 데이터·보상·튜토리얼 변경, 게시, 커밋과 push, HANDOFF 수정 제외.

## 3. Reference
사용자 던전 캡처와 docs/ARCHITECTURE.md, TASK-149. docs/kds-index.md에서 직접 이식할 모듈 없음.

## 4. Specification & Data Contracts
- DungeonRuntimeAdapter의 Prompt_ReturnLobby 부착과 Present.runeFrame 정의·호출만 삭제한다. 도착 표지, 보스 정보, 실제 트리거, 좌상단 나가기와 자동 귀환은 유지한다.
- activate(state:ShrineState,userId:number,now:number,atkBonus:number,moveSpeedBonus:number):ActivateResult 에서 시간 만료 제거. 한 번만 활성화하며 기존 보너스 clamp 및 유한성 검사를 지킨다. resolveActiveMultipliers(atk:unknown,move:unknown,active:unknown):(number,number,boolean) 는 active == true일 때만 적용. ShrineBuffUntilServer를 boolean ShrineBuffActive로 교체하고 모든 소비자와 HUD를 갱신한다.
- 현재 인스턴스 획득자 전원 유지, 사망·부활·보스 리셋과 시간 경과로 해제 금지. applyPlayerBossHit 성공으로 bossCleared가 된 순간 해당 방 전원 해제, 클리어 후 활성화 금지. 퇴장·방 변경·연결 해제 시 정리 유지. 60초 만료 루프 삭제. 기존 시트 duration 필드는 사용하지 않는다.
- HUD 초 표시 제거, EN/KO Combat.ShrineBuff.Label 키 유지, sync-content.ps1 -LocalizationOnly 실행.

## 5. Acceptance Criteria
- 중복 활성화, 비정상 값, 시간 독립성, 해제 후 배율 원복 테스트.
- 순수 모듈 엔진 접근 없음. 전체 scripts/verify.ps1 종료 코드 0.

## 검수 기록
[Studio 1인 검수 및 캡처](../references/environment-followup/README.md)

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor / Grok 4.7 High로 docs/tasks/TASK-150.md 한 장만 구현한다.
Scope & Files와 계약을 준수하고 Out of Scope는 변경하지 않는다. 다른 작업은 보존한다.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행해 종료 코드와 테스트 결과, 변경 파일을 보고한다.
```
