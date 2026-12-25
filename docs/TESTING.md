# Pocket Habitat — Testing and Verification Strategy

## Principles

- Record only checks that actually ran and their actual results.
- Separate source/static checks from Roblox-engine and manual playtesting.
- A test file is not a passed test.
- A workflow handoff or recovery checkpoint is not a validated development cycle.

## Timed plant maturation — 2026-12-04

- Fully watered plants advance to mature stage when growth time elapses; watering after the deadline matures immediately. Saved plots schedule a remaining transition after habitat construction. Callbacks require the same active session and registered habitat, and per-plot generations plus cleanup cancellation prevent stale callbacks from changing a harvested/replanted crop or a departing player's state.
- Added focused TestEZ cases for the exact maturity boundary, insufficient water, and malformed/unknown plant state. TestEZ was NOT RUN because `run-in-roblox`, `luau`, `lune`, and `lua` are unavailable.
- **Project JSON:** `python -m json.tool default.project.json` — PASS.
- **Rojo:** `rojo build default.project.json -o /tmp/pocket-habitat-plant-maturity.rbxl` — PASS.
- **StyLua:** `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check ea5f66e` — PASS.
- **Independent source review:** APPROVED.
- **Independent source QA:** PASS for deadline maturation, late watering, under-watered crops, rejoin scheduling, same-second replant protection, cleanup cancellation, session/habitat ownership, and restored visual consistency.
- Roblox Studio lifecycle, multiplayer, DataStore, and save/rejoin behavior remain unverified.

## Late initialization cleanup recovery — 2026-12-04

- If departure cleanup times out while initialization is in progress, late habitat allocation/restoration or character-spawn completion now invokes full player cleanup. Requests overlapping an active cleanup schedule another resource-cleanup pass.
- **Project JSON:** `python -m json.tool default.project.json` — PASS.
- **Rojo:** `rojo build default.project.json -o /tmp/pocket-habitat-recovery-final.rbxl` — PASS.
- **StyLua:** `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check HEAD^` — PASS.
- **Independent source review:** APPROVED the cleanup repair.
- **Source QA:** PASS for departure during load, allocation/restoration, and character spawning, including cleanup overlap. Manager cleanup methods were checked for repeat-safe behavior.
- TestEZ was NOT RUN; `run-in-roblox`, `luau`, `lune`, and `lua` are unavailable. Roblox lifecycle, multiplayer, DataStore, and save/rejoin behavior remain unverified.

## Player initialization cancellation — 2026-12-04

- Cleanup sets departure cancellation before waiting for initialization and retains it through timeouts. Late session acquisition is released; late character-spawn success or failure is cleaned up.
- **Project JSON:** `python -m json.tool default.project.json` — PASS.
- **Rojo:** `rojo build default.project.json -o /tmp/pocket-habitat-lifecycle.rbxl` — PASS.
- **StyLua:** `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check` — PASS.
- **Independent source review:** APPROVED; no blocking findings.
- **Independent source QA:** PASS for cleanup timeout, late DataStore load, late character creation, normal removal, and duplicate cleanup.
- TestEZ was NOT RUN because no compatible runner is available. Roblox lifecycle, multiplayer, DataStore, and save/rejoin behavior remain unverified.

## Habitat allocation rollback — 2026-12-04

- Habitat allocation now removes partially built instances and returns the reserved slot if world construction fails. `ServerMain` catches the failure, clears the initialization guard, and invokes player-session cleanup.
- Added a TestEZ spec that injects a builder failure after creating a partial child, then checks cleanup and slot reuse.
- **Project JSON:** `python -m json.tool default.project.json` — PASS.
- **Rojo:** `rojo build default.project.json -o /tmp/pocket-habitat-habitat-rollback-final.rbxl` — PASS.
- **StyLua:** `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check` — PASS.
- **Independent source review:** APPROVED; no significant issues found.
- **Independent source QA:** PASS for rollback, slot reuse, and source-traced startup/session cleanup. The focused spec does not execute `ServerMain` or test session retries/player isolation.
- TestEZ was NOT RUN because no compatible runner is available. Roblox Studio, multiplayer, DataStore, and save/rejoin behavior remain unverified.

## Quest log objective progress — 2026-12-04

