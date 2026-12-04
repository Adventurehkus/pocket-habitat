# Pocket Habitat — Technical Architecture

## Architecture principles

Pocket Habitat uses a Roblox client/server architecture. The server owns gameplay state, player progression, rewards, ownership, and persistence. The client provides input, presentation, UI, and feedback. Treat every client request and every client-supplied value as untrusted.

This document separates the **current source architecture** from the **target architecture**. A target design must not be described as implemented until it exists in source and is verified.

## Current source layout

The project uses a compact Rojo mapping rather than the older proposed Systems/Data/Network folder tree.

### Server modules

- src/server/ServerMain.server.lua — server startup and player lifecycle orchestration, including full teardown after late initialization following a departure timeout.
- src/server/CharacterSpawner.lua — post-load character spawn/restore and validated respawn requests.
- src/server/HabitatManager.lua — per-server UserId-to-habitat-folder registry and allocation/removal helpers; failed habitat builds roll back partial instances and return their reserved slot (not yet a complete spawn/restore lifecycle).
- src/server/WorldBuilder.lua — provides `init()` for the ServerMain startup path and creates world instances beneath each supplied habitat folder.
- src/server/ResourceManager.lua — resource node interactions and rewards.
- src/server/PlantManager.lua — plot interactions, planting, watering, and harvesting.
- src/server/EconomyManager.lua — inventory, Bells, spending, and upgrades.
- src/server/QuestManager.lua — quest state, objectives, and rewards.
- src/server/CreatureManager.lua — discovery checks and runtime creature instances.
- src/server/SeasonalManager.lua — calendar-season configuration and seasonal gameplay effects.
- src/server/SeasonalEventManager.lua — scheduled event state, habitat decorations/creatures, and event reward claims.
- src/server/FurnitureManager.lua — ProximityPrompt-driven furniture interaction handler and furniture purchase wiring checks.
- src/server/DataStoreManager.lua — player data loading, in-memory session table, and save behavior.

### Shared modules

- src/shared/Constants.lua — item, plant, creature, quest, upgrade, and shared resource-node definitions.
- src/shared/CharacterSpawnData.lua — DataStore-safe spawn vector encoding and validation.
- src/shared/PlantRules.lua — production plant/plot interaction validation.
- src/shared/EconomyRules.lua — production inventory and capacity validation.
- src/shared/QuestRules.lua — validated player quest-action counters, objective progress, and quest ordering.
- src/shared/HabitatRules.lua — expansion-level validation, unlocked plot counts, and plot-data partitioning shared by persistence, habitat construction, and plant interaction rules.
- src/shared/PocketHabitat.spec.lua — TestEZ specifications for shared production rules.
- src/shared/Tests/CharacterSpawn.spec.lua — TestEZ specifications for spawn defaults and coordinate serialization.

### Client modules

- src/client/ProximityHandler.client.lua — client-side ProximityPrompt interaction wiring and remote invocation.
- src/client/ClientMain.client.lua — HUD, gameplay buttons, synced player-data display, and quest claiming based on the server-synced current quest.
- src/client/CharacterManager.client.lua — requests server respawn after the local Humanoid dies.

### Project and tooling

- default.project.json — Rojo project mapping.
- rokit.toml and wally.toml — pinned toolchain and package dependencies.
- opencode.json — provider/model registry for the autonomous development pipeline.
- src/shared/PocketHabitat.spec.lua — TestEZ specifications for shared production rules.
- DevPackages — installed/vendored dependencies; do not edit or format dependency source.

## Current runtime architecture and known limitations

Current source inspection confirms the recorded spawn, lease-acquisition, and startup-validation recovery claims are non-actionable or fixed. Run 206 source findings are RESOLVED after independent review, source QA, and deterministic checks. Static checks do not prove Roblox server, network, or DataStore behavior; Roblox runtime verification remains outstanding.

Current source facts:

