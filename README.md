English | [Español](README.es.md)

# Rotation Helper Evolve

A combat rotation helper, 2-row HUD, `Auto Rotation` engine, leveling talent assistant, and verified meta-build catalog built specifically for **World of Warcraft: Forever** (`1.60.1`, Interface `16001`).

Based on **RotationHelper [Forever]** by **Ragunar** (EPL-2.0) and refined with mechanics and APL references from **WoWSims Forever**.

---

## Features

- **2-Row Evolve HUD**
  - **Top row (Now):** urgent situational actions (`Interrupt`, `Shield`, `Dispel`, `Root`) on the left, followed by priority #1, #2, active stance/aura reminders, and `offGcd` abilities.
  - **Bottom row (Cooldowns / DoTs):** active cooldowns and tracked target DoTs sorted left-to-right by shortest remaining time, with distinct visual timers.
  - **Native 360° GCD clock**, out-of-range tinting (`C_Spell.IsSpellInRange`), queued melee swing indicator (`NEXT` for `Heroic Strike`, `Cleave`, `Maul`, `Raptor Strike`), and C++-level hiding of uninterruptible grey casts (`SetAlphaFromBoolean`).
  - **Smart out-of-combat visibility:** optionally hides out of combat unless a persistent self-buff/stance is missing or a living hostile target is selected.
  - **Grid snap positioning:** unlock with `/rhe lock` or right-clicking the minimap button (`Shift` for free placement).
- **WoWSims Forever-Informed Combat Engine**
  - Per-target `GUID` DoT/debuff tracking (with `UNIT_SPELLCAST_SENT` target capture, orphan adoption, and automatic miss/resist/immune rollback).
  - Class mechanics, racials (offensive, defensive, and resource), proc overlays (`IsSpellOverlayed`), and resource/talent cost tracking across all 9 classes.
  - **Dual Spec support:** independent rotation assignments for `Primary` and `Secondary` talent groups, switching automatically even when both share the same spec tree.
- **Auto Rotation & Custom Editor**
  - Dynamic talent-aware `Auto Rotation` generator with `step.talent` / `step.noTalent` evaluation.
  - In-game visual rotation & situational editor with conditional `if`/`else` blocks and `RH1` import/export strings.
- **Talents & Verified Meta Builds (`166` Presets)**
  - Native octagonal Forever talent tree renderer (`C_SpecializationInfo` + `C_Traits`) for all 9 classes / 27 specs.
  - **166 verified `51/51` presets** across `Leveling`, `PvE`, and `PvP` from WoWSims Forever, Zockify, Wowhead Forever, and Mobalytics creators — with full author/source attribution and consensus notes.
  - Opt-in **leveling helper** inside the game's Talent window (`N`) highlighting the next recommended talent point (`51` cap enforced).
- **Opt-In Combat Debug Trace**
  - Zero-overhead when off (`debugMode = false`). Enable via `Settings` or `/rhe debug` to record a rolling combat flight trace (`Mark` / `Report` buttons) for troubleshooting and bug reports.
- **Full Isolation**
  - Dedicated `SavedVariables` (`RotationHelperEvolveDB`, `RotationHelperEvolveCharDB`), slash commands (`/rhe`), frames, keybindings, and WeakAuras event (`ROTATIONHELPEREVOLVE_RECOMMENDATION`) — safely coexists with the original `RotationHelper` addon.

---

## Installation

### Addon Managers (Recommended once listed)
- **WoWUp Hub / CurseForge / Wago:** search for **Rotation Helper Evolve** for WoW Forever (`16001`).

### Manual Installation (GitHub Releases)
1. Download the latest `RotationHelperEvolve-*.zip` from [GitHub Releases](https://github.com/ellugia/RotationHelperEvolve/releases).
2. Extract the `RotationHelperEvolve` folder into:
   `<WoW_Forever_Folder>/Interface/AddOns/RotationHelperEvolve`
3. Ensure `RotationHelperEvolve.toc` is directly inside `Interface/AddOns/RotationHelperEvolve/` (not nested in an extra folder).
4. Restart WoW or type `/reload`.

---

## Slash Commands & Controls

- **Minimap button:** Left-click opens the configuration window (`Overview`, `Rotations`, `Situational`, `Settings`, `Talents & Builds`); Right-click locks/unlocks the Evolve HUD.
- **Keybindings:** Configurable under `Game Menu -> Keybindings -> AddOns -> Rotation Helper Evolve` (Cooldowns, Interrupts, Defensives).

| Command | Description |
| --- | --- |
| `/rhe` or `/rhe toggle` | Enable or disable the addon |
| `/rhe options` | Open the main configuration window |
| `/rhe hud` | Toggle the 2-row Evolve HUD |
| `/rhe lock` | Lock or unlock HUD dragging (grid snap active; hold `Shift` for free move) |
| `/rhe aoe` | Cycle AoE mode (`auto` / `on` / `off`) |
| `/rhe role` | Cycle role override (`auto` / `dps` / `tank` / `healer`) |
| `/rhe builds` | Open `Talents & Builds` |
| `/rhe bind <English Name>` | Bind the spell hovered in your spellbook to an English rotation key |
| `/rhe test` | Highlight action bar glows for 8 seconds |
| `/rhe status` | Print current rotation, target, and missing spell diagnostics |
| `/rhe debug` | Toggle the opt-in combat flight recorder (`Mark` / `Report` dock) |
| `/rhe mark [note]` | Stamp a combat snapshot mark while debug mode is active |
| `/rhe report` | Open the copyable debug trace window (`save` / `clear` subcommands) |

*(Additional diagnostic commands: `/rhe power`, `/rhe overlay`, `/rhe range`, `/rhe enemies [watch]`, `/rhe immune`, `/rhe talents`.)*

---

## Credits & Attribution

- **RotationHelper [Forever]** by **Ragunar** ([EPL-2.0](LICENSE)) — original addon codebase, foundational rotation engine, and talent integration.
- **WoWSims Forever Contributors** — [github.com/wowsims/forever](https://github.com/wowsims/forever) — Forever talent tree schemas, PvE simulations, Action Priority Lists (APLs), and class mechanics reference.
- **Guide Creators** — **Zockify Team**, **Wowhead Forever Contributors**, and **Mobalytics WoW Forever** authors.

See [CREDITS.md](CREDITS.md) for the complete preset-by-preset attribution table.

---

## License

This project is licensed under the **Eclipse Public License - v 2.0 (EPL-2.0)**. See [LICENSE](LICENSE) for the full license text.
