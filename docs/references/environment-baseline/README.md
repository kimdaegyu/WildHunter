# TASK-137 환경 기준 화면과 프리팹 실측

2026-12-21 · Roblox Studio Windows · 와일드 헌터 94325734099221 · Play 1인 Solo

**B5F에서 세로 다리의 회전 오류를 확인했다.** [CenterSouthBridge 근접 화면](b5-bridge.jpg)에서 돌 난간이 양쪽 섬 사이를 가로지른다. 물리판은 X 36 × Z 22, 중심은 슬롯 기준 (0, −0.22, 126.6667)이다. 장식 복제본의 피벗은 (0, 0.04, 126.6667), 배율은 1.375, yaw는 π/2다. 로컬 Z의 18 studs가 월드 X 24.75로 놓였다. 폭이 진행 길이보다 커서 현재 장식 계산이 X축을 선택한 사례다. TASK-139와 144에서 같은 구도로 확인한다.

[Z4 화산](b10-view.jpg)은 입구에서 몹과 바닥이 어둡고 용암 가장자리만 밝다. [Z5 빙하](b13-top.jpg)는 중앙과 양쪽 섬의 분할부를 함께 볼 수 있다. 이 기록에는 배치나 조명 수정이 없다.

## 재현 조건

[컷별 원자료](captures.json)에 카메라 위치와 주시점, 월드 CFrame, 해상도, 그래픽 설정, 서버·클라이언트 집계와 Stats 값을 기록했다. 모든 컷은 1206 × 585, 수직 FOV 70°, 그래픽 Automatic이다. EditQualityLevel, QualityLevel, SavedQualityLevel이 모두 자동이므로 고정 숫자 단계는 지정하지 않았다.

Play에서 입장 후 서버와 클라이언트의 ActiveDungeonFloor, 소유 던전의 Floor와 LegoEnvironment.EnvironmentOriginY, HumanoidRootPart 위치를 대조했다. 층마다 동일 슬롯을 재사용했다. 로비는 층 0에 캐릭터 (96, 2.921, −2), 던전은 각 층에서 (0, −497.069, 210)였다. Edit에는 캐릭터가 없다.

`position`과 `lookAt`은 아래 원점에 상대적인 XYZ studs다. 두 벡터에 원점을 더해 CFrame.lookAt으로 재현한다. 탑뷰의 Z 차이 0.1은 화면 위쪽을 −Z로 고정한다. 던전 시점은 워프 표지판을 지나 남문을 보는 고정 카메라다.

| 컷 | 월드 원점 | 위치 | 주시점 |
|---|---|---|---|
| 로비 Edit·Play 탑뷰 | 0, 0, 0 | 0, 420, 0.1 | 0, 0, 0 |
| 로비 Edit·Play 시점 | 0, 0, 0 | 0, 11, 48 | 0, 3, 0 |
| B1·4·7·10·13F 탑뷰 | 0, −500, 0 | 0, 445, 45.1 | 0, 0, 45 |
| B1·4·7·10·13F 시점 | 0, −500, 0 | 8, 9, 205 | 0, 2, 165 |
| B5F 근접 | 0, −500, 0 | 12, 22, 151 | 0, 0, 126.6667 |

## 화면과 부하

집계 순서는 BasePart / MeshPart / CanCollide / 켜진 Light / Transparency < 1인 Texture다. MeshPart와 충돌체는 BasePart에 포함된다. 로비는 WildHunterLobbyMap과 Play에서 추가된 WildHunterLobby를 합산했다. 던전은 각 인스턴스의 LegoEnvironment만 집계했다. 이 범위의 서버·클라이언트 수는 같았다. 캐릭터와 몹 등을 포함하는 전체 Workspace 집계는 JSON에서 구분했다.

드로 콜과 삼각형은 각 구도에서 읽은 Stats.SceneDrawcallCount, SceneTriangleCount다. 카메라 이동 후 1.2초를 기다렸다. Play에서는 RenderStepped마다 Stats.FrameTime을 60회 읽어 오름차순 57번째를 p95로 기록했다. 표의 프레임은 각 구도에서 마지막에 읽은 단일 표본이다. Edit는 단일 표본만 기록했다. JSON의 FrameTime 및 RenderCPU/GPUFrameTime 단위는 초다. 이 짧은 측정으로 TASK-149의 PC·모바일 30초 × 3회 성능 판정은 하지 않는다.

