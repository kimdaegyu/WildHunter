"""Generate docs/Dungeon_Art_Production_Master.xlsx for Antigravity + Codex (GPT-6.3 Astra)
2D/3D art, Gymnimals character, 585x559 Classic Clothing, and Lobby/B1F-B15F environment production.

Run:
    python scripts/build_dungeon_art_master.py
"""

from __future__ import annotations

from pathlib import Path
from openpyxl import Workbook
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter

ROOT = Path(__file__).resolve().parents[1]
OUT_XLSX = ROOT / "docs" / "Dungeon_Art_Production_Master.xlsx"

HEADER_FILL = PatternFill(start_color="1E293B", end_color="1E293B", fill_type="solid")
SUBHEADER_FILL = PatternFill(start_color="334155", end_color="334155", fill_type="solid")
ZEBRA_FILL = PatternFill(start_color="F8FAFC", end_color="F8FAFC", fill_type="solid")
DONE_FILL = PatternFill(start_color="DCFCE7", end_color="DCFCE7", fill_type="solid")
READY_FILL = PatternFill(start_color="FEF9C3", end_color="FEF9C3", fill_type="solid")

HEADER_FONT = Font(name="Malgun Gothic", size=10, bold=True, color="FFFFFF")
BODY_FONT = Font(name="Malgun Gothic", size=9.5, color="0F172A")
BOLD_FONT = Font(name="Malgun Gothic", size=9.5, bold=True, color="0F172A")
THIN_SIDE = Side(border_style="thin", color="CBD5E1")
CELL_BORDER = Border(left=THIN_SIDE, right=THIN_SIDE, top=THIN_SIDE, bottom=THIN_SIDE)


def style_sheet(ws, col_widths: list[int], status_col_idx: int | None = None) -> None:
    ws.freeze_panes = "A2"
    ws.auto_filter.ref = ws.dimensions

    for c_idx, width in enumerate(col_widths, 1):
        ws.column_dimensions[get_column_letter(c_idx)].width = width

    for row_idx, row in enumerate(ws.iter_rows(min_row=1, max_row=ws.max_row), 1):
        if row_idx == 1:
            ws.row_dimensions[row_idx].height = 26
        else:
            ws.row_dimensions[row_idx].height = 42
        for col_idx, cell in enumerate(row, 1):
            cell.border = CELL_BORDER
            if row_idx == 1:
                cell.fill = HEADER_FILL
                cell.font = HEADER_FONT
                cell.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)
            else:
                cell.font = BOLD_FONT if col_idx == 1 else BODY_FONT
                cell.alignment = Alignment(
                    horizontal="center" if col_idx <= 3 else "left",
                    vertical="center",
                    wrap_text=True,
                )
                if row_idx % 2 == 1:
                    cell.fill = ZEBRA_FILL
                if status_col_idx is not None and col_idx == status_col_idx:
                    val = str(cell.value or "").upper()
                    if "DONE" in val:
                        cell.fill = DONE_FILL
                    elif "READY" in val or "CONCEPT" in val:
                        cell.fill = READY_FILL


def boss_prompt(species_desc: str, body_desc: str, shorts_desc: str, proportions: str | None = None) -> str:
    prop_text = proportions or (
        "gorilla-like body proportions: huge broad chest, heavy thick trapezius shoulders, "
        "very long thick muscular arms reaching down to the knees, short sturdy legs"
    )
    return (
        f"Single front-view full-body 3D character render of a massive muscular {species_desc} boss monster with "
        f"{prop_text}. Seamless watertight body design: {body_desc}, wearing {shorts_desc}, "
        "smooth continuous skin across shoulders and armpits with zero overlapping straps, no loose clothing, "
        "no cape, no weapon, no tail. Strictly upright symmetrical A-pose, spine straight, arms held wide away from "
        "torso at 45 degrees, legs spaced wide apart, strictly front-facing orthographic view, single character centered. "
        "Stylized PBR game character art style, flat even studio lighting with no harsh shadows, isolated on a plain "
        "solid neutral gray background, no ground shadow, no text, no multiple views."
    )


def clothing_prompt(kind: str, animal_theme: str, biome_palette: str, details: str) -> str:
    template_part = (
        "Roblox official Classic Shirt 585x559 pixel UV template layout (torso front/back/sides/top/bottom + left/right arm panels)"
        if kind == "Shirt"
        else "Roblox official Classic Pants 585x559 pixel UV template layout (waist/pelvis panels + left/right leg and boot panels)"
    )
    return (
        f"{template_part}, strictly aligned to official 585x559 template grid on transparent/white outer margin. "
        f"Stylized hand-painted RPG gym-hunter outfit for {animal_theme} mob ({biome_palette}): {details}. "
        "Crisp clean seams, readable stylized PBR texture shading, subtle dumbbell/tribal emblem accents, no text, no watermark."
    )


def bare_head_prompt(animal_theme: str, fur_palette: str) -> str:
    return (
        f"Single front-view 3D stylized game animal head bust of a {animal_theme} ({fur_palette}) designed as a "
        "shared base head for Roblox R15 field mobs (Head.Transparency=1 + Head.Helmet WeldConstraint): "
        "clean expressive cute-yet-determined animal face with bright focused eyes, bold brows, and compact "
        "symmetrical ears/horns. Completely bare natural fur/skin head with a clean smooth forehead — strictly "
        "NO headband, NO sweatband, NO hat, NO helmet, NO goggles, NO jewelry, NO straps, and NO accessories of "
        "any kind so modular Studio headgear attaches cleanly without clipping. Chunky readable cartoon-PBR "
        "silhouette, strictly left-right symmetrical, closed solid watertight head bust cut cleanly flat at neck "
        "base, no torso, no shoulders, no neck stand, flat even studio lighting, isolated on plain solid neutral "
        "gray background, no text."
    )


