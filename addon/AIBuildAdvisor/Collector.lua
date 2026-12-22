AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor

local Collector = {}
ADDON.Collector = Collector

-- Every game API call is wrapped so that a renamed/removed function in a future
-- ESO update degrades the export instead of breaking the addon.
local function safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local result = { pcall(fn, ...) }
    if result[1] then
        return unpack(result, 2, table.maxn(result))
    end
    return nil
end

local function fmt(text)
    if text == nil or text == "" then return nil end
    return safe(zo_strformat, "<<1>>", text) or text
end

local function enumString(prefix, value)
    if value == nil then return nil end
    local text = safe(GetString, prefix, value)
    if text == nil or text == "" then return tostring(value) end
    return text
end

local EQUIP_SLOTS = {
    { key = "head",       slot = EQUIP_SLOT_HEAD },
    { key = "shoulders",  slot = EQUIP_SLOT_SHOULDERS },
    { key = "chest",      slot = EQUIP_SLOT_CHEST },
    { key = "hands",      slot = EQUIP_SLOT_HAND },
    { key = "waist",      slot = EQUIP_SLOT_WAIST },
    { key = "legs",       slot = EQUIP_SLOT_LEGS },
    { key = "feet",       slot = EQUIP_SLOT_FEET },
    { key = "neck",       slot = EQUIP_SLOT_NECK },
    { key = "ring1",      slot = EQUIP_SLOT_RING1 },
    { key = "ring2",      slot = EQUIP_SLOT_RING2 },
    { key = "mainHand",   slot = EQUIP_SLOT_MAIN_HAND },
    { key = "offHand",    slot = EQUIP_SLOT_OFF_HAND },
    { key = "backupMain", slot = EQUIP_SLOT_BACKUP_MAIN },
    { key = "backupOff",  slot = EQUIP_SLOT_BACKUP_OFF },
    { key = "poison",       slot = EQUIP_SLOT_POISON },
    { key = "backupPoison", slot = EQUIP_SLOT_BACKUP_POISON },
}

-- Body slots that carry a light/medium/heavy armor weight (jewelry and weapons do not).
local ARMOR_SLOT_KEYS = { head = true, shoulders = true, chest = true, hands = true, waist = true, legs = true, feet = true }

local STATS = {
    { key = "maxHealth",        stat = STAT_HEALTH_MAX },
    { key = "maxMagicka",       stat = STAT_MAGICKA_MAX },
    { key = "maxStamina",       stat = STAT_STAMINA_MAX },
    { key = "spellDamage",      stat = STAT_SPELL_POWER },
    { key = "weaponDamage",     stat = STAT_POWER },
    { key = "spellCritical",    stat = STAT_SPELL_CRITICAL },
    { key = "weaponCritical",   stat = STAT_CRITICAL_STRIKE },
    { key = "spellPenetration", stat = STAT_SPELL_PENETRATION },
    { key = "physPenetration",  stat = STAT_PHYSICAL_PENETRATION },
    { key = "magickaRecovery",  stat = STAT_MAGICKA_REGEN_COMBAT },
    { key = "staminaRecovery",  stat = STAT_STAMINA_REGEN_COMBAT },
    { key = "healthRecovery",   stat = STAT_HEALTH_REGEN_COMBAT },
    { key = "spellResistance",  stat = STAT_SPELL_RESIST },
    { key = "physResistance",   stat = STAT_PHYSICAL_RESIST },
    { key = "critResistance",   stat = STAT_CRITICAL_RESISTANCE },
}

local MAX_BUFFS = 40

function Collector.CollectCharacter(forUi)
    local classId = safe(GetUnitClassId, "player")
    return {
        name = fmt(safe(GetUnitName, "player")),
        class = fmt(safe(GetUnitClass, "player")),
        classIcon = forUi and classId and safe(GetClassIcon, classId) or nil,
        race = fmt(safe(GetUnitRace, "player")),
        alliance = fmt(safe(GetAllianceName, safe(GetUnitAlliance, "player"))),
        level = safe(GetUnitLevel, "player"),
        championPoints = safe(GetPlayerChampionPointsEarned) or safe(GetUnitChampionPoints, "player"),
        apiVersion = safe(GetAPIVersion),
        server = safe(GetWorldName),
    }
end

Collector.SLOT_LABELS = {
    head = "Head", shoulders = "Shoulders", chest = "Chest", hands = "Hands", waist = "Waist",
    legs = "Legs", feet = "Feet", neck = "Neck", ring1 = "Ring", ring2 = "Ring",
    mainHand = "Main hand", offHand = "Off hand", backupMain = "Backup main", backupOff = "Backup off",
    poison = "Poison", backupPoison = "Backup poison",
}

