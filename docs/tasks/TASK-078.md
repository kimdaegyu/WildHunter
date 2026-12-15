# TASK-078: Solo/Party Dual Create, Live Solo→Party Conversion, Dungeon Master Nameplate & 10s Return HUD

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash / BossAction

## 1. Goal (1-2 sentences)
Let hunters start Party-capable floors (B2F–B15F) as either `Solo` or `Party` and convert a `Solo` run to `Party` at any time (even during an active boss barrier so helpers wait outside), display every open party instance with its Dungeon Master's nickname in the floor selector GUI, and render the 10-second post-boss-clear return countdown banner.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(add optional `requestedMode: DungeonTableLoader.DungeonEntryMode?` to `createInstance`, and add pure `openInstanceToParty(world, data, userId)`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(wire `CreateFloor { floor, entryMode }`, `OpenToParty {}`; enrich `buildPayload` with per-floor `openParties` including Dungeon Master `ownerName`, plus top-level `isInstanceOwner`, `instanceEntryMode`, `canOpenToParty`, and `clearReturnRemainingSec`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(render `[Solo Start]` / `[Party Start]` buttons on Party-capable floors, list open party sub-rows with Dungeon Master nickname + occupancy + `[Join]` button, show in-dungeon `[Open Party]` toggle button for Solo owners, and render the live 10-second clear-return countdown banner)*
- `src/localization/WildHunter.csv` *(add EN+KO keys for Solo/Party start buttons, Dungeon Master host label, Open-to-Party button/badge, Boss-in-battle badge, and 10s clear-return countdown banner; run `scripts/sync-content.ps1`)*
- `tests/unit/DungeonRuntimeDomain.spec.luau` *(add unit tests for Solo/Party dual creation, `openInstanceToParty` during normal & boss-barrier states, rejection on Solo-only floor / non-owner / `bossCleared`)*

### Out of Scope (Do NOT touch)
- `DungeonLayoutRules.luau`, `FieldMobDomain.luau`, `DungeonSessionRules.luau`, or Excel data sheets (`TASK-075..077`).
- Right-lane Buff Shrine (`TASK-079`).
- Bottom-right mobile touch pad (`Y >= 0.66`, `X >= 0.72` reserved per `docs/UI_GUIDELINES.md`).

## 3. Reference (Optional — KDS Reuse)
- Follow `docs/UI_GUIDELINES.md` and skill `responsive-roblox-ui`: mount inside existing `WildHunterDungeonHud` `ResponsiveCanvas` (`1920 × 1080`), minimum design font `>= 20`, `AutoLocalize = false`, zero hardcoded player-facing strings.
- Support Studio Local Server negative `UserId` values via `readUserId` (per `TASK-066`).

## 4. Specification & Data Contracts

### 4.1 Domain API (`src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`)
```luau
function DungeonRuntimeDomain.createInstance(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	slotIndex: number,
	floorNumber: number,
	hunterLevel: number,
	now: number,
	requestedMode: DungeonTableLoader.DungeonEntryMode?
): (boolean, DungeonWorldState | string)

function DungeonRuntimeDomain.openInstanceToParty(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number
): (boolean, DungeonWorldState | string)
```
Rules & edge cases:
1. **`createInstance` mode resolution**:
   - If `floorCfg.entryMode == "Solo"` (e.g. B1F): always create with `runtime.entryMode = "Solo"` and `session.maxPlayers = 1` (ignores `requestedMode == "Party"`).
   - If `floorCfg.entryMode == "Party"` (e.g. B2F–B15F):
     - When `requestedMode == "Solo"`: create with `runtime.entryMode = "Solo"` and `session.maxPlayers = 1`.
     - When `requestedMode == "Party"` or `requestedMode == nil` (backwards-compatible default): create with `runtime.entryMode = "Party"` and `session.maxPlayers = floorCfg.maxPlayers`.
2. **`openInstanceToParty(world, data, userId)`**:
   - Reject `"NotInstanceOwner"` if `world.floors[userId] == nil` or `world.memberOwner[userId] ~= userId`.
   - Reject `"InvalidFloor"` if `data.floorsByNumber[runtime.floor] == nil`.
   - Reject `"PartyNotSupported"` if `floorCfg.entryMode ~= "Party"` (B1F Solo-only cannot open to Party).
   - Reject `"BossAlreadyCleared"` if `runtime.bossCleared == true`.
   - **Allow conversion even when `runtime.session.barrierActive == true`** (helpers who join arrive at `dungeonEntrance` and wait outside the sealed 3 boss doorways until reset or clear).
   - If `runtime.entryMode == "Party"` already: idempotent `return true, copyWorld(world)`.
   - Otherwise: set `nextFloor.entryMode = "Party"` and `nextFloor.session.maxPlayers = math.max(1, math.floor(floorCfg.maxPlayers))`, `return true, nextWorld`.

