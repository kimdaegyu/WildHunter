# KDefenceSimulator Reuse Index (`D:\KDefenceSimulator`)

> **Token-Saving Rule**: Never recursively scan `D:\KDefenceSimulator`. Look up the exact module below, read only the target file(s), strip old game coupling, and rewrite tests as Lune `tests/unit/*.spec.luau` specs.

---

## 1. Ready-to-Copy Foundation (`CoreTemplate/`) — PORTED INTO WILDHUNTER
Already extracted and ported into WildHunter's core harness. See `D:\KDefenceSimulator\CoreTemplate\README.ko.md` for reference.

| System | Path (`D:\KDefenceSimulator\...`) | Purpose | WildHunter Ported Location |
|---|---|---|---|
| **DataStore & Session Lock** | `CoreTemplate\server\DocumentService\*`, `CoreTemplate\server\PlayerStore.luau`, `CoreTemplate\server\DataConfig.luau` | `DocumentService v1.2.2` (session lock, retry, auto-save, `BindToClose`, schema migrations) | **Ported**: `src/ServerStorage/Packages/DocumentService/`, `src/ServerScriptService/Server/Core/{DataConfig,PlayerStore}.luau` |
| **Localization** | `CoreTemplate\shared\Localization.luau`, `CoreTemplate\localization\CoreStrings.csv` | Multi-locale lookup, UI binding, live locale switch, English fallback | **Ported**: `src/ReplicatedStorage/Core/Localization.luau`, `src/localization/WildHunter.csv`, `scripts/sync_localization.py` |
| **Excel Table Pipeline** | `CoreTemplate\shared\TableData.luau`, `CoreTemplate\tools\sync_tables.py` | `.xlsx` -> UTF-8 CSV `.txt` -> Rojo `StringValue` | **Ported**: `src/ReplicatedStorage/Core/{CsvParser,TableData}.luau`, `scripts/sync_tables.py` |
| **Item Icon Atlas** | `CoreTemplate\shared\ItemIconUtil.luau`, `CoreTemplate\tools\build_item_icons.py` | Packs icons into 1024×1024 PNG atlases + Luau slot tables | **Ported & Generalized**: `src/ReplicatedStorage/Core/{AtlasLayoutRules,AtlasUtil,ItemIconUtil,MonsterIconUtil}.luau`, `scripts/build_atlases.py`, `assets/atlases/atlas-config.json` |

---

## 2. Server Stability, Security & Data Hardening
Proven modules hardened during live/load testing.

| Module | Path (`D:\KDefenceSimulator\...`) | Role | Reuse Notes |
|---|---|---|---|
| **Request Rate Gate** | `src\ServerScriptService\Services\RequestGate.luau` | Per-player remote throttling & burst cap | Essential for hack-and-slash attack/egg-hatch remotes |
| **Bounded Cache** | `src\ReplicatedStorage\Shared\Util\BoundedCache.luau` | Memory-capped LRU/TTL cache | Prevents server memory leaks |
| **Save Gate / Codec** | `src\ServerScriptService\Services\PlayerDataSaveGate.luau`, `src\ReplicatedStorage\Shared\PlayerDataStorageCodec.luau` | Save race guard & compact storage codec | Refer to if save payload grows large |
| **Player Data Backup** | `src\ServerScriptService\Services\PlayerDataBackup.luau` | Recovery/backup snapshot helpers | Reference for production hardening |
| **Session Lifecycle Trackers** | `src\ServerScriptService\Services\DepartureLedger.luau`, `src\ServerScriptService\Services\OpenRecordTracker.luau` | Safe leave/rejoin and open document tracking | Pair with `DocumentService` |
| **API Usage Meter** | `src\ServerScriptService\Services\ApiUsageMeter.luau` | Tracks DataStore/MemoryStore API budget | Useful before launch load tests |
| **Graceful Server Update** | `src\ReplicatedStorage\Shared\ServerUpdateRules.luau`, `src\ServerScriptService\Services\ServerUpdateService.luau` | Soft-shutdown & reconnect flow | Useful for live ops updates |

---

## 3. Monetization, Economy & Retention
Directly reusable patterns for Roblox F2P retention and idle loops.