- `ServerMain.server.lua` disables `Players.CharacterAutoLoads` before loading modules, initializes resource/plant/quest handlers, acquires saved player data before allocating a habitat, and only then spawns/restores a character and sends session data.
- Player cleanup marks departure before waiting on initialization; the cancellation stays set across cleanup timeouts until initialization exits. Late session acquisition is released, and late character creation is removed. `BindToClose` still passes one absolute 25-second deadline through cleanup and synchronous release attempts; a yielding DataStore request cannot be cancelled, and failed release can leave the lease to expire. These lifecycle behaviors have not been verified in Roblox.
- `CharacterSpawner` loads with `Player:LoadCharacterAsync()`, validates saved position against the assigned habitat bounds, and tracks position/orientation in session memory. The client requests respawn on local Humanoid death; the server requires an active session and habitat, a dead/absent character, a request interval, cooldown, and no active respawn.
- `DataStoreManager` uses the existing `PlayerDataStoreV1` store and `player_<UserId>` keys. `loadPlayerData` atomically acquires an owner-token lease through `UpdateAsync`; a lease lasts 300 seconds and renews with current session data every 120 seconds. Saves and releases verify the stored owner token, and release clears the lease only after persistence succeeds. After a transient release failure, the in-memory session is retained and up to three release-only retries are scheduled at 5, 15, and 30 seconds; a departing session is not renewed indefinitely. During `BindToClose`, `ServerMain` passes the absolute shutdown deadline into cleanup and release instead of running ordinary retries first. If release fails or the deadline expires, the persistent lease may expire; runtime behavior remains unverified. Failed loads, live foreign leases, malformed records, user-id mismatches, and future schema versions fail closed. Legacy `currency` and spawn-vector representations are normalized to the active gameplay data shape.
- `resourceCooldowns` is an optional, backward-compatible per-player map of node IDs to integer Unix ready times. `furnitureCooldowns` is a separate optional map using the same validation and reserve/reward/rollback helper for per-furniture-type interaction rewards. Both maps are cloned during normalization and serialization; a crash before the next renewal or final release can lose recent cooldown changes. Gathering and furniture interactions apply a 0.25-second per-player request throttle. Focused TestEZ specs exercise the shared helper, but have not run because no compatible runner is installed.
- `characterSpawnData` remains a pair of `Vector3` values in memory and is encoded as `{x, y, z}` numeric tables before DataStore writes. Orientation is stored/restored as Euler angles; older unit look-vector values are migrated. Saved coordinates are bounded to the player's habitat on restoration. The current design does not save Roblox Instances.
- `getSession` returns no data when a player has no active loaded session; it does not manufacture a mutable default session. New sessions use the live gameplay schema, including four plots, quest state, discovery state, Bells, inventory, and upgrades.
- The initial session sync includes `playerData`; the client also accepts direct gameplay data syncs from economy and interaction modules.
- The HUD claim button submits only the synchronized `currentQuest` and updates its title when the server sends new player data, so it supports the complete configured quest order. Client code does not send the obsolete session-token argument; the server resolves the Player and active session itself. Roblox client/network behavior remains unverified.
- `HabitatManager` tracks per-server player habitat slots, offsets each habitat, and exposes the server-owned habitat lookup used by interactions.
- `ResourceManager` and `PlantManager` register remote handlers in `init()` and validate player session, habitat membership, and server-measured distance. Both interaction paths require a living character with a root part; resource gathering uses saved per-player cooldowns, while plot remotes have a 0.25-second per-player throttle whose transient state is cleared on cleanup. These source checks have not been exercised in Roblox.
- `Constants.RESOURCE_NODES` is the shared source for resource IDs, item rewards, habitat-relative positions, and cooldowns. `WorldBuilder` creates the prompted node instances from this list, while `ResourceManager` resolves requests against the same definitions. All five plant definitions declare their seed item; each seed has a gatherable habitat node, and non-berry seed nodes use the corresponding plant color. `PlantRules` builds its seed-to-plant lookup from the plant definitions. A focused TestEZ spec verifies mapping uniqueness and coverage, but TestEZ and Roblox runtime behavior remain unverified.
- `QuestRules` persists validated action counters in the player session. Gathering, planting, watering, quantity-aware harvesting, discovery, furniture purchases, and upgrades record progress only after server-authoritative actions; friendship milestones derive from validated session state, and favorite-toy play counters are recorded separately for discovered creatures. Successful gathering, planting, and watering refresh creature discovery after the relevant action; friendship progress and claims count only creatures with a persisted `true` discovery flag. Quest claims validate these counters or authoritative discovered-creature, friendship, and upgrade state. `Constants.QUEST_ORDER` includes all sixteen quests, and session normalization advances legacy players with a nil/completed current quest to their next incomplete quest. The first-creature quest grants the seed required by the later Sun Petal quest. Item capacity is validated before the non-yielding Bells/inventory/claim-state mutation, preventing a repeated claim after a partial grant. The client quest log uses `QuestRules.getQuestProgress` on synchronized player data to display each quest's objective progress and status; this is informational and does not authorize claims.
- Upgrade quest-progress values are restricted to defined upgrade IDs and their configured maximum levels, both when loading stored progress and when mutating it; the purchase path sets the level once and sends progress feedback without incrementing it again. Resource gathering suppresses the inventory helper's intermediate sync and sends the client snapshot only after quest progress is recorded, keeping the visible inventory/progression update coherent. Creature interactions validate the boolean discovery map; favorite-toy counters are recorded separately only for discovered creatures. Legacy saves keep compatibility pending until q14/q15, when generic play/care counters are snapshotted once for migration; new and later progress requires a favorite toy.
- `WorldBuilder` builds per-habitat geometry and restores saved plot plant visuals and basic growth/water state from the loaded session. Full upgrade effects and runtime Roblox restoration remain unverified.
- Habitat paths use the persisted `upgrades.path_style` level (legacy default 1) to select one of three server-defined materials/colors. The server-authoritative purchase path checks session, upgrade level, Bells, and habitat before changing the visual and recording progression; newly unlocked plot paths inherit the habitat's current style. The focused rules spec is not executed in this runner, and Roblox rendering/persistence behavior remains unverified.
- `EconomyManager.init()` owns the `PurchaseUpgrade` and `PurchaseFurniture` RemoteFunction handlers. Plot expansion creates a prompt-enabled plot in the player's registered habitat, restores any archived plant state, and commits Bells, upgrade level, quest progress, and active plot data only after world construction succeeds. `PlantRules` rejects indices beyond the unlocked level. Storage expansion changes inventory capacity. Watering-can purchases are enabled and its validated level reduces dewdrop use by charging once per one, two, or three water actions at levels one, two, or three; the plot's persisted `waterCount` determines the next charge. Decorative-tile purchases add and persist habitat decorations. Furniture purchases create prompt-enabled furniture parts in the player's registered habitat, record encoded placements in `data.furniture` before syncing, and apply per-instance placement offsets.
- `FurnitureManager` owns the `InteractFurniture` RemoteFunction handler through `init()`. The client passes the exact prompted instance; the handler validates its prompt class, type attributes, ancestry in the caller's habitat, active session, character root, and distance to that prompt's parent part (12 studs, matching `ProximityPrompt.MaxActivationDistance`). Chairs, benches, birdhouses, and birdbaths grant configured Bells through `EconomyManager` at most once per 10 minutes per type; other furniture only triggers the interaction effect. The short request throttle is cleared during player cleanup. Roblox remote behavior remains unverified.
- `SeasonConstants.getActiveEvents` derives annual event windows from UTC calendar dates; shared leap-aware date rules also select the current UTC season month. The active event's canonical `startDate` is the persisted reward activation ID. New annual activations reset event-owned claims, while legacy participation entries keep existing claimed rewards during migration.
- Event decoration prompts pass their event ID and exact prompt instance to the server, which validates active event/type, current session, caller-owned habitat ancestry, and distance to the prompted part. The HUD retrieves active events, exposes quest, discovered configured-creature, and participation reward claims, and provides purchase controls for all four seasonal decorations; server eligibility checks remain authoritative. Roblox client/UI behavior remains unverified.
- `DataStoreManager` imports `Constants` at module initialization with `WaitForChild` and validates saved upgrade IDs/levels against definitions. It fills missing plot records for purchased expansions and preserves supported plots beyond the current unlocked count in `lockedPlots`; those records return to active plot data when unlocked. Duplicate entries and indices beyond the maximum supported plot count fail closed rather than discarding saved state.
- `CreatureManager` scopes runtime instances and movement to each player's habitat and restores discovered creature types from the session. Shared creature definitions select distinct bunny hopping, sprite drifting, leafling foraging, tortoise strolling, and finch flutter movement profiles; the server clamps movement targets on all axes to the owning habitat. After each behavior-loop yield, it verifies the model is still in `Workspace` and its Humanoid and root are still model descendants before continuing. Engine physics and multiplayer isolation remain unverified.
- Run #42 cycle 1 reports review/QA and deterministic validation passed for its recorded recovery checkpoint. The cycle-3 recovery source claims were contradicted by current source inspection; the cycle-3 QA agent could not read the implementation diff, and the cycle-5 review addressed an empty documentation diff. Do not treat either as pipeline QA of gameplay source. No TestEZ runner, Roblox Studio/engine, multiplayer, or DataStore integration test has been executed. The generated `.rbxl` is only a Rojo build artifact.

