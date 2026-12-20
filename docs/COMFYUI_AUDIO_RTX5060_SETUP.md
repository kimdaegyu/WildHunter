# WildHunter — RTX 5060 (8GB VRAM) 로컬 ComfyUI SFX 오디오 생성 설치 가이드 (`Stable Audio Open 1.0`)

이 가이드는 이미 설치해 두신 **`D:\AI\ComfyUI_windows_portable`** (RTX 5060, `cu128`+) 환경에 **커스텀 노드 설치 없이 모델 파일 2개만 추가**해, WildHunter 전용 전투·보스·케이지·UI 효과음(SFX)을 무료·무제한으로 생성하고 **선두 무음 자동 컷 + 피크 정규화**까지 일괄 처리하는 절차를 정리합니다.

---

## Step 0. 사전 확인 (1분)

- [ ] **기존 ComfyUI 정상 실행**: `D:\AI\ComfyUI_windows_portable\run_nvidia_gpu.bat` 실행 시 `http://127.0.0.1:8188` 접속 가능.
- [ ] **여유 디스크 공간**: 약 **5.5 GB** (`stable-audio-open-1.0.safetensors` ~4.5 GB + `t5-base` ~900 MB).
- [ ] **`ffmpeg` 설치 확인** (ComfyUI `.flac` 출력 디코딩 및 Roblox용 `.ogg` 변환에 사용 — 이 PC에는 이미 설치됨):
  ```powershell
  ffmpeg -version
  ```

---

## Step 1. Stable Audio Open 1.0 모델 파일 2개 배치 (5분)

최신 ComfyUI에는 **`EmptyLatentAudio` / `ConditioningStableAudio` / `VAEDecodeAudio` / `SaveAudio`** 노드가 기본 내장되어 있으므로, 아래 모델 파일 2개만 정확한 폴더에 넣으면 바로 동작합니다.

