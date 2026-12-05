local addonName = ...
local addon = CreateFrame("Frame")

-- Settings: only values changed from the defaults are saved in CastbarTimerCenterDB.
local defaults = {
    Player = true,
    Target = true,
    Focus = true,
}

local function GetSetting(key)
    local db = CastbarTimerCenterDB
    if type(db) == "table" and db[key] ~= nil then
        return db[key]
    end
    return defaults[key]
end

local function SetSetting(key, value)
    if type(CastbarTimerCenterDB) ~= "table" then
        CastbarTimerCenterDB = {}
    end
    if value == defaults[key] then
        value = nil
    end
    CastbarTimerCenterDB[key] = value
end

-- Format remaining cast time with one decimal place below 10 seconds.
local timerFormatter = C_StringUtil.CreateSecondsFormatter()
timerFormatter:SetMillisecondsThreshold(10)

-- Keep the original player timer; only center its text.
-- Blizzard never re-anchors CastTimeText, so it only changes when the setting does.
local playerOriginal

local function ApplyPlayerTimer()
    local bar = PlayerCastingBarFrame
    if not bar or not bar.CastTimeText then
        return
    end

    local timer = bar.CastTimeText
    if not playerOriginal then
        playerOriginal = { justify = timer:GetJustifyH() }
        for i = 1, timer:GetNumPoints() do
            playerOriginal[i] = { timer:GetPoint(i) }
        end
    end

    timer:ClearAllPoints()
    if GetSetting("Player") then
        timer:SetPoint("LEFT", bar, "LEFT", 0, 0)
        timer:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
        timer:SetJustifyH("CENTER")
    else
        for _, point in ipairs(playerOriginal) do
            timer:SetPoint(unpack(point))
        end
        timer:SetJustifyH(playerOriginal.justify)
    end
end

-- Target and focus each get a separate timer on their original cast bars.
local castBars = {
    { key = "Target", unit = "target", frameName = "TargetFrameSpellBar" },
    { key = "Focus", unit = "focus", frameName = "FocusFrameSpellBar" },
}

local function UpdateTimer(entry)
    local duration = GetSetting(entry.key)
        and (UnitCastingDuration(entry.unit) or UnitChannelDuration(entry.unit))
    if not duration then
        entry.timer:Hide()
        return
    end

    entry.timer:SetText(duration:FormatRemainingDuration(timerFormatter))
    entry.timer:Show()
end

local function CreateTimer(entry)
    local bar = _G[entry.frameName]
    if not bar or entry.timer then
        return
    end

    local timer = bar:CreateFontString(nil, "OVERLAY")
    local font = bar.Text and bar.Text:GetFontObject()
    timer:SetFontObject(font or GameFontHighlightSmall)
    -- Anchored to both edges so it follows the bar's width.
    timer:SetPoint("LEFT", bar, "LEFT", 0, 0)
    timer:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
    timer:SetJustifyH("CENTER")
    timer:Hide()

    entry.timer = timer

    -- The bar's OnUpdate only runs while it is shown, and the timer hides with it.
    bar:HookScript("OnUpdate", function()
        UpdateTimer(entry)
    end)
end

local function ApplyCastBars()
    for _, entry in ipairs(castBars) do
        if GetSetting(entry.key) then
            CreateTimer(entry)
        elseif entry.timer then
            entry.timer:Hide()
        end
    end
end

-- In-game settings: ESC > Options > AddOns > Castbar Timer Center (or /cbtc).
local function RegisterSettings()
    local category = Settings.RegisterVerticalLayoutCategory("Castbar Timer Center")

    local function AddCheckbox(key, name, tooltip, apply)
        local setting = Settings.RegisterProxySetting(category, "CASTBARTIMERCENTER_" .. key:upper(),
            Settings.VarType.Boolean, name, defaults[key],
            function() return GetSetting(key) end,
            function(value)
                SetSetting(key, value)
                apply()
            end)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    AddCheckbox("Player", "내 시전바 시간을 가운데에 표시",
        "끄면 시전 시간이 원래 자리(바 오른쪽 바깥)에 나옵니다. 시간 자체는 편집 모드의 '시전 시간 표시'가 켜져 있어야 보입니다.",
        ApplyPlayerTimer)
    AddCheckbox("Target", "대상 시전바에 남은 시간 표시", nil, ApplyCastBars)
    AddCheckbox("Focus", "주시 대상 시전바에 남은 시간 표시", nil, ApplyCastBars)

    Settings.RegisterAddOnCategory(category)

    SLASH_CASTBARTIMERCENTER1 = "/cbtc"
    SlashCmdList.CASTBARTIMERCENTER = function()
        Settings.OpenToCategory(category:GetID())
    end
end

EventUtil.ContinueOnAddOnLoaded(addonName, RegisterSettings)

addon:RegisterEvent("PLAYER_LOGIN")
addon:SetScript("OnEvent", function(self)
    ApplyPlayerTimer()
    ApplyCastBars()
    self:UnregisterAllEvents()
end)