| 화면 | 환경 집계 | 드로 콜 | 삼각형 | 프레임 ms | p95 ms |
|---|---|---:|---:|---:|---:|
| [로비 Edit 탑뷰](lobby-edit-top.jpg) | 710 / 416 / 286 / 54 / 0 | 58 | 64903 | 17.25 | — |
| [로비 Edit 시점](lobby-edit-view.jpg) | 710 / 416 / 286 / 54 / 0 | 62 | 65132 | 15.62 | — |
| [로비 Play 탑뷰](lobby-play-top.jpg) | 1857 / 619 / 494 / 63 / 0 | 181 | 853107 | 19.54 | 18.60 |
| [로비 Play 시점](lobby-play-view.jpg) | 1857 / 619 / 494 / 63 / 0 | 152 | 672293 | 16.19 | 18.46 |
| [B1F 탑뷰](b1-top.jpg) | 965 / 349 / 603 / 31 / 0 | 148 | 173764 | 16.72 | 18.42 |
| [B1F 시점](b1-view.jpg) | 965 / 349 / 603 / 31 / 0 | 122 | 128454 | 17.40 | 17.80 |
| [B4F 탑뷰](b4-top.jpg) | 1040 / 424 / 603 / 31 / 0 | 155 | 228080 | 16.37 | 18.33 |
| [B4F 시점](b4-view.jpg) | 1040 / 424 / 603 / 31 / 0 | 131 | 169836 | 17.01 | 18.79 |
| [B7F 탑뷰](b7-top.jpg) | 1058 / 427 / 618 / 31 / 0 | 157 | 244831 | 17.56 | 18.30 |
| [B7F 시점](b7-view.jpg) | 1058 / 427 / 618 / 31 / 0 | 136 | 167224 | 17.17 | 17.84 |
| [B10F 탑뷰](b10-top.jpg) | 944 / 355 / 576 / 31 / 0 | 145 | 213497 | 16.90 | 17.86 |
| [B10F 시점](b10-view.jpg) | 944 / 355 / 576 / 31 / 0 | 123 | 151726 | 16.40 | 18.32 |
| [B13F 탑뷰](b13-top.jpg) | 1178 / 444 / 721 / 31 / 0 | 155 | 241398 | 17.02 | 18.13 |
| [B13F 시점](b13-view.jpg) | 1178 / 444 / 721 / 31 / 0 | 136 | 179408 | 16.45 | 18.34 |
| [B5F 세로 다리](b5-bridge.jpg) | 1190 / 466 / 711 / 31 / 0 | 125 | 138458 | 16.32 | 18.34 |

## 실측 방법

[Inspector](../../../scripts/studio/inspect_environment.luau)를 Edit에서 실행해 ServerStorage.Prefabs.Environment의 모델 31개, 부품 224개를 [prefabs.json](prefabs.json)에 기록했다. [프로필](../../../src/ReplicatedStorage/Shared/Config/EnvironmentProfiles.luau)은 28개다. 실제 충돌체 생성과 통과 검사는 후속 티켓에서 한다.

- `pivot`은 GetPivot의 월드 위치 3개와 회전행렬 9개다. `parts[].rotation`은 모델 피벗에 상대적인 부품 회전행렬이다. `bounds` 순서는 minX, minY, minZ, maxX, maxY, maxZ다. 각 부품의 반크기에 로컬 회전행렬의 절댓값을 곱해 경계를 구하고 모델별로 합쳤다. 소수점 넷째 자리까지 기록했다.
- GetScale 값이 1이 아니어도 현재 크기가 프로필의 1배다. 예를 들어 ColosseumGate의 원본 X폭 37.6422는 Studio에서 33.8이다. 나무와 바위도 중심이 이동한다. 비대칭 몸통에 모델 중앙을 대신 쓰지 않았다.
- [환경 GLB](../../../assets/meshes/env/)의 POSITION과 삼각형 인덱스를 재질별로 읽고 좌표를 공유하는 삼각형을 묶어 상판·끝기둥·기단을 분리했다. 원본 전체 경계 중심을 빼고 X·Z 부호를 반전한 뒤 부품 회전과 GetScale을 적용해 Studio 로컬 경계 중심에 맞췄다. WH 계열은 부품 자체가 Y축으로 π만큼 돌아가 두 반전이 상쇄된다. 산맥 이외 29개 모델의 212개 재질별 경계를 Studio 부품과 대조한 최대 차이는 0.0005 stud였다. 평면 무늬에 Studio가 준 0.001 두께도 포함한다.

