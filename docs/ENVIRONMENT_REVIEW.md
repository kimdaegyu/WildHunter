# TASK-149 환경 통합 검수

2026-12-21 · **REVIEW** · [티켓](tasks/TASK-149.md) · [현장 기준](ENVIRONMENT_UPGRADE.md#5-검증-및-인계) · [변경 전 자료](references/environment-baseline/README.md)

**[TASK-148](tasks/TASK-148.md) 수면 재검수 PASS.** 로비와 15개 층에서 일반 물 8개, 용암 4개, 숨은 환경 0개가 확인됐다. B15F의 같은 방 보스 리셋과 15개 층의 보행 구간을 재검수했다. 미확인 항목은 [잔여 검수](#remaining)에 구분했다.

## 장소별 판정과 비용

[서버·클라이언트별 원자료](references/environment-after/counts.json) · [이동·전투·왕복 기록](references/environment-after/play.json) · [재현 절차](#reproduce)

- 흐름 판정은 [수정 후 Play 실측](references/environment-after/water-retest.json) 기준이다. 종합 결과는 실기기·성능 비교 등 모든 조건을 마친 장소만 PASS로 한다. 전후 없음은 해당 층의 기준 사진이 없다는 뜻이다.
- 지형은 기존 `estimateDungeonInstanceParts` 추정치(상한 240), 장식은 별도 포장판 수(던전 72, 로비 96)다. 로비 장식은 [146의 빌더 검수](tasks/TASK-146.md) 값이다. 두 수의 합으로 실제 비용을 계산하지 않는다.
- 실측 네 수는 BasePart / 그중 MeshPart / CanCollide / 켜진 Light 순이다. 서버와 클라이언트의 해당 환경 수가 같아 한 열로 표기했다. 로비는 두 로비 루트의 합, 던전은 해당 LegoEnvironment다. 박스는 Workspace의 SceneryColliders 자식 수에서 던전 입장 중 유지되는 로비 199개를 뺀 값이다. 모델당 3개 초과와 고정·충돌·조회·터치 설정 오류는 양측 모두 0건이었다.

| 장소 | 종합 | 화면 | 지형 / 장식 | 실측 서버 = 클라이언트 | 박스 | 흐름 서버 / 클라이언트 / 클라이언트 목표 | 흐름 판정 |
|---|---|---|---:|---:|---:|---:|---|
| 로비 | 미확인 | [전후](#lobby) | — / 96 | 2608 / 652 / 693 / 73 | 199 | 0 / 8 / 8 | PASS |
| B1F | 미확인 | [전후](#b1) | 240 / 36 | 1210 / 369 / 772 / 31 | 160 | 0 / 8 / 8 | PASS |
| B2F | 미확인 | 전후 없음 | 240 / 36 | 1231 / 407 / 761 / 31 | 159 | 0 / 8 / 8 | PASS |
| B3F | 미확인 | 전후 없음 | 240 / 36 | 1159 / 355 / 735 / 31 | 161 | 0 / 8 / 8 | PASS |
| B4F | 미확인 | [전후](#b4) | 240 / 36 | 1394 / 506 / 819 / 31 | 192 | 0 / 8 / 8 | PASS |
| B5F | 미확인 | [교량](#bridges) | 240 / 59 | 1572 / 558 / 898 / 31 | 207 | 0 / 8 / 8 | PASS |
| B6F | 미확인 | 전후 없음 | 240 / 36 | 1344 / 511 / 764 / 31 | 189 | 0 / 8 / 8 | PASS |
| B7F | 미확인 | [전후](#b7) | 240 / 38 | 1490 / 547 / 874 / 31 | 217 | 0 / 8 / 8 | PASS |
| B8F | 미확인 | 전후 없음 | 240 / 36 | 1293 / 476 / 750 / 31 | 178 | 0 / 8 / 8 | PASS |
| B9F | 미확인 | 전후 없음 | 240 / 36 | 1328 / 483 / 776 / 31 | 195 | 0 / 8 / 8 | PASS |
| B10F | 미확인 | [전후](#b10) | 240 / 36 | 1189 / 365 / 755 / 31 | 177 | 0 / 4 / 4 | PASS |
| B11F | 미확인 | 전후 없음 | 240 / 36 | 1293 / 393 / 835 / 31 | 179 | 0 / 4 / 4 | PASS |
| B12F | 미확인 | 전후 없음 | 240 / 36 | 1200 / 349 / 782 / 31 | 162 | 0 / 4 / 4 | PASS |
| B13F | 미확인 | [전후](#b13) | 240 / 59 | 1523 / 480 / 927 / 31 | 219 | 0 / 8 / 8 | PASS |
| B14F | 미확인 | 전후 없음 | 240 / 36 | 1275 / 460 / 750 / 31 | 185 | 0 / 8 / 8 | PASS |
| B15F | 미확인 | 전후 없음 | 240 / 36 | 1333 / 479 / 785 / 31 | 209 | 0 / 8 / 8 | PASS |

## 같은 구도 비교

아래 대표 화면과 비용은 지형 적용 후, 수면 로드 수정 전의 기록이다. 각 열은 드로 콜 / 삼각형 / 60프레임 p95(ms)다. [변경 전 비용](references/environment-baseline/captures.json)과 [변경 후 카메라·비용](references/environment-after/captures.json)을 분리했다.

| 장소 | 탑뷰 | 탑뷰 비용 | 플레이 시점 | 시점 비용 |
|---|---|---:|---|---:|
| <a id="lobby"></a>로비 | [전](references/environment-baseline/lobby-play-top.jpg) → [후](references/environment-after/lobby-play-top.jpg) | 185 / 850487 / 18.25 | [전](references/environment-baseline/lobby-play-view.jpg) → [후](references/environment-after/lobby-play-view.jpg) | 170 / 676465 / 17.71 |
| <a id="b1"></a>B1F | [전](references/environment-baseline/b1-top.jpg) → [후](references/environment-after/b1-top.jpg) | 151 / 172032 / 18.33 | [전](references/environment-baseline/b1-view.jpg) → [후](references/environment-after/b1-view.jpg) | 113 / 128212 / 18.17 |
| <a id="b4"></a>B4F | [전](references/environment-baseline/b4-top.jpg) → [후](references/environment-after/b4-top.jpg) | 158 / 243678 / 18.22 | [전](references/environment-baseline/b4-view.jpg) → [후](references/environment-after/b4-view.jpg) | 125 / 180240 / 18.45 |
| <a id="b7"></a>B7F | [전](references/environment-baseline/b7-top.jpg) → [후](references/environment-after/b7-top.jpg) | 160 / 250529 / 18.00 | [전](references/environment-baseline/b7-view.jpg) → [후](references/environment-after/b7-view.jpg) | 136 / 194676 / 17.89 |
| <a id="b10"></a>B10F | [전](references/environment-baseline/b10-top.jpg) → [후](references/environment-after/b10-top.jpg) | 147 / 199867 / 18.22 | [전](references/environment-baseline/b10-view.jpg) → [후](references/environment-after/b10-view.jpg) | 117 / 154676 / 18.85 |
| <a id="b13"></a>B13F | [전](references/environment-baseline/b13-top.jpg) → [후](references/environment-after/b13-top.jpg) | 158 / 235380 / 18.57 | [전](references/environment-baseline/b13-view.jpg) → [후](references/environment-after/b13-view.jpg) | 127 / 176680 / 18.85 |

로비 Edit의 [탑뷰 전](references/environment-baseline/lobby-edit-top.jpg) · [후](references/environment-after/lobby-edit-top.jpg), [시점 전](references/environment-baseline/lobby-edit-view.jpg) · [후](references/environment-after/lobby-edit-view.jpg)도 별도로 보존했다. Play에서 분수 앞은 비어 있고 펜으로 이어지는 길이 보인다. B1F 중앙 흙길과 B7F 비대칭 포장이 분명하다. B10F는 밝은 화산 능선에 비해 입구 바닥과 몹이 여전히 어둡다.

<a id="bridges"></a>
### 교량과 전투

- 동쪽 시작 다리의 [숲](references/environment-after/b1-bridge.jpg) · [늪](references/environment-after/b4-bridge.jpg) · [협곡](references/environment-after/b7-bridge.jpg) · [화산](references/environment-after/b10-bridge.jpg) · [빙하](references/environment-after/b13-bridge.jpg)를 같은 구도로 촬영했다. [B5F 전](references/environment-baseline/b5-bridge.jpg) → [후](references/environment-after/b5-bridge.jpg), [B13F 분할부](references/environment-after/b13-island.jpg)에서 중앙 통로의 횡방향 난간은 보이지 않았다.
- 15층에서 서버와 클라이언트 각각 중앙 68점, 좌우 각 222점의 물리 바닥을 검사했다. B7~9F 중앙에서만 각 1점이 빗나갔다. B8F의 Z=98은 양쪽 판의 공통 모서리이며 Z=97.99와 98.01에서는 모두 Y=−500.22를 맞혔다. 이 측정만으로 캐릭터가 빠지는 틈인지 판정할 수 없다.
- 모든 층의 양측 경로 수평 광선에서 수변 벽 또는 난간과의 교차를 관측했다. B8F에서 (±28,196) → (±145,210)은 난간에 닿고 Z=210 직선은 열렸다. 실제 보행으로 동쪽 다리를 건너 X=111.33까지 갔다가 65.79로 돌아왔다. 북쪽으로 3초간 걸었을 때 Z=205.05에서 막혔다. 측면 다리의 통과 경로는 아래 보행 기록에 구분했다.
- [B1F 진입](references/environment-after/b1-arena.jpg)에서 남문 바깥 Z=30으로 시험 캐릭터를 옮긴 뒤 걸어서 진입했다. 보스에게 접근하자 [노란 전조와 WARNING](references/environment-after/b1-fight.jpg)이 보였고 서버·클라이언트 양쪽의 남·서·동문 CanCollide가 모두 켜졌다. 퇴장 후 B1F를 다시 만들면 세 문이 열리고 전조가 사라졌다.
- [B15F 왕관](references/environment-after/b15-crown.jpg)은 북쪽 외벽 위에 보인다. 첫 시도에서 필드 사망 후, 재검수에서는 남문 바깥 Z=29로 이동해 보스에게 걸어갔다. [전투 화면](references/environment-after/fixed-b15-fight.jpg)과 [판정 기록](references/environment-after/collision-retest.json)에서 전조와 세 문 봉인을 확인했다. 마지막 1인의 사망을 서버에서 유도한 뒤 같은 환경 인스턴스에서 세 문이 열렸고 전조가 사라졌다. 캐릭터는 (0, −497.25, 30)에 재생성됐고 물결 8개가 복구됐다. 보스 HP 감소 후 회복량은 측정하지 않았다.

### 보행과 충돌 재검수

- [TASK-144](tasks/TASK-144.md)에서 15층의 통행판 72개와 양 끝 144곳을 Edit에서 측정했다. 접합 위치와 상판 높이 오차는 0.001 stud 미만이었고 기둥 겹침이나 물 틈이 보이지 않았다. 이번 Play 검사는 보행과 아래 표본을 대상으로 했다.

- [구간별 좌표](references/environment-after/walks.json)에는 Solo Play에서 캐릭터 복제본의 스크립트를 제거하고 Humanoid:Move로 걸은 결과를 기록했다. 각 층 중앙 2구간, 양쪽 4구간씩 총 150구간이다. 목표 XZ 오차 1.6 studs 미만과 Y ≥ −501을 요구했다. 실제 유저의 전투·버프 상호작용은 별도다.
- 중앙 X=0, Z=202→98→7을 검사했다. B7~9F의 Z=98에서 출발하는 구간을 포함해 모든 중앙 구간이 통과했다. 좌우는 Z=210의 시작 다리를 건너 X=±145에서 Z=111, −10, −59를 경유해 X=±67까지 이동했다. Z=111은 엘리트·제단 중심에서 약 7.3 studs 떨어진 접근점이다.
- 처음 146/150구간을 통과했다. B5F와 B13F의 세 번째 좌우 구간은 Z≈88.7에서 난간에 걸렸다. X=±161의 다리 중심을 따라 Z=96, 53을 거쳐 원래 종점으로 걸어간 재검사에서 4/4가 통과했다. X=±145 직진 경로는 계속 막힌다.
- [B1F 충돌 시험](references/environment-after/collision-retest.json)에서 나무·바위·난간 앞에 플레이어를 배치하고 전진, LeftShift 회피, 기본 공격 길게 누르기와 해제를 입력했다. 대상 박스 내부의 캐릭터 루트 표본은 나무 0/396, 바위 0/418, 난간 0/461이었다. 바위 비스듬한 면에서는 옆으로 밀려났다. 실제 돌진 발동 여부와 전신의 메시 교차는 미확인이다.

### 장식판과 노견

- [15층 Play 결과](references/environment-after/ground-retest.json)에서 층마다 GroundDetails 1개, 전체 장식판 588개 중 노견(Rim) 220개를 확인했다. 고정·불투명 설정, 그림자·충돌·터치·쿼리 비활성 설정 오류는 0건이었다. B5F는 저화질 촬영과 재입장 후 모두 장식판 59개와 모델 1개였다.
- 중심과 외곽 99% 지점(직사각형·삼각형은 변마다 9점, 원은 둘레 24점)에서 장식판 중심 높이보다 1 stud 위에서 아래로 2 studs만큼 광선을 쏘았다. LegoEnvironment의 충돌 가능한 파트만 포함했다. 20,025개 표본 중 바닥을 포함한 충돌체가 없는 곳은 0개였다. 표본 사이의 미세한 돌출은 이 방식으로 검출할 수 없다.

<a id="water"></a>
### 물과 수명

[재검수 원자료](references/environment-after/water-retest.json) · [컨트롤러](../src/StarterPlayer/StarterPlayerScripts/Client/WaterFlowController.luau) · [회귀 테스트](../tests/unit/WaterFlowRules.spec.luau)

| 조건 | 수정 전 0초 / 5초 | 수정 후 0초 / 5초 | 수정 후 평균 절댓값 차이 R / G / B |
|---|---|---|---|
| B1F 일반 물 | [0](references/environment-after/b1-water-0.jpg) / [5](references/environment-after/b1-water-5.jpg) | [0](references/environment-after/fixed-b1-water-0.jpg) / [5](references/environment-after/fixed-b1-water-5.jpg) | 9.51 / 5.37 / 4.21 |
| B10F 용암 | [0](references/environment-after/b10-water-0.jpg) / [5](references/environment-after/b10-water-5.jpg) | [0](references/environment-after/fixed-b10-water-0.jpg) / [5](references/environment-after/fixed-b10-water-5.jpg) | 0.04 / 0.36 / 0.19 |

- 같은 이미지 URI를 직접 PreloadAsync에 전달하면 Failure, Texture에 설정해 전달하면 Success였다. 수정 전 두 쌍의 중앙 수면은 5초 뒤에도 동일했다. 수정 후에는 1206×545에서 위치 (73, −486, 119), 주시점 (75, −502, 103)을 고정하고 첫 캡처 뒤 5초를 기다렸다. 각 쌍 내부의 200×150 영역(x=500, y=200)을 비교했다. 용암은 변화가 작아 육안으로 약하게 보인다.
- 로비, B1F, B10F에서 U 변경 신호를 각각 약 5초간 세면 모든 레이어가 100회씩 갱신됐다. 첫 레이어의 U 이동량은 주기를 보정하면 약 2.4, 4.0, 0.6 studs다. 일반 물의 WildHunterCartoonWater와 용암 Neon을 유지했다.
- 네 타일의 Top 면, 자산 URI, 레이어 수와 가시성을 검사했다. 좌표별로 (오프셋 + 타일 시작 좌표)를 주기로 나눈 나머지의 원형 거리 최댓값은 0.000002 stud 미만이었다. 서버 29,461프레임 동안 기존·추가 흐름 Texture 및 해당 오프셋 변경 신호는 모두 0건이었다. 패킷 바이트는 측정하지 않았다.
- B13F에서 효과 축소를 켰다가 복원하면 8→0→8이었다. 첫 로비 왕복 5회에서 전체 BasePart가 8,876→8,878로 첫 회에 2개 늘었고 이후 일정했다. 전투 뒤 다시 5회 왕복했을 때 매 복귀마다 9,313개로 일정했다. 두 실험 모두 매 복귀 시 던전 환경 0개, 박스 199개, 수면 타일 4개, 흐름 8개였다. Lune에서 갱신 연결 1개와 정리 후 0개를 확인했다. Studio에서 전체 연결 개수를 직접 세지는 않았다.
- [B1F 왕복 추가 추적](references/environment-after/lobby-cleanup.json)에서 새 1인 세션으로 두 차례 더 5회씩 왕복했다. 첫 방문 후 [몬스터 재사용 폴더](../src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau)에 비활성 모델 18개(324파트)가 남았다. 두 번째 5회는 복귀 약 1.1초마다 [효과 폴더](../src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau)에 VfxCarrier와 VfxRing이 하나씩 있었고, 3.1초 시점에는 모두 사라졌다. 처음 관측한 +2와 같은 증감이다. 매번 3.1초 후 Workspace는 시작 때와 같은 12,282개 인스턴스, 3,024개 파트였고 몬스터 폴더 밖의 파트는 2,700개였다. 복귀 후 누적 증가가 없었다.

## 프레임 시간과 저화질 검사

로비 플레이 시점에서 매회 10초 준비 후 30초간 RenderStepped마다 Stats.FrameTime을 ms로 읽었다. 각 회차를 오름차순으로 정렬해 `ceil(0.95 × 표본 수)`번째를 선택했다. [표본 수·시간·카메라 고정 여부](references/environment-after/captures.json)를 기록했다. 첫 두 행은 수면 로드 수정 전, 다음 두 행은 수정 후다.

| 조건 | 1회 p95 | 2회 p95 | 3회 p95 | 중앙값 | 기준 대비 +10% |
|---|---:|---:|---:|---:|---|
| 수정 전 PC Studio 1206×585 Automatic | 18.26 | 18.24 | 18.34 | 18.26 ms | 미확인 |
| 수정 전 [Galaxy A06 시뮬레이터](references/environment-after/lobby-a06.jpg) 705×338 Level01 | 18.34 | 18.32 | 18.35 | 18.34 ms | 미확인 |
| 수정 후 [PC Studio](references/environment-after/fixed-lobby-pc.jpg) 1206×545 Automatic | 18.34 | 18.27 | 18.24 | 18.27 ms | 미확인 |
| 수정 후 [Galaxy A06 시뮬레이터](references/environment-after/fixed-lobby-a06.jpg) 705×338 Level01 | 18.37 | 18.43 | 18.39 | 18.39 ms | 미확인 |
| 저사양 모바일 실기기 | — | — | — | — | 미확인 |

[수정 후 재측정](references/environment-after/performance-retest.json)은 매회 1,801프레임이며 6회 모두 카메라가 고정됐다. PC는 창 높이가 달라 직접 비교하지 않았다. 같은 시뮬레이터에서 수면 수정 전후 중앙값 차이는 약 +0.05 ms다. 지형 변경 전 PC에는 구도별 60프레임만 있고 모바일 기준은 없다. 수면 수정 전후 차이로 지형 개선 전체의 +10% 기준을 판정할 수 없다. Studio 시뮬레이터는 가로 방향이며 StreamingEnabled가 꺼져 있고 메모리 제한을 사용하지 않았다. 모바일 CPU·GPU 성능은 측정하지 않았다.

- [저화질 로비 고정 영상](references/environment-after/lobby-a06.mp4) 154프레임에서 화면 너비 32~72%, 높이 70~86% 영역의 프레임 간 평균 휘도 차이는 최대 0.105였다. [B5F 원거리 이동 영상](references/environment-after/b5-a06.mp4)은 392프레임으로 카메라 이동과 장면 변화를 포함한다.
- [수정 후 B5F 고정 영상](references/environment-after/fixed-b5-a06.mp4)은 월드 위치 (0, −265, 250)에서 (0, −500, 118)을 바라본 992×448 영상이다. 156프레임에서 연속 프레임 155쌍을 비교했다. FFmpeg의 평균 절대 휘도 차이(YDIF) 최댓값은 중앙 바닥 (448,248) 96×44에서 0.118, 좌우 다리 (364,330)·(554,330) 76×16에서 각각 0.143·0.152였다. 이 세 영역의 평균 밝기 변화만으로 개별 픽셀이나 이동 중의 깜박임을 배제할 수 없다.
- 탑뷰를 12×16 픽셀씩 묶어 휘도를 비교했다. B10F는 용암과 육지의 명암이 뚜렷했다. B1F와 B4F는 물과 육지가 비슷한 밝기인 구간이 있어 흑백만으로 다섯 윤곽을 구분하는 항목은 통과로 처리하지 않았다.

<a id="reproduce"></a>
## 재현 절차

1. [기준 조건](references/environment-baseline/README.md)과 같은 Windows Studio 94325734099221, Solo 1인, Automatic, 1206×585, 수직 FOV 70°로 시작한다. 오프라인 보상 창을 닫는다. 로비 캐릭터는 (96, 2.921, −2), 각 던전은 같은 슬롯 (0, −497.069, 210)이다. 던전 선택으로 입장 후 서버와 클라이언트의 ActiveDungeonFloor와 환경 원점 Y=−500을 대조한다.
2. [카메라 목록](references/environment-after/captures.json)의 position과 lookAt 양쪽 Y에 originY를 더한다. `CFrame.lookAt`으로 시점을 고정하고 실제 CFrame을 대조한다. 1.2초 후 RenderStepped에서 Stats.FrameTime을 60회 읽고 오름차순 57번째를 ms로 기록한다. 왕관과 다리 등 추가 구도는 대응하는 기준 컷이 있을 때만 비교한다.
3. [Inspector](../scripts/studio/inspect_environment.luau)를 Play Server와 Client에서 각각 실행한다. 각 루트 수와 Workspace 총계를 구분한다. 추가 진단은 GroundDetails 직계 자식 수, SceneryColliders 자식과 속성, WaterTile 자식의 흐름 Texture 및 OffsetStudsU/V를 읽는다. 각 층의 laneWaypoints를 구간별 2 studs 이하로 등분해 양 끝을 포함하고 Y=원점+2에서 3 studs 아래로 광선을 쏜다. 구간 시작부터 끝까지 수평 광선도 쏜다. 두 검사 모두 LegoEnvironment만 포함하고 RespectCanCollide를 켠다.
4. [스모크 체크](STUDIO_SMOKE_CHECKLIST.md)의 던전 진입과 보스 접근을 수행한다. 퇴장 후 동일 층을 5회 왕복하고 매번 로비에 돌아와 1.1초 이상 기다린 뒤 다시 집계한다. [TASK-146](tasks/TASK-146.md)의 12개 펜 접근·더미·포털 기록과 이번 왕복 검사를 구분한다.
5. [경로 시뮬레이션](../tests/sim/EnvironmentRoutes.spec.luau)은 시트의 15층을 Y=−500, −1500에서 각각 검사한다. 지형·장식판 예산, 좌표와 ID, 다리 진행축, 장식 박스와 예약 영역, 물 레이어 수와 5초 오프셋을 함께 확인한다. `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 결과는 **92개 파일 837/837 PASS, 종료 코드 0**이다.

<a id="remaining"></a>
### 완료 전 남은 확인

- **사용자 요청으로 보류** — 4인 동시 이동과 문 통과. 1인 시험과 복제본 보행은 이 항목에서 제외했다.
- **이동과 충돌** — 좌우 목표물 근처까지 구간별로 걸었다. 15개 층에서 실제 플레이어가 엘리트·제단과 상호작용하고 문까지 연속 이동하는 과정과 돌진 발동 중 충돌은 더 확인해야 한다. B5F·B13F는 분할 섬 다리 중앙을 이용해야 한다.
- **시각** — 다섯 지역의 흑백 식별과 표본 밖의 원거리 깜박임·접합부를 확인해야 한다.
- **수명과 성능** — Studio의 전체 연결 수를 확인해야 한다. 변경 전 장시간 기준과 저사양 모바일 실기기 측정이 없어 +10% 목표는 판정하지 않았다.