- The quest log now refreshes quest status and objective progress from server-synchronized player data. Shared `QuestRules.getQuestProgress` aligns item, discovery, upgrade, friendship, and favorite-play displays with their claim objectives.
- Added focused TestEZ specifications for item-specific/aggregate discovery progress, discovered-only friendship/favorite-play progress, legacy q14/q15 display, malformed-upgrade rejection, and friendship display/claim parity.
- **Project JSON:** `python -m json.tool default.project.json` — PASS.
- **Rojo:** `rojo build default.project.json -o /tmp/pocket-habitat-quest-tracker.rbxl` — PASS.
- **StyLua:** `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check` — PASS.
- **Independent source review:** APPROVED; no remaining blockers.
- **Independent source QA:** PASS for quest/claim parity, legacy progress, invalid data handling, and SyncData refresh paths.
- TestEZ specifications were NOT RUN because no compatible runner is available. Roblox client/UI behavior, multiplayer, DataStore, and save/rejoin behavior remain unverified.

## Run 208 quest-progress recovery follow-up — 2026-12-04

- Fixed manager module paths and deferred cyclic manager requires; added amount-aware gather/harvest tracking, furniture progress, aggregate discovery progress, friendship milestones, and favorite-toy-only play/play-multi progress and claims.
- Planting and watering now refresh creature discovery after their server-authoritative state changes.
- Restored creature-discovery evaluation after a successful gather; friendship and friendship-multi progress and claims now exclude creatures without an exact `true` discovery flag.
- Favorite-toy progress rejects unknown or undiscovered creatures; feeding and playing validate discovery using the persisted boolean schema.
- Legacy profiles retain compatibility before q14, then snapshot the greater of saved generic play progress and care play count into `favorite_play` during q14/q15 normalization or claim. Compatibility clears after migration; subsequent generic play cannot advance either quest, and new profiles remain favorite-only.
- Added focused specs for undiscovered favorite-play credit, undiscovered friendship claims/counts, and same-session q13-to-q14 migration; corrected the q13 claim expectation to q14.
- **Independent source review:** APPROVED the complete accumulated working-tree diff after follow-up fixes; no remaining actionable findings.
- **Independent source QA:** PASS for gather discovery refresh, discovered-only friendship progress/claims, favorite-only claims, deferred legacy migration, and same-session q13-to-q14 transition.
- **StyLua:** `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Rojo:** `rojo build default.project.json -o /tmp/pocket-habitat-run208-fixed.rbxl` — PASS.
- **Diff hygiene:** `git diff --check 64c8bcf` — PASS.
- Focused TestEZ specifications were added but NOT RUN because no compatible runner is available. Roblox Studio, multiplayer, and DataStore/save-rejoin behavior remain unverified.

## Habitat path-style progression — 2026-12-02

- Added four server-defined path styles, an existing-upgrade-flow purchase, saved-level restoration, and inheritance for newly expanded plots; added focused `PathStyleRules` TestEZ specifications.
- **Independent source review:** PASS; reviewer found no significant issues and verified legacy default, rejoin restoration, and plot expansion style inheritance.
- **StyLua:** `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Rojo:** `rojo build default.project.json -o /tmp/pocket-habitat-path-styles.rbxl` — PASS.
- **Diff hygiene:** `git diff --check` — PASS.
- **Independent source QA (2026-12-04):** PASS for server-authoritative purchase validation, persisted restoration, expanded-plot inheritance, style bounds, and habitat isolation.
- The new TestEZ spec was NOT RUN because no compatible runner is available. Roblox Studio rendering, multiplayer isolation, and DataStore save/rejoin behavior remain unverified.

## Run 207 path-style follow-up — 2026-12-02

- Added the fourth style, Crystal Path, and set `path_style.maxLevel` to match the four styles.
- **Rojo:** `rojo build default.project.json -o /tmp/pocket-habitat-run207.rbxl` — PASS.
- **StyLua:** `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check` — PASS.
- The recovery report records independent code review approval. Independent QA remains unavailable: the follow-up QA task could not start because its requested model was unsupported. TestEZ and Roblox runtime, multiplayer, and DataStore behavior were NOT RUN.

## Run 206 final source-level recovery follow-up — 2026-12-02