### 1) 오디오 체크포인트 (~4.5 GB)
- **다운로드**: Hugging Face [`stabilityai/stable-audio-open-1.0`](https://huggingface.co/stabilityai/stable-audio-open-1.0) *(무료 계정 로그인 후 Stability AI Community License 동의 필요)* 에서 `model.safetensors` 다운로드
- **저장 경로 (이름 변경 권장)**:
  ```text
  D:\AI\ComfyUI_windows_portable\ComfyUI\models\checkpoints\stable-audio-open-1.0.safetensors
  ```
  *(참고: 라이선스 확인 — Stability AI Community License는 연매출 \$1M 미만 비상업·인디/소규모 상업 프로젝트 무료 사용 허용)*

### 2) T5 텍스트 인코더 (~900 MB)
- **다운로드**: Hugging Face [`google-t5/t5-base`](https://huggingface.co/google-t5/t5-base)의 `model.safetensors` 또는 ComfyUI 공식 리패키징 `t5-base.safetensors` 다운로드
- **저장 경로 (이름 변경 필수)**:
  ```text
  D:\AI\ComfyUI_windows_portable\ComfyUI\models\clip\t5-base.safetensors
  ```
  *(최신 ComfyUI의 `models\text_encoders\` 폴더에 넣어도 `CLIPLoader`가 인식합니다.)*

- [ ] 파일 2개 복사 후 ComfyUI를 재시작하거나 웹 UI에서 **`R` 키(Refresh)**로 모델 목록 갱신.

---

## Step 2. ComfyUI GUI 첫 SFX 생성 테스트 (2분)

1. `http://127.0.0.1:8188` 브라우저 창에 아래 워크플로우 파일을 **드래그 앤 드롭**합니다:
   ```text
   assets/comfyui_workflows/wildhunter_stable_audio_sfx.json
   ```
2. `CheckpointLoaderSimple`에서 `stable-audio-open-1.0.safetensors`, `CLIPLoader`에서 `t5-base.safetensors` (`type = stable_audio`)가 선택되었는지 확인합니다.
3. 상단 **Run / Queue** 클릭!
4. **성공 기준**: RTX 5060에서 약 **3~8초** 내에 4초짜리 대검 타격 SFX가 생성되어 `SaveAudio` 노드에서 바로 재생됩니다.

---

## Step 3. WildHunter 일괄 생성 + 선두 무음 자동 컷/정규화 (`scripts/generate_sfx_from_comfyui.py`)

`scripts/generate_sfx_from_comfyui.py`는 `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx`의 32종 SFX 키(BGM 제외)를 읽어:
1. ComfyUI API로 SFX 생성 (체크포인트·T5 자동 감지)
2. **선두 무음 자동 컷**(`-38 dBFS` 기준, `4ms` 프리롤 + `3ms` 클릭 방지 페이드인)
3. **후미 무음 컷 + `SoundDataSheet.MaxDuration` 길이 제한 + `45ms` 페이드아웃**
4. **`-1.0 dBFS` 피크 정규화** 후 `assets/audio/sfx/<Id>_<SoundKey>.ogg` 저장

### 1) 드라이런 (생성 예정 목록 & 프롬프트 미리 확인 — ComfyUI 꺼져 있어도 실행 가능)
```powershell
python scripts/generate_sfx_from_comfyui.py --dry-run
```

### 2) 핵심 교체 대상 SFX만 시드 3개씩 뽑아 들어보기 (`BossRoar`, `DummyHit`, `Footstep` 등)
```powershell
python scripts/generate_sfx_from_comfyui.py --key BossRoar --variants 3
python scripts/generate_sfx_from_comfyui.py --key DummyHit --variants 3
python scripts/generate_sfx_from_comfyui.py --key Footstep --variants 3
```

### 3) 카테고리별 일괄 생성 (`Combat` / `UI` / `System`)
```powershell
python scripts/generate_sfx_from_comfyui.py --category Combat
python scripts/generate_sfx_from_comfyui.py --category UI --variants 2
```

### 4) 프롬프트 직접 지정해서 단발성 SFX 생성
```powershell
python scripts/generate_sfx_from_comfyui.py `
  --custom-name BossWyvernFlameBreath `
  --prompt "massive dragon fire breath roar ignition whoosh, intense flame blast with low rumble, game SFX" `
  --max-duration 2.5 `
  --variants 3
```

### 5) 이미 뽑아 둔 오디오 파일(ComfyUI GUI / ElevenLabs / MMAudio 등)만 무음 컷 & 정규화
```powershell
python scripts/generate_sfx_from_comfyui.py --postprocess-file assets/audio/sfx/raw_roar.flac --max-duration 2.0
```

> **기본 안전장치**: 이미 파일이 존재하면 자동으로 건너뜁니다(skip). 덮어쓰고 싶을 때만 `--force`를 붙이세요. `.wav`로 저장하려면 `--format wav`, 원본도 함께 남기려면 `--keep-raw`를 추가합니다.

---

## Step 4. Roblox Studio 업로드 및 `SoundDataSheet.xlsx` 반영

Rojo는 로컬 `.ogg`/`.wav`를 Roblox 클라우드에 자동 업로드하지 못하므로 마지막 등록만 Studio에서 진행합니다.

1. `assets/audio/sfx/`에서 마음에 드는 후보(`.ogg` 또는 `.wav`)를 고릅니다.
2. Roblox Studio → **Asset Manager** → **Audio** → **Bulk Import**로 업로드해 `rbxassetid://...` ID를 발급받습니다.
3. `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx`의 해당 `SoundKey` 행 `AssetId` 컬럼을 새 ID로 교체합니다.
4. 테이블 동기화 및 검증 실행:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly
   powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter SoundTableLoader
   ```

---

## Step 5. (선택) `MMAudio` 추가 — 보스 애니메이션 영상 → 동기화 SFX

보스 인트로·KO 컷신이나 공격 모션 녹화본(`.mp4`)을 넣어 **동작 타이밍에 딱 맞는 효과음**을 만들고 싶을 때만 추가합니다.

1. ComfyUI 웹 UI → **`Manager`** → **`Custom Nodes Manager`** → **`ComfyUI-MMAudio`** 검색 → **Install** → **Restart**.
2. 첫 실행 시 `mmaudio_large_44k_v2` 가중치(~2.5 GB)가 자동 다운로드됩니다.
3. 생성된 SFX도 Step 3의 `--postprocess-file`로 앞 무음 컷과 `-1 dBFS` 정규화를 거치면 게임에 바로 쓸 수 있습니다.

---

## Step 6. RTX 5060 (8GB VRAM) 오디오 트러블슈팅

| 증상 | 원인 | 해결 방법 |
|---|---|---|
| `No Stable Audio checkpoint found` | 파일 경로 불일치 또는 Refresh 미실행 | `ComfyUI\models\checkpoints\stable-audio-open-1.0.safetensors` 위치 확인 후 ComfyUI 재시작 |
| `No T5 text encoder found` | `t5-base` 파일명/경로 불일치 | `ComfyUI\models\clip\t5-base.safetensors` 확인 (또는 `--clip <정확한파일명>` 지정) |
| `torch.OutOfMemoryError` (8GB VRAM) | 이미지 SDXL 모델이 VRAM에 남아 있음 | ComfyUI 우상단 **`Unload Models` / `Free model and node cache`** 클릭 후 실행, 또는 `run_nvidia_gpu.bat`에 `--lowvram` 추가 |
| 타격음이 살짝 늦게 들림 | 생성 오디오 앞부분 미세 저주파 노이즈 | `--trim-db -32`로 임계값을 높여 앞부분 무음을 더 타이트하게 컷 |
| 소리가 너무 짧게 잘림 | `SoundDataSheet.MaxDuration`이 짧거나 테일이 잔잔함 | `--tail-db -54` 또는 `--max-duration 3.0`으로 여유 있게 지정 |
