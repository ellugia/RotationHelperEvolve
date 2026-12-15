local ADDON_NAME, ns = ...

ns.ADDON = ADDON_NAME
ns.VERSION = "1.9.9"
ns.state = { eclipse = 0, heat = 0, heatAt = 0, recent = {}, recentKey = {}, castByKey = {}, cdUntil = {}, cdUntilKey = {}, cdDur = {}, cdDurKey = {}, buffUntil = {}, lastCombo = 0 }
ns.playerCast = nil

local function CopyDefaults(dst, src)
    if type(dst) ~= "table" then dst = {} end
    for k, v in pairs(src) do
        if type(v) == "table" then
            dst[k] = CopyDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

function ns.V(value)
    if value == nil then return nil end
    if type(canaccessvalue) == "function" and not canaccessvalue(value) then
        return nil
    end
    return value
end

function ns.Call(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

-- A plain true or false from a client call. nil when the call fails or the
-- client hides the answer. A hidden answer is never treated as false here.
function ns.Plain(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then return nil end
    value = ns.V(value)
    if value == true or value == 1 then return true end
    if value == false or value == 0 then return false end
    return nil
end

-- Can the player attack this unit. A hidden answer falls back to "not a
-- friend", and when that is hidden too the unit counts as hostile.
function ns.Hostile(unit)
    local attack = ns.Plain(UnitCanAttack, "player", unit)
    if attack ~= nil then return attack end
    local friend = ns.Plain(UnitIsFriend, "player", unit)
    if friend ~= nil then return not friend end
    return true
end

-- Dead only when the client says so. A hidden answer is "not dead".
function ns.UnitDead(unit)
    return ns.Plain(UnitIsDead, unit) == true
end

-- Same unit only when the client says so. A hidden answer is "not the same".
function ns.SameUnit(a, b)
    return ns.Plain(UnitIsUnit, a, b) == true
end

function ns.Print(text)
    print("|cffd4a017Rotation Helper Evolve:|r " .. tostring(text))
end

function ns.LocaleEn()
    local loc = GetLocale and GetLocale() or "enUS"
    return loc == "enUS" or loc == "enGB"
end

function ns.Norm(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub("%s*%([^%)]*%)", "")
    name = name:gsub("%s*[Rr]ank%s*%d+", "")
    name = name:gsub("%s*[Rr]anga%s*%d+", "")
    name = name:gsub("%s+", " ")
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil end
    return name:lower()
end

local CHAR_DEFAULTS = {
    point = { "CENTER", "CENTER", 280, -160 },
    aoe = "auto",
    role = nil,
    variant = {},
    locked = false,
    enabled = true,
    spellBinds = {},
    buildPoint = { "CENTER", "CENTER", 40, 40 },
    frameShown = false,
    minimapAngle = 220,
    choice = {},
    talentPlans = {},
    toggles = { cooldowns = true, interrupts = true, defensives = true },
}

-- One colour per highlight mode. The order is the order in the Settings tab.
ns.COLOR_KINDS = {
    { "next", "Next spell", { 1, 0.78, 0.18 } },
    { "buff", "Buff", { 0.45, 0.85, 1 } },
    { "interrupt", "Interrupt", { 0.35, 0.8, 1 } },
    { "shield", "Shield / macro", { 1, 0.5, 0.15 } },
    { "dispel", "Dispel", { 0.3, 1, 0.45 } },
    { "root", "Root", { 0.72, 0.45, 1 } },
    { "stance", "Aura / stance", { 0.95, 0.95, 0.95 } },
    { "also", "Also (extra glow)", { 1, 0.78, 0.18 } },
    { "dot", "DoT / Debuff", { 0.92, 0.38, 0.32 } },
}

local SETTING_DEFAULTS = {
    overlay = true,
    bars = true,
    barsCombatOnly = true,
    barCount = 5,
    nowIconSize = 52,
    cdIconSize = 44,
    barsKeyPos = "bottom",
    barsMinAlpha = 0.30,
    barsBgAlpha = 0,
    barsGridStep = 32,
    barsPoint = { "CENTER", "CENTER", 0, -160 },
    barGlow = true,
    size = 48,
    showSecond = true,
    showExtras = true,
    showText = true,
    locked = false,
    combatOnly = false,
    interruptTiming = 3,
    aoeAt = 3,
    skipImmune = true,
    dual = false,
    keybindText = true,
    point = { "LEFT", "CENTER", -80, -150 },
    colors = {},
}
for i = 1, #ns.COLOR_KINDS do
    local kind = ns.COLOR_KINDS[i]
    SETTING_DEFAULTS.colors[kind[1]] = { kind[3][1], kind[3][2], kind[3][3] }
end

-- Toggles: a key or a button in Settings switches one kind of recommendation off.
-- Cooldowns also come back on by themselves while a haste effect is up. Only the
-- casts this player made are seen, so a Bloodlust from another player is not.
local TOGGLE_NAMES = { "cooldowns", "interrupts", "defensives" }
local TOGGLE_LABEL = { cooldowns = "Cooldowns", interrupts = "Interrupts", defensives = "Defensives" }
ns.TOGGLE_NAMES = TOGGLE_NAMES
ns.TOGGLE_LABEL = TOGGLE_LABEL

local HASTE_CASTS = { { 2825, 40 }, { 32182, 40 }, { 80353, 40 }, { 10060, 20 } }

function ns.HasteActive()
    local recent = ns.state and ns.state.recent or {}
    local now = GetTime()
    for i = 1, #HASTE_CASTS do
        local at = recent[HASTE_CASTS[i][1]]
        if at and now - at < HASTE_CASTS[i][2] then return true end
    end
    return false
end

function ns.ToggleOn(name)
    local toggles = ns.char and ns.char.toggles
    if not toggles or toggles[name] ~= false then return true end
    if name == "cooldowns" then return ns.HasteActive() end
    return false
end

function ns.FlipToggle(name)
    if not (ns.char and ns.char.toggles) or not TOGGLE_LABEL[name] then return end
    ns.char.toggles[name] = ns.char.toggles[name] == false
    ns.Print(TOGGLE_LABEL[name] .. (ns.char.toggles[name] and ": on." or ": off."))
    if ns.Tick then ns.Tick(true) end
    if ns.RefreshSettingsPanel then ns.RefreshSettingsPanel() end
end

BINDING_HEADER_ROTATIONHELPEREVOLVE = "Rotation Helper Evolve"
BINDING_NAME_ROTATIONHELPEREVOLVE_COOLDOWNS = "Toggle cooldowns"
BINDING_NAME_ROTATIONHELPEREVOLVE_INTERRUPTS = "Toggle interrupts"
BINDING_NAME_ROTATIONHELPEREVOLVE_DEFENSIVES = "Toggle defensives"

-- Called by the key bindings in Bindings.xml.
function RotationHelperEvolve_Toggle(name)
    ns.FlipToggle(name)
end

-- Other addons, or a WeakAuras aura, can listen to what the window is showing.
local listeners = {}
local lastBroadcast

local function PackRecord(item)
    if type(item) ~= "table" then return nil end
    return { name = item.name, spellId = item.spellId, macro = item.macro, reason = item.reason, forName = item.forName }
end

function ns.RegisterRecommendationListener(fn)
    if type(fn) == "function" then listeners[#listeners + 1] = fn end
end

-- Called every tick. Does work only when the shown spells change.
function ns.Broadcast(first, second, aoe)
    local a, b, c = PackRecord(first), PackRecord(second), PackRecord(aoe)
    local key = tostring(a and a.name) .. "|" .. tostring(a and a.reason) .. "|" .. tostring(b and b.name) .. "|" .. tostring(c and c.name)
    if key == lastBroadcast then return end
    lastBroadcast = key
    local payload = { first = a, second = b, aoe = c }
    for i = 1, #listeners do pcall(listeners[i], payload) end
    if WeakAuras and WeakAuras.ScanEvents then
        pcall(WeakAuras.ScanEvents, "ROTATIONHELPEREVOLVE_RECOMMENDATION", payload)
    end
end

local ACCOUNT_DEFAULTS = {
    enabled = true,
    library = {},
    settings = SETTING_DEFAULTS,
}

-- A setting from the Settings tab. Falls back to the default before the saved data is loaded.
function ns.Setting(name)
    local saved = ns.db and ns.db.settings
    if saved and saved[name] ~= nil then return saved[name] end
    return SETTING_DEFAULTS[name]
end

function ns.SettingDefault(name)
    local value = SETTING_DEFAULTS[name]
    if type(value) == "table" then
        local copy = {}
        for k, v in pairs(value) do copy[k] = v end
        return copy
    end
    return value
end

function ns.SetSetting(name, value)
    if not (ns.db and ns.db.settings) then return end
    ns.db.settings[name] = value
end

local KIND_OF_REASON = {
    Buff = "buff", Interrupt = "interrupt", Shield = "shield", Macro = "shield",
    Dispel = "dispel", Root = "root", Stance = "stance", Aura = "stance", Also = "also",
    DoT = "dot",
}

-- The highlight mode of a suggestion. The main spell has no reason.
function ns.KindOf(item)
    if type(item) ~= "table" then return "next" end
    return KIND_OF_REASON[item.reason] or "next"
end

-- The colour table of a mode. The same table is returned until the colour changes,
-- so a glow is not restarted on every tick.
function ns.KindColor(kind)
    local saved = ns.db and ns.db.settings and ns.db.settings.colors
    local color = saved and saved[kind]
    if type(color) == "table" and color[1] and color[2] and color[3] then return color end
    return SETTING_DEFAULTS.colors[kind] or SETTING_DEFAULTS.colors.next
end

function ns.SetKindColor(kind, r, g, b)
    if not (ns.db and ns.db.settings) then return end
    ns.db.settings.colors = ns.db.settings.colors or {}
    ns.db.settings.colors[kind] = { r, g, b }
end

function ns.ResetKindColors()
    if not (ns.db and ns.db.settings) then return end
    ns.db.settings.colors = {}
    for i = 1, #ns.COLOR_KINDS do
        local kind = ns.COLOR_KINDS[i]
        ns.db.settings.colors[kind[1]] = { kind[3][1], kind[3][2], kind[3][3] }
    end
end

function ns.InitDB()
    RotationHelperEvolveDB = CopyDefaults(RotationHelperEvolveDB, ACCOUNT_DEFAULTS)
    RotationHelperEvolveCharDB = CopyDefaults(RotationHelperEvolveCharDB, CHAR_DEFAULTS)
    ns.db = RotationHelperEvolveDB
    ns.char = RotationHelperEvolveCharDB
end

local function DeepCopy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for k, v in pairs(value) do copy[k] = DeepCopy(v) end
    return copy
end

-- Copies account and character settings from the original RotationHelper addon
-- when both addons are loaded in the same session. Evolve-only bar settings are preserved.
function ns.ImportFromOriginal()
    local srcDb = _G.RotationHelperDB
    local srcChar = _G.RotationHelperCharDB
    if type(srcDb) ~= "table" and type(srcChar) ~= "table" then
        ns.Print("RotationHelper data is not loaded. Enable RotationHelper once, /reload, click Import from RH (or run /rhe importoriginal), then disable it again.")
        return false
    end
    ns.InitDB()
    local libCount, planCount, bindCount = 0, 0, 0
    if type(srcDb) == "table" then
        if srcDb.enabled ~= nil then ns.db.enabled = srcDb.enabled end
        if type(srcDb.library) == "table" then
            ns.db.library = DeepCopy(srcDb.library)
            libCount = #ns.db.library
        end
        if type(srcDb.settings) == "table" then
            ns.db.settings = ns.db.settings or {}
            local keepEvolve = { bars = true, barsCombatOnly = true, barCount = true, nowIconSize = true, cdIconSize = true, barsKeyPos = true, barsMinAlpha = true, barsBgAlpha = true, barsGridStep = true, barsPoint = true }
            for k, v in pairs(srcDb.settings) do
                if not keepEvolve[k] then
                    ns.db.settings[k] = DeepCopy(v)
                end
            end
        end
    end
    if type(srcChar) == "table" then
        for k, v in pairs(srcChar) do
            ns.char[k] = DeepCopy(v)
        end
        if type(ns.char.talentPlans) == "table" then planCount = #ns.char.talentPlans end
        if type(ns.char.spellBinds) == "table" then
            for _ in pairs(ns.char.spellBinds) do bindCount = bindCount + 1 end
        end
    end
    ns.InitDB()
    if ns.RebuildSpellBook then ns.RebuildSpellBook() end
    if ns.RefreshSpec then ns.RefreshSpec() end
    if ns.ScanBars then ns.ScanBars(true) end
    if ns.OverlayRefresh then ns.OverlayRefresh() end
    if ns.BarsRefresh then ns.BarsRefresh() end
    if ns.RefreshSettingsPanel then ns.RefreshSettingsPanel() end
    if ns.RefreshOptions then ns.RefreshOptions() end
    if ns.RefreshTalentWindow then ns.RefreshTalentWindow() end
    if ns.Tick then ns.Tick(true) end
    ns.Print(string.format("Imported from RotationHelper (%d custom lists, %d talent plans, %d spell binds). You can now disable RotationHelper and /reload.", libCount, planCount, bindCount))
    return true
end

local function UnitGuidIfMatch(unit, wantNorm)
    if type(UnitExists) ~= "function" or ns.Plain(UnitExists, unit) ~= true then return nil end
    if type(UnitGUID) ~= "function" then return nil end
    local okG, rawGuid = ns.Call(UnitGUID, unit)
    local guid = okG and ns.V(rawGuid) or nil
    if type(guid) ~= "string" or guid == "" then return nil end
    if not wantNorm then return guid end
    if type(UnitName) ~= "function" then return nil end
    local okN, rawName = ns.Call(UnitName, unit)
    local name = okN and ns.V(rawName) or nil
    if type(name) ~= "string" or name == "" then return nil end
    local clean = name:gsub("%-.*$", "")
    if ns.Norm(name) == wantNorm or ns.Norm(clean) == wantNorm then
        return guid
    end
    return nil
end

local function ResolveCastTargetGuid(targetName)
    local raw = ns.V(targetName)
    local wantNorm = type(raw) == "string" and raw ~= "" and (ns.Norm(raw:gsub("%-.*$", "")) or ns.Norm(raw)) or nil
    if wantNorm then
        local units = { "target", "mouseover", "focus" }
        for i = 1, #units do
            local guid = UnitGuidIfMatch(units[i], wantNorm)
            if guid then return guid end
        end
    end
    return UnitGuidIfMatch("target", nil)
end

function ns.RememberCast(spellId, targetGuid)
    spellId = ns.V(spellId)
    if type(spellId) ~= "number" or spellId <= 0 then return end
    -- The same cast can arrive twice when both the general event and the
    -- player unit event are registered. The second one must not add a stack.
    local now = GetTime()
    if ns.state.recent[spellId] and (now - ns.state.recent[spellId]) < 0.05 then return end
    if ns.InvalidateAuras then ns.InvalidateAuras() end
    ns.state.recent[spellId] = GetTime()
    if ns.RememberCooldown then ns.RememberCooldown(spellId) end
    local key = ns.KeyForSpell and ns.KeyForSpell(spellId)
    if ns.RememberGcd then ns.RememberGcd(spellId, key) end
    if key then
        ns.state.recentKey[key] = GetTime()
        ns.state.castByKey[key] = spellId
        local duration = ns.BuffDuration and ns.BuffDuration(key)
        if duration and duration > 0 then
            local norm = ns.Norm(key)
            if norm then
                ns.state.buffUntil[norm] = GetTime() + duration
                local cap = ns.BUFF_STACKS and ns.BUFF_STACKS[key]
                if cap then
                    ns.state.buffStacks = ns.state.buffStacks or {}
                    local prev = ns.state.buffStacks[norm]
                    local stacks = 1
                    if type(prev) == "table" and prev.untilAt and prev.untilAt > GetTime() then
                        stacks = (prev.stacks or 1) + 1
                    end
                    if stacks > cap then stacks = cap end
                    ns.state.buffStacks[norm] = { untilAt = GetTime() + duration, stacks = stacks }
                end
            end
        end
        if ns.RememberDebuff then ns.RememberDebuff(key, targetGuid) end
        if key == "Conflagrate" and ns.HandleConflagrate then ns.HandleConflagrate(spellId, targetGuid) end
        if key == "Swift Judgement" and ns.ClearLocalCooldown and ns.Resolve then
            local jId = ns.Resolve("Judgement")
            if jId then ns.ClearLocalCooldown(jId) end
        end
        if ns.NoteSeal then ns.NoteSeal(key) end
    end
    if key == "Wrath" then
        ns.state.eclipse = math.min(4, (ns.state.eclipse or 0) + 2)
    elseif key == "Starfire" then
        ns.state.eclipse = math.max(0, (ns.state.eclipse or 0) - 1)
    elseif key == "Fire Blast" then
        ns.state.heat = math.min(3, (ns.state.heat or 0) + 1)
        ns.state.heatAt = GetTime()
    elseif key == "Pyroblast" then
        ns.state.heat = 0
    end
    if ns.SpendCast then ns.SpendCast(spellId, key) end
end

function ns.CastSpellId(...)
    local found
    for i = 1, select("#", ...) do
        local raw = select(i, ...)
        local value = ns.V(raw)
        if type(value) ~= "number" and raw ~= nil then
            local ok, text = pcall(string.format, "%d", raw)
            value = ok and tonumber(text) or nil
        end
        if type(value) == "number" and value > 0 then
            found = value
        end
    end
    return found
end

function ns.InCombat()
    local ok, fighting = ns.Call(UnitAffectingCombat, "player")
    return ok and ns.V(fighting) == true
end

function ns.Dead()
    local ok, dead = ns.Call(UnitIsDeadOrGhost, "player")
    return ok and ns.V(dead) == true
end

function ns.Mounted()
    if type(IsMounted) ~= "function" then return false end
    local ok, mounted = ns.Call(IsMounted)
    return ok and mounted == true
end

local frame = CreateFrame("Frame")
ns.frame = frame

local learnToken = 0

local function RefreshLearned()
    if ns.RebuildSpellBook then ns.RebuildSpellBook() end
    if ns.ScanBars then ns.ScanBars() end
    if ns.Tick then ns.Tick(true) end
end

-- The spellbook is often one moment behind the "you learned this" event.
-- Wait until the burst of events settles, then read it once.
local function ScheduleLearnedRefresh()
    learnToken = learnToken + 1
    local token = learnToken
    if not (C_Timer and C_Timer.After) then
        RefreshLearned()
        return
    end
    local function later()
        if token ~= learnToken then return end
        RefreshLearned()
    end
    C_Timer.After(0.4, later)
    C_Timer.After(1.2, later)
    C_Timer.After(2.5, later)
end

-- Bar events come in bursts when a bar is rearranged. One scan at the end of the burst is enough.
local barToken = 0

local function ScheduleBarScan()
    barToken = barToken + 1
    local token = barToken
    if not (C_Timer and C_Timer.After) then
        if ns.ScanBars then ns.ScanBars() end
        return
    end
    C_Timer.After(0.15, function()
        if token ~= barToken then return end
        if ns.ScanBars then ns.ScanBars() end
    end)
end

local function OnEvent(_, event, ...)
    if event == "ADDON_LOADED" then
        local name = ...
        if name ~= ADDON_NAME then return end
        ns.InitDB()
        return
    end
    if event == "PLAYER_LOGIN" then
        ns.InitDB()
        if ns.RebuildSpellBook then ns.RebuildSpellBook() end
        if ns.RefreshSpec then ns.RefreshSpec() end
        if ns.ScanBars then ns.ScanBars() end
        if ns.BuildUI then ns.BuildUI() end
        C_Timer.After(1.5, function()
            if ns.RebuildSpellBook then ns.RebuildSpellBook() end
            if ns.ScanBars then ns.ScanBars(true) end
        end)
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        if ns.RebuildSpellBook then ns.RebuildSpellBook() end
        if ns.RefreshSpec then ns.RefreshSpec() end
        if ns.ScanBars then ns.ScanBars(true) end
        if ns.InvalidateAuras then ns.InvalidateAuras() end
        ScheduleLearnedRefresh()
        return
    end
    if event == "GROUP_ROSTER_UPDATE" or event == "GROUP_JOINED" or event == "GROUP_LEFT"
        or event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" then
        if ns.InvalidateAuras then ns.InvalidateAuras() end
        ScheduleLearnedRefresh()
        return
    end
    if event == "PLAYER_TALENT_UPDATE" or event == "TRAIT_CONFIG_UPDATED"
        or event == "CHARACTER_POINTS_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
        if ns.InvalidateSpellCaches then ns.InvalidateSpellCaches() end
        if ns.RefreshSpec then ns.RefreshSpec() end
        return
    end
    if event == "SPELLS_CHANGED" or event == "LEARNED_SPELL_IN_TAB"
        or event == "LEARNED_SPELL_IN_SKILL_LINE" or event == "SKILL_LINES_CHANGED"
        or event == "PLAYER_LEVEL_UP" then
        ScheduleLearnedRefresh()
        return
    end
    if event == "ACTIONBAR_SLOT_CHANGED" or event == "UPDATE_BONUS_ACTIONBAR"
        or event == "ACTIONBAR_PAGE_CHANGED" or event == "UPDATE_MACROS" then
        ScheduleBarScan()
        return
    end
    -- The client's own word on the target's cast, used when the cast flag is hidden.
    if event == "UNIT_SPELLCAST_INTERRUPTIBLE" then
        ns.state.targetKick = true
        return
    end
    if event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then
        ns.state.targetKick = false
        return
    end
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        ns.state.targetKick = nil
        return
    end
    if event == "PLAYER_TARGET_CHANGED" or event == "UNIT_AURA" then
        if event == "PLAYER_TARGET_CHANGED" then
            ns.state.targetKick = nil
            if ns.InvalidateEnemies then ns.InvalidateEnemies() end
        end
        if ns.InvalidateAuras then ns.InvalidateAuras() end
        return
    end
    if event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
        if ns.InvalidateEnemies then ns.InvalidateEnemies() end
        return
    end
    if event == "UNIT_SPELLCAST_SENT" then
        local unit, targetName, castGUID, spellID = ...
        if unit ~= "player" then return end
        local guid = ResolveCastTargetGuid(targetName)
        if guid then
            local cid = ns.V(castGUID)
            local now = GetTime()
            if type(cid) == "string" and cid ~= "" then
                ns.state.castTargets = ns.state.castTargets or {}
                ns.state.castTargets[cid] = { guid = guid, at = now }
            end
            ns.state.lastCastTarget = { guid = guid, spellId = ns.V(spellID), at = now }
        end
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit = ...
        if unit == "player" then
            local spellId = ns.CastSpellId(select(2, ...))
            local cid = ns.V(select(2, ...))
            local targetGuid
            if type(cid) == "string" and ns.state.castTargets and ns.state.castTargets[cid] then
                targetGuid = ns.state.castTargets[cid].guid
                ns.state.castTargets[cid] = nil
            elseif ns.state.lastCastTarget and ns.state.lastCastTarget.spellId == spellId
                and (GetTime() - (ns.state.lastCastTarget.at or 0)) <= 6 then
                targetGuid = ns.state.lastCastTarget.guid
            end
            ns.RememberCast(spellId, targetGuid)
        end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        if ns.BeginResourceCombat then ns.BeginResourceCombat() end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        ns.state.castTargets = nil
        ns.state.lastCastTarget = nil
        if ns.EndResourceCombat then ns.EndResourceCombat() end
        return
    end
    if event == "UNIT_COMBAT" then
        local unit, action, _, amount = ...
        if unit == "player" then
            local act = ns.V(action)
            if act == "WOUND" and ns.ResourceDamageTaken then
                ns.ResourceDamageTaken(amount)
            elseif act == "BLOCK" and ns.ResourceBlocked then
                ns.ResourceBlocked()
            end
        elseif unit == "target" and ns.NoteTargetCombatFail then
            ns.NoteTargetCombatFail(action)
        end
    end
end

frame:SetScript("OnEvent", OnEvent)
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")

local OPTIONAL = {
    "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "CHARACTER_POINTS_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED", "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB",
    "LEARNED_SPELL_IN_SKILL_LINE", "SKILL_LINES_CHANGED",
    "PLAYER_LEVEL_UP", "ACTIONBAR_SLOT_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "ACTIONBAR_PAGE_CHANGED", "UPDATE_MACROS", "UNIT_SPELLCAST_SUCCEEDED",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED",
    "UNIT_AURA", "SPELL_UPDATE_COOLDOWN", "UNIT_POWER_UPDATE",
    "UPDATE_SHAPESHIFT_FORM", "PLAYER_EQUIPMENT_CHANGED",
    "GROUP_ROSTER_UPDATE", "GROUP_JOINED", "GROUP_LEFT",
    "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE",
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
}
for i = 1, #OPTIONAL do
    pcall(frame.RegisterEvent, frame, OPTIONAL[i])
end
if frame.RegisterUnitEvent then
    pcall(frame.RegisterUnitEvent, frame, "UNIT_COMBAT", "player", "target")
    -- Target cast events only. Every other unit's casts are of no use here.
    pcall(frame.RegisterUnitEvent, frame, "UNIT_SPELLCAST_INTERRUPTIBLE", "target")
    pcall(frame.RegisterUnitEvent, frame, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "target")
    pcall(frame.RegisterUnitEvent, frame, "UNIT_SPELLCAST_START", "target")
    pcall(frame.RegisterUnitEvent, frame, "UNIT_SPELLCAST_CHANNEL_START", "target")
    pcall(frame.RegisterUnitEvent, frame, "UNIT_SPELLCAST_SENT", "player")
    pcall(frame.RegisterUnitEvent, frame, "UNIT_SPELLCAST_SUCCEEDED", "player")
else
    pcall(frame.RegisterEvent, frame, "UNIT_COMBAT")
    pcall(frame.RegisterEvent, frame, "UNIT_SPELLCAST_SENT")
end

local elapsed = 0
frame:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.12 then return end
    elapsed = 0
    if ns.ResourceTick then ns.ResourceTick() end
    if ns.Tick then ns.Tick() end
end)

local function BindUnderMouse(key)
    if not key or key == "" then
        ns.Print("Usage: hover a spell in your spellbook and type /rhe bind English Name")
        return
    end
    local spellName, spellId
    if GameTooltip and GameTooltip.GetSpell then
        local ok, name, id = pcall(GameTooltip.GetSpell, GameTooltip)
        if ok then
            spellName = ns.V(name)
            spellId = ns.V(id)
        end
    end
    if type(spellId) ~= "number" then
        local focus
        if type(GetMouseFoci) == "function" then
            local ok, foci = pcall(GetMouseFoci)
            if ok and type(foci) == "table" then focus = foci[1] end
        elseif type(GetMouseFocus) == "function" then
            local ok, f = pcall(GetMouseFocus)
            if ok then focus = f end
        end
        if focus then
            spellId = ns.V(focus.spellID or focus.spellId)
            if type(spellId) ~= "number" and type(SpellBook_GetSpellBookSlot) == "function" then
                local ok, slot = pcall(SpellBook_GetSpellBookSlot, focus)
                if ok and slot and C_SpellBook and C_SpellBook.GetSpellBookItemInfo then
                    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
                    local infoOk, info = pcall(C_SpellBook.GetSpellBookItemInfo, slot, bank)
                    if infoOk and info then spellId = ns.V(info.spellID) end
                end
            end
        end
    end
    if type(spellId) ~= "number" then
        ns.Print("Hover the spell icon in your spellbook and run the command again.")
        return
    end
    ns.char.spellBinds[key] = spellId
    if ns.RebuildSpellBook then ns.RebuildSpellBook() end
    ns.Print(string.format("Bound %s to %s (%d).", key, tostring(spellName or "?"), spellId))
end

SLASH_ROTATIONHELPEREVOLVE1 = "/rhe"
SLASH_ROTATIONHELPEREVOLVE2 = "/rotationhelperevolve"
SlashCmdList.ROTATIONHELPEREVOLVE = function(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "" or cmd == "toggle" then
        ns.char.enabled = not ns.char.enabled
        ns.Print(ns.char.enabled and "Enabled." or "Disabled.")
        if ns.Tick then ns.Tick(true) end
    elseif cmd == "aoe" then
        if ns.char.aoe == "auto" then ns.char.aoe = "on"
        elseif ns.char.aoe == "on" then ns.char.aoe = "off"
        else ns.char.aoe = "auto" end
        ns.Print("AoE mode: " .. ns.char.aoe)
    elseif cmd == "role" then
        local order = { nil, "dps", "tank", "healer" }
        local nextRole = "dps"
        for i = 1, #order do
            if ns.char.role == order[i] then
                nextRole = order[i + 1] or nil
                break
            end
        end
        ns.char.role = nextRole
        ns.Print("Role: " .. (ns.char.role or "auto"))
    elseif cmd == "variant" or cmd == "wariant" then
        if ns.CycleVariant then ns.CycleVariant() end
    elseif cmd == "builds" or cmd == "build" or cmd == "talenty" then
        if ns.ToggleBuilds then ns.ToggleBuilds() end
    elseif cmd == "options" or cmd == "settings" or cmd == "config" then
        if ns.ShowOptions then ns.ShowOptions() end
    elseif cmd == "icons" or cmd == "hud" then
        local on = not ns.Setting("overlay")
        ns.SetSetting("overlay", on)
        ns.Print(on and "Icon overlay on." or "Icon overlay off.")
        if ns.Tick then ns.Tick(true) end
        if ns.RefreshOptions then ns.RefreshOptions() end
    elseif cmd == "bars" then
        local on = not ns.Setting("bars")
        ns.SetSetting("bars", on)
        ns.Print(on and "Progress bars on." or "Progress bars off.")
        if ns.BarsRefresh then ns.BarsRefresh() end
        if ns.Tick then ns.Tick(true) end
        if ns.RefreshOptions then ns.RefreshOptions() end
    elseif cmd == "importoriginal" or cmd == "importrh" then
        ns.ImportFromOriginal()
    elseif cmd == "lock" then
        ns.char.locked = not ns.char.locked
        ns.Print(ns.char.locked and "Window locked." or "Window unlocked. Drag it with the left mouse button.")
    elseif cmd == "bind" then
        BindUnderMouse(rest)
    elseif cmd == "status" then
        if ns.PrintStatus then ns.PrintStatus() else ns.Print("The addon is still loading.") end
    elseif cmd == "power" then
        if ns.PrintPowerCheck then ns.PrintPowerCheck() else ns.Print("The addon is still loading.") end
    elseif cmd == "overlay" then
        if ns.PrintOverlayCheck then ns.PrintOverlayCheck() else ns.Print("The addon is still loading.") end
    elseif cmd == "range" then
        if ns.PrintRangeCheck then ns.PrintRangeCheck() else ns.Print("The addon is still loading.") end
    elseif cmd == "enemies" then
        if rest:lower() == "watch" then
            if ns.ToggleEnemyWatch then ns.ToggleEnemyWatch() else ns.Print("The addon is still loading.") end
        elseif ns.PrintEnemyCheck then
            ns.PrintEnemyCheck()
        else
            ns.Print("The addon is still loading.")
        end
    elseif cmd == "immune" or cmd == "immunity" then
        if ns.PrintImmuneCheck then ns.PrintImmuneCheck(rest) else ns.Print("The addon is still loading.") end
    elseif cmd == "talents" or cmd == "talent" then
        if ns.PrintTalentCheck then ns.PrintTalentCheck() else ns.Print("The addon is still loading.") end
    elseif cmd == "test" then
        ns.Print("Glow test: command received.")
        if not ns.TestGlows then
            ns.Print("Glow test: TestGlows is missing (Glow.lua did not load).")
        else
            local okTest, err = pcall(ns.TestGlows)
            if not okTest then ns.Print("Glow test error: " .. tostring(err)) end
        end
    else
        ns.Print("Commands: /rhe, /rhe options, /rhe icons, /rhe bars, /rhe importoriginal, /rhe test, /rhe aoe, /rhe role, /rhe variant, /rhe builds, /rhe lock, /rhe bind, /rhe status, /rhe power, /rhe overlay, /rhe range, /rhe enemies, /rhe immune, /rhe talents")
        ns.Print("Unknown spell: hover its icon in the spellbook and type /rhe bind English Name")
    end
end