Earlier run notes below are historical. The source currently uses `PlayerDataStoreV1`; prior documentation referring to `PocketHabitat_v2_PlayerData` did not match the implementation and must not be used to infer a second store or migration.

## Target player-owned habitat architecture

The desired architecture has one server-owned habitat runtime per player session.

### Ownership and registry

- The server creates an authoritative habitat record keyed by the Player.UserId obtained from Roblox's Player instance.
- The registry maps each user to exactly one active habitat runtime in that server.
- The habitat root and relevant descendants may expose OwnerUserId attributes for inspection, but attributes are metadata, not authorization. Server registries and server-side comparisons determine ownership.
- Clients never choose their own UserId, habitat owner, plot owner, resource owner, reward, or save key.
- All lookups begin from the server-supplied Player and resolve the target inside that player's registered habitat.

### Lifecycle

1. Player joins.
2. Server acquires cross-server save-session ownership.
3. Server loads, validates, and migrates saved data.
4. Server allocates the player's runtime habitat.
5. Server creates/restores its plots, resources, plants, upgrades, and discovered creatures.
6. Character spawns at that habitat.
7. Server validates and processes player interactions.
8. Session state is saved while the lease is valid.
9. On departure, the server performs a bounded final save, cleans runtime instances/connections, and releases session ownership.
10. BindToClose performs bounded work for remaining sessions.

