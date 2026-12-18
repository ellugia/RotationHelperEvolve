param(
    [string]$OutDir = (Join-Path $PSScriptRoot "sources"),
    [string]$GameVersion = ""
)

$ErrorActionPreference = "Stop"
if (-not $GameVersion) {
    $tocPath = Join-Path (Split-Path -Parent $PSScriptRoot) "RotationHelperEvolve.toc"
    if (Test-Path $tocPath) {
        $tocText = Get-Content -Path $tocPath -Raw -Encoding UTF8
        $im = [regex]::Match($tocText, '## Interface:\s*(\d{5,6})')
        if ($im.Success) {
            $num = [int]$im.Groups[1].Value
            $GameVersion = "$([math]::Floor($num / 10000)).$([math]::Floor(($num % 10000) / 100)).$($num % 100)"
        }
    }
    if (-not $GameVersion) { $GameVersion = "1.60.1" }
}
$treesDir = Join-Path $OutDir "trees"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
New-Item -ItemType Directory -Force -Path $treesDir | Out-Null

$rawBase = "https://raw.githubusercontent.com/wowsims/forever/master/"
$classes = @("warrior", "rogue", "warlock", "mage", "priest", "hunter", "paladin", "shaman", "druid")

$commitSha = "master"
$commitDate = (Get-Date -Format "yyyy-MM-dd")
try {
    $commit = Invoke-RestMethod -Uri "https://api.github.com/repos/wowsims/forever/commits/master" -Headers @{ "User-Agent" = "RotationHelperEvolve-Sync" }
    if ($commit.sha) { $commitSha = $commit.sha.Substring(0, 10) }
    if ($commit.commit -and $commit.commit.committer -and $commit.commit.committer.date) {
        $commitDate = ([datetime]$commit.commit.committer.date).ToString("yyyy-MM-dd")
    }
} catch {
    Write-Warning "GitHub commit API unavailable ($($_.Exception.Message)); using fallback metadata."
}

$treesMap = @{}
foreach ($c in $classes) {
    $url = $rawBase + "ui/sim/talents/trees/$c.json"
    $dst = Join-Path $treesDir "$c.json"
    $jsonText = Invoke-RestMethod -Uri $url
    if ($jsonText -is [string]) {
        Set-Content -Path $dst -Value $jsonText -Encoding UTF8
        $treesMap[$c] = ($jsonText | ConvertFrom-Json)
    } else {
        ($jsonText | ConvertTo-Json -Depth 12) | Set-Content -Path $dst -Encoding UTF8
        $treesMap[$c] = $jsonText
    }
}

function Decode-TalentsString {
    param(
        [object]$Trees,
        [string]$TalentsString
    )
    $parts = $TalentsString -split "-", 3
    while ($parts.Count -lt 3) { $parts += "" }
    $ranks = [ordered]@{}
    $order = @()
    $splitPts = @()
    for ($t = 0; $t -lt 3; $t++) {
        $tree = $Trees[$t]
        $treeSum = 0
        $str = $parts[$t]
        for ($i = 0; $i -lt $str.Length; $i++) {
            $pts = [int]::Parse($str[$i].ToString())
            if ($pts -gt 0) {
                $tal = $tree.talents[$i]
                if (-not $tal) { throw "Talent index $i out of range in tree $($tree.name) for '$TalentsString'" }
                $ranks[$tal.fancyName] = $pts
                $order += [ordered]@{ tree = $tree.name; name = $tal.fancyName; points = $pts }
                $treeSum += $pts
            }
        }
        $splitPts += $treeSum
    }
    return [ordered]@{
        points = ($splitPts -join "/")
        ranks  = $ranks
        order  = $order
    }
}

