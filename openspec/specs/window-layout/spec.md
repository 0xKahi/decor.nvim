# window-layout Specification

## Purpose

Keep the focused editor readable while protecting sidebars and allowing reversible zoom in each tab.

## Requirements

### Requirement: Focus sizing
The plugin SHALL read `windows.autowidth.enable` (default true), `padding` (default 5) and `filetype` (default help padding 3) from the autowidth table. With autowidth enabled, the plugin SHALL target the larger of the focused split's equal share and its textwidth (80 when zero) plus configured padding, limited by available space and split minima. Filetype padding SHALL override general padding.

#### Scenario: Focus a narrow editor
- **WHEN** a split with zero textwidth, padding 5 and a fair share of 70 columns gains focus with adequate space
- **THEN** its width becomes 85 columns

#### Scenario: Help override
- **WHEN** help has textwidth 78, padding 3 and a fair share of 70 with room to grow
- **THEN** its focused width becomes 81 columns

#### Scenario: Insufficient space
- **WHEN** the desired width would shrink another split below its minimum
- **THEN** the focused split takes only the available space without violating that minimum

### Requirement: Protected windows
Floating, command-line and configured excluded windows by filetype or buftype SHALL NOT trigger layout changes or end zoom. Layout operations SHALL preserve excluded split dimensions and respect fixed axes where the layout permits.

#### Scenario: Picker during zoom
- **WHEN** a floating picker gains focus and closes over a zoomed editor
- **THEN** the editor stays zoomed with its restore point intact

#### Scenario: Pinned sidebar
- **WHEN** focus moves between two flexible editors beside an excluded sidebar
- **THEN** the sidebar retains its width

### Requirement: Tab-local zoom
The normal-mode actions `maximize`, `maximize_vertically` and `maximize_horizontally` under `windows.keymaps` (defaults CTRL-W z, CTRL-W _ and CTRL-W |) SHALL toggle maximum feasible size on both axes, height only and width only respectively. Repeating the toggle in an unchanged layout SHALL restore the prior dimensions in that tab only.

#### Scenario: Custom window mappings
- **WHEN** windows.keymaps overrides maximize with <leader>wz and disables equalize
- **THEN** the custom key toggles zoom, neither default for those actions is registered and the two axis defaults remain

#### Scenario: No window keymaps
- **WHEN** windows.keymaps is false and autowidth is enabled
- **THEN** qualifying focus changes still resize editors without installing any window shortcuts

#### Scenario: Axis toggle
- **WHEN** the user toggles height zoom twice in a nested layout
- **THEN** width never changes and original heights return

#### Scenario: Independent tabs
- **WHEN** two tabs are zoomed and one is restored
- **THEN** the other tab retains its own zoom and restore point

#### Scenario: Change editor
- **WHEN** another eligible split in the same tab receives focus while zoomed
- **THEN** zoom ends, prior dimensions return and enabled autowidth applies to the new focus

#### Scenario: Stale snapshot
- **WHEN** a split is added or removed or the editor grid changes size
- **THEN** the plugin discards obsolete restore dimensions rather than applying them to a changed layout

### Requirement: Equalize splits
The normal-mode `windows.keymaps.equalize` action (default CTRL-W =) SHALL clear zoom and distribute available space evenly among flexible splits on both axes, accounting for nested branches, separators and fixed dimensions. Autowidth SHALL NOT undo this until a new qualifying event.

#### Scenario: Uneven editors
- **WHEN** two side-by-side editors beside a fixed-width sidebar are equalized
- **THEN** their widths differ by at most one column and the sidebar width is unchanged
