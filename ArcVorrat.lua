-- Squared Away: ArcVorrat.lua, quadrants 2 and 4 of the arcs (split from Arc.lua, 0.4.4):
-- food, armor kits, stat buffs, hearthstone, conjured water; bandage, potions, heals, windstone.
-- Moved unchanged from Arc.lua; only this header and the last line are new.
-- License: GPL-3.0-or-later

local ADDON, ns = ...
local Arc = ns.Arc
local Geheim, ImKampf, SpellName, GetItemInfoInstantFn, GetItemCountFn, GetItemIconFn = Arc.Geheim, Arc.ImKampf, Arc.SpellName, Arc.GetItemInfoInstantFn, Arc.GetItemCountFn, Arc.GetItemIconFn
local GetItemSpellFn, ItemName, BuffsLesen, T, Symbol, RandFarbe = Arc.GetItemSpellFn, Arc.ItemName, Arc.BuffsLesen, Arc.T, Arc.Symbol, Arc.RandFarbe
local Fluessig, ZauberTooltip, RestText, SymbolPlatz, Art = Arc.Fluessig, Arc.ZauberTooltip, Arc.RestText, Arc.SymbolPlatz, Arc.Art
-- the settings and the layout change after loading: ArcBasis hands them on
local db, Layout
Arc.Teilen(function(neuDB, neuLayout) db, Layout = neuDB, neuLayout end)

