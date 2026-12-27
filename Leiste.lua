-- Squared Away - Leiste.lua
-- Potions, elixirs and flasks in any action bar fill up with liquid while their cooldown runs,
-- in the colour of the potion itself (Andreas, 13 Dec 2026). The same liquid as the arc icons
-- (Liquid.lua); the colour comes from NexusDB (by the icon, see Nexus.lua), else a soft default.
--
-- How it works:
--   * Every Blizzard action button gets a small frame of our own over its icon (built once,
--     out of combat). The liquid lives on that frame, never on the secure button itself.
--   * A button counts if its action is an item of class Consumable, subclass Potion, Elixir
--     or Flask.
--   * While the item's cooldown runs (longer than the global cooldown), the level rises from
--     empty to full; Blizzard's dark cooldown sweep is switched off on that button meanwhile
--     (the seconds stay). At the end: one glint, and the sweep is back.
--   * A ticker runs only while at least one potion is cooling down.
-- Switch: "Liquid in action bar potions" in the settings (SquaredAwayDB.leisteFluessigAus).
-- License: GPL-3.0-or-later

local _, ns = ...

local LEISTEN = {
	"ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
	"MultiBarRightButton", "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button",
}
local TRANK_UNTERKLASSEN = { [1] = true, [2] = true, [3] = true } -- potion, elixir, flask
local STANDARD = { 0.75, 0.55, 0.95 } -- a potion we have no colour for
local GCD = 1.6

local knoepfe = {}   -- every action button we look after: { b = button, o = our frame }
local bekannt = {}   -- button -> true (nothing is written onto Blizzard's secure buttons)
local laufend = false
local ticker

local function Aus()
	return SquaredAwayDB and SquaredAwayDB.leisteFluessigAus
end

local function Slot(b)
	local s = b.action
	if not s and b.GetPagedID then local ok, v = pcall(b.GetPagedID, b); if ok then s = v end end
	if not s and ActionButton_GetPagedID then local ok, v = pcall(ActionButton_GetPagedID, b); if ok then s = v end end
	if not s and b.GetAttribute then s = b:GetAttribute("action") end
	return tonumber(s)
end

local function ItemInfo(id)
	if C_Item and C_Item.GetItemInfoInstant then
		local _, _, _, _, icon, class, sub = C_Item.GetItemInfoInstant(id)
		return icon, class, sub
	end
	if GetItemInfoInstant then
		local _, _, _, _, icon, class, sub = GetItemInfoInstant(id)
		return icon, class, sub
	end
end

-- the potion in a slot: itemID and colour, or nil
local function TrankSuchen(slot)
	if not (slot and GetActionInfo) then return nil end
	local art, id = GetActionInfo(slot)
	if art ~= "item" or not id then return nil end
	local icon, class, sub = ItemInfo(id)
	if class ~= 0 or not TRANK_UNTERKLASSEN[sub] then return nil end
	local tex = (GetActionTexture and GetActionTexture(slot)) or icon
	local farbe = (ns.TrankFarben and (ns.TrankFarben[tex] or ns.TrankFarben[icon])) or STANDARD
	return id, farbe
end

-- what is in a slot is kept until the bars change (27 Dec 2026)
local plaetze, plaetzeUm = {}, 0
local function Trank(slot)
	if not slot then return nil end
	if GetTime() - plaetzeUm > 5 then wipe(plaetze); plaetzeUm = GetTime() end
	local e = plaetze[slot]
	if e == nil then
		local id, farbe = TrankSuchen(slot)
		e = id and { id, farbe } or false
		plaetze[slot] = e
	end
	if e then return e[1], e[2] end
end

local function Abklingen(id)
	local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
	if not f then return nil end
	local ok, start, dauer, an = pcall(f, id)
	if not ok or not start or start <= 0 or not dauer or dauer <= GCD or an == 0 then return nil end
	local rest = start + dauer - GetTime()
	if rest <= 0 then return nil end
	return rest, dauer
end

local function Kreis(b) return b.cooldown or (b.GetName and _G[(b:GetName() or "") .. "Cooldown"]) end

local function Schwung(b, an)
	local cd = Kreis(b)
	if cd and cd.SetDrawSwipe then
		pcall(cd.SetDrawSwipe, cd, an)
	end
end

-- our frame over the icon of one button (only built out of combat)
local function Rahmen(b)
	local icon = b.icon or (b.GetName and _G[(b:GetName() or "") .. "Icon"])
	if not icon then return nil end
	local o = CreateFrame("Frame", nil, b)
	o:SetAllPoints(icon)
	-- above the icon, below the cooldown numbers
	local cd = Kreis(b)
	o:SetFrameLevel(math.max(b:GetFrameLevel(), (cd and cd:GetFrameLevel() or b:GetFrameLevel() + 1) - 1))
	o.bild = icon
	return o
end

local function Sammeln()
	if InCombatLockdown() then return end
	for _, name in ipairs(LEISTEN) do
		for i = 1, 12 do
			local b = _G[name .. i]
			if b and not bekannt[b] then
				local o = Rahmen(b)
				if o then
					bekannt[b] = true
					knoepfe[#knoepfe + 1] = { b = b, o = o }
				end
			end
		end
	end
end

local Tick -- set below

local function Starten()
	if laufend then return end
	laufend = true
	-- the level needs minutes from empty to full: five times a second is smooth
	ticker = C_Timer.NewTicker(0.2, function() Tick() end)
end
local function Stoppen()
	if not laufend then return end
	laufend = false
	if ticker then ticker:Cancel(); ticker = nil end
end

-- look at every button once; returns true while any potion is still cooling down
Tick = function()
	local aktiv = false
	local aus = Aus()
	for _, e in ipairs(knoepfe) do
		local b, o = e.b, e.o
		local id, farbe
		if not aus and b:IsVisible() then id, farbe = Trank(Slot(b)) end
		local rest, dauer
		if id then rest, dauer = Abklingen(id) end
		if rest then
			aktiv = true
			if e.fl == nil then
				e.fl = (ns.Fluessig and ns.Fluessig.Anbringen(o, farbe)) or false
			end
			if e.fl then
				e.fl:Farbe(farbe)
				e.fl:Zeigen(1 - rest / math.max(dauer, rest))
				if not e.ohneSchwung then
					Schwung(b, false)
					e.ohneSchwung = true
				end
			end
			e.id = id
		elseif e.fl and e.fl:IstAktiv() then
			-- over: a glint only if the same potion is still there (not dragged away)
			e.fl:Aus(e.id == id and not aus)
			e.id = nil
			if e.ohneSchwung then Schwung(b, true); e.ohneSchwung = nil end
		elseif e.ohneSchwung then
			Schwung(b, true); e.ohneSchwung = nil
		end
	end
	if aktiv then Starten() else Stoppen() end
	return aktiv
end

local ev = CreateFrame("Frame")
for _, n in ipairs({ "PLAYER_ENTERING_WORLD", "ACTIONBAR_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN",
	"ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "PLAYER_REGEN_ENABLED" }) do
	pcall(ev.RegisterEvent, ev, n)
end
-- these messages come in bursts, several with every spell: one look for all of them
local geplant = false
ev:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then Sammeln() end
	if event ~= "ACTIONBAR_UPDATE_COOLDOWN" and event ~= "BAG_UPDATE_COOLDOWN" then wipe(plaetze) end
	if geplant or laufend then return end
	geplant = true
	C_Timer.After(0.2, function() geplant = false; Tick() end)
end)

-- for the settings switch: apply at once
ns.LeisteFluessig = { Aktualisieren = function() Sammeln(); Tick() end }