Character respawns must reuse the existing habitat. A failed load or failed lock acquisition must not create a default save or a partially restored world.

### Resource subsystem

Resource node identity and availability are scoped to an owning habitat/session. A request resolves the node using the calling Player and server registry, then validates node identity, owner, character/root part, interaction distance, current cooldown, inventory capacity, and session state. Mutations and reward grants must be concurrency-safe and idempotent.

### Plant and plot subsystem

Each plot belongs to one habitat. Keep shared validation in PlantRules and extend it rather than duplicating rules in managers. Validate plot membership and ownership using the server registry. Persistent data stores serializable plot state only; runtime Instances and ProximityPrompts are reconstructed from validated data.

`PlantManager` schedules server-side maturity transitions for newly planted and restored plots. `PlantRules.isMature` is shared by the delayed transition, watering, and habitat restoration; callbacks verify the active session and exact registered habitat, and are invalidated during cleanup or harvest/replant. TestEZ and Roblox runtime behavior remain unverified.

### Creature subsystem

Creature discovery progress is stored per player. Runtime instances and behavior loops are parented/scoped to that player's habitat. Registry keys include ownership and creature identity. Movement boundaries derive from the owning habitat rather than fixed global coordinates. Cleanup disconnects loops and destroys only the leaving player's runtime objects.

### Economy, quest, and upgrade subsystems

Economy operations validate finite integer quantities, ownership, balance, capacity, and item definitions. Multi-step reward/purchase operations are ordered or rolled back safely.

Quest progress comes from server-confirmed gameplay actions, not client-supplied counters or unreliable inference from current inventory. Claims are idempotent and persistent.

An upgrade can be purchased only when its effect is implemented. Its effect must be applied to the habitat/runtime and restored from save data on rejoin.

## Persistence architecture

The current source uses the `PlayerDataStoreV1` DataStore and `player_<UserId>` keys. Preserve that current source format unless a deliberate migration is designed and tested.

The implemented session protocol uses atomic UpdateAsync to acquire an owner token and expiring lease. Each server maintains a unique session token per player. Saves and renewals verify that token inside an atomic update; renewal occurs every 120 seconds for a 300-second lease, and release persists data before clearing the lock. Transient final-release failures receive up to three delayed release-only retries without renewing the departing lease; if another server has already acquired the key, the stale local session is discarded rather than written. After retries are exhausted, the in-memory session remains until process teardown and the stored lease can expire. A stale server must not overwrite a newer session. The implementation uses bounded transient renewal retries and distinguishes:
- A successfully read missing key (new player).
- A successfully read valid existing record.
- A malformed/incompatible record.
- A read request failure or throttling.
- A lock held by another live session.
- A lost/expired lease.
- A failed save/release operation.

Only the first case may initialize default player data. The current implementation rejects malformed records and future envelope schema versions, normalizes legacy fields, and encodes spawn coordinates as numeric tables. Broader schema validation/migration, injected DataStore failure tests, and Roblox runtime verification remain outstanding. Never serialize Roblox Instances or other non-serializable runtime objects.

## Remote and interaction boundaries

- Roblox supplies Player automatically as the first OnServerInvoke callback argument for RemoteFunction:InvokeServer calls. Do not send LocalPlayer as an ordinary client argument.
- Roblox supplies Player automatically as the first OnServerEvent callback argument for RemoteEvent:FireServer calls.
- ProximityPrompt.Triggered provides playerWhoTriggered. Use the event signature and validate the request on the server.
- Validate types, ranges, session, ownership, target ancestry/registry membership, server-measured distance, cooldown, request rate, inventory, and current gameplay state before mutation.
- Client UI, hidden prompts, attributes, or local state are never authorization.

## Test boundaries

Pure shared rules should be tested directly through their production modules. External Roblox services and engine Instances should be isolated behind narrow adapters so service boundaries can be mocked without mocking the gameplay rules themselves.

TestEZ specifications exist for PlantRules and EconomyRules, but they have not been executed by a compatible Roblox/TestEZ runner. Run #32 passed Rojo, StyLua, and Selene only; it did not run Roblox engine, Studio, multiplayer, or DataStore integration tests. Never report those as passing without actual evidence.