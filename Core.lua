-- Squared Away: core
-- Icons that are always shown out of combat:
--   food   Well Fed, with countdown
--   kits   armor kits on chest, legs, hands, feet (and whether a better one fits)
--   boost  agility elixir or scroll, with countdown
--   pet    hunter pet summoned, alive and happy
-- Green check = done, yellow question mark = could be better, red cross = missing.
-- Hover an icon for the suggestion that fits your level. Hidden in combat.
-- Never buys or uses anything.

local ADDON, ns = ...
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })

-- NexusDB (data from ForeverDB, see Nexus.lua) says what each known item is.
-- Build the per-kind ID lists from it.
ns.ITEMS = ns.ITEMS or {}
local SEED_KEY = { food = "SEED_FOOD", kit = "SEED_KITS", boost = "SEED_BOOSTS", scroll = "SEED_SCROLLS" }
for _, key in pairs(SEED_KEY) do ns[key] = {} end
ns.KIT_MIN_ILVL = {}
for _, st in ipairs(ns.SCROLL_STATS) do st.label = L[st.label] end
for id, info in pairs(ns.ITEMS) do
    local key = SEED_KEY[info.kind]
    if key then table.insert(ns[key], id) end
    if info.minIlvl and info.minIlvl > 0 then ns.KIT_MIN_ILVL[id] = info.minIlvl end
end
local CREDIT = L["Data from ForeverDB.net (https://foreverdb.net)"]

local PREFIX = "|cff7fd4ffSquared Away|r: "
local ICON_SIZE = 36
local GAP = 6

local GetItemInfoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemIconFn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
local GetItemCountFn = (C_Item and C_Item.GetItemCount) or GetItemCount
local GetItemSpellFn = (C_Item and C_Item.GetItemSpell) or GetItemSpell
local GetItemInfoInstantFn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local RequestLoad = C_Item and C_Item.RequestLoadItemDataByID

local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local WARN  = "Interface\\RaidFrame\\ReadyCheck-Waiting"
local CROSS = "Interface\\RaidFrame\\ReadyCheck-NotReady"

local db
local disabled = false -- true on non-hunters: the addon stays off
local pending = {}
local QueueUpdate -- set further down
local MinimapIcon -- set with the minimap button
local isHunter = false

-----------------------------------------------------------------------------
-- Saved data (Andreas, 3 Dec 2026): settings per character, learned game data
-- for the whole account. 1 Jan 2027: the last switches too (minimap button, metres, liquid in the action bars).
--   SquaredAwayDB      (account):   items, learned buff data
--   SquaredAwayCharDB  (character): everything else, see the lists below
-- ns.Geteilt(konto, char, gemeinsam) gives one table that sends the keys in
-- "gemeinsam" to the account table and every other key to the character table,
-- so the rest of the code can keep writing db.something.
-----------------------------------------------------------------------------
function ns.Kopie(t)
    if type(t) ~= "table" then return t end
    local n = {}
    for k, v in pairs(t) do n[k] = ns.Kopie(v) end
    return n
end
function ns.Geteilt(konto, char, gemeinsam)
    return setmetatable({}, {
        __index = function(_, k) if gemeinsam[k] then return konto[k] end return char[k] end,
        __newindex = function(_, k, v) if gemeinsam[k] then konto[k] = v else char[k] = v end end,
    })
end
-- Class rules for the shopping list (Andreas, 3 Dec 2026): the same as the
-- arcs. Arc.lua exports ns.ArcWerte (the class stats), ns.ArcEssenWert (food
-- value with the class weights) and ns.ArcSymbolAn (icon switches).
ns.CASTER_KLASSEN = { MAGE = true, PRIEST = true, WARLOCK = true }
function ns.IstCaster() return ns.CASTER_KLASSEN[select(2, UnitClass("player"))] or false end
-- does this class want a stat (stamina, strength, agility, intellect, spirit, armor)?
function ns.KlasseWill(stat)
    if ns.ArcWerte then return ns.ArcWerte[stat] or false end
    return stat ~= "spirit" -- before Arc.lua loaded: the old hunter set
end

-- the data of Core.lua (shopping list, hunter settings)
function ns.KontoUndChar()
    if ns.kcDB then return ns.kcDB end
    SquaredAwayDB = SquaredAwayDB or {}
    SquaredAwayCharDB = SquaredAwayCharDB or {}
    local K, C = SquaredAwayDB, SquaredAwayCharDB
    C.core = C.core or {}
    if not C.coreV then
        -- first login after the change: start with the old shared settings
        for _, k in ipairs({ "ammoStacks", "shopTargets", "pos", "locked", "barHidden", "iconScale", "shopAutoAus", "hidden" }) do
            if C.core[k] == nil then C.core[k] = ns.Kopie(K[k]) end
        end
        -- the old single shopping list belongs to the character that made it
        if type(K.shopList) == "table" and K.shopList.char == UnitName("player") then
            C.core.shopList = ns.Kopie(K.shopList)
        end
        C.coreV = 1
    end
    if C.coreV < 2 then
        for _, k in ipairs({ "minimapHidden", "minimapAngle", "units", "leisteFluessigAus" }) do
            if C.core[k] == nil then C.core[k] = K[k] end
        end
        C.coreV = 2
    end
    ns.kcDB = ns.Geteilt(K, C.core, { items = true, dataVersion = true, stoneDefault = true, arc = true })
    return ns.kcDB
end

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
end

-- Spell name in the client language.
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

----------------------------------------------------------------------
-- Tooltip scanning
----------------------------------------------------------------------

local scanTip = CreateFrame("GameTooltip", "SquaredAwayScanTip", nil, "GameTooltipTemplate")