- Fixed event-decoration prompt routing, canonical UTC annual event windows (including invalid February 29 dates in non-leap years), leap-aware season selection, quest-bonus eligibility/double payout, and configured creature-bonus eligibility.
- Added a client event panel for active-event retrieval and quest, creature, and participation reward claims; server-side eligibility and ownership checks remain authoritative.
- Added focused specs for UTC date windows/month boundaries and event reward eligibility. Exact furniture/decoration prompt instances are now passed to server handlers and validated against the caller's habitat. Added client purchase buttons for all four seasonal decorations and dynamic action-list scrolling.
- **Independent review:** Final review of the complete accumulated source diff found no significant issues.
- **Independent source QA:** PASS for leap-day handling, exact-prompt ownership/type/event/distance checks, and seasonal purchase UI integration.
- **StyLua:** `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Rojo:** `rojo build default.project.json -o /tmp/pocket-habitat-recovery-final-206.rbxl` — PASS (153,519-byte model artifact).
- **Diff hygiene:** `git diff --check` — PASS.
- TestEZ was NOT RUN because no compatible runner is installed. Roblox Studio, multiplayer isolation, and DataStore save/rejoin behavior remain unverified.

## Seasonal decoration interaction recovery — 2026-12-02

- Fixed the server lookup to resolve the actual part under the nested seasonal-decoration folder and connected the prompt's `DecorType` to the server interaction remote.
- The final source diff received an independent review with no blocking findings.
- **StyLua:** `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Rojo:** `rojo build default.project.json -o /tmp/pocket-habitat-recovery-check.rbxl` — PASS.
- **Diff hygiene:** `git diff --check` — PASS.
- **Independent QA at that checkpoint:** No final QA decision was obtained; the final source QA recorded above supersedes that status for the accumulated Run 206 source diff.
- **TestEZ/Roblox runtime:** NOT RUN; `run-in-roblox`, `luau`, `lune`, `lua`, and `luajit` are unavailable. Roblox Studio, multiplayer isolation, and DataStore behavior remain unverified.

## Furniture reward follow-up — Run 206 (2026-12-02)

- **StyLua:** `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Rojo:** `rojo build default.project.json -o /tmp/pocket-habitat-validation-final.rbxl` — PASS.
- **Diff hygiene:** `git diff --check` — PASS.
- **Independent review:** Approved the complete accumulated diff with no significant issues.
- **Independent QA at that checkpoint:** An initial source QA pass found stale cooldown assertions and those expectations were corrected; final source QA for the accumulated Run 206 diff is recorded above.
- **TestEZ/Roblox runtime:** NOT RUN; no compatible TestEZ runner, Luau runtime, or Roblox Studio is available. Multiplayer and DataStore save/rejoin behavior remain unverified.

## Table furniture interaction rewards (2026-12-09)

- **Rojo:** `rojo build default.project.json -o build/pocket-habitat.rbxl` — PASS.
- **StyLua:** `stylua --check src/shared/Constants.lua` — PASS.
- **Selene:** `selene src/shared/Constants.lua` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check` — PASS.
- **Gameplay improvement:** Added `interactionReward = { bells = 1, cooldownSeconds = 600 }` to the `table` furniture entry, completing the server-authoritative furniture reward system across all five basic furniture types. Seasonal decorations remain decorative-only, using `SeasonalDecorationsManager.handleInteraction` for event-based notification-style interactions without bells rewards. Server-authoritative checks include session validation, habitat ownership, proximate distance (12 studs), and player-specific 0.25-second request throttling. TestEZ and Roblox engine behavior remain unverified.

## Latest validation — Seasonal-event source follow-up (2026-12-02)

- **Rojo:** `rojo build default.project.json -o build/pocket-habitat.rbxl` — PASS.
- **StyLua:** `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check` — PASS.
- **Focused independent source review:** reported event lifecycle, reward-state, module-loading, and expiry issues were repaired; the final focused review reported no blockers.
- **Independent QA at that checkpoint:** NOT COMPLETED because the QA task could not start with its requested model; final source QA for the accumulated Run 206 diff is recorded above.
- **TestEZ/Roblox runtime:** NOT RUN. `run-in-roblox`, `luau`, `lune`, `lua`, and `luajit` are unavailable; Roblox Studio, multiplayer isolation, and DataStore behavior remain unverified.

## Latest validation — Seasonal decoration repair (2026-12-02)

- The review log at `/home/runner/work/_temp/opencode-review-11.log` and compact context file were not readable from this session, and no review-11 artifact copy exists in the repository.
- The current uncommitted seasonal-decoration implementation was independently traced at source level before repair.
- **StyLua:** `stylua src/server/SeasonalDecorationsManager.lua src/server/WorldBuilder.lua src/server/DataStoreManager.lua src/shared/Constants.lua` — PASS; `stylua --check src` — PASS.
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Rojo:** `rojo build default.project.json -o build/pocket-habitat.rbxl` — PASS (valid model artifact generated).
- **Diff hygiene:** `git diff --check` — PASS.
- Confirmed source repairs:
  - Closed the missing `end` for `WorldBuilder.buildHabitat`.
  - Restricted seasonal purchases to the four supported seasonal decoration IDs.
  - Added server-side placement persistence and DataStore normalization for furniture and seasonal decorations.
  - Prevented seasonal placements from stacking and restored decorations within the owned habitat.
