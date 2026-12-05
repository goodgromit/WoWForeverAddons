local addon = CreateFrame("Frame")

-- Format remaining cast time with one decimal place below 10 seconds.
local timerFormatter = C_StringUtil.CreateSecondsFormatter()
timerFormatter:SetMillisecondsThreshold(10)

-- Keep the original player timer; only center its text.
local function CenterPlayerTimer()
    local bar = PlayerCastingBarFrame
    if not bar or not bar.CastTimeText then
        return
    end

    local timer = bar.CastTimeText
    timer:ClearAllPoints()
    timer:SetPoint("CENTER", bar, "CENTER", 0, 0)
    timer:SetWidth(bar:GetWidth())
    timer:SetJustifyH("CENTER")
end

-- Target and focus each get a separate timer on their original cast bars.
local castBars = {
    { unit = "target", frameName = "TargetFrameSpellBar" },
    { unit = "focus", frameName = "FocusFrameSpellBar" },
}

local function CreateTimer(entry)
    local bar = _G[entry.frameName]
    if not bar or entry.timer then
        return
    end

    local nameText = select(8, bar:GetRegions())
    local timer = bar:CreateFontString(nil, "OVERLAY")

    if nameText and nameText:GetObjectType() == "FontString"
        and nameText:GetFontObject() then
        timer:SetFontObject(nameText:GetFontObject())
    else
        timer:SetFontObject(GameFontHighlightSmall)
    end

    timer:SetPoint("CENTER", bar, "CENTER", 0, 0)
    timer:SetJustifyH("CENTER")
    timer:SetWidth(bar:GetWidth())
    timer:Hide()

    entry.bar = bar
    entry.timer = timer
end

local function UpdateTimer(entry)
    local bar, timer = entry.bar, entry.timer
    if not bar or not timer then
        return
    end

    if not bar:IsShown() then
        timer:Hide()
        return
    end

    local duration = UnitCastingDuration(entry.unit)
    if not duration then
        duration = UnitChannelDuration(entry.unit)
    end

    if not duration then
        timer:Hide()
        return
    end

    timer:SetText(duration:FormatRemainingDuration(timerFormatter))
    timer:Show()
end

addon:RegisterEvent("PLAYER_LOGIN")
addon:RegisterEvent("PLAYER_ENTERING_WORLD")

addon:SetScript("OnEvent", function()
    CenterPlayerTimer()
    for _, entry in ipairs(castBars) do
        CreateTimer(entry)
    end
end)

addon:SetScript("OnUpdate", function()
    CenterPlayerTimer()
    for _, entry in ipairs(castBars) do
        if not entry.timer then
            CreateTimer(entry)
        end
        UpdateTimer(entry)
    end
end)
