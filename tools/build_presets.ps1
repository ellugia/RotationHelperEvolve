param(
    [string]$AddonRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "Stop"

$treesDir     = Join-Path $PSScriptRoot "sources\trees"
$wowsimsPath  = Join-Path $PSScriptRoot "sources\wowsims_presets.json"
$externalPath = Join-Path $PSScriptRoot "external_guides.json"
$spellPath    = Join-Path $AddonRoot "Data\SpellData.lua"
$buildsPath   = Join-Path $AddonRoot "Talents\Builds.lua"
$creditsPath  = Join-Path $AddonRoot "CREDITS.md"

function Lua-Esc {
    param([string]$s)
    if ($null -eq $s) { return "" }
    return ($s -replace '\\', '\\' -replace '"', '\"' -replace "`r", ' ' -replace "`n", ' ')
}

function Load-Json {
    param([string]$Path)
    return (Get-Content -Path $Path -Raw -Encoding UTF8 | ConvertFrom-Json)
}

# Load official Forever talent trees
$treesByClass = @{}
foreach ($c in @("warrior", "rogue", "warlock", "mage", "priest", "hunter", "paladin", "shaman", "druid")) {
    $tJson = Load-Json (Join-Path $treesDir "$c.json")
    $byTree = @{}
    $byName = @{}
    foreach ($tree in $tJson) {
        $byTree[$tree.name] = $tree
        foreach ($tl in $tree.talents) {
            $byName[$tl.fancyName] = [pscustomobject]@{
                tree      = $tree.name
                fancyName = $tl.fancyName
                maxPoints = [int]$tl.maxPoints
                rowIdx    = [int]$tl.location.rowIdx
                colIdx    = [int]$tl.location.colIdx
                prereq    = $tl.prereqLocation
            }
        }
    }
    $treesByClass[$c.ToUpperInvariant()] = @{ trees = $tJson; byTree = $byTree; byName = $byName }
}

# Load valid spell names from SpellData.lua
$spellText = Get-Content -Path $spellPath -Raw -Encoding UTF8
$knownSpells = @{}
foreach ($m in [regex]::Matches($spellText, '\["([^"]+)"\]\s*=')) {
    $knownSpells[$m.Groups[1].Value] = $true
}

$buildsRaw = Get-Content -Path $buildsPath -Raw -Encoding UTF8
$wsData    = Load-Json $wowsimsPath
$extData   = Load-Json $externalPath

$candidates = @()
$wsList = if ($wsData.presets) { $wsData.presets } else { $wsData.lote1 }
foreach ($b in $wsList) { $candidates += $b }
foreach ($b in $extData.guides) { $candidates += $b }

function Validate-Build {
    param($b)
    $cls = $b.class
    $treeInfo = $treesByClass[$cls]
    if (-not $treeInfo) { return "Unsupported class '$cls'" }

    $ranks = @{}
    $sumRanks = 0
    foreach ($prop in $b.ranks.PSObject.Properties) {
        $name = $prop.Name
        $pts  = [int]$prop.Value
        $meta = $treeInfo.byName[$name]
        if (-not $meta) { return "Removed or unknown talent '$name'" }
        if ($pts -lt 1 -or $pts -gt $meta.maxPoints) { return "Invalid rank $pts/$($meta.maxPoints) on '$name'" }
        $ranks[$name] = $pts
        $sumRanks += $pts
    }
    if ($sumRanks -ne 51) { return "Total points $sumRanks ~= 51 (stale/incomplete)" }

    $sumOrder = 0
    $orderCounts = @{}
    foreach ($st in $b.order) {
        $name = $st.name
        $pts  = [int]$st.points
        $meta = $treeInfo.byName[$name]
        if (-not $meta) { return "Removed talent '$name' in order" }
        if ($meta.tree -ne $st.tree) { return "Wrong tree '$($st.tree)' for '$name' (expected '$($meta.tree)')" }
        $orderCounts[$name] = ($orderCounts[$name] -as [int]) + $pts
        $sumOrder += $pts
    }
    if ($sumOrder -ne 51) { return "Order points sum $sumOrder ~= 51" }
    foreach ($k in $ranks.Keys) {
        if ($orderCounts[$k] -ne $ranks[$k]) { return "Order vs ranks mismatch on '$k' ($($orderCounts[$k]) vs $($ranks[$k]))" }
    }
    foreach ($k in $orderCounts.Keys) {
        if (-not $ranks.ContainsKey($k)) { return "Extra talent '$k' in order" }
    }

    foreach ($tree in $treeInfo.trees) {
        $belowRowPts = @{}
        for ($r = 0; $r -le 8; $r++) { $belowRowPts[$r] = 0 }
        foreach ($tl in $tree.talents) {
            $p = if ($ranks.ContainsKey($tl.fancyName)) { $ranks[$tl.fancyName] } else { 0 }
            if ($p -gt 0) {
                for ($r = $tl.location.rowIdx + 1; $r -le 8; $r++) { $belowRowPts[$r] += $p }
            }
        }
        foreach ($tl in $tree.talents) {
            $p = if ($ranks.ContainsKey($tl.fancyName)) { $ranks[$tl.fancyName] } else { 0 }
            if ($p -gt 0) {
                $reqPts = $tl.location.rowIdx * 5
                if ($belowRowPts[$tl.location.rowIdx] -lt $reqPts) {
                    return "Tier gate failed for '$($tl.fancyName)' ($($belowRowPts[$tl.location.rowIdx]) < $reqPts)"
                }
                if ($tl.prereqLocation) {
                    $pre = $tree.talents | Where-Object { $_.location.rowIdx -eq $tl.prereqLocation.rowIdx -and $_.location.colIdx -eq $tl.prereqLocation.colIdx } | Select-Object -First 1
                    if ($pre) {
                        $prePts = if ($ranks.ContainsKey($pre.fancyName)) { $ranks[$pre.fancyName] } else { 0 }
                        if ($prePts -lt $pre.maxPoints) {
                            return "Prerequisite '$($pre.fancyName)' ($prePts/$($pre.maxPoints)) unmet for '$($tl.fancyName)'"
                        }
                    }
                }
            }
        }
    }

    if (-not $b.source -or -not $b.author -or -not $b.url) {
        return "Missing mandatory attribution (source/author/url)"
    }
    if (-not $b.gameVersion) {
        return "Missing mandatory gameVersion"
    }
    if (-not $b.published -and -not $b.verified) {
        return "Missing mandatory published/verified date"
    }
    return $null
}

$valid = @()
$dropped = @()
foreach ($cand in $candidates) {
    $err = Validate-Build $cand
    if ($err) {
        $dropped += [pscustomobject]@{ class = $cand.class; spec = $cand.spec; title = $cand.title; source = $cand.source; reason = $err }
    } else {
        $cand | Add-Member -NotePropertyName consensusList -NotePropertyValue @() -Force
        $valid += $cand
    }
}

$sourcePriority = @{
    "WoWSims Forever"        = 1
    "Zockify Forever"        = 2
    "Mobalytics WoW Forever" = 3
    "Wowhead Forever"        = 4
}
$catPriority = @{ "leveling" = 1; "pve" = 2; "pvp" = 3 }

function Get-Overlap {
    param($a, $b)
    $ov = 0
    foreach ($p in $a.ranks.PSObject.Properties) {
        $bProp = $b.ranks.PSObject.Properties[$p.Name]
        if ($bProp) {
            $ov += [Math]::Min([int]$p.Value, [int]$bProp.Value)
        }
    }
    return $ov
}

$kept = @()
$consensusNotes = @()
$byBucket = $valid | Group-Object { "$($_.class)|$($_.spec)|$($_.category)" }
foreach ($grp in $byBucket) {
    $sorted = $grp.Group | Sort-Object @{ Expression = { $sourcePriority[$_.source] } }, @{ Expression = { $_.title } }
    $accepted = @()
    foreach ($item in $sorted) {
        $mergedExact = $false
        foreach ($prev in $accepted) {
            $ov = Get-Overlap $prev $item
            if ($ov -eq 51) {
                if ($prev.source -ne $item.source) {
                    if ($prev.consensusList -notcontains $item.source) { $prev.consensusList += $item.source }
                    $consensusNotes += "$($item.class) $($item.spec) [$($item.category)]: '$($prev.title)' ($($prev.source)) == '$($item.title)' ($($item.source)) [51/51]"
                }
                $mergedExact = $true
                break
            } elseif ($ov -ge 48 -and $prev.source -ne $item.source) {
                if ($prev.consensusList -notcontains $item.source) { $prev.consensusList += $item.source }
                if ($item.consensusList -notcontains $prev.source) { $item.consensusList += $prev.source }
                $consensusNotes += "$($item.class) $($item.spec) [$($item.category)]: '$($prev.title)' ($($prev.source)) ~ '$($item.title)' ($($item.source)) [$ov/51]"
            }
        }
        if (-not $mergedExact) {
            $accepted += $item
        }
    }
    $kept += $accepted
}

$specOrderMap = @{
    arms = 1; fury = 2; protection = 3;
    retribution = 4;
    assassination = 1; combat = 2; subtlety = 3;
    affliction = 1; demonology = 2; destruction = 3;
    arcane = 1; fire = 2; frost = 3;
    discipline = 1; holy = 2; shadow = 3;
    beastmastery = 1; marksmanship = 2; survival = 3;
    elemental = 1; enhancement = 2; restoration = 3;
    balance = 1; feral = 2
}

$neededRotKeys = @($kept | ForEach-Object { $_.stepsKey } | Where-Object { $_ -and $_ -ne "" } | Sort-Object -Unique)

$rotDefs = [ordered]@{
    W_ARMS_LVL = @"
    W_ARMS_LVL = {
        { spell = "Overpower" },
        { spell = "Battle Stance", notForm = "battle" },
        { spell = "Victory Rush" },
        { spell = "Sweeping Strikes", mode = "aoe", missingBuff = true },
        { spell = "Demoralizing Shout", debuff = "Demoralizing Shout", refresh = 2, defensive = "hit" },
        { spell = "Rend", debuff = "Rend", refresh = 0 },
        { spell = "Mortal Strike" },
        { spell = "Slam" },
        { spell = "Spearing Strike", knows = "Spearing Strike" },
        { spell = "Thunder Clap", mode = "aoe" },
        { spell = "Cleave", mode = "aoe", minRage = 60, offGcd = true },
        { spell = "Execute", hpBelow = 20 },
        { spell = "Heroic Strike", mode = "st", minRage = 60, hpAbove = 20, offGcd = true },
    },
"@
    W_ARMS_PVE = @"
    W_ARMS_PVE = {
        { spell = "Overpower" },
        { spell = "Battle Stance", mode = "st", notForm = "battle" },
        { spell = "Battle Stance", mode = "aoe", notForm = "battle", unlessReady = "Whirlwind" },
        { spell = "Berserker Stance", mode = "aoe", notForm = "berserker", ifReady = "Whirlwind" },
        { spell = "Rend", debuff = "Rend", refresh = 0 },
        { spell = "Sweeping Strikes", mode = "aoe", missingBuff = true },
        { spell = "Mortal Strike" },
        { spell = "Spearing Strike", knows = "Spearing Strike" },
        { spell = "Execute", hpBelow = 20 },
        { spell = "Whirlwind", mode = "aoe" },
        { spell = "Sunder Armor", debuff = "Sunder Armor", stacksBelow = 5, notRaid = true },
        { spell = "Thunder Clap", debuff = "Thunder Clap", refresh = 2 },
        { spell = "Demoralizing Shout", debuff = "Demoralizing Shout", refresh = 2, defensive = "hit" },
        { spell = "Cleave", mode = "aoe", minRage = 45, offGcd = true },
        { spell = "Slam" },
        { spell = "Heroic Strike", mode = "st", minRage = 40, hpAbove = 20, offGcd = true },
    },
"@
    W_ARMS_PVP = @"
    W_ARMS_PVP = {
        { spell = "Overpower" },
        { spell = "Battle Stance", mode = "st", notForm = "battle" },
        { spell = "Hamstring", debuff = "Hamstring", refresh = 2 },
        { spell = "Rend", debuff = "Rend", refresh = 0 },
        { spell = "Mortal Strike" },
        { spell = "Sweeping Strikes", mode = "aoe", missingBuff = true },
        { spell = "Whirlwind", mode = "aoe" },
        { spell = "Execute", hpBelow = 20 },
        { spell = "Heroic Strike", minRage = 65, offGcd = true },
    },
"@
    W_FURY_LVL = @"
    W_FURY_LVL = {
        { spell = "Berserker Stance", notForm = "berserker" },
        { spell = "Battle Shout", refresh = 5 },
        { spell = "Victory Rush" },
        { spell = "Overpower", maxRage = 30 },
        { spell = "Execute", hpBelow = 20 },
        { spell = "Bloodthirst" },
        { spell = "Whirlwind", mode = "aoe" },
        { spell = "Reckless Swings", knows = "Reckless Swings" },
        { spell = "Cleave", mode = "aoe", minRage = 45, offGcd = true },
        { spell = "Heroic Strike", mode = "st", minRage = 40, offGcd = true },
    },
"@
    W_FURY_PVE = @"
    W_FURY_PVE = {
        { spell = "Overpower", maxRage = 30 },
        { spell = "Berserker Stance", notForm = "berserker" },
        { spell = "Battle Shout", refresh = 5 },
        { spell = "Execute", hpBelow = 20 },
        { spell = "Whirlwind", mode = "aoe" },
        { spell = "Bloodthirst" },
        { spell = "Whirlwind", mode = "st" },
        { spell = "Reckless Swings", knows = "Reckless Swings" },
        { spell = "Death Wish", missingBuff = true },
        { spell = "Sunder Armor", debuff = "Sunder Armor", stacksBelow = 5, notRaid = true },
        { spell = "Cleave", mode = "aoe", minRage = 60, offGcd = true },
        { spell = "Heroic Strike", mode = "st", minRage = 65, offGcd = true },
        { spell = "Hamstring", minRage = 85 },
    },
"@
    W_PROT_LVL = @"
    W_PROT_LVL = {
        { spell = "Defensive Stance", notForm = "defensive" },
        { spell = "Shield Block", offGcd = true, defensive = "hit" },
        { spell = "Victory Rush" },
        { spell = "Revenge" },
        { spell = "Shield Slam" },
        { spell = "Thunder Clap", mode = "aoe" },
        { spell = "Sunder Armor", mode = "st", stacksBelow = 3 },
        { spell = "Demoralizing Shout", debuff = "Demoralizing Shout", refresh = 2, defensive = "hit" },
        { spell = "Heroic Strike", mode = "st", minRage = 35, offGcd = true },
        { spell = "Cleave", mode = "aoe", minRage = 35, offGcd = true },
    },
"@
    W_PROT_FURY = @"
    W_PROT_FURY = {
        { spell = "Defensive Stance", notForm = "defensive" },
        { spell = "Shield Block", offGcd = true, defensive = "hit" },
        { spell = "Revenge" },
        { spell = "Bloodthirst" },
        { spell = "Execute", hpBelow = 20 },
        { spell = "Sunder Armor", debuff = "Sunder Armor", stacksBelow = 5 },
        { spell = "Thunder Clap", mode = "aoe" },
        { spell = "Battle Shout", buffRefresh = 10 },
        { spell = "Demoralizing Shout", debuff = "Demoralizing Shout", refresh = 2, defensive = "hit" },
        { spell = "Heroic Strike", mode = "st", minRage = 30, offGcd = true },
        { spell = "Cleave", mode = "aoe", minRage = 30, offGcd = true },
    },
"@
    RG_ASSN_PVE = @"
    RG_ASSN_PVE = {
        { spell = "Slice and Dice", minCombo = 1, refresh = 5 },
        { spell = "Cold Blood", minCombo = 5, missingBuff = true },
        { spell = "Blade Flurry", mode = "aoe", missingBuff = true },
        { spell = "Rupture", mode = "st", minCombo = 5, debuff = "Rupture", refresh = 0, needBuffRemain = { "Slice and Dice", 6 } },
        { spell = "Eviscerate", minCombo = 5, needBuffRemain = { "Slice and Dice", 5 } },
        { spell = "Mutilate" },
        { spell = "Backstab", missing = "Mutilate" },
        { spell = "Sinister Strike", missing = "Mutilate" },
    },
"@
    RG_ASSN_PVP = @"
    RG_ASSN_PVP = {
        { spell = "Cold Blood", minCombo = 5, missingBuff = true },
        { spell = "Eviscerate", minCombo = 5 },
        { spell = "Rupture", minCombo = 4, debuff = "Rupture", refresh = 0 },
        { spell = "Slice and Dice", minCombo = 1, refresh = 4 },
        { spell = "Mutilate" },
        { spell = "Backstab", missing = "Mutilate" },
        { spell = "Sinister Strike", missing = "Mutilate" },
    },
"@
    RG_COMBAT_LVL = @"
    RG_COMBAT_LVL = {
        { spell = "Slice and Dice", minCombo = 1, refresh = 5 },
        { spell = "Adrenaline Rush", missingBuff = true },
        { spell = "Blade Flurry", mode = "aoe", missingBuff = true },
        { spell = "Eviscerate", minCombo = 4 },
        { spell = "Sinister Strike" },
    },
"@
    RG_SUB_DEATH = @"
    RG_SUB_DEATH = {
        { spell = "Slice and Dice", minCombo = 1, refresh = 5 },
        { spell = "Premeditation", knows = "Premeditation" },
        { spell = "Death Mark", knows = "Death Mark", minCombo = 5, debuff = "Death Mark", refresh = 0 },
        { spell = "Rupture", minCombo = 5, debuff = "Rupture", refresh = 0, needBuffRemain = { "Slice and Dice", 6 } },
        { spell = "Eviscerate", minCombo = 5, needBuffRemain = { "Slice and Dice", 5 } },
        { spell = "Hemorrhage" },
        { spell = "Backstab" },
        { spell = "Sinister Strike" },
    },
"@
    RG_SUB_PVP = @"
    RG_SUB_PVP = {
        { spell = "Premeditation", knows = "Premeditation" },
        { spell = "Cold Blood", knows = "Cold Blood", minCombo = 5, missingBuff = true },
        { spell = "Eviscerate", minCombo = 5 },
        { spell = "Ghostly Strike", knows = "Ghostly Strike" },
        { spell = "Slice and Dice", minCombo = 1, refresh = 4 },
        { spell = "Hemorrhage", knows = "Hemorrhage" },
        { spell = "Backstab" },
        { spell = "Sinister Strike" },
    },
"@
    WL_AFF_LVL = @"
    WL_AFF_LVL = {
        { spell = "Corruption", debuff = "Corruption", refresh = 0 },
        { spell = "Bane of Agony", debuff = "Bane of Agony", refresh = 0 },
        { spell = "Siphon Life", knows = "Siphon Life", debuff = "Siphon Life", refresh = 0 },
        { spell = "Shadow Bolt", needBuff = "Shadow Trance" },
        { spell = "Wrack", knows = "Wrack" },
        { spell = "Life Tap", maxMana = 35, minHealth = 50 },
        { spell = "Drain Life" },
        { spell = "Shadow Bolt" },
    },
"@
    WL_DEMO_LVL = @"
    WL_DEMO_LVL = {
        { spell = "Searing Pain", missingDebuff = "Demonic Brand" },
        { spell = "Bane of Agony", debuff = "Bane of Agony", refresh = 0 },
        { spell = "Curse of the Elements", debuff = "Curse of the Elements", refresh = 0 },
        { spell = "Immolate", debuff = "Immolate", refresh = 1.5 },
        { spell = "Corruption", debuff = "Corruption", refresh = 0 },
        { spell = "Drain Life" },
        { spell = "Life Tap", maxMana = 35, minHealth = 50 },
        { spell = "Shadow Bolt" },
    },
"@
    WL_DEMO_FIRE = @"
    WL_DEMO_FIRE = {
        { spell = "Bane of Agony", debuff = "Bane of Agony", refresh = 0 },
        { spell = "Curse of the Elements", debuff = "Curse of the Elements", refresh = 0 },
        { spell = "Searing Pain", missingDebuff = "Demonic Brand" },
        { spell = "Immolate", debuff = "Immolate", refresh = 1.5 },
        { spell = "Corruption", debuff = "Corruption", refresh = 0 },
        { spell = "Soul Fire", needBuff = "Decimation" },
        { spell = "Soul Fire", hpBelow = 35 },
        { spell = "Life Tap", maxMana = 30, minHealth = 50 },
        { spell = "Searing Pain" },
        { spell = "Hellfire", mode = "aoe" },
    },
"@
    WL_DESTRO_PVP = @"
    WL_DESTRO_PVP = {
        { spell = "Curse of the Elements", debuff = "Curse of the Elements", refresh = 0 },
        { spell = "Immolate", debuff = "Immolate", refresh = 1.5 },
        { spell = "Shadowburn", knows = "Shadowburn" },
        { spell = "Conflagrate", knows = "Conflagrate" },
        { spell = "Death Coil" },
        { spell = "Corruption", debuff = "Corruption", refresh = 0 },
        { spell = "Bane of Agony", debuff = "Bane of Agony", refresh = 0 },
        { spell = "Incinerate", knows = "Incinerate" },
        { spell = "Searing Pain" },
        { spell = "Life Tap", maxMana = 25, minHealth = 55 },
    },
"@
    MAGE_ARC_LVL = @"
    MAGE_ARC_LVL = {
        { spell = "Ice Barrier", knows = "Ice Barrier", refresh = 8, defensive = "hurt" },
        { spell = "Arcane Missiles", needBuff = "Missile Barrage" },
        { spell = "Arcane Blast", knows = "Arcane Blast", auraStacksBelow = { "Arcane Blast", 4 } },
        { spell = "Arcane Wrath", knows = "Arcane Wrath" },
        { spell = "Frostbolt", knows = "Frostbolt" },
        { spell = "Fire Blast" },
        { spell = "Fireball" },
    },
"@
    MAGE_FFB = @"
    MAGE_FFB = {
        { spell = "Scorch", upTo = 2 },
        { spell = "Pyroblast", minHeat = 3 },
        { spell = "Fire Blast" },
        { spell = "Scorch", upTo = 5 },
        { spell = "Scorch", debuff = "Fire Vulnerability", refresh = 4 },
        { spell = "Combustion", missingBuff = true },
        { spell = "Frostfire Bolt", needBuff = "Fingers of Frost" },
        { spell = "Frostfire Bolt" },
        { spell = "Flamestrike", mode = "aoe" },
        { spell = "Blast Wave", mode = "aoe" },
        { spell = "Arcane Explosion", mode = "aoe" },
    },
"@
    PRIEST_SHADOW_PVP = @"
    PRIEST_SHADOW_PVP = {
        { spell = "Power Word: Shield", friend = true, missingDebuff = "Weakened Soul", missingBuff = true, buffUnit = "friend" },
        { spell = "Shadow Word: Pain", harm = true, debuff = "Shadow Word: Pain", refresh = 0 },
        { spell = "Devouring Plague", harm = true, debuff = "Devouring Plague", refresh = 0 },
        { spell = "Vampiric Embrace", harm = true, debuff = "Vampiric Embrace", refresh = 0 },
        { spell = "Mind Blast", harm = true },
        { spell = "Shadow Word: Death", harm = true },
        { spell = "Mind Flay", harm = true },
        { spell = "Flash Heal", friend = true, hpBelow = 40 },
    },
"@
    PRIEST_DISC_PVP = @"
    PRIEST_DISC_PVP = {
        { spell = "Penance", friend = true, hpBelow = 92 },
        { spell = "Power Word: Shield", friend = true, missingDebuff = "Weakened Soul", missingBuff = true, buffUnit = "friend" },
        { spell = "Renew", friend = true, debuff = "Renew", refresh = 0, hpBelow = 98 },
        { spell = "Flash Heal", friend = true, hpBelow = 82 },
        { spell = "Greater Heal", friend = true, hpBelow = 50 },
        { spell = "Shadow Word: Pain", harm = true, debuff = "Shadow Word: Pain", refresh = 0 },
        { spell = "Mind Blast", harm = true },
        { spell = "Shadow Word: Death", harm = true },
    },
"@
    PRIEST_HOLY_PVP = @"
    PRIEST_HOLY_PVP = {
        { spell = "Prayer of Mending", friend = true, hpBelow = 98 },
        { spell = "Power Word: Shield", friend = true, missingDebuff = "Weakened Soul", missingBuff = true, buffUnit = "friend" },
        { spell = "Renew", friend = true, debuff = "Renew", refresh = 0, hpBelow = 98 },
        { spell = "Flash Heal", friend = true, hpBelow = 85 },
        { spell = "Greater Heal", friend = true, hpBelow = 50 },
        { spell = "Shadow Word: Pain", harm = true, debuff = "Shadow Word: Pain", refresh = 0 },
        { spell = "Shadow Word: Death", harm = true },
    },
"@
    HUNTER_SV_MELEE = @"
    HUNTER_SV_MELEE = {
        { spell = "Hunter's Mark", debuff = "Hunter's Mark", refresh = 0 },
        { spell = "Summon Hawk", missingBuff = true },
        { spell = "Raptor Strike" },
        { spell = "Mongoose Bite" },
        { spell = "Strider Kick", knows = "Strider Kick" },
        { spell = "Immolation Trap" },
        { spell = "Explosive Trap", mode = "aoe" },
        { spell = "Multi-Shot", mode = "aoe" },
    },
"@
    HUNTER_SV_PVP = @"
    HUNTER_SV_PVP = {
        { spell = "Hunter's Mark", debuff = "Hunter's Mark", refresh = 0 },
        { spell = "Scatter Shot", knows = "Scatter Shot" },
        { spell = "Strider Kick", knows = "Strider Kick" },
        { spell = "Raptor Strike" },
        { spell = "Aimed Shot" },
        { spell = "Multi-Shot" },
        { spell = "Arcane Shot" },
        { spell = "Serpent Sting", debuff = "Serpent Sting", refresh = 0 },
        { spell = "Deterrence", hpBelow = 35, defensive = "hit" },
    },
"@
}

foreach ($rk in $neededRotKeys) {
    if (-not $rotDefs.Contains($rk)) { throw "Missing rotation template for '$rk'" }
    foreach ($sm in [regex]::Matches($rotDefs[$rk], 'spell = "([^"]+)"')) {
        $sp = $sm.Groups[1].Value
        if (-not $knownSpells[$sp]) { throw "Rotation '$rk' uses unknown spell '$sp' not in SpellData.lua" }
    }
}

$rotBlockLines = @("local PRESET_ROTATIONS = {")
foreach ($rk in $rotDefs.Keys) {
    if ($neededRotKeys -contains $rk) {
        $rotBlockLines += $rotDefs[$rk].TrimEnd("`r", "`n")
    }
}
$rotBlockLines += "}"

function Format-ClassBlock {
    param([string]$ClassUpper)
    $items = @($kept | Where-Object { $_.class -eq $ClassUpper } | Sort-Object `
        @{ Expression = { $specOrderMap[$_.spec] } }, `
        @{ Expression = { $catPriority[$_.category] } }, `
        @{ Expression = { $sourcePriority[$_.source] } }, `
        @{ Expression = { $_.title } })

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("    $ClassUpper = {")
    foreach ($b in $items) {
        $clsLow = $ClassUpper.ToLowerInvariant()
        $slug   = $b.spec
        $varLine = ""
        if ($b.variation) { $varLine = "variation = `"$(Lua-Esc $b.variation)`", " }
        $conStr = ""
        if ($b.consensusList.Count -gt 0) {
            $conText = "Also on " + ($b.consensusList -join ", ")
            $conStr = ", consensus = `"$(Lua-Esc $conText)`""
        }
        $pub = if ($b.published) { $b.published } else { $b.verified }
        $stepsStr = ""
        if ($b.stepsKey -and $b.stepsKey -ne "") {
            $stepsStr = ", steps = PRESET_ROTATIONS.$($b.stepsKey)"
        }
        [void]$sb.AppendLine("        L(`"$clsLow`", `"$($b.spec)`", `"$($b.kind)`", `"$(Lua-Esc $b.title)`",")
        [void]$sb.AppendLine("            `"$(Lua-Esc $b.text)`",")
        [void]$sb.AppendLine("            `"$(Lua-Esc $b.points)`", `"$slug`", {")
        foreach ($prop in $b.ranks.PSObject.Properties) {
            [void]$sb.AppendLine("                [`"$(Lua-Esc $prop.Name)`"] = $([int]$prop.Value),")
        }
        [void]$sb.AppendLine("            }, {")
        foreach ($st in $b.order) {
            [void]$sb.AppendLine("                { tree = `"$(Lua-Esc $st.tree)`", name = `"$(Lua-Esc $st.name)`", points = $([int]$st.points) },")
        }
        [void]$sb.AppendLine("            }, { category = `"$($b.category)`", ${varLine}source = `"$(Lua-Esc $b.source)`", author = `"$(Lua-Esc $b.author)`", published = `"$(Lua-Esc $pub)`", verified = `"$(Lua-Esc $b.verified)`", gameVersion = `"$(Lua-Esc $b.gameVersion)`"$conStr, url = `"$(Lua-Esc $b.url)`"$stepsStr }),")
    }
    [void]$sb.Append("    },")
    return $sb.ToString()
}

$updated = $buildsRaw
$rotPattern = '(?s)local W_ARMS_LVL = \{.*?\r?\n(?=\r?\nns\.BUILDS = \{)'
if ($updated -match 'local PRESET_ROTATIONS = \{') {
    $rotPattern = '(?s)local PRESET_ROTATIONS = \{.*?\}\r?\n(?=\r?\nns\.BUILDS = \{)'
}
$updated = [regex]::Replace($updated, $rotPattern, (($rotBlockLines -join "`r`n") + "`r`n"))

foreach ($cls in @("WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID")) {
    $blk = Format-ClassBlock $cls
    if ($cls -eq "DRUID") {
        $pat = '(?s)    DRUID = \{.*?\r?\n    \},(?=\r?\n\}\r?\n)'
    } else {
        $nextTag = switch ($cls) {
            "WARRIOR" { "PALADIN" }
            "PALADIN" { "HUNTER" }
            "HUNTER"  { "ROGUE" }
            "ROGUE"   { "PRIEST" }
            "PRIEST"  { "SHAMAN" }
            "SHAMAN"  { "MAGE" }
            "MAGE"    { "WARLOCK" }
            "WARLOCK" { "DRUID" }
        }
        $pat = "(?s)    $cls = \{.*?\r?\n    \},(?=\r?\n    $nextTag = \{)"
    }
    if ($updated -notmatch $pat) { throw "Could not match block for $cls in Builds.lua" }
    $updated = [regex]::Replace($updated, $pat, $blk)
}

[System.IO.File]::WriteAllText($buildsPath, $updated, (New-Object System.Text.UTF8Encoding $false))

$cred = New-Object System.Text.StringBuilder
[void]$cred.AppendLine("# Credits & Attribution")
[void]$cred.AppendLine("")
[void]$cred.AppendLine("RotationHelperEvolve builds upon open community work. Every preset build, talent order, simulation APL, and guide keeps explicit source and author attribution.")
[void]$cred.AppendLine("")
[void]$cred.AppendLine("## Core Codebase & Simulation Engines")
[void]$cred.AppendLine("")
[void]$cred.AppendLine("- **RotationHelper [Forever]** by **Ragunar** (EPL-2.0) - original WoW Forever addon codebase, foundational rotation suggestion architecture, spell engine, and talent window integration.")
[void]$cred.AppendLine("- **WoWSims Forever Contributors** - https://github.com/wowsims/forever (commit ``$($wsData.commit)``, synced ``$($wsData.date)``) - official WoW Forever talent tree schemas, PvE raid simulations, Action Priority Lists (APLs), and class mechanics reference.")
[void]$cred.AppendLine("- **Zockify Team** - https://www.zockify.com/forever/ - verified 1-60 WoW Forever leveling guides and PvE talent allocations.")
[void]$cred.AppendLine("- **Mobalytics WoW Forever Creators** - https://mobalytics.gg/wow-forever - verified PvP and 1-60 leveling guides (Omnivore, Perplexity, Saucy722, <Progress> Ahlaundoh, Crix, Hydramist, Feor).")
[void]$cred.AppendLine("- **Wowhead Forever Contributors** - https://www.wowhead.com/forever/ - PvE talent builds and variants validated ``51/51`` against Forever talent trees.")
[void]$cred.AppendLine("")
[void]$cred.AppendLine("## Verified Presets (All 9 Classes / 27 Specs)")
[void]$cred.AppendLine("")
[void]$cred.AppendLine("| Class | Spec | Category | Preset | Points | Source | Author(s) | Published | Game Ver | Consensus | URL |")
[void]$cred.AppendLine("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
$sortedAll = @($kept | Sort-Object `
    @{ Expression = { $_.class } }, `
    @{ Expression = { $specOrderMap[$_.spec] } }, `
    @{ Expression = { $catPriority[$_.category] } }, `
    @{ Expression = { $sourcePriority[$_.source] } }, `
    @{ Expression = { $_.title } })
foreach ($b in $sortedAll) {
    $con = if ($b.consensusList.Count -gt 0) { "Also on " + ($b.consensusList -join ", ") } else { "-" }
    $pub = if ($b.published) { $b.published } else { $b.verified }
    [void]$cred.AppendLine("| $($b.class) | $($b.spec) | $($b.category) | $($b.title) | $($b.points) | $($b.source) | $($b.author) | $pub | $($b.gameVersion) | $con | $($b.url) |")
}
[System.IO.File]::WriteAllText($creditsPath, $cred.ToString(), (New-Object System.Text.UTF8Encoding $false))

Write-Output ("=== PRESETS SYNC SUMMARY ===")
Write-Output ("VALID_KEPT=" + $kept.Count + " DROPPED_STALE=" + $dropped.Count + " CONSENSUS=" + $consensusNotes.Count)
if ($dropped.Count -gt 0) {
    Write-Output "--- STALE/DROPPED ---"
    foreach ($d in $dropped) { Write-Output ("  DROP [$($d.class) $($d.spec)] $($d.title) ($($d.source)): $($d.reason)") }
}
if ($consensusNotes.Count -gt 0) {
    Write-Output "--- CONSENSUS ---"
    foreach ($cn in $consensusNotes) { Write-Output ("  $cn") }
}
