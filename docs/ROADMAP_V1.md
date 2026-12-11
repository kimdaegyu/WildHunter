# WildHunter — V1 Production Roadmap (Zone 1 Vertical Slice)

> **Goal**: Evolve the verified M1–M5 whitebox foundation (`TASK-001`–`TASK-023`) into a launch-ready **Zone 1 (B1F) Vertical Slice** with real 3D models, animations, VFX, balanced economy, production UI, and onboarding.
> **Confirmed Design Decisions (Phase 0)**:
> - **Combat Benchmark**: **Monster Hunter: World** tactile action feel (Greatsword 3-stage Charged Slash chain + Shoulder Tackle super-armor + Hitstop + mutual charging clashes + player Launch/Knockdown; Boss uses hunched-forward bipedal gorilla/werewolf silhouette for R15 ground head-sniping at `3.5–6.5` studs, with distinct grounded `Stun` vs flat-on-floor `Knockdown` poses) driven by precision columns in `src/ReplicatedStorage/Shared/Table/*.xlsx`.
> - **Accessories**: 5 Slots (`RingL`, `RingR`, `EarringL`, `EarringR`, `Necklace`).
> - **Inventory / Monster Cleanup**: **Dismantle (분해)** only (single + grade-batch dismantle + `Lock` protection; no fusion in V1).
> - **Art / Animation Pipeline**: Assets are not yet authored -> build whitebox-safe contracts & hooks first (Phases 1–3) so art can be produced incrementally in parallel and dropped into `ServerStorage/Prefabs/`, Animation tables, VFX folders, and Atlases with zero gameplay code rewrites (Phase 4).

---

## Master Phase & Ticket Plan (`TASK-024` – `TASK-039`)

### Phase 0 — Design, Schema & Asset Contracts *(DONE)*
- Updated [`docs/GDD.md`](GDD.md): Training Dummy 5-stud auto-train & Space exit, Capture Cage carry/auto-return/dungeon & PVP lock, Pen owner portrait/tier visuals/roaming/Best Deploy/Dismantle, Boss drop Lobby broadcast, Zone 1 flow, Combat Hit/Launch/Knockdown states.
- Updated [`docs/DATA_SCHEMA.md`](DATA_SCHEMA.md): New `ConstDataSheet` tuning keys, `MonsterDataSheet.GoldDrop`, `FacilityUpgradeDataSheet.PenPrefabName`, and **Persistence Schema v4 Contract** (`carryingCage`, `cageInventory`, `locked`).
- Updated [`docs/ASSET_SPEC.md`](ASSET_SPEC.md): Zone 1 3D Prefab, Animation Clip + Keyframe Marker, VFX, and 2D Atlas checklists.

---

### Phase 1 — Core Lobby Growth & Capture Cage Carry Loop *(Pure Logic -> Adapters)*
| Ticket | Scope | Layer | Status |
|---|---|---|---|
| **TASK-024** | `DataConfig` Schema v4 (`carryingCage`, `cageInventory`, `locked`), `CageCarryRules` (carry/place/store + Dungeon/PVP lock), `DismantleRules` (monster & gear refund + lock guard), `PenIdleRules.deployBest` | Pure Logic + Lune | `DONE` |
| **TASK-025** | `DummyAutoTrainRules` (5-stud zone entry, mastery/sec rate, Space exit + right 5-stud offset) & `IdleSessionDomain` wiring (carry, cage inventory, best deploy, monster dismantle) | Pure Logic + Lune | `DONE` |
| **TASK-026** | 1F Lobby 3D Clickable Upgrade Signboards (`PenUpgradeSign` & `DummyUpgradeSign` `SurfaceGui` buttons), Floating Circular Owner Roblox Avatar Portrait (`OwnerAvatarBillboard`), & Dummy 5-Stud Auto-Train + Space Exit | Pure Rules + Adapters + Client | `DONE` |
| **TASK-026B** | Capture Cage Carry Runtime (`CarryingCage` overhead visual/state, Boss drop carry & auto-return, dungeon mob/boss aggro immunity, Pen place/store actions & Dungeon/PVP entry lock) | Adapters + Client | `DONE` |
| **TASK-027** | Pen World Upgrades: level-tiered Pen Prefab swapping (`PenPrefabName`), autonomous Pen beast roaming (Wander), 1s floating Gold income feedback | Pure Rules + Adapters + Client | `DONE` |