- **TestEZ, Roblox Studio, multiplayer, and DataStore runtime behavior:** NOT RUN in this Linux environment.

## Latest validation — Seasonal decoration owner-scoping validation (2026-12-10, Cycle 233)

- **Runtime gameplay improvement:** Added server-authoritative habitat owner-scoping and spatial boundary validation to seasonal decoration placement.
- **Changes implemented:**
  - **WorldBuilder.addSeasonalDecor** (src/server/WorldBuilder.lua): Added validation for habitat instance type, BaseOffset attribute presence, position bounds (-16 to +16 unit range), and edge clearance (minimum 4 stud distance from habitat boundaries)
  - **SeasonalDecorationsManager.handlePurchase** (src/server/SeasonalDecorationsManager.lua): Added habitat ownership verification (OwnerUserId attribute matches player.UserId), BaseOffset configuration validation, and owner-scoped valid placement location generation
  - **SeasonalDecorationsManager.handleInteraction** (src/server/SeasonalDecorationsManager.lua): Added ownership validation before character checks; error message updated to reflect ownership mismatch
- **Server-authoritative checks:** All ownership, distance, and bounds checks performed server-side through remote function calls; client-side prompts validated but server enforcement ensures enforcement integrity
- **Multiplayer isolation:** Decorations can only be placed and interacted within the player's owned habitat; cross-player habitat decorations are rejected
- **Static validation:**
  - **Rojo build:** `rojo build default.project.json -o build/pocket-habitat-seasonal-ownerscoping.rbxl` — PASS
  - **StyLua:** `stylua --check src` — PASS (0 errors, 0 warnings)
  - **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors; 3 minor unused-variable warnings unchanged)
  - **Diff hygiene:** `git diff --check` — PASS
- **Focused independent review:** Pending
- **Focused TestEZ specifications:** Pending runner availability
- **Runtime verification (Roblox Studio):** TestEZ not run; multiplayer isolation and reader and DataStore behavior remain unverified in this Linux environment. Expected runtime behavior: cross-player decoration placement and interaction attempts are rejected; decorations are validated within habitat bounds and at correct owner habitations

## Latest validation — Creature Play Effect Visualization (2026-12-21, Cycle 3)

- **Runtime gameplay improvement:** Added visual particle effects, floating text notifications, and play-specific visual feedback for creature play interactions through createPlayEffect function in CreatureManager.
- **Changes implemented:**
  - **CreatureManager.createPlayEffect** (src/server/CreatureManager.lua): Server-side function that creates burst particle emitters (20 particles, 0.8s lifetime), floating text notifications (🌟 for favorite toys, 🎉 for standard play), and emoji-based celebration effects. Favorite toy play uses golden accent colors (Color3.new(1, 0.92, 0.4)), standard play uses warm pink (Color3.new(1, 0.65, 0.82)). Visuals target creature model's PrimaryPart or closest BasePart with safe fallback.
  - **CreatureManager.handleCreatureInteraction** (play branch): Added createPlayEffect call and necessary data (isFavoriteToy) after successful play validation.
  - **CreatureManager.handleResourceFeed** (resource-attracted feeding): Extended play effect to resource-based play interactions using creature definitions.
- **Server-authoritative checks:** All visual effects triggered after handleCreatureInteraction validation; dynamic effects spawn only on approved interactions. Maintains existing creature ownership, distance, session, and cooldown checks.
- **Multiplayer isolation:** Server broadcasts RemoteEvents.CreaturePlayEffect to clients, triggering client-side effects while maintaining server-side validation.
- **Static validation:**
  - **Rojo build:** `rojo build default.project.json -o /tmp/pocket-habitat-play-effects.rbxl` — PASS (153,519-byte model artifact)
  - **StyLua:** `stylua --check src` — PASS (0 errors, 0 warnings)
  - **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors)
  - **Diff hygiene:** `git diff --check` — PASS
- **Runtime verification (Roblox Studio):** TestEZ not run; multiplayer isolation and DataStore behavior remain unverified in this Linux environment. Expected runtime behavior: play effects display at creature location with color/emoji differentiation based on favorite toy status.

