-- Squared Away: everything that comes from NexusDB, the shared database (21 Dec 2026).
-- Food, armor kits, stat elixirs and scrolls, stones, ammo, bandages, potions and the potion
-- colours live in NexusDB_Items; the other files keep using the tables they always used
-- (ns.ITEMS, ns.TrankFarben, ns.VERBAENDE ...).
-- License: GPL-3.0-or-later

local ADDON, ns = ...
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })

local DB = NexusDB_AW_API
local OLD = not DB or (DB.VERSION or 0) < 3
-- too old: empty lists, Squared Away then learns the items from tooltips as before
if OLD then DB = setmetatable({}, { __index = function() return function() return {} end end }) end
ns.DB = DB

-- read only: the tables belong to NexusDB
ns.ITEMS = DB.Items()
ns.DATA_BUILD = not OLD and DB.Build and DB.Build("Items") or nil
ns.TrankFarben = DB.LiquidColors()

-- bandages: heal and the First Aid you need to use them
ns.VERBAENDE, ns.VERBAND_SKILL = {}, {}
for id, b in pairs(DB.Bandages()) do
    ns.VERBAENDE[id], ns.VERBAND_SKILL[id] = b[1], b[2]
end

-- potions: how much they heal or give mana, and the level they need
ns.HEILTRAENKE, ns.MANATRAENKE, ns.TRANK_STUFE = {}, {}, {}
for kind, list in pairs({ heal = ns.HEILTRAENKE, mana = ns.MANATRAENKE }) do
    for id, p in pairs(DB.Potions(kind)) do
        list[id], ns.TRANK_STUFE[id] = p[1], p[2]
    end
end

if OLD then
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function()
        C_Timer.After(6, function()
            print("|cff7fd4ffSquared Away|r: " .. L["NexusDB is too old, please update it."])
        end)
    end)
end
