English | [Español](CHANGELOG.es.md)

# Changelog

All notable changes to **RotationHelperEvolve** are documented in this file.

## [0.9.0] - 2026-12-18

Initial public release for **WoW Forever** (`1.60.1`, Interface `16001`).

### Overview Dashboard & Unified Settings (`Options/SettingsTab.lua`, `Options/Options.lua`)
- Added the **Overview** landing tab displaying the addon crest, active spec/rotation/talent plan summary, quick Combat Controls (`AoE Mode`, Cooldowns/Interrupts/Defensives switches), and HUD quick actions.
- Reorganized **Settings** into three focused subtabs (`HUD`, `Combat`, `Colors`) with boxed card sections and streamlined layout.
- Made rotation and situational editor cards more compact (`48px` collapsed / `114px` expanded) for denser overview and smoother scrolling.

### Opt-In Combat Debug Recorder (`Core/DebugTrace.lua`, `Core/Core.lua`, `UI/UI.lua`)
- Added a zero-overhead opt-in combat flight recorder (`debugMode = false` by default), draggable 2-button dock (`Mark` / `Report`), rolling event buffer, and copyable report viewer (`/rhe debug`, `/rhe mark`, `/rhe report`).

### Orphan Debuff Adoption (`Game/SpellBook.lua`, `Core/Core.lua`)
- Improved `UNIT_SPELLCAST_SENT` target resolution (`target`, `softenemy`, `mouseover`, `focus`, `softfriend`) and normalized target names.
- Added `AdoptOrphanDebuffs` on target change so DoTs/debuffs cast before a GUID mark was resolved migrate cleanly to the enemy's GUID (including mutual Warlock Bane cleanup).

### Release Packaging, Licensing & Cleanup
- Added official **EPL-2.0** `LICENSE`, bilingual documentation (`README.md`, `README.es.md`, `CHANGELOG.md`, `CHANGELOG.es.md`), and complete attribution to **Ragunar** (*RotationHelper [Forever]*) and **WoWSims Forever**.
- Added GitHub Actions release automation (`.github/workflows/release.yml` using `BigWigsMods/packager@v2`), hardened `.gitignore` and `.pkgmeta`, and dynamic TOC version resolution in `Core/Core.lua`.
- Removed `55.3 MB` of unused `Textures/Specs/*.tga` legacy art assets.

---

## Pre-Release Development History

### [1.9.9-evolve.5] - 2026-12-18

#### Racial Abilities (`Data/SpellData.lua`, `Data/Rotations.lua`, `Engine/Engine.lua`, `Engine/Buffs.lua`, `Engine/Immunity.lua`, `Game/SpellBook.lua`, `UI/Glow.lua`)
- Integrated support for offensive, defensive, and resource racial abilities across all rotations and combat evaluations.

#### Meta Builds Catalog & Update Pipeline (`Talents/Builds.lua`, `Options/Options.lua`, `CREDITS.md`, `.pkgmeta`, `tools/`)
- Unified catalog of **166 presets** across all 9 classes and 27 specs sorted by `Leveling`, `PvE`, and `PvP`, with full attribution (author, source, publish date, game version), cross-guide consensus detection, and stale-version/talent warnings.
- Added `Copy link` button, embedded rotation priority preview in `Meta Builds`, and reproducible sync/validation tooling in `tools/`.

#### Talent-Aware Auto Rotation (`Data/Rotations.lua`, `Engine/Custom.lua`, `Engine/Engine.lua`, `Game/Spec.lua`, `Options/Options.lua`)
- Added dynamic `Auto Rotation` generator driven by active player talents (`step.talent` / `step.noTalent`) with reliability notice and `Use Auto Rotation` shortcut.

#### Leveling Helper & Talent Trees (`Talents/TalentWindow.lua`, `Talents/Trees.lua`, `Core/Core.lua`, `Options/SettingsTab.lua`, `Options/Options.lua`)
- Integrated smart leveling bar in the in-game Talent window (`talentHelper`, active when unspent points are available) with native `ProcLoop` highlight on the next recommended talent and level-up chat notice.
- Added native rank-scaling tooltips (`GameTooltip:SetTraitEntry`), `Reset` button, `XX / 51` counter, and hard `51`-point cap across manual plans and build copies.

