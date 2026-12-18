local _, ns = ...

-- Priorytety z poradników Wowhead Forever (listopad 2026).
-- Pierwszy czar, który gracz zna, ma zasób i nie jest na cooldownie, dostaje poświatę.
-- upTo: ten krok jest następnym czarem, dopóki aura nie ma tylu ładunków. Późniejszy krok może dobić wyższy próg.
-- stacksBelow nie zajmuje tego miejsca. Poświata startuje, gdy krok jest następny, i trwa do progu stacków.
-- Czarów nieznanych na danym poziomie lista po prostu nie bierze.
-- offGcd: krok poza GCD (Shield Block, Heroic Strike, Cleave, Maul). Świeci obok głównego czaru i nie zajmuje miejsca.
-- defensive: krok obronny, podpowiadany tylko gdy warto go użyć. "hit" = coś bije cię w zwarciu (Shield Block, Holy Shield,
-- Demoralizing). "hurt" = coś w ciebie celuje albo jesteś ranny (Ice Barrier). Poza walką nie świeci.
-- Czary, na które cel jest odporny (Data\Mobs.lua), są pomijane w każdej liście bez dodatkowych pól.
-- belowLevel: krok tylko poniżej tego poziomu. Od 50 zostaje kolejność z poradnika.
-- Wypełniacz (Holy Strike, Slam, Sinister Strike) stoi na końcu, żeby nie zasłaniał reszty zestawu.

local function R(list) return list end