*Parallel Art Track (Start during Phase 1)*: Begin **Lobby Props** (`TrainingDummy_Lv1..5`, `PenFence_Lv1..5`, `CaptureCage_G1..5`) and **Player CarryCage + Idle/Walk** animations (`docs/ASSET_SPEC.md` §6.1–6.2).

---

### Phase 2 — Production Inventory, Boss Drops, Lobby Broadcast & Zone 1 Balance
| Ticket | Scope | Layer | Status |
|---|---|---|---|
| **TASK-028** | Equipment & Cage Inventory Domain (`EquipmentSessionDomain` gear dismantle + lock toggle + batch dismantle by grade) & Boss Drop Lobby Broadcast (`LobbyDropBroadcastMinGrade >= 4`) | Pure Logic + Adapters | `DONE` |
| **TASK-029** | Zone 1 Official Balance Tables (`MonsterDataSheet.GoldDrop`, `FacilityUpgradeDataSheet.PenPrefabName`, `ConstDataSheet` V1 keys) + `GoldDrop` Runtime Wiring + Lune 5m/15m/30m Economy & Farming Simulation (`tests/sim/`) | Excel + Pure Logic + Sim Tests | `DONE` |

*Parallel Art Track (Start during Phase 2)*: Begin **Zone 1 Weapons (4)**, **Zone 1 Field Mobs (2–3)**, **Zone 1 Boss + Breakable Parts**, and **2D Icon PNGs** (`ItemIcons`, `MonsterIcons`, `EquipIcons`).

---

### Phase 3 — Monster Hunter: World Precision Combat & Zone 1 (B1F) Official Map
| Ticket | Scope | Layer | Status |
|---|---|---|---|
| **TASK-030** | MHW Precision Combat Tables & Core Rules: extend `WeaponMoveDataSheet`, `BossPatternDataSheet`, `MonsterDataSheet` columns (`Charge3`/True Charged Slash, `Tackle` super-armor, `Overcharge`, `HitstopSec`, `MoveStart/End`, `TrackStopSec`, `ImpactType`/`KnockbackDist`/`LaunchHeight`, `StunDurationSec`/`KnockdownDurationSec`, `EnrageHpRatio`, `RequiredUnbrokenPart`) + `CombatCcRules` (`Hitstun`/`Launch`/`Knockdown`/`Getup` i-frame) + Lune Boss Clash Sim | Excel + Pure Logic + Sim | `DONE` |
| **TASK-030B** | MHW Combat Runtime Adapter & Client Feel: Greatsword 3-stage charge + Tackle super-armor + Hitstop freeze + Boss directional charge lunges + Player Launch/Knockdown physics & Boss distinct `Stun` (crouched groggy) vs `Knockdown` (floor-toppled) state hooks | Adapters + Client | `DONE` |
| **TASK-031** | Zone 1 (B1F) Official Spatial Layout: Warp Arrival Point -> Field Mob Hunting Zone -> Boss Entrance Zone (gate + info/drop preview + boss-death respawn) -> Boss Arena | Rules + Adapters | `DONE` |

*Parallel Art Track (Start during Phase 3)*: Author **MHW Combat Animations** (Greatsword 3-stage charge + `Tackle`, Player `Hit`/`Launch`/`Knockdown`/`Getup`, Hunched Gorilla/Werewolf Boss `Idle`/`Walk`/`Charge`/`Slam` with head at `3.5–6.5` studs, separate `_Stun_Enter/Loop/Exit` vs `_Knockdown_Enter/Loop/Exit`) and **VFX Prefabs** (`docs/ASSET_SPEC.md` §6.3).

---

