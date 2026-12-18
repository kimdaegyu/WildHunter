# WildHunter — Gymnimals Worldview & Boss Cutscene Storyboard (Conti)

> **Core Theme**: **Gymnimals** (`Gym + Animals`) — 근육질 동물들이 헬스장을 점령하고 거만하게 운동 중!
> **Core Hook**: *"동물들이 헬스장을 점령하고 거만해졌다 → 꺾어서 내 헬스 파트너로 영입하라."* / *"Buff beasts hijacked the gym — knock 'em out and recruit your gym partner!"*

---

## 1. Pre-Combat Boss Gym-Workout Idle (전투 시작 전 헬스 Idle)

플레이어가 보스 아레나에서 전투를 시작하기 전(`bossEncounterActive == false` 및 `boss.phase == "Idle"` & `boss.hp > 0`)에는 보스가 전투 대기 자세 대신 **헬스 운동 Idle 루틴**을 수행한다.

### 1.1 Workout Routines & Common R15 Resources
모든 층(`B1F–B15F`) 보스 리깅(`HumanoidRigDescription` / R15)이 공통 재사용할 수 있도록 2종의 헬스 루틴과 소품을 정의한다.

| Routine ID | Animation Clip (`ReplicatedStorage/Animations/Boss/`) | Prop Prefab (`ServerStorage/Prefabs/`) | Mount / Placement | Loop Spec |
|---|---|---|---|---|
| `DumbbellCurl` | `Boss_Gym_Idle_DumbbellCurl` | `Prop_GymDumbbell` (양손 또는 오른손) | `RightHand` / `LeftHand` (Bone/Part `GymPropGrip` 또는 `RightGripAttachment`) | `2.4s` 부드러운 사인 커브 이징 루프 (시작=끝 포즈 일치, 끊김 제로) |
| `BenchPress` | `Boss_Gym_Idle_BenchPress` | `Prop_GymBenchPress` (벤치 + 바벨) | 보스 스폰 위치(`bossSpawn`) 바닥 정렬 + 바벨 손/가슴 동기화 | `2.6s` 부드러운 왕복 루프 (하강 1.2s → 잠깐 정지 0.2s → 푸시업 1.2s) |

- **Floor Routine Selection (Pure Rule)**: `BossCutsceneRules.resolveGymWorkoutRoutine(floorNumber)`:
  - 홀수 층(`B1F, B3F, ...`): `"DumbbellCurl"` (아령 이두근 컬 — 기본)
  - 짝수 층(`B2F, B4F, ...`): `"BenchPress"` (벤치프레스)
- **Prop Lifecycle**:
  - 전투 시작 전(`bossEncounterActive == false`, `bossAlive == true`): 보스 모델에 헬스 소품 표시/장착 + `Boss_Gym_Idle_<Routine>` 클립 재생 (클립 미등록 시 프로시저럴/기본 Idle 안전 폴백).
  - 전투 시작 / 최초 조우 컷신 진입 시: 들고 있던 아령을 바닥으로 툭 내려놓거나(또는 페이드 아웃 0.35s) 치우고 전투 태세로 전환. 보스 리셋/리스폰 시 다시 복원.

---

## 2. Cutscene A — Boss First Encounter Intro (`~3.20s`, Face Close-Up Focus)

### Trigger Condition
- 플레이어가 보스 아레나 입구 문을 통과해 진입(`inBossZone: false -> true`)했고, 해당 보스가 살아있으며(`bossAlive == true`), 해당 층 보스전(현재 `bossResetSeq`)에서 **로컬 플레이어가 아직 인트로 컷신을 보지 않았을 때** 1회 재생.
- **서버 안전장치 (`IntroFreeze`)**: 보스가 비전투 상태였다가 플레이어가 진입해 최초 조우가 발생하면 서버는 **`3.40s`** 동안 보스 공격 AI를 일시 정지(`introFreezeUntil = now + 3.40`)하고, 플레이어가 문틀 경계에 걸쳐 있으면 아레나 안쪽 3.5 studs로 부드럽게 들여보내 복귀 시 카메라가 문 상인방에 가리지 않도록 보장한다.
- **얼굴 클로즈업 체류 시간 레퍼런스 (타 게임 표준)**: Monster Hunter / Elden Ring / Roblox 액션 RPG 보스 인트로 기준, 고속 줌인(`0.45s`) 후 **얼굴 클로즈업 구간을 약 `2.10s` (`0.90s` 아크 포효 + `1.20s` 얼굴 밀착 홀드)** 유지해야 플레이어가 보스의 표정·근육 플렉스·하단 타이틀 배너를 충분히 인지하고 몰입할 수 있다.