ns.ROTATIONS = {
    WARRIOR = {
        arms = R({
            { spell = "Overpower" },
            { spell = "Battle Stance", mode = "st", notForm = "battle" },
            { spell = "Battle Stance", mode = "aoe", notForm = "battle", unlessReady = "Whirlwind" },
            { spell = "Berserker Stance", mode = "aoe", notForm = "berserker", ifReady = "Whirlwind" },
            { spell = "Rend", debuff = "Rend", refresh = 0 },
            { spell = "Sweeping Strikes", mode = "aoe", missingBuff = true },
            { spell = "Mortal Strike" },
            { spell = "Execute", hpBelow = 20 },
            { spell = "Whirlwind", mode = "aoe" },
            { spell = "Sunder Armor", debuff = "Sunder Armor", stacksBelow = 5, notRaid = true },
            { spell = "Thunder Clap", debuff = "Thunder Clap", refresh = 2 },
            { spell = "Demoralizing Shout", debuff = "Demoralizing Shout", refresh = 2, defensive = "hit" },
            { spell = "Cleave", mode = "aoe", minRage = 45, offGcd = true },
            { spell = "Slam" },
            { spell = "Heroic Strike", mode = "st", minRage = 15, belowLevel = 50, hpAbove = 20, offGcd = true },
            { spell = "Heroic Strike", mode = "st", minRage = 40, hpAbove = 20, offGcd = true },
        }),
        fury = R({
            { spell = "Overpower", maxRage = 30 },
            { spell = "Berserker Stance", notForm = "berserker" },
            { spell = "Battle Shout", refresh = 5 },
            { spell = "Execute", hpBelow = 20 },
            { spell = "Whirlwind", mode = "aoe" },
            { spell = "Bloodthirst" },
            { spell = "Whirlwind", mode = "st" },
            { spell = "Death Wish", missingBuff = true },
            { spell = "Sunder Armor", debuff = "Sunder Armor", stacksBelow = 5, notRaid = true },
            { spell = "Cleave", mode = "aoe", minRage = 60, offGcd = true },
            { spell = "Heroic Strike", mode = "st", minRage = 20, belowLevel = 50, offGcd = true },
            { spell = "Heroic Strike", mode = "st", minRage = 65, offGcd = true },
            { spell = "Hamstring", minRage = 85 },
        }),
        -- Protection: kolejność z poradnika Wowhead Forever "Protection Warrior Rotation and Cooldowns".
        -- Single target: Shield Block, Revenge, Shield Slam, Bloodthirst, Sunder x5 (w grupie), Thunder Clap,
        -- Battle Shout, Demoralizing Shout, Rend, Sunder z nadmiaru rage, Heroic Strike od 30 rage.
        -- AoE: Thunder Clap na początku, potem to samo, na końcu Cleave od 30 rage.
        -- Shield Block, Heroic Strike i Cleave są poza GCD (offGcd): świecą obok głównego czaru.
        -- Execute poniżej 20% HP: klient pozwala go użyć tylko poza Defensive Stance, więc w Defensive krok jest pomijany.
        -- Poza listą: Retaliation, Shield Wall, Recklessness i taunty to cooldowny, nie priorytety.
        protection = R({
            { spell = "Shield Block", offGcd = true, defensive = "hit" },
            { spell = "Thunder Clap", mode = "aoe" },
            { spell = "Revenge" },
            { spell = "Execute", hpBelow = 20 },
            { spell = "Shield Slam" },
            { spell = "Bloodthirst" },
            { spell = "Sunder Armor", debuff = "Sunder Armor", stacksBelow = 5, inGroup = true },
            { spell = "Thunder Clap", mode = "st", debuff = "Thunder Clap", refresh = 6 },
            { spell = "Battle Shout", buffRefresh = 10 },
            { spell = "Demoralizing Shout", debuff = "Demoralizing Shout", refresh = 2, defensive = "hit" },
            { spell = "Rend", mode = "st", debuff = "Rend", refresh = 0 },
            { spell = "Sunder Armor", mode = "st", minRage = 50 },
            { spell = "Heroic Strike", mode = "st", minRage = 30, offGcd = true },
            { spell = "Cleave", mode = "aoe", minRage = 30, offGcd = true },
        }),
    },
    PALADIN = {
        retribution = R({
            -- Crusader only long enough to land its judgement, then Command stays up.
            { spell = "Seal of the Crusader", missing = "Holy Shock", hpAbove = 20, missingDebuff = "Judgement of the Crusader", missingBuff = true },
            { spell = "Judgement", missing = "Holy Shock", hpAbove = 20, missingDebuff = "Judgement of the Crusader", needBuff = "Seal of the Crusader" },
            { spell = "Seal of Righteousness", missing = "Holy Shock", minAuraStacks = { "Unsealed Wrath", 2 }, missingBuff = true },
            { spell = "Seal of Command", missing = "Holy Shock", missingBuff = true, hold = 27, refresh = 3, afterDebuff = "Judgement of the Crusader", afterDebuffKnows = "Seal of the Crusader", unlessAura = { "Unsealed Wrath", 2, "Seal of Righteousness" } },
            { spell = "Seal of Righteousness", knows = "Holy Shock", missingBuff = true, hold = 27, refresh = 3 },
            { spell = "Judgement" },
            { spell = "Consecration" },
            { spell = "Hammer of Wrath", hpBelow = 20 },
            { spell = "Divine Favor", knows = "Holy Shock", missingBuff = true },
            { spell = "Holy Shock", knows = "Holy Shock" },
            { spell = "Exorcism", creature = { "undead", "demon" } },
            { spell = "Holy Strike" },
        }),
        protection = R({
            { spell = "Righteous Fury", missingBuff = true },
            { spell = "Devotion Aura", missingBuff = true },
            { spell = "Seal of Fury", missingBuff = true, hold = 27, refresh = 3 },
            { spell = "Seal of Righteousness", missing = "Seal of Fury", missingBuff = true, hold = 27, refresh = 3 },
            { spell = "Judgement" },
            { spell = "Consecration" },
            { spell = "Holy Wrath", mode = "aoe", creature = { "undead", "demon" } },
            { spell = "Holy Shield", missingBuff = true, hold = 8, refresh = 2, defensive = "hit" },
            { spell = "Holy Shock" },
            { spell = "Exorcism", creature = { "undead", "demon" } },
            { spell = "Hammer of Wrath", mode = "st", hpBelow = 20 },
            { spell = "Holy Strike" },
        }),
        holy = R({
            { spell = "Holy Shock", friend = true, hpBelow = 95 },
            { spell = "Holy Light", friend = true, hpBelow = 45 },
            { spell = "Flash of Light", friend = true, hpBelow = 90 },
            { spell = "Judgement", harm = true },
            { spell = "Consecration", harm = true, belowLevel = 50 },
            { spell = "Consecration", harm = true, mode = "aoe" },
            { spell = "Exorcism", harm = true, creature = { "undead", "demon" } },
            { spell = "Holy Strike", harm = true },
        }),
    },
    HUNTER = {
        beastmastery = R({
            { spell = "Hunter's Mark", debuff = "Hunter's Mark", refresh = 0 },
            { spell = "Serpent Sting", mode = "st", debuff = "Serpent Sting", refresh = 0 },
            { spell = "Bestial Wrath" },
            { spell = "Rapid Fire" },
            { spell = "Summon Hawk", missingBuff = true },
            { spell = "Multi-Shot", belowLevel = 50 },
            { spell = "Multi-Shot", mode = "aoe" },
            { spell = "Aimed Shot" },
            { spell = "Arcane Shot" },
            { spell = "Raptor Strike", missing = "Arcane Shot" },
            { spell = "Volley", mode = "aoe" },
        }),
        marksmanship = R({
            { spell = "Hunter's Mark", debuff = "Hunter's Mark", refresh = 0 },
            { spell = "Serpent Sting", mode = "st", debuff = "Serpent Sting", refresh = 0 },
            { spell = "Rapid Fire" },
            { spell = "Multi-Shot", belowLevel = 50 },
            { spell = "Multi-Shot", mode = "aoe" },
            { spell = "Sniper Shot" },
            { spell = "Aimed Shot" },
            { spell = "Arcane Shot" },
            { spell = "Volley", mode = "aoe" },
        }),
        survival = R({
            { spell = "Hunter's Mark", debuff = "Hunter's Mark", refresh = 0 },
            { spell = "Raptor Strike", knows = "Strider Kick" },
            { spell = "Mongoose Bite", knows = "Strider Kick" },
            { spell = "Strider Kick", knows = "Strider Kick" },
            { spell = "Immolation Trap", knows = "Strider Kick" },
            { spell = "Summon Hawk", knows = "Strider Kick", missingBuff = true },
            { spell = "Serpent Sting", missing = "Strider Kick", mode = "st", debuff = "Serpent Sting", refresh = 0 },
            { spell = "Rapid Fire" },
            { spell = "Multi-Shot", missing = "Strider Kick", belowLevel = 50 },
            { spell = "Multi-Shot", mode = "aoe" },
            { spell = "Aimed Shot", missing = "Strider Kick" },
            { spell = "Arcane Shot", missing = "Strider Kick" },
            { spell = "Explosive Trap", mode = "aoe" },
            { spell = "Volley", mode = "aoe" },
        }),
    },
    ROGUE = {
        assassination = R({
            { spell = "Slice and Dice", minCombo = 1, refresh = 5 },
            { spell = "Cold Blood", minCombo = 5, missingBuff = true },
            { spell = "Blade Flurry", mode = "aoe", missingBuff = true },
            { spell = "Eviscerate", minCombo = 5, needBuffRemain = { "Slice and Dice", 5 } },
            { spell = "Eviscerate", minCombo = 3, belowLevel = 50 },
            { spell = "Mutilate" },
            { spell = "Backstab" },
            { spell = "Sinister Strike" },
        }),
        combat = R({
            { spell = "Slice and Dice", minCombo = 1, refresh = 5 },
            { spell = "Adrenaline Rush", missingBuff = true },
            { spell = "Blade Flurry", missingBuff = true },
            { spell = "Eviscerate", minCombo = 5, needBuffRemain = { "Slice and Dice", 5 } },
            { spell = "Eviscerate", minCombo = 3, belowLevel = 50 },
            { spell = "Backstab" },
            { spell = "Sinister Strike" },
        }),
        subtlety = R({
            { spell = "Slice and Dice", minCombo = 1, refresh = 5 },
            { spell = "Blade Flurry", mode = "aoe", missingBuff = true },
            { spell = "Eviscerate", minCombo = 5, needBuffRemain = { "Slice and Dice", 5 } },
            { spell = "Eviscerate", minCombo = 3, belowLevel = 50 },
            { spell = "Hemorrhage" },
            { spell = "Backstab" },
            { spell = "Sinister Strike" },
        }),
    },
    PRIEST = {
        shadow = R({
            { spell = "Flash Heal", friend = true, hpBelow = 40 },
            { spell = "Shadow Word: Pain", harm = true, debuff = "Shadow Word: Pain", refresh = 0 },
            { spell = "Devouring Plague", harm = true, debuff = "Devouring Plague", refresh = 0 },
            { spell = "Mind Blast", harm = true },
            { spell = "Shadow Word: Death", harm = true },
            { spell = "Vampiric Embrace", harm = true, debuff = "Vampiric Embrace", refresh = 0 },
            { spell = "Mind Flay", harm = true },
            { spell = "Smite", harm = true, missing = "Mind Flay" },
        }),
        holy = R({
            { spell = "Renew", friend = true, debuff = "Renew", refresh = 0, hpBelow = 98 },
            { spell = "Greater Heal", friend = true, hpBelow = 45 },
            { spell = "Flash Heal", friend = true, hpBelow = 85 },
            { spell = "Power Word: Shield", friend = true, hpBelow = 70, missingDebuff = "Weakened Soul", missingBuff = true, buffUnit = "friend" },
            { spell = "Holy Fire", harm = true },
            { spell = "Smite", harm = true },
        }),
        discipline = R({
            { spell = "Power Word: Shield", friend = true, missingDebuff = "Weakened Soul", missingBuff = true, buffUnit = "friend" },
            { spell = "Penance", friend = true, hpBelow = 90 },
            { spell = "Greater Heal", friend = true, hpBelow = 40 },
            { spell = "Flash Heal", friend = true, hpBelow = 85 },
            { spell = "Renew", friend = true, debuff = "Renew", refresh = 0, hpBelow = 98 },
            { spell = "Smite", harm = true },
        }),
    },
    SHAMAN = {
        elemental = R({
            { spell = "Strength of Earth Totem", refresh = 0, suppress = 110 },
            { spell = "Windfury Totem", refresh = 0, suppress = 110 },
            { spell = "Searing Totem", mode = "st", suppress = 50 },
            { spell = "Magma Totem", mode = "aoe", suppress = 20 },
            { spell = "Flame Shock", debuff = "Flame Shock", refresh = 0 },
            { spell = "Lightning Mastery", missingBuff = true },
            { spell = "Chain Lightning", mode = "aoe" },
            { spell = "Chain Lightning", mode = "st", needBuff = "Clearcasting" },
            { spell = "Fire Nova", mode = "aoe" },
            { spell = "Earth Shock", belowLevel = 50 },
            { spell = "Lightning Bolt" },
        }),
        enhancement = R({
            { spell = "Strength of Earth Totem", refresh = 0, suppress = 110 },
            { spell = "Windfury Totem", refresh = 0, suppress = 110 },
            { spell = "Magma Totem", suppress = 20 },
            { spell = "Fire Nova", mode = "aoe" },
            { spell = "Flame Shock", debuff = "Flame Shock", refresh = 0 },
            { spell = "Stormstrike" },
            { spell = "Lightning Bolt", minAuraStacks = { "Maelstrom Weapon", 5 } },
            { spell = "Earth Shock" },
            { spell = "Fire Nova", mode = "st" },
        }),
        restoration = R({
            { spell = "Strength of Earth Totem", refresh = 0, suppress = 110 },
            { spell = "Windfury Totem", refresh = 0, suppress = 110 },
            { spell = "Nature's Swiftness", friend = true, hpBelow = 35, missingBuff = true },
            { spell = "Healing Wave", friend = true, hpBelow = 40, needBuff = "Nature's Swiftness" },
            { spell = "Riptide", friend = true, debuff = "Riptide", refresh = 0, hpBelow = 98 },
            { spell = "Chain Heal", friend = true, mode = "aoe", hpBelow = 90 },
            { spell = "Healing Wave", friend = true, hpBelow = 90 },
            { spell = "Flame Shock", harm = true, debuff = "Flame Shock", refresh = 0 },
            { spell = "Lightning Bolt", harm = true },
        }),
    },
    MAGE = {
        arcane = R({
            { spell = "Scorch", debuff = "Fire Vulnerability", stacksBelow = 5 },
            { spell = "Pyroblast", minHeat = 3 },
            { spell = "Fire Blast" },
            { spell = "Arcane Missiles", needBuff = "Missile Barrage" },
            { spell = "Arcane Power", missingBuff = true },
            { spell = "Presence of Mind", missingBuff = true },
            { spell = "Arcane Blast", auraStacksBelow = { "Arcane Blast", 4 } },
            { spell = "Arcane Wrath" },
            { spell = "Arcane Explosion", mode = "aoe", missing = "Arcane Wrath" },
            { spell = "Fireball", missing = "Arcane Blast" },
            { spell = "Frostbolt", missing = "Fireball" },
        }),
        fire = R({
            { spell = "Scorch", upTo = 2 },
            { spell = "Pyroblast", minHeat = 3 },
            { spell = "Fire Blast" },
            { spell = "Scorch", upTo = 5 },
            { spell = "Scorch", debuff = "Fire Vulnerability", refresh = 4 },
            { spell = "Arcane Missiles", missing = "Frostfire Bolt", needBuff = "Missile Barrage" },
            { spell = "Combustion", missingBuff = true },
            { spell = "Frostfire Bolt", knows = "Frostfire Bolt", needBuff = "Fingers of Frost" },
            { spell = "Fireball", missing = "Frostfire Bolt" },
            { spell = "Frostfire Bolt", knows = "Frostfire Bolt" },
            { spell = "Flamestrike", mode = "aoe" },
            { spell = "Blast Wave", mode = "aoe" },
            { spell = "Arcane Explosion", mode = "aoe" },
        }),
        frost = R({
            { spell = "Ice Barrier", refresh = 8, defensive = "hurt" },
            { spell = "Cold Snap", spellCooldownAbove = { "Cone of Cold", 7 } },
            { spell = "Cone of Cold", mode = "st", minAuraStacks = { "Winter's Chill", 5 } },
            { spell = "Cone of Cold", mode = "aoe", needBuff = "Fingers of Frost" },
            { spell = "Ice Lance", needBuff = "Fingers of Frost" },
            { spell = "Blizzard", mode = "aoe" },
            { spell = "Fire Blast", belowLevel = 50 },
            { spell = "Frostbolt" },
        }),
    },
    WARLOCK = {
        affliction = R({
            { spell = "Bane of Agony", debuff = "Bane of Agony", refresh = 0 },
            { spell = "Curse of the Elements", missing = "Bane of Agony", debuff = "Curse of the Elements", refresh = 0 },
            { spell = "Curse of the Elements", debuff = "Curse of the Elements", refresh = 0 },
            { spell = "Corruption", debuff = "Corruption", refresh = 0 },
            { spell = "Siphon Life", debuff = "Siphon Life", refresh = 0 },
            { spell = "Immolate", belowLevel = 50, debuff = "Immolate", refresh = 1.5 },
            { spell = "Immolate", missing = "Wrack", debuff = "Immolate", refresh = 1.5 },
            { spell = "Shadow Bolt", knows = "Wrack", needBuff = "Shadow Trance" },
            { spell = "Life Tap", maxMana = 35, minHealth = 50 },
            { spell = "Wrack", knows = "Wrack" },
            { spell = "Shadow Bolt", missing = "Wrack" },
            { spell = "Hellfire", mode = "aoe" },
            { spell = "Rain of Fire", mode = "aoe", missing = "Hellfire" },
        }),
        demonology = R({
            { spell = "Bane of Agony", debuff = "Bane of Agony", refresh = 0 },
            { spell = "Curse of the Elements", debuff = "Curse of the Elements", refresh = 0 },
            { spell = "Searing Pain", missingDebuff = "Demonic Brand" },
            { spell = "Immolate", debuff = "Immolate", refresh = 1.5 },
            { spell = "Corruption", debuff = "Corruption", refresh = 0 },
            { spell = "Life Tap", maxMana = 30, minHealth = 50 },
            { spell = "Shadow Bolt" },
            { spell = "Hellfire", mode = "aoe" },
            { spell = "Shadow Bolt", missing = "Searing Pain" },
        }),
        destruction = R({
            { spell = "Bane of Agony", debuff = "Bane of Agony", refresh = 0 },
            { spell = "Curse of the Elements", debuff = "Curse of the Elements", refresh = 0 },
            { spell = "Immolate", debuff = "Immolate", refresh = 1.5 },
            { spell = "Corruption", debuff = "Corruption", refresh = 0 },
            { spell = "Conflagrate" },
            { spell = "Shadowburn" },
            { spell = "Life Tap", maxMana = 25, minHealth = 45 },
            { spell = "Incinerate" },
            { spell = "Searing Pain", missing = "Incinerate" },
            { spell = "Hellfire", mode = "aoe" },
            { spell = "Rain of Fire", mode = "aoe" },
        }),
    },
    DRUID = {
        balance = R({
            { spell = "Moonkin Form", notForm = "moonkin" },
            { spell = "Insect Swarm", harm = true, debuff = "Insect Swarm", refresh = 0 },
            { spell = "Moonfire", harm = true, debuff = "Moonfire", refresh = 0 },
            { spell = "Hurricane", harm = true, mode = "aoe", minEnemies = 5 },
            { spell = "Starfire", harm = true, minEclipse = 1 },
            { spell = "Wrath", harm = true },
        }),
        feral = R({
            { spell = "Cat Form", notForm = "cat" },
            { spell = "Rake", debuff = "Rake", refresh = 0 },
            { spell = "Rip", minCombo = 5, debuff = "Rip", refresh = 0 },
            { spell = "Shred", needBuff = "Clearcasting" },
            { spell = "Claw", needBuff = "Clearcasting", missing = "Shred" },
            { spell = "Ferocious Bite", minCombo = 3, belowLevel = 50 },
            { spell = "Ferocious Bite", minCombo = 4, hpBelow = 25 },
            { spell = "Shifting Power", maxEnergy = 40 },
            { spell = "Berserk", missingBuff = true },
            { spell = "Shred", minEnergy = 35, pool = { "Rake", "Rip" } },
            { spell = "Claw", minEnergy = 35, pool = { "Rake", "Rip" } },
        }),
        feral_tank = R({
            { spell = "Dire Bear Form", notForm = "bear" },
            { spell = "Bear Form", notForm = "bear", missing = "Dire Bear Form" },
            { spell = "Faerie Fire (Feral)", debuff = "Faerie Fire (Feral)", refresh = 0 },
            { spell = "Faerie Fire", missing = "Faerie Fire (Feral)", debuff = "Faerie Fire", refresh = 0 },
            { spell = "Demoralizing Roar", debuff = "Demoralizing Roar", refresh = 2, defensive = "hit" },
            { spell = "Mangle" },
            { spell = "Lacerate", upTo = 2 },
            { spell = "Swipe", mode = "aoe" },
            { spell = "Lacerate", upTo = 5 },
            { spell = "Lacerate", debuff = "Lacerate", refresh = 4 },
            { spell = "Maul", minRage = 30, offGcd = true },
        }),
        restoration = R({
            { spell = "Nature's Swiftness", friend = true, hpBelow = 35, missingBuff = true },
            { spell = "Healing Touch", friend = true, hpBelow = 40, needBuff = "Nature's Swiftness" },
            { spell = "Swiftmend", friend = true, hpBelow = 55, anyBuff = { "Rejuvenation", "Regrowth" } },
            { spell = "Wild Growth", friend = true, mode = "aoe", hpBelow = 92 },
            { spell = "Rejuvenation", friend = true, debuff = "Rejuvenation", refresh = 0, hpBelow = 98 },
            { spell = "Regrowth", friend = true, hpBelow = 75 },
            { spell = "Healing Touch", friend = true, hpBelow = 60 },
            { spell = "Moonfire", harm = true, debuff = "Moonfire", refresh = 0 },
            { spell = "Wrath", harm = true },
        }),
    },
}

