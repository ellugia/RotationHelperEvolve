local _, ns = ...

local attached = false
local talentsFrame
local barFrame
local slotHost
local nextIcon
local nextLabel
local applyBtn
local previewBtn
local glowFrame
local buttonHooked = false

local ICON_FRAME = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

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

local function MakeBtn(parent, label, width, height, click)
    if ns.UINativeButton then
        return ns.UINativeButton(parent, label, width, height, click)
    end
    local btn = ns.UIButton(parent, label, width, click)
    if height and btn and btn.SetHeight then btn:SetHeight(height) end
    return btn
end

local function RaiseAbove(widget, target, delta)
    if not widget or not target or not target.GetFrameLevel or not widget.SetFrameLevel then return end
    local ok, level = pcall(target.GetFrameLevel, target)
    if not ok or type(level) ~= "number" then return end
    local added, nextLevel = pcall(function() return level + (delta or 15) end)
    if added and type(nextLevel) == "number" then
        pcall(widget.SetFrameLevel, widget, nextLevel)
    end
end

local function SetGlowActive(glow, active, btnSize)
    if not glow then return end
    if not active then
        if glow.proc then
            if glow.proc.ProcStartAnim and glow.proc.ProcStartAnim.Stop then pcall(glow.proc.ProcStartAnim.Stop, glow.proc.ProcStartAnim) end
            if glow.proc.ProcLoop and glow.proc.ProcLoop.Stop then pcall(glow.proc.ProcLoop.Stop, glow.proc.ProcLoop) end
            glow.proc:Hide()
        end
        if glow.fallback then glow.fallback:Hide() end
        glow:Hide()
        return
    end
    local size = math.max(tonumber(btnSize) or 36, 32)
    if glow.proc and glow.proc.ProcLoop and glow.proc.ProcLoop.Play then
        glow.proc:SetSize(size * 1.65, size * 1.65)
        if glow.proc.ProcLoopFlipbook then
            if glow.proc.ProcLoopFlipbook.SetDesaturated then pcall(glow.proc.ProcLoopFlipbook.SetDesaturated, glow.proc.ProcLoopFlipbook, true) end
            if glow.proc.ProcLoopFlipbook.SetVertexColor then pcall(glow.proc.ProcLoopFlipbook.SetVertexColor, glow.proc.ProcLoopFlipbook, 1, 0.85, 0.2) end
        end
        glow.proc:Show()
        pcall(glow.proc.ProcLoop.Play, glow.proc.ProcLoop)
        if glow.fallback then glow.fallback:Hide() end
    elseif glow.fallback then
        glow.fallback:SetSize(size * 1.65, size * 1.65)
        glow.fallback:Show()
    end
    glow:Show()
end

local function UpdateGlow(talents, info)
    if not glowFrame then return end
    if not talents or not info or not info.nodeId or type(talents.EnumerateAllTalentButtons) ~= "function" then
        SetGlowActive(glowFrame, false)
        return
    end
    if talents.IsShown and not talents:IsShown() then
        SetGlowActive(glowFrame, false)
        return
    end
    local matchBtn
    local enumOk = pcall(function()
        for btn in talents:EnumerateAllTalentButtons() do
            local idOk, nid = pcall(function()
                return (btn.GetNodeID and btn:GetNodeID()) or btn.nodeID
            end)
            if idOk and nid == info.nodeId then
                local sOk, isShown = pcall(btn.IsShown, btn)
                if sOk and isShown then
                    matchBtn = btn
                    return
                end
            end
        end
    end)
    if not enumOk or not matchBtn then
        SetGlowActive(glowFrame, false)
        return
    end
    glowFrame:ClearAllPoints()
    glowFrame:SetPoint("TOPLEFT", matchBtn, "TOPLEFT", -2, 2)
    glowFrame:SetPoint("BOTTOMRIGHT", matchBtn, "BOTTOMRIGHT", 2, -2)
    RaiseAbove(glowFrame, matchBtn, 15)
    local wOk, bw = pcall(function() return matchBtn.GetWidth and matchBtn:GetWidth() end)
    SetGlowActive(glowFrame, true, wOk and bw or 36)
end

