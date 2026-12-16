# TASK-092: Calm Upright Pen Boss Locomotion

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Tamed 1F Pen bosses play calm upright bipedal idle/walk clips (`Boss_Pen_Idle`, `Boss_Pen_Walk`) and never fall back to the aggressive dungeon `Boss_AshWyvern_Idle` / `Boss_Pen` combat locomotion.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/AnimationContractRules.luau`
- `src/ReplicatedStorage/Animations/Boss.model.json`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/MobR15AnimFallback.luau`
- `tests/unit/AnimationContractRules.spec.luau`

### Out of Scope (Do NOT touch)
- Dungeon combat boss animations, `DungeonRuntimeAdapter.luau`, `PenWorldRules.luau`, `LobbyWhiteboxAdapter.luau`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `resolvePenCompanionClips` returns `Boss_Pen_Walk` / `Boss_Pen_Idle` for bosses and does not return `Boss_AshWyvern_Walk`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

`verify.ps1` PASS 593/593 (74 files). Pen bosses use `Boss_Pen_Idle` (1.8s, Idle) and `Boss_Pen_Walk` (1.0s, Movement). Dungeon `Boss_AshWyvern_*` clips are unchanged. Localization stays `387` keys. DataStore schema is unchanged.