def build_workbook() -> Workbook:
    wb = Workbook()

    # ------------------------------------------------------------------
    # Sheet 1: 00_Overview_Pipeline
    # ------------------------------------------------------------------
    ws0 = wb.active
    ws0.title = "00_Overview_Pipeline"
    ws0.append(["Section", "Key", "Specification / Rule", "Owner / Tool"])

    overview_rows = [
        (
            "Worldview",
            "Gymnimals (짐니멀)",
            "Gym + Animals: 헬스장 다니는 근육 동물들. 8세 초등학생도 덤벨·벤치프레스·운동 소품만으로 즉시 이해하는 직관적 컨셉.",
            "SSOT (GDD.md)",
        ),
        (
            "Core Lore",
            "거만한 꼬리 & 정화",
            "동물들이 덤벨을 발견하고 헬스를 하며 강한 근육을 얻은 뒤, 근육만 숭배하며 거만해졌다. 거만한 마음만큼 꼬리가 커졌다 -> 보스의 꼬리를 꺾어 쓰러뜨리면 꼬리가 사라지며 거만한 마음이 사라지고, 각자의 삶에 적합한 조화로운 근육을 추구하는 대화 가능한 1F 헬스 파트너로 영입된다.",
            "SSOT (GDD.md)",
        ),
        (
            "Core Motifs",
            "덤벨 & 단백질 파우더",
            "게임 전반의 핵심 상징 소재는 '덤벨(Dumbbell)'과 '단백질 파우더(Protein Powder)'. 배너, 아이콘, 버프 제단, 보스방 장식, 소모품/보상 2D 아트에 일관 적용.",
            "Codex (GPT-6.3 Astra) / Antigravity",
        ),
        (
            "Terrain Rule",
            "평평한 걸음면 + 3갈래 연결 토폴로지",
            "로비·튜토리얼·B1F~B15F 전부 평평한 걸음면(WALK_SURFACE_Y = originY) 유지. 튜토리얼 제외 B1F~B15F는 모두 하단 중앙 단일 시작지점(Start Plaza)에서 출발해 보스 아레나의 남·서·동 3개 문으로 100% 연결되는 길이 차등 3갈래(중앙 최단 직행 -> 남문 / 좌측 장거리 엘리트 우회로 -> 서문 / 우측 장거리 버프 제단 우회로 -> 동문) 구조를 엄수 (참조: docs/references/dungeon_layout_topology.png, dungeon_3lane_flow.jpg).",
            "LegoTerrainRules / Studio",
        ),
        (
            "Boss Pipeline",
            "Tripo3D(무꼬리) + Studio 꼬리 부착",
            "1) 검증된 A-Pose 프롬프트로 Front/Right/Back 3면 2D 렌더 생성(무기 X, 꼬리 X, 워터타이트). 2) Tripo3D에서 꼬리 없이 모델링 -> ServerStorage.Prefabs.StageX/Boss 포맷. 3) Roblox Studio에서 파괴 가능한 Tail을 Hips 본에 RigidConstraint로 별도 부착.",
            "Codex (2D) -> Tripo3D -> Studio MCP",
        ),
        (
            "Field Mob Pipeline",
            "던전별 공용 맨머리 Tripo 1종(총 15개) + Normal1~3 Studio 액세서리·색상 변주",
            "일반몹(Normal1~3)은 RigWrap R15(Humanoid-less) 몸통 생성 -> Head.Transparency=1 숨김 후 던전당 1종의 장식 없는 순수 맨머리 MeshPart(Head_StageN_<Animal>_Bare, 총 15개)를 Tripo3D+Blender MCP로 제작해 Normal1~3가 공유 부착(WeldConstraint). 3종 차별화는 (1) 585x559 Classic Clothing(Shirts/Pants), (2) Studio MCP 무기, (3) Studio MCP 간단 액세서리(Normal1 맨머리 / Normal2 헤어밴드·고글·스카프 / Normal3 투구장식·왕관·어깨갑주), (4) 머리·피부 틴트 및 체형 스케일(1.00x / 1.08x / 1.15x)로 구현. ServerStorage.Prefabs.Stage1/Normal1 포맷 엄수.",
            "Codex (2D) + Tripo3D (15 Bare Heads) + RigWrap + Studio MCP",
        ),
        (
            "3D Env Pipeline",
            "Blender MCP 전용 (개발자 수작업 0)",
            "개발자는 Blender를 직접 조작하지 않음. 1) 모듈러 다리/벽/산맥 링 및 Tripo .glb 자동 정규화(피벗/스케일/폴리곤)는 Blender MCP로만 처리. 2) 히어로 프롭(게이트/제단/기념비/상징 식생)은 2D 시안 -> Tripo3D -> Blender MCP 정규화.",
            "Codex (GPT-6.3 Astra) + Blender MCP + Tripo3D",
        ),
        (
            "Reference Files",
            "docs/references/*",
            "env_style_reference.jpg (배경시안.png), dungeon_layout_topology.png (대략적던전지형.png), dungeon_3lane_flow.jpg (던전3갈래길구성.png), buff_chick_tutorial_boss.jpg (근육병아리.png), stage1_boss_front/right/back.jpg, stage1_mob1_shirts/pants_585x559.png",
            "Antigravity / Codex 공용 참조",
        ),
        (
            "AI Role Split",
            "Antigravity + Codex + Cursor",
            "Antigravity: 기획/SSOT/오케스트레이션/리뷰. Codex (GPT-6.3 Astra): 2D 이미지·585x559 의상·배경 시안·3D Blender MCP·라이팅/비주얼 폴리싱 적극 활용. Cursor: 티켓 기반 Luau 구현 및 검증.",
            "AGENTS.md",
        ),
    ]
    for r in overview_rows:
        ws0.append(list(r))
    style_sheet(ws0, [18, 26, 86, 32])

    # ------------------------------------------------------------------
    # Sheet 2: 01_Stage_Lineup
    # ------------------------------------------------------------------
    ws1 = wb.create_sheet("01_Stage_Lineup")
    ws1.append(
        [
            "StageId",
            "FloorNum",
            "BiomeId",
            "LightingTier",
            "AnimalSpecies",
            "BossName_KO",
            "Mob1_Light",
            "Mob2_Bruiser",
            "Mob3_Heavy",
            "LayoutVariant",
            "ArenaShape",
            "BridgeStyle",
            "FloorMatVariant",
            "WaterMatVariant",
            "FloorHex",
            "AccentHex",
            "PrefabFolder",
            "Status",
        ]
    )

    stages = [
        ("Lobby", 0, "Lobby", "BrightDay", "All Gymnimals", "-", "-", "-", "-", "Radial12Plots", "CentralPlaza", "StoneArchBridge", "WH_GrassStuds", "WH_CartoonWater", "#49BA4E", "#D6C5A3", "Workspace/WildHunterLobbyMap", "REF_READY"),
        ("Tutorial", 0, "TutorialRing", "SunnyMorning", "병아리 (Chick)", "근육 병아리 (Buff Chick)", "-", "-", "-", "TutorialArena", "Circle", "None", "WH_GrassStuds", "WH_CartoonWater", "#56C65A", "#E3C37A", "ServerStorage.Prefabs.Tutorial", "CONCEPT_READY"),
        ("Stage1", 1, "ForestCavern", "Tier1_Bright", "토끼 (Rabbit)", "광폭 덤벨 토끼", "초원 토끼 정찰병", "당근 몽둥이 토끼", "가죽 방패 토끼", "Classic", "Circle", "TimberBridge", "WH_ForestGrass", "WH_ClearRiver", "#49BA4E", "#C79B68", "ServerStorage.Prefabs.Stage1", "PILOT_IN_PROGRESS"),
        ("Stage2", 2, "ForestCavern", "Tier2_Golden", "여우 (Fox)", "민첩 캣타워 여우", "숲 여우 단검병", "로프 휩 여우", "대나무 창 여우", "NarrowCenter", "Circle", "BambooBridge", "WH_ForestGrass", "WH_ClearRiver", "#45B24C", "#C2925E", "ServerStorage.Prefabs.Stage2", "TODO"),
        ("Stage3", 3, "ForestCavern", "Tier3_Dusk", "늑대 (Wolf)", "바벨 송곳니 늑대", "회색 늑대 추격병", "원목 해머 늑대", "철갑 늑대 수호병", "WideCenter", "Octagon", "MossStoneBridge", "WH_DeepForest", "WH_ClearRiver", "#3A9E47", "#B08256", "ServerStorage.Prefabs.Stage3", "TODO"),
        ("Stage4", 4, "MossyMire", "Tier1_Mist", "멧돼지 (Boar)", "진흙 바벨 멧돼지", "늪 멧돼지 돌격병", "엄니 도끼 멧돼지", "통나무 방패 멧돼지", "TwinBridge", "Circle", "RottedPlankBridge", "WH_MireMoss", "WH_SwampWater", "#3E9958", "#8F7A54", "ServerStorage.Prefabs.Stage4", "TODO"),
        ("Stage5", 5, "MossyMire", "Tier2_Fog", "악어 (Crocodile)", "수중 신전 악어", "습지 악어 척후병", "석재 곤봉 악어", "비늘 방패 악어", "SteppingIsles", "SquareCourt", "SunkenStoneBridge", "WH_MireMoss", "WH_SwampWater", "#348850", "#7D6B4A", "ServerStorage.Prefabs.Stage5", "TODO"),
        ("Stage6", 6, "MossyMire", "Tier3_Deep", "고릴라 (Gorilla)", "정글 돌덤벨 고릴라", "덩굴 고릴라 투사", "돌바벨 고릴라", "고대 유적 고릴라", "RingSanctuary", "Octagon", "VineStoneBridge", "WH_JungleRuins", "WH_SwampWater", "#2D7849", "#756548", "ServerStorage.Prefabs.Stage6", "TODO"),
        ("Stage7", 7, "SunlitCanyon", "Tier1_Noon", "황소 (Bull)", "투우 협곡 황소", "사막 황소 창병", "붉은 망토 황소", "사암 대검 황소", "ZigZagCauseway", "Circle", "RopeCanyonBridge", "WH_CanyonSand", "WH_OasisWater", "#D9B468", "#B87A4B", "ServerStorage.Prefabs.Stage7", "TODO"),
        ("Stage8", 8, "SunlitCanyon", "Tier2_Sunset", "호랑이 (Tiger)", "태양 사원 호랑이", "협곡 호랑이 권투사", "쌍덤벨 호랑이", "금빛 갑옷 호랑이", "SunkenCourtyard", "SquareCourt", "SandstoneArchBridge", "WH_CanyonSand", "WH_OasisWater", "#CF9F58", "#AE6E40", "ServerStorage.Prefabs.Stage8", "TODO"),
        ("Stage9", 9, "SunlitCanyon", "Tier3_Crimson", "사자 (Lion)", "황금 콜로세움 사자왕", "태양 사자 검투사", "황금 철퇴 사자", "왕실 근위 사자", "TwinBridge", "Octagon", "GoldenColosseumBridge", "WH_GoldSandstone", "WH_OasisWater", "#C79248", "#A66335", "ServerStorage.Prefabs.Stage9", "TODO"),
        ("Stage10", 10, "VolcanicDepths", "Tier1_Ember", "용암 코뿔소 (Rhino)", "흑요석 용광로 코뿔소", "재 코뿔소 척후병", "강철 해머 코뿔소", "용암 방패 코뿔소", "PinchedGate", "Octagon", "IronChainBridge", "WH_BasaltTile", "WH_MoltenLava", "#4A4348", "#6E5852", "ServerStorage.Prefabs.Stage10", "TODO"),
        ("Stage11", 11, "VolcanicDepths", "Tier2_Forge", "불꽃 곰 (Inferno Bear)", "대장간 벤치 불꽃곰", "화염 곰 투사", "모루 철퇴 곰", "흑요석 중갑 곰", "ZigZagCauseway", "SquareCourt", "ObsidianForgeBridge", "WH_BasaltTile", "WH_MoltenLava", "#423B40", "#684F4A", "ServerStorage.Prefabs.Stage11", "TODO"),
        ("Stage12", 12, "VolcanicDepths", "Tier3_Inferno", "화염 드래곤 (Dragon)", "화구 제단 화염드래곤", "용인 화염 정찰병", "용암 대검 용인", "흑요석 용인 수호자", "RingSanctuary", "Circle", "BoneChainBridge", "WH_VolcanicCracks", "WH_MoltenLava", "#3A3238", "#784838", "ServerStorage.Prefabs.Stage12", "TODO"),
        ("Stage13", 13, "FrostAbyss", "Tier1_Crisp", "북극곰 (Polar Bear)", "빙판 덤벨 북극곰", "설원 북극곰 척후병", "얼음 아령 북극곰", "빙벽 방패 북극곰", "SteppingIsles", "Circle", "IcePlankBridge", "WH_SnowStuds", "WH_GlacierIce", "#DCE8F5", "#9EC2E0", "ServerStorage.Prefabs.Stage13", "TODO"),
        ("Stage14", 14, "FrostAbyss", "Tier2_Aurora", "빙하 매머드 (Mammoth)", "상아 성채 매머드", "서리 매머드 투사", "빙하 철퇴 매머드", "상아 중갑 매머드", "SunkenCourtyard", "SquareCourt", "CrystalArchBridge", "WH_SnowStuds", "WH_GlacierIce", "#D0E0F2", "#8FB5D8", "ServerStorage.Prefabs.Stage14", "TODO"),
        ("Stage15", 15, "FrostAbyss", "Tier3_Blizzard", "포메라니안 (Pomeranian)", "최강 귀염둥이 포메라니안", "솜털 포메 호위병", "황금 덤벨 포메 투사", "프로틴 기사 포메", "PinchedGate", "Octagon", "RoyalCrystalBridge", "WH_RoyalIceTile", "WH_GlacierIce", "#E6F0FA", "#B8D4F0", "ServerStorage.Prefabs.Stage15", "TODO"),
    ]
    for r in stages:
        ws1.append(list(r))
    style_sheet(ws1, [10, 9, 15, 14, 18, 24, 18, 18, 18, 16, 13, 21, 18, 17, 11, 11, 28, 18], status_col_idx=18)

    # ------------------------------------------------------------------
    # Sheet 3: 02_Boss_Monsters
    # ------------------------------------------------------------------
    ws2 = wb.create_sheet("02_Boss_Monsters")
    ws2.append(
        [
            "StageId",
            "MonsterId",
            "BossName_KO",
            "BossName_EN",
            "PrefabPath",
            "Silhouette_Concept",
            "Tripo_Front_Prompt_EN (No Tail / Watertight A-Pose)",
            "Right_Back_Turnaround_Rule",
            "Studio_Attached_Tail_Spec",
            "Gym_Idle_Prop",
            "Recommended_AI",
            "Reference_File",
            "Status",
        ]
    )

    turnaround_rule = (
        "Use Front render as exact identity reference to generate matching orthographic Right-side and Back views "
        "on identical plain neutral gray background (no tail, no weapon, symmetrical A-pose) -> feed 3 views into Tripo3D."
    )

    bosses = [
        (
            "Tutorial",
            100,
            "근육 병아리",
            "Buff Chick",
            "ServerStorage.Prefabs.Tutorial/Boss",
            "작은 진지한 병아리 머리 + 500kg 초대형 노란 근육 상체 + 깨진 달걀껍질 반바지 + 얇은 병아리 다리(Skipped Leg Day). 고HP/저공격 튜토리얼 전용.",
            boss_prompt(
                "yellow baby chick",
                "bright golden yellow smooth feathered muscular upper body with tiny cute serious chick head, small orange beak, tiny vestigial wings sculpted flat on upper back",
                "a cracked white eggshell bottom shaped like tight warrior shorts",
                "comical buff bodybuilder proportions: tiny cute chick head on a gigantic 500kg broad muscular chest and massive thick arms, comical skinny orange bird legs and feet (skipped leg day)",
            ),
            turnaround_rule,
            "Stubby golden yellow fluffy pride-tail puff attached via RigidConstraint to Hips bone in Studio (breakable in tutorial finale).",
            "Dual Heavy Dumbbells (Dumbbell Curl)",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "docs/references/buff_chick_tutorial_boss.jpg",
            "CONCEPT_READY",
        ),
        (
            "Stage1",
            101,
            "광폭 덤벨 토끼",
            "Frenzied Iron Rabbit",
            "ServerStorage.Prefabs.Stage1/Boss",
            "회색 털 거대 근육 토끼 + 부족 문양 + 가죽 반바지 + 두꺼운 쫑긋 귀 (확정 레퍼런스).",
            "Single front-view full-body 3D character render of a massive muscular rabbit boss monster with gorilla-like body proportions: huge broad chest, heavy thick trapezius shoulders, very long thick muscular arms reaching down to the knees, short sturdy legs, fierce determined rabbit face with thick upright ears. Seamless watertight body design: bare gray fur muscular upper body with painted tribal markings instead of armor or vest, wearing simple tight-fitting dark leather warrior shorts, smooth continuous skin across shoulders and armpits with zero overlapping straps, no loose clothing, no cape, no weapon, no tail. Strictly upright symmetrical A-pose, spine straight, arms held wide away from torso at 45 degrees, legs spaced wide apart, strictly front-facing orthographic view, single character centered. Stylized PBR game character art style, flat even studio lighting with no harsh shadows, isolated on a plain solid neutral gray background, no ground shadow, no text, no multiple views.",
            turnaround_rule,
            "Oversized fluffy gray-white cotton pride tail attached in Studio to Hips via RigidConstraint (breakable).",
            "Dual Gym Dumbbells (Curl)",
            "DONE (Ref Locked)",
            "docs/references/stage1_boss_front.jpg (+right/back)",
            "DONE_2D_READY",
        ),
        (
            "Stage2",
            102,
            "민첩 캣타워 여우",
            "Crimson Striker Fox",
            "ServerStorage.Prefabs.Stage2/Boss",
            "붉은 주황 털 근육 여우 + 흰 가슴털 + 붉은 부족 문양 + 닌자풍 가죽 쇼츠.",
            boss_prompt(
                "red fox",
                "vibrant orange-red and cream-white fur muscular upper body with sleek fierce fox face, sharp upright pointed ears, painted crimson-gold tribal gym markings",
                "simple tight-fitting dark indigo leather athletic warrior shorts with subtle rope belt",
            ),
            turnaround_rule,
            "Oversized bushy red-and-white tipped fox pride tail attached in Studio.",
            "Bench Press",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage3",
            103,
            "바벨 송곳니 늑대",
            "Timberfang Alpha Wolf",
            "ServerStorage.Prefabs.Stage3/Boss",
            "은회색·남색 털 거대 늑대 + 굵은 목 갈기 + 룬 문신 + 다크 브라운 전사 쇼츠.",
            boss_prompt(
                "timber wolf",
                "thick silver-slate fur muscular upper body with fierce wolf snout, sculpted ruff around neck, painted pale blue tribal fang markings",
                "simple tight-fitting dark charcoal leather warrior shorts with iron buckle",
            ),
            turnaround_rule,
            "Huge shaggy silver-black wolf pride tail attached in Studio.",
            "Dual Heavy Dumbbells",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage4",
            104,
            "진흙 바벨 멧돼지",
            "MireTusk War Boar",
            "ServerStorage.Prefabs.Stage4/Boss",
            "갈색 강모 거대 멧돼지 + 위로 솟은 하얀 엄니 + 이끼 워페인트 + 두꺼운 팔.",
            boss_prompt(
                "wild boar",
                "bristled dark brown fur muscular upper body with fierce boar face, thick curved ivory tusks, painted moss-green tribal markings",
                "simple tight-fitting mud-stained leather wrestler shorts",
            ),
            turnaround_rule,
            "Thick braided bristly boar pride tail with bone ring attached in Studio.",
            "Bench Press",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage5",
            105,
            "수중 신전 악어",
            "Sunken Jaw Crocodile",
            "ServerStorage.Prefabs.Stage5/Boss",
            "에메랄드 비늘 근육 악어 + 단단한 턱 + 황금 룬 페인팅 + 늪지 전사 반바지.",
            boss_prompt(
                "swamp crocodile",
                "deep emerald-green scaly muscular upper body with pale yellow belly plates, powerful crocodile snout, painted ancient teal-gold tribal markings",
                "simple tight-fitting weathered bronze-trimmed leather warrior shorts",
            ),
            turnaround_rule,
            "Massive ridged emerald crocodile pride tail attached in Studio (signature tail break).",
            "Dual Stone Dumbbells",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage6",
            106,
            "정글 돌덤벨 고릴라",
            "Silverback Ruin Gorilla",
            "ServerStorage.Prefabs.Stage6/Boss",
            "압도적 상체 실버백 고릴라 + 에메랄드 부족 문양 + 석조 아대.",
            boss_prompt(
                "silverback gorilla",
                "jet-black and silver-backed fur massive muscular upper body with stoic powerful gorilla face, painted bright jade-green tribal markings on chest and shoulders",
                "simple tight-fitting dark vine-stitched leather warrior shorts",
            ),
            turnaround_rule,
            "Oversized mystical glowing-vine pride tail (manifested from arrogance) attached in Studio.",
            "Bench Press",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage7",
            107,
            "투우 협곡 황소",
            "Canyonhorn Matador Bull",
            "ServerStorage.Prefabs.Stage7/Boss",
            "적갈색 근육 황소 + 굵은 곡선 뿔 + 코걸이 + 붉은 투우사 벨트 쇼츠.",
            boss_prompt(
                "minotaur bull",
                "reddish-brown fur massive muscular upper body with fierce bull head, thick curved ivory horns, gold nose ring, painted sun-ochre tribal markings",
                "simple tight-fitting crimson-and-brown leather warrior shorts with gold belt buckle",
            ),
            turnaround_rule,
            "Long muscular tufted bull pride tail with brass ring attached in Studio.",
            "Dual Iron Dumbbells",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage8",
            108,
            "태양 사원 호랑이",
            "Sunstripe Brawler Tiger",
            "ServerStorage.Prefabs.Stage8/Boss",
            "선명한 주황·검정 줄무늬 근육 호랑이 + 황금 손목 붕대 + 무투가 쇼츠.",
            boss_prompt(
                "Bengal tiger",
                "bright golden-orange fur with crisp black tiger stripes across massive muscular upper body, fierce determined tiger face, painted gold sun-rune accents",
                "simple tight-fitting deep red and gold-trimmed martial arts warrior shorts",
            ),
            turnaround_rule,
            "Long thick orange-and-black striped tiger pride tail attached in Studio.",
            "Bench Press",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage9",
            109,
            "황금 콜로세움 사자왕",
            "Colosseum Champion Lion",
            "ServerStorage.Prefabs.Stage9/Boss",
            "황금 갈기 근육 사자왕 + 챔피언 벨트 쇼츠 + 콜로세움 왕관 문양.",
            boss_prompt(
                "golden lion",
                "warm golden-tan fur massive muscular upper body with proud thick sculpted bronze-gold lion mane framing face, painted royal gold tribal markings",
                "simple tight-fitting royal crimson leather gladiator shorts with championship gold belt buckle",
            ),
            turnaround_rule,
            "Long royal golden lion pride tail with huge fluffy amber tuft attached in Studio.",
            "Dual Golden Dumbbells",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage10",
            110,
            "흑요석 용광로 코뿔소",
            "Obsidian Forge Rhino",
            "ServerStorage.Prefabs.Stage10/Boss",
            "화산암 피부 근육 코뿔소 + 불타는 주황 균열 + 거대 코뿔.",
            boss_prompt(
                "volcanic rhinoceros",
                "dark charcoal-slate armored rhino hide muscular upper body with glowing molten amber rune cracks painted across chest and arms, large curved horn on snout",
                "simple tight-fitting forged black iron-studded leather warrior shorts",
            ),
            turnaround_rule,
            "Thick basalt-plated ember-tipped rhino pride tail attached in Studio.",
            "Bench Press",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage11",
            111,
            "대장간 벤치 불꽃곰",
            "Inferno Anvil Bear",
            "ServerStorage.Prefabs.Stage11/Boss",
            "흑갈색 털 + 불꽃 문신 거대 그리즐리 곰 + 대장간 가죽 앞치마풍 쇼츠.",
            boss_prompt(
                "grizzly bear",
                "deep scorched-brown fur massive muscular upper body with fierce roaring-ready bear face, glowing orange-red forge flame tribal markings painted on shoulders and chest",
                "simple tight-fitting blackened blacksmith leather warrior shorts with heavy iron belt",
            ),
            turnaround_rule,
            "Oversized smoldering ember-glow bear pride tail attached in Studio.",
            "Dual Magma Dumbbells",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage12",
            112,
            "화구 제단 화염드래곤",
            "Caldera Muscle Dragon",
            "ServerStorage.Prefabs.Stage12/Boss",
            "적흑 비늘 근육 드래곤(날개 없음/이족보행 보디빌더) + 용암 가슴판 + 쌍뿔.",
            boss_prompt(
                "wingless volcanic dragon-kin",
                "crimson-and-obsidian scaly massive muscular upper body, fierce horned dragon head, glowing magma chest ridges, zero wings so shoulders stay clean",
                "simple tight-fitting obsidian-trimmed dark leather warrior shorts",
            ),
            turnaround_rule,
            "Massive spiked volcanic dragon pride tail with molten tip attached in Studio.",
            "Bench Press",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage13",
            113,
            "빙판 덤벨 북극곰",
            "Glacier Curl Polar Bear",
            "ServerStorage.Prefabs.Stage13/Boss",
            "순백 털 거대 북극곰 + 하늘빛 빙하 부족 문양 + 두꺼운 팔뚝.",
            boss_prompt(
                "polar bear",
                "pure snowy-white thick fur massive muscular upper body with fierce determined polar bear face, painted icy-cyan frost tribal markings on chest and shoulders",
                "simple tight-fitting frost-blue fur-trimmed leather warrior shorts",
            ),
            turnaround_rule,
            "Oversized frosty white snowball pride tail with ice crystals attached in Studio.",
            "Dual Ice Dumbbells",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage14",
            114,
            "상아 성채 매머드",
            "Ivory Citadel Mammoth",
            "ServerStorage.Prefabs.Stage14/Boss",
            "갈색·서리 털 거대 매머드 + 곡선 빙하 상아 + 굵은 코 + 서리 룬.",
            boss_prompt(
                "woolly mammoth",
                "shaggy frost-dusted chestnut fur massive muscular upper body with bold mammoth head, compact symmetrical curved ivory tusks and short coiled trunk, painted ice-blue rune markings",
                "simple tight-fitting deep navy winter leather warrior shorts with silver buckle",
            ),
            turnaround_rule,
            "Thick frost-braided mammoth pride tail with icy tuft attached in Studio.",
            "Bench Press",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg",
            "TODO",
        ),
        (
            "Stage15",
            115,
            "최강 귀염둥이 포메라니안",
            "Supreme Cute Pomeranian",
            "ServerStorage.Prefabs.Stage15/Boss",
            "최종 보스 갭모에! 세상에서 제일 귀여운 크림/오렌지 솜털 포메라니안 얼굴과 작은 귀 + 압도적 황금 챔피언 근육 바디 + 왕실 챔피언 벨트 쇼츠.",
            boss_prompt(
                "adorable cream-and-apricot fluffy Pomeranian dog",
                "irresistibly cute tiny round Pomeranian puppy face with big sparkling dark eyes, tiny button nose, sweet confident expression and small fluffy triangular ears perched on a hilariously gigantic ultra-ripped golden-cream fluffy muscular bodybuilder upper body with subtle royal gold dumbbell emblem paint",
                "simple tight-fitting royal blue and gold championship leather shorts with golden dumbbell belt buckle",
                "gap-moe supreme boss proportions: super cute small fluffy Pomeranian head on an overwhelmingly broad muscular bodybuilder chest, thick sculpted trapezius shoulders, powerful long muscular arms, sturdy legs",
            ),
            turnaround_rule,
            "Enormous hyper-fluffy golden-cream Pomeranian cloud pride tail with glowing crown aura attached in Studio (final ultimate tail break!).",
            "Dual Royal Golden Dumbbells",
            "Codex (GPT-6.3 Astra) -> Tripo3D",
            "Ref: stage1_boss_front.jpg + buff_chick_tutorial_boss.jpg",
            "TODO",
        ),
    ]
    for r in bosses:
        ws2.append(list(r))
    style_sheet(ws2, [10, 10, 22, 24, 30, 36, 72, 34, 34, 24, 24, 28, 16], status_col_idx=13)

    # ------------------------------------------------------------------
    # Sheet 4: 03_Field_Mobs (15 stages x 3 mobs = 45 rows; 15 shared bare Tripo heads)
    # ------------------------------------------------------------------
    ws3 = wb.create_sheet("03_Field_Mobs")
    ws3.append(
        [
            "StageId",
            "Slot",
            "PrefabPath",
            "MobName_KO",
            "MobName_EN",
            "Shared_Head_AssetId (15 Total)",
            "Shared_Bare_Head_Prompt_EN (1 per Stage — NO Accessories)",
            "Studio_Accessory_And_Tint_Spec (Normal1~3 Variation)",
            "Shirt_585x559_Prompt_EN",
            "Pants_585x559_Prompt_EN",
            "Studio_MCP_Weapon_Spec",
            "Recommended_AI",
            "Status",
        ]
    )

    mob_specs = [
        (
            "Stage1",
            "Rabbit",
            "Forest Rabbit",
            "warm chestnut brown fur, cream cheeks and muzzle, soft peach inner ears",
            "warm brown leather, cream fur trim, moss green cloth",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base chestnut) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #E8D5C4 (darker earthy brown) | Studio Accessory: Moss-green gym sweatband around forehead",
                "Scale 1.15x | Head Tint: #C8B4A0 (rugged deep brown) | Studio Accessory: Open-face wood-and-iron brow guard + fur-trimmed shoulder pads",
            ],
            [
                ("초원 토끼 정찰병", "Meadow Rabbit Scout", "brown leather hunter vest with bone necklace, fur collar, white rabbit-skull emblem on chest, laced wrist wraps", "moss green patched trousers with bone belt buckle, small pouch, brown fur-cuffed moccasin boots", "Mini Wooden Club Dumbbell (1H light club)", "DONE_REF_READY"),
                ("당근 몽둥이 토끼", "Carrot-Club Rabbit", "olive leather gym tunic with white dumbbell stripe, fur shoulder trim, woven leather bracers", "tan leather hunter shorts with rope belt, knee wraps, sturdy dark brown boots", "Giant Carved Carrot-Shaped Dumbbell Club", "TODO"),
                ("가죽 방패 토끼", "Pelt-Guard Rabbit", "reinforced layered brown hide cuirass with white tribal X-straps and stitched fur hem", "heavy dark bark-brown leather greaves with fur trim and strapped metal knee plates", "Round Timber Weight-Plate Buckler + Short Hammer", "TODO"),
            ],
        ),
        (
            "Stage2",
            "Fox",
            "Forest Fox",
            "vibrant russet-orange fur, crisp cream cheeks and muzzle, dark ear tips",
            "crimson cloth, dark indigo leather, cream fur",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base russet) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #E6C9C0 (deeper crimson-russet) | Studio Accessory: Crimson knotted ninja headband + neck scarf",
                "Scale 1.15x | Head Tint: #D2B8B8 (shadow-fox tone) | Studio Accessory: Lacquered red samurai brow crest + angled shoulder plates",
            ],
            [
                ("숲 여우 단검병", "Bamboo Fox Runner", "sleek crimson-and-indigo sleeveless athletic wrap with subtle gold fox crest and arm wraps", "dark indigo agile pants with red sash belt, kunai pouch, light wrapped boots", "Twin Mini Iron Grip-Daggers", "TODO"),
                ("로프 휩 여우", "Rope-Gym Fox", "forest-green and crimson martial vest with braided rope trim and bamboo bead collar", "charcoal fitted trousers with woven rope belt and red shin wraps", "Battle-Rope Weighted Baton", "TODO"),
                ("대나무 창 여우", "Bamboo-Spear Fox", "layered lacquered red leather chestplate with cream fur collar and golden dumbbell badge", "armored indigo shin-guard pants with bronze knee caps and laced sandals", "Weighted Bamboo Barbell Spear", "TODO"),
            ],
        ),
        (
            "Stage3",
            "Wolf",
            "Timber Wolf",
            "cool slate-gray fur, pale silver cheeks and brow accents, sturdy pointed ears",
            "slate gray, navy leather, silver studs",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base slate-gray) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #CBD5E1 (frost-ash gray) | Studio Accessory: Dark navy leather brow strap with silver fang stud",
                "Scale 1.15x | Head Tint: #94A3B8 (alpha dark-iron gray) | Studio Accessory: Riveted steel half-helm crest + spiked steel shoulder pads",
            ],
            [
                ("회색 늑대 추격병", "Gray Wolf Striker", "slate-gray fur-lined scout jerkin with silver fang clasp and strapped bracers", "dark navy leather trousers with silver-buckled belt and clawed leather boots", "Iron Knuckle-Dumbbell Claws", "TODO"),
                ("원목 해머 늑대", "Log-Hammer Wolf", "heavy charcoal leather sleeveless vest with cyan wolf-fang tribal war paint and thick cuffs", "weathered gray-brown hide trousers with chained waist belt and reinforced boots", "Heavy Timber Log-Barbell Hammer", "TODO"),
                ("철갑 늑대 수호병", "Iron-Pack Wolf Guard", "steel-riveted dark navy breastplate over gray fur tunic with dumbbell crest", "plated slate-iron greaves over dark trousers with heavy fur-trimmed steel boots", "Twin-Plate Iron Dumbbell Greataxe", "TODO"),
            ],
        ),
        (
            "Stage4",
            "Boar",
            "Swamp Boar",
            "rugged dark chestnut bristled fur, warm tan snout, compact upturned ivory tusks",
            "mud brown, mossy green, bone white",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base boar brown) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #D8CBB8 (mud-moss brown) | Studio Accessory: Braided rope sweatband + bone tusk-ring accent",
                "Scale 1.15x | Head Tint: #B8A898 (deep mire charcoal-brown) | Studio Accessory: Iron-banded bark war-visor + heavy bark shoulder guards",
            ],
            [
                ("늪 멧돼지 돌격병", "Mire Boar Charger", "mud-stained brown hide vest with moss patches and tusk-tooth collar", "swamp-olive patched shorts with bone buckle and muddy leather boots", "Spiked Tusk Kettlebell Mace", "TODO"),
                ("엄니 도끼 멧돼지", "Tusk-Axe Boar", "rugged mossy-brown wrestler harness with rope straps and ivory tusk emblem", "thick muddy hide trousers with twin-tusk belt and bark shin wraps", "Double-Headed Bone Weight Axe", "TODO"),
                ("통나무 방패 멧돼지", "Log-Wall Boar", "bark-plated heavy brown vest with iron rivets and moss-green shoulder trim", "heavy swamp-iron kneepads over muddy hide pants and stout iron-toed boots", "Thick Mossy Log-Slab Mace", "TODO"),
            ],
        ),
        (
            "Stage5",
            "Crocodile",
            "Swamp Crocodile",
            "emerald-green stylized scales, pale cream jaw underside, bold amber reptilian eyes",
            "emerald green, ancient bronze, swamp teal",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base emerald) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #B8E0D2 (deep swamp teal) | Studio Accessory: Weathered bronze temple circlet on brow",
                "Scale 1.15x | Head Tint: #8CC4B4 (ancient jade-scale) | Studio Accessory: Carved jade-and-bronze temple crown + stone shoulder slabs",
            ],
            [
                ("습지 악어 척후병", "Marsh Croc Scout", "ancient bronze-trimmed teal wrap tunic with water-lily tribal patterns", "dark swampy-teal scaled leg wraps with bronze belt and webbed sandals", "Carved Stone Tooth Club", "TODO"),
                ("석재 곤봉 악어", "Ruin-Club Croc", "weathered emerald temple-guard vest with gold rune trim and stone wrist cuffs", "teal-brown ancient ruin cloth pants with golden croc-jaw belt buckle", "Mossy Temple Pillar Dumbbell", "TODO"),
                ("비늘 방패 악어", "Scale-Guard Croc", "heavy bronze-and-jade scale armor vest with glowing teal rune chest seal", "armored jade-bronze greaves over dark swamp trousers and strapped boots", "Heavy Sunken-Stone Anchor Hammer", "TODO"),
            ],
        ),
        (
            "Stage6",
            "Gorilla",
            "Jungle Gorilla",
            "charcoal-black sculpted fur, warm dark-gray face skin, heavy determined brow ridge",
            "deep jungle green, charcoal, stone gray, jade",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base charcoal) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #D6DFD8 (silver-moss sheen) | Studio Accessory: Woven jungle-vine gym headband with jade bead",
                "Scale 1.15x | Head Tint: #BAC8BE (ancient silverback tone) | Studio Accessory: Carved stone totem brow-plate + glowing jade shoulder blocks",
            ],
            [
                ("덩굴 고릴라 투사", "Vine Gorilla Brawler", "charcoal sleeveless gym tank with woven green vine bands and stone amulet", "dark jungle-green athletic pants with vine-woven belt and bare-toe wraps", "Boulder-On-Stick Stone Club", "TODO"),
                ("돌바벨 고릴라", "Stone-Bar Gorilla", "jade-painted dark leather chest strap tunic with heavy stone-bead cuffs", "charcoal heavy hide trousers with jade stone buckle and thick rope shin guards", "Stone-Wheel Barbell Hammer", "TODO"),
                ("고대 유적 고릴라", "Ruin-Totem Gorilla", "carved temple-stone pauldrons texture on dark hide vest with glowing jade emblem", "moss-rimmed stone-plated greaves over charcoal pants and heavy sandals", "Massive Carved Jungle Pillar Club", "TODO"),
            ],
        ),
        (
            "Stage7",
            "Bull",
            "Canyon Bull",
            "warm reddish-brown fur, tan muzzle, sturdy symmetrical curved ivory horns",
            "terracotta red, sand tan, gold brass",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base terracotta-brown) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #E8C4B4 (sun-baked crimson-brown) | Studio Accessory: Crimson matador headband + brass nose ring",
                "Scale 1.15x | Head Tint: #C8A292 (dark canyon bronze-brown) | Studio Accessory: Brass-plated horned brow guard + sandstone-and-brass pauldrons",
            ],
            [
                ("사막 황소 창병", "Canyon Bull Lancer", "terracotta-red desert tunic with brass studs and sand-colored cloth cuffs", "warm tan sandstone-dusted trousers with crimson sash and laced desert boots", "Canyon Horn-Tipped Barbell Lance", "TODO"),
                ("붉은 망토 황소", "Matador Bull Brawler", "ornate crimson-and-gold trimmed sleeveless bullfighter gym vest", "fitted dark brown leather trousers with golden horn belt buckle and red shin wraps", "Red-Banner Iron Kettlebell Flail", "TODO"),
                ("사암 대검 황소", "Sandstone-Blade Bull", "heavy brass-plated terracotta cuirass with carved bull-horn chest emblem", "sandstone-colored armored greaves with brass kneepads and heavy desert boots", "Chiseled Sandstone Plate Greatsword", "TODO"),
            ],
        ),
        (
            "Stage8",
            "Tiger",
            "Sun Tiger",
            "bright golden-orange fur, crisp black forehead and cheek stripes, white chin",
            "bright orange, black stripe, temple gold",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base sun-orange) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #FFE0B8 (golden-flame tint) | Studio Accessory: Red-and-gold martial arts headband with trailing ties",
                "Scale 1.15x | Head Tint: #E8C090 (burnished temple-gold tint) | Studio Accessory: Sun-crest golden warrior visor + gilded shoulder plates",
            ],
            [
                ("협곡 호랑이 권투사", "Canyon Tiger Boxer", "sleeveless temple-gold martial gi with crimson sash and taped boxing forearms", "black-and-gold striped athletic trousers with sun-medallion belt and light wraps", "Twin Golden Boxing-Weight Knuckles", "TODO"),
                ("쌍덤벨 호랑이", "Twin-Bell Tiger", "crimson-orange sun-temple warrior vest with black flame stripes and gold bracers", "deep red martial trousers with gilded belt and black strapped shin guards", "Sun-Engraved Dual Iron Dumbbells", "TODO"),
                ("금빛 갑옷 호랑이", "Sun-Guard Tiger", "polished golden sun-temple armor vest over crimson cloth with dumbbell sun crest", "gold-plated greaves over black trousers with fierce tiger-face kneepads", "Gilded Sun-Disc Halberd", "TODO"),
            ],
        ),
        (
            "Stage9",
            "Lion",
            "Colosseum Lion",
            "warm golden-tan fur, chunky sculpted bronze-gold mane ring framing face, proud brows",
            "royal gold, crimson, ivory marble",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base golden lion) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #FFE8C2 (bright solar gold) | Studio Accessory: Crimson-and-gold gladiator laurel brow band",
                "Scale 1.15x | Head Tint: #E8C88E (royal bronze-gold) | Studio Accessory: Royal colosseum gold crown-helm + champion gold pauldrons",
            ],
            [
                ("태양 사자 검투사", "Solar Lion Gladiator", "ivory-and-crimson gladiator leather harness with gold shoulder strap texture", "crimson-trimmed dark leather arena shorts with gold-studded sandals", "Gladiator Dumbbell Gladius", "TODO"),
                ("황금 철퇴 사자", "Gilded-Mace Lion", "royal crimson sleeveless arena tunic with golden lion-mane collar embroidery", "dark bronze-trimmed warrior trousers with champion belt and golden greaves", "Royal Golden Barbell Morning-Star", "TODO"),
                ("왕실 근위 사자", "Royal Guard Lion", "ornate royal gold-and-ivory champion breastplate with dumbbell-crown crest", "full gilded champion greaves over crimson trousers with lion-head kneepads", "Colosseum Champion Trophy Warhammer", "TODO"),
            ],
        ),
        (
            "Stage10",
            "Rhino",
            "Volcanic Rhino",
            "charcoal-slate armored rhino skin, bold curved front snout horn, fierce amber eyes",
            "charcoal basalt, glowing ember orange, forged iron",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base basalt gray) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #D4C4BE (soot-ash tint) | Studio Accessory: Forged iron brow band + ember-tinted smith goggles",
                "Scale 1.15x | Head Tint: #B09E98 (obsidian-charcoal tint) | Studio Accessory: Molten-trimmed obsidian faceplate crest + heavy iron shoulder guards",
            ],
            [
                ("재 코뿔소 척후병", "Ash Rhino Scout", "ash-gray fireproof hide vest with glowing orange stitch lines and iron cuffs", "dark soot-stained trousers with chain belt and iron-capped boots", "Charred Iron Pipe Dumbbell", "TODO"),
                ("강철 해머 코뿔소", "Forge-Hammer Rhino", "riveted dark iron forge vest with molten orange furnace emblem on chest", "basalt-gray leather trousers with heavy iron chain sash and steel-toed boots", "Forged Steel Weight-Plate Hammer", "TODO"),
                ("용암 방패 코뿔소", "Magma-Guard Rhino", "obsidian-plated heavy chest armor with glowing lava cracks and iron rivets", "obsidian-and-iron greaves with ember knee vents and heavy forge boots", "Molten-Core Obsidian Smash Club", "TODO"),
            ],
        ),
        (
            "Stage11",
            "InfernoBear",
            "Inferno Bear",
            "deep scorched-brown grizzly fur, warm tan muzzle, rounded ears, fiery amber eyes",
            "dark obsidian, blacksmith leather, fiery orange",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base scorched brown) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #E0C2B6 (forge-ember brown) | Studio Accessory: Blacksmith leather brow strap with brass goggles",
                "Scale 1.15x | Head Tint: #B89A90 (charred obsidian-brown) | Studio Accessory: Forged blackened-steel anvil crest helm + ember-trimmed shoulder plates",
            ],
            [
                ("화염 곰 투사", "Ember Bear Brawler", "scorched dark leather blacksmith gym vest with glowing flame trim", "charcoal fire-resistant trousers with forged iron buckle and heavy boots", "Heated Iron Tong-Club", "TODO"),
                ("모루 철퇴 곰", "Anvil-Mace Bear", "heavy dark leather smithy apron texture over ember-striped sleeveless tunic", "dark brown riveted leather pants with lava-glow chain belt and iron boots", "Mini Blacksmith Anvil-On-Barbell", "TODO"),
                ("흑요석 중갑 곰", "Obsidian-Plate Bear", "full forged black-steel and magma-veined armor vest with dumbbell forge crest", "heavy blackened steel greaves with fiery orange knee guards", "Volcanic Anvil Greathammer", "TODO"),
            ],
        ),
        (
            "Stage12",
            "Dragon",
            "Magma Dragon-kin",
            "crimson stylized dragon scales, obsidian brow ridges, compact symmetrical swept-back horns",
            "crimson scale, obsidian black, molten gold",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base crimson scale) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #E2B8B0 (deeper caldera red) | Studio Accessory: Molten-gold horned circlet between horns",
                "Scale 1.15x | Head Tint: #C09898 (obsidian-crimson scale) | Studio Accessory: Obsidian-and-gold dragon crest visor + magma-veined shoulder pauldrons",
            ],
            [
                ("용인 화염 정찰병", "Drake-Kin Scout", "crimson-scaled light leather vest with black dragon-bone clasp and wrist wraps", "obsidian-black fitted trousers with fiery gold trim and clawed leather boots", "Molten Bone-Handle Shortblade", "TODO"),
                ("용암 대검 용인", "Magma-Blade Drake", "blackened dragon-scale tunic with molten amber chest veins and gold cuffs", "crimson-trimmed obsidian trousers with dragon-fang belt and plated boots", "Glowing Magma-Edge Greatsword", "TODO"),
                ("흑요석 용인 수호자", "Obsidian Drake Guard", "ornate obsidian-and-molten-gold dragonplate cuirass with flame dumbbell crest", "full volcanic dragonplate greaves with glowing lava seams", "Caldera Magma-Core Halberd", "TODO"),
            ],
        ),
        (
            "Stage13",
            "PolarBear",
            "Frost Polar Bear",
            "pure snowy-white fluffy fur, pale ice-blue shaded cheek tufts, dark button nose, bold icy eyes",
            "snow white, glacier cyan, frost navy",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (pure snow white) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #DCF0FF (glacier-ice tint) | Studio Accessory: Glacier-cyan knit winter headband + snow goggles",
                "Scale 1.15x | Head Tint: #BEDEF8 (deep frost-crystal tint) | Studio Accessory: Frosted crystal-spiked ice helm crest + glacier shoulder plates",
            ],
            [
                ("설원 북극곰 척후병", "Snow Bear Scout", "frost-blue winter parka vest with thick white fur collar and cyan rune trim", "navy winter-lined trousers with ice-crystal buckle and fur-lined snow boots", "Icicle-Tipped Wooden Dumbbell", "TODO"),
                ("얼음 아령 북극곰", "Ice-Bell Bear", "glacier-cyan sleeveless winter warrior tunic with white snow-fur trim and icy cuffs", "frost-gray padded trousers with silver belt and thick white fur boots", "Carved Blue-Ice Block Dumbbell", "TODO"),
                ("빙벽 방패 북극곰", "Glacier-Wall Bear", "reinforced frost-steel and white-fur breastplate with glowing cyan snowflake-dumbbell emblem", "ice-plated navy greaves with crystal kneepads and spiked winter boots", "Glacier Crystal Slab Warhammer", "TODO"),
            ],
        ),
        (
            "Stage14",
            "Mammoth",
            "Glacier Mammoth",
            "shaggy frost-dusted chestnut fur, compact curled trunk, symmetrical curved ivory mini-tusks",
            "deep frost navy, ivory bone, glacier blue",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base winter chestnut) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #D4E2F0 (frost-dusted tone) | Studio Accessory: Frost-navy fur-lined brow strap with ice-rune medallion",
                "Scale 1.15x | Head Tint: #B8CCE2 (citadel-glacier tone) | Studio Accessory: Ivory-and-glacier crystal crown visor + thick ivory shoulder shields",
            ],
            [
                ("서리 매머드 투사", "Frost Mammoth Brawler", "heavy navy winter hide vest with thick ivory fur shoulder bands and tusk necklace", "dark winter-brown fur-trimmed pants with ivory belt buckle and stout snow boots", "Ivory Tusk-Handle Mace", "TODO"),
                ("빙하 철퇴 매머드", "Glacier-Mace Mammoth", "glacier-blue embroidered fur tunic with silver ice-rune chest strips", "frost-navy thick hide trousers with twin-tusk belt and fur-wrapped boots", "Frozen Mammoth-Tusk Barbell Club", "TODO"),
                ("상아 중갑 매머드", "Ivory-Plate Mammoth", "ivory-bone and glacier-crystal heavy cuirass over navy fur tunic", "armored frost-steel and ivory greaves with glowing ice kneepads", "Citadel Ice-Crystal Greataxe", "TODO"),
            ],
        ),
        (
            "Stage15",
            "Pomeranian",
            "Royal Pomeranian",
            "ultra-fluffy cream-and-apricot Pomeranian puppy fur, adorable round cheeks, tiny button nose, sparkling big dark eyes, small triangular ears",
            "fluffy cream gold, royal sky blue, champion gold",
            [
                "Scale 1.00x | Head Tint: #FFFFFF (base cream-apricot) | Studio Accessory: None (clean bare head)",
                "Scale 1.08x | Head Tint: #FFF0CC (warm champion gold-cream) | Studio Accessory: Royal sky-blue-and-gold gym headband with mini dumbbell pin",
                "Scale 1.15x | Head Tint: #FFE4A8 (radiant royal gold-cream) | Studio Accessory: Sparkling mini golden royal crown + gleaming white-gold knight pauldrons",
            ],
            [
                ("솜털 포메 호위병", "Fluffy Pom Squire", "cute royal sky-blue and gold trimmed velvet gym vest with golden paw-dumbbell crest", "cream-and-navy royal athletic shorts with gold buckle and tiny royal boots", "Mini Golden Protein-Shaker Mace", "TODO"),
                ("황금 덤벨 포메 투사", "Gold-Bell Pom Brawler", "bright royal blue champion sleeveless jacket with fluffy white fur trim and gold stripes", "royal blue fitted pants with championship gold waist sash and gold-trimmed boots", "Sparkling Golden Dumbbell Hammer", "TODO"),
                ("프로틴 기사 포메", "Protein Knight Pom", "gleaming white-and-gold royal champion armor vest with protein-tub & dumbbell emblem", "royal gold-and-sky-blue plated greaves with cute paw-print kneepads", "Royal Golden Protein-Tub Greathammer", "TODO"),
            ],
        ),
    ]

    for stage_id, species_code, animal_en, fur_palette, cloth_palette, variations, trio in mob_specs:
        shared_head_id = f"Head_{stage_id}_{species_code}_Bare"
        shared_prompt = bare_head_prompt(animal_en, fur_palette)
        for idx_m, (ko_name, en_name, shirt_det, pants_det, weapon_spec, status) in enumerate(trio, 1):
            head_prompt_cell = (
                shared_prompt
                if idx_m == 1
                else f"SHARED -> Reuse {shared_head_id} (same Tripo3D bare head mesh as Normal1; differentiate via Studio Accessory + Tint + Clothing + Weapon)"
            )
            ai_cell = (
                "Codex (1 Bare Head + 585x559) + Tripo3D + Studio MCP"
                if idx_m == 1
                else "Reuse Stage Bare Head + Codex (585x559) + Studio MCP (Accessory/Weapon)"
            )
            ws3.append(
                [
                    stage_id,
                    f"Normal{idx_m}",
                    f"ServerStorage.Prefabs.{stage_id}/Normal{idx_m}",
                    ko_name,
                    en_name,
                    shared_head_id,
                    head_prompt_cell,
                    variations[idx_m - 1],
                    clothing_prompt("Shirt", f"{animal_en} ({en_name})", cloth_palette, shirt_det),
                    clothing_prompt("Pants", f"{animal_en} ({en_name})", cloth_palette, pants_det),
                    weapon_spec,
                    ai_cell,
                    status,
                ]
            )
    style_sheet(ws3, [10, 10, 32, 20, 24, 28, 66, 46, 62, 62, 34, 34, 16], status_col_idx=13)

    # ------------------------------------------------------------------
    # Sheet 5: 04_Common_Env_And_Icons
    # ------------------------------------------------------------------
    ws4 = wb.create_sheet("04_Common_Env_And_Icons")
    ws4.append(
        [
            "AssetId",
            "Category",
            "AssetName",
            "UsageScope",
            "BuildTool",
            "Recommended_AI",
            "TargetSpec",
            "Prompt_EN",
            "TargetPath",
            "Status",
        ]
    )

    common_rows = [
        ("CMN_01", "Common3D_Hero", "Env_GymBannerPost", "Lobby + B1F~B15F", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Height 10 studs, swap banner decal color per biome, bottom-center pivot", "Stylized Roblox fantasy RPG wooden-and-stone banner post hanging a bold red fabric pennant displaying a crisp white dumbbell emblem, matching bright sunlit cartoon PBR style, isolated on plain gray background, orthographic front view", "ServerStorage.Prefabs.Environment/Env_GymBannerPost", "TODO"),
        ("CMN_02", "Common3D_Hero", "Env_BrazierPillar", "Lobby + Boss Arenas", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Height 8 studs, stone pedestal + iron fire bowl + VFX_Origin attachment", "Stylized Roblox fantasy stone torch pillar with chunky carved stone base and forged iron brazier bowl on top, bright cartoon PBR texture, isolated on plain gray background, front view", "ServerStorage.Prefabs.Environment/Env_BrazierPillar", "TODO"),
        ("CMN_03", "Common3D_Hero", "Env_BuffShrine_Protein", "B1F~B15F Right Lane", "Blender MCP (Ref: Zone1~5.png)", "Codex (GPT-6.3 Astra)", "Height 10.5 studs, giant glowing cyan-blue protein shaker bottle with gold lid on carved stone pedestal", "Giant stylized glowing cyan-blue gym protein shaker bottle with gleaming gold cap mounted on a stepped circular stone pedestal radiating turquoise energy aura (exact match to assets/ZoneImage/Zone1~5.png right-lane shrine), bottom-center pivot, <= 4k tris", "ServerStorage.Prefabs.Environment/Env_BuffShrine_Protein", "DONE"),
        ("CMN_04", "Common3D_Hero", "Env_EliteTotem_Dumbbell", "B1F~B15F Left Lane", "Blender MCP (Ref: Zone1~5.png)", "Codex (GPT-6.3 Astra)", "Height 8.9 studs, giant glowing crimson-red metallic dumbbell mounted horizontally on carved stone pedestal", "Giant stylized glowing crimson-red metallic gym dumbbell resting horizontally on a stepped stone pedestal with pink-red energy aura (exact match to assets/ZoneImage/Zone1~5.png left-lane elite shrine), bottom-center pivot, <= 4k tris", "ServerStorage.Prefabs.Environment/Env_EliteTotem_Dumbbell", "DONE"),
        ("CMN_05", "Common3D_Hero", "Env_GymRack_Props", "Tutorial + Boss Arenas", "Blender MCP", "Codex (GPT-6.3 Astra)", "Width 10 studs, modular wooden/iron dumbbell rack + stacked weight plates", "Procedural low-poly stylized gym dumbbell rack holding 3 pairs of chunky cartoon dumbbells + stacked weight plate pile, bottom-center pivot, CanCollide=false", "ServerStorage.Prefabs.Environment/Env_GymRack_Props", "DONE"),
        ("CMN_06", "Common3D_Modular", "Env_DungeonWarpGate", "B1F~B15F Start Plaza", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Width 14 studs, glowing blue return portal arch matching Lobby portal", "Stylized Roblox fantasy stone warp portal arch with glowing sky-blue magic ring and subtle carved dumbbell keystone at the top, bright cartoon PBR style, plain gray background", "ServerStorage.Prefabs.Environment/Env_DungeonWarpGate", "TODO"),
        ("CMN_07", "Common2D_Icon", "Icon_Motif_Dumbbell_Power", "HUD / Banners / Skills", "2D Icon (128x128 Atlas)", "Codex (GPT-6.3 Astra)", "128x128 transparent PNG, bold readable silhouette for mobile HUD", "Stylized Roblox action-RPG game icon of a gleaming metallic hero dumbbell wrapped in golden energy glow, chunky cartoon outline, centered on transparent background, no text", "assets/atlases/HudIcons/source/dumbbell_power.png", "TODO"),
        ("CMN_08", "Common2D_Icon", "Icon_Motif_ProteinPowder_Tub", "Buffs / Shop / Rewards", "2D Icon (128x128 Atlas)", "Codex (GPT-6.3 Astra)", "128x128 transparent PNG, iconic gold/cyan protein powder tub with scoop", "Stylized Roblox fantasy RPG game icon of a chunky glowing protein powder tub with a lightning-bolt dumbbell emblem and sparkling blue-gold powder scoop, vibrant cartoon style, transparent background, no text", "assets/atlases/ItemIcons/source/protein_powder_tub.png", "TODO"),
        ("CMN_09", "Common2D_Icon", "Icon_Motif_ProteinShake_Buff", "Shrine Buff / Stamina", "2D Icon (128x128 Atlas)", "Codex (GPT-6.3 Astra)", "128x128 transparent PNG, glowing energy protein shaker bottle", "Stylized Roblox game icon of a vibrant glowing turquoise-and-gold gym protein shaker cup radiating sparkles, chunky clean cartoon shading, transparent background, no text", "assets/atlases/HudIcons/source/protein_shaker_buff.png", "TODO"),
        ("CMN_10", "Common2D_Decal", "Decal_GymBanner_RedDumbbell", "Lobby & Colosseum Banners", "2D Texture (512x512)", "Codex (GPT-6.3 Astra)", "512x512 crisp vector-style banner emblem (white dumbbell on crimson/gold trim)", "Clean stylized fantasy game banner graphic: bold white heavy dumbbell icon centered on deep crimson cloth with ornate gold border trim, flat orthographic 2D texture, no text", "assets/textures/banners/banner_red_dumbbell.png", "TODO"),
        ("CMN_11", "Common2D_Texture", "Mat_WildHunterLegoStuds_V2", "Lobby + Dungeons Base", "Seamless 512x512 PBR Tile", "Codex (GPT-6.3 Astra)", "Tileable Albedo (neutral gray for Part.Color tint) + Normal + Roughness", "Seamless tileable 512x512 top-down neutral light-gray stylized toy-brick/stone stud floor texture with soft beveled edges, flat even lighting, designed to tint cleanly via Roblox MaterialVariant ColorMap", "assets/textures/materials/wh_lego_studs_albedo.png", "DONE_V1_EXISTS"),
        ("CMN_12", "Common2D_Texture", "Mat_WildHunterCartoonWater", "Lobby + Forest/Canyon", "Seamless 512x512 Tile", "Codex (GPT-6.3 Astra)", "Tileable stylized turquoise cartoon water with crisp white foam ripples", "Seamless tileable 512x512 top-down stylized cartoon fantasy water texture, bright crystal turquoise blue with soft painterly white wave ripples, matching bright Roblox adventure game art style", "assets/textures/materials/wh_cartoon_water_albedo.png", "DONE_V1_EXISTS"),
    ]
    for r in common_rows:
        ws4.append(list(r))
    style_sheet(ws4, [10, 18, 28, 22, 24, 22, 34, 68, 42, 16], status_col_idx=10)

    # ------------------------------------------------------------------
    # Sheet 6: 05_Dungeon_Dedicated_Env
    # ------------------------------------------------------------------
    ws5 = wb.create_sheet("05_Dungeon_Dedicated_Env")
    ws5.append(
        [
            "ScopeId",
            "AssetKind",
            "AssetName",
            "BuildTool",
            "Recommended_AI",
            "FlatWalkConstraint",
            "Prompt_EN",
            "TargetPrefabOrPath",
            "Status",
        ]
    )

    def dungeon_concept_prompt(biome_desc: str, route_variation: str, arena_desc: str, hazard_liquid: str) -> str:
        return (
            "High-angle isometric bird's-eye 3D game world concept matching the bright stylized Roblox cartoon art style "
            "of env_style_reference.jpg and strictly following the exact connected 3-lane trident map layout of "
            "dungeon_layout_topology.png (zero UI, zero HUD, zero text, zero arrows, zero labels, all walkable ground strictly flat on one level). "
            f"Biome theme: {biome_desc}. "
            "MANDATORY CONNECTED TOPOLOGY (bottom-to-top): "
            "1) At bottom-center sits a single square Start Plaza with a glowing blue warp pad and THREE directly attached walkable exits (Left, Center, Right) — every lane MUST physically connect to the Start Plaza with zero dead-ends or gaps. "
            "2) CENTER LANE (SHORTEST DIRECT ROUTE): runs straight north from the Start Plaza's north edge across a short flat battle yard directly into the Boss Arena's SOUTH GATE. "
            "3) LEFT LANE (LONGER FLANK ROUTE — ELITE): extends west directly out of the Start Plaza's left edge, then curves north along the outer left flank past a glowing red/purple Elite Dumbbell Totem mini-plaza, and turns east directly into the Boss Arena's WEST GATE. "
            "4) RIGHT LANE (LONGER FLANK ROUTE — BUFF SHRINE): extends east directly out of the Start Plaza's right edge, then curves north along the outer right flank past a glowing cyan-gold Protein Buff Shrine alcove, and turns west directly into the Boss Arena's EAST GATE. "
            f"5) Route length & shape variation: {route_variation}. "
            f"6) Unwalkable {hazard_liquid} fills two narrow inner divider canals cleanly separating Center from Left and Right lanes plus an outer surrounding moat, framed by a 360-degree outer mountain ring. "
            f"7) BOSS ARENA at top-center: {arena_desc}, with exactly THREE clearly open gates (South, West, East) flush with the flat ground, lined with red dumbbell banners."
        )

    env_rows = [
        # Lobby & Tutorial
        ("Lobby", "BackgroundMockup", "Concept_1F_Lobby_Hero", "2D Concept Reference", "DONE (User Reference)", "Flat Y=0 plaza & radial plots", "Locked reference: docs/references/env_style_reference.jpg (top panel). Bright sunlit 12-pen radial timber village, blue glowing center portal fountain, red dumbbell banners, alpine pine & waterfall perimeter.", "docs/references/env_style_reference.jpg", "DONE_REF_READY"),
        ("Lobby", "Dedicated3D_Hero", "Env_Lobby_BluePortalFountain", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Centered at (0,0,0), outer ring non-blocking", "Stylized Roblox fantasy RPG circular stone fountain portal glowing with bright cyan-blue crystal energy spires at center, matching env_style_reference.jpg top panel, clean cartoon PBR, plain gray background", "ServerStorage.Prefabs.Environment/Env_Lobby_BluePortalFountain", "TODO"),
        ("Lobby", "Dedicated3D_Hero", "Env_Lobby_GuildPavilion", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Outer rim decoration (r > 215, CanCollide=false)", "Stylized Roblox fantasy wooden-and-stone gym guild pavilion gatehouse hanging a large red banner with a white dumbbell emblem, bright cartoon PBR, plain gray background", "ServerStorage.Prefabs.Environment/Env_Lobby_GuildPavilion", "TODO"),
        ("Tutorial", "BackgroundMockup", "Concept_Tutorial_GymRing", "2D Concept Mockup (16:9)", "Codex (GPT-6.3 Astra)", "Flat 200x200 Y=originY standalone arena (no 3-lane split)", "High-angle 3D game world concept matching env_style_reference.jpg bright Roblox cartoon style (NO UI, NO text): standalone flat bright sunny green grass island surrounded by clear turquoise water and alpine pine hills, containing a single cozy circular wooden-and-stone starter outdoor gym ring, red dumbbell banners, mini wooden dumbbell racks on the rim, and a comical muscular yellow chick boss lifting dumbbells in the flat sandy center.", "assets/ZoneImage/TutorialZone.png", "DONE"),
        # Zone 1: ForestCavern (B1-B3)
        (
            "Zone1_Forest",
            "BackgroundMockup",
            "Concept_Zone1_ForestCavern",
            "2D Concept Mockup (16:9)",
            "Codex (GPT-6.3 Astra)",
            "Flat 500x500 connected 3-lane trident + 3-gate circular colosseum",
            dungeon_concept_prompt(
                "bright sunlit emerald green grass islands with warm golden dirt trails, wildflowers, alpine pine trees, boulders, and distant waterfalls",
                "Center lane is a short straight sunlit meadow path; Left and Right lanes are wide sweeping outer forest avenues connected at the Start Plaza by short flat timber plank crossings",
                "flat warm-sand circular stone Colosseum with sturdy low stone walls, blazing pillar braziers, and carved stone South/West/East gateways",
                "sparkling clear turquoise river water",
            ),
            "assets/ZoneImage/Zone1.png",
            "DONE",
        ),
        ("Zone1_Forest", "BiomeMatVariant", "Mat_Forest_MossStone_And_Planks", "Seamless 512x512 PBR Tile", "Codex (GPT-6.3 Astra)", "MaterialVariant on flat walkable parts", "Seamless 512x512 top-down stylized cartoon sunlit cobblestone path with tiny grass tufts and warm golden sand-plank colosseum floor texture, vibrant bright Roblox adventure palette", "assets/textures/materials/zone1_forest_path.png", "TODO"),
        ("Zone1_Forest", "Bridge3D", "Env_Bridge_Zone1_Timber", "Blender MCP", "Codex (GPT-6.3 Astra)", "Top walk deck flush at Y=originY, side rails only", "Procedural stylized wooden timber plank bridge with chunky stone end-posts and rope handrails spanning 18-stud canal, top deck strictly flat at Y=0, matching env_style_reference.jpg", "ServerStorage.Prefabs.Environment/Env_Bridge_Zone1_Timber", "DONE"),
        ("Zone1_Forest", "BossGate3D", "Env_BossGate_Zone1_Forest", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Open center >= 18 studs wide, bottom-center pivot", "Stylized Roblox stone colosseum boss entrance gate flanked by twin square pillars with blazing fire braziers, red dumbbell banners, and carved forest vines, matching env_style_reference.jpg, plain gray background", "ServerStorage.Prefabs.Environment/Env_BossGate_Zone1_Forest", "TODO"),
        ("Zone1_Forest", "ArenaFloorRune2D", "Rune_Zone1_ForestGym", "1024x1024 Transparent PNG", "Codex (GPT-6.3 Astra)", "Flat decal at Y=originY+0.01, low-contrast neutral", "Top-down circular stylized stone floor medallion decal with subtle carved dumbbell, leaf wreath, and ring lines in muted warm tan/ivory (low contrast so red combat telegraphs stay 100% readable), transparent background", "assets/textures/runes/arena_rune_zone1_forest.png", "TODO"),
        # Zone 2: MossyMire (B4-B6)
        (
            "Zone2_Mire",
            "BackgroundMockup",
            "Concept_Zone2_MossyMire",
            "2D Concept Mockup (16:9)",
            "Codex (GPT-6.3 Astra)",
            "Flat 500x500 connected 3-lane trident + sunken moss temple arena",
            dungeon_concept_prompt(
                "lush emerald-mossy flat swamp and ancient jungle ruin islands with glowing teal mushrooms, weeping willow trees, and weathered temple stones",
                "Center lane crosses a short twin mossy stone bridge straight to the South Gate; Left and Right lanes wind longer around sunken ruin causeways and stepping-stone flats before entering West and East Gates",
                "flat sunken mossy-stone octagonal jungle temple arena with carved tusk-and-vine gateways and emerald torch braziers",
                "glowing turquoise-emerald swamp water with lilypads",
            ),
            "assets/ZoneImage/Zone2.png",
            "DONE",
        ),
        ("Zone2_Mire", "BiomeMatVariant", "Mat_Mire_MossFlagstone_SwampWater", "Seamless 512x512 PBR Tile", "Codex (GPT-6.3 Astra)", "MaterialVariant on flat walkable parts", "Seamless 512x512 top-down stylized mossy temple flagstones (earthy green-stone) + stylized emerald-teal swamp water with glowing lilypad/ripple accents", "assets/textures/materials/zone2_mire_floor.png", "TODO"),
        ("Zone2_Mire", "Bridge3D", "Env_Bridge_Zone2_MossStone", "Blender MCP", "Codex (GPT-6.3 Astra)", "Top walk deck flush at Y=originY", "Procedural ancient weathered moss-covered stone bridge with broken mossy pillars and hanging vine accents on sides, flat walkable top at Y=0", "ServerStorage.Prefabs.Environment/Env_Bridge_Zone2_MossStone", "TODO"),
        ("Zone2_Mire", "BossGate3D", "Env_BossGate_Zone2_Mire", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Open center >= 18 studs wide, bottom-center pivot", "Stylized Roblox sunken jungle temple boss gateway carved with tusks and vines, glowing emerald rune torches on pillars, weathered moss-stone PBR, plain gray background", "ServerStorage.Prefabs.Environment/Env_BossGate_Zone2_Mire", "TODO"),
        ("Zone2_Mire", "Vegetation3D", "Env_Mire_GiantMushroom_And_Willow", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Outer perimeter only (CanCollide=false)", "Stylized Roblox cartoon swamp cluster of glowing teal-capped giant mushrooms and mossy ancient jungle tree stump with twisted roots, bright readable silhouette, plain gray background", "ServerStorage.Prefabs.Environment/Env_Mire_Props", "TODO"),
        ("Zone2_Mire", "ArenaFloorRune2D", "Rune_Zone2_MireTemple", "1024x1024 Transparent PNG", "Codex (GPT-6.3 Astra)", "Flat decal at Y=originY+0.01, low-contrast", "Top-down circular ancient mossy stone temple floor mandala with subtle carved tusk/dumbbell ring motif in muted sage and warm stone, transparent background", "assets/textures/runes/arena_rune_zone2_mire.png", "TODO"),
        # Zone 3: SunlitCanyon (B7-B9)
        (
            "Zone3_Canyon",
            "BackgroundMockup",
            "Concept_Zone3_SunlitCanyon",
            "2D Concept Mockup (16:9)",
            "Codex (GPT-6.3 Astra)",
            "Flat 500x500 connected 3-lane trident + golden sun colosseum",
            dungeon_concept_prompt(
                "sun-drenched golden sandstone canyon plateaus with terracotta red rocks, desert cacti, carved sandstone obelisks, and crimson-gold banners",
                "Center lane is a brisk straight sandstone causeway to the South Gate; Left lane zigzags slightly longer across rope-railed canyon bridges to the West Gate; Right lane curves wide around an oasis-side sandstone court to the East Gate",
                "flat golden-sandstone Sun Colosseum arena framed by obelisk pillars, gold sun-dumbbell reliefs, and blazing braziers at South/West/East gates",
                "bright turquoise desert oasis canyon river water",
            ),
            "assets/ZoneImage/Zone3.png",
            "DONE",
        ),
        ("Zone3_Canyon", "BiomeMatVariant", "Mat_Canyon_Sandstone_Block", "Seamless 512x512 PBR Tile", "Codex (GPT-6.3 Astra)", "MaterialVariant on flat walkable parts", "Seamless 512x512 top-down stylized warm sunlit desert sandstone tiles and golden canyon earth texture, crisp painterly cartoon style", "assets/textures/materials/zone3_canyon_floor.png", "TODO"),
        ("Zone3_Canyon", "Bridge3D", "Env_Bridge_Zone3_RopeSandstone", "Blender MCP", "Codex (GPT-6.3 Astra)", "Top walk deck flush at Y=originY", "Procedural desert sandstone-and-timber canyon suspension bridge with taut side ropes and crimson banners on stone posts, flat walkable deck at Y=0", "ServerStorage.Prefabs.Environment/Env_Bridge_Zone3_RopeSandstone", "TODO"),
        ("Zone3_Canyon", "BossGate3D", "Env_BossGate_Zone3_Canyon", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Open center >= 18 studs wide", "Stylized Roblox golden desert colosseum boss gate framed by twin sandstone obelisks with golden sun-dumbbell reliefs and blazing fire bowls, plain gray background", "ServerStorage.Prefabs.Environment/Env_BossGate_Zone3_Canyon", "TODO"),
        ("Zone3_Canyon", "Vegetation3D", "Env_Canyon_Obelisk_And_Cactus", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Outer perimeter only (CanCollide=false)", "Stylized Roblox desert cactus cluster beside a carved red-sandstone gym obelisk pillar with gold band, chunky cartoon PBR style, plain gray background", "ServerStorage.Prefabs.Environment/Env_Canyon_Props", "TODO"),
        ("Zone3_Canyon", "ArenaFloorRune2D", "Rune_Zone3_SolarColosseum", "1024x1024 Transparent PNG", "Codex (GPT-6.3 Astra)", "Flat decal at Y=originY+0.01, low-contrast", "Top-down circular golden sandstone colosseum sun-ray floor medallion with subtle lion-crest dumbbell center in muted ochre/ivory, transparent background", "assets/textures/runes/arena_rune_zone3_canyon.png", "TODO"),
        # Zone 4: VolcanicDepths (B10-B12)
        (
            "Zone4_Volcanic",
            "BackgroundMockup",
            "Concept_Zone4_VolcanicDepths",
            "2D Concept Mockup (16:9)",
            "Codex (GPT-6.3 Astra)",
            "Flat 500x500 connected 3-lane trident + obsidian forge arena",
            dungeon_concept_prompt(
                "flat dark charcoal hexagonal basalt rock islands with glowing ember cracks, obsidian spires, giant blacksmith anvils, and forged iron lanterns",
                "Center lane charges straight across a narrow iron-chain pinch bridge to the South Gate; Left and Right lanes arc longer across heavy forged-iron bridges over lava channels into the West and East Gates",
                "flat dark-slate octagonal Volcanic Forge Boss Arena with obsidian horn pillars, glowing amber furnace braziers, and iron-rimmed South/West/East gates",
                "bright stylized glowing cartoon orange molten lava rivers",
            ),
            "assets/ZoneImage/Zone4.png",
            "DONE",
        ),
        ("Zone4_Volcanic", "BiomeMatVariant", "Mat_Volcanic_HexBasalt_Lava", "Seamless 512x512 PBR Tile", "Codex (GPT-6.3 Astra)", "MaterialVariant on flat walkable parts", "Seamless 512x512 top-down stylized dark charcoal hexagonal basalt stone tiles with faint warm ash seams (keep dark & clean so red telegraphs pop clearly)", "assets/textures/materials/zone4_volcanic_floor.png", "TODO"),
        ("Zone4_Volcanic", "Bridge3D", "Env_Bridge_Zone4_IronChain", "Blender MCP", "Codex (GPT-6.3 Astra)", "Top walk deck flush at Y=originY", "Procedural forged black-iron plate bridge over lava with heavy side chains and glowing orange forge lanterns on iron posts, flat walkable top at Y=0", "ServerStorage.Prefabs.Environment/Env_Bridge_Zone4_IronChain", "TODO"),
        ("Zone4_Volcanic", "BossGate3D", "Env_BossGate_Zone4_Volcanic", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Open center >= 18 studs wide", "Stylized Roblox volcanic obsidian forge boss gate shaped like colossal black-iron horns and anvil pillars with glowing molten-amber dumbbell emblem, plain gray background", "ServerStorage.Prefabs.Environment/Env_BossGate_Zone4_Volcanic", "TODO"),
        ("Zone4_Volcanic", "Vegetation3D", "Env_Volcanic_ObsidianSpire_Anvil", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Outer perimeter only (CanCollide=false)", "Stylized Roblox volcanic basalt crystal spire cluster and giant iron forge anvil monument with subtle amber glow cracks, cartoon PBR style, plain gray background", "ServerStorage.Prefabs.Environment/Env_Volcanic_Props", "TODO"),
        ("Zone4_Volcanic", "ArenaFloorRune2D", "Rune_Zone4_ForgeCaldera", "1024x1024 Transparent PNG", "Codex (GPT-6.3 Astra)", "Flat decal at Y=originY+0.01, low-contrast", "Top-down circular volcanic forge arena floor emblem with subtle carved anvil-and-dumbbell geometric ring in muted slate-bronze (never bright red/orange so boss telegraphs stay crisp), transparent background", "assets/textures/runes/arena_rune_zone4_volcanic.png", "TODO"),
        # Zone 5: FrostAbyss (B13-B15)
        (
            "Zone5_Frost",
            "BackgroundMockup",
            "Concept_Zone5_FrostAbyss",
            "2D Concept Mockup (16:9)",
            "Codex (GPT-6.3 Astra)",
            "Flat 500x500 connected 3-lane trident + royal ice citadel arena",
            dungeon_concept_prompt(
                "crisp bright flat snowy-white and glacier-blue brick islands with snow-laden pine trees, glowing translucent cyan ice crystal spires, and royal blue-gold banners",
                "Center lane leads straight across a shimmering crystal-arch bridge to the South Gate; Left and Right lanes sweep longer around stepped glacier terraces and royal ice courtyards directly into the West and East Gates",
                "flat pale-ice octagonal Royal Champion Citadel Boss Arena with gleaming ice crystal battlements, golden dumbbell championship banners, and wide South/West/East crystal gates",
                "sparkling deep glacier-blue icy canal water with floating ice floes",
            ),
            "assets/ZoneImage/Zone5.png",
            "DONE",
        ),
        ("Zone5_Frost", "BiomeMatVariant", "Mat_Frost_SnowBrick_GlacierIce", "Seamless 512x512 PBR Tile", "Codex (GPT-6.3 Astra)", "MaterialVariant on flat walkable parts", "Seamless 512x512 top-down stylized crisp pastel-blue-white snow brick tiles and faceted glowing glacier ice canal texture, bright clean cartoon style", "assets/textures/materials/zone5_frost_floor.png", "TODO"),
        ("Zone5_Frost", "Bridge3D", "Env_Bridge_Zone5_CrystalArch", "Blender MCP", "Codex (GPT-6.3 Astra)", "Top walk deck flush at Y=originY", "Procedural frost-stone and glowing cyan ice-crystal arch bridge with royal blue-and-gold pennant posts on edges, flat walkable top at Y=0", "ServerStorage.Prefabs.Environment/Env_Bridge_Zone5_CrystalArch", "TODO"),
        ("Zone5_Frost", "BossGate3D", "Env_BossGate_Zone5_Frost", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Open center >= 18 studs wide", "Stylized Roblox royal glacier ice citadel boss gate framed by giant translucent cyan ice spires, carved ivory tusks/crown motif, and royal blue-gold dumbbell banners, plain gray background", "ServerStorage.Prefabs.Environment/Env_BossGate_Zone5_Frost", "TODO"),
        ("Zone5_Frost", "Vegetation3D", "Env_Frost_IceSpire_SnowPine", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Outer perimeter only (CanCollide=false)", "Stylized Roblox snow-covered pine tree beside glowing faceted cyan glacier crystal spires, bright crisp cartoon PBR style, plain gray background", "ServerStorage.Prefabs.Environment/Env_Frost_Props", "TODO"),
        ("Zone5_Frost", "ArenaFloorRune2D", "Rune_Zone5_ChampionCitadel", "1024x1024 Transparent PNG", "Codex (GPT-6.3 Astra)", "Flat decal at Y=originY+0.01, low-contrast", "Top-down circular royal ice-citadel championship floor medallion with subtle snowflake, crown, paw-print, and dumbbell motif in muted ice-blue/silver, transparent background", "assets/textures/runes/arena_rune_zone5_frost.png", "TODO"),
        ("B15F_Special", "ArenaLandmark3D", "Env_B15_PomeranianCrownMonument", "2D -> Tripo3D -> Blender MCP", "Codex (GPT-6.3 Astra)", "Behind B15F arena rim (CanCollide=false)", "Stylized Roblox grand golden championship monument statue combining a giant golden dumbbell, royal crown, and cute stylized Pomeranian silhouette emblem on an ice pedestal, cartoon PBR, plain gray background", "ServerStorage.Prefabs.Environment/Env_B15_PomeranianCrownMonument", "TODO"),
    ]
    for r in env_rows:
        ws5.append(list(r))
    style_sheet(ws5, [15, 18, 30, 24, 22, 30, 70, 44, 16], status_col_idx=9)

    return wb


def main() -> int:
    OUT_XLSX.parent.mkdir(parents=True, exist_ok=True)
    wb = build_workbook()
    wb.save(OUT_XLSX)
    print(f"Generated {OUT_XLSX.relative_to(ROOT).as_posix()} ({len(wb.sheetnames)} sheets: {', '.join(wb.sheetnames)})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
