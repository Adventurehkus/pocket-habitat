# Implementation Plan: Habitat Owner-Scoping Validation

## Issue
Seasonal decoration placement and persistence currently lack rigorous validation that decorations are scoped to the player's specific habitat owner and that restore operations properly validate ownership during habitat rejoin.

## Proposed Runtime Gameplay Improvement

### Goal: Add comprehensive habitat owner-scoping validation to seasonal decoration placement and restore operations

### Scope
- Add validation in `WorldBuilder.addSeasonalDecor` to verify placement is within habitat bounds
- Add ownership verification in `SeasonalDecorationsManager` to ensure decorations are placed in player-owned habitats
- Add habitat attribute verification during restoration to prevent unauthorized decorations from other players

### Changes Required

#### 1. WorldBuilder.lua modifications
```lua
function WorldBuilder.addSeasonalDecor(
    habitat: Folder,
    decorType: string,
    position: Vector3
): (boolean, string)
    -- Add validation for habitat BaseOffset and size
    -- Add bounds checking for decorative positions
    -- Ensure seasonal decorations don't overlap
end
```

#### 2. SeasonalDecorationsManager.lua modifications
```lua
function SeasonalDecorationsManager.handlePurchase(...)
    -- Add explicit habitat ownership verification
    -- Ensure session-habitat binding is validated
end

function SeasonalDecorationsManager.handleInteraction(...)
    -- Re-verify habitat is owned by the caller
end
```

#### 3. HabitatManager.lua (existing helper, may need enhancement)
```lua
-- Possibly add more thorough habitat ownership verification
```

### Validated Behavior
- Decoration placement is valid only if it's within the habitat's defined bounds
- Seasonal decorations respect habitat BaseOffset for proper spatial positioning
- Restoration rejects decorations from other player's habitats
- Multiplayer isolation is maintained during decoration placement and interaction
- Owner-scoping prevents cross-player decoration interference

### Testing Approach
- Static validation: Rojo build, StyLua, Selene (PASS)
- Code review: Independent source QA (PENDING)
- Runtime verification: Roblox Studio (BLOCKED - requires runner)

### Evidence Documentation
- Document in docs/TESTING.md under "Seasonal decoration owner-scoping"
- Update docs/AUTONOMOUS_RECOVERY.md with validation results