ns.AUTO_APL_DISCLAIMER = "Experimental PvE rotation built automatically from your current talents. PvP is not supported. Curated Meta Builds and gear/encounter choices remain more reliable."

local function HasT(ranks, name, minRank)
    return (ranks and ranks[name] or 0) >= (minRank or 1)
end

local function AutoWarrior(ranks, p1, p2, p3, specHint)
    if specHint == "protection" or p3 >= 20 or HasT(ranks, "Shield Slam") or HasT(ranks, "Bastion") then
        local out = {
            { spell = "Defensive Stance", notForm = "defensive" },
            { spell = "Shield Block", offGcd = true, defensive = "hit" },
            { spell = "Thunder Clap", mode = "aoe" },
            { spell = "Revenge" },
            { spell = "Execute", hpBelow = 20 },
        }
        if HasT(ranks, "Shield Slam") then out[#out + 1] = { spell = "Shield Slam" } end
        if HasT(ranks, "Bloodthirst") then out[#out + 1] = { spell = "Bloodthirst" } end
        out[#out + 1] = { spell = "Sunder Armor", debuff = "Sunder Armor", stacksBelow = 5, inGroup = true }
        out[#out + 1] = { spell = "Thunder Clap", mode = "st", debuff = "Thunder Clap", refresh = 6 }
        out[#out + 1] = { spell = "Battle Shout", buffRefresh = 10 }
        out[#out + 1] = { spell = "Demoralizing Shout", debuff = "Demoralizing Shout", refresh = 2, defensive = "hit" }
        out[#out + 1] = { spell = "Rend", mode = "st", debuff = "Rend", refresh = 0 }
        out[#out + 1] = { spell = "Heroic Strike", mode = "st", minRage = 30, offGcd = true }
        out[#out + 1] = { spell = "Cleave", mode = "aoe", minRage = 30, offGcd = true }
        return out
    elseif HasT(ranks, "Bloodthirst") or (p2 >= 25 and not HasT(ranks, "Mortal Strike")) then
        local out = {
            { spell = "Berserker Stance", notForm = "berserker" },
            { spell = "Battle Shout", refresh = 5 },
        }
        if HasT(ranks, "Reckless Swings") then out[#out + 1] = { spell = "Reckless Swings" } end
        out[#out + 1] = { spell = "Execute", hpBelow = 20 }
        if HasT(ranks, "Bloodthrill") or HasT(ranks, "Improved Rend") then
            out[#out + 1] = { spell = "Rend", debuff = "Rend", refresh = 0 }
        end
        out[#out + 1] = { spell = "Overpower", maxRage = 30 }
        if HasT(ranks, "Spearing Strike") then out[#out + 1] = { spell = "Spearing Strike" } end
        out[#out + 1] = { spell = "Whirlwind", mode = "aoe" }
        out[#out + 1] = { spell = "Bloodthirst" }
        out[#out + 1] = { spell = "Whirlwind", mode = "st" }
        if HasT(ranks, "Death Wish") then out[#out + 1] = { spell = "Death Wish", missingBuff = true } end
        out[#out + 1] = { spell = "Sunder Armor", debuff = "Sunder Armor", stacksBelow = 5, notRaid = true }
        out[#out + 1] = { spell = "Cleave", mode = "aoe", minRage = 60, offGcd = true }
        out[#out + 1] = { spell = "Heroic Strike", mode = "st", minRage = 65, offGcd = true }
        out[#out + 1] = { spell = "Hamstring", minRage = 85 }
        return out
    else
        local out = {
            { spell = "Overpower" },
            { spell = "Battle Stance", mode = "st", notForm = "battle" },
            { spell = "Battle Stance", mode = "aoe", notForm = "battle", unlessReady = "Whirlwind" },
            { spell = "Berserker Stance", mode = "aoe", notForm = "berserker", ifReady = "Whirlwind" },
            { spell = "Victory Rush", belowLevel = 50 },
            { spell = "Rend", debuff = "Rend", refresh = 0 },
        }
        if HasT(ranks, "Sweeping Strikes") then out[#out + 1] = { spell = "Sweeping Strikes", mode = "aoe", missingBuff = true } end
        if HasT(ranks, "Mortal Strike") then out[#out + 1] = { spell = "Mortal Strike" } end
        if HasT(ranks, "Spearing Strike") then out[#out + 1] = { spell = "Spearing Strike" } end
        out[#out + 1] = { spell = "Execute", hpBelow = 20 }
        out[#out + 1] = { spell = "Whirlwind", mode = "aoe" }
        out[#out + 1] = { spell = "Sunder Armor", debuff = "Sunder Armor", stacksBelow = 5, notRaid = true }
        out[#out + 1] = { spell = "Thunder Clap", debuff = "Thunder Clap", refresh = 2 }
        out[#out + 1] = { spell = "Demoralizing Shout", debuff = "Demoralizing Shout", refresh = 2, defensive = "hit" }
        out[#out + 1] = { spell = "Cleave", mode = "aoe", minRage = 45, offGcd = true }
        out[#out + 1] = { spell = "Slam" }
        out[#out + 1] = { spell = "Heroic Strike", mode = "st", minRage = 40, hpAbove = 20, offGcd = true }
        return out
    end
end

local function AutoPaladin(ranks, p1, p2, _, specHint)
    if specHint == "holy" or (p1 >= 30 and not HasT(ranks, "Vengeance") and not HasT(ranks, "Sanctified Judgement")) then
        local out = {}
        if HasT(ranks, "Holy Shock") then out[#out + 1] = { spell = "Holy Shock", friend = true, hpBelow = 95 } end
        out[#out + 1] = { spell = "Holy Light", friend = true, hpBelow = 45 }
        out[#out + 1] = { spell = "Flash of Light", friend = true, hpBelow = 90 }
        out[#out + 1] = { spell = "Judgement", harm = true }
        out[#out + 1] = { spell = "Consecration", harm = true, mode = "aoe" }
        out[#out + 1] = { spell = "Exorcism", harm = true, creature = { "undead", "demon" } }
        out[#out + 1] = { spell = "Holy Strike", harm = true }
        return out
    elseif specHint == "protection" or HasT(ranks, "Holy Shield") or (p2 >= 21 and not HasT(ranks, "Unsealed Wrath")) then
        local out = {
            { spell = "Righteous Fury", missingBuff = true },
            { spell = "Devotion Aura", missingBuff = true },
            { spell = "Seal of Fury", missingBuff = true, hold = 27, refresh = 3 },
            { spell = "Seal of Righteousness", missing = "Seal of Fury", missingBuff = true, hold = 27, refresh = 3 },
            { spell = "Judgement" },
            { spell = "Consecration" },
            { spell = "Holy Wrath", mode = "aoe", creature = { "undead", "demon" } },
            { spell = "Holy Shield", missingBuff = true, hold = 8, refresh = 2, defensive = "hit" },
        }
        if HasT(ranks, "Holy Shock") then out[#out + 1] = { spell = "Holy Shock" } end
        out[#out + 1] = { spell = "Exorcism", creature = { "undead", "demon" } }
        out[#out + 1] = { spell = "Hammer of Wrath", mode = "st", hpBelow = 20 }
        out[#out + 1] = { spell = "Holy Strike" }
        return out
    elseif HasT(ranks, "Holy Shock") then
        local out = {
            { spell = "Seal of Righteousness", missingBuff = true, hold = 27, refresh = 3 },
            { spell = "Judgement" },
            { spell = "Consecration" },
            { spell = "Hammer of Wrath", hpBelow = 20 },
        }
        if HasT(ranks, "Divine Favor") then out[#out + 1] = { spell = "Divine Favor", missingBuff = true } end
        out[#out + 1] = { spell = "Holy Shock" }
        out[#out + 1] = { spell = "Exorcism", creature = { "undead", "demon" } }
        out[#out + 1] = { spell = "Holy Strike" }
        return out
    else
        local out = {
            { spell = "Seal of the Crusader", hpAbove = 20, missingDebuff = "Judgement of the Crusader", missingBuff = true },
            { spell = "Judgement", hpAbove = 20, missingDebuff = "Judgement of the Crusader", needBuff = "Seal of the Crusader" },
        }
        if HasT(ranks, "Unsealed Wrath") then
            out[#out + 1] = { spell = "Seal of Righteousness", minAuraStacks = { "Unsealed Wrath", 2 }, missingBuff = true }
            if HasT(ranks, "Seal of Command") then
                out[#out + 1] = { spell = "Seal of Command", missingBuff = true, hold = 27, refresh = 3, afterDebuff = "Judgement of the Crusader", afterDebuffKnows = "Seal of the Crusader", unlessAura = { "Unsealed Wrath", 2, "Seal of Righteousness" } }
            end
        elseif HasT(ranks, "Seal of Command") then
            out[#out + 1] = { spell = "Seal of Command", missingBuff = true, hold = 27, refresh = 3 }
        else
            out[#out + 1] = { spell = "Seal of Righteousness", missingBuff = true, hold = 27, refresh = 3 }
        end
        out[#out + 1] = { spell = "Judgement" }
        out[#out + 1] = { spell = "Consecration" }
        out[#out + 1] = { spell = "Hammer of Wrath", hpBelow = 20 }
        out[#out + 1] = { spell = "Exorcism", creature = { "undead", "demon" } }
        out[#out + 1] = { spell = "Holy Strike" }
        return out
    end
end

local function AutoHunter(ranks)
    if HasT(ranks, "Strider Kick") and not HasT(ranks, "Lone Wolf") then
        local out = {
            { spell = "Hunter's Mark", debuff = "Hunter's Mark", refresh = 0 },
            { spell = "Raptor Strike" },
            { spell = "Mongoose Bite" },
            { spell = "Strider Kick" },
            { spell = "Immolation Trap" },
        }
        if HasT(ranks, "Summon Hawk") then out[#out + 1] = { spell = "Summon Hawk", missingBuff = true } end
        out[#out + 1] = { spell = "Rapid Fire" }
        out[#out + 1] = { spell = "Explosive Trap", mode = "aoe" }
        out[#out + 1] = { spell = "Multi-Shot", mode = "aoe" }
        out[#out + 1] = { spell = "Volley", mode = "aoe" }
        return out
    end
    local out = {
        { spell = "Hunter's Mark", debuff = "Hunter's Mark", refresh = 0 },
        { spell = "Serpent Sting", mode = "st", debuff = "Serpent Sting", refresh = 0 },
    }
    if HasT(ranks, "Bestial Wrath") then out[#out + 1] = { spell = "Bestial Wrath" } end
    out[#out + 1] = { spell = "Rapid Fire" }
    if HasT(ranks, "Summon Hawk") then out[#out + 1] = { spell = "Summon Hawk", missingBuff = true } end
    out[#out + 1] = { spell = "Multi-Shot", belowLevel = 50 }
    out[#out + 1] = { spell = "Multi-Shot", mode = "aoe" }
    if HasT(ranks, "Sniper Shot") then out[#out + 1] = { spell = "Sniper Shot" } end
    out[#out + 1] = { spell = "Aimed Shot" }
    out[#out + 1] = { spell = "Arcane Shot" }
    out[#out + 1] = { spell = "Raptor Strike", missing = "Arcane Shot" }
    out[#out + 1] = { spell = "Volley", mode = "aoe" }
    return out
end

local function AutoRogue(ranks, p1)
    local out = {
        { spell = "Slice and Dice", minCombo = 1, refresh = 5 },
    }
    if HasT(ranks, "Cold Blood") then out[#out + 1] = { spell = "Cold Blood", minCombo = 5, missingBuff = true } end
    if HasT(ranks, "Adrenaline Rush") then out[#out + 1] = { spell = "Adrenaline Rush", missingBuff = true } end
    if HasT(ranks, "Blade Flurry") then out[#out + 1] = { spell = "Blade Flurry", mode = "aoe", missingBuff = true } end
    if HasT(ranks, "Premeditation") then out[#out + 1] = { spell = "Premeditation" } end
    if p1 >= 15 or HasT(ranks, "Mutilate") then out[#out + 1] = { spell = "Shank" } end
    if HasT(ranks, "Death Mark") then out[#out + 1] = { spell = "Death Mark", minCombo = 5, debuff = "Death Mark", refresh = 0 } end
    out[#out + 1] = { spell = "Rupture", mode = "st", minCombo = 5, debuff = "Rupture", refresh = 0, needBuffRemain = { "Slice and Dice", 6 } }
    out[#out + 1] = { spell = "Eviscerate", minCombo = 5, needBuffRemain = { "Slice and Dice", 5 } }
    out[#out + 1] = { spell = "Eviscerate", minCombo = 3, belowLevel = 50 }
    if HasT(ranks, "Ghostly Strike") then out[#out + 1] = { spell = "Ghostly Strike" } end
    if HasT(ranks, "Mutilate") then out[#out + 1] = { spell = "Mutilate" } end
    if HasT(ranks, "Hemorrhage") then out[#out + 1] = { spell = "Hemorrhage" } end
    if HasT(ranks, "Improved Backstab") or HasT(ranks, "Opportunity") or (not HasT(ranks, "Mutilate") and not HasT(ranks, "Hemorrhage")) then
        out[#out + 1] = { spell = "Backstab" }
    end
    out[#out + 1] = { spell = "Sinister Strike" }
    return out
end

local function AutoPriest(ranks, p1, _, p3, specHint)
    if specHint == "shadow" or HasT(ranks, "Shadowform") or HasT(ranks, "Mind Flay") or p3 >= 21 then
        local out = {
            { spell = "Flash Heal", friend = true, hpBelow = 40 },
            { spell = "Shadow Word: Pain", harm = true, debuff = "Shadow Word: Pain", refresh = 0 },
            { spell = "Devouring Plague", harm = true, debuff = "Devouring Plague", refresh = 0 },
            { spell = "Mind Blast", harm = true },
            { spell = "Shadow Word: Death", harm = true },
        }
        if HasT(ranks, "Vampiric Embrace") then out[#out + 1] = { spell = "Vampiric Embrace", harm = true, debuff = "Vampiric Embrace", refresh = 0 } end
        if HasT(ranks, "Mind Flay") then
            out[#out + 1] = { spell = "Mind Flay", harm = true }
        else
            out[#out + 1] = { spell = "Smite", harm = true }
        end
        return out
    elseif specHint == "discipline" or HasT(ranks, "Penance") or p1 >= 25 then
        local out = {
            { spell = "Power Word: Shield", friend = true, missingDebuff = "Weakened Soul", missingBuff = true, buffUnit = "friend" },
        }
        if HasT(ranks, "Penance") then out[#out + 1] = { spell = "Penance", friend = true, hpBelow = 90 } end
        out[#out + 1] = { spell = "Greater Heal", friend = true, hpBelow = 40 }
        out[#out + 1] = { spell = "Flash Heal", friend = true, hpBelow = 85 }
        out[#out + 1] = { spell = "Renew", friend = true, debuff = "Renew", refresh = 0, hpBelow = 98 }
        out[#out + 1] = { spell = "Smite", harm = true }
        return out
    else
        return {
            { spell = "Prayer of Mending", friend = true, hpBelow = 98 },
            { spell = "Renew", friend = true, debuff = "Renew", refresh = 0, hpBelow = 98 },
            { spell = "Greater Heal", friend = true, hpBelow = 45 },
            { spell = "Flash Heal", friend = true, hpBelow = 85 },
            { spell = "Power Word: Shield", friend = true, hpBelow = 70, missingDebuff = "Weakened Soul", missingBuff = true, buffUnit = "friend" },
            { spell = "Holy Fire", harm = true },
            { spell = "Smite", harm = true },
        }
    end
end

local function AutoShaman(ranks, _, p2, p3, specHint)
    if specHint == "restoration" or HasT(ranks, "Riptide") or p3 >= 30 then
        local out = {
            { spell = "Strength of Earth Totem", refresh = 0, suppress = 110 },
            { spell = "Windfury Totem", refresh = 0, suppress = 110 },
        }
        if HasT(ranks, "Nature's Swiftness") then
            out[#out + 1] = { spell = "Nature's Swiftness", friend = true, hpBelow = 35, missingBuff = true }
            out[#out + 1] = { spell = "Healing Wave", friend = true, hpBelow = 40, needBuff = "Nature's Swiftness" }
        end
        if HasT(ranks, "Riptide") then out[#out + 1] = { spell = "Riptide", friend = true, debuff = "Riptide", refresh = 0, hpBelow = 98 } end
        out[#out + 1] = { spell = "Chain Heal", friend = true, mode = "aoe", hpBelow = 90 }
        out[#out + 1] = { spell = "Healing Wave", friend = true, hpBelow = 90 }
        out[#out + 1] = { spell = "Flame Shock", harm = true, debuff = "Flame Shock", refresh = 0 }
        out[#out + 1] = { spell = "Lightning Bolt", harm = true }
        return out
    elseif specHint == "enhancement" or HasT(ranks, "Stormstrike") or HasT(ranks, "Maelstrom Weapon") or p2 >= 21 then
        local out = {
            { spell = "Strength of Earth Totem", refresh = 0, suppress = 110 },
            { spell = "Windfury Totem", refresh = 0, suppress = 110 },
            { spell = "Magma Totem", suppress = 20 },
            { spell = "Fire Nova", mode = "aoe" },
            { spell = "Flame Shock", debuff = "Flame Shock", refresh = 0 },
        }
        if HasT(ranks, "Stormstrike") then out[#out + 1] = { spell = "Stormstrike" } end
        out[#out + 1] = { spell = "Lightning Bolt", minAuraStacks = { "Maelstrom Weapon", 5 } }
        out[#out + 1] = { spell = "Earth Shock" }
        out[#out + 1] = { spell = "Fire Nova", mode = "st" }
        return out
    else
        local out = {
            { spell = "Strength of Earth Totem", refresh = 0, suppress = 110 },
            { spell = "Windfury Totem", refresh = 0, suppress = 110 },
            { spell = "Searing Totem", mode = "st", suppress = 50 },
            { spell = "Magma Totem", mode = "aoe", suppress = 20 },
            { spell = "Flame Shock", debuff = "Flame Shock", refresh = 0 },
        }
        if HasT(ranks, "Lightning Mastery") then out[#out + 1] = { spell = "Lightning Mastery", missingBuff = true } end
        out[#out + 1] = { spell = "Chain Lightning", mode = "aoe" }
        out[#out + 1] = { spell = "Chain Lightning", mode = "st", needBuff = "Clearcasting" }
        out[#out + 1] = { spell = "Fire Nova", mode = "aoe" }
        out[#out + 1] = { spell = "Earth Shock", belowLevel = 50 }
        out[#out + 1] = { spell = "Lightning Bolt" }
        return out
    end
end

local function AutoMage(ranks, p1, p2, p3)
    if (p2 >= 20 and p3 >= 18) or (HasT(ranks, "Heating Up") and HasT(ranks, "Fingers of Frost")) then
        local out = {
            { spell = "Scorch", upTo = 2 },
            { spell = "Pyroblast", minHeat = 3 },
            { spell = "Fire Blast" },
            { spell = "Scorch", upTo = 5 },
            { spell = "Scorch", debuff = "Fire Vulnerability", refresh = 4 },
        }
        if HasT(ranks, "Combustion") then out[#out + 1] = { spell = "Combustion", missingBuff = true } end
        out[#out + 1] = { spell = "Frostfire Bolt", needBuff = "Fingers of Frost" }
        out[#out + 1] = { spell = "Frostfire Bolt" }
        out[#out + 1] = { spell = "Flamestrike", mode = "aoe" }
        if HasT(ranks, "Blast Wave") then out[#out + 1] = { spell = "Blast Wave", mode = "aoe" } end
        out[#out + 1] = { spell = "Arcane Explosion", mode = "aoe" }
        return out
    elseif p1 >= 25 or HasT(ranks, "Arcane Power") or (HasT(ranks, "Arcane Wrath") and p1 >= p2) then
        local out = {}
        if HasT(ranks, "Ice Barrier") then out[#out + 1] = { spell = "Ice Barrier", refresh = 8, defensive = "hurt" } end
        if HasT(ranks, "Improved Scorch") or p2 >= 15 then out[#out + 1] = { spell = "Scorch", debuff = "Fire Vulnerability", stacksBelow = 5 } end
        if HasT(ranks, "Pyroblast") or HasT(ranks, "Heating Up") then out[#out + 1] = { spell = "Pyroblast", minHeat = 3 } end
        out[#out + 1] = { spell = "Fire Blast" }
        out[#out + 1] = { spell = "Arcane Missiles", needBuff = "Missile Barrage" }
        if HasT(ranks, "Arcane Power") then out[#out + 1] = { spell = "Arcane Power", missingBuff = true } end
        if HasT(ranks, "Presence of Mind") then out[#out + 1] = { spell = "Presence of Mind", missingBuff = true } end
        if HasT(ranks, "Arcane Blast") then out[#out + 1] = { spell = "Arcane Blast", auraStacksBelow = { "Arcane Blast", 4 } } end
        if HasT(ranks, "Arcane Wrath") then out[#out + 1] = { spell = "Arcane Wrath" } end
        out[#out + 1] = { spell = "Arcane Explosion", mode = "aoe", missing = "Arcane Wrath" }
        out[#out + 1] = { spell = "Fireball", missing = "Arcane Blast" }
        out[#out + 1] = { spell = "Frostbolt", missing = "Fireball" }
        return out
    elseif p2 >= p3 then
        local out = {
            { spell = "Scorch", upTo = 2 },
            { spell = "Pyroblast", minHeat = 3 },
            { spell = "Fire Blast" },
            { spell = "Scorch", upTo = 5 },
            { spell = "Scorch", debuff = "Fire Vulnerability", refresh = 4 },
            { spell = "Arcane Missiles", needBuff = "Missile Barrage" },
        }
        if HasT(ranks, "Combustion") then out[#out + 1] = { spell = "Combustion", missingBuff = true } end
        out[#out + 1] = { spell = "Fireball" }
        out[#out + 1] = { spell = "Flamestrike", mode = "aoe" }
        if HasT(ranks, "Blast Wave") then out[#out + 1] = { spell = "Blast Wave", mode = "aoe" } end
        out[#out + 1] = { spell = "Arcane Explosion", mode = "aoe" }
        return out
    else
        local out = {}
        if HasT(ranks, "Ice Barrier") then out[#out + 1] = { spell = "Ice Barrier", refresh = 8, defensive = "hurt" } end
        if HasT(ranks, "Cold Snap") then out[#out + 1] = { spell = "Cold Snap", spellCooldownAbove = { "Cone of Cold", 7 } } end
        out[#out + 1] = { spell = "Cone of Cold", mode = "st", minAuraStacks = { "Winter's Chill", 5 } }
        out[#out + 1] = { spell = "Cone of Cold", mode = "aoe", needBuff = "Fingers of Frost" }
        out[#out + 1] = { spell = "Ice Lance", needBuff = "Fingers of Frost" }
        out[#out + 1] = { spell = "Blizzard", mode = "aoe" }
        out[#out + 1] = { spell = "Fire Blast", belowLevel = 50 }
        out[#out + 1] = { spell = "Frostbolt" }
        return out
    end
end

local function AutoWarlock(ranks, p1, _, p3)
    if HasT(ranks, "Wrack") or (p1 >= 28 and not HasT(ranks, "Incinerate")) then
        local out = {}
        if HasT(ranks, "Amplify Curse") then out[#out + 1] = { spell = "Amplify Curse" } end
        out[#out + 1] = { spell = "Bane of Agony", debuff = "Bane of Agony", refresh = 0 }
        out[#out + 1] = { spell = "Curse of the Elements", debuff = "Curse of the Elements", refresh = 0 }
        out[#out + 1] = { spell = "Corruption", debuff = "Corruption", refresh = 0 }
        if HasT(ranks, "Siphon Life") then out[#out + 1] = { spell = "Siphon Life", debuff = "Siphon Life", refresh = 0 } end
        out[#out + 1] = { spell = "Immolate", belowLevel = 50, debuff = "Immolate", refresh = 1.5 }
        if not HasT(ranks, "Wrack") then out[#out + 1] = { spell = "Immolate", debuff = "Immolate", refresh = 1.5 } end
        out[#out + 1] = { spell = "Shadow Bolt", needBuff = "Shadow Trance" }
        out[#out + 1] = { spell = "Life Tap", maxMana = 35, minHealth = 50 }
        if HasT(ranks, "Wrack") then
            out[#out + 1] = { spell = "Wrack" }
        else
            out[#out + 1] = { spell = "Shadow Bolt" }
        end
        out[#out + 1] = { spell = "Drain Life", belowLevel = 50 }
        out[#out + 1] = { spell = "Hellfire", mode = "aoe" }
        out[#out + 1] = { spell = "Rain of Fire", mode = "aoe", missing = "Hellfire" }
        return out
    elseif HasT(ranks, "Incinerate") or HasT(ranks, "Conflagrate") or (p3 >= 25 and not HasT(ranks, "Demonic Pact")) then
        local out = {
            { spell = "Bane of Agony", debuff = "Bane of Agony", refresh = 0 },
            { spell = "Curse of the Elements", debuff = "Curse of the Elements", refresh = 0 },
            { spell = "Immolate", debuff = "Immolate", refresh = 1.5 },
            { spell = "Corruption", debuff = "Corruption", refresh = 0 },
        }
        if HasT(ranks, "Conflagrate") then out[#out + 1] = { spell = "Conflagrate" } end
        if HasT(ranks, "Shadowburn") then out[#out + 1] = { spell = "Shadowburn" } end
        out[#out + 1] = { spell = "Life Tap", maxMana = 25, minHealth = 45 }
        if HasT(ranks, "Incinerate") then out[#out + 1] = { spell = "Incinerate" } end
        out[#out + 1] = { spell = "Searing Pain", missing = "Incinerate" }
        out[#out + 1] = { spell = "Hellfire", mode = "aoe" }
        out[#out + 1] = { spell = "Rain of Fire", mode = "aoe" }
        return out
    else
        local out = {
            { spell = "Bane of Agony", debuff = "Bane of Agony", refresh = 0 },
            { spell = "Curse of the Elements", debuff = "Curse of the Elements", refresh = 0 },
            { spell = "Searing Pain", missingDebuff = "Demonic Brand" },
            { spell = "Immolate", debuff = "Immolate", refresh = 1.5 },
            { spell = "Corruption", debuff = "Corruption", refresh = 0 },
        }
        if HasT(ranks, "Decimation") then
            out[#out + 1] = { spell = "Soul Fire", needBuff = "Decimation" }
            out[#out + 1] = { spell = "Soul Fire", hpBelow = 35 }
        end
        out[#out + 1] = { spell = "Life Tap", maxMana = 30, minHealth = 50 }
        if HasT(ranks, "Emberstorm") or HasT(ranks, "Improved Searing Pain") then
            out[#out + 1] = { spell = "Searing Pain" }
        else
            out[#out + 1] = { spell = "Shadow Bolt" }
        end
        out[#out + 1] = { spell = "Drain Life", belowLevel = 50 }
        out[#out + 1] = { spell = "Hellfire", mode = "aoe" }
        return out
    end
end

local function AutoDruid(ranks, p1, p2, p3, specHint)
    if specHint == "restoration" or HasT(ranks, "Wild Growth") or p3 >= 30 then
        local out = {
            { spell = "Nature's Swiftness", friend = true, hpBelow = 35, missingBuff = true },
            { spell = "Healing Touch", friend = true, hpBelow = 40, needBuff = "Nature's Swiftness" },
        }
        if HasT(ranks, "Swiftmend") then out[#out + 1] = { spell = "Swiftmend", friend = true, hpBelow = 55, anyBuff = { "Rejuvenation", "Regrowth" } } end
        if HasT(ranks, "Wild Growth") then out[#out + 1] = { spell = "Wild Growth", friend = true, mode = "aoe", hpBelow = 92 } end
        out[#out + 1] = { spell = "Rejuvenation", friend = true, debuff = "Rejuvenation", refresh = 0, hpBelow = 98 }
        out[#out + 1] = { spell = "Regrowth", friend = true, hpBelow = 75 }
        out[#out + 1] = { spell = "Healing Touch", friend = true, hpBelow = 60 }
        out[#out + 1] = { spell = "Moonfire", harm = true, debuff = "Moonfire", refresh = 0 }
        out[#out + 1] = { spell = "Wrath", harm = true }
        return out
    elseif specHint == "feral_tank" or ((HasT(ranks, "Lacerate") or HasT(ranks, "Natural Reaction", 3)) and not HasT(ranks, "Blood Frenzy")) then
        local out = {
            { spell = "Dire Bear Form", notForm = "bear" },
            { spell = "Bear Form", notForm = "bear", missing = "Dire Bear Form" },
            { spell = "Faerie Fire (Feral)", debuff = "Faerie Fire (Feral)", refresh = 0 },
            { spell = "Faerie Fire", missing = "Faerie Fire (Feral)", debuff = "Faerie Fire", refresh = 0 },
            { spell = "Demoralizing Roar", debuff = "Demoralizing Roar", refresh = 2, defensive = "hit" },
            { spell = "Mangle" },
        }
        if HasT(ranks, "Lacerate") or p2 >= 15 then
            out[#out + 1] = { spell = "Lacerate", upTo = 2 }
            out[#out + 1] = { spell = "Swipe", mode = "aoe" }
            out[#out + 1] = { spell = "Lacerate", upTo = 5 }
            out[#out + 1] = { spell = "Lacerate", debuff = "Lacerate", refresh = 4 }
        else
            out[#out + 1] = { spell = "Swipe", mode = "aoe" }
        end
        out[#out + 1] = { spell = "Maul", minRage = 30, offGcd = true }
        return out
    elseif specHint == "feral" or p2 >= p1 then
        local out = {
            { spell = "Cat Form", notForm = "cat" },
            { spell = "Rake", debuff = "Rake", refresh = 0 },
            { spell = "Rip", minCombo = 5, debuff = "Rip", refresh = 0 },
            { spell = "Shred", needBuff = "Clearcasting" },
            { spell = "Claw", needBuff = "Clearcasting", missing = "Shred" },
            { spell = "Ferocious Bite", minCombo = 3, belowLevel = 50 },
            { spell = "Ferocious Bite", minCombo = 4, hpBelow = 25 },
        }
        if HasT(ranks, "Shifting Power") then out[#out + 1] = { spell = "Shifting Power", maxEnergy = 40 } end
        if HasT(ranks, "Berserk") then out[#out + 1] = { spell = "Berserk", missingBuff = true } end
        out[#out + 1] = { spell = "Shred", minEnergy = 35, talent = "Shredding Attacks", pool = { "Rake", "Rip" } }
        out[#out + 1] = { spell = "Claw", minEnergy = 35, noTalent = "Shredding Attacks", pool = { "Rake", "Rip" } }
        return out
    else
        local out = {}
        if HasT(ranks, "Moonkin Form") then out[#out + 1] = { spell = "Moonkin Form", notForm = "moonkin" } end
        if HasT(ranks, "Insect Swarm") then out[#out + 1] = { spell = "Insect Swarm", harm = true, debuff = "Insect Swarm", refresh = 0 } end
        out[#out + 1] = { spell = "Moonfire", harm = true, debuff = "Moonfire", refresh = 0 }
        out[#out + 1] = { spell = "Hurricane", harm = true, mode = "aoe", minEnemies = 5 }
        out[#out + 1] = { spell = "Starfire", harm = true, minEclipse = 1 }
        out[#out + 1] = { spell = "Wrath", harm = true }
        return out
    end
end

local AUTO_BUILDERS = {
    WARRIOR = AutoWarrior,
    PALADIN = AutoPaladin,
    HUNTER  = AutoHunter,
    ROGUE   = AutoRogue,
    PRIEST  = AutoPriest,
    SHAMAN  = AutoShaman,
    MAGE    = AutoMage,
    WARLOCK = AutoWarlock,
    DRUID   = AutoDruid,
}

function ns.GenerateAutoAPL(class, ranks, points, specHint)
    if not class then return {} end
    local r = ranks or {}
    local p1 = points and tonumber(points[1]) or 0
    local p2 = points and tonumber(points[2]) or 0
    local p3 = points and tonumber(points[3]) or 0
    if (p1 + p2 + p3) == 0 and specHint and ns.ROTATIONS[class] and ns.ROTATIONS[class][specHint] then
        return ns.ROTATIONS[class][specHint]
    end
    local fn = AUTO_BUILDERS[class]
    if not fn then return {} end
    return fn(r, p1, p2, p3, specHint)
end