function Make-Entry {
    param(
        [string]$ClassUpper,
        [string]$Spec,
        [string]$Kind,
        [string]$Title,
        [string]$Variation,
        [string]$Text,
        [string]$Url,
        [string]$TalentsString,
        [string]$StepsKey
    )
    $cLower = $ClassUpper.ToLowerInvariant()
    $dec = Decode-TalentsString -Trees $treesMap[$cLower] -TalentsString $TalentsString
    return [ordered]@{
        class         = $ClassUpper
        spec          = $Spec
        kind          = $Kind
        category      = "pve"
        title         = $Title
        variation     = $Variation
        points        = $dec.points
        text          = $Text
        source        = "WoWSims Forever"
        author        = "WoWSims Forever Contributors"
        url           = $Url
        published     = $commitDate
        verified      = $commitDate
        gameVersion   = $GameVersion
        talentsString = $TalentsString
        stepsKey      = $StepsKey
        ranks         = $dec.ranks
        order         = $dec.order
    }
}

$entries = @()

# WARRIOR DPS presets.ts
$wDpsText = Invoke-RestMethod -Uri ($rawBase + "ui/specs/warrior/dps/presets.ts")
$wDpsUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/warrior/dps/presets.ts"
$wMap = @(
    @{ var = "FuryTalents"; title = "Fury (WoWSims)"; spec = "fury"; variation = "Fury Dual Wield"; text = "WoWSims Forever Dual-Wield Fury raid simulation with Battle Stance Spearing Strike weaving and Bloodthirst priority."; steps = "W_FURY_PVE" },
    @{ var = "Fury2HTalents"; title = "Fury 2H (WoWSims)"; spec = "fury"; variation = "Fury 2H"; text = "WoWSims Forever 2-Handed Fury raid simulation trading Dual Wield Spec for 2H Specialization, Blood Craze, and Gore Drinker."; steps = "W_FURY_PVE" },
    @{ var = "ArmsTalents"; title = "Arms (WoWSims)"; spec = "arms"; variation = "Arms Slam / Spearing"; text = "WoWSims Forever Arms raid simulation using Rend for Bloodthrill Overpower procs, Mortal Strike, Slam, and Spearing Strike."; steps = "W_ARMS_PVE" }
)
foreach ($item in $wMap) {
    $m = [regex]::Match($wDpsText, ("export const " + [regex]::Escape($item.var) + "[\s\S]{0,200}?talentsString:\s*'([^']+)'"))
    if (-not $m.Success) { throw "Could not find $($item.var) in warrior/dps/presets.ts" }
    $entries += Make-Entry "WARRIOR" $item.spec "dps" $item.title $item.variation $item.text $wDpsUrl $m.Groups[1].Value $item.steps
}

# WARRIOR PROT presets.ts
$wProtText = Invoke-RestMethod -Uri ($rawBase + "ui/specs/warrior/protection/presets.ts")
$wProtUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/warrior/protection/presets.ts"
$wpMap = @(
    @{ var = "BalancedTalents"; title = "Protection Balanced (WoWSims)"; variation = "Balanced Tank"; text = "WoWSims Forever Balanced Protection tank build with Cruelty, Bastion, Focused Rage, and Shield Slam." },
    @{ var = "OffensiveTalents"; title = "Protection Offensive (WoWSims)"; variation = "Threat / Offensive"; text = "WoWSims Forever Offensive Protection tank build prioritizing threat talents and Bastion / Shield Slam." }
)
foreach ($item in $wpMap) {
    $m = [regex]::Match($wProtText, ("export const " + [regex]::Escape($item.var) + "[\s\S]{0,200}?talentsString:\s*'([^']+)'"))
    if (-not $m.Success) { throw "Could not find $($item.var) in warrior/protection/presets.ts" }
    $entries += Make-Entry "WARRIOR" "protection" "tank" $item.title $item.variation $item.text $wProtUrl $m.Groups[1].Value ""
}