### [1.9.9-evolve.4] - 2026-12-17

#### Spec Assignment & Dual Spec (`Game/Spec.lua`, `Engine/Custom.lua`, `Core/Core.lua`, `Options/Options.lua`)
- Independent rotation mapping per talent group (`Primary` / `Secondary`) and spec (`1:spec` / `2:spec` in `bySpec`), switching automatically even when both groups share the same spec.
- Migrated prior assignments, added `ACTIVE_PLAYER_SPECIALIZATION_CHANGED` / `PLAYER_SPECIALIZATION_CHANGED` listeners, and removed duplicate `RH ...` variant rotations and manual `Style` selector.

#### Unified Talents & Meta Builds Window (`Talents/Trees.lua`, `Options/Options.lua`, `UI/UI.lua`)
- Integrated `Meta Builds` inside `Talents & Builds` (removing the separate popup).
- Native WoW Forever talent tree reading (`C_SpecializationInfo` + `C_Traits`), dynamic icon scaling, octagonal native borders (`talents-node-square-*`), prerequisite arrows from `visibleEdges`, and compact `56px` horizontal `Order:` strip.

### [1.9.9-evolve.3] - 2026-12-16

#### Uninterruptible Cast Masking (`Game/SpellBook.lua`, `Engine/Engine.lua`, `Engine/Custom.lua`, `UI/BarsUI.lua`, `UI/Glow.lua`)
- Captured native secret boolean `notInterruptible` from `UnitCastingInfo` / `UnitChannelInfo` (`16001`) and `UNIT_SPELLCAST_NOT_INTERRUPTIBLE`.
- Masked `Interrupt` HUD tiles and action bar glows in C++ via `SetAlphaFromBoolean(notInterruptible, 0, 1)` (`secretMask`), keeping the top row centered and preserving normal rotation glow on shared spells (e.g., `Earth Shock`).

### [1.9.9-evolve.2] - 2026-12-15

#### Native WoW Forever UI (`Options/Options.lua`, `Options/SettingsTab.lua`, `UI/UI.lua`, `Textures/logo.tga`)
- Unified configuration frame using native `PortraitFrameTemplateNoCloseButton`, `InsetFrameTemplate`, `UIPanelButtonTemplate`, side tabs (`LargeSideTabButtonTemplate`), contextual header, and custom crest (`Textures/logo.tga`).
- Updated minimap button (left-click opens options, right-click toggles HUD lock) and made talent window bar opt-in (`talentWindowBar = false`).
- Removed legacy classic overlay (`UI/Overlay.lua`) and floating helper frame while keeping action bar glows (`UI/Glow.lua`).

### [1.9.9-evolve.1] - 2026-12-15

Base: **RotationHelper [Forever] 1.9.9** (by Ragunar).

#### Isolation & Compatibility (`RotationHelperEvolve`)
- Full isolation from the original addon (`RotationHelperEvolveDB`, `RotationHelperEvolveCharDB`, `/rhe` commands, global frames, `Bindings.xml`, and `ROTATIONHELPEREVOLVE_RECOMMENDATION` WeakAuras event), plus one-click settings/rotations/plans import from original `RotationHelper`.

#### 2-Row Evolve HUD (`UI/BarsUI.lua`, `Options/SettingsTab.lua`)
- Centered 2-row HUD with smooth horizontal tile transitions, global combat fade, strict resource-retention on top row, 360° GCD clock, `NEXT` queued-swing highlight, out-of-range indicator, distinct Cooldown vs DoT timers, out-of-combat smart visibility, and full-screen magnetic grid snap.

#### Combat Engine, DoTs & WoWSims Forever Accuracy (`Game/SpellBook.lua`, `Core/Core.lua`, `Engine/Engine.lua`, `Data/SpellData.lua`)
- Per-GUID debuff tracking with `UNIT_SPELLCAST_SENT` target capture, rank/talent tooltip duration parsing, `UNIT_COMBAT` miss/resist rollback, Lua multi-return fixes in `SpellCostFor`/`Calibrate`/`ResolveStep`, and class mechanics calibrated against `wowsims/forever`.
