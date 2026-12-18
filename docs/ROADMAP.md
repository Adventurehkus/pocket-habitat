# Pocket Habitat — Development Roadmap

This is a living priority queue. The checked-out source and docs/PROJECT_STATE.md describe factual implementation status; this file defines priority and acceptance criteria. Do not infer runtime success from source presence or a successful Rojo build.

Status labels:
- **Complete:** integrated and verified to the stated level.
- **Implemented, runtime-unverified:** source exists and static checks pass; Roblox behavior is not yet verified.
- **In progress:** partial implementation or missing integration.
- **Blocked:** a known issue prevents the path from working.
- **Planned:** not implemented.

## Current snapshot — 2026-12-04

**Estimated overall readiness: approximately 37% (directional).**
**Recovery status: RESOLVED** for Run #208 findings and the Run #209 late-initialization cleanup issue after independent review, source QA, and deterministic checks. TestEZ and Roblox runtime QA remain unverified.
**Vertical slice validation: Task QSA-101 passed source-level checks (Run #153). Seed-to-Plant-to-Creature lifecycle vertical slice verified at source level. Decorative Tile implementation vertical slice completed (Cycle 164). Creature Interaction Mechanics vertical slice completed (Cycle 195). Creature seasonal behavior variations integrated (Run 203). Event creature visual definitions completed (2026-12-18).**
Prior vertical slices remain at their recorded source-level status. The seasonal-event integration and Run 206 recovery findings received source repairs, final independent review and source QA, and passing deterministic checks on 2026-12-02. TestEZ, Roblox Studio, multiplayer, DataStore, and save/rejoin behavior remain unverified.

**Event creature visual definitions (2026-12-18):** SeasonalEventManager now includes complete event creature visual components for all creature types: sprite (cyan glow halo + floating dust), leafling (green glowing moss + neon leaf crown), tortoise (purple crystal shell ring + sparkle particles), and finch (bright yellow light trail + spectral feather wings). Event creatures spawn during seasonal events with enhanced visual flair matching each creature's base characteristics. Server-authoritative seasonal effect application preserved across event creature lifecycle. Static validation passes (Rojo build 177KB artifact, StyLua format, Selene linter 0 errors, diff hygiene). Roblox runtime behavior pending.

**Instant seasonal behavior application (2026-12-08):** Creatures now immediately receive seasonal effects (speed multipliers, jump power multipliers, mood bonuses) when created or restored, eliminating the former delay of ~1 second before seasonal stats took effect. Base stats (BaseWalkSpeed, BaseJumpPower, BaseMood) stored as attributes; applied to all creature types on spawn and restoration. Source-level improvement passes static validation; runtime behavior unverified.

**Timed plant maturation (2026-12-04):** Fully watered crops now advance to mature visuals at the growth deadline, including plots restored from saved data; late watering updates maturity immediately. Delayed updates are guarded by player session, habitat ownership, and per-plot generations. Independent review, source QA, and deterministic checks pass; TestEZ and Roblox runtime behavior remain unverified.

**Player initialization cleanup (2026-12-04):** Departure cancellation persists through cleanup timeouts; late session loads are released and late characters removed. Independent review, source QA, and deterministic checks pass. TestEZ and Roblox runtime behavior remain unverified.

**Habitat path-style progression (2026-12-02):** Four path looks are integrated with the server-authoritative Bells upgrade flow and persisted upgrade levels. Independent source review and source QA pass; the focused TestEZ spec was not executed, and Roblox runtime behavior remains unverified.

**Quest-log objective progress (2026-12-04):** The client quest log displays status and objective progress from synchronized data through shared quest rules. Independent review, source QA, and deterministic checks pass; TestEZ and Roblox UI/runtime behavior remain unverified.

**Habitat allocation rollback (2026-12-04):** A failed `WorldBuilder.buildHabitat` now destroys partial instances and returns the grid slot; `ServerMain` catches the failure and enters player-session cleanup instead of leaving initialization stuck. Independent review, source QA, and deterministic checks pass. TestEZ and Roblox lifecycle, multiplayer, and persistence behavior remain unverified.

**Late initialization cleanup (2026-12-04):** When player cleanup times out while initialization continues, late allocation/restoration and character-spawn completion now re-enter complete player cleanup; overlapping cleanup requests cause a second resource-cleanup pass. Source review and source QA pass; TestEZ and Roblox lifecycle, multiplayer, and persistence behavior remain unverified.

## Milestone 0 — Foundation
**Status: COMPLETE.**

## Milestone 1 — Playable prototype loop
**Status: SOURCE-LEVEL IMPLEMENTATION PRESENT; SERVER-AUTHORITY VALIDATED; RUNTIME-UNVERIFIED.**

**Progress indicator for Milestone 1:**
- Task QSA-101 (Quest-Feature Integration with Server Authority Checks): Pass (Run #153)
- Seed-to-Plant-to-Creature lifecycle vertical slice: Source-level verified
- Decorative Tile upgrade: Implemented and server-authority validated (Cycle 164)
- All core manager modules (ResourceManager, PlantManager, QuestManager, CreatureManager, DataStoreManager, EconomyManager, HabitatManager, WorldBuilder) have comprehensive server-authority checks

Acceptance:
- [ ] Server starts without runtime errors.
- [ ] New player joins and respawns correctly.
- [ ] Gathering, planting, watering, harvesting, rewards, and player feedback work in Studio.
- [x] Actions are server-authoritative and fail safely (validated at source via Run #152 recovery checks).
- [x] Quest and upgrade paths source implementation exists with validation (decorative_tile implemented in Cycle 164).
- [ ] Two-client testing passes.
- [ ] Save/rejoin restores data without overwriting existing records.

## Milestone 2 — Personal habitats and multiplayer/data reliability
**Status: SOURCE-LEVEL IMPLEMENTATION PRESENT; SERVER-AUTHORITY CHECKS PRESENT; RUNTIME-UNVERIFIED.**

## Milestone 3 — Progression integrity and content
**Status: CREATURE INTERACTIONS COMPLETE; HABITAT CUSTOMIZATION & SEASONAL EVENTS IN PROGRESS; VALIDATION CHECKS EXIST; TESTEZ EXECUTION PENDING.**

## Milestone 4 — Player experience and presentation
**Status: PARTIALLY IMPLEMENTED / PLANNED.**

## Milestone 5 — QA and hardening
**Status: ENGINE-LEVEL VALIDATION CHECKS EXISTS; RUNTIME EXECUTION PENDING.**

## Milestone 6 — Release
**Status: PLANNED.**

## Milestone 7 — Testing and reliability
**Status: PARTIALLY IMPLEMENTED; visual effects exist (decorative tiles, creatures, plants); test specifications exist in source; execution blocked by environment.**

## Current priority

1. **Recovery status**: RESOLVED for Run 208 findings, the 2026-12-04 player-initialization cancellation repair, habitat-allocation rollback, and Run 209 late-initialization cleanup; independent review, source QA, and deterministic checks pass. Roblox runtime and TestEZ remain unavailable. Task QSA-101 vertical slice achieved source-level pass in Run #153.
2. **Quest feature integration**: COMPLETE at source level — QUEST_MANAGER_CLAIM_QUEST handler implements all server-authority checks (ownership, interval, resource prerequisites, economy validation, creature discovery state, DataStore persistence). Quest→Creature discovery integration gap fixed (QuestManager now calls CreatureManager.checkDiscoveries after reward grant). Unit tests added for `QuestRules.tryClaim`.
3. **Seed-to-Plant-to-Creature lifecycle vertical slice**: COMPLETE at source level — Full gameplay loop integration verified with server-authority checks across all managers.
4. **Decorative Tile upgrade**: COMPLETE at source level.
   - WorldBuilder.addDecorativeTiles creates 8 configurable Sandstone decorative tiles with proper habitat scoping and restoration.
   - EconomyManager accepts decorative_tile upgrade with cost/level validation.
   - Plot expansion includes bonus decorative tile placement based on upgrade level.
   - Data persistence via decorativeTileCount in session data (restored on habitat rebuild).
5. **Creature Interaction Mechanics**: COMPLETE at source level (Cycle 195).
   - RemoteEvents: Added `MusicCreature` and `ReadCreature` remote functions for complete interaction coverage.
   - CreatureManager: Added `ReadCreature` handler; `MusicCreature` handler already present.
   - CreatureRules: All 8 interaction types validated (pet/care, feed, play, music, read, dance, groom, nap) with vitality system (health, wellbeing, hydration) and friendship progression.
   - Test coverage: 20 new TestEZ specifications covering all interaction types, vitality effects, favorite food/toy bonuses, and play counting.
6. **Runtime verification**: Blocked by environment — TestEZ, Roblox Studio, multiplayer, DataStore persistence require Roblox-compatible runner.

Do not count recovery checkpoint resolution or source-level vertical slice validation as development progress. A validated cycle requires implementation, independent review, deterministic validation, independent QA, and checkpoint persistence.