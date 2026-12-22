AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor

-- Applies the AI's "actions" (skill bar and champion bar changes) to the character.
-- Nothing here runs without the player confirming twice in the UI; this module only plans and applies.
local Applier = {}
ADDON.Applier = Applier

local function safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local result = { pcall(fn, ...) }
    if result[1] then return unpack(result, 2, table.maxn(result)) end
    return nil
end

local function clean(text)
    if text == nil or text == "" then return "" end
    return safe(zo_strformat, "<<1>>", text) or tostring(text)
end

local function norm(text) return zo_strlower(clean(text)) end

local function Hotbar(bar)
    return bar == "back" and HOTBAR_CATEGORY_BACKUP or HOTBAR_CATEGORY_PRIMARY
end

-- Champion bar: slots 1-4 Craft, 5-8 Warfare, 9-12 Fitness.
local function SlotDiscipline(slot)
    if slot <= 4 then return "CRAFT" end
    if slot <= 8 then return "COMBAT" end
    return "CONDITIONING"
end

-- Purchased, non-passive skill with this name (current morph) -> skillType, lineIndex, abilityIndex.
local function FindSkill(name)
    local wanted = norm(name)
    for skillType = 1, safe(GetNumSkillTypes) or 0 do
        for lineIndex = 1, safe(GetNumSkillLines, skillType) or 0 do
            for abilityIndex = 1, safe(GetNumSkillAbilities, skillType, lineIndex) or 0 do
                local abilityName, _, _, passive, _, purchased = safe(GetSkillAbilityInfo, skillType, lineIndex, abilityIndex)
                if purchased and not passive and norm(abilityName) == wanted then
                    return skillType, lineIndex, abilityIndex
                end
            end
        end
    end
    return nil
end

-- Champion star with this name -> championSkillId, disciplineType, unlocked.
local function FindStar(name)
    local wanted = norm(name)
    for discipline = 1, safe(GetNumChampionDisciplines) or 0 do
        for skillIndex = 1, safe(GetNumChampionDisciplineSkills, discipline) or 0 do
            local id = safe(GetChampionSkillId, discipline, skillIndex)
            if id and norm(safe(GetChampionSkillName, id)) == wanted then
                local points = safe(GetNumPointsSpentOnChampionSkill, id) or 0
                local unlocked = safe(WouldChampionSkillNodeBeUnlocked, id, points)
                return id, safe(GetChampionDisciplineType, safe(GetChampionDisciplineId, discipline)), unlocked ~= false
            end
        end
    end
    return nil
end

-- First champion bar slot (1 Craft, 5 Warfare, 9 Fitness) for the star with this name, or nil if unknown.
function Applier.StarSlotBase(name)
    local id, disciplineType = FindStar(name)
    if not id or disciplineType == nil then return nil end
    for base, key in pairs({ [1] = "CRAFT", [5] = "COMBAT", [9] = "CONDITIONING" }) do
        if disciplineType == _G["CHAMPION_DISCIPLINE_TYPE_" .. key] then return base end
    end
    return nil
end

local function DisciplineMatches(slot, disciplineType)
    local constant = _G["CHAMPION_DISCIPLINE_TYPE_" .. SlotDiscipline(slot)]
    return constant == nil or disciplineType == nil or disciplineType == constant
end

-- Describes every action: what is in the slot now, what it becomes, and whether it can be done.
-- status: "change" (will be applied), "same" (already in place) or "skip" (cannot be applied, see note).
function Applier.Plan(actions)
    local plan = {}
    for _, action in ipairs(type(actions) == "table" and actions or {}) do
        local entry = { type = action.type, bar = action.bar, slot = action.slot, name = action.name }
        if action.type == "slotSkill" and type(action.slot) == "number" and action.slot >= 3 and action.slot <= 8 then
            local hotbar = Hotbar(action.bar)
            entry.group = action.bar == "back" and "Back bar" or "Front bar"
            entry.from = clean(safe(GetSlotName, action.slot, hotbar))
            if norm(action.name) == norm(entry.from) then
                entry.status = "same"
            else
                entry.skillType, entry.lineIndex, entry.abilityIndex = FindSkill(action.name)
                entry.status = entry.skillType and "change" or "skip"
                if not entry.skillType then entry.note = "not purchased or not found" end
            end
        elseif action.type == "slotChampion" and type(action.slot) == "number" and action.slot >= 1 and action.slot <= 12 then
            entry.group = "Champion"
            entry.from = clean(safe(GetChampionSkillName, safe(GetSlotBoundId, action.slot, HOTBAR_CATEGORY_CHAMPION)))
            if norm(action.name) == norm(entry.from) then
                entry.status = "same"
            else
                local id, disciplineType, unlocked = FindStar(action.name)
                entry.starId = id
                if not id then
                    entry.status, entry.note = "skip", "star not found"
                elseif not DisciplineMatches(action.slot, disciplineType) then
                    entry.status, entry.note = "skip", "wrong tree for this slot"
                elseif not unlocked then
                    entry.status, entry.note = "skip", "not enough points in this star"
                else
                    entry.status = "change"
                end
            end
        else
            entry.status, entry.note = "skip", "unsupported change"
        end
        plan[#plan + 1] = entry
    end
    return plan
end

function Applier.Pending(plan)
    local list = {}
    for _, entry in ipairs(plan) do
        if entry.status == "change" then list[#list + 1] = entry end
    end
    return list
end

-- Returns nil when applying is allowed right now, otherwise a short reason.
function Applier.Blocker()
    if safe(IsUnitInCombat, "player") then return "You are in combat. Try again when it ends." end
    if safe(IsUnitDead, "player") then return "You are dead." end
    return nil
end

-- Applies every "change" entry. Returns { applied, failed, champion, undo }:
--   applied  skill slots confirmed to hold the new skill, failed  skill slots that did not take,
--   champion number of champion slots sent to the server, undo  the previous slots (for Applier.Undo).
function Applier.Apply(plan)
    local result = { applied = 0, failed = 0, champion = 0, undo = {} }
    local championSlots = {}

    for _, entry in ipairs(Applier.Pending(plan)) do
        if entry.type == "slotSkill" then
            local hotbar = Hotbar(entry.bar)
            local ok = pcall(SlotSkillAbilityInSlot, entry.skillType, entry.lineIndex, entry.abilityIndex, entry.slot, hotbar)
            if ok and norm(safe(GetSlotName, entry.slot, hotbar)) == norm(entry.name) then
                result.applied = result.applied + 1
                if entry.from ~= "" then
                    result.undo[#result.undo + 1] = { type = "slotSkill", bar = entry.bar, slot = entry.slot, name = entry.from }
                end
            else
                result.failed = result.failed + 1
            end
        else
            championSlots[#championSlots + 1] = entry
        end
    end

    if #championSlots > 0 then
        local ok = pcall(function()
            PrepareChampionPurchaseRequest(false)
            for _, entry in ipairs(championSlots) do AddHotbarSlotToChampionPurchaseRequest(entry.slot, entry.starId) end
            SendChampionPurchaseRequest()
        end)
        if ok then
            result.champion = #championSlots
            for _, entry in ipairs(championSlots) do
                if entry.from ~= "" then
                    result.undo[#result.undo + 1] = { type = "slotChampion", slot = entry.slot, name = entry.from }
                end
            end
        else
            result.failed = result.failed + #championSlots
        end
    end
    return result
end
