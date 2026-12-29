# Spec Delta

## MODIFIED Requirements

### Requirement: Independent setup
The plugin SHALL run on Neovim 0.13+ without external dependencies. Setup SHALL enable window management, smooth scrolling, illumination and indent guides by default, allow each to be disabled independently and replace prior registrations without duplication.

#### Scenario: Scroll only
- **WHEN** setup runs twice with window management and illumination disabled
- **THEN** scroll mappings run once per key and the plugin installs neither window nor illumination mappings and no autowidth behavior

#### Scenario: Window only
- **WHEN** scrolling and illumination are disabled
- **THEN** window actions remain available and the plugin owns no scroll or illumination mappings

#### Scenario: Illumination only
- **WHEN** window management and scrolling are disabled
- **THEN** references are highlighted and navigable, and the plugin owns no window or scroll mappings

#### Scenario: Indent only
- **WHEN** window management, scrolling and illumination are disabled
- **THEN** indent guides work and the plugin installs no mappings

#### Scenario: Indent disabled
- **WHEN** setup runs again with `indent.enable = false`
- **THEN** all guides disappear and no indent drawing or event handling remains

## ADDED Requirements

### Requirement: Indent feature settings
Setup SHALL accept an `indent` table with `enable` and appearance settings but no mappings or animation. Repeated setup SHALL start from fresh indent defaults. Invalid indent settings SHALL be rejected before any existing registration changes.

#### Scenario: Fresh indent defaults
- **WHEN** setup runs with custom indent settings and then again with empty options
- **THEN** guides use the default appearance and exclusions

#### Scenario: Rejected settings
- **WHEN** setup receives an invalid indent setting while Decor is already active
- **THEN** it raises an error and the previous mappings, events and guides keep working