local function CollectItem(slotInfo, forUi)
    if slotInfo.slot == nil then return nil end
    local link = safe(GetItemLink, BAG_WORN, slotInfo.slot)
    if link == nil or link == "" then return nil end

    local qualityId = safe(GetItemLinkDisplayQuality, link)
    local item = {
        slot = slotInfo.key,
        name = fmt(safe(GetItemLinkName, link)),
        itemId = safe(GetItemLinkItemId, link),
        quality = enumString("SI_ITEMDISPLAYQUALITY", qualityId),
        requiredCP = safe(GetItemLinkRequiredChampionPoints, link),
    }
    if qualityId ~= nil and qualityId == ITEM_DISPLAY_QUALITY_MYTHIC_OVERRIDE then
        item.mythic = true
    end
    if forUi then
        item.link = link
        item.icon = safe(GetItemLinkIcon, link)
        item.qualityId = qualityId
    end

    local traitType, traitDescription = safe(GetItemLinkTraitInfo, link)
    if traitType and traitType ~= 0 then item.trait = enumString("SI_ITEMTRAITTYPE", traitType) end
    if forUi then item.traitDescription = fmt(traitDescription) end

    item.level = safe(GetItemLinkRequiredLevel, link)
    item.armorRating = safe(GetItemLinkArmorRating, link, false)
    item.weaponPower = safe(GetItemLinkWeaponPower, link)
    item.condition = safe(GetItemLinkCondition, link)
    if safe(IsItemLinkCrafted, link) == true then item.crafted = true end

    local armorType = safe(GetItemLinkArmorType, link)
    local weightId
    if armorType and armorType ~= ARMORTYPE_NONE then
        item.armorType = enumString("SI_ARMORTYPE", armorType)
        if ARMOR_SLOT_KEYS[slotInfo.key] then weightId = armorType end
    end

    local weaponType = safe(GetItemLinkWeaponType, link)
    if weaponType and weaponType ~= WEAPONTYPE_NONE then
        item.weaponType = enumString("SI_WEAPONTYPE", weaponType)
    end

    local _, enchantHeader, enchantDescription = safe(GetItemLinkEnchantInfo, link)
    item.enchant = fmt(enchantHeader)
    item.enchantDescription = fmt(enchantDescription)
    item.enchantCharges = safe(GetItemLinkNumEnchantCharges, link)
    item.enchantMaxCharges = safe(GetItemLinkMaxEnchantCharges, link)

    local hasSet, setName, numBonuses, numNormalEquipped, maxEquipped, setId, numPerfectedEquipped = safe(GetItemLinkSetInfo, link, true)
    if hasSet then
        item.set = fmt(setName)
        item.setId = setId
        item.setEquipped = (numNormalEquipped or 0) + (numPerfectedEquipped or 0)
        item.setMax = maxEquipped
    end

    return item, weightId, link, numBonuses
end

