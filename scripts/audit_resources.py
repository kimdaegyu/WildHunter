"""Build a review inventory, never runtime content. See docs/resources/README.md."""
import csv
import json
import re
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs/resources"
RS = ROOT / "src/ReplicatedStorage"
GLOBAL, LOBBY, COMMON = "Global", "Lobby", "DungeonCommon"
records = set()


def table(name):
    path = RS / f"Shared/Table/{name}DataSheet.txt"
    with path.open(encoding="utf-8-sig", newline="") as stream:
        return list(csv.DictReader(stream))


floors = table("Dungeon")
assert [int(f["Floor"]) for f in floors] == list(range(1, 16))
owners = {"100": "Tutorial"}
by_feature = defaultdict(list)
for f in floors:
    stage = "Stage" + f["Floor"]
    owners[f["BossMonsterId"]] = stage
    for key in [f["FloorMatVariant"], *f["BossComedyPool"].split(";")]:
        by_feature[key].append(stage)


def group(key):
    return ",".join(by_feature[key]) or "Review"


def add(scope, path, kind, value, state="Candidate"):
    content = str(value).removeprefix("rbxassetid://")
    if not content or content == "0":
        state = "Unbound"
    elif content.startswith("rbxasset://"):
        state = "BuiltIn"
    records.add((scope, state, path, kind, content))


def animation_scope(folder, name):
    if folder.startswith("Player"):
        return GLOBAL
    if name.startswith("Boss_Pen_"):
        return LOBBY
    if name.startswith(("Boss_Gym_Exercise", "Boss_Gym_PullUp", "Boss_Gym_Idle")):
        return LOBBY + "," + COMMON
    if name == "Boss_Gym_Comedy_ProteinDrink":
        return ",".join(dict.fromkeys(by_feature["G01"] + by_feature["G07"]))
    return COMMON


def walk(node, folder):
    if node["ClassName"] == "Animation":
        name = node["Name"]
        add(animation_scope(folder, name), folder + "/" + name, "Animation", node["Properties"]["AnimationId"])
    for child in node.get("Children", []):
        walk(child, folder)


for file in (RS / "Animations").glob("*.model.json"):
    walk(json.loads(file.read_text(encoding="utf-8-sig")), file.name.split(".")[0])


def sound_scope(key, category):
    if key.startswith("BossRoar_"):
        return owners[key.split("_")[1]]
    for n, prefix in enumerate(["Protein", "Mirror", "(Barbell|Squat)", "Kettlebell", "PushUp",
                                "Treadmill", "CheatDay", "FlexBattle"], 1):
        if re.match("Boss" + prefix, key):
            return group(f"G0{n}")
    if key.startswith(("Cage", "Dummy", "BgmLobby")):
        return LOBBY
    if category == "UI" or key.startswith(("LevelUp", "Common", "Hit", "Swing", "ChargeTick", "Footstep", "Dodge", "Evade")):
        return GLOBAL
    return COMMON


for cue in table("Sound"):
    key = cue["SoundKey"]
    add(sound_scope(key, cue["Category"]), key, "Sound", cue["AssetId"],
        "Candidate" if cue["Enabled"] in ("1", "TRUE") else "Disabled")

for file in (RS / "Core/Atlases").glob("*Pages.luau"):
    ids = re.findall(r'^\s*\[\d+\]\s*=\s*"(?:rbxassetid://)?(\d+)"|^\s*\[\d+\]\s*=\s*(\d+)',
                     file.read_text(), re.M)
    for a, b in ids or [("", "")]:
        add(COMMON if file.stem.startswith("BossEmotes") else GLOBAL, file.stem, "Atlas", a or b)

for module in ["TelegraphVfxAssets", "UiSkinAssets"]:
    for kind, key, content in re.findall(r'(skin|mesh|texture)\("(\w+)", (\d+)', (RS / f"Core/{module}.luau").read_text(encoding="utf8")):
        add(GLOBAL if kind == "skin" else COMMON, module + "/" + key, kind, content)

for key, content in re.findall(r"^(\w+),rbxassetid://(\d+)", (RS / "Shared/Table/ConstDataSheet.txt").read_text(encoding="utf8"), re.M):
    add(GLOBAL, key, "Texture", content)

biomes = ["ForestCavern", "MossyMire", "SunlitCanyon", "VolcanicDepths", "FrostAbyss"]
for key, content in re.findall(r'(\w+) = "rbxassetid://(\d+)"', (RS / "Shared/Rules/LegoTerrainRules.luau").read_text(encoding="utf8")):
    add("Zone" + str(biomes.index(key) + 1), key, "Texture", content)