| Module | Path (`D:\KDefenceSimulator\...`) | Role | Reuse Notes |
|---|---|---|---|
| **Idempotent Receipts** | `src\ReplicatedStorage\Shared\ReceiptLedger.luau`, `src\ReplicatedStorage\Shared\ReceiptAuditRules.luau`, `src\ServerScriptService\Services\ReceiptService.luau` | Prevents duplicate/lost Robux `ProcessReceipt` grants | High priority before enabling DevProducts |
| **Gacha / Egg Hatch Rules** | `src\ReplicatedStorage\Shared\Gacha.luau`, `src\ServerScriptService\Services\GachaService.luau` | Weighted table rolls & pity logic | Great reference for WildHunter egg hatching |
| **Daily / Pass / Shop** | `src\ReplicatedStorage\Shared\DailyReward.luau`, `src\ReplicatedStorage\Shared\PassProgress.luau`, `src\ReplicatedStorage\Shared\ShopPurchase.luau` | Login streaks, season pass, shop validation | Adapt directly to WildHunter economy |
| **Badge Retry** | `src\ReplicatedStorage\Shared\BadgeAwardRetry.luau` | Safe badge awarding with retry backoff | Use for boss first-clear / rare egg badges |
| **Titles / Achievements** | `src\ReplicatedStorage\Shared\TitleRules.luau`, `src\ReplicatedStorage\Shared\TitleProgress.luau` | Unlockable overhead hunter titles | Great social flex for Roblox lobbies |

---

## 4. Combat, High-Density Mob Sync & Feel (Hack-and-Slash + Boss)
High-value references for both Diablo-style mob swarms and Monster Hunter boss combat.

| Module | Path (`D:\KDefenceSimulator\...`) | Role | Reuse Notes |
|---|---|---|---|
| **Compact Mob Motion Sync** | `src\ReplicatedStorage\Shared\Util\UnitMotionCodec.luau`, `src\ReplicatedStorage\Shared\Util\UnitMotionBuffer.luau`, `src\ServerScriptService\Services\UnitMotionService.luau`, `src\ReplicatedStorage\Controllers\UnitMotionController.luau` | Binary/buffer encoding over `UnreliableRemoteEvent` + client smoothing | **Top pick** for syncing 20–60 field mobs with low bandwidth |
| **Sound Voice Budget** | `src\ReplicatedStorage\Shared\Util\SoundVoiceBudget.luau`, `src\ReplicatedStorage\Shared\Util\RaidSoundPolicy.luau`, `src\ReplicatedStorage\Controllers\SoundManager.luau` | Caps simultaneous hit/SFX voices so AoE combat doesn't clip audio | **Top pick** for hack-and-slash AoE feedback |
| **Boss & Spatial Rules** | `src\ReplicatedStorage\Shared\Util\BossRules.luau`, `src\ReplicatedStorage\Shared\Util\CollisionRules.luau`, `src\ReplicatedStorage\Shared\Util\FacingUtil.luau` | Boss spacing, facing angles, lightweight collision rules | Reference for boss arena & mob spacing |
| **Combat Feel / VFX / UI** | `src\ReplicatedStorage\Controllers\DamageTextController.luau`, `src\ReplicatedStorage\Controllers\HealthBarController.luau`, `src\ReplicatedStorage\Shared\Util\UnitFlashVFX.luau`, `src\ReplicatedStorage\Shared\Util\CombatVFXUtil.luau`, `src\ReplicatedStorage\Shared\Util\WorldVFXUtil.luau` | Floating damage numbers, hit flash, health bars, pooled VFX | Adapt for Diablo hit feel & weakpoint crits |
| **Rig & Animation Helpers** | `src\ReplicatedStorage\Shared\Util\R15RigUtil.luau`, `src\ReplicatedStorage\Shared\Util\UnitAnimationUtil.luau` | R15 rig safety & animation track helpers | Reference alongside `docs/ASSET_SPEC.md` |
| **Element / Status Rules** | `src\ReplicatedStorage\Shared\Util\ElementRules.luau`, `src\ServerScriptService\Services\StatusEffectService.luau` | Elemental multipliers & status durations | Reference for boss elements/ailments |
| **Combat Diagnostics** | `src\ReplicatedStorage\Shared\Util\CombatDiagnostics.luau`, `src\ReplicatedStorage\Shared\Util\CombatDiagnosticStats.luau` | DPS / tick / bottleneck telemetry | Useful for balance & performance checks |