### 4.2 Server Adapter Payload & Actions (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`)
*(Note: `DungeonRuntimeAdapter.luau` currently has ~177 main-chunk locals out of Luau's 200 limit — keep new helpers inline or on the `Present` table so main-chunk locals stay well below 200.)*
1. **Remote Actions (`onDungeonAction` & `requestGate`)**:
   - **Register `OpenToParty = 0.5` in `requestGate` (`RequestGate.new({ Actions = { ... } })`)** so `"OpenToParty"` passes rate-limit validation!
   - `"CreateFloor"` / `"EnterFloor"`: read optional `entryMode = if body.entryMode == "Solo" or body.entryMode == "Party" then body.entryMode else nil` and pass to `tryEnter(player, floorNumber, nil, entryMode)`.
   - `"OpenToParty"`: call `DungeonRuntimeDomain.openInstanceToParty(current, data, player.UserId)`; on success assign `world = nextWorld` and call `Present.syncRoster()` so all lobby players immediately see the newly opened party with the Dungeon Master's nickname!
2. **State Sync Payload (`buildPayload`)**:
   - Add per-floor `openParties`:
     ```luau
     openParties: {
     	{
     		ownerUserId: number,
     		ownerName: string,      -- owner.DisplayName (fallback owner.Name, fallback "Hunter")
     		playerCount: number,
     		maxPlayers: number,
     		inBossBattle: boolean,  -- runtime.session.barrierActive == true
     	}
     }
     ```
     Include every instance on `floorCfg.floor` where `runtime.entryMode == "Party"`, `not runtime.bossCleared`, `ownerId ~= userId`, `count > 0`, and `count < runtime.session.maxPlayers`, sorted ascending by `ownerUserId`.
     Keep legacy `canJoin` / `joinOwnerUserId` populated from `openParties[1]` for backwards compatibility.
   - Add top-level sync fields for the player's current instance (computed whenever `runtime ~= nil`, regardless of `inBossZone`, so waiting helpers outside the arena also receive the countdown):
     - `instanceEntryMode: string?` (`runtime.entryMode` when inside a dungeon, else `nil`)
     - `isInstanceOwner: boolean` (`ownerId == userId`)
     - `canOpenToParty: boolean` (`isInstanceOwner and runtime.entryMode == "Solo" and floorCfg.entryMode == "Party" and not runtime.bossCleared`)
     - `clearReturnRemainingSec: number` (`if runtime.bossCleared and runtime.clearReturnAt ~= nil then math.max(0, runtime.clearReturnAt - os.clock()) else 0`)

### 4.3 Client UI (`src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`)
1. **Floor Selector Modal (`addRow`)**:
   - Keep `FloorName` + `BossName` on the left of each floor row.
   - Right action buttons:
     - If `floor.entryMode == "Party"`: show **two buttons**: `[Solo Start]` (`CreateFloor { floor, entryMode = "Solo" }`) and `[Party Start]` (`CreateFloor { floor, entryMode = "Party" }`) — both disabled when `locked` or `blocked`.
     - If `floor.entryMode == "Solo"` (B1F): show a single `[Solo Start]` button (`CreateFloor { floor, entryMode = "Solo" }`).
   - **Open Party Sub-Rows (Dungeon Master Nickname)**:
     - Set each floor row's `host.LayoutOrder = floor.floor * 100`.
     - For each entry in `floor.openParties`, render a compact nested card directly under that floor row (same `scroll`, ordered immediately after the floor row via `LayoutOrder = floor.floor * 100 + index`):
       - Displays Dungeon Master nickname (`LocalizationKeys.Dungeon_HostMaster_Label` e.g. `Host: {name}` / `방장: {name}`), optional `In Battle` / `전투 중` crimson tag when `party.inBossBattle == true`, occupancy pill `{count}/{max}`, and `[Join]` PopButton (`JoinFloor { floor = floor.floor, ownerUserId = party.ownerUserId }`).
   - Update `floorSignature` to include `openParties` (`ownerUserId`, `ownerName`, `playerCount`, `inBossBattle`) so rows re-render immediately whenever a solo dungeon flips to Party or a player joins/leaves.
2. **In-Dungeon Live `Solo -> Party` Button**:
   - Place a compact PopButton (`OpenPartyButton`, positioned cleanly next to `menuButton` at top-left: `x = hud.topLeftMarginX + hud.topLeftWidth + 10`, `y = hud.topLeftMarginY`, `width = 210`, `height = hud.topLeftHeight`, variant `"Primary"`).
   - Visible ONLY when `sync.activeFloor ~= nil and sync.canOpenToParty == true`. Clicking fires `actionRemote:FireServer("OpenToParty", {})`.
   - When `sync.activeFloor ~= nil and sync.instanceEntryMode == "Party"` (already open), optionally display a non-interactive emerald status pill (`Dungeon.PartyOpen.Badge`) in that slot so the owner has clear confirmation that helpers can join.
3. **10-Second Boss Clear Return Countdown Banner**:
   - When `sync.activeFloor ~= nil and sync.clearReturnRemainingSec > 0`:
     - Hide `bossPanel` (`bossPanel.Visible = false`) while the clear-return banner is active.
     - Show a prominent top-center gold-rimmed banner (never colliding with `menuButton`, `OpenPartyButton`, touch controls, or `IdleHudController`'s `CarryCageBar` — place at `y = if sync.entryBlockReason == "CarryingCage" then hud.bossTopMarginY + 140 else hud.bossTopMarginY + 12`) showing `LocalizationKeys.Dungeon_ClearReturn_Banner` (`Boss Defeated! Returning to Lobby in {sec}s` / `보스 처치! {sec}초 후 마을로 귀환합니다`), smoothly ticking down locally every `0.25s` and re-syncing on server updates; hide immediately when `activeFloor == nil` or `clearReturnRemainingSec <= 0`.
4. **Localization (`src/localization/WildHunter.csv`)**:
   - Add EN (`Source`) + KO (`ko`) rows:
     - `Dungeon.StartSolo.Btn`: `Solo` / `솔로 시작`
     - `Dungeon.StartParty.Btn`: `Party` / `파티 시작`
     - `Dungeon.HostMaster.Label`: `Master: {name}` / `방장: {name}`
     - `Dungeon.PartyInBattle.Tag`: `Boss Battle` / `보스전 중`
     - `Dungeon.OpenParty.Btn`: `Open Party` / `파티 공개`
     - `Dungeon.PartyOpen.Badge`: `Party Open` / `파티 공개중`
     - `Dungeon.ClearReturn.Banner`: `Boss Defeated! Returning to Lobby in {sec}s` / `보스 처치! {sec}초 후 마을로 귀환합니다`
   - Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/DungeonRuntimeDomain.spec.luau` verifies:
  1. Creating B2F (`Party`-capable) with `requestedMode = "Solo"` starts with `entryMode == "Solo"`, `maxPlayers == 1`, and rejects other joiners with `"SoloInstance"`.
  2. Calling `openInstanceToParty` as the owner converts B2F to `entryMode == "Party"`, `maxPlayers == 4` (even when `barrierActive == true`), allowing another hunter to join cleanly.
  3. `openInstanceToParty` rejects on B1F (`"PartyNotSupported"`), for non-owners (`"NotInstanceOwner"`), and after boss kill (`"BossAlreadyCleared"`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` both exit 0 (including localization audit and zero hardcoded UI strings).
- [x] Zero Roblox engine globals inside `Server/Domain/DungeonRuntimeDomain.luau`.

## 7. Completion Note
- **Done**: `2026-12-15`, `Grok 4.7 High`. `verify.ps1` `PASS 568/568 (72 files)`. Localization `365 -> 372 keys`.
- Party floors create as `Solo` (`maxPlayers = 1`) or `Party` (`nil` stays Party). Solo-only floors ignore a Party request. `openInstanceToParty` converts during `barrierActive` and rejects `PartyNotSupported`, `NotInstanceOwner`, and `BossAlreadyCleared`.
- `OpenToParty = 0.5` is registered. Payload adds `openParties` (Dungeon Master `ownerName`), `isInstanceOwner`, `instanceEntryMode`, `canOpenToParty`, and `clearReturnRemainingSec`. Adapter main-chunk locals stay at 177.
- Floor rows use `LayoutOrder = floor * 100` with party sub-rows, Solo/Party start buttons, the in-dungeon Open Party control, and the ResponsiveCanvas clear-return banner (`bossHudOffsetY + 140` while `CarryingCage`, boss panel hidden).
- Out of scope files were not edited (`DungeonLayoutRules`, `FieldMobDomain`, `DungeonSessionRules`, Excel sheets, Buff Shrine).

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-078.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (no DungeonLayoutRules, FieldMobDomain, DungeonSessionRules, Excel sheets, or Buff Shrine edits).
Support Solo/Party dual creation on Party-capable floors, live Solo->Party conversion (register `OpenToParty = 0.5` in `requestGate.Actions`, allow conversion even during active boss barrier, block after `bossCleared`, keep `DungeonRuntimeAdapter` main-chunk locals well under 200), open party sub-rows (`LayoutOrder = floor.floor * 100` / `+ index`) displaying each Dungeon Master's nickname in DungeonHudController, and the 10-second clear-return countdown banner inside ResponsiveCanvas (offset below `CarryCageBar` when `CarryingCage`, hiding `bossPanel`) with zero hardcoded strings.
After updating src/localization/WildHunter.csv, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update TASK-078.md (Status -> DONE + Completion Note) and Section 6 of docs/CURSOR_SOLO_PROTOCOL.md, and report changed files and test summary concisely.
```