for file in (ROOT / "src").rglob("*.luau"):
    for value in re.findall(r'"(rbxasset://[^"]+)"', file.read_text(encoding="utf-8-sig")):
        add(GLOBAL, file.name, "Texture", value)


def studio_scope(path):
    if path.startswith(("ServerStorage.Prefabs_Backup.", "P.Maps.MountainRing_", "Workspace.Part.Decal")):
        return "Excluded"
    if "Env_PortalAltar" in path:
        return LOBBY
    if path.startswith(("P.Environment.Env_PineTree", "P.Environment.Env_BoulderCluster",
                        "P.Environment.Env_GymBannerPost", "P.Environment.Env_BrazierPillar")):
        return LOBBY + "," + COMMON
    if path.startswith("R.Animations."):
        return animation_scope(path.split(".")[2], path.split(".")[-1])
    if path.startswith("MaterialService.WH_"):
        return LOBBY if "Lobby" in path else group(path.split(".")[1])
    if path.startswith(("MaterialService.WildHunter", "P.UserWeapon")):
        return GLOBAL
    match = re.match(r"P\.(?:StageHelmet\.stage|Stage)(\d+)", path)
    if match:
        return "Stage" + match[1]
    if path.startswith("P.Tutorial"):
        return "Tutorial"
    if path.startswith(("Workspace.WildHunterLobbyMap", "P.TrainingDummy", "P.CaptureCage", "P.PenFence")) or "Env_Lobby" in path:
        return LOBBY
    if path.startswith("P.GymProps.G"):
        return group(path.split(".")[2][:3])
    if "Env_B15_" in path:
        return "Stage15"
    zone = re.search(r"Zone(\d+)", path)
    if zone:
        return "Zone" + zone[1]
    for index, word in enumerate(["Mire", "Canyon", "Volcanic", "Frost"], 2):
        if "Env_" + word + "_" in path:
            return "Zone" + str(index)
    if path.startswith(("P.MonsterWeapon", "P.Prop_Boss", "P.Environment.Env_Boss", "P.Environment.Env_Elite",
                        "P.Environment.Env_Buff", "P.Environment.LowPoly_MountainRing_", "P.Environment.Env_GymRack",
                        "P.Environment.Env_LegoLanternPost", "P.Environment.Env_DungeonWarpGate")):
        return COMMON
    return "Review"


with (OUT / "studio-assets.psv").open(encoding="utf8") as stream:
    snapshot = list(csv.reader(stream, delimiter="|"))[1:]
assert len(snapshot) == len(set(map(tuple, snapshot)))
shared_models = set.intersection(*[
    {(prop, value) for path, prop, value in snapshot if path.startswith(stage + ".")}
    for stage in ["P.Stage" + f["Floor"] for f in floors]
])
for path, prop, content in snapshot:
    scope = studio_scope(path)
    if re.match(r"^P\.Stage\d+\.", path) and (prop, content) in shared_models:
        scope = COMMON
    add(scope, path, prop, content, "Excluded" if scope == "Excluded" else "Candidate")
for scope in owners.values():
    assert any(path == "P." + scope + ".Boss" for path, _, _ in snapshot), scope

with (OUT / "inventory.psv").open("w", encoding="utf8", newline="") as stream:
    writer = csv.writer(stream, delimiter="|", lineterminator="\n")
    writer.writerow(["Scope", "State", "Source", "Kind", "Content"])
    writer.writerows(sorted(records))

print("Studio", len(snapshot), "Inventory", len(records), Counter(r[1] for r in records))
for kind in ["Sound", "Animation", "Atlas", "skin", "mesh", "texture", "ALL"]:
    subset = [r for r in records if kind in ("ALL", r[3])]
    print(kind, len(subset), len({r[4] for r in subset if r[1] == "Candidate"}))
print("Review", sorted({r[2] for r in records if r[0] == "Review"}))
print("Unbound", Counter(r[2].split("/")[0] for r in records if r[1] == "Unbound"))
assert not any(r[0] == "Review" for r in records)
for scope in [GLOBAL, LOBBY, COMMON, *owners.values()]:
    ids = {v for scopes, state, _, _, v in records if scope in scopes.split(",") and state == "Candidate"}
    print(scope, len(ids))
assert all(v.isdecimal() for _, state, _, _, v in records if state == "Candidate")