local function NextPlanRecommendation()
    if ns.Setting and ns.Setting("talentHelper") == false then return nil, 0 end
    local plan = DefaultPlan()
    if not plan then return nil, 0 end
    local unspent = ns.UnspentTalentPoints and ns.UnspentTalentPoints() or 0
    if unspent <= 0 or not ns.NextPlanTalent then return nil, unspent end
    return ns.NextPlanTalent(plan), unspent
end

function ns.RefreshTalentWindow()
    local info, unspent = NextPlanRecommendation()
    if barFrame then
        if info then
            if nextIcon and nextIcon.SetTexture then
                nextIcon:SetTexture(info.icon or FALLBACK_ICON)
            end
            local pts = (unspent and unspent > 1) and (" |cff88d89e+" .. tostring(unspent) .. "|r") or ""
            local text = "|cffffd140Next:|r |cffffffff" .. tostring(info.name)
                .. "|r |cffc8b578(" .. tostring(info.nextRank) .. "/" .. tostring(info.target) .. ")|r" .. pts
            if nextLabel then
                nextLabel:SetText(text)
                local rawW = nextLabel.GetStringWidth and nextLabel:GetStringWidth() or 150
                local textW = math.min(200, math.max(96, rawW + 6))
                nextLabel:SetWidth(textW)
                -- div(1) + gap(10) + icon(20) + gap(6) + textW + gap(8) + apply(62) + gap(4) + preview(68) + gap(8) + div(1)
                barFrame:SetSize(188 + textW, 24)
            end
            barFrame:Show()
        else
            barFrame:Hide()
        end
    end
    UpdateGlow(talentsFrame, info)
end

local function Place(talents, bar)
    bar:ClearAllPoints()
    local apply = talents.ApplyButton
    local reset = talents.ResetButton
    if apply and slotHost then
        slotHost:ClearAllPoints()
        slotHost:SetPoint("LEFT", talents, "LEFT", 16, 0)
        slotHost:SetPoint("RIGHT", apply, "LEFT", -12, 0)
        slotHost:SetPoint("TOP", apply, "TOP", 0, 0)
        slotHost:SetPoint("BOTTOM", apply, "BOTTOM", 0, 0)
        bar:SetPoint("CENTER", slotHost, "CENTER", 0, 0)
    elseif apply then
        bar:SetPoint("RIGHT", apply, "LEFT", -12, 0)
    elseif reset then
        bar:SetPoint("LEFT", reset, "RIGHT", 12, 0)
    else
        bar:SetPoint("BOTTOMLEFT", talents, "BOTTOMLEFT", 24, 16)
    end
end