-- Bonus lines of a set as { { required, text }, ... }, read from one of its equipped items.
local function CollectSetBonuses(link, numBonuses)
    local bonuses = {}
    if type(numBonuses) ~= "number" then return bonuses end
    for index = 1, numBonuses do
        local required, text = safe(GetItemLinkSetBonusInfo, link, true, index)
        if text and text ~= "" then
            bonuses[#bonuses + 1] = { required = required, text = fmt(text) }
        end
    end
    return bonuses
end

-- Counts of light/medium/heavy pieces among the seven armor slots.
local function NewWeightCounts()
    return { light = 0, medium = 0, heavy = 0 }
end

local function CountWeight(counts, weightId)
    if weightId == nil then return end
    if ARMORTYPE_LIGHT ~= nil and weightId == ARMORTYPE_LIGHT then counts.light = counts.light + 1
    elseif ARMORTYPE_MEDIUM ~= nil and weightId == ARMORTYPE_MEDIUM then counts.medium = counts.medium + 1
    elseif ARMORTYPE_HEAVY ~= nil and weightId == ARMORTYPE_HEAVY then counts.heavy = counts.heavy + 1
    end
end

function Collector.CollectGear(forUi)
    local gear, sets, weights = {}, {}, NewWeightCounts()
    for _, slotInfo in ipairs(EQUIP_SLOTS) do
        local item, weightId, link, numBonuses = CollectItem(slotInfo, forUi)
        if item then
            gear[#gear + 1] = item
            CountWeight(weights, weightId)
            if item.set and not sets[item.set] then
                sets[item.set] = { equipped = item.setEquipped, max = item.setMax, bonuses = CollectSetBonuses(link, numBonuses) }
            end
        end
    end
    local setList = {}
    for name, info in pairs(sets) do
        setList[#setList + 1] = { name = name, equipped = info.equipped, max = info.max, bonuses = info.bonuses }
    end
    table.sort(setList, function(a, b) return a.name < b.name end)
    return gear, setList, weights
end

local function CollectBar(hotbarCategory, forUi)
    local bar = {}
    if hotbarCategory == nil then return bar end
    -- Slots 3-7 are the five normal abilities, slot 8 is the ultimate.
    for slotIndex = 3, 8 do
        local id = safe(GetSlotBoundId, slotIndex, hotbarCategory)
        if id and id ~= 0 then
            -- Scribed skills are bound by crafted-ability id; resolve the real ability id.
            if ACTION_TYPE_CRAFTED_ABILITY ~= nil and safe(GetSlotType, slotIndex, hotbarCategory) == ACTION_TYPE_CRAFTED_ABILITY then
                id = safe(GetAbilityIdForCraftedAbilityId, id) or id
            end
            local name = safe(GetSlotName, slotIndex, hotbarCategory)
            if name == nil or name == "" then name = safe(GetAbilityName, id) end
            local entry = {
                slot = slotIndex,
                id = id,
                name = fmt(name),
                ultimate = slotIndex == 8,
            }
            if forUi then
                entry.icon = safe(GetSlotTexture, slotIndex, hotbarCategory) or safe(GetAbilityIcon, id)
            end
            bar[#bar + 1] = entry
        end
    end
    return bar
end

function Collector.CollectSkillBars(forUi)
    return {
        front = CollectBar(HOTBAR_CATEGORY_PRIMARY, forUi),
        back = CollectBar(HOTBAR_CATEGORY_BACKUP, forUi),
    }
end

-- Purchased passives grouped by skill line. Also reveals subclass skill lines.
function Collector.CollectSkillLines()
    local lines = {}
    local playerClassId = safe(GetUnitClassId, "player")
    local numTypes = safe(GetNumSkillTypes) or 0
    for skillType = 1, numTypes do
        local numLines = safe(GetNumSkillLines, skillType) or 0
        for lineIndex = 1, numLines do
            local lineName, lineRank = safe(GetSkillLineInfo, skillType, lineIndex)
            local passives, purchasedActives = {}, 0
            local numAbilities = safe(GetNumSkillAbilities, skillType, lineIndex) or 0
            for abilityIndex = 1, numAbilities do
                local name, _, _, passive, _, purchased, _, rank = safe(GetSkillAbilityInfo, skillType, lineIndex, abilityIndex)
                if purchased then
                    if passive then
                        passives[#passives + 1] = { name = fmt(name), rank = rank }
                    else
                        purchasedActives = purchasedActives + 1
                    end
                end
            end
            if #passives > 0 or purchasedActives > 0 then
                local line = {
                    skillType = enumString("SI_SKILLTYPE", skillType),
                    name = fmt(lineName),
                    rank = lineRank,
                    passives = passives,
                    purchasedActives = purchasedActives,
                }
                -- Class lines of another class are subclass lines. The class-id lookup is optional (unverified on live).
                if skillType == SKILL_TYPE_CLASS then
                    local lineClassId = safe(GetSkillLineClassId, skillType, lineIndex)
                    if type(lineClassId) == "number" and type(playerClassId) == "number" then
                        line.subclass = lineClassId ~= playerClassId
                    end
                end
                lines[#lines + 1] = line
            end
        end
    end
    return lines
end

function Collector.CollectChampion()
    local slotted = {}
    if HOTBAR_CATEGORY_CHAMPION ~= nil then
        for slotIndex = 1, 12 do
            local id = safe(GetSlotBoundId, slotIndex, HOTBAR_CATEGORY_CHAMPION)
            if id and id ~= 0 then
                slotted[#slotted + 1] = {
                    slot = slotIndex,
                    id = id,
                    name = fmt(safe(GetChampionSkillName, id)),
                    -- Champion bar: slots 1-4 Craft, 5-8 Warfare, 9-12 Fitness.
                    discipline = slotIndex <= 4 and "Craft" or (slotIndex <= 8 and "Warfare" or "Fitness"),
                    points = safe(GetNumPointsSpentOnChampionSkill, id),
                }
            end
        end
    end
    return {
        total = safe(GetPlayerChampionPointsEarned),
        slotted = slotted,
    }
end

function Collector.CollectAttributes()
    return {
        health = safe(GetAttributeSpentPoints, ATTRIBUTE_HEALTH),
        magicka = safe(GetAttributeSpentPoints, ATTRIBUTE_MAGICKA),
        stamina = safe(GetAttributeSpentPoints, ATTRIBUTE_STAMINA),
        unspent = safe(GetAttributeUnspentPoints),
    }
end

function Collector.CollectStats()
    local stats = {}
    for _, entry in ipairs(STATS) do
        if entry.stat ~= nil then
            stats[entry.key] = safe(GetPlayerStat, entry.stat)
        end
    end
    return stats
end

-- Mundus stones have no dedicated API: they are permanent buffs whose icon (or English name) says "mundus"/"Boon".
local function IsMundusBuff(name, icon, permanent)
    if not permanent then return false end
    if type(icon) == "string" and icon:lower():find("mundus", 1, true) then return true end
    return type(name) == "string" and name:find("^Boon:") ~= nil
end

local MIN_FOOD_SECONDS = 600

-- Long-duration buffs include mundus stone, food/drink and passive effects.
function Collector.CollectBuffs()
    local buffs = {}
    local count = safe(GetNumBuffs, "player") or 0
    for i = 1, count do
        if #buffs >= MAX_BUFFS then break end
        local name, timeStarted, timeEnding, _, _, icon, _, _, _, _, abilityId = safe(GetUnitBuffInfo, "player", i)
        if name and name ~= "" then
            local permanent = timeStarted == timeEnding
            local remaining = (not permanent and timeEnding) and math.max(0, timeEnding - GetFrameTimeSeconds()) or nil
            local kind
            if IsMundusBuff(name, icon, permanent) then
                kind = "mundus"
            elseif not permanent and timeStarted and timeEnding and (timeEnding - timeStarted) >= MIN_FOOD_SECONDS then
                kind = "food"
            end
            buffs[#buffs + 1] = {
                name = fmt(name),
                abilityId = abilityId,
                permanent = permanent,
                remainingSeconds = remaining and math.floor(remaining) or nil,
                kind = kind,
            }
        end
    end
    return buffs
end

-- Summary of what the player prepared before the fight: mundus, food/drink and quickslotted potion.
function Collector.CollectConsumables(buffs)
    local consumables = {}
    for _, buff in ipairs(buffs or {}) do
        if buff.kind == "mundus" and not consumables.mundus then
            consumables.mundus = buff.name
        elseif buff.kind == "food" and not consumables.food then
            consumables.food = buff.name
        end
    end

    local slot = safe(GetCurrentQuickslot)
    if slot and HOTBAR_CATEGORY_QUICKSLOT_WHEEL ~= nil then
        local link = safe(GetSlotItemLink, slot, HOTBAR_CATEGORY_QUICKSLOT_WHEEL)
        if link and link ~= "" then
            local itemType = safe(GetItemLinkItemType, link)
            local name = fmt(safe(GetItemLinkName, link))
            if itemType ~= nil and itemType == ITEMTYPE_POTION then
                consumables.potion = name
            else
                consumables.quickslot = name
            end
        end
    end
    return consumables
end

-- Active companion (and its name) if any.
function Collector.CollectCompanion()
    if safe(HasActiveCompanion) ~= true then return nil end
    return { active = true, name = fmt(safe(GetCompanionName, safe(GetActiveCompanionDefId))) }
end

-- Client language code ("en", "de", "fr", ...), used for localization and to ask the AI to answer in it.
function Collector.GetLanguage()
    local language = safe(GetCVar, "language.2")
    if type(language) ~= "string" or language == "" then return "en" end
    return language:lower()
end

function Collector.NewRequestId()
    return string.format("%d-%04d", GetTimeStamp(), math.random(0, 9999))
end

function Collector.Collect(preferences)
    local gear, sets, armorWeights = Collector.CollectGear()
    local prefs = preferences or {}
    local buffs = Collector.CollectBuffs()
    return {
        schemaVersion = 1,
        id = Collector.NewRequestId(),
        createdAt = GetTimeStamp(),
        addonVersion = ADDON.version,
        language = Collector.GetLanguage(),
        preferences = {
            goal = prefs.goal,
            content = prefs.content,
            changeLevel = prefs.changeLevel,
            focus = prefs.focus or "all",
        },
        character = Collector.CollectCharacter(),
        companion = Collector.CollectCompanion(),
        gear = gear,
        armorWeights = armorWeights,
        sets = sets,
        skillBars = Collector.CollectSkillBars(),
        skillLines = Collector.CollectSkillLines(),
        champion = Collector.CollectChampion(),
        attributes = Collector.CollectAttributes(),
        stats = Collector.CollectStats(),
        buffs = buffs,
        consumables = Collector.CollectConsumables(buffs),
    }
end
