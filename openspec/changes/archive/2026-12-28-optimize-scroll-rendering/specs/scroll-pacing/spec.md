# Spec Delta

## ADDED Requirements

### Requirement: Incremental viewport updates
On safe, uniform display rows, the plugin SHALL update the viewport incrementally whenever native scrolling and cursor movement can represent the intended frame. Unequal cursor and viewport travel alone SHALL NOT cause full viewport restoration on each frame. The final view and scroll setting SHALL remain exact.

#### Scenario: Leaving the start of a file
- **WHEN** CTRL-D starts on line one of a long unwrapped buffer with scrolloff eight and the viewport and cursor advance by different distances
- **THEN** representable frames scroll incrementally without repeatedly restoring the entire viewport and the final view matches native CTRL-D

#### Scenario: Approaching a boundary
- **WHEN** CTRL-U approaches the start or CTRL-D approaches the end and only the cursor can continue moving
- **THEN** cursor-only frames keep the viewport stationary without reapplying it when cursor movement alone suffices

#### Scenario: Constrained frame
- **WHEN** editor constraints prevent incremental movement from producing the intended safe frame
- **THEN** the plugin may correct the view and SHALL still reach the exact valid destination without replaying missed frames

### Requirement: No redundant motion at the repeat limit
When the configured lead limit already precludes any further extension, an identical uncounted repeat SHALL leave the visible view, pending destination and scheduled progress unchanged without temporarily visiting the pending destination.

#### Scenario: Saturated hold
- **WHEN** another CTRL-D arrives while the pending target is already two full half pages ahead at the default limit
- **THEN** no viewport movement occurs for that input and the next scheduled frame proceeds on the existing timeline