# ROGUE DPS presets.ts
$rText = Invoke-RestMethod -Uri ($rawBase + "ui/specs/rogue/dps/presets.ts")
$rUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/rogue/dps/presets.ts"
$rMap = @(
    @{ name = "Asn Muti"; title = "Assassination Mutilate"; spec = "assassination"; variation = "Mutilate 31/19/1"; text = "WoWSims Forever Assassination Mutilate raid simulation (Slice and Dice, Rupture, Cold Blood Eviscerate)."; steps = "RG_ASSN_PVE" },
    @{ name = "Combat SS"; title = "Combat Sinister Strike"; spec = "combat"; variation = "Swords / Fist"; text = "WoWSims Forever Combat Sinister Strike simulation with Adrenaline Rush, Blade Flurry, and Flash of Steel."; steps = "" },
    @{ name = "Combat BS"; title = "Combat Backstab"; spec = "combat"; variation = "Daggers Backstab"; text = "WoWSims Forever Combat Backstab dagger simulation with Puncturing Wounds and Opportunity."; steps = "" },
    @{ name = "Combat Venom"; title = "Combat Venom"; spec = "combat"; variation = "Poison Hybrid 17/34/0"; text = "WoWSims Forever Combat Venom poison-focused simulation."; steps = "RG_ASSN_PVE" },
    @{ name = "Death Mark no Slice"; title = "Subtlety Death Mark"; spec = "subtlety"; variation = "Death Mark"; text = "WoWSims Forever Subtlety Death Mark raid simulation using Hemorrhage, Premeditation, and Death Mark."; steps = "RG_SUB_DEATH" },
    @{ name = "Death Mark with Slice"; title = "Subtlety Death Mark (SnD)"; spec = "subtlety"; variation = "Death Mark + Imp SnD"; text = "WoWSims Forever Subtlety Death Mark variant investing in Improved Slice and Dice."; steps = "RG_SUB_DEATH" },
    @{ name = "Hemo Seal Fate"; title = "Subtlety Hemo Seal Fate"; spec = "subtlety"; variation = "Hemo Seal Fate 31/2/18"; text = "WoWSims Forever Assassination/Subtlety Seal Fate + Hemorrhage hybrid simulation."; steps = "RG_SUB_DEATH" }
)
foreach ($item in $rMap) {
    $m = [regex]::Match($rText, ("name:\s*'" + [regex]::Escape($item.name) + "'[\s\S]{0,160}?talentsString:\s*'([^']+)'"))
    if (-not $m.Success) { throw "Could not find rogue preset '$($item.name)' in rogue/dps/presets.ts" }
    $entries += Make-Entry "ROGUE" $item.spec "dps" $item.title $item.variation $item.text $rUrl $m.Groups[1].Value $item.steps
}

# WARLOCK DPS builds/*.build.json
$wlMap = @(
    @{ file = "aff_wrack"; spec = "affliction"; title = "Affliction Wrack"; variation = "Wrack Channel"; text = "WoWSims Forever Affliction simulation maintaining Agony, Corruption, and Siphon Life while channeling Wrack."; steps = "" },
    @{ file = "sm_ruin"; spec = "affliction"; title = "SM / Ruin (WoWSims)"; variation = "SM / Ruin"; text = "WoWSims Forever Shadow Mastery / Ruin raid build keeping DoTs up and filling with Shadow Bolt."; steps = "" },
    @{ file = "demo_fire_brand"; spec = "demonology"; title = "Demo Fire Brand"; variation = "Fire Searing Pain"; text = "WoWSims Forever Demonology Demonic Pact simulation stacking Demonic Brand, Searing Pain, and Decimation Soul Fire."; steps = "WL_DEMO_FIRE" },
    @{ file = "demo_shadow_brand"; spec = "demonology"; title = "Demo Shadow Brand"; variation = "Shadow Demonic Pact"; text = "WoWSims Forever Demonology Demonic Pact simulation weaving Demonic Brand with Shadow Bolt filler."; steps = "" },
    @{ file = "destro"; spec = "destruction"; title = "Destruction Incinerate"; variation = "Fire Destruction"; text = "WoWSims Forever Destruction raid simulation built around Immolate, Conflagrate, Shadowburn, and Incinerate."; steps = "" }
)
foreach ($item in $wlMap) {
    $bUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/warlock/dps/builds/$($item.file).build.json"
    $j = Invoke-RestMethod -Uri ($rawBase + "ui/specs/warlock/dps/builds/$($item.file).build.json")
    if (-not $j.player -or -not $j.player.talentsString) { throw "Missing talentsString in $($item.file).build.json" }
    $entries += Make-Entry "WARLOCK" $item.spec "dps" $item.title $item.variation $item.text $bUrl $j.player.talentsString $item.steps
}

