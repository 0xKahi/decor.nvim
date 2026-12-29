# Spec Delta

## ADDED Requirements

### Requirement: Feature option validation
Setup SHALL reject invalid `enable` flags, negative, non-finite or non-numeric animation durations, invalid `windows.autowidth` settings and malformed `ignore.filetype` or `ignore.buftype` lists for `windows`, `smooth_scroll` and `illuminate` with an error naming the option, before changing any active configuration, mapping or autocmd.

#### Scenario: Invalid feature booleans, durations, autowidth or ignore lists
- **WHEN** setup receives a non-boolean `enable`, a negative, non-finite or non-numeric animation duration, an invalid `windows.autowidth.padding` or `windows.autowidth.filetype` entry, or a non-list/non-string `ignore.filetype` or `ignore.buftype` for `windows` or `illuminate`
- **THEN** setup fails with an error naming the option and the previous configuration, mappings and autocmds remain active

## MODIFIED Requirements

### Requirement: Indent feature settings
Setup SHALL accept an `ibl` table with `enable` and appearance settings but no mappings or animation. Repeated setup SHALL start from fresh indent defaults. Invalid indent settings SHALL be rejected before any existing registration changes.

#### Scenario: Fresh indent defaults
- **WHEN** setup runs with custom indent settings and then again with empty options
- **THEN** guides use the default appearance and exclusions

#### Scenario: Rejected settings
- **WHEN** setup receives an invalid indent setting, including a non-nil invalid `ibl.tab_char` or `ibl.scope.char` such as `false`, while Decor is already active
- **THEN** it raises an error naming the option and the previous mappings, events and guides keep working
