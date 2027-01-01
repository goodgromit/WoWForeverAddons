-- 전문기술 창 레시피 목록의 각 줄 오른쪽에 숙련도 단계(주황 노랑 초록 회색)를 표시한다.
-- 주황·노랑·초록은 Data.lua 표, 회색은 게임 API(maxTrivialLevel)를 우선한다.
local _, ns = ...
local levels = ns.levels

local orange = DIFFICULT_DIFFICULTY_COLOR:GenerateHexColorMarkup()
local yellow = FAIR_DIFFICULTY_COLOR:GenerateHexColorMarkup()
local green = EASY_DIFFICULTY_COLOR:GenerateHexColorMarkup()
local gray = TRIVIAL_DIFFICULTY_COLOR:GenerateHexColorMarkup()
local FULL = orange .. "%s|r " .. yellow .. "%d|r " .. green .. "%d|r " .. gray .. "%d|r"
local GRAY_ONLY = gray .. "%d|r"

local TRIVIAL = Enum.TradeskillRelativeDifficulty.Trivial

-- 숙련도가 더 오르지 않는 레시피는 nil을 돌려준다.
local function LevelsText(info)
	if info.relativeDifficulty == TRIVIAL then return nil end

	local trivial = info.maxTrivialLevel
	if trivial and trivial <= 0 then trivial = nil end

	local v = levels[info.recipeID]
	if not v then
		return trivial and GRAY_ONLY:format(trivial)
	end

	-- 주황 + 노랑*2^10 + 초록*2^20 + 회색*2^30 으로 묶인 값을 푼다.
	local o = v % 1024; v = (v - o) / 1024
	local y = v % 1024; v = (v - y) / 1024
	local g = v % 1024
	return FULL:format(o > 0 and o or "?", y, g, trivial or (v - g) / 1024)
end

local function OnRowInitialized(_, row, node)
	local data = node.GetData and node:GetData()
	local info = data and data.recipeInfo
	local text = row.RecipeSkillLevelsText
	local s = info and LevelsText(Professions.GetHighestLearnedRecipe(info) or info)
	if not s then
		if text then text:Hide() end
		return
	end

	if not text then
		text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.RecipeSkillLevelsText = text
	end
	text:ClearAllPoints()
	local locked = row.LockedIcon:IsShown()
	if locked then
		text:SetPoint("RIGHT", row.LockedIcon, "LEFT", -2, 0)
	else
		text:SetPoint("RIGHT", -2, 0)
	end
	text:SetText(s)
	text:Show()

	-- 레시피 이름이 숫자와 겹치지 않게 Blizzard가 정한 너비를 다시 줄인다.
	local label = row.Label
	local width = row:GetWidth()
	local used = text:GetStringWidth() + 2 + (locked and row.LockedIcon:GetWidth() or 0)
		+ (row.Count:IsShown() and row.Count:GetStringWidth() or 0) + 10 + row.SkillUps:GetWidth()
	label:SetWidth(width)
	label:SetWidth(math.max(1, math.min(width - used, label:GetStringWidth())))
end

EventUtil.ContinueOnAddOnLoaded("Blizzard_Professions", function()
	ScrollUtil.AddInitializedFrameCallback(ProfessionsFrame.CraftingPage.RecipeList.ScrollBox, OnRowInitialized, ns)
end)
