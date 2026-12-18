# WoW Forever Presets & Attribution Update Protocol

This document defines the exact, repeatable workflow for updating **RotationHelperEvolve** talent builds, rotations, and credits whenever WoW Forever receives a patch or an external guide updates.

## Core Rules (Non-Negotiable)

1. **Zero invented or hand-repaired builds:** Every preset in `Talents/Builds.lua` must come directly from a verified external guide or simulation repository. Never invent a build or silently fill missing talent points to 51.
2. **Mandatory attribution on every preset:** Every preset entry must include:
   - `source`: Platform name (`WoWSims Forever`, `Zockify Forever`, `Wowhead Forever`, `Mobalytics WoW Forever`).
   - `author`: Author or contributor credit shown on that source.
   - `url`: Direct link to the exact guide page or repository preset file.
   - `published`: Guide/commit publication date (`YYYY-MM-DD`).
   - `gameVersion`: Game client patch the build targets (e.g. `"1.60.1"`).
   - `verified`: Date (`YYYY-MM-DD`) when validated against the current Forever talent trees.
   - `consensus` *(optional)*: Note when another approved source publishes a matching (`>= 48/51` overlap) or identical (`51/51`) build.
3. **Strict validation against Forever talent trees:** Every preset must pass `51/51` points, valid Forever talent names, valid rank limits, valid row/prerequisite unlocks, and valid spells in `Data/SpellData.lua`. Stale or broken guides (<51 pts, removed talents) are logged as `STALE/DROPPED` and excluded automatically.
4. **Fixed category & priority order:**
   - Category tabs order: **`Leveling` -> `PvE` -> `PvP`**.
   - Within **`PvE`**, **`WoWSims Forever`** always ranks first (simulated max output), followed by validated distinct variants from **`Wowhead Forever`** / **`Zockify Forever`**.
   - Within **`Leveling`**, **`Zockify Forever`** / **`Mobalytics WoW Forever`** rank in order of official guide recommendation.
   - Within **`PvP`**, **`Wowhead Forever`** / **`Mobalytics WoW Forever`** rank first when valid (`51/51`).
   - Empty categories stay empty — never pad with unverified builds.

## Approved Sources

| Category | Primary Source | Secondary Source | Extraction Method |
| --- | --- | --- | --- |
| `PvE` | **WoWSims Forever** (`github.com/wowsims/forever`) | **Wowhead Forever** / **Zockify Forever** | Automated via `tools/sync_wowsims.ps1` + curated `tools/external_guides.json` |
| `Leveling` | **Zockify Forever** (`zockify.com/forever/<class>/leveling/`) | **Mobalytics WoW Forever** | Extracted from guide into `tools/external_guides.json` |
| `PvP` | **Wowhead Forever** / **Mobalytics WoW Forever** | **Zockify Forever** | Extracted from guide into `tools/external_guides.json` |

## Standard Update Workflow (After a Game Patch or Guide Change)

Run commands from the addon root (`<addon-root>`):

1. **Refresh official Forever talent trees & WoWSims Forever presets:**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\sync_wowsims.ps1
   ```
   Downloads all 9 `ui/sim/talents/trees/*.json` files and decodes current `wowsims/forever` PvE builds into `tools/sources/`.

2. **Validate & regenerate `Talents/Builds.lua` + `CREDITS.md`:**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build_presets.ps1
   ```
   Check the console summary:
   - **`VALID`**: Passed `51/51` tree + spell checks.
   - **`STALE/DROPPED`**: A guide broke after a patch or has removed talents (prints exact talent/reason). Update or remove that entry in `tools/external_guides.json` (and re-run), or report missing spells in `Data/SpellData.lua`.
   - **`CONSENSUS`**: Lists cross-source matches automatically detected (`>= 48/51` shared points; `51/51` duplicates consolidated under primary source).

3. **Run static checks & Lua tests:**
   - Syntax check (`luac5.1.exe -p`) on all `.lua` files -> `0 errors`.
   - Lint (`luacheck.exe`) -> `0 warnings / 0 errors` (ignoring WoW globals / line length / unused args).
   - Verify in-game and with any local Lua test scripts before tagging a release.

4. **Packaging note:**
   - `.pkgmeta` excludes `tools/`, `docs/`, `.git/`, `.github/`, `.gitignore`, `.luacheckrc`, and local IDE/index folders while keeping `LICENSE`, `README.md`, `CHANGELOG.md`, and `CREDITS.md` in the packaged addon.