### 다리와 문

다리 5종의 전체 경계는 (−6, −1.5, −9) ~ (6, 4, 9)다. 상판은 로컬 Z −9부터 +9까지, 윗면 Y 0, yawFix 0이다. deckWidth는 상판 자체의 폭이고 유효 통로는 두 박스의 내측 간격이다. endInset은 끝에서 기둥 본체·받침·덮개 중 상판 위로 솟은 부분의 가장 안쪽까지 잰 값이다. 판 아래 받침, 기둥을 잇는 난간과 장식은 이 길이에서 뺐다.

| 모델 | 상판 X 범위 | deckWidth | 끝기둥 안쪽 abs(Z) | endInset | 통로 폭 |
|---|---:|---:|---:|---:|---:|
| Env_Bridge_Zone1_Timber | ±5.32 | 10.64 | 7 | 2 | 8 |
| Env_Bridge_Zone2_MossStone | ±4.65 | 9.30 | 7.32 | 1.68 | 8.60 |
| Env_Bridge_Zone3_RopeSandstone | ±4.50 | 9 | 7.31 | 1.69 | 8.32 |
| Env_Bridge_Zone4_IronChain | ±4.46 | 8.92 | 7.375 | 1.625 | 8.67 |
| Env_Bridge_Zone5_CrystalArch | ±4.65 | 9.30 | 7.385 | 1.615 | 8.73 |

Env_BossColosseumGate는 기단 안쪽 abs(X) 7.363과 외측 보강석 16.9 사이를 양쪽으로 근사해 중앙 14.73을 비운다. Zone 2~5는 기단 abs(X) 9.2~16.8, Z ±6.45가 공통이며 중앙 18.4를 비운다. 상부 아치와 문짝에는 박스를 두지 않는다.

### 고형 부위와 예외

박스는 이동 높이에서의 근사치다. 정밀 메시 충돌과 달리 여러 부품을 합치거나 장식 돌출부를 생략한다.

| 계열 | 박스에 반영한 부위 |
|---|---|
| PineTree A/B, BoulderCluster A/B | Trunk만 사용하고 바위는 큰 덩어리와 좌우 작은 덩어리로 나눈다. 이끼와 수관은 제외한다. |
| Mire, Canyon, Volcanic, Frost | 각 모델 3개다. 늪은 그루터기와 버섯 줄기, 협곡은 사암 받침·기둥과 선인장, 화산은 현무암 기둥군과 낮은 암반, 빙하는 설송 줄기와 수정 군집이다. |
| BrazierPillar, GymBannerPost, LegoLanternPost, GymRack | 석재 화로, 받침과 기둥, 선반과 옆에 쌓인 원판을 잡는다. 불꽃과 천은 제외한다. |
| EliteTotem, BuffShrine, B15 왕관 | 하단 석재와 그 위의 몸체를 나눈다. 상단 효과와 왕관의 날개는 제외한다. |
| GuildPavilion | 네 기둥을 좌우 한 쌍씩 묶어 가운데 19를 비운다. 지붕과 마루는 제외한다. |
| BluePortalFountain, 대체 PortalAltar | PortalPit 반경 16을 보존한다. 상한 3개에 맞춰 분수의 좌·우·뒤 받침과 대체 제단의 대각 기둥 3곳만 잡는다. 나머지 둘레 장식과 제단의 +X,+Z 기둥은 근사에서 빠진다. |

| 프로필 제외 모델 | 사유 |
|---|---|
| LowPoly_MountainRing_200 | 경계 밖 원경이다. 넓은 박스는 로비 내부를 덮는다. |
| LowPoly_MountainRing_500 | 던전 외부 산맥이다. 보행 경계는 기존 안전벽이 맡는다. |
| Env_DungeonWarpGate | 실제 복제본은 중앙에 수정이 있는 도착판이다. 스폰·귀환 프롬프트를 보호하기 위해 중앙을 비운다. |
