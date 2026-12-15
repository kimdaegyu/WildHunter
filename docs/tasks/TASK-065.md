# TASK-065: Sum Special Lifesteal from Actual HP Lost

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
Special (`Q`) lifesteal uses the HP each target actually lost. Field AoE sums that HP across every hit monster, and overkill past remaining HP does not increase the heal.

## 2. Design (기획)
`LifestealPct = 0.1` is still 10%. The damage basis changes from the swing's computed damage to **actual HP lost**.

```
hpLost = min(remainingHp, incomingDamage)   -- 0 if remainingHp <= 0 or incomingDamage <= 0
tickHealRaw = sum(hpLost_i) * LifestealPct
```

Examples at `LifestealPct = 0.1`:
- One monster with 300 HP left, swing damage 1000 → HP lost 300 → heal raw `30`.
- Three monsters lose 300, 400, and 200 → heal raw `(300+400+200) * 0.1 = 90`.
- Zero field monsters in range → heal `0`.

Keep the existing tick cap and MaxHealth clamp:
```
heal = min(tickHealRaw, MaxHealth * LifestealMaxHealPctOfMaxHp / HitCount, MaxHealth - Health)
```

Target rules:
1. Field mobs: after the cleave, sum each hit mob's `hpLost`.
2. Boss: HP lost is `previousHp - nextHp` after the accepted boss hit. A rejected / already-dead boss hit heals `0`.
3. Lobby PVP: HP lost is the defender Humanoid HP drop after `TakeDamage`.
4. Training dummy has no HP pool, so dummy Special still uses the resolved swing damage.
5. Evade, non-Special, cheat-zero damage, dead attacker, or missing Humanoid still heal `0`.

## 3. Scope & Files
### Create / Modify
- `docs/tasks/TASK-065.md`
- `docs/tasks/TASK-064.md` (lifesteal design note only; mark the old one-heal-per-swing rule superseded)
- `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau`
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
- `tests/unit/CombatSessionDomain.spec.luau`
- `tests/unit/FieldMobDomain.spec.luau`

### Out of Scope (Do NOT touch)
- `docs/GDD.md`, `docs/DATA_SCHEMA.md`, `docs/ARCHITECTURE.md`, `docs/ASSET_SPEC.md`, `docs/UI_GUIDELINES.md`
- `WeaponMoveDataSheet` / `LifestealPct` values, `ConstDataSheet` cap, localization keys
- Gauge, Tackle removal, HUD buttons, animation catalog
- Field `appliedDamage` broadcast value (keep the swing damage number; lifesteal uses `hpLost`)
- `BossCombatFSM.appliedHpDamage` threat math

## 4. Specification & Data Contracts

### 4.1 Pure helpers
```luau
-- min(remainingHp, incomingDamage). Non-finite, remainingHp <= 0, or incomingDamage <= 0 → 0.
function CombatSessionDomain.actualHpLost(remainingHp: number, incomingDamage: number): number

-- Sum of finite values > 0. Empty / non-table → 0.
function CombatSessionDomain.sumActualHpLost(values: { number }): number
```
`computeSpecialLifesteal` stays `damage * clamp(pct, 0, 1)` for Special, non-evaded, finite damage `> 0`. Runtime passes **summed actual HP lost** as `damage`.

### 4.2 Field cleave
```luau
-- MobHitEntry
hpLost: number, -- actual HP removed from that mob this hit

-- CleaveOutcome
totalHpLost: number, -- sum of hits[].hpLost
```
`appliedDamage` stays the incoming swing damage. `hpLost = actualHpLost(previousHp, cmd.damage)`.

### 4.3 Adapters
```luau
-- DungeonRuntimeAdapter.applyPlayerMobCleave returns (killedCount, totalHpLost)
-- Early failure returns 0, 0.

-- DungeonRuntimeAdapter.applyPlayerBossHit returns (accepted, hpLost)
-- hpLost = max(0, previousBossHp - nextBossHp). Failure returns false, 0.
```
`CombatRuntimeAdapter`:
1. Field: cleave first, then `applySpecialLifesteal(..., totalHpLost, evaded)`.
2. Boss: apply the boss hit first, then heal from returned `hpLost`.
3. PVP: `TakeDamage` first, then heal from the defender HP drop.
4. Dummy: keep healing from resolved swing damage.
5. Existing tick cap, MaxHealth clamp, and `Lifesteal` popup stay.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `actualHpLost(300, 1000) == 300`; remaining `0` / NaN / negative incoming → `0`.
- [x] `sumActualHpLost({300, 400, 200}) == 900`; Special heal from that sum at `0.1` is `90`.
- [x] Field cleave: overkill records `hpLost` equal to remaining HP; two wounded mobs sum `totalHpLost`.
- [x] Existing `appliedDamage` field-cleave assertions stay unchanged.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/` and `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-065.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Result
- `verify.ps1` PASS `492/492` (67 files).
- Special lifesteal now uses actual HP lost. Field AoE sums each hit monster. Overkill past remaining HP is ignored (`300` HP left vs `1000` damage → heal raw `30` at `0.1`).
- Boss and lobby PVP use the same HP-lost basis. Dummy Special still uses resolved swing damage because the dummy has no HP pool.
- Tick cap, MaxHealth clamp, and `Combat.Lifesteal.Popup` are unchanged.
