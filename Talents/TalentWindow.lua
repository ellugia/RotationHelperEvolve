local _, ns = ...

-- Leatrix Plus puts its talent button on PlayerSpellsFrame.TalentsFrame, next to
-- ResetButton. That frame is the talent page only. The spellbook is SpellBookFrame,
-- so a child of TalentsFrame is not shown there.

local attached = false

local function DefaultPlan()
    if not ns.DefaultTalentPlan then return nil end
    return ns.DefaultTalentPlan()
end

local function ApplyDefault()
    local plan = DefaultPlan()
    if not plan then
        ns.Print("Choose a default talent plan in the Talents tab.")
        return
    end
    ns.ApplyTalentPlan(plan)
end

local function PreviewDefault()
    local plan = DefaultPlan()
    if not plan then
        ns.Print("Choose a default talent plan in the Talents tab.")
        if ns.ShowTalentPlan then ns.ShowTalentPlan() end
        return
    end
    ns.ShowTalentPlan(plan.id)
end

local planName
local barFrame

function ns.RefreshTalentWindow()
    local enabled = ns.Setting and ns.Setting("talentWindowBar") == true
    if barFrame then
        if enabled then barFrame:Show() else barFrame:Hide() end
    end
    if not planName then return end
    local plan = DefaultPlan()
    if plan then
        planName:SetText(plan.name or "My talents")
        planName:SetTextColor(0.85, 0.82, 0.74)
    else
        planName:SetText("No default plan")
        planName:SetTextColor(0.55, 0.5, 0.42)
    end
end

local function Place(talents, bar)
    bar:ClearAllPoints()
    local apply = talents.ApplyButton
    local reset = talents.ResetButton
    if apply then
        bar:SetPoint("RIGHT", apply, "LEFT", -12, 0)
    elseif reset then
        bar:SetPoint("LEFT", reset, "RIGHT", 12, 0)
    else
        bar:SetPoint("BOTTOMLEFT", talents, "BOTTOMLEFT", 24, 16)
    end
end

local function Raise(bar, parent)
    local ok, level = pcall(parent.GetFrameLevel, parent)
    if not ok then return end
    local added, nextLevel = pcall(function() return level + 20 end)
    if added and type(nextLevel) == "number" then
        pcall(bar.SetFrameLevel, bar, nextLevel)
    end
end

local function Build(talents)
    local pad, gap = 6, 4
    local markW, nameW, applyW, previewW = 28, 100, 92, 70
    local bar = CreateFrame("Frame", "RotationHelperEvolveTalentButtons", talents, "BackdropTemplate")
    bar:SetSize(pad + markW + gap + nameW + gap + applyW + gap + previewW + pad, 26)
    Raise(bar, talents)
    bar:EnableMouse(true)
    if ns.UIInset then ns.UIInset(bar) end

    local mark = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mark:SetPoint("LEFT", pad, 0)
    mark:SetWidth(markW)
    mark:SetJustifyH("LEFT")
    mark:SetText("RHE")
    mark:SetTextColor(0.8, 0.63, 0.3)

    planName = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    planName:SetPoint("LEFT", mark, "RIGHT", gap, 0)
    planName:SetWidth(nameW)
    planName:SetJustifyH("LEFT")
    planName:SetWordWrap(false)

    local apply = ns.UIButton(bar, "Apply plan", applyW, ApplyDefault)
    apply:SetPoint("LEFT", planName, "RIGHT", gap, 0)
    local preview = ns.UIButton(bar, "Preview", previewW, PreviewDefault)
    preview:SetPoint("LEFT", apply, "RIGHT", gap, 0)

    barFrame = bar
    Place(talents, bar)
    talents:HookScript("OnShow", function()
        Place(talents, bar)
        ns.RefreshTalentWindow()
    end)
    ns.RefreshTalentWindow()
end

local function Attach()
    if attached or not ns.UIButton then return end
    local host = _G.PlayerSpellsFrame
    local talents = host and host.TalentsFrame
    if not talents then return end
    attached = true
    Build(talents)
end

local function Schedule()
    Attach()
    if attached or not (C_Timer and C_Timer.After) then return end
    C_Timer.After(0, Attach)
    C_Timer.After(0.3, Attach)
end

local watched = false
local function WatchHost()
    if watched then return end
    local host = _G.PlayerSpellsFrame
    if not host then return end
    watched = true
    host:HookScript("OnShow", Schedule)
end

local hooked = {}
local function Hook(name)
    if hooked[name] or type(_G[name]) ~= "function" or type(hooksecurefunc) ~= "function" then return end
    local ok = pcall(hooksecurefunc, name, function()
        WatchHost()
        Schedule()
    end)
    if ok then hooked[name] = true end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function()
    Hook("ToggleTalentFrame")
    Hook("ToggleSpellBookFrame")
    WatchHost()
    Schedule()
end)