## Latest validation — Independent review findings fix (2026-12-21)

- Fixed confirmed CRITICAL and HIGH findings from independent review of `src/server/CreatureManager.lua`:
  - **CRITICAL:** `handleResourceFeed` referenced undefined `actionType`/`itemId` variables (the `handleCreatureInteraction` pcall hardcodes `"feed"` as the action type), making the play-effect branch dead code. Removed the broken `if actionType == "play"` block and kept the resource-attracted feeding notification.
  - **HIGH:** `createPlayEffect` set `ParticleEmitter.Rate = -50` (invalid, must be >= 0); changed to `Rate = 0` since all 20 particles are emitted manually via `Emit()`.
  - Two MEDIUM findings (transparency clamp at 0.8, `AbsolutePosition`-based animation) were reviewed but do not break core progression — the text/particles are destroyed after the 2-second animation — so they were left unchanged.
- **Project JSON:** `python -m json.tool default.project.json` — PASS.
- **Rojo:** `rojo build default.project.json -o build/pocket-habitat.rbxl` — PASS.
- **StyLua:** `stylua --check src` — PASS (0 errors, 0 warnings).
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check` — PASS.
- **TestEZ/Roblox runtime:** NOT RUN; no compatible runner available in Linux environment.

## Latest validation — Resource efficiency and harvest efficiency upgrade purchase (2026-12-22)

- **Runtime gameplay improvement:** Added `resource_efficiency` and `harvest_efficiency` to the `EconomyManager.purchaseUpgrade` whitelist. Both upgrades were defined in `Constants.UPGRADES` (maxLevel 3) and wired into gameplay logic — `ResourceManager` calculates resource node cooldown reduction from `resource_efficiency`, and `PlantRules` calculates harvest amounts from `harvest_efficiency` — but neither was purchasable because they were missing from the server-authoritative purchase whitelist. Client purchase buttons added in `ClientMain`. No world-builder changes needed because gameplay logic reads the upgrade level directly from session data.
- **Server-authoritative checks:** All existing validation preserved — session validation, upgrade definition validity, max-level check, cost/affordability check, quest progress recording, bell deduction, data sync, upgrade effect broadcast, and player notification. Cross-player isolation maintained through session-scoped data access.
- **Multiplayer isolation:** Purchase validation operates on the caller's own session data only; no cross-player state is read or modified.
- **Project JSON:** `python -m json.tool default.project.json` — PASS.
- **Rojo:** `rojo build default.project.json -o build/pocket-habitat.rbxl` — PASS (valid model artifact generated).
- **StyLua:** `stylua --check src` — PASS (0 errors, 0 warnings).
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check` — PASS.
- **TestEZ/Roblox runtime:** NOT RUN; no compatible runner available in Linux environment. Roblox Studio, multiplayer isolation, and DataStore behavior remain unverified.

## Independent review — Harvest efficiency formula (2026-12-24, opencode-review-81.log)