# MAGE DPS presets.ts
$mgText = Invoke-RestMethod -Uri ($rawBase + "ui/specs/mage/dps/presets.ts")
$mgUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/mage/dps/presets.ts"
$mgMap = @(
    @{ var = "ArcaneTalents"; title = "Arcane (WoWSims)"; spec = "arcane"; variation = "Arcane Raid"; text = "WoWSims Forever Arcane raid simulation building Arcane Blast stacks and spending Missile Barrage procs."; steps = "" },
    @{ var = "ArcaneFireTalents"; title = "Arcane Fire (WoWSims)"; spec = "arcane"; variation = "Arcane / Fire"; text = "WoWSims Forever Arcane/Fire raid hybrid mixing Arcane Blast, Scorch, Pyroblast, and Fire Blast."; steps = "" },
    @{ var = "FireTalents"; title = "Fire (WoWSims)"; spec = "fire"; variation = "Deep Fire"; text = "WoWSims Forever Deep Fire raid simulation maintaining Fire Vulnerability with Scorch, Hot Streak Pyroblast, and Fireball."; steps = "" },
    @{ var = "FFBTalents"; title = "Frostfire Bolt (WoWSims)"; spec = "fire"; variation = "Frostfire Bolt"; text = "WoWSims Forever Frostfire Bolt raid simulation weaving Scorch and Fingers of Frost / Heating Up Frostfire Bolts."; steps = "MAGE_FFB" },
    @{ var = "FrostIncinTalents"; title = "Frost Incineration (WoWSims)"; spec = "frost"; variation = "Frost / Incineration"; text = "WoWSims Forever Frost raid simulation branching into Fire Incineration while shattering Fingers of Frost with Ice Lance."; steps = "" },
    @{ var = "FrostMedTalents"; title = "Frost Meditation (WoWSims)"; spec = "frost"; variation = "Frost / Meditation"; text = "WoWSims Forever Frost raid simulation taking Arcane Meditation for sustained Frostbolt and Ice Lance weaving."; steps = "" }
)
foreach ($item in $mgMap) {
    $m = [regex]::Match($mgText, ("export const " + [regex]::Escape($item.var) + "[\s\S]{0,200}?talentsString:\s*'([^']+)'"))
    if (-not $m.Success) { throw "Could not find $($item.var) in mage/dps/presets.ts" }
    $entries += Make-Entry "MAGE" $item.spec "dps" $item.title $item.variation $item.text $mgUrl $m.Groups[1].Value $item.steps
}

# PRIEST DPS + HEALER
$prDpsSiml = Invoke-RestMethod -Uri ($rawBase + "ui/specs/priest/dps/defaults.siml")
$prDpsUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/priest/dps/defaults.siml"
$pm = [regex]::Match($prDpsSiml, 'talents\s+"([^"]+)"')
if (-not $pm.Success) { throw "Could not find talents in priest/dps/defaults.siml" }
$entries += Make-Entry "PRIEST" "shadow" "dps" "Shadow (WoWSims)" "Shadow Raid" "WoWSims Forever Shadow Priest simulation keeping Shadow Word: Pain and Devouring Plague active, Mind Blast, Shadow Word: Death, and Mind Flay." $prDpsUrl $pm.Groups[1].Value ""