### Phase 4 — Real 3D Models, Animations, VFX & 2D Atlas Integration
| Ticket | Scope | Layer | Status |
|---|---|---|---|
| **TASK-032** | Prefab Swap & Asset Registry: Drop real 3D Models (Weapons, Dummy, Pen Fences, Cages, Zone 1 Mobs, Boss + Parts, Map Gates) into `ServerStorage/Prefabs/` with whitebox fallback | Rules + Registry + Adapters | `DONE` |
| **TASK-033** | Animation Keyframe Marker Binding: Wire real Player (Combat, CC, CarryCage, DummyAuto) & Monster/Boss clips via `KeyframeMarkerReached` (`HitStart`/`HitEnd`/`IFrameStart`/`Telegraph`/`SFX`) | Rules + Core + Adapters | `DONE` |
| **TASK-034** | Production VFX & 2D Atlas Pack: Hit/Crit/WeakPoint/PartBreak, Boss Telegraphs, Cage G1–G5 Aura/Smoke, Hatch/Upgrade/Warp VFX (`Reduced VFX` aware) + `EquipIcons` Atlas & `scripts/sync-content.ps1 -AtlasesOnly` | Rules + Client + Atlases | `DONE` |

---

### Phase 4.5 — MHW 4-Part Boss Combat, Restraint Seals & Multi-Hit Volume *(Pre-Art-Test Gate)*
| Ticket | Scope | Layer | Status |
|---|---|---|---|
| **TASK-035** | MHW Boss 4-Part Combat Core (`Head` Stun / `Leg` Knockdown / `Back` Armor-Softening / `Tail` Seal), `PartBreak` Stagger, Broken-Part Pattern Weakening, Party-Wide Break Rewards, `BossHitboxRules` (1-Hit-1-Part Volume Priority) & Multi-Hit Tick Validation (`attackSerial` + `hitIndex`) | Excel + Pure Logic + Sim | `DONE` |
| **TASK-035B** | MHW Boss 4-Part Runtime & Visceral Feel: R15 Multi-Part `GetPartBoundsInBox` Overlap Hit Detection, Multi-Hit Tick Client/Server Wiring, 3-Part Restraint Seal VFX (`VFX_Seal_HeadCrown`/`BackChains`/`TailShackle`) Shatter Without Mesh Shrinking, Visceral `PartBreak` Stagger Package (Hitstop + VFX + SFX + Shake + Toast), Party Break Drops & Optional `LowerTorso` Tail `Motor6D` Procedural Sway | Adapters + Client + Loc | `DONE` |

> **STOP GATE (After `TASK-035B` passes `scripts/verify.ps1`)**: **Pause further implementation before Phase 5 UI** and request user **Tripo 3D modeling + Blender tail split + Roblox Studio Avatar Auto-Setup (R15) + NoCapMoCap animations** (hunched gorilla-walk `Idle`/`Walk`, `PartBreak`, `Stun`, `Knockdown`) for a live Roblox Studio boss-combat verification test.

---

### Phase 5 — Production UI Pass (Style 1, Cross-Platform Responsive)
| Ticket | Scope | Layer | Status |
|---|---|---|---|
| **TASK-036** | Production HUD & Lobby Announcements: Dummy `+Mastery/s` banner, Pen `+Gold/s` & Owner UI, CarryCage guidance prompt, Lobby Rare Drop broadcast toast | Client UI + Loc | `PLANNED` |
| **TASK-037** | Production Inventory, Equip, Craft & Dismantle Modals: Equipment tabs (Weapon/Armor 8-part/Accessory 5-slot) + Cage Inventory tab + Stat Comparison + Lock & Batch Dismantle + Pen Best Deploy UI | Client UI + Loc | `PLANNED` |
| **TASK-038** | Production Dungeon Entry & Shop Modals: Zone 1 Floor/Boss info + Drop Preview + Entry Lock reason banner, Gold Shop & Upgrade/Boost hooks (`ResponsiveCanvas` mobile/tablet/PC QA) | Client UI + Loc | `PLANNED` |

---

### Phase 6 — Onboarding, Optimization & Zone 1 Launch QA
| Ticket | Scope | Layer | Status |
|---|---|---|---|
| **TASK-039** | 3-Minute FTUE Onboarding Guide (floor beam + starter steps), Offline Gold Claim Popup, Playtime Rewards, 12-Player Lobby Distance Culling / VFX Pooling, Full Multiplayer Smoke QA | Domain + Client + QA | `PLANNED` |

---

## Verification Policy
- Every ticket (`TASK-024`–`TASK-039`) MUST pass `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` before handoff.
- After any `.xlsx`, `.csv`, or Atlas PNG change, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` first.