---

## 5. Lobby, Party, Teleport, UI & Live-Ops

| Module | Path (`D:\KDefenceSimulator\...`) | Role | Reuse Notes |
|---|---|---|---|
| **Place Teleport & Session** | `src\ServerScriptService\Services\PlaceTeleportUtil.luau`, `src\ReplicatedStorage\Shared\GamePlaceSessionRules.luau` | Safe multi-place teleport & admission | Useful if Boss Arena uses reserved servers |
| **Boss Party / Raid Flow** | `src\ReplicatedStorage\Shared\RaidPartyRules.luau`, `src\ReplicatedStorage\Shared\RaidSettlementRules.luau`, `src\ReplicatedStorage\Shared\Util\RaidDamageBoard.luau` | Party formation, settlement, DPS leaderboard | Great match for co-op Monster Hunter boss hunts |
| **UI & Viewport Helpers** | `src\ReplicatedStorage\Shared\Util\SafeHudPlacement.luau`, `src\ReplicatedStorage\Shared\Util\DesignViewport.luau`, `src\ReplicatedStorage\Shared\Util\InputMode.luau`, `src\ReplicatedStorage\Shared\Util\ThumbnailCache.luau`, `src\ReplicatedStorage\Shared\Util\CurrencyUtil.luau`, `src\ReplicatedStorage\Shared\Util\TimeUtil.luau` | Responsive HUD scaling, PC/Mobile/Console input detection, currency formatting | Direct pure/UI utility reuse |
| **Reward Fly Feedback** | `src\ReplicatedStorage\Shared\RewardFlyLedger.luau`, `src\ReplicatedStorage\Controllers\RewardFlyController.luau` | Loot/coin flying to HUD animation | Great for idle & mob-drop dopamine feedback |
| **Settings / Notifications** | `src\ReplicatedStorage\Shared\SettingsRules.luau`, `src\ReplicatedStorage\Shared\NotificationRules.luau` | Reduced-VFX / audio toggles & toast queue | Reduced-VFX option is key for mobile performance |
| **Analytics & Live Config** | `src\ReplicatedStorage\Shared\AnalyticsEventRules.luau`, `src\ReplicatedStorage\Shared\OperationConfigRules.luau`, `src\ReplicatedStorage\Shared\AdminOperationRules.luau` | Custom funnel events & remote live tuning | Useful for retention analytics |
| **Localization Audit** | `src\ReplicatedStorage\Shared\UILocalizationAudit.luau` | Detects untranslated UI strings | Automated QA check |

---

## 6. High-Value Postmortems & Architecture Docs (`docs/`)
Read selectively when designing the matching WildHunter subsystem to avoid repeating past pitfalls:
- `docs\GhostRush-DataStore-Stability-Implementation.ko.md` — DataStore save race & session-lock hardening.
- `docs\GhostRush-Server-Memory-Architecture-Diagnosis.ko.txt` — Server memory leak patterns & bounded cache fixes.
- `docs\Unit-Network-Review.ko.txt` & `docs\Unit-Motion-Smoothing.ko.md` — Multi-entity replication bandwidth optimization.
- `docs\GhostRush-API-Cost-Audit.ko.md` — Roblox DataStore/MemoryStore API budget lessons.
- `docs\GhostRush-Options-ReducedVFX.ko.md` — Mobile VFX quality scaling.

---

## 7. Do NOT Port (Obsolete / Wrong Genre)
- `scripts/tests/run-*.ps1` (string-concatenation `luau.exe` hacks) -> WildHunter uses unified Lune `scripts/run-tests.luau`.
- Tower-defense-specific systems: `PlacementManager`, `DeckService`, `SmartSummon*`, `TowerTier*`, `Sweep*`, `ElementDungeon*`.