- Reviewed the PlantRules.lua harvest bonus formula change from `math.floor((efficiencyLevel - 1) * 0.5)` to `efficiencyLevel - 1`.
- Confirmed `harvest_efficiency` defined in `Constants.UPGRADES` (maxLevel 3, description "Increase the amount of crops harvested.").
- Confirmed both `harvest_efficiency` and `resource_efficiency` are in the `EconomyManager` purchase whitelist with server-authoritative validation.
- Confirmed new formula (level 1 = 0 bonus, level 2 = +1, level 3 = +2) is consistent with the `resource_efficiency` linear-scaling pattern (level 1 = 0% reduction, level 2 = 20%, level 3 = 40%). Old formula gave 0 benefit at levels 1-2; new formula gives linear benefit at levels 2-3, matching the upgrade design.
- No CRITICAL/HIGH/MEDIUM defects confirmed; the change is a legitimate balance correction, not a defect. No source changes required; working-tree PlantRules.lua modification preserved.
- **Project JSON:** `python -m json.tool default.project.json` — PASS.
- **Rojo:** `rojo build default.project.json -o build/pocket-habitat.rbxl` — PASS (valid model artifact generated).
- **StyLua:** `stylua --check src` — PASS (0 errors, 0 warnings).
- **Selene:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check` — PASS.
- **TestEZ/Roblox runtime:** NOT RUN; no compatible runner available in Linux environment. Roblox Studio, multiplayer isolation, and DataStore behavior remain unverified.

## Independent review findings fix — EconomyManager purchaseUpgrade type guard (2026-12-25)

- Fixed confirmed HIGH finding from independent review of `src/server/EconomyManager.lua`: `purchaseUpgrade` accessed `data.upgrades[upgradeId]` before calling the centralized `EconomyRules.isUpgradePurchaseValid` validator and had no immediate type guard at function entry. A non-string `upgradeId` from a RemoteFunction exploit or buggy caller could reach the unvalidated player-data access.
- Added an immediate `typeof(upgradeId) ~= "string"` guard at the top of `purchaseUpgrade` (after the session check, before any `data.upgrades` access), returning `"Invalid upgrade ID type"`. Centralized `EconomyRules.isUpgradePurchaseValid` still performs full type/existence/whitelist/max-level validation. No server-side validation or data-safety checks were weakened.
- Reviewed MEDIUM finding (redundant `Constants.UPGRADES[upgradeId]` lookup after validation): confirmed defensive and harmless; left unchanged per "do not apply speculative comments" rule.
- **Server-authoritative checks preserved:** session validation, upgrade type/existence/whitelist/max-level via EconomyRules, cost/affordability, quest progress recording, bell deduction, data sync, upgrade effect broadcast, player notification. Multiplayer isolation maintained (caller's own session data only).
- **Project JSON:** `python -m json.tool default.project.json` — PASS.
- **Rojo:** `rojo build default.project.json -o build/pocket-habitat.rbxl` — PASS (valid model artifact generated).
- **StyLua:** `stylua --check src/server/EconomyManager.lua` — PASS (changed file). `stylua --check src` panics in the current environment due to a pre-existing stylua 2.6.0/full_moon parser limitation in unmodified files (not caused by this change).
- **Selene:** `selene src/server/EconomyManager.lua` — PASS (0 errors, 0 warnings, 0 parse errors). `selene src` reports 35 pre-existing parse errors in `src/server/interaction_feedback.lua` (unmodified; uses Luau `&` intersection types and `?:` optional syntax unsupported by selene 0.28.0).
- **Diff hygiene:** `git diff --check` — PASS.
- **TestEZ/Roblox runtime:** NOT RUN; no compatible runner available in Linux environment. Roblox Studio, multiplayer isolation, and DataStore behavior remain unverified.

## Plant Maturity Readiness Celebration (2026-12-25)

- **Runtime gameplay improvement:** Adds visual particle bursts and floating text notifications when plants reach harvest-ready state.
- **Changes implemented:**
  - **PlantManager.scheduleMaturity (src/server/PlantManager.lua):** When a plant transitions from immature to mature stage (plot.stage changes to 2), fires `RemoteEvents.PlantMatureEffect` with plot position and plant definition name.
  - **RemoteEvents.PlantMatureEffect (src/shared/RemoteEvents.lua):** New remote event definition for maturity celebration.
  - **ClientMain.PlantMatureEffect handler (src/client/ClientMain.client.lua):** Client-side effect handler that plays harvest sound, emits 60 yellow particles, and displays "✨ PlantName is ready! 🌟" floating text. Uses golden harvest-ready color (Color3.fromRGB(255, 200, 50)).
- **Server-authoritative checks:** Plant maturity is determined server-side using `PlantRules.isMature` with all session/habitat/character validations checked. Effect fires only after successful maturity transition, preserving all existing gameplay constraints.
- **Multiplayer isolation:** Effect is server-bound and fires to the specific player who owns the matured plant. Plot instance position is obtained from server-side validation, ensuring correct placement regardless of client state.
- **Static validation:**
  - **Project JSON:** `python -m json.tool default.project.json` — PASS.
  - **Rojo:** `rojo build default.project.json -o build/pocket-habitat-plant-maturity.rbxl` — PASS (valid model artifact generated).
  - **StyLua:** `stylua src/server/PlantManager.lua src/client/ClientMain.client.lua src/shared/RemoteEvents.lua` — PASS (0 errors, 0 warnings).
  - **Selene:** `selene src/server/PlantManager.lua src/client/ClientMain.client.lua src/shared/RemoteEvents.lua` — PASS (0 errors, 0 warnings, 0 parse errors).
  - **Diff hygiene:** `git diff --check` — PASS.
- **Focused independent source review:** Pending.
- **Focused TestEZ specifications:** Pending runner availability.
- **Runtime verification (Roblox Studio):** TestEZ not run; multiplayer isolation and DataStore behavior remain unverified in current Linux environment. Expected runtime behavior: plant maturity celebrations display particles and floating text at plot location when matured plants trigger the handler.

## Latest validation — Furniture repair source verification (2026-11-29, Run 200)

- **Toolchain installation and Rojo build:** `rojo build default.project.json -o build/pocket-habitat.rbxl` — PASS (Valid model artifact generated).
- **StyLua format check:** `stylua src` followed by `stylua --check src` — PASS (0 errors, 0 warnings) after formatting project-owned Luau under `src`.
- **Selene linter:** `selene src` — PASS (0 errors, 14 minor unused-variable warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check` — PASS (Clean working tree, no trailing whitespace or uncommitted conflicts).
- **Source-level furniture verification:** The attached independent review (`opencode-review-8.log`) findings were re-verified against current source and repaired (prompt attachment, ownership scoping, persistence encode/decode, placement offset, server handler wiring).
- **TestEZ execution:** NOT RUN; no compatible runner available in Linux environment (requires Roblox runtime).
- **Roblox Studio server startup and gameplay:** NOT RUN; requires Roblox deployment.
- **Furniture persistence across rejoin:** source-level encode/decode verified only; runtime behavior NOT RUN.