$prHealText = Invoke-RestMethod -Uri ($rawBase + "ui/specs/priest/healer/presets.ts")
$prHealUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/priest/healer/presets.ts"
$phMap = @(
    @{ var = "DiscTalents"; spec = "discipline"; title = "Discipline (WoWSims)"; variation = "Discipline Raid"; text = "WoWSims Forever Discipline healer build with Power Word: Shield, Penance, and Meditation."; steps = "" },
    @{ var = "HolyTalents"; spec = "holy"; title = "Holy (WoWSims)"; variation = "Holy Raid"; text = "WoWSims Forever Holy raid healer build prioritizing Prayer of Mending, Renew, and Greater Heal."; steps = "" }
)
foreach ($item in $phMap) {
    $m = [regex]::Match($prHealText, ("export const " + [regex]::Escape($item.var) + "[\s\S]{0,200}?talentsString:\s*'([^']+)'"))
    if (-not $m.Success) { throw "Could not find $($item.var) in priest/healer/presets.ts" }
    $entries += Make-Entry "PRIEST" $item.spec "healer" $item.title $item.variation $item.text $prHealUrl $m.Groups[1].Value $item.steps
}

# HUNTER DPS builds/*.siml
$hnMap = @(
    @{ file = "bm"; spec = "beastmastery"; title = "Beast Mastery (WoWSims)"; variation = "BM Ranged"; text = "WoWSims Forever Beast Mastery ranged turret simulation keeping Serpent Sting and Summon Hawk active."; steps = "" },
    @{ file = "mm"; spec = "marksmanship"; title = "Marksmanship (WoWSims)"; variation = "MM Ranged"; text = "WoWSims Forever Marksmanship ranged simulation built around Aimed Shot, Multi-Shot, and Sniper Shot."; steps = "" },
    @{ file = "sv"; spec = "survival"; title = "Survival Ranged (WoWSims)"; variation = "Lone Wolf Ranged"; text = "WoWSims Forever Survival ranged simulation playing Lone Wolf turret shots."; steps = "" },
    @{ file = "sv_melee"; spec = "survival"; title = "Survival Melee (WoWSims)"; variation = "Dual-Wield Melee"; text = "WoWSims Forever Survival dual-wield melee simulation built around Raptor Strike, Mongoose Bite, Strider Kick, and Immolation Trap."; steps = "HUNTER_SV_MELEE" },
    @{ file = "sv_weave"; spec = "survival"; title = "Survival Weave (WoWSims)"; variation = "Melee Weave"; text = "WoWSims Forever Survival melee-weaving simulation blending ranged shots with melee strikes."; steps = "" }
)
foreach ($item in $hnMap) {
    $hUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/hunter/dps/builds/$($item.file).siml"
    $siml = Invoke-RestMethod -Uri ($rawBase + "ui/specs/hunter/dps/builds/$($item.file).siml")
    $hm = [regex]::Match($siml, 'talents\s+"([^"]+)"')
    if (-not $hm.Success) { throw "Missing talents in $($item.file).siml" }
    $entries += Make-Entry "HUNTER" $item.spec "dps" $item.title $item.variation $item.text $hUrl $hm.Groups[1].Value $item.steps
}

# PALADIN (holy/presets.ts, protection/defaults.siml, retribution/builds/*.siml)
$palHolyText = Invoke-RestMethod -Uri ($rawBase + "ui/specs/paladin/holy/presets.ts")
$palHolyUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/paladin/holy/presets.ts"
$phMatch = [regex]::Match($palHolyText, "export const HolyTalents[\s\S]{0,200}?talentsString:\s*'([^']+)'")
if (-not $phMatch.Success) { throw "Could not find HolyTalents in paladin/holy/presets.ts" }
$entries += Make-Entry "PALADIN" "holy" "healer" "Holy (WoWSims)" "Holy Raid" "WoWSims Forever Holy Paladin raid healer build with Illumination, Holy Shock, and Sanctified Aura support." $palHolyUrl $phMatch.Groups[1].Value ""