### Timeline Conti (`0.00s` – `3.20s`)

| Time | Beat | Camera Move & FOV | Boss Action & VFX | Audio (SFX) | UI / Input |
|---|---|---|---|---|---|
| `0.00s` | **Lock & Push-In Start** | `CameraType = Scriptable`. `HumanoidRigDescription.HeadBase` (얼굴 본) 기준 정면 줌인 시작 (`distanceScale 1.75 → 1.00`, `FOV 70 → 46`). | `0.00s ~ 0.30s`까지 양손 아령 유지 → `0.30s`에 아령 해제 후 플레이어 쪽으로 시선 고정. | `BossIntroWhoosh` | 유저 입력/이동/점프 완전 잠금 (`PlayerModule:Disable()` + `ContextActionService` Sink). HUD 및 해당 층 내 모든 `BillboardGui` 숨김 (`FullSafeModalOwner = "Cutscene"`). 상·하 검은 레터박스(`10%`) 슬라이드 인. |
| `0.45s` | **Face Arc & Flex (`0.90s`)** | **보스 얼굴 중심**(`lookTarget = facePos - (0, bossHeight * 0.04, 0)`, 눈높이 수평~살짝 아래 `-0.25`)으로 `-12° → +6°` 완만한 호 궤도 회전 (`FOV 46`). 얼굴과 토끼 귀 전체가 프레임 상단 1/3에 완벽히 수납. | **`Boss_Gym_Intro_Flex`** 재생 (양팔 이두근 펌핑 & 거만한 포효). `0.55s` 포효 정점에 미세 임팩트 셰이크(`amplitude 0.35`, `0.25s`). | `0.55s` `BossRoar` | 하단 중앙에 짐니멀 타이틀 배너 팝인: **`GYMNIMAL BOSS`** 배지 + 보스 이름 + 서브라인. |
| `1.35s` | **Face Close-Up Hold (`1.20s`)** | 얼굴에 살짝 더 밀착(`distanceScale 1.00 → 0.88`, `FOV 46 → 42`, `+6° → +10°` 천천히 호흡 드리프트)하며 **약 1.2초간 얼굴 클로즈업 유지**. | 보스 거만한 표정/포효 여운 유지. | — | 타이틀 배너 선명하게 유지 (유저가 텍스트와 표정을 충분히 감상). |
| `2.55s` | **Smooth Return (`0.65s`)** | 보스 얼굴 클로즈업에서 플레이어 등 뒤 전투 카메라로 Cubic Out 보간 복귀 (`FOV 42 → 70`). | 전투 기본 스탠스(`Idle`)로 블렌드 전환. | — | 타이틀 배너 페이드아웃 + 레터박스 퇴장. |
| `3.20s` | **Cleanup & Combat Start** | `CameraType`, `FOV` 완전 복원. | `0.20s` 뒤 보스 정상 전투 시작. | — | 모든 입력/이동/HUD/Billboard/ProximityPrompt 즉시 복원. |

---

## 3. Cutscene B — Boss Defeat KO Fall-Back (`~2.20s`)

### Trigger Condition
- 로컬 플레이어가 보스 존(`inBossZone == true`)에 있고, 보스 상태가 `alive: true -> false` (`phase == "Dead"` / `bossKilled`)로 전환되는 순간 1회 재생.
- **서버 연동**:
  - `CORPSE_TOTAL_SEC`를 최소 `3.4s` 이상 유지하여 `2.20s` 컷신 종료 후에도 보스가 바로 증발하지 않도록 보장.
  - 보스 처치 직후 포획 케이지 자동귀환(`CageCarryAutoReturnDelaySec`)이 컷신 도중 플레이어를 1F 로비로 강제 이동시키지 않도록 최소 지연(`>= 4.5s` 또는 컷신 종료 이후)을 확보.

### Timeline Conti (`0.00s` – `2.20s`)