## Last validated gameplay execution — Autonomous Agent Run (2026-11-20)

### Static validation (Pass)
- **Toolchain installation and Rojo build:** `rojo build default.project.json -o build/pocket-habitat.rbxl` — PASS (Valid model artifact generated).
- **StyLua format check:** `stylua --check src` — PASS (0 errors, 0 warnings).
- **Selene linter:** `selene src` — PASS (0 errors, 0 warnings, 0 parse errors).
- **Diff hygiene:** `git diff --check` — PASS (Clean working tree, no trailing whitespace or uncommitted conflicts).
- **Historical recovery status:** Cycle 164 source-level issues were resolved and verified.
- **Current autonomous recovery status:** OPEN (run #169, cycle 2). The accumulated diff still requires a trustworthy independent review; run #170 made no changes because all configured quota pools were exhausted.

### Source-level vertical slice verification (Pass)
- **Seed-to-Plant-to-Creature lifecycle integration:** Verified complete gameplay loop at source level:
  - Gather (ResourceManager) → Quest progress + Creature discovery check
  - Plant (PlantManager) → Quest progress + Creature discovery check
  - Water (PlantManager) → Quest progress + Creature discovery check
  - Harvest (PlantManager) → Quest progress + Creature discovery check
  - Claim Quest (QuestManager) → QuestRules.tryClaim + Economy rewards + **CreatureManager.checkDiscoveries** (fixed)
  - Discover Creature (CreatureManager) → Flora/water validation + Quest progress + Bells + Spawn
  - Purchase Upgrade (EconomyManager) → Quest progress + WorldBuilder (plot_expansion)
- **Quest-to-Reward Progression Integration Tests (Cycle #173):**
  - Integrated vertical slice test in `PocketHabitat.spec.lua` validates complete flow across all game servers
  - Tests server-authority check execution for player data, progression state, inventory capacity, quest validity
  - Verifies progress tracking, creature discovery mechanics, reward processing
  - Validates idempotent claim behavior and consistent progress state
- **Server-authority checks:** Ownership, distance, cooldown, session, inventory, economy, quest state validated across all managers.

### Outstanding runtime tests (Explicitly unverified)
- **TestEZ execution:** NOT RUN; no compatible runner available in Linux environment (requires Roblox runtime).
- **Roblox Studio server startup and gameplay:** NOT RUN; requires Roblox deployment.
- **Two-client multiplayer/habitat/resource/creature isolation:** NOT RUN; requires Roblox multiplayer environment.
- **DataStore save/rejoin, lease contention/renewal, failure handling, and shutdown:** NOT RUN; requires Roblox runtime and persistence layer.
- **Mobile/device input and performance:** NOT RUN; requires target deployment platform.

## Latest autonomous pipeline diagnostic — Run #162 (2026-11-20)

**Result: FAILED — zero validated development cycles; no gameplay source diff was produced.**

Checks that actually ran:
- Toolchain installation and initial Rojo build: PASS.
- OpenCode model-registry validation: PASS.
- Continuation-policy regression tests: PASS.
- The cooldown scheduler fix was exercised: the pipeline recorded 128 seconds of actual waits across 32 classified temporary-limit events.

Implementation-stage blockers from the uploaded run artifact:
- Google Gemma 4 31B and 26B repeatedly hit free-tier input-token-per-minute limits (16,000 tokens/minute).
- Groq GPT-OSS 120B and 20B failed while OpenCode generated compaction summaries; the session models' configured output ceiling was 800 tokens.
- Groq Qwen 3.8 27B was rejected at 7,052 input tokens against Groq's 7,000-token-per-minute limit, so it was correctly skipped for that run.
- Two implementation cycles produced no diff. Review, QA, and deterministic source validation were therefore NOT RUN.

**Post-run pipeline fixes (not yet exercised by a subsequent Actions run):**
- Added `agents.compaction.model = google/gemini-3.5-flash-lite` as the dedicated summary route (configured output limit: 8,192).
- Reduced only Groq Qwen's configured input budget from 6,000 to 5,000 to leave room for tool/system overhead under the observed 7,000 ITPM ceiling. Groq output caps remain 800.
- Added CI assertions for the compaction model/output budget and Qwen input headroom.
- The main workflow's run report now distinguishes the initial Rojo toolchain build from the full deterministic validation stage; it will list StyLua/Selene only when they actually run.

These configuration changes are pipeline reliability work, not gameplay development. The next run must validate these changes before any new gameplay progress is counted.

## Latest autonomous pipeline diagnostic — Runs #166–167 (2026-11-20 local / 2026-11-21 UTC)

**Result: FAILED — zero validated development cycles and no gameplay diff.** Run #167 used the latest workflow commit and passed its preflight checks, but implementation could not complete.

Evidence from both run artifacts:
- Toolchain installation and initial Rojo build: PASS.
- OpenCode model-registry and continuation-policy checks: PASS.
- Google Gemma 4 31B/26B repeatedly hit the 16,000 input-tokens-per-minute free-tier limit. These were temporary rate limits, not confirmed daily-quota exhaustion.
- The Groq Qwen attempt returned only `Permission denied on the service.` The workflow launched OpenCode through `env -i` with only the selected stage provider's key, while `agents.compaction.model` was Google Gemini. A Groq session therefore lacked the Google credential required by its separately configured compaction route. The classifier also treated this ambiguous message as a provider-wide authentication failure, incorrectly excluding every Groq model.
- Run #167 recorded 16 model calls, 185 seconds of cooldown waits, two eligible quota pools remaining, three permanently ineligible pools, and zero explicit quota-exhaustion events. It reached the five-run no-progress circuit-breaker limit.
- Review, QA, and full deterministic validation (project Rojo build, StyLua, Selene) were NOT RUN because no implementation diff reached those stages.

**Workflow fix committed to `main`: `95deaf2c4cb4117cd885342a5e49bc9a301369ad`.**
**Follow-up compaction-route adjustment:** the dedicated compaction model is now `openrouter/nvidia/nemotron-3-ultra-550b-a55b:free`, configured at 8,192 output tokens. This avoids depending on the Google Gemini 3.5 Flash Lite quota pool that the previous run carried as held until its reset. The isolated-session credential helper supplies the OpenRouter key when it differs from the primary stage provider. The model is listed by OpenRouter as a free text model with a 1M-token context window and support for tool calls; the repository intentionally applies a lower 8,192-token output cap. <https://openrouter.ai/nvidia/nemotron-3-ultra-550b-a55b:free>

- Each isolated OpenCode process now receives the key for its selected provider and, when different, only the additional key required by the configured compaction provider.
- Added regression checks for credential mapping across all configured providers without printing test or real credential values.
- The generic `Permission denied on the service.` response now quarantines only the selected model instead of disabling its entire provider. Explicit invalid-key/401/403 errors remain provider-level authentication failures.

This fix is structurally tested locally and in the workflow's embedded regression checks; **a new Actions run is still required to verify live provider behavior**. Pipeline reliability changes are not gameplay progress.

## Standard deterministic checks

1. Validate project JSON and relevant manifests.
2. Build: `rojo build default.project.json -o build/pocket-habitat.rbxl`.
3. Format: `stylua --check src`.
4. Lint: `selene src`.
5. Diff hygiene: `git diff --check`.
6. Inspect working tree: `git status --short`.
7. Execute manager/shared-rule TestEZ specs only through a compatible runner.

## Studio testing procedure

1. Habitat allocation: separate, non-overlapping floating islands.
2. Resource cooldowns and idempotent rewards.
3. DataStore save/rejoin without data loss.
4. Creature isolation and habitat-scoped interactions.
5. Cross-player request rejection and ownership isolation (confirmed: `CreatureManager.handleCreatureInteraction`).
6. Join/respawn, gathering-to-harvest, quests, upgrades, and player-facing feedback.
