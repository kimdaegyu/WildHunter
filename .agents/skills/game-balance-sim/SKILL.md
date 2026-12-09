---
name: game-balance-sim
description: >-
  Write and run deterministic Lune simulation tests under tests/sim/ to validate
  WildHunter's idle capture-cage taming curve, hack-and-slash farming DPS/drops, and
  Monster Hunter boss attack/dodge timing windows.
---

# Game Balance & Combat Simulator

Use this skill when tuning numbers across WildHunter's three pillars or adding new zones, capture cages, weapons, or bosses.

## Simulation Domains (`tests/sim/`)
1. **Idle Economy Progression (`tests/sim/IdleProgression.spec.luau`)**:
   - Simulate player earnings at `t = 5m, 30m, 2h, 24h` (active + offline cap).
   - Assert monotonic progression, no NaN/Inf inflation explosions, and reasonable time-to-first-upgrade (<2 min for Roblox retention).
   - Verify capture cage rarity weights sum to `1.0` and pity thresholds trigger deterministically.
2. **Hack-and-Slash Clear Speed (`tests/sim/FieldFarming.spec.luau`)**:
   - Simulate clearing a zone wave (20–50 mobs) with tier-appropriate gear & idle multipliers.
   - Assert Time-To-Kill (TTK) stays within snappy Diablo-like target bands (e.g., normal mob 1–3 hits, elite 4–8 hits).
3. **Boss Combat Timelines (`tests/sim/BossTimelines.spec.luau`)**:
   - Feed pure-data boss attack timelines (`telegraphAt`, `hitStart`, `hitEnd`, `recoveryEnd`) and player dodge/combo timelines (`iFrameStart`, `iFrameEnd`, `dodgeCancel`).
   - Assert every boss attack has a human-reactable telegraph window (e.g., >= 0.45s for heavy attacks) and a valid punish/dodge window.

## Execution
```powershell
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter sim
```