$palProtSiml = Invoke-RestMethod -Uri ($rawBase + "ui/specs/paladin/protection/defaults.siml")
$palProtUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/paladin/protection/defaults.siml"
$ppMatch = [regex]::Match($palProtSiml, 'talents\s+"([^"]+)"')
if (-not $ppMatch.Success) { throw "Could not find talents in paladin/protection/defaults.siml" }
$entries += Make-Entry "PALADIN" "protection" "tank" "Protection (WoWSims)" "Protection Tank" "WoWSims Forever Protection Paladin raid tank simulation with Redoubt, Holy Shield, Reckoning, and Precision." $palProtUrl $ppMatch.Groups[1].Value ""

$palRetMap = @(
    @{ file = "unsealed_wrath"; title = "Retribution Unsealed Wrath (WoWSims)"; variation = "Unsealed Wrath"; text = "WoWSims Forever Retribution raid simulation built around Unsealed Wrath seal weaving, Consecration, and Vengeance." },
    @{ file = "holy_shock"; title = "Retribution Holy Shock (WoWSims)"; variation = "Holy Shock / Shockadin"; text = "WoWSims Forever Retribution/Holy Shock hybrid simulation combining Divine Favor, Holy Shock, and Sanctified Judgement." }
)
foreach ($item in $palRetMap) {
    $prUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/paladin/retribution/builds/$($item.file).siml"
    $siml = Invoke-RestMethod -Uri ($rawBase + "ui/specs/paladin/retribution/builds/$($item.file).siml")
    $prm = [regex]::Match($siml, 'talents\s+"([^"]+)"')
    if (-not $prm.Success) { throw "Missing talents in paladin/retribution/builds/$($item.file).siml" }
    $entries += Make-Entry "PALADIN" "retribution" "dps" $item.title $item.variation $item.text $prUrl $prm.Groups[1].Value ""
}

# SHAMAN (elemental/defaults.siml + presets.ts, enhancement/defaults.siml, restoration/presets.ts)
$shEleSiml = Invoke-RestMethod -Uri ($rawBase + "ui/specs/shaman/elemental/defaults.siml")
$shEleDefUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/shaman/elemental/defaults.siml"
$sem = [regex]::Match($shEleSiml, 'talents\s+"([^"]+)"')
if (-not $sem.Success) { throw "Could not find talents in shaman/elemental/defaults.siml" }
$entries += Make-Entry "SHAMAN" "elemental" "dps" "Elemental Mana Tide (WoWSims)" "Mana Tide" "WoWSims Forever Elemental raid simulation branching into Restoration for Totemic Focus and Mana Tide Totem." $shEleDefUrl $sem.Groups[1].Value ""

$shElePresets = Invoke-RestMethod -Uri ($rawBase + "ui/specs/shaman/elemental/presets.ts")
$shElePreUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/shaman/elemental/presets.ts"
$sep = [regex]::Match($shElePresets, "export const ShamanisticFocusTalents[\s\S]{0,250}?talentsString:\s*'([^']+)'")
if (-not $sep.Success) { throw "Could not find ShamanisticFocusTalents in shaman/elemental/presets.ts" }
$entries += Make-Entry "SHAMAN" "elemental" "dps" "Elemental Shamanistic Focus (WoWSims)" "Shamanistic Focus" "WoWSims Forever Elemental raid simulation investing in Enhancement for Shamanistic Focus and Elemental Devastation." $shElePreUrl $sep.Groups[1].Value ""

$shEnhSiml = Invoke-RestMethod -Uri ($rawBase + "ui/specs/shaman/enhancement/defaults.siml")
$shEnhUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/shaman/enhancement/defaults.siml"
$shmMatch = [regex]::Match($shEnhSiml, 'talents\s+"([^"]+)"')
if (-not $shmMatch.Success) { throw "Could not find talents in shaman/enhancement/defaults.siml" }
$entries += Make-Entry "SHAMAN" "enhancement" "dps" "Enhancement (WoWSims)" "Enhancement Raid" "WoWSims Forever Enhancement dual-wield melee simulation built around Stormstrike, Flurry, Maelstrom Weapon, and Rage of the Farseer." $shEnhUrl $shmMatch.Groups[1].Value ""