| Time | Beat | Camera Move & FOV | Boss Action & VFX | Audio (SFX) | UI / Input |
|---|---|---|---|---|---|
| `0.00s` | **KO Freeze & Cut-In** | `CameraType = Scriptable`. 보스 정면 우측 `32°` 사선 앵글(`거리 15 studs`, `FOV 54`)로 빠르게 컷인. 순간 미세 히트스톱 셰이크. | 마지막 타격 직후 보스 경직(`0.20s`). 보스 네임플레이트 숨김. | — | 입력/이동 잠금, HUD 숨김 (`BossCutsceneActive = true`), 레터박스 슬라이드 인. |
| `0.20s` | **Comedic Flip-Back** | 보스가 뒤로 넘어지는 궤적을 따라 카메라가 살짝 상승하며 하이앵글(`+5 studs`)로 추적 틸트-다운(`FOV 54 → 48`). | **`Boss_Gym_Defeat_FallBack`** 재생: 뒤로 발라당 넘어가며 양팔·양다리를 **대자(Starfish/Spread-Eagle)**로 쫙 뻗음! *(애니메이션 클립 미존재/화이트박스 시 프로시저럴 뒤로 `-88°` 피치 발라당 + 착지 탄성 바운스 폴백)*. | — | 레터박스 유지. |
| `0.85s` | **Floor Crash & Bounce** | 강한 임팩트 카메라 셰이크(`amplitude 0.65`, `0.30s`). | 보스 등 바닥 충돌! 바닥 먼지 충격파 링 + 흰 연기 퍼프(`VFX_Boss_DefeatDust`) 폭발. 몸이 1회 톡 튀어오르는 코믹 바운스. | **`BossDefeatCrash`** (묵직한 쿵!) | 하단/상단 코믹 임팩트 배너 팝인: **`KNOCKED OUT!`** / **`완전 KO!`** + 서브라인 (`"이제 내 헬스 파트너가 될 시간!"`). |
| `1.00s` | **Dizzy Stars Spin (뺑뺑이)** | 누워 있는 보스 머리 위로 카메라가 천천히 클로즈업(`거리 11 studs`, `FOV 44`, 부드러운 `12°` 드리프트). | 보스 머리 위(`Head` + `2.6` studs)에 **뺑뺑이 VFX (`VFX_Boss_DizzyStars`)** 생성: 네온 골드 4각/5각 별 5개 + 시안/화이트 나선 궤도 링이 공전(`240°/s`) + 상하 물결 흔들림! | **`BossDizzySpin`** (코믹 띠용 뺑뺑이음) | `KNOCKED OUT!` 배너 유지 (약한 탄성 스케일 펀치). |
| `1.85s` | **Return to Gameplay** | 저장된 플레이어 시점으로 부드럽게 복귀 (`0.35s`). | 뺑뺑이 VFX는 보스 시체가 페이드아웃될 때까지 머리 위에 잔류 후 자동 정리. | — | 배너 페이드아웃 + 레터박스 퇴장. |
| `2.20s` | **Cleanup & Reward Flow** | `CameraType`, `FOV` 완전 복원. | 기존 보스 처치 보상 토스트 & 포획 케이지 운반(CarryingCage) 흐름 정상 진행. | — | 모든 입력/이동/HUD 복원 (`BossCutsceneActive = false`). |

---

## 4. Resource Checklist (Roblox Studio MCP + Code Fallback)

| Category | Exact Name / Path | Production Method | Fallback if Missing |
|---|---|---|---|
| **3D Prop** | `ServerStorage/Prefabs/Prop_GymDumbbell` | Roblox Studio MCP (`generate_procedural_model`) | 코드 화이트박스 흑철 육각 아령 조립 |
| **3D Prop** | `ServerStorage/Prefabs/Prop_GymBenchPress` | Roblox Studio MCP (`generate_procedural_model`) | 코드 화이트박스 벤치+바벨 프레임 조립 |
| **R15 Anim** | `ReplicatedStorage/Animations/Boss/Boss_Gym_Idle_DumbbellCurl` | Roblox Studio MCP (`generate_animation`, R15 공통) | `Boss_AshWyvern_Idle` + 프로시저럴 상체 리듬 |
| **R15 Anim** | `ReplicatedStorage/Animations/Boss/Boss_Gym_Idle_BenchPress` | Roblox Studio MCP (`generate_animation`, R15 공통) | `Boss_AshWyvern_Idle` |
| **R15 Anim** | `ReplicatedStorage/Animations/Boss/Boss_Gym_Intro_Flex` | Roblox Studio MCP (`generate_animation`, R15 공통) | `Boss_AshWyvern_Roar_Enrage` / 프로시저럴 펌핑 |
| **R15 Anim** | `ReplicatedStorage/Animations/Boss/Boss_Gym_Defeat_FallBack` | Roblox Studio MCP (`generate_animation`, R15 공통) | 프로시저럴 뒤로 발라당(-88°) + 대자 바운스 |
| **VFX** | `VFX_Boss_DizzyStars` (머리 위 뺑뺑이 별 + 나선 링) | `VfxManager` / `BossCutsceneDriver` 네이티브 3D 파트+Billboard 별 궤도 | 동일 (100% 코드 네이티브로 즉시 고품질 구현) |
| **SFX** | `BossIntroWhoosh`, `BossDefeatCrash`, `BossDizzySpin` | `SoundDataSheet.xlsx` 사전 동기화 완료 | `Common` 폴백 |