local function ReadScanTip()
    local n = scanTip:NumLines()
    if not n or n == 0 then return nil end
    local parts = {}
    for i = 1, n do
        local line = _G["SquaredAwayScanTipTextLeft" .. i]
        local text = line and line:GetText()
        if text then parts[#parts + 1] = text end
    end
    scanTip:Hide()
    return table.concat(parts, "\n"):lower()
end

local function TooltipText(id)
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    scanTip:SetHyperlink("item:" .. id)
    return ReadScanTip()
end

local function SlotTooltipText(slot)
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    scanTip:SetInventoryItem("player", slot)
    return ReadScanTip()
end

----------------------------------------------------------------------
-- Buffs
----------------------------------------------------------------------

-- Calls fn(name, icon, spellId) for each buff; stops and returns
-- true, expirationTime, name when fn returns true.
-- On the modern engine buffs can be secret (mostly in combat). Reading them
-- then raises an error, so this checks first, catches the error if it still
-- happens and returns false, nil, nil, true ("can't tell right now").
local function FindBuff(fn)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        if C_Secrets and C_Secrets.ShouldAurasBeSecret then
            local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
            if ok and secret then return false, nil, nil, true end
        end
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok then return false, nil, nil, true end
            if not aura then break end
            if issecretvalue and (issecretvalue(aura.name) or issecretvalue(aura.icon)
                or issecretvalue(aura.spellId) or issecretvalue(aura.expirationTime)) then
                return false, nil, nil, true
            end
            if fn(aura.name, aura.icon, aura.spellId) then return true, aura.expirationTime, aura.name end
        end
    else
        for i = 1, 40 do
            local name, icon, _, _, _, expirationTime, _, _, _, spellId = UnitBuff("player", i)
            if not name then break end
            if fn(name, icon, spellId) then return true, expirationTime, name end
        end
    end
    return false
end

local function IsWellFed()
    if not ns.wellFedLocal then
        ns.wellFedLocal = true
        for _, id in ipairs(ns.WELL_FED_SPELLS or {}) do
            local n = SpellName(id)
            if n then ns.WELL_FED_NAMES[n] = true end
        end
    end
    return FindBuff(function(name, icon)
        if name and ns.WELL_FED_NAMES[name] then return true end
        if icon then
            if ns.WELL_FED_ICONS[icon] then return true end
            if type(icon) == "string" and ns.WELL_FED_ICONS[icon:lower()] then return true end
        end
        return false
    end)
end

----------------------------------------------------------------------
-- Learning items from the game
----------------------------------------------------------------------

-- Decides whether an item is Well Fed food, an armor kit, an agility
-- elixir/scroll, or none of these, and remembers the answer.
local function Classify(id)
    id = tonumber(id)
    if not id or db.items[id] ~= nil then return end

    local name, _, _, ilvl, minLevel = GetItemInfoFn(id)
    if not name then
        pending[id] = true
        if RequestLoad then RequestLoad(id) end
        return
    end

    local text = TooltipText(id)
    if not text then
        pending[id] = true
        return
    end
    pending[id] = nil

    local lname = name:lower()
    local info = { lvl = minLevel or 0, ilvl = ilvl or 0 }

    -- arrows and bullets: known by their item class, no tooltip words needed
    local _, _, _, _, _, classID, subID = GetItemInfoInstantFn(id)
    if classID == 6 and (subID == 2 or subID == 3) then
        info.kind, info.sub = "ammo", subID == 2 and "arrow" or "bullet"
        db.items[id] = info
        return
    end

    if text:find("well fed", 1, true) or text:find("%f[%a]satt%f[%A]") then
        info.kind = "food"
    elseif lname:find("armor kit", 1, true) or lname:find("rüstungsset", 1, true)
        or text:find("chest, legs, hands or feet", 1, true) then
        info.kind = "kit"
    elseif text:find("agility", 1, true) or text:find("beweglichkeit", 1, true) then
        if lname:find("elixir", 1, true) or lname:find("elixier", 1, true) then
            info.kind, info.sub = "boost", "elixir"
        elseif lname:find("scroll", 1, true) or lname:find("rolle", 1, true) then
            info.kind, info.sub = "boost", "scroll"
        end
    elseif (lname:find("scroll", 1, true) or lname:find("rolle", 1, true))
        and not text:find("%", 1, true)            -- skip % group scrolls
        and not text:find("summon", 1, true) and not text:find("beschwört", 1, true) then
        -- other stat scrolls: stamina, strength, protection (armor), intellect
        for _, s in ipairs(ns.SCROLL_STATS) do
            for _, word in ipairs(s.words) do
                if text:find(word, 1, true) then
                    info.kind, info.stat = "scroll", s.key
                    break
                end
            end
            if info.kind then break end
        end
    end

    db.items[id] = info.kind and info or false
end

local function ClassifyLink(link)
    if not link then return end
    local id = link:match("item:(%d+)")
    if id then Classify(id) end
end

local function ScanBags()
    local numSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local itemID = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
    for bag = 0, ns.LAST_BAG do
        for slot = 1, (numSlots(bag) or 0) do
            local id = itemID(bag, slot)
            if id then Classify(id) end
        end
    end
end

local function ScanMerchant()
    for i = 1, (GetMerchantNumItems() or 0) do
        ClassifyLink(GetMerchantItemLink(i))
    end
end

-- How useful a Well Fed food is for a hunter, from its tooltip:
-- 3 agility or attack power, 2 stamina or crit, 1 intellect or armor,
-- 0 everything else (strength, spirit, spell power, healing, fishing...).
-- Foods scoring 0 are never suggested.
local FOOD_STATS = {
    { 3, { "agility", "beweglichkeit", "attack power", "angriffskraft" } },
    { 2, { "stamina", "ausdauer", "critical", "kritische" } },
    { 1, { "intellect", "intelligenz", "armor", "rüstung" } },
}

local function FoodScore(id)
    local info = db.items[id]
    if not info then return 0 end
    -- the value for your class, the same number the food icon at the arc uses
    if ns.ArcEssenWert then
        local w = ns.ArcEssenWert(id)
        if w then return w end
    end
    if info.score then return info.score end
    local text = TooltipText(id)
    if not text then return 0 end
    -- only look at the part after "well fed" / "satt", where the buff is described
    local buff = text:match("well fed(.*)") or text:match("%f[%a]satt%f[%A](.*)") or text
    local score = 0
    for _, group in ipairs(FOOD_STATS) do
        for _, word in ipairs(group[2]) do
            if buff:find(word, 1, true) then score = math.max(score, group[1]) end
        end
    end
    info.score = score
    return score
end

-- Spell power kits (Mystic) are only of use to pure casters (mage, priest,
-- warlock); every other class gets nothing from the spell power.
local function KitUseful(id)
    local info = db.items[id]
    if not info then return false end
    if info.caster == nil then
        local text = TooltipText(id)
        if not text then return true end
        info.caster = (text:find("spell power", 1, true) or text:find("spell damage", 1, true)
            or text:find("zaubermacht", 1, true) or text:find("zauberschaden", 1, true)) and true or false
    end
    return not (info.caster and not ns.IstCaster())
end

-- Best known item of a kind (and optional sub kind) usable at your level.
local function Best(kind, sub)
    local level = UnitLevel("player")
    local bestId, bestLvl, bestScore, bestIlvl
    for id, info in pairs(db.items) do
        if info and info.kind == kind and (not sub or info.sub == sub) then
            local _, _, _, ilvl, minLevel = GetItemInfoFn(id)
            minLevel = minLevel or info.lvl or 0
            ilvl = ilvl or info.ilvl or 0
            local score = 1
            if kind == "food" then score = FoodScore(id) end
            if kind == "kit" and not KitUseful(id) then score = 0 end
            if minLevel <= level and score > 0 then
                local besser
                if kind == "food" then
                    -- value for your class first, level only breaks ties (like the arcs)
                    besser = not bestId or score > bestScore
                        or (score == bestScore and (minLevel > bestLvl or (minLevel == bestLvl and ilvl > bestIlvl)))
                else
                    besser = not bestId or minLevel > bestLvl
                        or (minLevel == bestLvl and (score > bestScore or (score == bestScore and ilvl > bestIlvl)))
                end
                if besser then
                    bestId, bestLvl, bestScore, bestIlvl = id, minLevel, score, ilvl
                end
            end
        end
    end
    return bestId
end

local function ItemText(id)
    local name, link = GetItemInfoFn(id)
    return link or name or (L["item"] .. " " .. id)
end

----------------------------------------------------------------------
-- Armor kits
----------------------------------------------------------------------

-- Armor a kit adds, read from its tooltip ("... feet by 16." / "... um 16").
local function KitArmor(id)
    local info = db.items[id]
    if not info then return nil end
    if info.armor then return info.armor end
    local text = TooltipText(id)
    if not text then return nil end
    local armor = tonumber(text:match("feet by (%d+)") or text:match("füße.-um (%d+)")
        or text:match("by (%d+)") or text:match("um (%d+)"))
    info.armor = armor
    return armor
end

-- Armor of the kit on an equipped item, read from the green line
-- "Reinforced (+16 Armor)" / "Verstärkt (+16 Rüstung)". nil if unknown.
local function EquippedKitArmor(slot)
    local text = SlotTooltipText(slot)
    if not text then return nil end
    return tonumber(text:match("%(%+(%d+) armor%)") or text:match("%(%+(%d+) rüstung%)"))
end

-- Minimum item level a kit can be put on (0 = any). Known values come from
-- Data.lua, others are read from the tooltip.
local function KitMinIlvl(id)
    if ns.KIT_MIN_ILVL[id] then return ns.KIT_MIN_ILVL[id] end
    local info = db.items[id]
    if not info then return 0 end
    if info.minIlvl == nil then
        local text = TooltipText(id)
        if not text then return 0 end
        info.minIlvl = tonumber(text:match("items? of level (%d+)") or text:match("items? level (%d+)")
            or text:match("item level (%d+)") or text:match("gegenstände.-stufe (%d+)")) or 0
    end
    return info.minIlvl
end

-- Best kit you can use on an item of the given item level.
local function BestKitFor(itemLevel)
    local level = UnitLevel("player")
    local bestId, bestArmor, bestLvl
    for id, info in pairs(db.items) do
        if info and info.kind == "kit" and KitUseful(id) then
            local _, _, _, _, minLevel = GetItemInfoFn(id)
            minLevel = minLevel or info.lvl or 0
            local armor = KitArmor(id) or 0
            if minLevel <= level and KitMinIlvl(id) <= (itemLevel or 0) then
                -- same armor: a caster prefers the Mystic kit (spell power on top)
                local wert = armor * 1000 + ((info.caster and ns.IstCaster()) and 100 or 0) + minLevel
                if not bestId or wert > bestArmor then
                    bestId, bestArmor, bestLvl = id, wert, minLevel
                end
            end
        end
    end
    return bestId, bestId and KitArmor(bestId) or nil
end

-- Returns three things: slot labels with no kit, slot labels with a weaker
-- kit than the best one that fits that item, and the best kit per slot label.
local function KitStatus()
    local missing, weaker, perSlot = {}, {}, {}
    for _, s in ipairs(ns.KIT_SLOTS) do
        local link = GetInventoryItemLink("player", s.slot)
        if link then
            local _, _, _, itemLevel = GetItemInfoFn(link)
            local best, bestArmor = BestKitFor(itemLevel)
            perSlot[s.label] = best
            local enchant = tonumber(link:match("item:%-?%d+:(%-?%d*)")) or 0
            if enchant == 0 then
                missing[#missing + 1] = s.label
            elseif best and bestArmor and bestArmor > 0 then
                local current = EquippedKitArmor(s.slot)
                if current and current < bestArmor then
                    weaker[#weaker + 1] = s.label
                    perSlot[s.label .. "#current"] = current
                end
            end
        end
    end
    return missing, weaker, perSlot
end

----------------------------------------------------------------------
-- Elixirs and scrolls
----------------------------------------------------------------------

-- Is an agility elixir or scroll active? Matches the buff against the
-- spell names of all known boost items.
-- Does a stat buff (scroll or elixir) raise this stat? ItemData items carry
-- info.stats = { stamina = 16, ... }; scrolls learned in game carry info.stat.
local function HasStat(info, stat)
    if info.stats then return info.stats[stat] ~= nil end
    return info.stat == stat
end

-- Buff names and spell IDs of all known items of a kind (and stat).
-- info.spell is the buff spell ID (from ItemData or the game), info.spellName
-- its name in the client language.
local function BuffSets(kind, stat)
    local names, ids = {}, {}
    for id, info in pairs(db.items) do
        if info and info.kind == kind and (not stat or HasStat(info, stat)) then
            if type(info.spell) == "string" then -- saved by an older version
                info.spellName, info.spell = info.spell, nil
            end
            if not info.spellName or not info.spell then
                local n, sid = GetItemSpellFn(id)
                info.spellName = info.spellName or n
                info.spell = info.spell or tonumber(sid)
            end
            if info.spell then ids[info.spell] = true end
            if info.spellName then names[info.spellName] = true end
        end
    end
    return names, ids
end

local function ActiveBoost()
    local names, ids = BuffSets("boost")
    return FindBuff(function(name, _, spellId)
        return (spellId and ids[spellId]) or (name and names[name])
    end)
end

-- Agility an elixir or scroll gives, read from its tooltip.
local function BoostAmount(id)
    local info = db.items[id]
    if not info then return 0 end
    if info.amount then return info.amount end
    local text = TooltipText(id)
    if not text then return 0 end
    local amount = tonumber(text:match("agility by (%d+)") or text:match("agility.-by (%d+)")
        or text:match("beweglichkeit um (%d+)") or text:match("beweglichkeit.-um (%d+)")
        or text:match("(%d+) agility") or text:match("(%d+) beweglichkeit"))
    info.amount = amount
    return amount or 0
end

-- Elixir and scroll of the same stat do not stack, so suggest only one:
-- the one you already carry, otherwise the stronger one.
local function BestBoost(anyOnly)
    local level = UnitLevel("player")
    local bestOwned, bestOwnedAmt, bestAny, bestAnyAmt
    for id, info in pairs(db.items) do
        if info and info.kind == "boost" then
            local _, _, _, _, minLevel = GetItemInfoFn(id)
            if (minLevel or info.lvl or 0) <= level then
                local amount = BoostAmount(id)
                if not bestAny or amount > bestAnyAmt then bestAny, bestAnyAmt = id, amount end
                if (GetItemCountFn(id) or 0) > 0 and (not bestOwned or amount > bestOwnedAmt) then
                    bestOwned, bestOwnedAmt = id, amount
                end
            end
        end
    end
    if anyOnly then return bestAny end
    return bestOwned or bestAny
end

----------------------------------------------------------------------
-- Other stat scrolls (stamina, strength, protection, intellect)
-- Agility scrolls stay with the elixirs above, because they block each other.
----------------------------------------------------------------------

-- Amount a stat scroll gives, read from its tooltip ("... by 16" / "... um 16").
local function ScrollAmount(id, stat)
    local info = db.items[id]
    if not info then return 0 end
    if info.stats then return (stat and info.stats[stat]) or 0 end
    if info.amount then return info.amount end
    local text = TooltipText(id)
    if not text then return 0 end
    local amount = tonumber(text:match("by (%d+)") or text:match("um (%d+)"))
    info.amount = amount
    return amount or 0
end

-- Best scroll or elixir for a stat at your level: the strongest you carry,
-- otherwise the strongest known.
local function BestScroll(stat, anyOnly)
    local level = UnitLevel("player")
    local bestOwned, bestOwnedAmt, bestAny, bestAnyAmt
    for id, info in pairs(db.items) do
        if info and info.kind == "scroll" and HasStat(info, stat) then
            local _, _, _, _, minLevel = GetItemInfoFn(id)
            if (minLevel or info.lvl or 0) <= level then
                local amount = ScrollAmount(id, stat)
                if not bestAny or amount > bestAnyAmt then bestAny, bestAnyAmt = id, amount end
                if (GetItemCountFn(id) or 0) > 0 and (not bestOwned or amount > bestOwnedAmt) then
                    bestOwned, bestOwnedAmt = id, amount
                end
            end
        end
    end
    if anyOnly then return bestAny end
    return bestOwned or bestAny, bestOwned ~= nil
end

-- Is a scroll of this stat active? Returns true, expirationTime.
local function ActiveScroll(stat)
    local names, ids = BuffSets("scroll", stat)
    return FindBuff(function(name, _, spellId)
        return (spellId and ids[spellId]) or (name and names[name])
    end)
end

-- Is the stat already covered by a class buff (Fortitude, Arcane Intellect)?
-- Then a scroll would not stack. Returns the buff name.
local function CoveredScroll(s)
    if not s.coveredBy then return nil end
    local names = {}
    for _, id in ipairs(s.coveredBy) do
        local n = SpellName(id)
        if n then names[n] = true end
    end
    local found, _, name = FindBuff(function(n) return n and names[n] end)
    return found and name or nil
end

-- One entry per scroll stat you could use at your level:
-- { s = stat, state = "active" | "covered" | "missing", expires, buff, best, owned }
local function ScrollStatus()
    local list, active = {}, 0
    for _, s in ipairs(ns.SCROLL_STATS) do
        local best, owned = BestScroll(s.key)
        local isActive, expires = ActiveScroll(s.key)
        local covered = CoveredScroll(s)
        if best or isActive or covered then
            local e = { s = s, best = best, owned = owned }
            if isActive then
                e.state, e.expires = "active", expires
            elseif covered then
                e.state, e.buff = "covered", covered
            else
                e.state = "missing"
            end
            if e.state ~= "missing" then active = active + 1 end
            list[#list + 1] = e
        end
    end
    return list, active
end

----------------------------------------------------------------------
-- Ammo: count, quiver fill, best ammo at a vendor, one-click restock
----------------------------------------------------------------------

local AMMO_SLOT = INVSLOT_AMMO or 0
local RANGED_SLOT = INVSLOT_RANGED or 18
local merchantOpen = false

local ammoOffer -- best ammo the open vendor sells, see ScanMerchantAmmo
local buying = false

-- "arrow" or "bullet" for the equipped bow, crossbow or gun; nil otherwise.
local function WeaponAmmoType()
    local id = GetInventoryItemID("player", RANGED_SLOT)
    if not id then return nil end
    local _, _, _, _, _, classID, subID = GetItemInfoInstantFn(id)
    if classID ~= 2 then return nil end
    if subID == 2 or subID == 18 then return "arrow" end -- bow, crossbow
    if subID == 3 then return "bullet" end               -- gun
end

local function AmmoType(id)
    local info = db.items[id]
    if info and info.kind == "ammo" then return info.sub end
    local _, _, _, _, _, classID, subID = GetItemInfoInstantFn(id)
    if classID == 6 then
        if subID == 2 then return "arrow" elseif subID == 3 then return "bullet" end
    end
end

-- Damage per second from the tooltip, using the game's own text
-- ("Adds %s damage per second"), so it works in every client language.
local function AmmoDPS(id)
    local info = db.items[id]
    if info and info.dps then return info.dps end
    local template = AMMO_DAMAGE_TEMPLATE
    if not template then return 0 end
    local pattern = template:lower():gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    pattern = pattern:gsub("%%[%d%.]*[sfd]", "([%%d%%.,]+)")
    local text = TooltipText(id)
    local num = text and text:match(pattern)
    local dps = num and tonumber((num:gsub(",", "."))) or nil
    if info and dps then info.dps = dps end
    return dps or 0
end

local function AmmoLevel(id)
    local _, _, _, _, minLevel = GetItemInfoFn(id)
    local info = db.items[id]
    return minLevel or (info and info.lvl) or 0
end

local function StackSize(id)
    local stack = select(8, GetItemInfoFn(id))
    return (stack and stack > 1) and stack or 200
end

-- Is ammo a better than ammo b? Damage first, then required level.
local function BetterAmmo(a, b)
    if not b then return true end
    local da, dbb = AmmoDPS(a), AmmoDPS(b)
    if da ~= dbb then return da > dbb end
    return AmmoLevel(a) > AmmoLevel(b)
end

-- Best known ammo of a type usable at your level.
local function BestKnownAmmo(kind)
    local level, best = UnitLevel("player"), nil
    for id, info in pairs(db.items) do
        if info and info.kind == "ammo" and info.sub == kind and AmmoLevel(id) <= level
            and BetterAmmo(id, best) then
            best = id
        end
    end
    return best
end

local function NumSlots(bag)
    return (C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots)(bag) or 0
end

local function SlotInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local t = C_Container.GetContainerItemInfo(bag, slot)
        if t then return t.itemID, t.stackCount end
        return nil
    end
    local _, count, _, _, _, _, _, _, _, itemID = GetContainerItemInfo(bag, slot)
    return itemID, count
end

-- Bags 1-4 that are a quiver (arrows) or an ammo pouch (bullets).
local function AmmoBags(kind)
    local bags = {}
    local getFree = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    local bit_ = kind == "arrow" and 1 or 2
    for bag = 1, NUM_BAG_SLOTS or 4 do
        local _, family = getFree(bag)
        if type(family) == "number" and family > 0 and bit and bit.band(family, bit_) ~= 0 then
            bags[#bags + 1] = bag
        end
    end
    return bags
end

-- Everything the ammo icon needs:
-- kind, count (all matching ammo), main (ammo you use), capacity,
-- quiverSlots, quiverName, free (room for more of `buyId`), ratio.
local function AmmoStatus(buyId)
    local kind = WeaponAmmoType()
    if not kind then return nil end
    local st = { kind = kind, count = 0, counts = {} }

    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, NumSlots(bag) do
            local id, n = SlotInfo(bag, slot)
            if id and AmmoType(id) == kind then
                st.count = st.count + (n or 1)
                st.counts[id] = (st.counts[id] or 0) + (n or 1)
            end
        end
    end

    local equipped = GetInventoryItemID("player", AMMO_SLOT)
    if equipped and AmmoType(equipped) == kind then
        st.main = equipped
    else
        local most = 0
        for id, n in pairs(st.counts) do
            if n > most then st.main, most = id, n end
        end
    end

    local stack = StackSize(buyId or st.main or 2512)
    local bags = AmmoBags(kind)
    st.quiverSlots, st.free = 0, 0
    for _, bag in ipairs(bags) do
        for slot = 1, NumSlots(bag) do
            st.quiverSlots = st.quiverSlots + 1
            local id, n = SlotInfo(bag, slot)
            if not id then
                st.free = st.free + stack
            elseif buyId and id == buyId and (n or 0) < stack then
                st.free = st.free + stack - n
            end
        end
    end
    if #bags > 0 then
        local invID = (C_Container and C_Container.ContainerIDToInventoryID or ContainerIDToInventoryID)(bags[1])
        st.quiverName = invID and GetItemInfoFn(GetInventoryItemID("player", invID) or 0)
    end

    -- How much ammo you want to carry: the quiver, a manual stack limit, or
    -- without a quiver two stacks.
    local limit = (db.ammoStacks or 0) > 0 and db.ammoStacks or nil
    if st.quiverSlots > 0 then
        st.capacity = math.min(st.quiverSlots, limit or st.quiverSlots) * stack
    else
        -- no quiver: arrows go into the normal bags
        st.capacity = (limit or 2) * stack
        st.free = math.max(0, st.capacity - (buyId and (st.counts[buyId] or 0) or st.count))
        -- never more than fits: empty slots in normal bags plus room on
        -- unfilled stacks of the same ammo
        local room = 0
        local getFree = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
        for bag = 0, NUM_BAG_SLOTS or 4 do
            local _, family = getFree(bag)
            if not family or family == 0 then
                for slot = 1, NumSlots(bag) do
                    local id, n = SlotInfo(bag, slot)
                    if not id then
                        room = room + stack
                    elseif buyId and id == buyId and (n or 0) < stack then
                        room = room + stack - n
                    end
                end
            end
        end
        st.bagRoom = room
        st.free = math.min(st.free, room)
    end
    if limit and st.quiverSlots > 0 then
        st.free = math.min(st.free, math.max(0, st.capacity - (buyId and (st.counts[buyId] or 0) or st.count)))
    end
    st.ratio = st.capacity > 0 and math.min(1, st.count / st.capacity) or 0
    -- red: under 200 shots or 15 %. Who only wants to carry one stack is not red from the first shot on.
    st.low = st.count < math.min(200, st.capacity / 2) or st.ratio < 0.15
    return st
end

local function MerchantItem(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local t = C_MerchantFrame.GetItemInfo(i)
        if not t then return nil end
        return t.price, t.stackCount, t.numAvailable, t.isPurchasable, t.isUsable, t.hasExtendedCost
    end
    local _, _, price, quantity, numAvailable, isPurchasable, isUsable, extendedCost = GetMerchantItemInfo(i)
    return price, quantity, numAvailable, isPurchasable, isUsable, extendedCost
end

-- Looks at the open vendor and remembers the best ammo for your weapon and
-- level: { index, id, pricePerItem, bundle, amount (to buy), cost }.
local function ScanMerchantAmmo()
    ammoOffer = nil
    if not merchantOpen then return end
    local kind = WeaponAmmoType()
    if not kind then return end
    local level = UnitLevel("player")
    local best
    for i = 1, (GetMerchantNumItems() or 0) do
        local link = GetMerchantItemLink(i)
        local id = (GetMerchantItemID and GetMerchantItemID(i)) or (link and tonumber(link:match("item:(%d+)")))
        if id then
            Classify(id)
            if AmmoType(id) == kind and AmmoLevel(id) <= level then
                local price, bundle, available, purchasable, usable, extended = MerchantItem(i)
                if price and not extended and purchasable ~= false and usable ~= false and available ~= 0
                    and (not best or BetterAmmo(id, best.id)) then
                    best = { index = i, id = id, bundle = math.max(1, bundle or 1),
                             pricePerItem = (price or 0) / math.max(1, bundle or 1) }
                end
            end
        end
    end
    if not best then return end
    local st = AmmoStatus(best.id)
    local amount = st and st.free or 0
    if best.pricePerItem > 0 then
        amount = math.min(amount, math.floor(GetMoney() / best.pricePerItem))
    end
    -- whole bundles only
    amount = math.floor(amount / best.bundle) * best.bundle
    best.amount = amount
    best.cost = math.floor(amount * best.pricePerItem + 0.5)
    best.stack = StackSize(best.id)
    -- weaker than the ammo you shoot now?
    if st and st.main and st.main ~= best.id and BetterAmmo(st.main, best.id) then
        best.worse = true
        best.current = st.main
    end
    ammoOffer = best
end

local function MoneyText(copper)
    if GetCoinTextureString then return GetCoinTextureString(copper) end
    return string.format("%dg %ds %dc", copper / 10000, (copper / 100) % 100, copper % 100)
end

-- At a vendor: sell the grey junk and repair by themselves (Andreas, 8 Dec 2026).
-- Two switches in the arc settings, per character (junkAus, reparierAus).
local function AutoVendor()
    local kc = ns.KontoUndChar()
    -- Fieldkit can do the same: each job is done by the first addon whose switch is on
    local now = GetTime()
    local doRepair = not kc.reparierAus and not (AutoRepairStamp and now - AutoRepairStamp < 2)
    local doJunk = not kc.junkAus and not (AutoJunkStamp and now - AutoJunkStamp < 2)
    if doRepair then AutoRepairStamp = now end
    if doJunk then AutoJunkStamp = now end
    -- repair first, so the money for it is there before anything else is bought
    if doRepair and CanMerchantRepair and CanMerchantRepair() and GetRepairAllCost then
        local cost, can = GetRepairAllCost()
        if can and cost and cost > 0 then
            if GetMoney() >= cost then
                RepairAllItems(false)
                Print("Ausrüstung repariert für " .. MoneyText(cost) .. ".")
            else
                Print("Zu wenig Gold zum Reparieren (" .. MoneyText(cost) .. ").")
            end
        end
    end
    if not doJunk then return end
    local C = C_Container
    if not C or not C.GetContainerNumSlots then return end
    local list, total = {}, 0
    for bag = 0, ns.LAST_BAG do
        for slot = 1, C.GetContainerNumSlots(bag) or 0 do
            local info = C.GetContainerItemInfo(bag, slot)
            if info and info.quality == 0 and not info.hasNoValue and not info.isLocked then
                local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
                local price = GII and select(11, GII(info.itemID)) or 0
                if price > 0 then
                    list[#list + 1] = { bag, slot }
                    total = total + price * (info.stackCount or 1)
                end
            end
        end
    end
    if #list == 0 then return end
    -- a few per moment, so the server takes every one
    local i = 0
    local function Next()
        if not merchantOpen then return end
        for _ = 1, 6 do
            i = i + 1
            local e = list[i]
            if not e then
                Print("Plunder verkauft für " .. MoneyText(total) .. ".")
                return
            end
            C.UseContainerItem(e[1], e[2])
        end
        C_Timer.After(0.2, Next)
    end
    Next()
end

local BuyAmmo

-- Asked before buying ammo that is weaker than the ammo you shoot now.
-- Only add our own entry: never assign StaticPopupDialogs itself, that would
-- taint Blizzard's popups (for example the logout countdown).
StaticPopupDialogs["SQUAREDAWAY_WORSE_AMMO"] = {
    text = "%s",
    button1 = L["Buy anyway"],
    button2 = CANCEL or "Cancel",
    OnAccept = function() BuyAmmo(true) end,
    timeout = 0,
    whileDead = false,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- One click: buys the offered ammo, a stack at a time. Weaker ammo than
-- yours is only bought after you confirm it in a window (force = true).
function BuyAmmo(force)
    if buying or not merchantOpen then return end
    ScanMerchantAmmo()
    local offer = ammoOffer
    if not offer or offer.amount <= 0 then
        Print(L["Nothing to buy: your quiver is full or you need more gold."])
        return
    end
    if offer.worse and not force then
        local yours, theirs = AmmoDPS(offer.current), AmmoDPS(offer.id)
        local text = L["This vendor only has weaker ammo than yours."] .. "\n\n"
            .. L["Yours: %s"]:format(ItemText(offer.current)) .. (yours > 0 and (" (" .. L["%.1f damage per second"]:format(yours) .. ")") or "") .. "\n"
            .. L["Vendor: %s"]:format(ItemText(offer.id)) .. (theirs > 0 and (" (" .. L["%.1f damage per second"]:format(theirs) .. ")") or "") .. "\n\n"
            .. L["Buy it anyway, so you do not run out in the wild? %d for %s."]:format(offer.amount, MoneyText(offer.cost))
        StaticPopup_Show("SQUAREDAWAY_WORSE_AMMO", text)
        return
    end
    local maxStack = (GetMerchantItemMaxStack and GetMerchantItemMaxStack(offer.index)) or offer.stack
    local left, bought = offer.amount, 0
    buying = true

    local function BuyOne()
        if not merchantOpen or left <= 0 then return false end
        local items, call
        if maxStack <= 1 then
            items, call = offer.bundle, 1                       -- vendor sells whole bundles
        else
            items = math.min(left, maxStack, offer.stack)
            call = items
        end
        if offer.pricePerItem > 0 and GetMoney() < items * offer.pricePerItem then return false end
        BuyMerchantItem(offer.index, call)
        left, bought = left - items, bought + items
        return left > 0
    end

    local function Done()
        buying = false
        if bought > 0 then
            Print(L["bought %d %s for %s."]:format(bought, ItemText(offer.id),
                MoneyText(math.floor(bought * offer.pricePerItem + 0.5))))
        end
        C_Timer.After(0.5, function() ScanMerchantAmmo(); QueueUpdate() end)
    end

    -- the first purchase happens inside your click, the rest follow
    if not BuyOne() then Done() return end
    local ticker
    ticker = C_Timer.NewTicker(0.2, function()
        if not BuyOne() then ticker:Cancel(); Done() end
    end)
end

----------------------------------------------------------------------
-- Sharpening stone / weightstone on the melee weapon (off by default)
----------------------------------------------------------------------

local SHARP = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [15] = true } -- axes, polearms, swords, daggers
local BLUNT = { [4] = true, [5] = true, [10] = true }                                  -- maces, staves

-- "sharp" or "blunt" for the main hand weapon, nil without a melee weapon.
local function MeleeEdge()
    local id = GetInventoryItemID("player", INVSLOT_MAINHAND or 16)
    if not id then return nil end
    local _, _, _, _, _, classID, subID = GetItemInfoInstantFn(id)
    if classID ~= 2 then return nil end
    if SHARP[subID] then return "sharp" end
    if BLUNT[subID] then return "blunt" end
end

-- Temporary enhancement on the main hand: true, expirationTime.
local function WeaponBuff()
    if not GetWeaponEnchantInfo then return false end
    local has, ms = GetWeaponEnchantInfo()
    if has and ms then return true, GetTime() + ms / 1000 end
    return false
end

-- Best stone for the weapon: one you carry first, then by level.
local function BestStone(edge, anyOnly)
    local level, bestOwned, bestAny = UnitLevel("player"), nil, nil
    local function better(a, b)
        if not b then return true end
        local la, lb = AmmoLevel(a), AmmoLevel(b)
        if la ~= lb then return la > lb end
        return (db.items[a].ilvl or 0) > (db.items[b].ilvl or 0)
    end
    for id, info in pairs(db.items) do
        if info and info.kind == "stone" and info.sub == edge and AmmoLevel(id) <= level then
            if better(id, bestAny) then bestAny = id end
            if (GetItemCountFn(id) or 0) > 0 and better(id, bestOwned) then bestOwned = id end
        end
    end
    if anyOnly then return bestAny end
    return bestOwned or bestAny
end

----------------------------------------------------------------------
-- Pet
----------------------------------------------------------------------

-- Returns "ok" / "warn" / "missing" and a short text.
local function PetStatus()
    if not UnitExists("pet") then return "missing", L["No pet summoned"] end
    if UnitIsDead("pet") then return "missing", L["Your pet is dead"] end
    local happiness = GetPetHappiness and GetPetHappiness()
    if happiness == 1 then return "missing", L["Your pet is unhappy"] end
    if happiness == 2 then return "warn", L["Your pet is content"] end
    return "ok", L["Your pet is happy"]
end

----------------------------------------------------------------------
-- Display
----------------------------------------------------------------------

local frame = CreateFrame("Frame", "SquaredAwayFrame", UIParent)
frame:SetSize(ICON_SIZE, ICON_SIZE)
frame:SetMovable(true)
frame:EnableMouse(false)
frame:SetClampedToScreen(true)

local function SavePosition()
    local point, _, relPoint, x, y = frame:GetPoint()
    db.pos = { point, relPoint, x, y }
end

local function MakeButton(fallbackIcon, withTimer)
    local b = CreateFrame("Button", nil, frame)
    b:SetSize(ICON_SIZE, ICON_SIZE)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture(fallbackIcon)
    b.fallback = fallbackIcon
    b.status = b:CreateTexture(nil, "OVERLAY")
    b.status:SetSize(18, 18)
    b.status:SetPoint("TOPRIGHT", b, "TOPRIGHT", 4, 4)
    if withTimer then
        -- the number sits on a dark strip at the bottom of the icon
        b.strip = b:CreateTexture(nil, "OVERLAY")
        b.strip:SetColorTexture(0, 0, 0, 0.7)
        b.strip:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
        b.strip:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
        b.strip:SetHeight(14)
        b.strip:Hide()
        b.timer = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.timer:SetDrawLayer("OVERLAY", 7)
        local font = b.timer:GetFont()
        b.timerFont = font or STANDARD_TEXT_FONT
        b.timer:SetFont(b.timerFont, 12, "OUTLINE")
        b.timer:SetPoint("CENTER", b.strip, "CENTER", 0, 0)
        b.SetTimer = function(self, text)
            self.timer:SetText(text or "")
            self.strip:SetShown(text ~= nil and text ~= "")
        end
    end
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function()
        if not db.locked then frame:StartMoving() end
    end)
    b:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        SavePosition()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    return b
end

local foodButton  = MakeButton("Interface\\Icons\\INV_Misc_Food_14", true)
local kitButton   = MakeButton("Interface\\Icons\\INV_Misc_ArmorKit_17")
local boostButton = MakeButton("Interface\\Icons\\INV_Scroll_02", true)
local scrollButton = MakeButton("Interface\\Icons\\INV_Scroll_03", true)
local ammoButton  = MakeButton("Interface\\Icons\\INV_Ammo_Arrow_02", true)
local stoneButton = MakeButton("Interface\\Icons\\INV_Stone_SharpeningStone_01", true)
local petButton   = MakeButton("Interface\\Icons\\Ability_Hunter_BeastCall")

-- Time left: minutes (rounded up), seconds under 1 minute.
local function TimeLeftText(expires)
    if not expires or expires <= 0 then return nil end
    local left = expires - GetTime()
    if left <= 0 then return nil end
    if left < 60 then return math.ceil(left) .. "s", left end
    return tostring(math.ceil(left / 60)), left
end

local function UpdateTimer(b)
    local text, left = TimeLeftText(b.expires)
    if not text then
        b:SetTimer("")
        return
    end
    b:SetTimer(text)
    if left < 60 then
        b.timer:SetTextColor(1, 0.3, 0.3)
    elseif left < 180 then
        b.timer:SetTextColor(1, 0.82, 0)
    else
        b.timer:SetTextColor(1, 1, 1)
    end
end

-- Without a quiver the ammo icon switches every 2 seconds between the
-- count and "No quiver" (two small lines, so it fits the icon).
local function ShowAmmoText()
    local b = ammoButton
    if b.noQuiver and math.floor(GetTime() / 2) % 2 == 1 then
        b.timer:SetFont(b.timerFont, 9, "OUTLINE")
        b.strip:SetHeight(22)
        b:SetTimer(b.noQuiver)
    else
        b.timer:SetFont(b.timerFont, 12, "OUTLINE")
        b.strip:SetHeight(14)
        if b.noQuiver then b:SetTimer(b.countText) end
    end
end

C_Timer.NewTicker(1, function()
    if disabled or not db or ns.ArcAktiv then return end -- the arcs show it, the strip is hidden
    ShowAmmoText()
    UpdateTimer(foodButton)
    UpdateTimer(boostButton)
    UpdateTimer(stoneButton)
    if stoneButton.expires and GetTime() > stoneButton.expires then QueueUpdate() end
end)

local function AddTimeLine(expires)
    local text, left = TimeLeftText(expires)
    if text then
        GameTooltip:AddLine((left < 60 and L["%s left"] or L["%s min left"]):format(text), 1, 1, 1)
    end
end

local function AddSuggestion(id, label)
    if id then
        GameTooltip:AddLine(label or L["Good at level %d:"]:format(UnitLevel("player")), 1, 1, 1)
        GameTooltip:AddLine(ItemText(id))
        local count = GetItemCountFn(id) or 0
        if count > 0 then
            GameTooltip:AddLine(L["You have %d in your bags."]:format(count), 0.5, 1, 0.5)
        end
    elseif not label then
        GameTooltip:AddLine(L["No suggestion yet."], 1, 1, 1)
        GameTooltip:AddLine(L["Hover over items or visit a vendor so I can learn them."], 0.7, 0.7, 0.7, true)
    end
end

foodButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    local fed, expires = IsWellFed()
    if fed then
        GameTooltip:AddLine(L["Well Fed"], 0.4, 1, 0.4)
        AddTimeLine(expires)
    else
        GameTooltip:AddLine(L["Not Well Fed"], 1, 0.4, 0.4)
    end
    AddSuggestion(Best("food"))
    GameTooltip:Show()
end)

kitButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    local missing, weaker, perSlot = KitStatus()
    if #missing == 0 and #weaker == 0 then
        GameTooltip:AddLine(L["Armor kits applied"], 0.4, 1, 0.4)
    end
    if #missing > 0 then
        GameTooltip:AddLine(L["Armor kit missing:"], 1, 0.4, 0.4)
        for _, label in ipairs(missing) do
            local id = perSlot[label]
            GameTooltip:AddDoubleLine("  " .. label, id and ItemText(id) or L["no kit known yet"],
                1, 0.4, 0.4, 1, 1, 1)
        end
    end
    if #weaker > 0 then
        GameTooltip:AddLine(L["Weaker kit than you could use:"], 1, 0.82, 0)
        for _, label in ipairs(weaker) do
            local id = perSlot[label]
            GameTooltip:AddDoubleLine("  " .. label .. " (+" .. perSlot[label .. "#current"] .. ")",
                ItemText(id) .. " (+" .. (KitArmor(id) or "?") .. ")", 1, 0.82, 0, 1, 1, 1)
        end
    end
    if #missing == 0 and #weaker == 0 then
        local best = Best("kit")
        AddSuggestion(best, best and L["Best kit at your level:"])
    end
    GameTooltip:AddLine(L["Some kits only fit items of a minimum item level."], 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)

boostButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    local active, expires, name = ActiveBoost()
    if active then
        GameTooltip:AddLine(name or L["Agility boost active"], 0.4, 1, 0.4)
        AddTimeLine(expires)
    else
        GameTooltip:AddLine(L["No agility elixir or scroll"], 1, 0.4, 0.4)
    end
    AddSuggestion(BestBoost())
    GameTooltip:AddLine(L["Agility elixir and agility scroll do not stack: use one."], 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)

scrollButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    local list, active = ScrollStatus()
    local r, g, bl = 0.4, 1, 0.4
    if active == 0 then r, g, bl = 1, 0.4, 0.4 elseif active < #list then r, g, bl = 1, 0.82, 0 end
    GameTooltip:AddLine(L["Stat buffs: %d of %d active"]:format(active, #list), r, g, bl)
    for _, e in ipairs(list) do
        if e.state == "active" then
            local text = TimeLeftText(e.expires)
            GameTooltip:AddDoubleLine(e.s.label, text and (text:find("s") and L["active, %s"] or L["active, %s min"]):format(text) or L["active"],
                1, 1, 1, 0.4, 1, 0.4)
        elseif e.state == "covered" then
            GameTooltip:AddDoubleLine(e.s.label, L["covered by %s"]:format(e.buff), 1, 1, 1, 0.4, 1, 0.4)
        end
    end
    local first = true
    for _, e in ipairs(list) do
        if e.state == "missing" then
            if first then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(L["Missing:"], 1, 0.4, 0.4)
                first = false
            end
            if e.owned then
                local count = GetItemCountFn(e.best) or 0
                GameTooltip:AddDoubleLine("  " .. e.s.label, L["use %s"]:format(ItemText(e.best)), 1, 0.4, 0.4, 1, 1, 1)
                GameTooltip:AddLine("    " .. L["you have %d in your bags"]:format(count), 0.5, 1, 0.5)
            else
                GameTooltip:AddDoubleLine("  " .. e.s.label, L["none in bags"], 1, 0.4, 0.4, 0.7, 0.7, 0.7)
                if e.best then
                    GameTooltip:AddLine("    " .. L["good at your level: %s"]:format(ItemText(e.best)), 0.7, 0.7, 0.7)
                end
            end
        end
    end
    GameTooltip:AddLine(L["One scroll or elixir per stat. Health elixirs count as stamina."], 0.7, 0.7, 0.7, true)
    GameTooltip:AddLine(L["Agility scrolls are in the agility icon."], 0.7, 0.7, 0.7)
    GameTooltip:Show()
end)

-- 1234 -> "1234", 12345 -> "12.3k" (fits the icon)
local function ShortCount(n)
    if n >= 10000 then return string.format("%.1fk", n / 1000) end
    return tostring(n)
end

-- tooltip lines, also used by the ammo icon at the arc (Arc.lua)
ammoButton.Lines = function()
    local st = AmmoStatus(ammoOffer and ammoOffer.id)
    if not st then
        GameTooltip:AddLine(L["No bow, crossbow or gun equipped"], 1, 0.4, 0.4)
        GameTooltip:Show()
        return
    end
    local r, g, bl = 0.4, 1, 0.4
    if st.low then r, g, bl = 1, 0.4, 0.4 elseif st.ratio < 0.5 then r, g, bl = 1, 0.82, 0 end
    GameTooltip:AddLine((st.kind == "arrow" and L["Arrows: %d / %d"] or L["Bullets: %d / %d"]):format(st.count, st.capacity), r, g, bl)
    if st.main then
        local dps = AmmoDPS(st.main)
        GameTooltip:AddDoubleLine(ItemText(st.main), dps > 0 and L["%.1f damage per second"]:format(dps) or "", 1, 1, 1, 0.7, 0.7, 0.7)
    end
    if st.quiverSlots > 0 then
        GameTooltip:AddLine(L["%s: %d slots"]:format(st.quiverName or (st.kind == "arrow" and L["Quiver"] or L["Ammo pouch"]),
            st.quiverSlots), 0.7, 0.7, 0.7)
    else
        local stacks = (db.ammoStacks or 0) > 0 and db.ammoStacks or 2
        GameTooltip:AddLine((st.kind == "arrow" and L["No quiver: counting %d stacks in your bags as full."]
            or L["No ammo pouch: counting %d stacks in your bags as full."]):format(stacks), 1, 0.82, 0, true)
    end
    -- better ammo already in the bags, but not the one you shoot
    local equipped = GetInventoryItemID("player", AMMO_SLOT)
    local bestOwned
    for id in pairs(st.counts) do
        if BetterAmmo(id, bestOwned) then bestOwned = id end
    end
    if equipped and bestOwned and bestOwned ~= equipped and BetterAmmo(bestOwned, equipped) then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Better ammo in your bags:"], 1, 0.82, 0)
        GameTooltip:AddLine(ItemText(bestOwned))
        GameTooltip:AddLine(L["Right-click it in your bags to use it."], 0.7, 0.7, 0.7, true)
    end
    local best = BestKnownAmmo(st.kind)
    if best and st.main and best ~= st.main and BetterAmmo(best, st.main) and not st.counts[best] then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Better ammo for your level:"], 1, 0.82, 0)
        GameTooltip:AddLine(ItemText(best))
    end
    if merchantOpen then
        GameTooltip:AddLine(" ")
        if ammoOffer and ammoOffer.amount > 0 and ammoOffer.worse then
            GameTooltip:AddLine(L["This vendor only has weaker ammo than yours:"], 1, 0.82, 0, true)
            GameTooltip:AddLine(ItemText(ammoOffer.id))
            GameTooltip:AddLine(L["Left-click: buy anyway (asks first)"], 0.7, 0.7, 0.7)
        elseif ammoOffer and ammoOffer.amount > 0 then
            GameTooltip:AddLine(L["This vendor sells:"], 0.4, 1, 0.4)
            GameTooltip:AddLine(ItemText(ammoOffer.id))
            GameTooltip:AddLine(L["Left-click: buy %d for %s"]:format(ammoOffer.amount, MoneyText(ammoOffer.cost)), 0.4, 1, 0.4)
        elseif ammoOffer then
            GameTooltip:AddLine(L["Nothing to buy: your quiver is full or you need more gold."], 0.7, 0.7, 0.7, true)
        else
            GameTooltip:AddLine(L["This vendor has no ammo for you."], 0.7, 0.7, 0.7)
        end
    end
    GameTooltip:Show()
end
ammoButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    ammoButton.Lines()
end)

stoneButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    local edge = MeleeEdge()
    local active, expires = WeaponBuff()
    if active then
        GameTooltip:AddLine(L["Weapon enhanced"], 0.4, 1, 0.4)
        AddTimeLine(expires)
    else
        GameTooltip:AddLine(edge == "blunt" and L["No weightstone on your weapon"] or L["No sharpening stone on your weapon"], 1, 0.4, 0.4)
    end
    AddSuggestion(edge and BestStone(edge))
    GameTooltip:AddLine(L["Only for your melee weapon, not your bow or gun."], 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)

petButton.Lines = function()
    local state, text = PetStatus()
    local r, g, bl = 0.4, 1, 0.4
    if state == "warn" then r, g, bl = 1, 0.82, 0 elseif state == "missing" then r, g, bl = 1, 0.4, 0.4 end
    if UnitExists("pet") then GameTooltip:AddLine(UnitName("pet") or L["Pet"], 1, 1, 1) end
    GameTooltip:AddLine(text, r, g, bl)
    if state ~= "ok" and UnitExists("pet") and not UnitIsDead("pet") then
        GameTooltip:AddLine(L["Feed your pet to make it happy."], 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
end
petButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    petButton.Lines()
end)

local function SetState(b, state, iconId)
    b.icon:SetTexture((iconId and GetItemIconFn(iconId)) or b.fallback)
    b.status:SetTexture(state == "ok" and CHECK or state == "warn" and WARN or CROSS)
    b:SetAlpha(state == "ok" and 0.8 or 1)
end

local function Shown(key)
    return not (db and db.hidden and db.hidden[key])
end

-- What the hunter arcs in Arc.lua need from here (one table, no new locals)
ns.Hunter = {
    Ammo = function() if db then return AmmoStatus(ammoOffer and ammoOffer.id) end end,
    Offer = function() if merchantOpen and ammoOffer and ammoOffer.amount > 0 then return ammoOffer end end,
    Buy = function() if BuyAmmo then BuyAmmo() end end,
    Pet = function() return PetStatus() end,
    AmmoTooltip = function() ammoButton.Lines() end,
    PetTooltip = function() petButton.Lines() end,
    Shown = function(key) return Shown(key) end,
    SetShown = function(key, on) if db then db.hidden[key] = (not on) or nil; QueueUpdate() end end,
    AmmoStacks = function() return db and db.ammoStacks or 0 end,
    SetAmmoStacks = function(n)
        if not db then return end
        db.ammoStacks = (n and n > 0) and n or nil
        if merchantOpen then ScanMerchantAmmo() end
        QueueUpdate()
    end,
    -- for the slider in the setup (29 Dec 2026): slots of the quiver (0 = none), stack size, kind
    AmmoPlace = function()
        local st = db and AmmoStatus()
        if not st then return nil end
        return st.quiverSlots, StackSize(st.main or 2512), st.kind
    end,
    MinimapHidden = function() return db and db.minimapHidden end,
}

local buttons = {
    { key = "food",  button = foodButton },
    { key = "kits",  button = kitButton },
    { key = "boost", button = boostButton },
    { key = "scrolls", button = scrollButton },
    { key = "ammo",  button = ammoButton },
    { key = "stone", button = stoneButton },
    { key = "pet",   button = petButton, hunterOnly = true },
}

----------------------------------------------------------------------
-- Aspect reminder (hunters): flashing text in the middle of the screen
-- while no aspect is active. Works in and out of combat.
----------------------------------------------------------------------

local aspectNames

local function AspectNames()
    if not aspectNames then
        aspectNames = {}
        for _, id in ipairs(ns.ASPECT_SPELLS) do
            local name = SpellName(id)
            if name then aspectNames[name] = true end
        end
    end
    return aspectNames
end

-- Has the player learned at least one aspect?
local function KnowsAspect()
    local check = IsPlayerSpell or IsSpellKnown
    if not check then return true end
    for _, id in ipairs(ns.ASPECT_SPELLS) do
        if check(id) then return true end
    end
    return false
end

local function ActiveAspect()
    local names = AspectNames()
    return FindBuff(function(name)
        if not name then return false end
        if names[name] then return true end
        local lname = name:lower()
        return lname:find("^aspect of") or lname:find("^aspekt de")
    end)
end

local aspectAlert = CreateFrame("Frame", "SquaredAwayAspectAlert", UIParent)
aspectAlert:SetSize(500, 60)
aspectAlert:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
aspectAlert:SetFrameStrata("HIGH")
aspectAlert:Hide()

local aspectText = aspectAlert:CreateFontString(nil, "OVERLAY")
aspectText:SetFont(STANDARD_TEXT_FONT, 32, "THICKOUTLINE")
aspectText:SetPoint("CENTER")
aspectText:SetTextColor(1, 0.25, 0.1)
aspectText:SetText(L["No aspect active!"])

local aspectFlash = aspectAlert:CreateAnimationGroup()
aspectFlash:SetLooping("BOUNCE")
local aspectFade = aspectFlash:CreateAnimation("Alpha")
aspectFade:SetFromAlpha(1)
aspectFade:SetToAlpha(0.15)
aspectFade:SetDuration(0.6)

local function UpdateAspect()
    local show = false
    if db and isHunter and Shown("aspect") and not UnitIsDeadOrGhost("player")
        and not (UnitOnTaxi and UnitOnTaxi("player")) and KnowsAspect() then
        local active, _, _, unknown = ActiveAspect()
        -- buffs secret right now (combat): keep the reminder as it is
        if unknown then return end
        show = not active
    end
    if show then
        aspectAlert:Show()
        if not aspectFlash:IsPlaying() then aspectFlash:Play() end
    else
        aspectFlash:Stop()
        aspectAlert:Hide()
    end
end

----------------------------------------------------------------------
-- Pet passive reminder (hunters): flashing text below the aspect reminder
-- while you are in a dungeon or raid and your pet is not on Passive.
-- Out of combat only, so it never gets in the way during a fight.
----------------------------------------------------------------------

do
    local alert = CreateFrame("Frame", "SquaredAwayPetPassiveAlert", UIParent)
    alert:SetSize(500, 50)
    alert:SetPoint("CENTER", UIParent, "CENTER", 0, 70)
    alert:SetFrameStrata("HIGH")
    alert:Hide()

    local text = alert:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, 28, "THICKOUTLINE")
    text:SetPoint("CENTER")
    text:SetTextColor(1, 0.82, 0.1)
    text:SetText(L["Set your pet to Passive!"])

    local flash = alert:CreateAnimationGroup()
    flash:SetLooping("BOUNCE")
    local fade = flash:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.15)
    fade:SetDuration(0.6)

    -- true = Passive, false = another mode, nil = pet bar not ready yet
    local function PetIsPassive()
        if not GetPetActionInfo then return nil end
        for i = 1, NUM_PET_ACTION_SLOTS or 10 do
            local name, _, _, isActive = GetPetActionInfo(i)
            if name == "PET_MODE_PASSIVE" then return isActive and true or false end
        end
        return nil
    end

    local function InGroupInstance()
        if not IsInInstance then return false end
        local inside, kind = IsInInstance()
        return inside and (kind == "party" or kind == "raid")
    end

    -- stored on the aspect frame to stay under Lua's local limit
    aspectAlert.UpdatePetPassive = function()
        local show = false
        if db and isHunter and Shown("petpassive") and InGroupInstance()
            and not (InCombatLockdown() or UnitAffectingCombat("player"))
            and not UnitIsDeadOrGhost("player")
            and UnitExists("pet") and not UnitIsDead("pet") then
            show = PetIsPassive() == false
        end
        if show then
            alert:Show()
            if not flash:IsPlaying() then flash:Play() end
        else
            flash:Stop()
            alert:Hide()
        end
    end
end

local RefreshDB -- database window refresh, set further down

local function Update()
    if not db then return end
    UpdateAspect()
    aspectAlert.UpdatePetPassive()
    if RefreshDB then RefreshDB() end
    -- 27 Dec 2026: with the arcs on this strip is never shown, so nothing below is needed
    -- (it searched all items and read tooltips at every change of a buff)
    if ns.ArcAktiv then
        if MinimapIcon then MinimapIcon() end
        for _, e in ipairs(buttons) do if e.button:IsShown() then e.button:Hide() end end
        return
    end
    if InCombatLockdown() or UnitAffectingCombat("player") then
        for _, e in ipairs(buttons) do e.button:Hide() end
        return
    end

    -- food
    local fed, fedExpires = IsWellFed()
    foodButton.expires = fed and fedExpires or nil
    SetState(foodButton, fed and "ok" or "missing", Best("food"))
    UpdateTimer(foodButton)

    -- kits
    local missing, weaker = KitStatus()
    SetState(kitButton, #missing > 0 and "missing" or #weaker > 0 and "warn" or "ok", Best("kit"))

    -- elixir / scroll
    local active, boostExpires = ActiveBoost()
    boostButton.expires = active and boostExpires or nil
    SetState(boostButton, active and "ok" or "missing", BestBoost())
    UpdateTimer(boostButton)

    -- other scrolls: count in the icon, hidden while no scroll is known
    local scrollList, scrollActive = ScrollStatus()
    scrollButton.empty = #scrollList == 0
    if not scrollButton.empty then
        local firstMissing
        for _, e in ipairs(scrollList) do
            if e.state == "missing" and not firstMissing then firstMissing = e.best end
        end
        SetState(scrollButton, scrollActive == #scrollList and "ok" or scrollActive > 0 and "warn" or "missing",
            firstMissing)
        scrollButton:SetTimer(scrollActive .. "/" .. #scrollList)
        scrollButton.timer:SetTextColor(1, 1, 1)
    end

    if MinimapIcon then MinimapIcon() end

    -- ammo: count in the icon; at a vendor "+N" and a click buys
    local ammo = AmmoStatus(ammoOffer and ammoOffer.id)
    ammoButton.empty = ammo == nil
    ammoButton.noQuiver = nil
    if ammo then
        if merchantOpen and ammoOffer and ammoOffer.amount > 0 then
            SetState(ammoButton, "warn", ammoOffer.id)
            ammoButton:SetTimer("+" .. ShortCount(ammoOffer.amount))
            if ammoOffer.worse then ammoButton.timer:SetTextColor(0.6, 0.6, 0.6)
            else ammoButton.timer:SetTextColor(0.4, 1, 0.4) end
        else
            local state = ammo.low and "missing" or ammo.ratio < 0.5 and "warn" or "ok"
            if ammo.quiverSlots == 0 and state == "ok" then state = "warn" end -- no quiver: yellow
            SetState(ammoButton, state, ammo.main)
            ammoButton:SetTimer(ShortCount(ammo.count))
            if state == "missing" then ammoButton.timer:SetTextColor(1, 0.3, 0.3)
            elseif state == "warn" then ammoButton.timer:SetTextColor(1, 0.82, 0)
            else ammoButton.timer:SetTextColor(1, 1, 1) end
            if ammo.quiverSlots == 0 then
                ammoButton.noQuiver = ammo.kind == "arrow" and L["No\nquiver"] or L["No\npouch"]
                ammoButton.countText = ShortCount(ammo.count)
            end
        end
        ShowAmmoText()
    end

    -- sharpening stone / weightstone (only with a melee weapon)
    local edge = MeleeEdge()
    stoneButton.empty = edge == nil
    if edge then
        local active, stoneExpires = WeaponBuff()
        stoneButton.expires = active and stoneExpires or nil
        SetState(stoneButton, active and "ok" or "missing", BestStone(edge))
        UpdateTimer(stoneButton)
    end

    -- pet
    SetState(petButton, (PetStatus()))

    -- layout: visible icons side by side
    local x = 0
    for _, e in ipairs(buttons) do
        if isHunter and Shown(e.key) and not db.barHidden and not ns.ArcAktiv and not e.button.empty then
            e.button:ClearAllPoints()
            e.button:SetPoint("LEFT", frame, "LEFT", x, 0)
            e.button:Show()
            x = x + ICON_SIZE + GAP
        else
            e.button:Hide()
        end
    end
    frame:SetWidth(math.max(ICON_SIZE, x - GAP))
end

local updateQueued = false
function QueueUpdate()
    if updateQueued then return end
    updateQueued = true
    C_Timer.After(0.3, function()
        updateQueued = false
        Update()
    end)
end

----------------------------------------------------------------------
-- Settings window (right-click an icon, /sqa, or Esc > Options > AddOns)
-- Flat, dark design with own checkboxes, sliders and buttons.
----------------------------------------------------------------------

local ACCENT = { 0.50, 0.83, 1.00 }  -- the blue of the chat prefix
local PrintStatus                      -- set with the slash commands

local function Flat(f, bg, border)
    if not f.SetBackdrop and BackdropTemplateMixin then Mixin(f, BackdropTemplateMixin) end
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(unpack(bg))
        f:SetBackdropBorderColor(unpack(border))
    end
end

local settings = CreateFrame("Frame", "SquaredAwaySettings", UIParent,
    BackdropTemplateMixin and "BackdropTemplate" or nil)
settings:SetSize(400, 666)
settings:SetPoint("CENTER")
settings:SetFrameStrata("DIALOG")
settings:SetMovable(true)
settings:EnableMouse(true)
settings:RegisterForDrag("LeftButton")
settings:SetScript("OnDragStart", settings.StartMoving)
settings:SetScript("OnDragStop", settings.StopMovingOrSizing)
settings:SetClampedToScreen(true)
Flat(settings, { 0.06, 0.07, 0.09, 0.97 }, { 0.22, 0.26, 0.32, 1 })
settings:Hide()
tinsert(UISpecialFrames, "SquaredAwaySettings") -- Escape closes it

-- title bar
local titleBar = settings:CreateTexture(nil, "ARTWORK")
titleBar:SetColorTexture(0.10, 0.12, 0.15, 1)
titleBar:SetPoint("TOPLEFT", 1, -1)
titleBar:SetPoint("TOPRIGHT", -1, -1)
titleBar:SetHeight(36)
local titleLine = settings:CreateTexture(nil, "ARTWORK")
titleLine:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.7)
titleLine:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT")
titleLine:SetPoint("TOPRIGHT", titleBar, "BOTTOMRIGHT")
titleLine:SetHeight(1)

local title = settings:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("LEFT", titleBar, "LEFT", 14, 0)
title:SetTextColor(1, 1, 1)
title:SetText("Squared Away")

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
local versionText = settings:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
versionText:SetPoint("LEFT", title, "RIGHT", 8, -1)
versionText:SetText(GetMeta and GetMeta(ADDON, "Version") or "")

local close = CreateFrame("Button", nil, settings)
close:SetSize(28, 28)
close:SetPoint("RIGHT", titleBar, "RIGHT", -6, 0)
close.text = close:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
close.text:SetPoint("CENTER")
close.text:SetText("X")
close.text:SetTextColor(0.6, 0.6, 0.6)
close:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
close:SetScript("OnLeave", function(self) self.text:SetTextColor(0.6, 0.6, 0.6) end)
close:SetScript("OnClick", function() settings:Hide() end)

-- section heading with a thin line to the right
local function Heading(text, y)
    local h = settings:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("TOPLEFT", 18, y)
    h:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
    h:SetText(text:upper())
    local line = settings:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.22, 0.26, 0.32, 1)
    line:SetHeight(1)
    line:SetPoint("LEFT", h, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", settings, "RIGHT", -18, 0)
    return h
end

local controls = {} -- refreshed when the window opens

-- checkbox (square) or radio (round dot); the whole row is clickable
local function Toggle(label, x, y, getter, setter, radio)
    local b = CreateFrame("Button", nil, settings)
    b:SetSize(180, 22)
    b:SetPoint("TOPLEFT", x, y)
    local box = CreateFrame("Frame", nil, b, BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetSize(16, 16)
    box:SetPoint("LEFT", 0, 0)
    Flat(box, { 0.10, 0.12, 0.15, 1 }, { 0.35, 0.40, 0.48, 1 })
    b.box = box
    b.fill = box:CreateTexture(nil, "OVERLAY")
    b.fill:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    b.fill:SetPoint("CENTER")
    b.fill:SetSize(radio and 6 or 10, radio and 6 or 10)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.text:SetPoint("LEFT", box, "RIGHT", 8, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetText(label)
    b:SetScript("OnEnter", function(self) self.box:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 1) end)
    b:SetScript("OnLeave", function(self) self.box:SetBackdropBorderColor(0.35, 0.40, 0.48, 1) end)
    b.Refresh = function(self) self.fill:SetShown(getter() and true or false) end
    b:SetScript("OnClick", function(self)
        if not db then return end
        setter(not getter())
        for _, c in ipairs(controls) do c:Refresh() end
        Update()
    end)
    controls[#controls + 1] = b
    return b
end

-- slider with a value text to its right
local function Slider(x, y, width, minV, maxV, step, getter, setter, valueText)
    local sl = CreateFrame("Slider", nil, settings)
    sl:SetOrientation("HORIZONTAL")
    sl:SetSize(width, 16)
    sl:SetPoint("TOPLEFT", x, y)
    sl:SetMinMaxValues(minV, maxV)
    sl:SetValueStep(step)
    if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
    local track = sl:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(0.22, 0.26, 0.32, 1)
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(4)
    local thumb = sl:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    thumb:SetSize(10, 16)
    sl:SetThumbTexture(thumb)
    sl.value = settings:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sl.value:SetPoint("LEFT", sl, "RIGHT", 10, 0)
    sl.value:SetJustifyH("LEFT")
    sl:EnableMouseWheel(true)
    sl:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(self:GetValue() + delta * step)
    end)
    sl:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v / step + 0.5) * step
        self.value:SetText(valueText(v))
        if self.loading or not db then return end
        setter(v)
        for _, c in ipairs(controls) do if c ~= self then c:Refresh() end end
    end)
    sl.Refresh = function(self)
        local lo, hi = self:GetMinMaxValues()
        self.loading = true
        self:SetValue(math.min(hi, math.max(lo, getter())))
        self.loading = false
        self.value:SetText(valueText(self:GetValue()))
    end
    controls[#controls + 1] = sl
    return sl
end

-- flat button
local function FlatButton(parent, label, width)
    local b = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    b:SetSize(width, 26)
    Flat(b, { 0.13, 0.15, 0.19, 1 }, { 0.30, 0.35, 0.42, 1 })
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetScript("OnEnter", function(self)
        self:SetBackdropColor(0.18, 0.21, 0.26, 1)
        self:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    end)
    b:SetScript("OnLeave", function(self)
        self:SetBackdropColor(0.13, 0.15, 0.19, 1)
        self:SetBackdropBorderColor(0.30, 0.35, 0.42, 1)
    end)
    return b
end

local function ShowToggle(key)
    return function() return Shown(key) end,
           function(on) db.hidden[key] = (not on) or nil end
end

-- icons on the bar
Heading(L["Icons on the bar"], -52)
Toggle(L["Food"], 18, -70, ShowToggle("food"))
Toggle(L["Armor kits"], 18, -94, ShowToggle("kits"))
Toggle(L["Agility (elixir or scroll)"], 18, -118, ShowToggle("boost"))
Toggle(L["Pet"], 18, -142, ShowToggle("pet"))
Toggle(L["Stat buffs"], 210, -70, ShowToggle("scrolls"))
Toggle(L["Ammo"], 210, -94, ShowToggle("ammo"))
Toggle(L["Sharpening stone"], 210, -118, ShowToggle("stone"))

-- reminders
Heading(L["Reminders"], -180)
Toggle(L["Flash \"No aspect active!\""], 18, -198, ShowToggle("aspect")):SetWidth(360)
Toggle(L["Flash \"Set your pet to Passive!\" in dungeons"], 18, -222, ShowToggle("petpassive")):SetWidth(360)

-- ammo
local function AmmoInfo()
    local st = AmmoStatus()
    local stack = 200
    if st and st.main then stack = StackSize(st.main) end
    local maxStacks = (st and st.quiverSlots and st.quiverSlots > 0) and st.quiverSlots or 10
    return st, stack, maxStacks
end
local function StackText(n, stack, kind)
    return (kind == "bullet" and L["%d stacks (%d bullets)"] or L["%d stacks (%d arrows)"]):format(n, n * stack)
end

Heading(L["Ammo"], -260)
Toggle(L["Fill the quiver"], 18, -278,
    function() return not db.ammoStacks end,
    function() db.ammoStacks = nil; if merchantOpen then ScanMerchantAmmo() end end, true)
local carry = Toggle(L["Carry"], 18, -304,
    function() return db.ammoStacks ~= nil end,
    function()
        local _, _, maxStacks = AmmoInfo()
        db.ammoStacks = db.ammoStacks or math.min(4, maxStacks)
        if merchantOpen then ScanMerchantAmmo() end
    end, true)
carry:SetWidth(80)
local ammoSlider = Slider(110, -307, 140, 1, 10, 1,
    function() return db.ammoStacks or 4 end,
    function(v)
        db.ammoStacks = v
        if merchantOpen then ScanMerchantAmmo() end
        Update()
    end,
    function(v)
        local st, stack = AmmoInfo()
        return StackText(v, stack, st and st.kind)
    end)
local noQuiverText = settings:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
noQuiverText:SetPoint("TOPLEFT", 44, -330)
noQuiverText:SetJustifyH("LEFT")

-- bar
Heading(L["Bar"], -362)
Toggle(L["Show bar"], 18, -380,
    function() return not db.barHidden end,
    function(on) db.barHidden = (not on) or nil end)
Toggle(L["Lock bar"], 210, -380,
    function() return db.locked end,
    function(on) db.locked = on or nil end)
local MinimapButtonShown -- set with the minimap button below
Toggle(L["Minimap button"], 18, -404,
    function() return not db.minimapHidden end,
    function(on)
        db.minimapHidden = (not on) or nil
        if MinimapButtonShown then MinimapButtonShown() end
    end)
local sizeLabel = settings:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
sizeLabel:SetPoint("TOPLEFT", 18, -434)
sizeLabel:SetText(L["Icon size"])
Slider(110, -434, 140, 24, 64, 2,
    function() return math.floor((db.iconScale or 1) * ICON_SIZE + 0.5) end,
    function(v)
        v = math.min(64, math.max(24, v))
        db.iconScale = v / ICON_SIZE
        frame:SetScale(db.iconScale)
    end,
    function(v) return v .. " px" end)
local resetBtn = FlatButton(settings, L["Reset position"], 160)
resetBtn:SetPoint("TOPLEFT", 18, -462)
resetBtn:SetScript("OnClick", function()
    if not db then return end
    db.pos = nil
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
end)

-- shopping list: open by itself at mailbox and auction house (account-wide)
Toggle(L["Open the shopping list at mailbox and auction house"], 18, -498,
    function() return not ns.KontoUndChar().shopAutoAus end,
    function(on) ns.KontoUndChar().shopAutoAus = (not on) or nil end):SetWidth(360)

-- bottom buttons
local sep = settings:CreateTexture(nil, "ARTWORK")
sep:SetColorTexture(0.22, 0.26, 0.32, 1)
sep:SetHeight(1)
sep:SetPoint("TOPLEFT", 18, -530)
sep:SetPoint("TOPRIGHT", -18, -530)
local dbBtn = FlatButton(settings, L["Database"], 175)
dbBtn:SetPoint("TOPLEFT", 18, -544)
local shopBtn = FlatButton(settings, L["Shopping list"], 175)
shopBtn:SetPoint("TOPRIGHT", -18, -544)
do
    local infoBtn = FlatButton(settings, L["Info"], 175)
    infoBtn:SetPoint("TOPLEFT", 18, -576)
    infoBtn:SetScript("OnClick", function()
        if not db then return end
        settings:Hide()
        if ns.ToggleInfo then ns.ToggleInfo() end
    end)
end
local statusBtn = FlatButton(settings, L["Status in chat"], 175)
statusBtn:SetPoint("TOPRIGHT", -18, -576)
statusBtn:SetScript("OnClick", function() if db and PrintStatus then PrintStatus() end end)

-- footer
local footer2 = settings:CreateTexture(nil, "ARTWORK")
footer2:SetColorTexture(0.10, 0.12, 0.15, 1)
footer2:SetPoint("BOTTOMLEFT", 1, 1)
footer2:SetPoint("BOTTOMRIGHT", -1, 1)
footer2:SetHeight(30)
local settingsCredit = settings:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
settingsCredit:SetPoint("CENTER", footer2, "CENTER")
settingsCredit:SetText(CREDIT .. (ns.DATA_BUILD and (" · " .. L["game build %s"]:format(ns.DATA_BUILD:match("(%d+)$") or ns.DATA_BUILD)) or ""))

settings:SetScript("OnShow", function()
    if not db then return end
    local st, stack, maxStacks = AmmoInfo()
    ammoSlider.loading = true
    ammoSlider:SetMinMaxValues(1, maxStacks)
    ammoSlider.loading = false
    for _, c in ipairs(controls) do c:Refresh() end
    ammoSlider:SetEnabled(db.ammoStacks ~= nil)
    ammoSlider:SetAlpha(db.ammoStacks ~= nil and 1 or 0.4)
    if st and st.quiverSlots > 0 then
        noQuiverText:SetText(L["Quiver: %d slots"]:format(st.quiverSlots))
    else
        noQuiverText:SetText(L["Without a quiver: %s"]:format(StackText(2, stack, st and st.kind)))
    end
end)
-- the slider follows the radio buttons
local function RefreshAmmoSlider()
    if not db then return end
    ammoSlider:SetEnabled(db.ammoStacks ~= nil)
    ammoSlider:SetAlpha(db.ammoStacks ~= nil and 1 or 0.4)
end
controls[#controls + 1] = { Refresh = RefreshAmmoSlider }

local function ToggleSettings()
    -- with the arcs on there is one settings window for every class (Arc.lua)
    if ns.ArcAktiv and ns.ArcSettings then ns.ArcSettings() return end
    if settings:IsShown() then settings:Hide() else settings:Show() end
end
ns.Hunter.Settings = ToggleSettings

-- Minimap button: left-click shows or hides the bar, right-click opens the
-- settings, drag moves it around the minimap. Arrow icon for bows and
-- crossbows, rifle icon for guns.
local mmButton

local function PlaceMinimapButton()
    if not mmButton then return end
    local a = math.rad(db.minimapAngle or 220)
    local r = (Minimap:GetWidth() / 2) + 5
    mmButton:ClearAllPoints()
    mmButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

function MinimapIcon()
    if not mmButton then return end
    local gun = WeaponAmmoType() == "bullet"
    mmButton.icon:SetTexture(gun and "Interface\\Icons\\INV_Weapon_Rifle_01" or "Interface\\Icons\\INV_Ammo_Arrow_01")
end

function MinimapButtonShown()
    if mmButton then mmButton:SetShown(not db.minimapHidden) end
end

local function CreateMinimapButton()
    if mmButton or not Minimap then return end
    local b = CreateFrame("Button", "SquaredAwayMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetPoint("TOPLEFT", 7, -5)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("TOPLEFT", 7, -6)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")
    b:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            ToggleSettings()
        elseif ns.ArcAktiv and ns.ArcToggle then
            ns.ArcToggle()
        else
            db.barHidden = (not db.barHidden) or nil
            Update()
            if settings:IsShown() then for _, c in ipairs(controls) do c:Refresh() end end
        end
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            local atan2 = math.atan2 or math.atan
            db.minimapAngle = math.deg(atan2(py / scale - my, px / scale - mx))
            PlaceMinimapButton()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Squared Away", 1, 1, 1)
        if ns.ArcAktiv and ns.ArcHidden then
            GameTooltip:AddLine(ns.ArcHidden() and L["Left-click: show the arcs"] or L["Left-click: hide the arcs"], 0.8, 0.8, 0.8)
        else
            GameTooltip:AddLine(db.barHidden and L["Left-click: show the bar"] or L["Left-click: hide the bar"], 0.8, 0.8, 0.8)
        end
        GameTooltip:AddLine(L["Right-click: settings"], 0.8, 0.8, 0.8)
        GameTooltip:AddLine(L["Drag: move this button"], 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mmButton = b
    MinimapIcon()
    PlaceMinimapButton()
    MinimapButtonShown()
end

local ToggleShopping, ShopEvent, SaveShopListSoon

do
----------------------------------------------------------------------
-- Shopping list: what to buy at the auction house, mailable to another
-- character. The list is saved account-wide, so a non-hunter auction
-- house character on the same account sees it too.
----------------------------------------------------------------------

local SHOP_ROWS = 10
local SHOP_DEFAULTS = { food = 20, boost = 10, stat = 5, stone = 5 }
local mailOpen, shopAuto = false, false

-- the saved data: db on a hunter, the same split table on other characters
local function SDB() return db or ns.KontoUndChar() end

local function ShopTarget(key)
    local d = SDB()
    local t = (d and d.shopTargets) or {}
    return t[key] or SHOP_DEFAULTS[key]
end

-- Builds the list for this character (every class, with its own stats).
-- Counts by value: everything in the bags that is as good as the best item
-- for your level counts towards the target, not just that one item.
-- Weaker or useless buff items go on a separate list to sell.
local function BuildShoppingList()
    if not db then return end
    local level = UnitLevel("player")
    local lines, sell = {}, {}
    local function add(id, need, merge)
        if not id or need <= 0 then return end
        for _, l in ipairs(lines) do
            if l.id == id then
                l.need = merge == "max" and math.max(l.need, need) or l.need + need
                return
            end
        end
        lines[#lines + 1] = { id = id, need = need, name = (GetItemInfoFn(id)) or (L["item"] .. " " .. id) }
    end

    -- what is in the bags: id -> count
    local bag = {}
    do
        local numSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
        local itemID = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
        for b = 0, ns.LAST_BAG do
            for slot = 1, (numSlots(b) or 0) do
                local id = itemID(b, slot)
                if id and not bag[id] then bag[id] = GetItemCountFn(id) or 0 end
            end
        end
    end
    local function MinLevel(id, info)
        local _, _, _, _, minLevel = GetItemInfoFn(id)
        return minLevel or info.lvl or 0
    end
    local function Sell(id, n, useless)
        if n > 0 then
            sell[#sell + 1] = { id = id, count = n, useless = useless or nil,
                name = (GetItemInfoFn(id)) or (L["item"] .. " " .. id) }
        end
    end

    -- food: same level and same use as the best food counts, weaker is sold
    local bestFood = Best("food")
    local foodLvl = bestFood and MinLevel(bestFood, db.items[bestFood]) or 0
    local foodScore = bestFood and FoodScore(bestFood) or 0
    local haveFood = 0
    -- agility elixir or scroll: the same agility counts, whichever it is
    -- (only for classes that want agility)
    local willAgi = ns.KlasseWill("agility")
    local bestBoost = willAgi and BestBoost(true) or nil
    local boostAmt = bestBoost and BoostAmount(bestBoost) or 0
    local haveBoost = 0
    -- stat buffs, per stat
    local bestStat, statAmt, haveStat = {}, {}, {}
    for _, st in ipairs(ns.SCROLL_STATS) do
        local id = ns.KlasseWill(st.key) and BestScroll(st.key, true) or nil
        bestStat[st.key] = id
        statAmt[st.key] = id and ScrollAmount(id, st.key) or 0
        haveStat[st.key] = 0
    end
    -- stones: best per weapon type
    local edge = MeleeEdge()
    local function StoneValue(id) return AmmoLevel(id) * 1000 + (db.items[id].ilvl or 0) end
    local bestStoneVal = {}
    for _, e in ipairs({ "sharp", "blunt" }) do
        local id = BestStone(e, true)
        bestStoneVal[e] = id and StoneValue(id) or 0
    end
    local haveStone = 0
    -- kits: weaker than the weakest best kit of your equipped slots is sold
    local kitFloor
    for _, ks in ipairs(ns.KIT_SLOTS) do
        local link = GetInventoryItemLink("player", ks.slot)
        if link then
            local _, _, _, itemLevel = GetItemInfoFn(link)
            local _, armor = BestKitFor(itemLevel)
            if armor and (not kitFloor or armor < kitFloor) then kitFloor = armor end
        end
    end

    for id, n in pairs(bag) do
        local info = db.items[id]
        if info and n > 0 and MinLevel(id, info) <= level then
            if info.kind == "food" then
                local score = FoodScore(id)
                if score == 0 then
                    Sell(id, n, true)
                elseif bestFood and score >= foodScore then
                    haveFood = haveFood + n
                else
                    Sell(id, n)
                end
            elseif info.kind == "boost" then
                if not willAgi then
                    Sell(id, n, true)
                elseif BoostAmount(id) >= boostAmt then haveBoost = haveBoost + n else Sell(id, n) end
            elseif info.kind == "scroll" then
                local useful, forClass = false, false
                for _, st in ipairs(ns.SCROLL_STATS) do
                    if HasStat(info, st.key) and ns.KlasseWill(st.key) then
                        forClass = true
                        if ScrollAmount(id, st.key) >= statAmt[st.key] then
                            haveStat[st.key] = haveStat[st.key] + n
                            useful = true
                        end
                    end
                end
                if not forClass then Sell(id, n, true) elseif not useful then Sell(id, n) end
            elseif info.kind == "stone" and info.sub then
                if StoneValue(id) < (bestStoneVal[info.sub] or 0) then
                    Sell(id, n)
                elseif info.sub == edge then
                    haveStone = haveStone + n
                end
            elseif info.kind == "kit" then
                if not KitUseful(id) then
                    Sell(id, n, true)
                elseif kitFloor and (KitArmor(id) or 0) < kitFloor then
                    Sell(id, n)
                end
            end
        end
    end

    add(bestFood, ShopTarget("food") - haveFood)
    add(bestBoost, ShopTarget("boost") - haveBoost)
    for _, st in ipairs(ns.SCROLL_STATS) do
        add(bestStat[st.key], ShopTarget("stat") - haveStat[st.key], "max") -- one elixir can cover two stats
    end
    -- armor kits: one per slot without a kit or with a weaker one
    local missing, weaker, perSlot = KitStatus()
    local kitNeed = {}
    for _, list in ipairs({ missing, weaker }) do
        for _, label in ipairs(list) do
            local id = perSlot[label]
            if id then kitNeed[id] = (kitNeed[id] or 0) + 1 end
        end
    end
    for id, n in pairs(kitNeed) do add(id, math.max(0, n - (GetItemCountFn(id) or 0))) end
    -- sharpening stone, only if that icon is on (the weapon icon at the arc)
    local steinAn = Shown("stone")
    if ns.ArcSymbolAn then steinAn = ns.ArcSymbolAn("stein") end
    if edge and steinAn then
        add(BestStone(edge, true), ShopTarget("stone") - haveStone)
    end

    table.sort(sell, function(a, b) return a.name < b.name end)
    db.shopList = { char = UnitName("player"), level = level, time = time(), lines = lines, sell = sell }
    return db.shopList
end

-- Saves the list a few seconds after the bags change. Not at logout: by
-- then the game has already emptied the bag data, so every count would be 0.
local shopSavePending = false
function SaveShopListSoon()
    if shopSavePending or not db then return end
    shopSavePending = true
    C_Timer.After(3, function()
        shopSavePending = false
        if InCombatLockdown() then SaveShopListSoon() return end
        BuildShoppingList()
    end)
end

local shop = CreateFrame("Frame", "SquaredAwayShopping", UIParent,
    BackdropTemplateMixin and "BackdropTemplate" or nil)
shop:SetSize(360, 690)
shop:SetPoint("CENTER", 220, 0)
shop:SetFrameStrata("DIALOG")
shop:SetMovable(true)
shop:EnableMouse(true)
shop:RegisterForDrag("LeftButton")
shop:SetScript("OnDragStart", shop.StartMoving)
shop:SetScript("OnDragStop", shop.StopMovingOrSizing)
shop:SetClampedToScreen(true)
Flat(shop, { 0.06, 0.07, 0.09, 0.97 }, { 0.22, 0.26, 0.32, 1 })
shop:Hide()
tinsert(UISpecialFrames, "SquaredAwayShopping")

do
    local bar = shop:CreateTexture(nil, "ARTWORK")
    bar:SetColorTexture(0.10, 0.12, 0.15, 1)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(36)
    local line = shop:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.7)
    line:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
    line:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT")
    line:SetHeight(1)
    local t = shop:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("LEFT", bar, "LEFT", 14, 0)
    t:SetTextColor(1, 1, 1)
    t:SetText(L["Shopping list"])
    local x = CreateFrame("Button", nil, shop)
    x:SetSize(28, 28)
    x:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
    x.text = x:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    x.text:SetPoint("CENTER")
    x.text:SetText("X")
    x.text:SetTextColor(0.6, 0.6, 0.6)
    x:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
    x:SetScript("OnLeave", function(self) self.text:SetTextColor(0.6, 0.6, 0.6) end)
    x:SetScript("OnClick", function() shop:Hide() end)
end

shop.sub = shop:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
shop.sub:SetPoint("TOPLEFT", 16, -46)
shop.sub:SetWidth(328)
shop.sub:SetJustifyH("LEFT")

shop.rows = {}
for i = 1, SHOP_ROWS do
    local r = CreateFrame("Button", nil, shop)
    r:SetSize(328, 22)
    r:SetPoint("TOPLEFT", 16, -64 - (i - 1) * 22)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT")
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.name:SetWidth(250)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.need = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    r.need:SetPoint("RIGHT", -2, 0)
    r:SetScript("OnEnter", function(self)
        if not self.id then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink("item:" .. self.id)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    shop.rows[i] = r
end
shop.empty = shop:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
shop.empty:SetPoint("TOPLEFT", 16, -70)
shop.empty:SetText(L["Nothing to buy: everything is stocked."])

-- targets (only on the hunter)
shop.targets = CreateFrame("Frame", nil, shop)
shop.targets:SetPoint("TOPLEFT", 0, -290)
shop.targets:SetSize(360, 110)
do
    local h = shop.targets:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("TOPLEFT", 18, 0)
    h:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
    h:SetText(L["How many to carry"]:upper())
    local line = shop.targets:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.22, 0.26, 0.32, 1)
    line:SetHeight(1)
    line:SetPoint("LEFT", h, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", shop.targets, "RIGHT", -18, 0)
end
shop.steppers = {}
local function Stepper(label, key, col, row, step, maxV)
    local f = CreateFrame("Frame", nil, shop.targets)
    f:SetSize(160, 24)
    f:SetPoint("TOPLEFT", 18 + col * 170, -18 - row * 28)
    local text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT")
    text:SetText(label)
    local value = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    value:SetPoint("RIGHT", -26, 0)
    value:SetWidth(30)
    local function btn(sign, x)
        local b = FlatButton(f, sign, 22)
        b:SetHeight(20)
        b:SetPoint("RIGHT", x, 0)
        b:SetScript("OnClick", function()
            if not db then return end
            db.shopTargets = db.shopTargets or {}
            local v = ShopTarget(key) + (sign == "+" and step or -step)
            db.shopTargets[key] = math.min(maxV, math.max(0, v))
            shop:Refresh()
        end)
    end
    btn("-", -58)
    btn("+", 0)
    f.Refresh = function() value:SetText(ShopTarget(key)) end
    shop.steppers[#shop.steppers + 1] = f
end
Stepper(L["Food"], "food", 0, 0, 5, 60)
Stepper(L["Agility"], "boost", 1, 0, 1, 20)
Stepper(L["Stat buffs"], "stat", 0, 1, 1, 20)
Stepper(L["Sharpening stone"], "stone", 1, 1, 1, 20)
local targetsNote = shop.targets:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
targetsNote:SetPoint("TOPLEFT", 18, -78)
targetsNote:SetWidth(324)
targetsNote:SetJustifyH("LEFT")
targetsNote:SetText(L["Stat buffs: per stat. Armor kits: one per slot that needs one."])

-- items to sell: weaker or useless buff items in the hunter's bags
shop.sellRows = {}
do
    local h = shop:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("TOPLEFT", 18, -410)
    h:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
    h:SetText(L["Sell (vendor or auction house)"]:upper())
    local line = shop:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.22, 0.26, 0.32, 1)
    line:SetHeight(1)
    line:SetPoint("LEFT", h, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", shop, "RIGHT", -18, 0)
    shop.sellHead = h
    for i = 1, 6 do
        local r = CreateFrame("Button", nil, shop)
        r:SetSize(328, 22)
        r:SetPoint("TOPLEFT", 16, -426 - (i - 1) * 22)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT")
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.name:SetWidth(250)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.need = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        r.need:SetPoint("RIGHT", -2, 0)
        r:SetScript("OnEnter", function(self)
            if not self.id then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink("item:" .. self.id)
            GameTooltip:AddLine(self.useless and L["No use for a hunter."] or L["Weaker than what you should use at your level."], 1, 0.82, 0)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        shop.sellRows[i] = r
    end
    shop.sellEmpty = shop:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    shop.sellEmpty:SetPoint("TOPLEFT", 18, -430)
    shop.sellEmpty:SetText(L["Nothing to sell."])
    shop.sellMore = shop:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    shop.sellMore:SetPoint("TOPLEFT", 18, -560)
end

-- Sell everything on the sell list to the open vendor, one slot at a time.
-- Items without a vendor price stay in the bags (for the auction house).
do
    local selling = false
    local function SellPrice(id) return select(11, GetItemInfoFn(id)) or 0 end
    local function SellableSlots()
        local list = BuildShoppingList()
        local want = {}
        for _, l in ipairs((list and list.sell) or {}) do want[l.id] = true end
        local slots, items, copper = {}, 0, 0
        for bag = 0, ns.LAST_BAG do
            for slot = 1, NumSlots(bag) do
                local id, count = SlotInfo(bag, slot)
                if id and want[id] and SellPrice(id) > 0 then
                    slots[#slots + 1] = { bag = bag, slot = slot, id = id }
                    items = items + (count or 1)
                    copper = copper + SellPrice(id) * (count or 1)
                end
            end
        end
        return slots, items, copper
    end

    local function SellAll()
        if selling or not merchantOpen or not db then return end
        local slots = SellableSlots()
        if #slots == 0 then return end
        selling = true
        local use = (C_Container and C_Container.UseContainerItem) or UseContainerItem
        local i = 0
        local function Next()
            i = i + 1
            local e = slots[i]
            if not e or not merchantOpen then
                selling = false
                C_Timer.After(0.5, function() if shop:IsShown() then shop:Refresh() end end)
                return
            end
            if SlotInfo(e.bag, e.slot) == e.id then use(e.bag, e.slot) end
            C_Timer.After(0.2, Next)
        end
        Next()
    end

    StaticPopupDialogs["SQUAREDAWAY_SELL"] = {
        text = "%s",
        button1 = L["Sell"],
        button2 = CANCEL or "Cancel",
        OnAccept = SellAll,
        timeout = 0,
        whileDead = false,
        hideOnEscape = true,
        preferredIndex = 3,
    }

    local btn = FlatButton(shop, L["Sell all at vendor"], 150)
    btn:SetHeight(22)
    btn:SetPoint("TOPRIGHT", -18, -556)
    btn:SetScript("OnClick", function()
        if selling or not merchantOpen or not db then return end
        local slots, items, copper = SellableSlots()
        if #slots == 0 then
            Print(L["Nothing on the sell list that this vendor buys."])
            return
        end
        StaticPopup_Show("SQUAREDAWAY_SELL", L["Sell %d items from the sell list to this vendor for %s?"]:format(items, MoneyText(copper))
            .. "\n\n" .. L["Items without a vendor price stay in your bags for the auction house."])
    end)
    shop.sellBtn = btn
    shop.SellableSlots = SellableSlots
end

-- recipient and mail button
local mailLabel = shop:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
mailLabel:SetPoint("BOTTOMLEFT", 18, 84)
mailLabel:SetText(L["Mail to:"])
local recipient = CreateFrame("EditBox", nil, shop, BackdropTemplateMixin and "BackdropTemplate" or nil)
recipient:SetSize(170, 24)
recipient:SetPoint("LEFT", mailLabel, "RIGHT", 10, 0)
Flat(recipient, { 0.10, 0.12, 0.15, 1 }, { 0.35, 0.40, 0.48, 1 })
recipient:SetFontObject("GameFontHighlight")
recipient:SetTextInsets(8, 8, 0, 0)
recipient:SetAutoFocus(false)
recipient:SetMaxLetters(48)
recipient:SetScript("OnEscapePressed", recipient.ClearFocus)
recipient:SetScript("OnEnterPressed", recipient.ClearFocus)
recipient:SetScript("OnTextChanged", function(self, user)
    local d = SDB()
    if user and d then d.shopRecipient = self:GetText():match("^%s*(.-)%s*$") end
end)
local mailBtn = FlatButton(shop, L["Fill mail"], 150)
mailBtn:SetPoint("BOTTOMLEFT", 18, 18)
local mailNote = shop:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
mailNote:SetPoint("BOTTOMLEFT", 18, 54)
mailNote:SetWidth(324)
mailNote:SetJustifyH("LEFT")

-- Save the list now, so other characters on the account get it.
local saveBtn = FlatButton(shop, L["Save list"], 150)
saveBtn:SetPoint("BOTTOMRIGHT", -18, 18)
saveBtn:SetScript("OnClick", function()
    if not db then return end
    shop:Refresh()
    mailNote:SetText(L["Saved. Your other characters see it after you log out or /reload."])
end)

-- Mail text in parts that fit the mail body.
local function MailParts(list)
    local maxLen = (SendMailBodyEditBox and SendMailBodyEditBox.GetMaxLetters and SendMailBodyEditBox:GetMaxLetters()) or 0
    if maxLen <= 0 then maxLen = 500 end
    local parts, cur = {}, ""
    for _, l in ipairs(list.lines) do
        local line = l.need .. "x " .. l.name .. "\n"
        if #cur + #line > maxLen - 10 and cur ~= "" then
            parts[#parts + 1] = cur
            cur = ""
        end
        cur = cur .. line
    end
    if cur ~= "" then parts[#parts + 1] = cur end
    return parts
end

local function FillMail()
    local d = SDB()
    local list = d and d.shopList
    if not mailOpen or not list or #list.lines == 0 then return end
    local to = d.shopRecipient or ""
    if to == "" then
        mailNote:SetText(L["Enter a recipient first."])
        return
    end
    shop.parts = shop.parts or MailParts(list)
    shop.part = shop.part or 1
    local n, i = #shop.parts, shop.part
    if MailFrameTab2 and MailFrameTab2.Click then MailFrameTab2:Click() end
    if SendMailNameEditBox then SendMailNameEditBox:SetText(to) end
    if SendMailSubjectEditBox then
        SendMailSubjectEditBox:SetText(L["Shopping list"] .. " (" .. (list.char or "") .. ")"
            .. (n > 1 and (" " .. i .. "/" .. n) or ""))
    end
    if SendMailBodyEditBox then SendMailBodyEditBox:SetText(shop.parts[i]) end
    mailNote:SetText(L["Check the mail and press Send."])
end
mailBtn:SetScript("OnClick", FillMail)

function shop:Refresh()
    local d = SDB()
    if not d then return end
    local list = d.shopList
    if db then list = BuildShoppingList() end
    shop.parts, shop.part = nil, nil
    local lines = list and list.lines or {}
    for i, r in ipairs(shop.rows) do
        local l = lines[i]
        r.id = l and l.id
        if l then
            r.icon:SetTexture(GetItemIconFn(l.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
            r.name:SetText((GetItemInfoFn(l.id)) or l.name)
            r.need:SetText(l.need .. "x")
            r:Show()
        else
            r:Hide()
        end
    end
    shop.empty:SetShown(list ~= nil and #lines == 0)
    if not list then
        shop.sub:SetText(L["No list yet. Log in with your hunter once."])
    elseif db then
        shop.sub:SetText(L["For level %d. What is in your bags is already subtracted."]:format(list.level or UnitLevel("player")))
    else
        local mins = math.floor((time() - (list.time or time())) / 60)
        shop.sub:SetText(L["From %s (level %d), %d min ago."]:format(list.char or "?", list.level or 0, mins))
    end
    if #lines > SHOP_ROWS then
        shop.sub:SetText(shop.sub:GetText() .. " " .. L["(%d more in the mail)"]:format(#lines - SHOP_ROWS))
    end
    local sell = (list and list.sell) or {}
    for i, r in ipairs(shop.sellRows) do
        local l = sell[i]
        r.id, r.useless = l and l.id, l and l.useless
        if l then
            r.icon:SetTexture(GetItemIconFn(l.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
            local name = (GetItemInfoFn(l.id)) or l.name
            r.name:SetText(l.useless and (name .. "  |cff8a94a3" .. L["(no use)"] .. "|r") or name)
            r.need:SetText(l.count .. "x")
            r:Show()
        else
            r:Hide()
        end
    end
    shop.sellEmpty:SetShown(list ~= nil and #sell == 0)
    local canSell = db ~= nil and merchantOpen and #sell > 0
    shop.sellBtn:SetShown(db ~= nil)
    shop.sellBtn:SetEnabled(canSell)
    shop.sellBtn:SetAlpha(canSell and 1 or 0.5)
    shop.sellMore:SetText(#sell > #shop.sellRows and L["(%d more)"]:format(#sell - #shop.sellRows) or "")
    shop.targets:SetShown(db ~= nil)
    if db then for _, st in ipairs(shop.steppers) do st:Refresh() end end
    if not recipient:HasFocus() then recipient:SetText(d.shopRecipient or "") end
    mailBtn:SetEnabled(mailOpen and #lines > 0)
    mailBtn:SetAlpha((mailOpen and #lines > 0) and 1 or 0.5)
    mailNote:SetText(mailOpen and "" or L["Open a mailbox to fill a mail."])
    saveBtn:SetShown(db ~= nil)
end
shop:SetScript("OnShow", function(self) self:Refresh() end)

function ToggleShopping()
    if shop:IsShown() then shop:Hide() return end
    if db then BuildShoppingList() end
    shopAuto = false
    shop:Show()
end

-- At a mailbox or the auction house the list opens next to it by itself
-- (if there is something on it) and closes again with it.
local function ShopAutoOpen(anchor)
    local d = SDB()
    if db then BuildShoppingList() end
    local list = d and d.shopList
    if not list or (#list.lines == 0 and #(list.sell or {}) == 0) then return end
    if not shop:IsShown() then
        shopAuto = true
        shop:ClearAllPoints()
        if anchor and anchor:IsShown() then
            shop:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 12, 0)
        else
            shop:SetPoint("CENTER", 220, 0)
        end
        shop:Show()
    else
        shop:Refresh()
    end
end

local function ShopAutoClose()
    if shopAuto then shop:Hide() end
    shopAuto = false
end

function ShopEvent(event)
    if event == "MAIL_SHOW" then
        mailOpen = true
        if not (SDB() and SDB().shopAutoAus) then ShopAutoOpen(MailFrame) end
    elseif event == "MAIL_CLOSED" then
        mailOpen = false
        if shop:IsShown() then shop:Refresh() end
        ShopAutoClose()
    elseif event == "MAIL_SEND_SUCCESS" then
        if shop.parts and shop.part and shop.part < #shop.parts then
            shop.part = shop.part + 1
            mailNote:SetText(L["Part %d of %d: press Fill mail again."]:format(shop.part, #shop.parts))
        end
    elseif event == "MERCHANT_SHOW" then
        if db and #(shop.SellableSlots()) > 0 and not (SDB() and SDB().shopHaendlerAus) then
            ShopAutoOpen(MerchantFrame)
        elseif shop:IsShown() then
            shop:Refresh()
        end
    elseif event == "MERCHANT_CLOSED" then
        if shop:IsShown() then shop:Refresh() end
        ShopAutoClose()
    elseif event == "AUCTION_HOUSE_SHOW" then
        if not (SDB() and SDB().shopAutoAus) then ShopAutoOpen(AuctionHouseFrame or AuctionFrame) end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ShopAutoClose()
    end
end

end -- shopping list

-- Entry in Esc > Options > AddOns: a short page with a button that opens
-- the Squared Away window.
local function RegisterOptions()
    local panel = CreateFrame("Frame")
    panel.name = "Squared Away"
    local t = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    t:SetText("Squared Away")
    local d = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -10)
    d:SetText(L["All settings are in the Squared Away window."])
    local b = FlatButton(panel, L["Open settings"], 200)
    b:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -14)
    b:SetScript("OnClick", function()
        if ns.ArcAktiv and ns.ArcSettings then ns.ArcSettings() return end
        settings:SetFrameStrata("FULLSCREEN_DIALOG")
        settings:Show()
    end)
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, "Squared Away")
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

-- The database window and the shopping list live in do-blocks, so their
-- many helper names do not count towards Lua's limit of 200 locals per file.
local ICON_TAB, OpenDB, ToggleDB

do
----------------------------------------------------------------------
-- Database window (/sqa db, settings button, shift + right-click an icon)
-- Lists all known food, kits and elixirs/scrolls sorted by level.
----------------------------------------------------------------------

local DB_TABS = {
    { key = "food",  label = L["Food"],        noun = L["food"] },
    { key = "kit",   label = L["Armor kits"],  noun = L["armor kits"] },
    { key = "boost", label = L["Agility"],     noun = L["agility elixirs or scrolls"] },
    { key = "scroll", label = L["Stat buffs"], noun = L["stat buffs"] },
}
local DB_SEEDS = { food = "SEED_FOOD", kit = "SEED_KITS", boost = "SEED_BOOSTS", scroll = "SEED_SCROLLS" }
ICON_TAB = { food = "food", kits = "kit", kit = "kit", boost = "boost",
    scrolls = "scroll", scroll = "scroll" }
local ROW_H = 36
local LIST_W = 384
local QualityColor = (C_Item and C_Item.GetItemQualityColor) or GetItemQualityColor

local dbTab = "food"

local dbWin = CreateFrame("Frame", "SquaredAwayDatabase", UIParent,
    BackdropTemplateMixin and "BackdropTemplate" or nil)
dbWin:SetSize(440, 500)
dbWin:SetPoint("CENTER")
dbWin:SetFrameStrata("DIALOG")
dbWin:SetMovable(true)
dbWin:EnableMouse(true)
dbWin:RegisterForDrag("LeftButton")
dbWin:SetScript("OnDragStart", dbWin.StartMoving)
dbWin:SetScript("OnDragStop", dbWin.StopMovingOrSizing)
dbWin:SetClampedToScreen(true)
if dbWin.SetBackdrop then
    dbWin:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
end
dbWin:Hide()
tinsert(UISpecialFrames, "SquaredAwayDatabase") -- Escape closes it

local dbTitle = dbWin:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
dbTitle:SetPoint("TOP", 0, -18)
dbTitle:SetText(L["Squared Away: Database"])

local dbClose = CreateFrame("Button", nil, dbWin, "UIPanelCloseButton")
dbClose:SetPoint("TOPRIGHT", -6, -6)

local tabButtons = {}
local tabX = 18
for i, t in ipairs(DB_TABS) do
    local b = CreateFrame("Button", nil, dbWin, "UIPanelButtonTemplate")
    b:SetText(t.label)
    -- width follows the text, so longer translations fit
    local fs = b.GetFontString and b:GetFontString()
    local w = math.max(70, math.min(110, ((fs and fs:GetStringWidth()) or 70) + 18))
    b:SetSize(w, 22)
    b:SetPoint("TOPLEFT", tabX, -44)
    tabX = tabX + w + 3
    b.key = t.key
    b:SetScript("OnClick", function()
        dbTab = t.key
        RefreshDB()
    end)
    tabButtons[i] = b
end

local scroll = CreateFrame("ScrollFrame", "SquaredAwayDatabaseScroll", dbWin, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 18, -74)
scroll:SetPoint("BOTTOMRIGHT", -38, 112)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(LIST_W, 1)
scroll:SetScrollChild(content)

local footer = dbWin:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
footer:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", 0, -10)
footer:SetWidth(404)
footer:SetJustifyH("LEFT")
footer:SetJustifyV("TOP")

local dbCredit = dbWin:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
dbCredit:SetPoint("BOTTOMLEFT", 18, 16)
dbCredit:SetWidth(404)
dbCredit:SetJustifyH("LEFT")
dbCredit:SetText(CREDIT .. (ns.DATA_BUILD and (", " .. L["game build %s"]:format(ns.DATA_BUILD)) or ""))

local rows = {}

local function GetRow(i)
    if rows[i] then return rows[i] end
    local row = CreateFrame("Button", nil, content)
    row:SetSize(LIST_W, ROW_H)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(1, 0.82, 0, 0.12)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(30, 30)
    row.icon:SetPoint("LEFT", 2, 0)

    row.mark = row:CreateTexture(nil, "OVERLAY")
    row.mark:SetSize(16, 16)
    row.mark:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 4, -4)
    row.mark:SetTexture(CHECK)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -1)
    row.name:SetWidth(LIST_W - 150)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.detail:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 1)
    row.detail:SetWidth(LIST_W - 120)
    row.detail:SetJustifyH("LEFT")
    row.detail:SetWordWrap(false)

    row.level = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.level:SetPoint("TOPRIGHT", -6, -5)
    row.level:SetJustifyH("RIGHT")

    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.count:SetPoint("BOTTOMRIGHT", -6, 5)
    row.count:SetJustifyH("RIGHT")
    row.count:SetTextColor(0.5, 1, 0.5)

    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink("item:" .. self.id)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self)
        if IsShiftKeyDown() then
            local _, link = GetItemInfoFn(self.id)
            if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        end
    end)

    rows[i] = row
    return row
end

local function ReqLevel(id, info)
    local _, _, _, _, minLevel = GetItemInfoFn(id)
    return minLevel or info.lvl or 0
end

local FOOD_WORDS = {
    [3] = L["agility or attack power"],
    [2] = L["stamina or crit"],
    [1] = L["intellect or armor"],
    [0] = L["not useful for hunters"],
}

-- Short second line for a row, and whether the item is useful for you.
local function RowDetail(kind, id, info)
    if kind == "food" then
        local score = FoodScore(id)
        return FOOD_WORDS[score] or "", score > 0
    elseif kind == "kit" then
        if not KitUseful(id) then return L["spell power, not for hunters"], false end
        local parts = {}
        local armor = KitArmor(id)
        if armor then parts[#parts + 1] = L["+%d armor"]:format(armor) end
        local minIlvl = KitMinIlvl(id)
        if minIlvl > 0 then parts[#parts + 1] = L["items of level %d+"]:format(minIlvl) end
        return table.concat(parts, ", "), true
    elseif kind == "scroll" then
        local parts = {}
        for _, st in ipairs(ns.SCROLL_STATS) do
            if HasStat(info, st.key) then
                local amount = ScrollAmount(id, st.key)
                parts[#parts + 1] = (amount > 0 and ("+" .. amount .. " ") or "") .. st.label:lower()
            end
        end
        parts[#parts + 1] = info.sub == "elixir" and L["elixir"] or L["scroll"]
        return table.concat(parts, ", "), true
    else
        local amount = BoostAmount(id)
        local sub = info.sub == "scroll" and L["scroll"] or L["elixir"]
        return (amount > 0 and (L["+%d agility"]:format(amount) .. ", " .. sub) or sub), true
    end
end

-- Items that are suggested right now (for kits: the best kit per slot).
local function SuggestedSet(kind)
    local set = {}
    if kind == "food" then
        local id = Best("food")
        if id then set[id] = true end
    elseif kind == "kit" then
        local _, _, perSlot = KitStatus()
        for key, v in pairs(perSlot) do
            if not key:find("#", 1, true) then set[v] = true end
        end
        if not next(set) then
            local id = Best("kit")
            if id then set[id] = true end
        end
    elseif kind == "scroll" then
        for _, s in ipairs(ns.SCROLL_STATS) do
            local id = BestScroll(s.key)
            if id then set[id] = true end
        end
    else
        local id = BestBoost()
        if id then set[id] = true end
    end
    return set
end

-- "No new food known for levels 21-30, 46-50." in steps of 5 levels.
local function GapText(levels, noun)
    local maxLevel = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
    local ranges, from, to = {}, nil, nil
    for start = 1, maxLevel, 5 do
        local stop = math.min(start + 4, maxLevel)
        local found = false
        for lvl = start, stop do
            if levels[lvl] then found = true break end
        end
        if found then
            if from then
                ranges[#ranges + 1] = from .. "-" .. to
                from = nil
            end
        else
            from = from or start
            to = stop
        end
    end
    if from then ranges[#ranges + 1] = from .. "-" .. to end
    if #ranges == 0 then return nil end
    return L["No new %s known for levels %s."]:format(noun, table.concat(ranges, ", "))
end

RefreshDB = function()
    if not db or not dbWin:IsShown() then return end

    local tab = DB_TABS[1]
    for _, t in ipairs(DB_TABS) do
        if t.key == dbTab then tab = t end
    end
    for _, b in ipairs(tabButtons) do
        if b.key == dbTab then b:LockHighlight() else b:UnlockHighlight() end
    end

    local list = {}
    for id, info in pairs(db.items) do
        if info and info.kind == dbTab then
            list[#list + 1] = {
                id = id, info = info, lvl = ReqLevel(id, info),
                name = (GetItemInfoFn(id)) or (L["item"] .. " " .. id),
            }
        end
    end
    table.sort(list, function(a, b)
        if a.lvl ~= b.lvl then return a.lvl < b.lvl end
        return a.name < b.name
    end)

    local level = UnitLevel("player")
    local suggested = SuggestedSet(dbTab)
    local levels, later = {}, 0

    for i, e in ipairs(list) do
        local row = GetRow(i)
        row.id = e.id
        row.icon:SetTexture(GetItemIconFn(e.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.name:SetText(e.name)
        local _, _, quality = GetItemInfoFn(e.id)
        local r, g, bl = 1, 1, 1
        if quality and QualityColor then r, g, bl = QualityColor(quality) end
        row.name:SetTextColor(r or 1, g or 1, bl or 1)

        local detail, useful = RowDetail(dbTab, e.id, e.info)
        row.detail:SetText(detail)
        if useful then levels[math.max(1, e.lvl)] = true end

        if e.lvl > level then
            row.level:SetText(L["from level %d"]:format(e.lvl))
            later = later + 1
        elseif e.lvl <= 1 then
            row.level:SetText(L["any level"])
        else
            row.level:SetText(L["level %d"]:format(e.lvl))
        end

        local count = GetItemCountFn(e.id) or 0
        row.count:SetText(count > 0 and L["%d in bags"]:format(count) or "")

        local isSuggested = suggested[e.id] and true or false
        row.mark:SetShown(isSuggested)
        row.bg:SetShown(isSuggested)
        row:SetAlpha((e.lvl > level or not useful) and 0.45 or 1)
        row:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    content:SetHeight(math.max(1, #list * ROW_H))

    local notes = {}
    if #list == 0 then
        notes[#notes + 1] = L["Nothing known yet. Hover over items or visit a vendor."]
    else
        notes[#notes + 1] = L["%d known, %d usable at your level. Check mark = current suggestion."]:format(#list, #list - later)
    end
    local gap = GapText(levels, tab.noun)
    if gap then notes[#notes + 1] = gap end
    local notLoaded = 0
    for _, id in ipairs(ns[DB_SEEDS[dbTab]]) do
        if not GetItemInfoFn(id) then notLoaded = notLoaded + 1 end
    end
    if notLoaded > 0 then
        notes[#notes + 1] = L["%d items still loading from the game."]:format(notLoaded)
    end
    notes[#notes + 1] = L["Shift-click a row to link the item in chat."]
    footer:SetText(table.concat(notes, "\n"))
end

function OpenDB(tab)
    if tab then dbTab = tab end
    -- ask the game again for items it has not sent yet
    for _, key in pairs(DB_SEEDS) do
        for _, id in ipairs(ns[key]) do
            if not GetItemInfoFn(id) and RequestLoad then RequestLoad(id) end
        end
    end
    dbWin:Show()
    RefreshDB()
end

function ToggleDB(tab)
    if dbWin:IsShown() and (not tab or tab == dbTab) then
        dbWin:Hide()
    else
        OpenDB(tab)
    end
end
end -- database window

----------------------------------------------------------------------
-- Info window (/sqa info, "Info" button in the settings): what each icon
-- on the bar means. Built the first time it opens.
----------------------------------------------------------------------
do
    local YELLOW = "|cffffd100"
    local RED = "|cffff4040"
    local INFO = {
        { key = "food", name = L["Food"],
          text = L["Shows whether you are Well Fed and how many minutes are left. Hover for the best food for your level and how many you carry."],
          red = L["not Well Fed."] },
        { key = "kits", name = L["Armor kits"],
          text = L["Checks chest, legs, hands and feet. Hover to see which slot needs a kit."],
          yellow = L["a slot has a weaker kit than you could use."],
          red = L["a slot has no kit."] },
        { key = "boost", name = L["Agility"],
          text = L["An agility elixir or scroll, with countdown. The two do not stack, so only one is suggested."],
          red = L["none active."] },
        { key = "scrolls", name = L["Stat buffs"],
          text = L["Stamina, Strength, Armor and Intellect, each from a scroll or an elixir. The icon counts them, for example 3/4. Fortitude and Arcane Intellect from other players count too."],
          yellow = L["some active."],
          red = L["none active."] },
        { key = "ammo", name = L["Ammo"],
          text = L["Arrows or bullets you carry and how full your quiver is. At a vendor the icon shows +N: left-click buys the best ammo for your level to fill the quiver."],
          yellow = L["under half full, or no quiver."],
          red = L["under 200, or under 15%."] },
        { key = "stone", name = L["Sharpening stone"],
          text = L["Sharpening stone or weightstone on your melee weapon, with countdown. Off by default: switch it on in the settings."],
          red = L["none on the weapon."] },
        { key = "pet", name = L["Pet"],
          text = L["Your pet's mood."],
          yellow = L["content."],
          red = L["unhappy, dead or not summoned."] },
    }
    local W, H = 420, 560
    local TEXT_W = W - 36 - 24 - 44 -- margins, scroll bar, icon

    local win = CreateFrame("Frame", "SquaredAwayInfo", UIParent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    win:SetSize(W, H)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetClampedToScreen(true)
    Flat(win, { 0.06, 0.07, 0.09, 0.97 }, { 0.22, 0.26, 0.32, 1 })
    win:Hide()
    tinsert(UISpecialFrames, "SquaredAwayInfo") -- Escape closes it

    local bar = win:CreateTexture(nil, "ARTWORK")
    bar:SetColorTexture(0.10, 0.12, 0.15, 1)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(36)
    local line = win:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.7)
    line:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
    line:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT")
    line:SetHeight(1)
    local t = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("LEFT", bar, "LEFT", 14, 0)
    t:SetTextColor(1, 1, 1)
    t:SetText("Squared Away")
    local sub = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sub:SetPoint("LEFT", t, "RIGHT", 8, -1)
    sub:SetText(L["Info"])

    local x = CreateFrame("Button", nil, win)
    x:SetSize(28, 28)
    x:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
    x.text = x:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    x.text:SetPoint("CENTER")
    x.text:SetText("X")
    x.text:SetTextColor(0.6, 0.6, 0.6)
    x:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
    x:SetScript("OnLeave", function(self) self.text:SetTextColor(0.6, 0.6, 0.6) end)
    x:SetScript("OnClick", function() win:Hide() end)

    -- legend: the three marks
    local legend = {
        { CHECK, L["done"] },
        { WARN, L["could be better"] },
        { CROSS, L["missing"] },
    }
    local lx = 18
    for _, e in ipairs(legend) do
        local tex = win:CreateTexture(nil, "OVERLAY")
        tex:SetSize(16, 16)
        tex:SetTexture(e[1])
        tex:SetPoint("TOPLEFT", lx, -48)
        local fs = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", tex, "RIGHT", 4, 0)
        fs:SetText(e[2])
        lx = lx + 20 + math.max(60, fs:GetStringWidth()) + 16
    end
    local sep = win:CreateTexture(nil, "ARTWORK")
    sep:SetColorTexture(0.22, 0.26, 0.32, 1)
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", 18, -72)
    sep:SetPoint("TOPRIGHT", -18, -72)

    -- footer
    local foot = win:CreateTexture(nil, "ARTWORK")
    foot:SetColorTexture(0.10, 0.12, 0.15, 1)
    foot:SetPoint("BOTTOMLEFT", 1, 1)
    foot:SetPoint("BOTTOMRIGHT", -1, 1)
    foot:SetHeight(46)
    local hint = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", foot, "LEFT", 14, 0)
    hint:SetPoint("RIGHT", foot, "RIGHT", -14, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText(L["The bar hides in combat. Hover an icon for suggestions, right-click for the settings, shift + right-click for the database."])

    local sf = CreateFrame("ScrollFrame", "SquaredAwayInfoScroll", win, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 18, -80)
    sf:SetPoint("BOTTOMRIGHT", -40, 54)
    local body = CreateFrame("Frame", nil, sf)
    body:SetSize(W - 58, 1)
    sf:SetScrollChild(body)

    local rowsBuilt
    local function Build()
        local y = -4
        for i, e in ipairs(INFO) do
            local b
            for _, bb in ipairs(buttons) do if bb.key == e.key then b = bb.button end end
            local icon = body:CreateTexture(nil, "ARTWORK")
            icon:SetSize(32, 32)
            icon:SetPoint("TOPLEFT", 0, y)
            icon:SetTexture((b and (b.icon:GetTexture() or b.fallback)) or "Interface\\Icons\\INV_Misc_QuestionMark")
            e.icon, e.button = icon, b
            local name = body:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, 0)
            name:SetTextColor(1, 1, 1)
            e.nameFS = name
            local text = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            text:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
            text:SetWidth(TEXT_W)
            text:SetJustifyH("LEFT")
            text:SetSpacing(2)
            local s = e.text
            if e.yellow then s = s .. "\n" .. YELLOW .. L["Yellow:"] .. "|r " .. e.yellow end
            if e.red then s = s .. "\n" .. RED .. L["Red:"] .. "|r " .. e.red end
            text:SetText(s)
            text:SetTextColor(0.72, 0.76, 0.82)
            local h = math.max(32, 14 + 3 + text:GetStringHeight())
            y = y - h - 12
            if i < #INFO then
                local l = body:CreateTexture(nil, "ARTWORK")
                l:SetColorTexture(0.14, 0.16, 0.20, 1)
                l:SetHeight(1)
                l:SetPoint("TOPLEFT", 0, y + 6)
                l:SetPoint("TOPRIGHT", 0, y + 6)
            end
        end
        -- reminder boxes (aspect, pet on passive)
        local REMINDERS = {
            { title = L["No aspect active!"], color = { 1, 0.25, 0.25 },
              text = L["Flashes in the middle of the screen until you choose an aspect, also in combat. Stays away on flights and while you are dead."] },
            { title = L["Set your pet to Passive!"], color = { 1, 0.82, 0.1 },
              text = L["Flashes in a dungeon or raid while your pet is not on Passive, so it does not pull by mistake. Only out of combat."] },
        }
        for _, r in ipairs(REMINDERS) do
            local box = CreateFrame("Frame", nil, body, BackdropTemplateMixin and "BackdropTemplate" or nil)
            Flat(box, { 0.08, 0.09, 0.12, 1 }, { 0.22, 0.26, 0.32, 1 })
            box:SetPoint("TOPLEFT", 0, y - 4)
            box:SetWidth(W - 62)
            local a = box:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            a:SetPoint("TOP", 0, -10)
            a:SetTextColor(r.color[1], r.color[2], r.color[3])
            a:SetText(r.title)
            local ad = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            ad:SetPoint("TOP", a, "BOTTOM", 0, -6)
            ad:SetWidth(W - 90)
            ad:SetTextColor(0.72, 0.76, 0.82)
            ad:SetText(r.text)
            local bh = 10 + 18 + 6 + ad:GetStringHeight() + 12
            box:SetHeight(bh)
            y = y - 4 - bh - 4
        end
        body:SetHeight(-y + 8)
        rowsBuilt = true
    end

    win:SetScript("OnShow", function()
        if not rowsBuilt then Build() end
        for _, e in ipairs(INFO) do
            local b = e.button
            if b then e.icon:SetTexture(b.icon:GetTexture() or b.fallback) end
            local on = Shown(e.key)
            e.nameFS:SetText(e.name .. (on and "" or ("  |cff6b7480" .. L["(off)"] .. "|r")))
            e.icon:SetDesaturated(not on)
        end
    end)

    ns.ToggleInfo = function()
        if win:IsShown() then win:Hide() else win:Show() end
    end
end

dbBtn:SetScript("OnClick", function()
    if not db then return end
    settings:Hide()
    OpenDB()
end)
shopBtn:SetScript("OnClick", function()
    if not db then return end
    settings:Hide()
    ToggleShopping()
end)

-- Hint lines at the bottom of every icon tooltip. Right-click opens the
-- settings, shift + right-click the database at that icon's list.
for _, e in ipairs(buttons) do
    local b = e.button
    b:RegisterForClicks(e.key == "ammo" and "AnyUp" or "RightButtonUp")
    b:SetScript("OnClick", function(_, mouse)
        if mouse == "LeftButton" and e.key == "ammo" then
            BuyAmmo()
        elseif mouse == "RightButton" then
            if IsShiftKeyDown() then ToggleDB(ICON_TAB[e.key]) else ToggleSettings() end
        end
    end)
    b:HookScript("OnEnter", function()
        GameTooltip:AddLine(" ")
        if db and db.locked then
            GameTooltip:AddLine(L["Bar is locked"], 0.6, 0.6, 0.6)
        else
            GameTooltip:AddLine(L["Left-click and hold to move the bar"], 0.6, 0.6, 0.6)
        end
        GameTooltip:AddLine(L["Right-click for settings"], 0.6, 0.6, 0.6)
        GameTooltip:AddLine(L["Shift + right-click for the database"], 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
end

----------------------------------------------------------------------
-- Hover learning: any item tooltip you look at teaches the addon
----------------------------------------------------------------------

local function OnItemTooltip(tooltip)
    if tooltip == scanTip or not db then return end
    if tooltip.GetItem then
        local _, link = tooltip:GetItem()
        if link then
            local id = tonumber(link:match("item:(%d+)"))
            if id and db.items[id] == nil then
                C_Timer.After(0, function()
                    Classify(id)
                    QueueUpdate()
                end)
            end
        end
    end
end

local function HookTooltips()
    if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
    else
        GameTooltip:HookScript("OnTooltipSetItem", OnItemTooltip)
        if ItemRefTooltip then ItemRefTooltip:HookScript("OnTooltipSetItem", OnItemTooltip) end
    end
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------

local last = {}

local function AnnounceIfChanged()
    if not isHunter then return end
    local checks = {
        { "food",  Best("food"),  L["best food for your level: %s"] },
        { "kit",   Best("kit"),   L["best armor kit for your level: %s"] },
        { "boost", BestBoost(),   L["best agility elixir or scroll for your level: %s"] },
    }
    for _, c in ipairs(checks) do
        if c[2] and c[2] ~= last[c[1]] then Print(c[3]:format(ItemText(c[2]))) end
        last[c[1]] = c[2]
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, arg1)
    if event:find("^MAIL_") or event:find("^AUCTION_HOUSE_") then
        ShopEvent(event)
        if disabled then return end
    end
    if event == "PLAYER_LOGIN" then
        -- Every class (3 Dec 2026): item learning and the shopping list run for
        -- all; the hunter-only parts (aspect, pet, ammo, old strip, minimap
        -- button of Core.lua) ask isHunter. The arcs (Arc.lua) show the rest.
        isHunter = select(2, UnitClass("player")) == "HUNTER"
        db = ns.KontoUndChar()
        db.items = db.items or {}
        db.hidden = db.hidden or {}
        if not db.stoneDefault then -- the stone icon starts switched off
            db.hidden.stone = true
            db.stoneDefault = true
        end

        -- Items stored as "nothing" by an older version may now be elixirs
        -- or scrolls, so check those again once.
        if (db.dataVersion or 1) < 4 then
            for id, info in pairs(db.items) do
                if info == false then db.items[id] = nil end
            end
            db.dataVersion = 4
        end

        isHunter = select(2, UnitClass("player")) == "HUNTER"

        frame:ClearAllPoints()
        if db.pos then
            frame:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4])
        else
            frame:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
        end

        -- Items from NexusDB: their kind and numbers come from the data,
        -- so no tooltip words are needed (works in every client language).
        for id, data in pairs(ns.ITEMS) do
            local info = {}
            for k, v in pairs(data) do info[k] = v end
            local old = db.items[id]
            if type(old) == "table" then info.spellName = old.spellName end
            db.items[id] = info
            if RequestLoad then RequestLoad(id) end
        end
        ScanBags()
        HookTooltips()

        -- only you and your pet, not everybody around you
        self:RegisterUnitEvent("UNIT_AURA", "player", "pet")
        self:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player", "pet")
        self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        self:RegisterEvent("PLAYER_LEVEL_UP")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("MERCHANT_SHOW")
        for _, e in ipairs({ "MAIL_SHOW", "MAIL_CLOSED", "MAIL_SEND_SUCCESS", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do
            pcall(self.RegisterEvent, self, e)
        end
        self:RegisterEvent("MERCHANT_CLOSED")
        self:RegisterEvent("MERCHANT_UPDATE")
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        self:RegisterUnitEvent("UNIT_PET", "player")
        self:RegisterUnitEvent("UNIT_HEALTH", "pet")
        self:RegisterEvent("PET_UI_UPDATE")
        pcall(self.RegisterUnitEvent, self, "UNIT_HAPPINESS", "pet")
        self:RegisterEvent("PLAYER_DEAD")
        self:RegisterEvent("PLAYER_ALIVE")
        self:RegisterEvent("PLAYER_UNGHOST")
        self:RegisterEvent("PLAYER_CONTROL_LOST")
        self:RegisterEvent("PLAYER_CONTROL_GAINED")
        self:RegisterEvent("SPELLS_CHANGED")
        self:RegisterEvent("PET_BAR_UPDATE")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("ZONE_CHANGED_NEW_AREA")

        C_Timer.After(5, function()
            last.food, last.kit = Best("food"), Best("kit")
            last.boost = BestBoost()
            Update()
            SaveShopListSoon()
        end)
        frame:SetScale(math.min(64 / ICON_SIZE, math.max(24 / ICON_SIZE, db.iconScale or 1)))
        -- other classes have the minimap button of Arc.lua
        if isHunter then CreateMinimapButton() end
        pcall(RegisterOptions)

    elseif event == "UNIT_AURA" or event == "UNIT_INVENTORY_CHANGED" then
        if arg1 == "player" or arg1 == "pet" then QueueUpdate() end

    elseif event == "UNIT_PET" then
        if arg1 == "player" then QueueUpdate() end

    elseif event == "UNIT_HEALTH" or event == "UNIT_HAPPINESS" then
        if arg1 == "pet" then QueueUpdate() end

    elseif event == "GET_ITEM_INFO_RECEIVED" then
        local id = tonumber(arg1)
        if id and pending[id] then
            Classify(id)
            QueueUpdate()
        elseif id and ns.ITEMS[id] then
            QueueUpdate() -- name and icon of a known item arrived
        end

    elseif event == "BAG_UPDATE_DELAYED" then
        ScanBags()
        if merchantOpen and not buying then ScanMerchantAmmo() end
        QueueUpdate()
        SaveShopListSoon()

    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        QueueUpdate()
        SaveShopListSoon()

    elseif event == "MERCHANT_SHOW" then
        merchantOpen = true
        AutoVendor()
        ScanMerchant()
        ScanMerchantAmmo()
        QueueUpdate()
        ShopEvent(event)

    elseif event == "MERCHANT_UPDATE" then
        if not buying then ScanMerchantAmmo() end
        QueueUpdate()

    elseif event == "MERCHANT_CLOSED" then
        merchantOpen, ammoOffer = false, nil
        QueueUpdate()
        ShopEvent(event)

    elseif event == "PLAYER_LEVEL_UP" then
        C_Timer.After(1, function()
            AnnounceIfChanged()
            Update()
            SaveShopListSoon()
        end)

    else
        QueueUpdate()
    end
end)

----------------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------------

local TOGGLE_KEYS = { food = true, kits = true, boost = true, scrolls = true, ammo = true, stone = true, pet = true, aspect = true, petpassive = true }

-- Status in chat (button in the settings window, or /sqa list).
PrintStatus = function()
    local counts = { food = 0, kit = 0, boost = 0, scroll = 0 }
    for _, info in pairs(db.items) do
        if info and counts[info.kind] then counts[info.kind] = counts[info.kind] + 1 end
    end
    Print(L["known: %d Well Fed foods, %d armor kits, %d agility elixirs/scrolls, %d stat buffs."]:format(
        counts.food, counts.kit, counts.boost, counts.scroll))
    local food, kit = Best("food"), Best("kit")
    local boost = BestBoost()
    Print(L["food: %s"]:format(food and ItemText(food) or L["none known yet"]))
    Print(L["armor kit: %s"]:format(kit and ItemText(kit) or L["none known yet"]))
    Print(L["agility elixir or scroll: %s"]:format(boost and ItemText(boost) or L["none known yet"]))
    local scrollList, scrollActive = ScrollStatus()
    local missingNames = {}
    for _, e in ipairs(scrollList) do
        if e.state == "missing" then missingNames[#missingNames + 1] = e.s.label end
    end
    Print(L["stat buffs: %d/%d active"]:format(scrollActive, #scrollList)
        .. (#missingNames > 0 and (", " .. L["missing: %s"]:format(table.concat(missingNames, ", "))) or ""))
    local missing, weaker = KitStatus()
    Print(L["missing kits: %s"]:format(#missing > 0 and table.concat(missing, ", ") or L["none"]))
    Print(L["weaker kits: %s"]:format(#weaker > 0 and table.concat(weaker, ", ") or L["none"]))
    Print(L["Well Fed: %s, agility boost: %s"]:format(IsWellFed() and L["yes"] or L["no"], ActiveBoost() and L["yes"] or L["no"]))
    local ammo = AmmoStatus()
    if ammo then Print(L["ammo: %d / %d"]:format(ammo.count, ammo.capacity)) end
    if isHunter then
        Print(L["pet: %s"]:format(select(2, PetStatus())))
        Print(L["aspect: %s"]:format(ActiveAspect() and L["active"] or (KnowsAspect() and L["none active"] or L["none learned yet"])))
    end
end

-- the rest the shared settings window needs on a hunter
ns.Hunter.Database = function() if ToggleDB then ToggleDB() end end
ns.ToggleShopping = ToggleShopping
ns.Hunter.Status = function() if db and PrintStatus then PrintStatus() end end
ns.Hunter.SetMinimapHidden = function(hidden)
    if not db then return end
    db.minimapHidden = hidden or nil
    if MinimapButtonShown then MinimapButtonShown() end
end

SLASH_SQUAREDAWAY1 = "/sqa"
SLASH_SQUAREDAWAY2 = "/squared"
SlashCmdList.SQUAREDAWAY = function(msg)
    -- /sqa arc ... (German: /sqa bogen ...): the arcs, see Arc.lua
    local first, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    first = (first or ""):lower()
    -- /sqa ley: what the game reports here about leylines (Skyborne leyline arrow, Ley.lua)
    if first == "ley" and ns.Ley then
        local sub = (rest or ""):lower()
        if sub == "reset" then ns.Ley.Reset() elseif sub == "probe" or sub == "test" then ns.Ley.Probe() else ns.Ley.Debug() end
        return
    end
    if (first == "sound" or first == "ton") and ns.TonProbe then ns.TonProbe(rest) return end
    if first == "arc" or first == "bogen" then
        if ns.ArcCommand then
            ns.ArcCommand(rest)
        else
            Print(L["Hunters get the arcs in a later version."])
        end
        return
    end
    if disabled or not db then
        ns.ToggleShopping = ToggleShopping
        if (first == "" or first == "config" or first == "settings") and ns.ArcSettings then
            ns.ArcSettings()
        elseif first == "info" and ns.ArcInfo then
            ns.ArcInfo()
        elseif first == "shop" and ns.KontoUndChar().shopList then
            ToggleShopping()
        elseif ns.ArcCommand then
            ns.ArcCommand(msg)
        else
            Print(L["is made for hunters. On this character only the shopping list is available (/sqa)."])
        end
        return
    end
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")

    if cmd == "lock" then
        db.locked = true
        Print(L["icons locked."])
    elseif cmd == "unlock" then
        db.locked = false
        Print(L["icons unlocked. Drag an icon to move them."])
    elseif cmd == "reset" then
        db.pos = nil
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
        Print(L["position reset."])
    elseif cmd == "config" or cmd == "settings" then
        ToggleSettings()
    elseif cmd == "ammo" then
        local n = tonumber(arg)
        if n and n >= 0 then
            db.ammoStacks = n > 0 and math.floor(n) or nil
            Print(n > 0 and L["ammo: carry %d stacks."]:format(math.floor(n)) or L["ammo: fill the quiver."])
            if merchantOpen then ScanMerchantAmmo() end
            Update()
        else
            Print(L["use: /sqa ammo <stacks>  (0 = fill the quiver)"])
        end
    elseif cmd == "shop" or cmd == "list2" then
        ToggleShopping()
    elseif cmd == "db" or cmd == "database" then
        ToggleDB(ICON_TAB[arg])
    elseif cmd == "hide" or cmd == "show" then
        if TOGGLE_KEYS[arg] then
            db.hidden[arg] = (cmd == "hide") or nil
            Print((cmd == "hide" and L["%s hidden."] or L["%s shown."]):format(arg))
            Update()
        else
            Print(L["use: /sqa %s food | kits | boost | scrolls | ammo | stone | pet | aspect"]:format(cmd))
        end
    elseif cmd == "list" or cmd == "status" then
        PrintStatus()
    elseif cmd == "info" then
        if ns.ArcAktiv and ns.ArcInfo then ns.ArcInfo() else ns.ToggleInfo() end
    elseif cmd == "help" then
        Print(L["commands:"])
        Print(L["  /sqa config  open the settings (or right-click an icon)"])
        Print(L["  /sqa list    what I know and suggest"])
        Print(L["  /sqa info    what the icons mean"])
        Print(L["  /sqa hide | show food | kits | boost | scrolls | ammo | stone | pet | aspect"])
        Print(L["  /sqa ammo N  carry N stacks of ammo (0 = fill the quiver)"])
        Print(L["  /sqa lock | unlock    stop or allow dragging"])
        Print(L["  /sqa reset   move icons back to the middle"])
    elseif cmd == "" then
        ToggleSettings()
    else
        Print(L["commands:"])
        Print(L["  /sqa config  open the settings (or right-click an icon)"])
        Print(L["  /sqa list    what I know and suggest"])
        Print(L["  /sqa info    what the icons mean"])
        Print(L["  /sqa hide | show food | kits | boost | scrolls | ammo | stone | pet | aspect"])
        Print(L["  /sqa ammo N  carry N stacks of ammo (0 = fill the quiver)"])
        Print(L["  /sqa lock | unlock    stop or allow dragging"])
        Print(L["  /sqa reset   move icons back to the middle"])
    end
end
