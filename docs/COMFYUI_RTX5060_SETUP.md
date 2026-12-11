# WildHunter — RTX 5060 (8GB VRAM) 로컬 ComfyUI (SDXL) 단계별 설치 체크리스트

이 가이드는 **NVIDIA RTX 5060 (Blackwell 아키텍처, `sm_120`, 8GB VRAM)** PC에서 추가 비용·할당량 제한 없이 WildHunter의 컨셉 아트와 2D 아이콘을 대량 생성하고, `assets/AssetProductionSheet.xlsx`와 자동 연동하는 전체 절차를 단계별로 정리합니다.

---

## Step 0. 설치 전 사전 확인 (2분)

- [ ] **NVIDIA 최신 드라이버 설치 확인**: RTX 5060은 CUDA 12.8 이상을 지원하는 최신 Game Ready 또는 Studio 드라이버가 필요합니다.
  - PowerShell에서 아래 명령어를 실행해 GPU가 `RTX 5060`으로 뜨고 상단 `CUDA Version`이 `12.8` 이상인지 확인합니다:
    ```powershell
    nvidia-smi
    ```
- [ ] **디스크 여유 공간**: 최소 **25~30GB** 확보 권장 (ComfyUI ~5GB + SDXL 체크포인트 ~6.5GB + IP-Adapter/CLIP Vision ~4GB + RMBG ~1GB + 생성 이미지 여유분).
- [ ] **설치 경로 규칙 (매우 중요)**: 반드시 **영문/숫자만 있는 짧은 경로**에 설치하세요 (예: `D:\AI\ComfyUI`). 한글 폴더명이나 공백이 들어가면 일부 Python/PyTorch 노드가 오류를 일으킵니다.
- [ ] **7-Zip 설치 확인**: ComfyUI Portable은 `.7z` 파일로 배포됩니다. Windows 기본 압축 해제 대신 [7-Zip](https://www.7-zip.org/)으로 풀어야 경로 깨짐이 없습니다.

---

## Step 1. ComfyUI Windows Portable (`cu128` 이상) 설치 및 첫 실행 (5분)

> **RTX 5060 핵심 주의**: 구버전 CUDA 12.1 / 12.4 패키지는 RTX 5060 (`sm_120`)에서 `no kernel image is available` 에러가 납니다. 반드시 **`cu128` (또는 `cu130`) NVIDIA Portable** 패키지를 받으세요!

- [ ] **1-1. 공식 Releases 접속**: [https://github.com/Comfy-Org/ComfyUI/releases](https://github.com/Comfy-Org/ComfyUI/releases)
- [ ] **1-2. 파일 다운로드**: 최신 릴리즈의 **Assets** 목록에서 아래 패턴의 파일을 다운로드합니다:
  - `ComfyUI_windows_portable_nvidia_cu128.7z` (또는 더 최신 `cu130` NVIDIA Portable 버전)
- [ ] **1-3. 압축 해제**: 다운로드한 `.7z` 파일을 우클릭 → `7-Zip` → `D:\AI\` 아래에 압축 해제합니다.
  - 해제 후 구조 예시:
    ```text
    D:\AI\ComfyUI_windows_portable\
    ├── ComfyUI\
    ├── python_embeded\
    ├── run_nvidia_gpu.bat
    └── update\
    ```
- [ ] **1-4. 첫 실행 테스트**: `run_nvidia_gpu.bat`을 더블클릭합니다.
  - 검은 터미널 창이 뜨고 `To see the GUI go to: http://127.0.0.1:8188` 메시지가 나오면 브라우저에서 `http://127.0.0.1:8188`이 자동으로 열립니다.
  - 터미널 로그 상단에 `NVIDIA GeForce RTX 5060`과 `Total VRAM 8192 MB` (약 8GB)가 찍히면 GPU 인식 성공!

---

## Step 2. SDXL 게임 아트 체크포인트 1개 설치 (5분)

SDXL은 단일 `.safetensors` 파일 1개만 넣으면 바로 동작합니다.

- [ ] **2-1. 스타일라이즈드 게임 아트용 SDXL 체크포인트 1개 다운로드** (~6.5GB, `.safetensors` 파일):
  - **추천 1 (밸런스·판타지/게임 프롭 최강)**: `DreamShaper XL` (Lightning 또는 Standard/Turbo — 표준 버전이 프롬프트 제어와 스타일 통일이 가장 안정적)
  - **추천 2 (깔끔한 2D/3D 게임 아트 & 몬스터)**: `Juggernaut XL` 또는 `AlbedoBase XL`
  - **추천 3 (화사한 카툰/애니풍 Roblox 감성)**: `Animagine XL 3.1` 또는 `Kohaku-XL`
  - *(Civitai 또는 Hugging Face에서 `.safetensors` 1개만 다운로드 — 처음엔 1개만 받아 테스트하세요!)*
- [ ] **2-2. 모델 폴더에 복사**:
  - 다운로드한 `.safetensors` 파일을 아래 폴더에 넣습니다:
    ```text
    D:\AI\ComfyUI_windows_portable\ComfyUI\models\checkpoints\
    ```
- [ ] **2-3. 기본 생성 속도 테스트 (3~6초 확인)**:
  - 브라우저의 ComfyUI 창에서 **`assets/comfyui_workflows/wildhunter_sdxl_base.json`** 파일을 브라우저 화면으로 **드래그 앤 드롭**합니다.
  - `Load Checkpoint` 노드에서 방금 넣은 `.safetensors` 파일을 선택하고, 상단 **Queue / Run** 버튼을 누릅니다.
  - **성공 기준**: 1024×1024 이미지가 **약 3~6초** 안에 생성되어 화면 오른쪽 `Save Image` 노드에 표시됩니다!

---

## Step 3. ComfyUI Manager 확인 / 설치 (3분)

최신 Portable에는 이미 포함되어 있거나, 없으면 아래 한 줄로 설치합니다.

- [ ] **3-1. 확인**: ComfyUI 웹 UI 상단/오른쪽에 **`Manager`** 버튼이 보이면 이미 설치된 상태 → Step 4로 이동!
- [ ] **3-2. 없을 경우 설치**: PowerShell에서 아래 실행 후 ComfyUI 재시작:
  ```powershell
  cd D:\AI\ComfyUI_windows_portable\ComfyUI\custom_nodes
  git clone https://github.com/ltdrdata/ComfyUI-Manager.git
  ```
  *(재시작하면 `Manager` 버튼이 나타납니다.)*

---

## Step 4. 스타일 통일용 `ComfyUI_IPAdapter_plus` 설치 (선택이지만 강력 추천 · 5분)

이미 뽑아 둔 `Weapon_Greatsword_01/01_concept.png` · `CaptureCage_G1/01_concept.png`의 화풍을 **모든 무기·케이지·아이콘에 100% 복제**해 주는 핵심 기능입니다.

- [ ] **4-1. 커스텀 노드 설치**:
  - ComfyUI 웹 UI → **`Manager`** → **`Custom Nodes Manager`** → `ComfyUI_IPAdapter_plus` 검색 (제작자: `cubiq`) → **Install** → **Restart**.
- [ ] **4-2. 필수 모델 파일 2개 다운로드 & 정확한 경로 배치**:
  1. **CLIP Vision 인코더** (~3.9GB):
     - Hugging Face `h94/IP-Adapter`의 `models/image_encoder/model.safetensors` 다운로드
     - **반드시 이름을 바꿔서** 아래 폴더에 저장:
       ```text
       D:\AI\ComfyUI_windows_portable\ComfyUI\models\clip_vision\CLIP-ViT-H-14-laion2B-s32B-b79K.safetensors
       ```
  2. **SDXL IP-Adapter Plus 가중치** (~850MB):
     - Hugging Face `h94/IP-Adapter`의 `sdxl_models/ip-adapter-plus_sdxl_vit-h.safetensors` 다운로드
     - 아래 폴더(`ipadapter` 폴더가 없으면 직접 생성)에 저장:
       ```text
       D:\AI\ComfyUI_windows_portable\ComfyUI\models\ipadapter\ip-adapter-plus_sdxl_vit-h.safetensors
       ```
- [ ] **4-3. ComfyUI 재시작** (브라우저 새로고침 `F5`) → `IPAdapterUnifiedLoader`와 `IPAdapterAdvanced` 노드가 검색되면 성공!

> **이름 주의**: Hugging Face에서 내려받은 `model.safetensors` 파일명을 그대로 두면 `IPAdapterUnifiedLoader`가 찾지 못합니다. 반드시 `CLIP-ViT-H-14-laion2B-s32B-b79K.safetensors`로 변경하세요.

---

## Step 5. 자동 투명 배경 제거 `ComfyUI-RMBG` 설치 (2D 아이콘 필수 · 3분)

64×64 아이템/장비 아이콘을 포토샵 없이 **생성 즉시 투명 PNG**로 뽑기 위한 노드입니다.

- [ ] **5-1. 커스텀 노드 설치**:
  - ComfyUI 웹 UI → **`Manager`** → **`Custom Nodes Manager`** → **`ComfyUI-RMBG`** (제작자: `1038lab`) 검색 → **Install** → **Restart**.
  - *(첫 실행 시 `RMBG-2.0` 또는 `BiRefNet` 가중치를 자동으로 받아줍니다.)*
- [ ] **5-2. 확인**: 노드 검색에서 `RMBG`가 뜨면 완료!

---

## Step 6. WildHunter 엑셀 자동 일괄 생성 실행 (`scripts/generate_from_comfyui.py`)

ComfyUI가 `http://127.0.0.1:8188`에서 켜져 있는 상태에서, `D:\WildHunter` PowerShell로 아래 명령어를 실행합니다.

### 1) 먼저 드라이런으로 생성 대상 & 경로 확인 (실제 생성 X)
```powershell
python scripts/generate_from_comfyui.py --pilot-only --dry-run
```

### 2) 파일럿 중 미생성 항목(`Boss_AshWyvern` 등)만 먼저 생성
```powershell
python scripts/generate_from_comfyui.py --pilot-only --checkpoint "<내_SDXL_파일명.safetensors>"
```

### 3) 스타일 레퍼런스(`CaptureCage_G1`) 고정 + 케이지 G2~G5 일괄 생성
```powershell
python scripts/generate_from_comfyui.py `
  --sheet 02_CaptureCages `
  --checkpoint "<내_SDXL_파일명.safetensors>" `
  --style-ref assets/production/02_CaptureCages/CaptureCage_G1/01_concept.png `
  --style-weight 0.65
```

### 4) 2D 아이콘 35종 전체 일괄 생성 (자동 배경 제거 + 64×64 / 128×128 리사이즈 + 아틀라스 패킹)
```powershell
python scripts/generate_from_comfyui.py `
  --sheet 06_Icons_2D_Atlases `
  --checkpoint "<내_SDXL_파일명.safetensors>" `
  --style-ref assets/production/01_Weapons/Weapon_Greatsword_01/01_concept.png `
  --style-weight 0.55 `
  --remove-bg

powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -AtlasesOnly
```

> **기본 안전장치**: 이미 파일이 존재하는 항목(예: 우리가 이미 만든 `Weapon_Greatsword_01`, `CaptureCage_G1`, `Mob_MossSlime`)은 자동으로 **건너뜁니다(skip)**. 덮어쓰고 싶을 때만 `--force`를 붙이세요!

---

## Step 7. RTX 5060 (8GB VRAM) 트러블슈팅 체크리스트

| 증상 | 원인 | 해결 방법 |
|---|---|---|
| `CUDA error: no kernel image is available for execution on the device` | 구버전 CUDA (12.1/12.4) PyTorch 사용 | Step 1의 **`cu128` (또는 `cu130`) Portable**로 다시 설치 |
| `torch.OutOfMemoryError` (8GB VRAM 초과) | IP-Adapter + RMBG 동시 로드 시 VRAM 피크 | `run_nvidia_gpu.bat`을 메모장으로 열어 맨 끝에 `--lowvram` 또는 `--reserve-vram 1.0` 추가 후 재실행 |
| 이미지가 뿌옇거나 손/형태가 뭉개짐 | SDXL인데 512×512로 돌렸거나 Steps/CFG 불일치 | SDXL은 반드시 **1024×1024**, 표준 모델은 `steps=25, cfg=7.0`, Lightning/Turbo 모델은 `--steps 8 --cfg 2.0`으로 실행 |
| `IPAdapterUnifiedLoader` 모델 못 찾음 | `model.safetensors` 이름 미변경 | `CLIP-ViT-H-14-laion2B-s32B-b79K.safetensors` 및 `ip-adapter-plus_sdxl_vit-h.safetensors` 정확한 파일명/폴더 재확인 |
| `generate_from_comfyui.py` 연결 거부 | ComfyUI 미실행 또는 포트 다름 | `run_nvidia_gpu.bat`이 켜져 있는지 확인 (포트가 다르면 `--url http://127.0.0.1:<포트>` 전달) |
