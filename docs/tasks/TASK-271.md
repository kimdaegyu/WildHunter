# TASK-271: 4-Stage Pull-Up Workout Sequence (Jump -> Hang Pause -> 90–150s Loop -> Drop -> Patrol) & Back-Facing Orientation

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server/client 4-stage sequence synchronization, arrival/end timeline anchoring, orientation reversal, and procedural fallback)*
- **Fallback Escalation**: Owned directly by Antigravity (`Gemini Neon`).
- **Status**: DONE (full verification 1266/1266 across 127 files, exit 0)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Upgrade the 1F Gym Lv.15 Pull-Up Bar station (`Station 20`) so monsters turn their **back to the Gym entrance** (`yaw = math.pi`, facing `+Z` rear wall) and perform the full 4-stage choreography: **jump up to hang (`Enter`) → brief hang pause (`HangPause`) → repeating pull-ups for `90–150` seconds (`Loop`) → drop back down (`Exit`) → resume yellow-track patrol**.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PenWorkoutRules.luau`
- `src/ServerScriptService/Server/Adapters/PenWorkoutAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/PenWorkoutDriver.luau`
- `tests/unit/PenWorkoutRules.spec.luau`
- `tests/unit/GymExerciseRules.spec.luau`

### Out of Scope (Do NOT touch)
- Mixamo FBX conversion/publishing (`TASK-270`, owned by Codex `GPT-6.3 Astra`)
- `Boss.model.json` and `BossAnimationDataSheet.xlsx` ID/duration registration (`TASK-272`, owned by Cursor `Grok 4.7 High`)
- `CompanionGradeVisualRules.luau` or `PenWorldController.client.luau`

## 3. Reference (Optional — KDS Reuse)
- Builds directly on `TASK-267` (`Station 20`, `row = "Back"`, `unlockPenLevel = 15`).

## 4. Specification & Data Contracts

### A. Pure Pull-Up Sequence Rules (`PenWorkoutRules.luau`)
1. **Back-Facing Orientation**:
   - Station `20` (`BACK_STATION_SPECS`, `row = "Back"`): change `yaw` from `0` to **`math.pi`** so monsters face the `+Z` rear wall with their backs to the `-Z` Gym entrance.
2. **Constants & Clip Names**:
   - `Rules.PULL_UP_MIN_LOOP_SEC = 90`
   - `Rules.PULL_UP_MAX_LOOP_SEC = 150`
   - `Rules.PULL_UP_ENTER_SEC = 1.6`
   - `Rules.PULL_UP_HANG_PAUSE_SEC = 1.2`
   - `Rules.PULL_UP_EXIT_SEC = 1.5`
   - `Rules.PULL_UP_CLIP_ENTER = "Boss_Gym_PullUp_Enter"`
   - `Rules.PULL_UP_CLIP_LOOP = "Boss_Gym_PullUp_Loop"`
   - `Rules.PULL_UP_CLIP_EXIT = "Boss_Gym_PullUp_Exit"`
   - Update `pickClipForStation("PullUp", ...)` to return `Rules.PULL_UP_CLIP_LOOP, "PullUpBar"`.
3. **Duration Roll & 4-Stage Evaluator**:
   ```luau
   export type PullUpStage = "Approach" | "Enter" | "HangPause" | "Loop" | "Exit" | "Done"

   function Rules.rollPullUpLoopSec(roll: number): number
   function Rules.pullUpStage(
       now: number,
       arrivedAt: number,
       gymEnd: number,
       enterSec: number?,
       hangPauseSec: number?,
       exitSec: number?,
       cycleSec: number?
   ): (PullUpStage, number, number)
   ```
   - `rollPullUpLoopSec(roll)` returns integer seconds in `[90, 150]` (`90 + clamp(floor(safeRoll * 61), 0, 60)`).
   - `pickStation`: when chosen `kind == "PullUp"`, set `durationSec = Rules.rollPullUpLoopSec(rollDuration)` (`90..150`).
   - `pullUpStage(now, arrivedAt, gymEnd, enterSec, hangPauseSec, exitSec, cycleSec)`:
     - Anchors `Enter` + `HangPause` to `arrivedAt` (so arrival travel time never skips the jump-to-hang intro!) and anchors `Exit` to the final `exitSec` ending at `gymEnd` (so the monster always drops cleanly to the floor right before patrol resumes!).
     - If `now >= gymEnd` -> `"Done", 0, 0`.
     - If `now < arrivedAt` -> `"Approach", 0, 0`.
     - `exitStart = math.max(arrivedAt, gymEnd - safeExit)`:
       - If `now >= exitStart` -> `"Exit", 0, clamp((now - exitStart) / safeExit, 0, 1)`.
     - `elapsed = now - arrivedAt`:
       - If `elapsed < safeEnter` -> `"Enter", 0, clamp(elapsed / safeEnter, 0, 1)`.
       - If `elapsed < safeEnter + safeHang` -> `"HangPause", 0, clamp((elapsed - safeEnter) / safeHang, 0, 1)`.
       - Otherwise -> `loopElapsed = elapsed - safeEnter - safeHang`, `cycles = loopElapsed / safeCycle`, return `"Loop", math.floor(cycles) + 1, cycles % 1`.

### B. Server Reservation (`PenWorkoutAdapter.luau`)
- For `plan.kind == "PullUp"`:
  - Resolve `enterSec` from `BossAnimationDataSheet` (`Boss_Gym_PullUp_Enter`, fallback `Rules.PULL_UP_ENTER_SEC`).
  - Resolve `loopPeriod, sfxCue` from `BossAnimationDataSheet` (`Boss_Gym_PullUp_Loop`, fallback `2.2, "BossSwing"`).
  - Resolve `exitSec` from `BossAnimationDataSheet` (`Boss_Gym_PullUp_Exit`, fallback `Rules.PULL_UP_EXIT_SEC`).
  - `hangSec = Rules.PULL_UP_HANG_PAUSE_SEC` (`1.2`).
  - `loopSec = plan.durationSec` (`90..150`).
  - `totalDuration = Rules.approach + enterSec + hangSec + loopSec + exitSec`.
  - Replicate `GymEnterSec`, `GymHangSec`, `GymExitSec` attributes alongside `GymStart`, `GymPeriod`, `GymDuration`, `GymClip = "Boss_Gym_PullUp_Loop"`, `GymProp = "PullUpBar"`, `GymEnd = start + totalDuration`.
  - Clear `GymEnterSec`, `GymHangSec`, `GymExitSec` when reservation expires or cancels.

### C. Client 4-Stage Pull-Up Driver (`PenWorkoutDriver.luau`)
- When a monster arrives at Station `20` (`propType == "PullUpBar"`):
  - Record `s.arrivedAt = now` once on session init.
  - Read `enterSec`, `hangSec`, `exitSec`, `gymEnd` from part attributes (with safe `Rules` fallbacks).
  - Evaluate `stage, rep, u = Rules.pullUpStage(now, s.arrivedAt, gymEnd, enterSec, hangSec, exitSec, period)`.
  - Drive clip playback + vertical bar-alignment per stage:
    - **`Enter`**: Play `Boss_Gym_PullUp_Enter` (`looped = false, targetDurationSec = enterSec, restart = true`). Smoothly interpolate vertical pivot from floor `baseY` up to `hangY` (`easeOutQuad`) so hands catch `TopBar` cleanly; falls back to procedural jump-and-grab if clip isn't published yet.
    - **`HangPause`**: Hold dead-hang pose at `hangY` (`Boss_Gym_PullUp_Loop` frozen at `phase = 0` with `speed = 0`, or procedural dead-hang if clip missing) for `1.2s`.
    - **`Loop`**: Play `Boss_Gym_PullUp_Loop` (`looped = true, targetDurationSec = period`), sync with `Animation.syncLoop(model, u)`, hold base height at `hangY` (procedural fallback uses `Rules.pullUpPose(u)` with `liftStuds`). Trigger SFX cue on each rep (`u >= 0.5`).
    - **`Exit`**: Play `Boss_Gym_PullUp_Exit` (`looped = false, targetDurationSec = exitSec, restart = true`), smoothly lower pivot from `hangY` back down to floor `baseY` (`easeInQuad`) so the monster lands cleanly before `Gym.release`.
    - **`Done`**: Call `Gym.release(model)` and return `false` so `PenWorldController` immediately resumes yellow-track patrol.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/PenWorkoutRules.spec.luau` verifies Station `20` `yaw == math.pi`, `rollPullUpLoopSec` in `90..150`, and `pullUpStage` transitions across `Approach -> Enter -> HangPause -> Loop -> Exit -> Done` + NaN/Inf edge cases.
- [ ] `tests/unit/GymExerciseRules.spec.luau` verifies `pickClipForStation("PullUp", ...)` returns `Boss_Gym_PullUp_Loop`, `"PullUpBar"`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Executed directly by Antigravity (`Gemini Neon`) in this session.