$shRestoText = Invoke-RestMethod -Uri ($rawBase + "ui/specs/shaman/restoration/presets.ts")
$shRestoUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/shaman/restoration/presets.ts"
$srm = [regex]::Match($shRestoText, "export const RestorationTalents[\s\S]{0,200}?talentsString:\s*'([^']+)'")
if (-not $srm.Success) { throw "Could not find RestorationTalents in shaman/restoration/presets.ts" }
$entries += Make-Entry "SHAMAN" "restoration" "healer" "Restoration Riptide (WoWSims)" "Riptide Raid" "WoWSims Forever Restoration Shaman healer build investing deep into Riptide, Earth Shield, and Mana Tide Totem." $shRestoUrl $srm.Groups[1].Value ""

# DRUID (balance/defaults.siml, feralcat/presets.ts, feralbear/presets.ts)
$drBalSiml = Invoke-RestMethod -Uri ($rawBase + "ui/specs/druid/balance/defaults.siml")
$drBalUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/druid/balance/defaults.siml"
$dbm = [regex]::Match($drBalSiml, 'talents\s+"([^"]+)"')
if (-not $dbm.Success) { throw "Could not find talents in druid/balance/defaults.siml" }
$entries += Make-Entry "DRUID" "balance" "dps" "Balance Moonkin (WoWSims)" "Moonkin Raid" "WoWSims Forever Balance Moonkin simulation cycling Solar/Lunar Eclipse between Wrath and Starfire with Insect Swarm." $drBalUrl $dbm.Groups[1].Value ""

$drCatText = Invoke-RestMethod -Uri ($rawBase + "ui/specs/druid/feralcat/presets.ts")
$drCatUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/druid/feralcat/presets.ts"
$dcm = [regex]::Match($drCatText, "export const CatTalents[\s\S]{0,200}?talentsString:\s*'([^']+)'")
if (-not $dcm.Success) { throw "Could not find CatTalents in druid/feralcat/presets.ts" }
$entries += Make-Entry "DRUID" "feral" "dps" "Feral Cat (WoWSims)" "Feral Cat DPS" "WoWSims Forever Feral Cat DPS simulation combining Rip, Rake, Shred, Shifting Power, and Berserk." $drCatUrl $dcm.Groups[1].Value ""

$drBearText = Invoke-RestMethod -Uri ($rawBase + "ui/specs/druid/feralbear/presets.ts")
$drBearUrl = "https://github.com/wowsims/forever/blob/master/ui/specs/druid/feralbear/presets.ts"
$drBearMap = @(
    @{ var = "BearTalents"; title = "Feral Bear (WoWSims)"; variation = "Feral Bear Tank"; text = "WoWSims Forever Feral Bear tank simulation maximizing mitigation and threat with Lacerate, Primal Bite, and Berserk." },
    @{ var = "HybridTalents"; title = "Feral Hybrid (WoWSims)"; variation = "Bear / Cat Hybrid"; text = "WoWSims Forever Feral Bear/Cat hybrid simulation swapping between Bear tanking and Cat DPS on low-damage phases." }
)
foreach ($item in $drBearMap) {
    $dbrm = [regex]::Match($drBearText, ("export const " + [regex]::Escape($item.var) + "[\s\S]{0,200}?talentsString:\s*'([^']+)'"))
    if (-not $dbrm.Success) { throw "Could not find $($item.var) in druid/feralbear/presets.ts" }
    $entries += Make-Entry "DRUID" "feral" "tank" $item.title $item.variation $item.text $drBearUrl $dbrm.Groups[1].Value ""
}

$out = [ordered]@{
    repo        = "https://github.com/wowsims/forever"
    commit      = $commitSha
    date        = $commitDate
    gameVersion = $GameVersion
    presets     = $entries
}
$outPath = Join-Path $OutDir "wowsims_presets.json"
($out | ConvertTo-Json -Depth 12) | Set-Content -Path $outPath -Encoding UTF8
Write-Output ("Synced 9 talent trees + " + $entries.Count + " WoWSims presets (commit=$commitSha date=$commitDate ver=$GameVersion) -> $outPath")