local function Build(talents)
    talentsFrame = talents
    slotHost = CreateFrame("Frame", nil, talents)
    slotHost:EnableMouse(false)
    local bar = CreateFrame("Frame", "RotationHelperEvolveTalentButtons", talents)
    bar:SetSize(318, 24)
    RaiseAbove(bar, talents, 20)
    bar:EnableMouse(true)

    local leftDiv
    if bar.CreateTexture then
        leftDiv = bar:CreateTexture(nil, "ARTWORK")
        if leftDiv then
            leftDiv:SetSize(1, 18)
            leftDiv:SetPoint("LEFT", bar, "LEFT", 0, 0)
            if leftDiv.SetColorTexture then leftDiv:SetColorTexture(1, 0.82, 0.35, 0.28) end
        end
    end

    local iconBox = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    iconBox:SetSize(20, 20)
    if leftDiv then
        iconBox:SetPoint("LEFT", leftDiv, "RIGHT", 10, 0)
    else
        iconBox:SetPoint("LEFT", bar, "LEFT", 0, 0)
    end
    if iconBox.SetBackdrop then
        iconBox:SetBackdrop(ICON_FRAME)
        iconBox:SetBackdropColor(0.05, 0.04, 0.03, 0.9)
        iconBox:SetBackdropBorderColor(0.8, 0.63, 0.25, 0.9)
    end
    if iconBox.CreateTexture then
        nextIcon = iconBox:CreateTexture(nil, "ARTWORK")
        if nextIcon then
            nextIcon:SetPoint("TOPLEFT", 1, -1)
            nextIcon:SetPoint("BOTTOMRIGHT", -1, 1)
            if nextIcon.SetTexCoord then nextIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
            if nextIcon.SetTexture then nextIcon:SetTexture(FALLBACK_ICON) end
        end
    end

    nextLabel = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nextLabel:SetPoint("LEFT", iconBox, "RIGHT", 6, 0)
    nextLabel:SetWidth(150)
    nextLabel:SetJustifyH("LEFT")
    if nextLabel.SetWordWrap then nextLabel:SetWordWrap(false) end

    applyBtn = MakeBtn(bar, "Apply", 62, 22, ApplyDefault)
    applyBtn:SetPoint("LEFT", nextLabel, "RIGHT", 8, 0)
    previewBtn = MakeBtn(bar, "Preview", 68, 22, PreviewDefault)
    previewBtn:SetPoint("LEFT", applyBtn, "RIGHT", 4, 0)

    if bar.CreateTexture then
        local rightDiv = bar:CreateTexture(nil, "ARTWORK")
        if rightDiv then
            rightDiv:SetSize(1, 18)
            rightDiv:SetPoint("LEFT", previewBtn, "RIGHT", 8, 0)
            if rightDiv.SetColorTexture then rightDiv:SetColorTexture(1, 0.82, 0.35, 0.28) end
        end
    end

    local glow = CreateFrame("Frame", "RotationHelperEvolveNextTalentGlow", talents)
    glow:EnableMouse(false)
    local pOk, proc = pcall(CreateFrame, "Frame", nil, glow, "ActionButtonSpellAlertTemplate")
    if pOk and type(proc) == "table" and proc.ProcLoop then
        proc:SetPoint("CENTER", glow, "CENTER", 0, 0)
        proc:SetSize(60, 60)
        proc:EnableMouse(false)
        proc:Hide()
        glow.proc = proc
    else
        if pOk and type(proc) == "table" and proc.Hide then proc:Hide() end
        if glow.CreateTexture then
            local fb = glow:CreateTexture(nil, "OVERLAY")
            if fb then
                fb:SetPoint("CENTER", glow, "CENTER", 0, 0)
                fb:SetSize(60, 60)
                if fb.SetTexture then fb:SetTexture("Interface\\Buttons\\UI-ActionButton-Border") end
                if fb.SetBlendMode then fb:SetBlendMode("ADD") end
                if fb.SetVertexColor then fb:SetVertexColor(1, 0.85, 0.2, 0.9) end
                fb:Hide()
                glow.fallback = fb
            end
        end
    end
    glow:Hide()
    glowFrame = glow

    barFrame = bar
    Place(talents, bar)
    talents:HookScript("OnShow", function()
        Place(talents, bar)
        ns.RefreshTalentWindow()
    end)
    if not buttonHooked and type(talents.UpdateAllButtons) == "function" and type(hooksecurefunc) == "function" then
        buttonHooked = true
        hooksecurefunc(talents, "UpdateAllButtons", function()
            ns.RefreshTalentWindow()
        end)
    end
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

local function ScheduleAttach()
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
    host:HookScript("OnShow", ScheduleAttach)
end

local hooked = {}
local function Hook(name)
    if hooked[name] or type(_G[name]) ~= "function" or type(hooksecurefunc) ~= "function" then return end
    local ok = pcall(hooksecurefunc, name, function()
        WatchHost()
        ScheduleAttach()
    end)
    if ok then hooked[name] = true end
end

local function AnnounceLevelUp()
    local info = NextPlanRecommendation()
    if not info then return end
    ns.Print("Level up! Next planned talent: " .. tostring(info.name)
        .. " (" .. tostring(info.nextRank) .. "/" .. tostring(info.target) .. ") - press N to spend.")
    ns.RefreshTalentWindow()
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_TALENT_UPDATE")
loader:RegisterEvent("TRAIT_CONFIG_UPDATED")
loader:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
loader:RegisterEvent("PLAYER_LEVEL_UP")
loader:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LEVEL_UP" then
        if C_Timer and C_Timer.After then
            C_Timer.After(0.6, AnnounceLevelUp)
        else
            AnnounceLevelUp()
        end
        return
    end
    if event == "PLAYER_TALENT_UPDATE" or event == "TRAIT_CONFIG_UPDATED" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
        if C_Timer and C_Timer.After then
            C_Timer.After(0.15, ns.RefreshTalentWindow)
        else
            ns.RefreshTalentWindow()
        end
        return
    end
    Hook("ToggleTalentFrame")
    Hook("ToggleSpellBookFrame")
    WatchHost()
    ScheduleAttach()
end)