---------------------------------------------------------------------------
-- Vorrat: Essen, Rüstungssets, Werte-Buffs, ab 9 Uhr hinter der Waffe
-- Gegenstandsdaten aus ItemData.lua (ForeverDB, wie in SquaredAway)
---------------------------------------------------------------------------
local Vorrat = {}
do
	local ITEMS = ns.ITEMS or {}
	local KLASSE = select(2, UnitClass("player"))

	-- Stat weights per class (how much one point is worth). Used to rank food,
	-- scrolls and elixirs. ap = attack power, crit = per percent, spell = spell
	-- power / healing, mp5 = mana every 5 seconds, armor per point.
	local GEWICHTE = {
		WARRIOR = { strength = 3, stamina = 2, agility = 2, armor = 0.1, ap = 1.5, crit = 20 },
		PALADIN = { strength = 3, stamina = 2, intellect = 2, spirit = 1, agility = 1, armor = 0.1, ap = 1.5, crit = 15, spell = 1, mp5 = 3 },
		HUNTER  = { agility = 3, stamina = 2, intellect = 1, armor = 0.1, ap = 1.5, crit = 20 },
		ROGUE   = { agility = 3, stamina = 2, strength = 1, armor = 0.1, ap = 1.5, crit = 20 },
		MAGE    = { intellect = 3, stamina = 2, spirit = 2, armor = 0.05, crit = 15, spell = 2, mp5 = 3 },
		PRIEST  = { intellect = 3, spirit = 3, stamina = 2, armor = 0.05, crit = 10, spell = 2, mp5 = 3 },
		WARLOCK = { intellect = 2, stamina = 3, spirit = 2, armor = 0.05, crit = 10, spell = 2, mp5 = 2 },
		DRUID   = { intellect = 2, strength = 2, agility = 2, stamina = 2, spirit = 2, armor = 0.1, ap = 1, crit = 15, spell = 1.5, mp5 = 3 },
		SHAMAN  = { intellect = 3, strength = 2, stamina = 2, agility = 1, spirit = 1, armor = 0.1, ap = 1, crit = 15, spell = 1.5, mp5 = 3 },
	}
	local GEWICHT = GEWICHTE[KLASSE] or GEWICHTE.WARRIOR
	Vorrat.GEWICHT = GEWICHT

	local WERT_NAMEN = {
		armor = "Rüstung", strength = "Stärke", agility = "Beweglichkeit",
		stamina = "Ausdauer", intellect = "Intelligenz", spirit = "Willenskraft",
	}
	-- buffs from other players that cover a stat (all ranks share the name)
	local ABGEDECKT = {
		intellect = { 1459, 23028 },  -- Arkane Intelligenz / Arkane Brillanz
		stamina = { 1243, 21562 },    -- Machtwort: Seelenstärke / Gebet der Seelenstärke
		spirit = { 14752, 27681 },    -- Göttlicher Willen / Gebet der Willenskraft
	}
	-- the four stats the stat buff icon checks, per class
	local WERTE_JE_KLASSE = {
		WARRIOR = { "strength", "stamina", "agility", "armor" },
		PALADIN = { "strength", "stamina", "intellect", "armor" },
		HUNTER  = { "agility", "stamina", "intellect", "armor" },
		ROGUE   = { "agility", "strength", "stamina", "armor" },
		MAGE    = { "intellect", "spirit", "stamina", "armor" },
		PRIEST  = { "intellect", "spirit", "stamina", "armor" },
		WARLOCK = { "intellect", "stamina", "spirit", "armor" },
		-- 6 Dec 2026: caster and healer druid (Skyborne herbalist), like the priest
		DRUID   = { "intellect", "spirit", "stamina", "armor" },
		SHAMAN  = { "intellect", "strength", "stamina", "armor" },
	}
	local WERTE = {}
	ns.ArcWerte = {} -- set of the class stats, for the shopping list in Core.lua
	for _, key in ipairs(WERTE_JE_KLASSE[KLASSE] or WERTE_JE_KLASSE.WARRIOR) do
		WERTE[#WERTE + 1] = { key = key, name = WERT_NAMEN[key], abgedeckt = ABGEDECKT[key] }
		ns.ArcWerte[key] = true
	end
	local KIT_PLAETZE = { { 5, "Brust" }, { 7, "Beine" }, { 10, "Hände" }, { 8, "Füße" } }
	local BILD_ESSEN = "Interface\\Icons\\INV_Misc_Food_14"
	local BILD_SET = "Interface\\Icons\\INV_Misc_ArmorKit_17"
	local BILD_WERTE = "Interface\\Icons\\INV_Scroll_02"

	-- Zauber eines Elixiers oder einer Rolle -> welche Werte es gibt
	local zauberWerte = {}
	for _, d in pairs(ITEMS) do
		if d.spell then
			if d.kind == "scroll" and d.stats then
				zauberWerte[d.spell] = d.stats
			elseif d.kind == "boost" then
				zauberWerte[d.spell] = { agility = d.amount or 1 }
			end
		end
	end

	local satt          -- { ende, icon, name, spell, instanz, index, item } wenn satt
	local letzteBuffs = {}  -- Zauber-IDs der Buffs beim letzten Lesen
	local vorherBuffs = {}  -- Buffs direkt vor dem Essen
	local gegessenUm        -- GetTime() beim letzten Essen
	local benutzt           -- { id, um, art = "essen" | "wert" } letzter benutzter Gegenstand
	local werte = {}    -- key -> { name, ende, instanz, index }
	local BuffZeilen    -- weiter unten gesetzt
	local EssenWerteZeile -- weiter unten gesetzt

	-- Wörter in Buff-Beschreibungen -> Wert (für neu gelernte Elixiere und Rollen)
	local WERT_WOERTER = {
		armor = { "rüstung", "armor" },
		strength = { "stärke", "strength" },
		intellect = { "intelligenz", "intellect" },
		agility = { "beweglichkeit", "agility" },
		stamina = { "ausdauer", "stamina" },
		spirit = { "willenskraft", "spirit" },
	}
	local function WerteAusText(text)
		local st, gefunden = {}, false
		text = text:lower()
		for key, woerter in pairs(WERT_WOERTER) do
			for _, w in ipairs(woerter) do
				local p = text:find(w, 1, true)
				if p then
					-- Zahl kurz danach ("Stärke um 8") oder kurz davor ("+8 Stärke")
					local n = tonumber(text:sub(p, p + 30):match("(%d+)"))
						or tonumber(text:sub(math.max(1, p - 12), p):match("(%d+)%D*$"))
					st[key] = n or 1
					gefunden = true
					break
				end
			end
		end
		return gefunden and st or nil
	end

	local function Rest(ende)
		if not ende or ende == 0 then return nil end
		return ende - GetTime()
	end

	-- aus der Buff-Liste (nur außerhalb des Kampfes lesbar)
	-- a buff from one of your own spells (Mark of the Wild, Thorns, ...) is never a food buff
	-- (10 Dec 2026: Mark of the Wild cast right after eating was learned as food)
	local function EigenerZauber(id)
		if not id or Geheim(id) then return false end
		if IsPlayerSpell and IsPlayerSpell(id) then return true end
		return IsSpellKnown and IsSpellKnown(id) or false
	end
	function Vorrat.Buffs(liste)
		satt = nil
		-- forget food buffs learned by mistake from your own spells
		if db and db.essenBuffs then
			for sid in pairs(db.essenBuffs) do
				if EigenerZauber(sid) then db.essenBuffs[sid] = nil end
			end
		end
		werte = {}
		local abgedeckt = {}
		for _, w in ipairs(WERTE) do
			for _, sid in ipairs(w.abgedeckt or {}) do
				local n = SpellName(sid)
				if n and not Geheim(n) then abgedeckt[n] = w.key end
			end
		end
		-- Neuer langer Buff kurz nach dem Essen = Essens-Buff (z. B. Erfahrung + Stärke).
		-- Wird gemerkt, damit er später sofort erkannt wird.
		local jetzt = {}
		for _, a in ipairs(liste) do if a.spell then jetzt[a.spell] = true end end
		if db and benutzt and benutzt.art == "wert" and GetTime() - benutzt.um < 30 then
			for _, a in ipairs(liste) do
				if a.spell and a.vonMir and not vorherBuffs[a.spell] and (a.dauer or 0) >= 300
					and not Art(a.name) and not zauberWerte[a.spell] and not EigenerZauber(a.spell) then
					local zeilen = BuffZeilen and BuffZeilen(a) or {}
					local st = WerteAusText(table.concat(zeilen, " "))
					if st then
						db.wertBuffs = db.wertBuffs or {}
						db.wertItems = db.wertItems or {}
						db.wertBuffs[a.spell] = st
						db.wertItems[benutzt.id] = st
					end
				end
			end
		end
		-- Only right after eating: the last thing used must be food, not a scroll
		-- or elixir (a scroll taken just after eating is not a food buff).
		-- 20 Dec 2026: camp buffs (an hour long, after a minute of sitting at a campfire) were
		-- learned as food too. A food buff comes after about 10 seconds of eating; nothing is
		-- learned near a campfire, or when the meal already brought the normal "Well Fed".
		local lernen = true
		for _, a in ipairs(liste) do
			local l = type(a.name) == "string" and not Geheim(a.name) and a.name:lower() or ""
			if l == "satt" or l == "well fed" or l:find("lagerfeuer", 1, true) or l:find("campfire", 1, true) then lernen = false end
		end
		if lernen and db and gegessenUm and GetTime() - gegessenUm < 25 and db.letztesEssen
			and benutzt and benutzt.art == "essen" then
			for _, a in ipairs(liste) do
				if a.spell and a.vonMir and not vorherBuffs[a.spell] and (a.dauer or 0) >= 300
					and not Art(a.name) and not zauberWerte[a.spell]
					and not (db.wertZauber and db.wertZauber[a.spell]) and not EigenerZauber(a.spell) then
					db.essenBuffs = db.essenBuffs or {}
					db.essenBuffs[a.spell] = db.letztesEssen
				end
			end
		end
		letzteBuffs = jetzt
		for _, a in ipairs(liste) do
			local l = type(a.name) == "string" and a.name:lower() or ""
			local gelernt = db and db.essenBuffs and a.spell and db.essenBuffs[a.spell]
			if l == "satt" or l == "well fed" or a.spell == 19705 or a.icon == 136000 or gelernt then
				if not satt or gelernt then
					satt = { ende = a.ende, icon = a.icon, name = a.name, spell = a.spell,
						instanz = a.instanz, index = a.index, item = gelernt or nil }
				end
			end
			local st = a.spell and (zauberWerte[a.spell] or (db and db.wertBuffs and db.wertBuffs[a.spell]))
			if st then
				for k in pairs(st) do
					if not werte[k] then werte[k] = { name = a.name, ende = a.ende, instanz = a.instanz, index = a.index } end
				end
			end
			local k = a.name and abgedeckt[a.name]
			if k and not werte[k] then werte[k] = { name = a.name, ende = a.ende, instanz = a.instanz, index = a.index } end
		end
	end

	-- bester Gegenstand: (dabei, irgendeiner) nach Wertung
	local function Bester(filter, wertung)
		local stufe = UnitLevel("player") or 1
		local dabei, irgend, dw, iw
		for id, d in pairs(ITEMS) do
			if (d.lvl or 0) <= stufe and filter(d) then
				local w = wertung(d, id)
				if w and w > 0 then
					if not irgend or w > iw then irgend, iw = id, w end
					if (GetItemCountFn(id) or 0) > 0 and (not dabei or w > dw) then dabei, dw = id, w end
				end
			end
		end
		return dabei, irgend
	end

	-- Food: read the Well Fed part of the tooltip, find which stats it gives
	-- and how much, then rank it with the class weights (GEWICHT).
	local essenInfo = {}  -- itemID -> { buff = true/false, wert = Zahl, stats = {} }
	local essenWarte = {} -- itemID -> GetTime() of the last try (tooltip not loaded yet)
	local scanTip
	local ESSEN_WOERTER = {
		strength = { "stärke", "strength" },
		agility = { "beweglichkeit", "agility" },
		stamina = { "ausdauer", "stamina" },
		intellect = { "intelligenz", "intellect" },
		spirit = { "willenskraft", "spirit" },
		armor = { "rüstung", "armor" },
		ap = { "angriffskraft", "attack power" },
		crit = { "kritische", "critical" },
		spell = { "zauberschaden", "spell damage", "zaubermacht", "spell power", "heilung", "healing" },
		mp5 = { "mana alle 5", "mana every 5", "mana per 5" },
	}
	local function Enthaelt(text, liste)
		for _, w in ipairs(liste) do if text:find(w, 1, true) then return true end end
		return false
	end

	-- stats of the Well Fed part, e.g. { stamina = 6, spirit = 6 }
	local function EssenWerte(text)
		local teil = text:match("well fed(.*)") or text:match("%f[%a]satt%f[%A](.*)")
			or text:match("benutzen:(.*)") or text:match("use:(.*)") or text
		teil = teil:match('^([^"]*)') or teil -- no flavour text in quotes
		-- first number that is not a duration ("15 Min.", "30 sec")
		local menge, prozent
		local pos = 1
		while true do
			local s, e, zahl = teil:find("(%d+)", pos)
			if not s then break end
			local danach = teil:sub(e + 1, e + 8)
			if not (danach:match("^%s*min") or danach:match("^%s*sek") or danach:match("^%s*sec")
				or danach:match("^%s*std") or danach:match("^%s*stunde") or danach:match("^%s*hour")) then
				menge = tonumber(zahl)
				prozent = danach:match("^%s*%%") and true or false
				break
			end
			pos = e + 1
		end
		local st = {}
		if menge then
			for key, woerter in pairs(ESSEN_WOERTER) do
				if Enthaelt(teil, woerter) then st[key] = menge end
			end
			if prozent and Enthaelt(teil, { "erfahrung", "experience" }) then st.xp = menge end
		end
		return st
	end

	local function EssenWert(st)
		local w = 0
		for key, menge in pairs(st) do
			if key == "xp" then w = w + menge * 2
			else w = w + menge * (GEWICHT[key] or 0) end
		end
		return w
	end

	local function EssenLesen(id)
		if essenInfo[id] then return essenInfo[id] end
		local d = ITEMS[id]
		-- tooltip not loaded yet: try again in a few seconds
		if essenWarte[id] and GetTime() - essenWarte[id] < 5 then
			if d and d.kind == "food" then return { buff = true, wert = 0, vorlaeufig = true } end
			return nil
		end
		if not scanTip then
			scanTip = CreateFrame("GameTooltip", "SquaredAwayArcScanTip", nil, "GameTooltipTemplate")
		end
		scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
		scanTip:ClearLines()
		local ok = pcall(scanTip.SetHyperlink, scanTip, "item:" .. id)
		local teile = {}
		if ok then
			for i = 2, scanTip:NumLines() do
				local fs = _G["SquaredAwayArcScanTipTextLeft" .. i]
				local t = fs and fs:GetText()
				if t and not Geheim(t) and t ~= "" then teile[#teile + 1] = t end
			end
		end
		if #teile == 0 then
			essenWarte[id] = GetTime()
			if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
			if d and d.kind == "food" then return { buff = true, wert = 0, vorlaeufig = true } end
			return nil
		end
		local text = table.concat(teile, " "):lower()
		local buff = (d and d.kind == "food") or Enthaelt(text, { "satt", "well fed", "erfahrung", "experience" })
		local st = buff and EssenWerte(text) or {}
		local wert = EssenWert(st)
		if next(st) then buff = true end
		essenInfo[id] = { buff = buff, wert = wert, stats = st }
		return essenInfo[id]
	end
	Vorrat.EssenLesen = EssenLesen
	-- food value for the shopping list in Core.lua; nil while the tooltip loads
	function ns.ArcEssenWert(id)
		local i = EssenLesen(id)
		if not i or i.vorlaeufig then return nil end
		return i.buff and i.wert or 0
	end

	-- ranking: value for your class first, minimum level only as a tie breaker
	local function EssenRang(id, minL)
		local info = EssenLesen(id)
		if not info or not info.buff then return nil end
		return info.wert * 100 + (minL or 0)
	end

	-- best food from the database for your level and class (for the suggestion)
	local function BestesEssen()
		return Bester(function(d) return d.kind == "food" end,
			function(d, id)
				local info = EssenLesen(id)
				if not info or info.vorlaeufig or info.wert <= 0 then return nil end
				return info.wert * 100 + (d.lvl or 0)
			end)
	end
	local function TaschenIDs()
		local ids = {}
		local numSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
		local itemID = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
		if not numSlots or not itemID then return ids end
		for bag = 0, ns.LAST_BAG do
			for slot = 1, numSlots(bag) or 0 do
				local id = itemID(bag, slot)
				if id and not Geheim(id) then ids[id] = true end
			end
		end
		return ids
	end

	-- a drink (water, juice): its item spell is "Drink" / "Trinken" (10 Dec 2026: water you
	-- drank was kept as your last food, and a click on the food icon drank it)
	local function IstGetraenk(id)
		local n = GetItemSpellFn and GetItemSpellFn(id)
		if type(n) ~= "string" or Geheim(n) then return false end
		n = n:lower()
		return n == "drink" or n == "trinken"
	end
	Vorrat.IstGetraenk = IstGetraenk

	-- bestes Buff-Essen, das du dabei hast; sonst das zuletzt gegessene
	local function TaschenEssen()
		local stufe = UnitLevel("player") or 1
		local best, bestWert
		for id in pairs(TaschenIDs()) do
			local _, _, _, _, _, classID, subID = GetItemInfoInstantFn(id)
			-- conjured food has its own icon (mage, 10 Dec 2026): not here
			if classID == 0 and subID == 5 and not IstGetraenk(id) and not Vorrat.IstHerbeiEssen(id) then
				local minL = (ITEMS[id] and ITEMS[id].lvl)
					or select(5, (C_Item and C_Item.GetItemInfo or GetItemInfo)(id)) or 0
				if minL <= stufe then
					local w = EssenRang(id, minL)
					if w and (not best or w > bestWert) then best, bestWert = id, w end
				end
			end
		end
		if not best and db and db.letztesEssen and (GetItemCountFn(db.letztesEssen) or 0) > 0
			and not Vorrat.IstHerbeiEssen(db.letztesEssen) then
			best = db.letztesEssen
		end
		return best
	end


	-- nach einem Zauber: war es Essen aus der Tasche? Dann merken.
	function Vorrat.Gegessen(spellID)
		if not db or not GetItemSpellFn then return end
		for id in pairs(TaschenIDs()) do
			local _, _, _, _, _, classID, subID = GetItemInfoInstantFn(id)
			-- 5 Essen, 2 Elixier, 3 Fläschchen, 4 Rolle
			if classID == 0 and (subID == 5 or subID == 2 or subID == 3 or subID == 4) then
				local _, sid = GetItemSpellFn(id)
				if sid and sid == spellID then
					vorherBuffs = {}
					for k in pairs(letzteBuffs) do vorherBuffs[k] = true end
					if subID == 5 and (IstGetraenk(id) or Vorrat.IstHerbeiEssen(id)) then
						-- a drink or conjured food (its own icon): nothing to remember
					elseif subID == 5 then
						db.letztesEssen = id
						gegessenUm = GetTime()
						benutzt = { id = id, um = GetTime(), art = "essen" }
					else
						benutzt = { id = id, um = GetTime(), art = "wert" }
						-- this spell belongs to a scroll / elixir, never to food
						db.wertZauber = db.wertZauber or {}
						db.wertZauber[sid] = true
						if db.essenBuffs then db.essenBuffs[sid] = nil end
						-- remembered, so a click uses it again next time
						db.letzteWerte = db.letzteWerte or {}
						db.letzteWerte[id] = time()
					end
					return
				end
			end
		end
	end

	-- Beschreibung eines Buffs auf dir (Zeilen unter dem Namen)
	BuffZeilen = function(b)
		if not scanTip then
			scanTip = CreateFrame("GameTooltip", "SquaredAwayArcScanTip", nil, "GameTooltipTemplate")
		end
		scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
		scanTip:ClearLines()
		local ok = false
		if b.instanz and scanTip.SetUnitBuffByAuraInstanceID then
			ok = pcall(scanTip.SetUnitBuffByAuraInstanceID, scanTip, "player", b.instanz)
		end
		if not ok and b.index and scanTip.SetUnitBuff then
			ok = pcall(scanTip.SetUnitBuff, scanTip, "player", b.index)
		end
		local zeilen = {}
		if not ok then return zeilen end
		for i = 2, scanTip:NumLines() do
			local fs = _G["SquaredAwayArcScanTipTextLeft" .. i]
			local t = fs and fs:GetText()
			if t and not Geheim(t) and t ~= "" then zeilen[#zeilen + 1] = t end
		end
		return zeilen
	end

	-- Text der Verzauberung (z. B. Rüstungsset) auf einem angelegten Teil
	local function Verzauberung(slot)
		local Typ = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemEnchantmentPermanent
		if C_TooltipInfo and C_TooltipInfo.GetInventoryItem and Typ then
			local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
			if ok and data and data.lines then
				for _, l in ipairs(data.lines) do
					if l.type == Typ and l.leftText and not Geheim(l.leftText) then return l.leftText end
				end
			end
		end
		if not scanTip then
			scanTip = CreateFrame("GameTooltip", "SquaredAwayArcScanTip", nil, "GameTooltipTemplate")
		end
		scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
		scanTip:ClearLines()
		if not pcall(scanTip.SetInventoryItem, scanTip, "player", slot) then return nil end
		for i = 2, scanTip:NumLines() do
			local fs = _G["SquaredAwayArcScanTipTextLeft" .. i]
			local t = fs and fs:GetText()
			if t and not Geheim(t) then
				local r, g, b = fs:GetTextColor()
				-- grüne Zeile der Form "Name (+16 Rüstung)"
				if g > 0.9 and r < 0.3 and b < 0.3 and t:find("%(%+?%-?%d") then return t end
			end
		end
	end

	local function BesterWert(key)
		return Bester(function(d)
			return (d.kind == "scroll" and d.stats and d.stats[key]) or (key == "agility" and d.kind == "boost")
		end, function(d)
			if d.kind == "boost" then return d.amount or 1 end
			return d.stats[key]
		end)
	end

	-- How much of a stat an item gives (ForeverDB or learned)
	local function WertMenge(id, key)
		local d = ITEMS[id]
		if d then
			if d.kind == "boost" then return key == "agility" and (d.amount or 1) or 0 end
			return d.stats and d.stats[key] or 0
		end
		local st = db and db.wertItems and db.wertItems[id]
		return st and st[key] or 0
	end

	-- wie BesterWert, aber auch selbst gelernte Elixiere und Rollen aus der Tasche
	local function BesterWertAlle(key)
		local dabei, bestes = BesterWert(key)
		local function Menge(id)
			local d = ITEMS[id]
			if d then
				if d.kind == "boost" then return d.amount or 1 end
				return d.stats and d.stats[key] or 0
			end
			local st = db and db.wertItems and db.wertItems[id]
			return st and st[key] or 0
		end
		if db and db.wertItems then
			for id, st in pairs(db.wertItems) do
				if st[key] and (GetItemCountFn(id) or 0) > 0 and (not dabei or Menge(id) > Menge(dabei)) then
					dabei = id
				end
			end
		end
		return dabei, bestes
	end

	-- Mystic kits (spell power) only for pure casters, who prefer them at the
	-- same armor (same rule as the shopping list in Core.lua)
	local CASTER = (KLASSE == "MAGE" or KLASSE == "PRIEST" or KLASSE == "WARLOCK")
	local function BestesSet(itemLevel)
		return Bester(function(d)
			return d.kind == "kit" and (not d.caster or CASTER) and (d.minIlvl or 0) <= (itemLevel or 0)
		end, function(d) return (d.armor or 0) * 1000 + ((d.caster and CASTER) and 100 or 0) + (d.lvl or 0) + 1 end)
	end

	local function SetStatus()
		local hat, gesamt, plaetze = 0, 0, {}
		for _, p in ipairs(KIT_PLAETZE) do
			local ok, link = pcall(GetInventoryItemLink, "player", p[1])
			if ok and link and not Geheim(link) then
				gesamt = gesamt + 1
				local ench = tonumber(link:match("item:%-?%d+:(%-?%d*)")) or 0
				if ench > 0 then hat = hat + 1 end
				plaetze[#plaetze + 1] = { name = p[2], link = link, drauf = ench > 0, slot = p[1] }
			end
		end
		return hat, gesamt, plaetze
	end

	local function Zeile(id)
		local n = GetItemCountFn(id) or 0
		local name = ItemName(id) or ("Gegenstand " .. id)
		if n > 0 then
			GameTooltip:AddLine("  " .. name .. "  (du hast " .. n .. ")", 0.4, 0.85, 0.4)
		else
			GameTooltip:AddLine("  " .. name .. "  (nicht in der Tasche)", 1, 0.6, 0.3)
		end
	end

	-- what a food gives, e.g. "Stärke 6, Ausdauer 6" (useless stats greyed out)
	local EXTRA_NAMEN = { ap = "Angriffskraft", crit = "Krit", spell = "Zaubermacht", mp5 = "Mana/5 Sek.", xp = "Erfahrung" }
	local REIHENFOLGE = { "strength", "agility", "stamina", "intellect", "spirit", "armor", "ap", "crit", "spell", "mp5", "xp" }
	function EssenWerteZeile(id)
		local info = EssenLesen(id)
		if not info or not info.stats or not next(info.stats) then return end
		local teile = {}
		for _, key in ipairs(REIHENFOLGE) do
			local m = info.stats[key]
			if m then
				local name = WERT_NAMEN[key] or EXTRA_NAMEN[key] or key
				local txt = (key == "crit" or key == "xp") and (name .. " " .. m .. "%") or (name .. " " .. m)
				if key ~= "xp" and (GEWICHT[key] or 0) <= 0 then txt = "|cff808080" .. txt .. "|r" end
				teile[#teile + 1] = txt
			end
		end
		GameTooltip:AddLine("    " .. table.concat(teile, ", "), 0.75, 0.75, 0.75, true)
	end

	-- Symbole
	local essen = Symbol("SquaredAwayArcEssenSymbol", "essenX", "essenY", function()
		GameTooltip:ClearLines()
		local r = satt and Rest(satt.ende)
		if satt and (not r or r > 0) then
			GameTooltip:AddLine("Buff: " .. (satt.name or "Satt"), 0.4, 0.85, 0.4)
			for _, z in ipairs(BuffZeilen(satt)) do
				GameTooltip:AddLine(z, 1, 1, 1, true)
			end
			if r then GameTooltip:AddLine("Noch " .. RestText(r), 0.4, 0.85, 0.4) end
			local item = satt.item or (db and db.letztesEssen)
			if item then
				GameTooltip:AddLine("Gegessen: " .. (ItemName(item) or ("Gegenstand " .. item)), 0.8, 0.8, 0.8)
			end
		else
			GameTooltip:AddLine("Kein Essens-Buff", 1, 0.3, 0.3)
			if db and db.letztesEssen then
				GameTooltip:AddLine("Zuletzt gegessen: " .. (ItemName(db.letztesEssen) or ("Gegenstand " .. db.letztesEssen)), 0.8, 0.8, 0.8)
			end
		end
		local tasche = TaschenEssen()
		if tasche then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine("Dein bestes Essen in der Tasche:", 0.8, 0.8, 0.8)
			Zeile(tasche)
			EssenWerteZeile(tasche)
		end
		local _, bestes = BestesEssen()
		if bestes and bestes ~= tasche then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine("Gutes Essen für deine Stufe und Klasse:", 0.8, 0.8, 0.8)
			Zeile(bestes)
			EssenWerteZeile(bestes)
		end
	end)

	local set = Symbol("SquaredAwayArcSetSymbol", "setX", "setY", function()
		GameTooltip:ClearLines()
		local hat, gesamt, plaetze = SetStatus()
		GameTooltip:AddLine("Rüstungssets: " .. hat .. " von " .. gesamt, hat == gesamt and 0.4 or 1, hat == gesamt and 0.85 or 0.6, hat == gesamt and 0.4 or 0.3)
		for _, p in ipairs(plaetze) do
			if p.drauf then
				GameTooltip:AddDoubleLine("  " .. p.name, Verzauberung(p.slot) or "verstärkt", 1, 1, 1, 0.4, 0.85, 0.4)
			else
				local ilvl = select(4, (C_Item and C_Item.GetItemInfo or GetItemInfo)(p.link))
				local dabei, bestes = BestesSet(ilvl)
				local id = dabei or bestes
				GameTooltip:AddDoubleLine("  " .. p.name, id and (ItemName(id) or ("Gegenstand " .. id)) or "fehlt", 1, 1, 1, 1, 0.3, 0.3)
			end
		end
		if gesamt == 0 then GameTooltip:AddLine("Keine Rüstung an Brust, Beinen, Händen oder Füßen.", 0.7, 0.7, 0.7) end
	end)

	-- Ruhestein: grüner Rand, wenn bereit; roter Rand und Minuten bei Abklingzeit
	local RUHESTEIN = 6948
	local function RuhesteinCD()
		local fn = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
		if not fn then return 0 end
		local ok, start, dauer = pcall(fn, RUHESTEIN)
		if not ok or Geheim(start) or Geheim(dauer) or not start or not dauer or dauer <= 1.5 then return 0 end
		return math.max(0, start + dauer - GetTime())
	end
	local heim = Symbol("SquaredAwayArcRuhesteinSymbol", "heimX", "heimY", function()
		GameTooltip:ClearLines()
		pcall(GameTooltip.SetItemByID, GameTooltip, RUHESTEIN)
		local ort = GetBindLocation and GetBindLocation()
		if ort and not Geheim(ort) then GameTooltip:AddLine("Ziel: " .. ort, 1, 0.82, 0) end
		local rest = RuhesteinCD()
		if rest > 0 then
			GameTooltip:AddLine("Abklingzeit: noch " .. RestText(rest), 1, 0.3, 0.3)
		else
			GameTooltip:AddLine("Bereit", 0.4, 0.85, 0.4)
		end
	end)

	-- Verbände (Erste Hilfe): bester Verband in der Tasche, Anzahl, und die
	-- Sperre "Kürzlich bandagiert" (60 Sek.). Klick legt ihn dir selbst an.
	-- Bekannte Verbände, schwach nach stark (Heilung)
	local VERBAENDE = {
		[1251] = 66,    -- Leinenverband
		[2581] = 114,   -- Schwerer Leinenverband
		[3530] = 161,   -- Wollverband
		[3531] = 301,   -- Schwerer Wollverband
		[6450] = 400,   -- Seidenverband
		[6451] = 640,   -- Schwerer Seidenverband
		[8544] = 800,   -- Magiestoffverband
		[8545] = 1104,  -- Schwerer Magiestoffverband
		[14529] = 1360, -- Runenstoffverband
		[14530] = 2000, -- Schwerer Runenstoffverband
	}
	-- First Aid needed to USE a bandage (Classic values, also in Forever; to make it
	-- you need about twice as much)
	local VERBAND_SKILL = {
		[1251] = 1, [2581] = 20, [3530] = 50, [3531] = 75, [6450] = 100,
		[6451] = 125, [8544] = 150, [8545] = 175, [14529] = 200, [14530] = 225,
	}
	-- Your First Aid skill (Andreas, 10 Dec 2026: bandages need the profession; WoW
	-- only says "cannot use this item"). Read like Fieldkit does: the Classic skill
	-- list, else GetProfessions, else the First Aid spells. Returns the skill (0 when
	-- learned but not readable), false = not learned, nil = this client cannot tell
	-- (then the bandage stays as before: never hidden by a reading problem).
	local eh = { zeit = -100 } -- cache: eh.wert, eh.zeit
	function eh.Lesen()
		local EH_NAMEN = { ["first aid"] = true, ["erste hilfe"] = true }
		if GetNumSkillLines and GetSkillLineInfo then
			local n = GetNumSkillLines() or 0
			if n > 0 then
				for i = 1, n do
					local name, header, _, rang = GetSkillLineInfo(i)
					if name and not header and not Geheim(name) and EH_NAMEN[name:lower()] then
						return tonumber(rang) or 0
					end
				end
				return false
			end
		end
		if GetProfessions and GetProfessionInfo then
			local ok, a, b, c, d, e, erste = pcall(GetProfessions)
			if ok then
				-- pairs, not ipairs (17 Dec 2026): ipairs stops at the first empty place, so
				-- First Aid was missed without two main professions
				for _, idx in pairs({ a, b, c, d, e, erste }) do
					local ok2, name, _, rang = pcall(GetProfessionInfo, idx)
					if ok2 and name and not Geheim(name) and EH_NAMEN[name:lower()] then return tonumber(rang) or 0 end
				end
				return false
			end
		end
		if IsSpellKnown then
			for _, id in ipairs({ 3273, 3274, 7924, 10846 }) do
				local ok, kennt = pcall(IsSpellKnown, id)
				if ok and kennt then return 0 end
			end
			return false
		end
		return nil
	end
	local function ErsteHilfe()
		if GetTime() - eh.zeit > 3 then
			eh.wert, eh.zeit = eh.Lesen(), GetTime()
		end
		return eh.wert
	end
	-- the bandage icon only for characters with First Aid (or when we cannot tell)
	local function MitErsteHilfe() return ErsteHilfe() ~= false end
	Vorrat.ErsteHilfe = ErsteHilfe
	Vorrat.MitErsteHilfe = MitErsteHilfe
	local KUERZLICH_BANDAGIERT = 11196
	local BILD_VERBAND = "Interface\\Icons\\INV_Misc_Bandage_15"
	local verbandHeilung = {} -- unknown bandages: itemID -> heal from the tooltip (false = not a heal)
	local verbandZauber = {}  -- spell of a bandage -> true
	local sperreEnde = 0      -- own timer, also works in combat

	local function VerbandHeilung(id)
		if VERBAENDE[id] then return VERBAENDE[id] end
		if verbandHeilung[id] ~= nil then return verbandHeilung[id] or nil end
		if not scanTip then
			scanTip = CreateFrame("GameTooltip", "SquaredAwayArcScanTip", nil, "GameTooltipTemplate")
		end
		scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
		scanTip:ClearLines()
		if not pcall(scanTip.SetHyperlink, scanTip, "item:" .. id) then return nil end
		local teile = {}
		for i = 2, scanTip:NumLines() do
			local fs = _G["SquaredAwayArcScanTipTextLeft" .. i]
			local t = fs and fs:GetText()
			if t and not Geheim(t) then teile[#teile + 1] = t end
		end
		if #teile == 0 then return nil end
		local text = table.concat(teile, " "):lower()
		local n = tonumber(text:match("heals (%d+)") or text:match("heilt (%d+)")
			or text:match("heilt.-(%d+)") or text:match("heals.-(%d+)"))
		verbandHeilung[id] = n or false
		return n
	end

	-- 18 Dec 2026 (Andreas): the healing potion icon showed a potion that was still too high,
	-- IsUsableItem alone does not say so. The game's own item level requirement decides,
	-- the list (Classic) only helps until the item is loaded.
	local AB_STUFE = { [858] = 3, [929] = 12, [1710] = 21, [3928] = 35, [13446] = 45,
		[2455] = 5, [3385] = 14, [3827] = 22, [6149] = 31, [13443] = 41, [13444] = 49 }
	local function Benutzbar(id)
		local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
		local okInfo, _, _, _, _, ab = pcall(info, id)
		if not okInfo or Geheim(ab) or type(ab) ~= "number" then ab = AB_STUFE[id] or 0 end
		local stufe = UnitLevel("player")
		if not Geheim(stufe) and type(stufe) == "number" and stufe > 0 and ab > stufe then return false end
		local fn = (C_Item and C_Item.IsUsableItem) or IsUsableItem
		if not fn then return true end
		local ok, usable = pcall(fn, id)
		if not ok or Geheim(usable) then return true end
		return usable and true or false
	end

	-- Mage: conjured water and conjured food (Andreas, 10 Dec 2026). Quadrant 2 right after
	-- the food: water, then conjured food. Each shows how much you carry (red border below 5);
	-- left-click uses the best one, right-click conjures new. Only once the spell is known.
	-- One builder for both icons: Vorrat.Wasser... / Vorrat.Brot... and Vorrat.wasser / Vorrat.brot.
	do
		local MINDEST = 5
		local function Herbei(c)
			local ist = {}
			for _, id in ipairs(c.items) do ist[id] = true end
			-- other clients or new items: "conjured" in the name, and water or not water
			local function Passt(id)
				if ist[id] ~= nil then return ist[id] end
				local fn = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
				local ok, name = pcall(fn, id)
				if not ok or type(name) ~= "string" or Geheim(name) then return false end
				local l = name:lower()
				local herbei = l:find("herbeigezaubert", 1, true) or l:find("conjured", 1, true)
				local wasser = l:find("wasser", 1, true) or l:find("water", 1, true)
				local ja = herbei and ((c.wasser and wasser) or (not c.wasser and not wasser)) and true or false
				-- conjured food is food or drink (class 0, subclass 5), not a mana gem
				if ja and not c.wasser and GetItemInfoInstantFn then
					local _, _, _, _, _, klasse, unter = GetItemInfoInstantFn(id)
					ja = klasse == 0 and unter == 5
				end
				ist[id] = ja
				return ja
			end
			local function Zauber()
				for _, id in ipairs(c.zauber) do
					if (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) then return id end
				end
			end
			local function Kennt() return Zauber() ~= nil end
			-- best one you can use, and how many of them you carry in all
			local function Ziel()
				local best, rang, alle = nil, 99, 0
				for id in pairs(TaschenIDs()) do
					if Passt(id) then
						alle = alle + (GetItemCountFn(id) or 0)
						local r = 50
						for i, w in ipairs(c.items) do if w == id then r = i end end
						if Benutzbar(id) and r < rang then best, rang = id, r end
					end
				end
				return best, alle
			end
			local k = Symbol(c.name, c.key .. "X", c.key .. "Y", function()
				GameTooltip:ClearLines()
				local id, alle = Ziel()
				if id then
					pcall(GameTooltip.SetItemByID, GameTooltip, id)
				else
					GameTooltip:AddLine(c.titel, 1, 1, 1)
				end
				GameTooltip:AddLine("Du hast " .. alle .. " dabei.", alle >= MINDEST and 0.4 or 1, alle >= MINDEST and 0.85 or 0.3, alle >= MINDEST and 0.4 or 0.3)
				GameTooltip:AddLine(c.klick, 0.6, 0.6, 0.6)
			end)
			k:Hide()
			local function Zeichnen()
				if not Kennt() then k:Hide(); return end
				k:Show()
				local id, alle = Ziel()
				local zauber = Zauber()
				local bild = (id and GetItemIconFn and GetItemIconFn(id))
					or (C_Spell and C_Spell.GetSpellTexture and zauber and C_Spell.GetSpellTexture(zauber))
					or c.bild
				k.bild:SetTexture(bild)
				k.bild:SetDesaturated(id == nil)
				k:SetAlpha(id and 1 or 0.7)
				RandFarbe(k, alle >= MINDEST)
				k.text:SetText(tostring(alle))
				if alle >= MINDEST then k.text:SetTextColor(1, 1, 1) else k.text:SetTextColor(0.89, 0.29, 0.29) end
			end
			return k, Zauber, Kennt, Ziel, Zeichnen, Passt
		end
		-- best first: Crystal, Sparkling, Mineral, Spring, Purified, Fresh, Conjured Water
		Vorrat.wasser, Vorrat.WasserZauber, Vorrat.WasserKennt, Vorrat.WasserZiel, Vorrat.WasserZeichnen = Herbei({
			key = "wasser", name = "SquaredAwayArcWasserSymbol", wasser = true,
			items = { 8079, 8078, 8077, 3772, 2136, 2288, 5350 },
			zauber = { 10140, 10139, 10138, 6127, 5506, 5505, 5504 },
			titel = "Herbeigezaubertes Wasser", bild = "Interface\\Icons\\INV_Drink_06",
			klick = "Linksklick: trinken, Rechtsklick: neues herbeizaubern.",
		})
		-- best first: Sweet Roll, Sourdough, Pumpernickel, Rye, Bread, Muffin
		-- Vorrat.IstHerbeiEssen: the food icon leaves conjured food to its own icon (10 Dec 2026)
		Vorrat.brot, Vorrat.BrotZauber, Vorrat.BrotKennt, Vorrat.BrotZiel, Vorrat.BrotZeichnen, Vorrat.IstHerbeiEssen = Herbei({
			key = "brot", name = "SquaredAwayArcBrotSymbol", wasser = false,
			items = { 8076, 8075, 1487, 1114, 1113, 5349 },
			zauber = { 10145, 10144, 6129, 990, 597, 587 },
			titel = "Herbeigezaubertes Essen", bild = "Interface\\Icons\\INV_Misc_Food_09",
			klick = "Linksklick: essen, Rechtsklick: neues herbeizaubern.",
		})
	end

	-- best bandage you can use: id, heal, count; second value: any bandage carried
	local function BesterVerband()
		local best, bestHeil, irgendeiner
		for id in pairs(TaschenIDs()) do
			local istVerband = VERBAENDE[id] ~= nil
			if not istVerband then
				local _, _, _, _, _, classID, subID = GetItemInfoInstantFn(id)
				istVerband = classID == 0 and subID == 7
			end
			if istVerband then
				local heil = VerbandHeilung(id)
				if heil then
					irgendeiner = irgendeiner or id
					if Benutzbar(id) and (not best or heil > bestHeil) then best, bestHeil = id, heil end
				end
			end
		end
		return best, irgendeiner
	end

	-- seconds left of "Recently Bandaged" (0 = ready)
	local function VerbandSperre()
		local rest = math.max(0, sperreEnde - GetTime())
		if not ImKampf() and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
			local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, KUERZLICH_BANDAGIERT)
			if ok then
				if a and not Geheim(a.expirationTime) and a.expirationTime then
					rest = math.max(0, a.expirationTime - GetTime())
					sperreEnde = a.expirationTime
				elseif not a then
					rest, sperreEnde = 0, 0
				end
			end
		end
		return rest
	end

	-- after a cast: was it a bandage? Then the 60 second lockout starts.
	function Vorrat.Verbunden(spellID)
		if not GetItemSpellFn then return end
		if not next(verbandZauber) then
			for id in pairs(VERBAENDE) do
				local ok, _, sid = pcall(GetItemSpellFn, id)
				if ok and sid and not Geheim(sid) then verbandZauber[sid] = true end
			end
		end
		if not verbandZauber[spellID] then
			for id in pairs(TaschenIDs()) do
				if VerbandHeilung(id) then
					local ok, _, sid = pcall(GetItemSpellFn, id)
					if ok and sid and not Geheim(sid) then verbandZauber[sid] = true end
				end
			end
		end
		if verbandZauber[spellID] then sperreEnde = GetTime() + 60 end
	end

	local verband = Symbol("SquaredAwayArcVerbandSymbol", "verbandX", "verbandY", function()
		GameTooltip:ClearLines()
		local id, irgendeiner = BesterVerband()
		if id then
			pcall(GameTooltip.SetItemByID, GameTooltip, id)
			GameTooltip:AddLine("Du hast " .. (GetItemCountFn(id) or 0) .. " dabei.", 0.4, 0.85, 0.4)
		elseif irgendeiner then
			GameTooltip:AddLine("Verband", 1, 1, 1)
			GameTooltip:AddLine("Deine Erste Hilfe reicht für deine Verbände noch nicht.", 1, 0.3, 0.3, true)
			-- the lowest skill one of your bandages needs, and yours
			local braucht
			for vid in pairs(TaschenIDs()) do
				local n = VERBAND_SKILL[vid]
				if n and (not braucht or n < braucht) then braucht = n end
			end
			local hat = ErsteHilfe()
			if braucht and type(hat) == "number" and hat > 0 then
				GameTooltip:AddLine(T("Needs First Aid %d (you have %d)."):format(braucht, hat), 1, 0.3, 0.3)
			elseif braucht then
				GameTooltip:AddLine(T("Needs First Aid %d."):format(braucht), 1, 0.3, 0.3)
			end
		else
			GameTooltip:AddLine("Verband", 1, 1, 1)
			GameTooltip:AddLine("Kein Verband in der Tasche.", 1, 0.3, 0.3)
		end
		local rest = VerbandSperre()
		if rest > 0 then
			GameTooltip:AddLine("Kürzlich bandagiert: noch " .. RestText(rest), 1, 0.3, 0.3)
		elseif id then
			GameTooltip:AddLine("Bereit", 0.4, 0.85, 0.4)
		end
	end)

	-- Heiltränke: bester Heiltrank in der Tasche, Anzahl, Abklingzeit (2 Min.).
	-- Klick trinkt ihn, auch im Kampf.
	local HEILTRAENKE = {
		[118] = 80,     -- Schwacher Heiltrank
		[858] = 160,    -- Geringer Heiltrank
		[929] = 320,    -- Heiltrank
		[1710] = 520,   -- Großer Heiltrank
		[3928] = 800,   -- Erstklassiger Heiltrank
		[13446] = 1400, -- Erheblicher Heiltrank
	}
	-- Manatränke: gleiche Abklingzeit wie Heiltränke (in Classic geteilt)
	local MANATRAENKE = {
		[2455] = 160,   -- Schwacher Manatrank
		[3385] = 320,   -- Geringer Manatrank
		[3827] = 520,   -- Manatrank
		[6149] = 800,   -- Großer Manatrank
		[13443] = 1200, -- Erstklassiger Manatrank
		[13444] = 1800, -- Erheblicher Manatrank
	}
	-- classes that use mana get the mana potion icon (quadrant 4, slot 3)
	local MANA_KLASSEN = { MAGE = true, PRIEST = true, WARLOCK = true, PALADIN = true,
		SHAMAN = true, DRUID = true, HUNTER = true }
	local mitMana = MANA_KLASSEN[KLASSE] or false
	-- 17 Dec 2026 (Andreas): only what this character can really use. The first mana potion
	-- (2455) needs level 5 in Forever, the first healing potion level 1.
	local function ManaGeht() return mitMana and (UnitLevel("player") or 1) >= 5 end
	Vorrat.ManaGeht = ManaGeht
	local BILD_TRANK = "Interface\\Icons\\INV_Potion_51"
	local BILD_MANA = "Interface\\Icons\\INV_Potion_76"
	local trankMana = {} -- unknown potions: itemID -> mana from the tooltip (false = no mana)
	local trankHeilung = {} -- unknown potions: itemID -> heal from the tooltip (false = no heal)
	local trankZauber = {}  -- spell of a healing potion -> true
	local trankEnde = 0     -- own timer from the cast, for combat

	local function TrankHeilung(id)
		if HEILTRAENKE[id] then return HEILTRAENKE[id] end
		if trankHeilung[id] ~= nil then return trankHeilung[id] or nil end
		if not scanTip then
			scanTip = CreateFrame("GameTooltip", "SquaredAwayArcScanTip", nil, "GameTooltipTemplate")
		end
		scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
		scanTip:ClearLines()
		if not pcall(scanTip.SetHyperlink, scanTip, "item:" .. id) then return nil end
		local teile = {}
		for i = 2, scanTip:NumLines() do
			local fs = _G["SquaredAwayArcScanTipTextLeft" .. i]
			local t = fs and fs:GetText()
			if t and not Geheim(t) then teile[#teile + 1] = t end
		end
		if #teile == 0 then return nil end
		local text = table.concat(teile, " "):lower()
		local function Wert(en, de)
			local a, b = text:match("(%d+) to (%d+) " .. en)
			if not a then a, b = text:match("(%d+) bis (%d+) " .. de) end
			if a then return math.floor((tonumber(a) + tonumber(b)) / 2) end
			return tonumber(text:match("(%d+) " .. en) or text:match("(%d+) " .. de))
		end
		local n = Wert("health", "gesundheit")
		trankHeilung[id] = n or false
		trankMana[id] = Wert("mana", "mana") or false
		return n
	end

	-- mana of a potion (known list first, then the tooltip)
	local function TrankMana(id)
		if MANATRAENKE[id] then return MANATRAENKE[id] end
		if HEILTRAENKE[id] then return nil end
		if trankMana[id] == nil then TrankHeilung(id) end
		return trankMana[id] or nil
	end

	-- best healing potion you can use; second value: any healing potion carried
	local function BesterTrank()
		local best, bestHeil, irgendeiner
		for id in pairs(TaschenIDs()) do
			local istTrank = HEILTRAENKE[id] ~= nil
			if not istTrank then
				local _, _, _, _, _, classID, subID = GetItemInfoInstantFn(id)
				istTrank = classID == 0 and subID == 1
			end
			if istTrank then
				local heil = TrankHeilung(id)
				if heil then
					irgendeiner = irgendeiner or id
					if Benutzbar(id) and (not best or heil > bestHeil) then best, bestHeil = id, heil end
				end
			end
		end
		return best, irgendeiner
	end

	-- best mana potion you can use; second value: any mana potion carried
	local function BesterManatrank()
		local best, bestMana, irgendeiner
		for id in pairs(TaschenIDs()) do
			local istTrank = MANATRAENKE[id] ~= nil
			if not istTrank then
				local _, _, _, _, _, classID, subID = GetItemInfoInstantFn(id)
				istTrank = classID == 0 and subID == 1
			end
			if istTrank then
				local mana = TrankMana(id)
				if mana then
					irgendeiner = irgendeiner or id
					if Benutzbar(id) and (not best or mana > bestMana) then best, bestMana = id, mana end
				end
			end
		end
		return best, irgendeiner
	end

	-- seconds left of the potion cooldown (0 = ready)
	local function TrankSperre(id)
		local rest = math.max(0, trankEnde - GetTime())
		local fn = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
		if id and fn then
			local ok, start, dauer = pcall(fn, id)
			if ok and not Geheim(start) and not Geheim(dauer) and start and dauer then
				if dauer > 1.5 and start > 0 then
					rest = math.max(0, start + dauer - GetTime())
					trankEnde = start + dauer
				else
					rest, trankEnde = 0, 0
				end
			end
		end
		return rest
	end

	-- after a cast: was it a healing potion? Then the 2 minute cooldown starts.
	function Vorrat.Getrunken(spellID)
		if not GetItemSpellFn then return end
		if not trankZauber[spellID] then
			for id in pairs(TaschenIDs()) do
				if HEILTRAENKE[id] or MANATRAENKE[id] or TrankHeilung(id) or TrankMana(id) then
					local ok, _, sid = pcall(GetItemSpellFn, id)
					if ok and sid and not Geheim(sid) then trankZauber[sid] = true end
				end
			end
		end
		if trankZauber[spellID] then trankEnde = GetTime() + 120 end
	end

	local trank = Symbol("SquaredAwayArcTrankSymbol", "trankX", "trankY", function()
		GameTooltip:ClearLines()
		local id, irgendeiner = BesterTrank()
		if id then
			pcall(GameTooltip.SetItemByID, GameTooltip, id)
			GameTooltip:AddLine("Du hast " .. (GetItemCountFn(id) or 0) .. " dabei.", 0.4, 0.85, 0.4)
		elseif irgendeiner then
			GameTooltip:AddLine("Heiltrank", 1, 1, 1)
			GameTooltip:AddLine("Für deine Heiltränke ist deine Stufe noch zu niedrig.", 1, 0.3, 0.3, true)
		else
			GameTooltip:AddLine("Heiltrank", 1, 1, 1)
			GameTooltip:AddLine("Kein Heiltrank in der Tasche.", 1, 0.3, 0.3)
		end
		local rest = TrankSperre(id or irgendeiner)
		if rest > 0 then
			GameTooltip:AddLine("Abklingzeit: noch " .. RestText(rest), 1, 0.3, 0.3)
		elseif id then
			GameTooltip:AddLine("Bereit", 0.4, 0.85, 0.4)
		end
	end)

	local manaK = Symbol("SquaredAwayArcManaSymbol", "manaX", "manaY", function()
		GameTooltip:ClearLines()
		local id, irgendeiner = BesterManatrank()
		if id then
			pcall(GameTooltip.SetItemByID, GameTooltip, id)
			GameTooltip:AddLine("Du hast " .. (GetItemCountFn(id) or 0) .. " dabei.", 0.4, 0.85, 0.4)
		elseif irgendeiner then
			GameTooltip:AddLine("Manatrank", 1, 1, 1)
			GameTooltip:AddLine("Für deine Manatränke ist deine Stufe noch zu niedrig.", 1, 0.3, 0.3, true)
		else
			GameTooltip:AddLine("Manatrank", 1, 1, 1)
			GameTooltip:AddLine("Kein Manatrank in der Tasche.", 1, 0.3, 0.3)
		end
		local rest = TrankSperre(id or irgendeiner)
		if rest > 0 then
			GameTooltip:AddLine("Abklingzeit: noch " .. RestText(rest), 1, 0.3, 0.3)
		elseif id then
			GameTooltip:AddLine("Bereit (gleiche Abklingzeit wie Heiltränke)", 0.4, 0.85, 0.4)
		end
	end)

	-- Windstone (Skyborne, 5 Dec 2026): quadrant 4, slot 4. Restores health and mana,
	-- only usable on Zephras Isle, own 2 minute cooldown. Found by item name.
	local BILD_WIND = "Interface\\Icons\\INV_Misc_Gem_Diamond_02"
	local windIDs = {} -- itemID -> true / false (is it a windstone?)
	local function IstWindstein(id)
		if windIDs[id] ~= nil then return windIDs[id] end
		local fn = (C_Item and C_Item.GetItemNameByID) or (C_Item and C_Item.GetItemInfo) or GetItemInfo
		if not fn then return false end
		local ok, name = pcall(fn, id)
		if not ok or type(name) ~= "string" or Geheim(name) then return false end -- not loaded yet: ask again later
		local l = name:lower()
		local ja = l == "windstein" or l == "windstone" or l == "windsteine" or l == "windstones"
		windIDs[id] = ja
		return ja
	end
	local function Windstein()
		for id in pairs(TaschenIDs()) do
			if IstWindstein(id) then return id end
		end
	end
	local istSkyborne = false
	do
		local name, datei = UnitRace("player")
		for _, t in ipairs({ name, datei }) do
			if type(t) == "string" and not Geheim(t) and t:lower():find("sky", 1, true) then istSkyborne = true end
		end
	end
	local function WindSperre(id)
		local fn = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
		if not (id and fn) then return 0 end
		local ok, start, dauer = pcall(fn, id)
		if ok and not Geheim(start) and not Geheim(dauer) and start and dauer and dauer > 1.5 and start > 0 then
			return math.max(0, start + dauer - GetTime()), dauer
		end
		return 0
	end

	-- On Zephras Isle? Only there the windstone works (Andreas, 10 Dec 2026:
	-- then the icon is only shown there). Only the place counts: the zone name has "zephra",
	-- or your map or one above it is the isle (2521), e.g. in a town there.
	-- 15 Dec 2026 (Andreas, in Darnassus): before, "the game says the stone is usable" counted
	-- too and was remembered for the whole continent, so the icon came up outside the isle.
	local KARTE_ZEPHRAS = 2521
	local function AufZephyr()
		if SquaredAwayDB and SquaredAwayDB.zephyrInstanz then SquaredAwayDB.zephyrInstanz = nil end -- old, wrong memory
		for _, fn in ipairs({ GetRealZoneText, GetZoneText }) do
			if fn then
				local ok, z = pcall(fn)
				if ok and type(z) == "string" and not Geheim(z) and z:lower():find("zephra", 1, true) then return true end
			end
		end
		if not (C_Map and C_Map.GetBestMapForUnit) then return false end
		local ok, karte = pcall(C_Map.GetBestMapForUnit, "player")
		if not ok or type(karte) ~= "number" or Geheim(karte) then return false end
		for _ = 1, 6 do
			if karte == KARTE_ZEPHRAS then return true end
			local okI, info = pcall(C_Map.GetMapInfo, karte)
			karte = okI and info and info.parentMapID
			if type(karte) ~= "number" or karte == 0 then return false end
		end
		return false
	end
	Vorrat.AufZephyr = AufZephyr
	-- the windstone icon (Andreas, 10 Dec 2026): only with a stone in the bags, on the isle
	function Vorrat.WindDa() return (Windstein() and AufZephyr()) and true or false end

	local wind = Symbol("SquaredAwayArcWindSymbol", "windX", "windY", function()
		GameTooltip:ClearLines()
		local id = Windstein()
		if id then
			pcall(GameTooltip.SetItemByID, GameTooltip, id)
			GameTooltip:AddLine("Du hast " .. (GetItemCountFn(id) or 0) .. " dabei.", 0.4, 0.85, 0.4)
			if not Benutzbar(id) then
				GameTooltip:AddLine("Nur auf der Zephras-Insel benutzbar.", 1, 0.3, 0.3)
			end
		else
			GameTooltip:AddLine("Windstein", 1, 1, 1)
			GameTooltip:AddLine("Kein Windstein in der Tasche.", 1, 0.3, 0.3)
		end
		local rest = WindSperre(id)
		if rest > 0 then
			GameTooltip:AddLine("Abklingzeit: noch " .. RestText(rest), 1, 0.3, 0.3)
		elseif id and Benutzbar(id) then
			GameTooltip:AddLine("Bereit", 0.4, 0.85, 0.4)
		end
	end)

	local werteK = Symbol("SquaredAwayArcWerteSymbol", "werteX", "werteY", function()
		GameTooltip:ClearLines()
		local n = 0
		for _, w in ipairs(WERTE) do if werte[w.key] then n = n + 1 end end
		local alle = n == #WERTE
		GameTooltip:AddLine("Werte-Buffs: " .. n .. " von " .. #WERTE, alle and 0.4 or 1, alle and 0.85 or 0.82, alle and 0.4 or 0)
		for _, w in ipairs(WERTE) do
			local b = werte[w.key]
			local r = b and Rest(b.ende)
			if b and (not r or r > 0) then
				GameTooltip:AddDoubleLine("  " .. w.name, (b.name or "") .. (r and ("  " .. RestText(r)) or ""), 1, 1, 1, 0.4, 0.85, 0.4)
				for _, z in ipairs(BuffZeilen(b)) do
					-- Restzeit steht schon rechts: Zeilen mit "verbleibend"/"remaining" weglassen
					local lz = z:lower()
					if not lz:find("verbleibend", 1, true) and not lz:find("remaining", 1, true) then
						GameTooltip:AddLine("      " .. z, 0.75, 0.75, 0.75, true)
					end
				end
			else
				local dabei, bestes = BesterWertAlle(w.key)
				local id = dabei or bestes
				GameTooltip:AddDoubleLine("  " .. w.name, id and ((ItemName(id) or ("Gegenstand " .. id)) .. ((GetItemCountFn(id) or 0) > 0 and "  (dabei)" or "")) or "fehlt", 1, 1, 1, 1, 0.3, 0.3)
			end
		end
	end)

	-- Heals in quadrant 4 after the mana potion (Andreas, 7 Dec 2026), for every class
	-- with healing spells on itself. Only shown once the spell is learned. A click casts
	-- the highest rank you know on you (cast by name). HoTs show their time left on you.
	-- ids: strongest spell family first (priest: Greater Heal before Heal before Lesser Heal).
	local HEILE_JE_KLASSE = {
		DRUID = {
			{ key = "heilber", label = "Healing Touch", ids = { 5185 } },
			{ key = "verjuengung", label = "Rejuvenation", ids = { 774 }, hot = 12 },
		},
		PALADIN = {
			{ key = "hlicht", label = "Holy Light", ids = { 635 } },
			{ key = "lblitz", label = "Flash of Light", ids = { 19750 } },
		},
		PRIEST = {
			{ key = "pheil", label = "Heal", ids = { 2060, 2054, 2050 } },
			{ key = "erneuerung", label = "Renew", ids = { 139 }, hot = 15 },
		},
		SHAMAN = {
			{ key = "welle", label = "Healing Wave", ids = { 331 } },
			{ key = "kwelle", label = "Lesser Healing Wave", ids = { 8004 } },
		},
	}
	local HEILE = HEILE_JE_KLASSE[KLASSE] or {}
	local function Kennt(id)
		return ((IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id))) and true or false
	end
	-- the spell of this icon you know (nil = not learned yet)
	local function HeilID(h)
		for _, id in ipairs(h.ids) do
			if Kennt(id) then h.id = id; return id end
		end
		h.id = nil
	end
	local HoechsterRang = Arc.HoechsterRang -- from the spellbook (ArcBasis.lua)
	Vorrat.HeilID = HeilID
	for _, h in ipairs(HEILE) do
		h.knopf = Symbol("SquaredAwayArc_" .. h.key, h.key .. "X", h.key .. "Y", function()
			local id = HeilID(h)
			local name = id and SpellName(id) or h.label
			ZauberTooltip(id and (HoechsterRang(id)), name, name)
			if h.hot and h.ende and h.ende > GetTime() then
				GameTooltip:AddLine("Auf dir: noch " .. RestText(h.ende - GetTime()), 0.4, 0.85, 0.4)
			end
		end)
		h.knopf:Hide()
	end
	-- quadrant 4 closes up (Andreas, 7 Dec 2026): no empty slot. Bandage and healing
	-- potion always, then mana potion (classes with mana), druid heals (when known),
	-- windstone (Skyborne or carried) always last. Icons switched off in the settings
	-- give up their slot too.
	local function Aus(key) return db and db.symbolAus and db.symbolAus[key] end
	Vorrat.heile = HEILE
	-- in combat the buffs cannot be read: count Rejuvenation from the cast (12 s)
	function Vorrat.Geheilt(spellID)
		local name = SpellName(spellID)
		if not name or Geheim(name) then return end
		for _, h in ipairs(HEILE) do
			if h.hot and h.id and name == SpellName(h.id) then
				local aufMich = not UnitExists("target") or UnitIsUnit("target", "player")
					or not UnitIsFriend("player", "target")
				if aufMich then h.ende = GetTime() + h.hot end
			end
		end
	end

	-- gleicher Abstand wie zwischen Aura-, Siegel- und Segen-Symbol (rund 52 Punkte),
	-- von der Waffe bei 9 Uhr aus im Uhrzeigersinn den Bogen entlang
	-- quadrant 2: slot 1 is the weapon, then food, kits, stat buffs, hearthstone;
	-- quadrant 4: bandage, healing potion (fixed slots for every class)
	function Vorrat.Layout(r)
		SymbolPlatz(essen, "essen", 2, 2, r)
		-- mage: conjured water, then conjured food right after the food; the others move on
		local w = 0
		if Vorrat.WasserKennt() and not Aus("wasser") then
			SymbolPlatz(Vorrat.wasser, "wasser", 2, 3 + w, r)
			w = w + 1
		end
		if Vorrat.BrotKennt() and not Aus("brot") then
			SymbolPlatz(Vorrat.brot, "brot", 2, 3 + w, r)
			w = w + 1
		end
		SymbolPlatz(set, "set", 2, 3 + w, r)
		SymbolPlatz(werteK, "werte", 2, 4 + w, r)
		SymbolPlatz(heim, "heim", 2, 5 + w, r)
		local nr = 0
		local function Naechster(k, key)
			if Aus(key) then return end
			nr = nr + 1
			SymbolPlatz(k, key, 4, nr, r)
		end
		if MitErsteHilfe() then Naechster(verband, "verband") else verband:Hide() end
		Naechster(trank, "trank")
		if ManaGeht() then Naechster(manaK, "mana") else manaK:Hide() end
		for _, h in ipairs(HEILE) do
			if HeilID(h) then Naechster(h.knopf, h.key) end
		end
		if Vorrat.WindDa() then Naechster(wind, "wind") else wind:Hide() end
	end

	local function Minuten(knopf, rest)
		if rest and rest > 0 then
			knopf.text:SetText(rest >= 60 and tostring(math.ceil(rest / 60)) or (math.ceil(rest) .. "s"))
			if rest <= 60 then knopf.text:SetTextColor(0.89, 0.29, 0.29)
			elseif rest <= 300 then knopf.text:SetTextColor(0.95, 0.8, 0.2)
			else knopf.text:SetTextColor(0.4, 0.85, 0.4) end
		else
			knopf.text:SetText("")
		end
	end

	-- grey in combat or when missing; thin green/red border always
	local function Farbe(knopf, an)
		local grau = ImKampf() or not an
		knopf.bild:SetDesaturated(grau)
		knopf:SetAlpha(an and 1 or 0.7)
		RandFarbe(knopf, an)
	end

	-- Für die Klick-Knöpfe: welcher Gegenstand wird bei einem Klick benutzt?
	Vorrat.essen, Vorrat.set, Vorrat.werte, Vorrat.heim = essen, set, werteK, heim
	Vorrat.verband = verband
	Vorrat.trank = trank
	Vorrat.mana = manaK
	Vorrat.mitMana = mitMana
	Vorrat.wind = wind
	Vorrat.mitWind = istSkyborne
	function Vorrat.WindZiel()
		local id = Windstein()
		if id and (GetItemCountFn(id) or 0) > 0 then return id end
	end
	function Vorrat.ManaZiel()
		local id = BesterManatrank()
		if id and (GetItemCountFn(id) or 0) > 0 then return id end
	end
	function Vorrat.TrankZiel()
		local id = BesterTrank()
		if id and (GetItemCountFn(id) or 0) > 0 then return id end
	end
	function Vorrat.VerbandZiel()
		local id = BesterVerband()
		if id and (GetItemCountFn(id) or 0) > 0 then return id end
	end
	Vorrat.RUHESTEIN = RUHESTEIN

	-- bestes Essen in der Tasche
	-- Click on food: the food you ate last, if you still carry it,
	-- otherwise the best food in your bags
	function Vorrat.EssenZiel()
		-- a drink kept by mistake as the last food is forgotten
		if db and db.letztesEssen and (Vorrat.IstGetraenk(db.letztesEssen) or Vorrat.IstHerbeiEssen(db.letztesEssen)) then
			db.letztesEssen = nil
		end
		if db and db.letztesEssen and (GetItemCountFn(db.letztesEssen) or 0) > 0 then
			return db.letztesEssen
		end
		return TaschenEssen()
	end

	-- bestes passendes Rüstungsset in der Tasche für den ersten Platz ohne Set
	function Vorrat.SetZiel()
		local _, _, plaetze = SetStatus()
		for _, p in ipairs(plaetze) do
			if not p.drauf then
				local ilvl = select(4, (C_Item and C_Item.GetItemInfo or GetItemInfo)(p.link))
				local dabei = BestesSet(ilvl)
				if dabei then return dabei, p.slot, p.name end
			end
		end
	end

	-- beste Rolle oder bestes Elixier in der Tasche für den ersten fehlenden Wert
	function Vorrat.WerteZiel()
		for _, w in ipairs(WERTE) do
			local b = werte[w.key]
			local r = b and Rest(b.ende)
			if not b or (r and r <= 0) then
				-- the item last used for this stat, if still in the bags,
				-- otherwise the best one you carry
				local dabei, zuletzt
				for id, t in pairs(db and db.letzteWerte or {}) do
					if (GetItemCountFn(id) or 0) > 0 and WertMenge(id, w.key) > 0 and (not zuletzt or t > zuletzt) then
						dabei, zuletzt = id, t
					end
				end
				dabei = dabei or BesterWertAlle(w.key)
				if dabei and (GetItemCountFn(dabei) or 0) > 0 then return dabei, w.name end
			end
		end
	end

	function Vorrat.Zeichnen()
		-- Essen
		essen:Show()
		local r = satt and Rest(satt.ende)
		if satt and r and r <= 0 then satt = nil; r = nil end
		if satt then
			essen.bild:SetTexture(satt.icon or BILD_ESSEN)
			Farbe(essen, true)
			Minuten(essen, r)
		else
			local dabei, bestes = BestesEssen()
			local id = TaschenEssen() or dabei or bestes
			essen.bild:SetTexture((id and GetItemIconFn and GetItemIconFn(id)) or BILD_ESSEN)
			Farbe(essen, false)
			Minuten(essen, nil)
		end

		-- Rüstungssets
		set:Show()
		local hat, gesamt = SetStatus()
		local dabeiSet, bestesSet = BestesSet(999)
		local idSet = dabeiSet or bestesSet
		set.bild:SetTexture((idSet and GetItemIconFn and GetItemIconFn(idSet)) or BILD_SET)
		Farbe(set, gesamt > 0 and hat == gesamt)
		-- always the count, like the stat buffs (Andreas, 4 Dec 2026):
		-- green when all are on, yellow for 2 or 3, red for 1 or none
		if gesamt > 0 then
			set.text:SetText(hat .. "/" .. gesamt)
			if hat == gesamt then set.text:SetTextColor(0.4, 0.85, 0.4)
			elseif hat >= 2 then set.text:SetTextColor(0.95, 0.8, 0.2)
			else set.text:SetTextColor(0.89, 0.29, 0.29) end
		else
			set.text:SetText("")
		end

		-- Ruhestein (nur wenn er in der Tasche ist)
		if (GetItemCountFn(RUHESTEIN) or 0) > 0 then
			heim:Show()
			heim.bild:SetTexture((GetItemIconFn and GetItemIconFn(RUHESTEIN)) or "Interface\\Icons\\INV_Misc_Rune_01")
			local rest = RuhesteinCD()
			heim.bild:SetDesaturated(ImKampf() or rest > 0)
			heim:SetAlpha(rest > 0 and 0.7 or 1)
			RandFarbe(heim, rest <= 0)
			if rest > 0 then
				heim.text:SetText(rest >= 60 and tostring(math.ceil(rest / 60)) or (math.ceil(rest) .. "s"))
				heim.text:SetTextColor(0.89, 0.29, 0.29)
			else
				heim.text:SetText("")
			end
		else
			heim:Hide()
		end

		-- Magier: herbeigezaubertes Wasser (Q2 nach dem Essen); Layout, wenn es dazukommt
		Vorrat.WasserZeichnen()
		Vorrat.BrotZeichnen()
		-- one number for both: water known, food known
		local mitWasser = (Vorrat.WasserKennt() and 1 or 0) + (Vorrat.BrotKennt() and 2 or 0)
		if mitWasser ~= Vorrat.wasserLayout and not ImKampf() then
			Vorrat.wasserLayout = mitWasser
			if Layout then Layout() end
		end

		-- Verband: immer da (Andreas, 3 Dez 2026); ohne Verband grau mit rotem Rand.
		-- Im Kampf nicht grau, wenn bereit, dort braucht man ihn.
		-- 10 Dez 2026: nur mit dem Beruf Erste Hilfe; sonst weg, und Q4 rückt auf
		local mitEH = MitErsteHilfe()
		if mitEH ~= Vorrat.ehLayout and not ImKampf() then
			Vorrat.ehLayout = mitEH
			if Layout then Layout() end
		end
		local vid, virgend = BesterVerband()
		if not mitEH then
			Fluessig(verband, "verband", 0, 60, false)
			verband:Hide()
		else
			verband:Show()
			if vid or virgend then
				local zeigen = vid or virgend
				verband.bild:SetTexture((GetItemIconFn and GetItemIconFn(zeigen)) or BILD_VERBAND)
				local rest = VerbandSperre()
				local bereit = vid ~= nil and rest <= 0
				verband.bild:SetDesaturated(not bereit)
				verband:SetAlpha(bereit and 1 or 0.7)
				RandFarbe(verband, bereit)
				if rest > 0 then
					verband.text:SetText(math.ceil(rest) .. "s")
					verband.text:SetTextColor(0.89, 0.29, 0.29)
				else
					verband.text:SetText(tostring(GetItemCountFn(zeigen) or 0))
					verband.text:SetTextColor(1, 1, 1)
				end
				Fluessig(verband, "verband", rest, 60, true)
			else
				Fluessig(verband, "verband", 0, 60, false)
				verband.bild:SetTexture(BILD_VERBAND)
				verband.bild:SetDesaturated(true)
				verband:SetAlpha(0.7)
				RandFarbe(verband, false)
				verband.text:SetText("")
			end
		end

		-- Heiltrank: immer da (Andreas, 3 Dez 2026); ohne Trank grau mit rotem Rand.
		-- Im Kampf nicht grau, wenn bereit
		-- 18 Dez 2026 (Andreas): nur ein Trank, den du auch trinken kannst; zu hohe zählen nicht
		local zeigen = BesterTrank()
		trank:Show()
		if zeigen then
			trank.bild:SetTexture((GetItemIconFn and GetItemIconFn(zeigen)) or BILD_TRANK)
			local rest = TrankSperre(zeigen)
			local bereit = rest <= 0
			trank.bild:SetDesaturated(not bereit)
			trank:SetAlpha(bereit and 1 or 0.7)
			RandFarbe(trank, bereit)
			if rest > 0 then
				trank.text:SetText(rest >= 60 and tostring(math.ceil(rest / 60)) or (math.ceil(rest) .. "s"))
				trank.text:SetTextColor(0.89, 0.29, 0.29)
			else
				trank.text:SetText(tostring(GetItemCountFn(zeigen) or 0))
				trank.text:SetTextColor(1, 1, 1)
			end
			Fluessig(trank, "heil", rest, 120, true)
		else
			Fluessig(trank, "heil", 0, 120, false)
			trank.bild:SetTexture(BILD_TRANK)
			trank.bild:SetDesaturated(true)
			trank:SetAlpha(0.7)
			RandFarbe(trank, false)
			trank.text:SetText("")
		end

		-- Manatrank (nur Klassen mit Mana); seit 5 Dez 2026 immer da wie der Heiltrank,
		-- ohne Trank grau mit rotem Rand. Teilt sich die Abklingzeit mit dem Heiltrank
		local mid
		local manaGeht = ManaGeht()
		if manaGeht ~= Vorrat.manaLayout and not ImKampf() then
			Vorrat.manaLayout = manaGeht
			if Layout then Layout() end
		end
		if manaGeht then mid = BesterManatrank() end
		if not manaGeht then
			manaK:Hide()
		elseif not mid then
			Fluessig(manaK, "mana", 0, 120, false)
			manaK:Show()
			manaK.bild:SetTexture(BILD_MANA)
			manaK.bild:SetDesaturated(true)
			manaK:SetAlpha(0.7)
			RandFarbe(manaK, false)
			manaK.text:SetText("")
		else
			manaK:Show()
			local zeigen = mid
			manaK.bild:SetTexture((GetItemIconFn and GetItemIconFn(zeigen)) or BILD_MANA)
			local rest = TrankSperre(zeigen)
			local bereit = rest <= 0
			manaK.bild:SetDesaturated(not bereit)
			manaK:SetAlpha(bereit and 1 or 0.7)
			RandFarbe(manaK, bereit)
			if rest > 0 then
				manaK.text:SetText(rest >= 60 and tostring(math.ceil(rest / 60)) or (math.ceil(rest) .. "s"))
				manaK.text:SetTextColor(0.89, 0.29, 0.29)
			else
				manaK.text:SetText(tostring(GetItemCountFn(zeigen) or 0))
				manaK.text:SetTextColor(1, 1, 1)
			end
			Fluessig(manaK, "mana", rest, 120, true)
		end

		-- Windstein (Skyborne, oder wer einen dabei hat): Anzahl, eigene Abklingzeit.
		-- 10 Dez 2026: nur auf der Zephras-Insel (nur dort benutzbar), sonst weg und Q4
		-- rückt auf. Während der Abklingzeit weht Wind über das Icon und legt sich.
		local wid = Windstein()
		local windDa = (wid and AufZephyr()) and true or false
		if windDa ~= Vorrat.windLayout and not ImKampf() then
			Vorrat.windLayout = windDa
			if Layout then Layout() end
		end
		if not windDa then
			Fluessig(wind, "wind", 0, 1, false)
			wind:Hide()
		else
			wind:Show()
			wind.bild:SetTexture((wid and GetItemIconFn and GetItemIconFn(wid)) or BILD_WIND)
			local rest, dauer = WindSperre(wid)
			local bereit = wid ~= nil and rest <= 0 and Benutzbar(wid)
			wind.bild:SetDesaturated(not bereit)
			wind:SetAlpha(bereit and 1 or 0.7)
			RandFarbe(wind, bereit)
			if rest > 0 then
				wind.text:SetText(rest >= 60 and tostring(math.ceil(rest / 60)) or (math.ceil(rest) .. "s"))
				wind.text:SetTextColor(0.89, 0.29, 0.29)
			elseif wid then
				wind.text:SetText(tostring(GetItemCountFn(wid) or 0))
				wind.text:SetTextColor(1, 1, 1)
			else
				wind.text:SetText("")
			end
			Fluessig(wind, "wind", rest, dauer or 120, true)
		end

		-- Druiden-Heilungen: grau, wenn gerade nicht wirkbar (zu wenig Mana);
		-- Verjüngung: Restzeit auf dir (außerhalb des Kampfes aus den Buffs)
		local buffs
		for _, h in ipairs(HEILE) do
			if not HeilID(h) then
				h.knopf:Hide()
			else
				h.knopf:Show()
				local tex = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(h.id)) or (GetSpellTexture and GetSpellTexture(h.id))
				if tex and not Geheim(tex) then h.knopf.bild:SetTexture(tex); h.bild = tex end
				-- enough mana for the rank the click casts, not for rank 1
				local ok, nutzbar
				local rangID = HoechsterRang(h.id)
				if C_Spell and C_Spell.IsSpellUsable then ok, nutzbar = pcall(C_Spell.IsSpellUsable, rangID)
				elseif IsUsableSpell then ok, nutzbar = pcall(IsUsableSpell, rangID) end
				local unklar = not ok or Geheim(nutzbar)
				local bereit = unklar or nutzbar and true or false
				h.knopf.bild:SetDesaturated(not bereit)
				h.knopf:SetAlpha(bereit and 1 or 0.7)
				-- thin border, the same for every heal (Andreas, 17 Dec 2026): green = you can
				-- cast it now, red = not enough mana. That a HoT runs on you, the seconds say.
				if unklar then RandFarbe(h.knopf, "unklar") else RandFarbe(h.knopf, bereit) end
				if h.hot then
					if not ImKampf() then
						buffs = buffs or BuffsLesen()
						if buffs then
							h.ende = nil
							local name = SpellName(h.id)
							for _, a in ipairs(buffs) do
								if a.vonMir and (a.name == name or a.icon == h.bild or a.spell == h.id) and a.ende and a.ende > 0 then h.ende = a.ende end
							end
						end
					end
					local rest = h.ende and (h.ende - GetTime()) or 0
					if rest > 0 then
						h.knopf.text:SetText(math.ceil(rest) .. "s")
						h.knopf.text:SetTextColor(0.4, 0.85, 0.4)
					else
						h.ende = nil
						h.knopf.text:SetText("")
					end
				end
			end
		end

		-- Werte-Buffs
		werteK:Show()
		local n = 0
		for _, w in ipairs(WERTE) do
			local b = werte[w.key]
			if b then
				local rr = Rest(b.ende)
				if rr and rr <= 0 then werte[w.key] = nil else n = n + 1 end
			end
		end
		werteK.bild:SetTexture(BILD_WERTE)
		Farbe(werteK, n > 0)
		werteK.text:SetText(n .. "/" .. #WERTE)
		if n == #WERTE then werteK.text:SetTextColor(0.4, 0.85, 0.4)
		elseif n > 0 then werteK.text:SetTextColor(0.95, 0.8, 0.2)
		else werteK.text:SetTextColor(0.89, 0.29, 0.29) end
	end
end

Arc.Vorrat = Vorrat
