# WildHunter — 대검(Greatsword) 11개 애니메이션 마커 & 타이밍 가이드

Roblox Studio Animation Editor에서 대검 애니메이션에 Keyframe Marker를 찍을 때 바로 참고할 수 있는 요약표입니다.
모든 시간(sec)은 `src/ReplicatedStorage/Shared/Table/WeaponMoveDataSheet.txt` 기준이며, 업로드 후 발급된 ID는 `src/ReplicatedStorage/Animations/PlayerGreatsword.model.json`에 입력하면 Rojo가 자동 동기화합니다.

## 공통 설정 (Animation Editor)
- **대상 리그**: 표준 R15 (`Avatar > Rig Builder > R15`)
- **우선순위 (`AnimationPriority`)**: `Action` 또는 `Action2` (기본 걷기/대기 애니메이션을 덮어야 함)
- **루프 (`Looped`)**: 11개 모두 **OFF (`false`)**
- **ID 등록 파일**: `src/ReplicatedStorage/Animations/PlayerGreatsword.model.json`

## 대검 11개 클립 타이밍 & 필수 Keyframe Marker

| # | ClipName (정확한 이름) | 전체 길이 (`End`) | `MoveStart` ~ `MoveEnd` | `HitStart` ~ `HitEnd` | `ComboWindow` | `DodgeCancel` | 추가 특수 마커 & 모션 연출 |
|---:|---|---:|---:|---:|---:|---:|---|
| 1 | `Player_Greatsword_Attack_01` *(파일럿)* | `1.02s` | `0.16s ~ 0.52s` | `0.34s ~ 0.54s` | `0.60s` | `0.68s` | `SFX` (`0.34s`) / 기본 1타: 오른손→왼손 묵직한 사선 내려베기 (`Move=3.5 studs`) |
| 2 | `Player_Greatsword_Attack_02` | `1.08s` | `0.16s ~ 0.56s` | `0.36s ~ 0.58s` | `0.64s` | `0.72s` | `SFX` (`0.36s`) / 기본 2타: 반대 방향 넓게 가로베기 (`Move=4.5 studs`) |
| 3 | `Player_Greatsword_Attack_03` | `1.24s` | `0.20s ~ 0.66s` | `0.44s ~ 0.68s` | — | `0.80s` | `SFX` (`0.44s`) / 기본 3타 피니시: 크게 올려쳐 내려찍기 (`Impact=Heavy`, `Move=6 studs`) |
| 4 | `Player_Greatsword_Charge_01` | `1.08s` | `0.12s ~ 0.48s` | `0.28s ~ 0.50s` | — | `0.66s` | `ChargeFlash` (param `"1"`), `SFX` (`0.28s`) / 모아베기 1단: 수직 강타 (`Charge=0.65s`, `Move=5.5 studs`) |
| 5 | `Player_Greatsword_Charge_02` | `1.28s` | `0.14s ~ 0.58s` | `0.34s ~ 0.60s` | — | `0.78s` | `ChargeFlash` (param `"2"`), `SFX` (`0.34s`) / 강 모아베기 2단: 상체 젖혀 찍어 띄우기 (`Impact=Launch`, `Charge=1.35s`) |
| 6 | `Player_Greatsword_Charge_03` | `1.48s` | `0.14s ~ 0.70s` | `0.36s ~ 0.74s` | — | `0.94s` | `ChargeFlash` (param `"3"`), `SFX` (`0.36s`) / 참 모아베기 3단: 공중 회전 후 2타 대강타 (`HitCount=2`, `Impact=Launch`, `Charge=2.05s`) |
| 7 | `Player_Greatsword_Tackle_01` | `0.58s` | `0.04s ~ 0.32s` | `0.10s ~ 0.34s` | `0.36s` | `0.42s` | **`SuperArmorStart` (`0.04s`)**, **`SuperArmorEnd` (`0.40s`)**, `SFX` (`0.10s`) / 어깨 태클: 상체 낮추고 어깨로 돌진 (`Stun=42`, `Move=7 studs`) |
| 8 | `Player_Greatsword_Special_01` | `1.38s` | `0.16s ~ 0.68s` | `0.38s ~ 0.70s` | — | `0.88s` | `SFX` (`0.38s`) / `Q` 필살기(게이지 100 소모): 180도 대폭발 회전 내려찍기 (`Impact=Knockdown`, `Move=9 studs`) |
| 9 | `Player_Greatsword_Skill1_01` | `1.12s` | `0.12s ~ 0.54s` | `0.30s ~ 0.56s` | — | `0.72s` | `SFX` (`0.30s`) / `E` 스킬1(쿨 6초): 전방 돌진 베기 (`Move=8.5 studs`) |
| 10 | `Player_Greatsword_Skill2_01` | `1.26s` | `0.16s ~ 0.66s` | `0.38s ~ 0.68s` | — | `0.84s` | `SFX` (`0.38s`) / `R` 스킬2(쿨 10초): 도약 후 180도 띄우기 일격 (`Impact=Launch`, `Move=10 studs`) |
| 11 | `Player_Greatsword_DummyAuto` | `1.02s` | — | `0.34s ~ 0.54s` | — | — | `SFX` (`0.34s`) / 1F 로비 허수아비 자동 수련용 제자리 베기 *(미등록 시 `Attack_01` 자동 폴백)* |

## ID 입력 예시 (`PlayerGreatsword.model.json`)
```json
{
  "Name": "Player_Greatsword_Attack_01",
  "ClassName": "Animation",
  "Properties": {
    "AnimationId": "rbxassetid://12345678901234"
  }
}
```
- `AnimationId`가 `""` (빈 문자열)인 클립은 자동으로 무시(whitebox-safe)되므로, 완성된 클립부터 1개씩 채워 넣으면서 바로 Play Solo로 테스트할 수 있습니다.
