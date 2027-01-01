-- Squared Away: arcs (from SiegelBogen)
-- Merge step 3: every class uses the arcs, the hunter too (outer = ammo,
-- middle = aspect, inner = pet). The old hunter icon strip in Core.lua stays
-- hidden while the arcs are on.
--
-- Icon places around the arc, the same for every class (Andreas, 3 Dec 2026):
--   quadrant 1 (left bottom, from 7 o'clock up): class and race icons,
--     hunter: 1 ammo, 2 aspect, 3 pet; warrior: 1 Battle Shout; then Elune's Light
--   quadrant 2 (left top, from 9 o'clock up): 1 weapon, 2 food, 3 armor kits,
--     4 stat buffs, 5 hearthstone
--   quadrant 3 (right top, from 3 o'clock up): the shaman's totems (ArcTotem.lua)
--   quadrant 4 (right bottom, from 5 o'clock up): 1 bandage, 2 healing potion
-- A slot keeps its place even when the icon before it is hidden, except in quadrant 4:
-- there the icons close up (bandage, healing potion, mana, druid heals, windstone last).
-- Drei Bögen um den Charakter, von 7 Uhr über 12 Uhr bis 5 Uhr, unten offen:
--   außen: Aura-Bogen, blau wenn deine Aura aktiv ist, rot wenn keine (seit 8 Dez 2026)
--   Mitte: Siegel-Bogen, läuft mit der Restzeit des Siegels ab, Zahl unten in der Lücke
--   innen: Segen-Bogen, läuft über die Dauer des Segens ab
--   Ein Bogen ohne Wirkung bleibt als schwache graue Linie stehen.
-- Dazu Symbole für Aura, Siegel, Segen, Waffe (Gewichtsstein), Essen,
-- Rüstungssets und Werte-Buffs.
-- Im Kampf sind Buffs gesperrt. Darum zählt das Addon dort selbst mit, ab dem
-- Moment, in dem du einen Zauber wirkst, und prüft außerhalb des Kampfes
-- gegen die echten Buffs nach.

local ADDON, ns = ...

-- the shared tools from ArcBasis.lua (split 0.4.4)
local Arc = ns.Arc
local istJaeger, istPaladin, PUNKTE, START_WINKEL, BOGEN_WINKEL, Print = Arc.istJaeger, Arc.istPaladin, Arc.PUNKTE, Arc.START_WINKEL, Arc.BOGEN_WINKEL, Arc.Print
local Test, Geheim, A, ImKampf, InInstanz, Versteckt = Arc.Test, Arc.Geheim, Arc.A, Arc.ImKampf, Arc.InInstanz, Arc.Versteckt
local SpellName, GetItemInfoInstantFn, GetItemCountFn, GetItemIconFn, GetItemSpellFn, ItemName = Arc.SpellName, Arc.GetItemInfoInstantFn, Arc.GetItemCountFn, Arc.GetItemIconFn, Arc.GetItemSpellFn, Arc.ItemName
local BuffsLesen, f, alleBoegen, T, Dauer, Bogen = Arc.BuffsLesen, Arc.f, Arc.alleBoegen, Arc.T, Arc.Dauer, Arc.Bogen
local BogenSetzen, zahl, warnung, warnText, Fehlt, Symbol = Arc.BogenSetzen, Arc.zahl, Arc.warnung, Arc.warnText, Arc.Fehlt, Arc.Symbol
local RandFarbe, Fluessig, ZauberTooltip, RestText, RingRadius, Platz = Arc.RandFarbe, Arc.Fluessig, Arc.ZauberTooltip, Arc.RestText, Arc.RingRadius, Arc.Platz
local SYMBOL_KEYS, SymboleZurueck, SymbolPlatz, Art = Arc.SYMBOL_KEYS, Arc.SymboleZurueck, Arc.SymbolPlatz, Arc.Art
local db -- the settings; handed to ArcBasis with Arc.SetzeDB after login
local Layout -- set further down; handed to ArcBasis with Arc.SetzeLayout


-- While the old SiegelBogen addon is still on, the arcs stay off here
-- (only its settings are copied once), so nothing shows twice.
local aus = false

local SIEGEL_DAUER = 30 -- bis die echte Dauer einmal gesehen wurde
local siegelDauer

local siegelEnde, siegelName, siegelSpell, siegelIcon
local SIEGEL_BILD = "Interface\\Icons\\Ability_ThunderBolt"
local auraAktiv, auraSpell, auraIcon
local segenEnde, segenDauer, segenName, segenSpell, segenIcon
local SEGEN_DAUER = 3600
local nachUrteilPruefen = false


---------------------------------------------------------------------------
-- Gewichtssteine (stumpfe Waffen) und Wetzsteine (scharfe Waffen)
-- Daten aus SquaredAway / ForeverDB: { Art, Mindeststufe, Gegenstandsstufe }
---------------------------------------------------------------------------
local STEINE = {
	[3239] = { "blunt", 1, 5 },   -- Rauer Gewichtsstein
	[3240] = { "blunt", 5, 15 },  -- Grober Gewichtsstein
	[3241] = { "blunt", 15, 25 }, -- Schwerer Gewichtsstein
	[7965] = { "blunt", 25, 35 }, -- Robuster Gewichtsstein
	[12643] = { "blunt", 35, 45 }, -- Verdichteter Gewichtsstein
	[2862] = { "sharp", 1, 5 },
	[287978] = { "sharp", 1, 5 },
	[2863] = { "sharp", 5, 15 },
	[2871] = { "sharp", 15, 25 },
	[7964] = { "sharp", 25, 35 },
	[12404] = { "sharp", 35, 45 },
	[18262] = { "sharp", 50, 60 },
	[287980] = { "sharp", 1, 60 },
}
local STEIN_BILD = {
	blunt = "Interface\\Icons\\INV_Stone_WeightStone_01",
	sharp = "Interface\\Icons\\INV_Stone_SharpeningStone_01",
}
local steinEnde, steinItem
local steinZauber = {}


-- "blunt" (Streitkolben, Hammer, Stab), "sharp" (Schwert, Axt, Dolch, Stangenwaffe) oder nil
local function Schneide()
	local id = GetInventoryItemID("player", 16)
	if not id or not GetItemInfoInstantFn then return nil end
	local _, _, _, _, _, classID, subID = GetItemInfoInstantFn(id)
	if classID ~= 2 then return nil end
	if subID == 4 or subID == 5 or subID == 10 then return "blunt" end
	if subID == 0 or subID == 1 or subID == 6 or subID == 7 or subID == 8 or subID == 15 then return "sharp" end
end

-- Waffenfertigkeit der Waffe in der Haupthand: Name, Wert, Höchstwert (oder nil).
-- Gelesen aus der Fertigkeitenliste des Spiels (Höchstwert = 5 x Stufe).
local FERTIGKEIT_NAMEN = {
	[0] = { "axes", "one-handed axes", "äxte", "einhandäxte" },
	[1] = { "two-handed axes", "zweihandäxte" },
	[4] = { "maces", "one-handed maces", "streitkolben", "einhandstreitkolben" },
	[5] = { "two-handed maces", "zweihandstreitkolben" },
	[6] = { "polearms", "stangenwaffen" },
	[7] = { "swords", "one-handed swords", "schwerter", "einhandschwerter" },
	[8] = { "two-handed swords", "zweihandschwerter" },
	[10] = { "staves", "stäbe" },
	[13] = { "unarmed", "waffenlos", "faustwaffen", "fist weapons" }, -- Faustwaffen steigern "Waffenlos"
	[15] = { "daggers", "dolche" },
}
-- Forever: skill line IDs per weapon subclass (C_SkillInfo.GetSkillLineInfoByID)
local FERTIGKEIT_LINIE = {
	[0] = 44, [1] = 172, [4] = 54, [5] = 160, [6] = 229, [7] = 43, [8] = 55,
	[10] = 136, [13] = 162, [15] = 173,
}
-- reads one skill line; Forever returns several values, newer clients a table
local function LinieLesen(linie)
	if not (C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID) then return nil end
	local ok, a, b, c = pcall(C_SkillInfo.GetSkillLineInfoByID, linie)
	if not ok or a == nil or Geheim(a) then return nil end
	if type(a) == "table" then
		local rang = a.skillRank or a.rank
		local max = a.skillMaxRank or a.maxRank
		if type(rang) == "number" and type(max) == "number" then
			return { name = a.skillName or a.name or "", rang = rang, max = max }
		end
		return nil
	end
	if type(b) == "number" and type(c) == "number" then
		return { name = tostring(a), rang = b, max = c }
	end
end

local fertigkeitCache, fertigkeitZeit = nil, 0
local function WaffenFertigkeit()
	if GetTime() - fertigkeitZeit < 1 then return fertigkeitCache end
	fertigkeitZeit = GetTime()
	fertigkeitCache = nil
	local id = GetInventoryItemID("player", 16)
	if not id or not GetItemInfoInstantFn then return nil end
	local _, _, _, _, _, classID, subID = GetItemInfoInstantFn(id)
	if classID ~= 2 then return nil end
	-- Forever way: by skill line ID
	local linie = FERTIGKEIT_LINIE[subID]
	if linie then
		fertigkeitCache = LinieLesen(linie)
		if fertigkeitCache then return fertigkeitCache end
	end
	-- old Classic way: by name in the skill list
	local namen = FERTIGKEIT_NAMEN[subID]
	if not namen or not GetNumSkillLines or not GetSkillLineInfo then return nil end
	local ok, n = pcall(GetNumSkillLines)
	if not ok or not n or Geheim(n) then return nil end
	for i = 1, n do
		local ok2, name, header, _, rang, temp, mod, max = pcall(GetSkillLineInfo, i)
		if ok2 and name and not header and not Geheim(name) and type(rang) == "number" and type(max) == "number" then
			local l = name:lower()
			for _, w in ipairs(namen) do
				if l == w then
					fertigkeitCache = { name = name, rang = rang + (tonumber(temp) or 0), max = max }
					return fertigkeitCache
				end
			end
		end
	end
	return nil
end

local function SteinBesser(a, b)
	if not b then return true end
	local da, dbb = STEINE[a], STEINE[b]
	if da[2] ~= dbb[2] then return da[2] > dbb[2] end
	return da[3] > dbb[3]
end

-- bester Stein für die Waffe: zuerst einer, den du dabei hast, sonst der beste für deine Stufe
local function BesterStein(art)
	local stufe = UnitLevel("player") or 1
	local dabei, irgendeiner
	for id, d in pairs(STEINE) do
		if d[1] == art and d[2] <= stufe then
			if SteinBesser(id, irgendeiner) then irgendeiner = id end
			if (GetItemCountFn(id) or 0) > 0 and SteinBesser(id, dabei) then dabei = id end
		end
	end
	return dabei or irgendeiner, irgendeiner
end

-- welcher Stein gehört zu diesem Zauber (Benutzen eines Steins)?
local function SteinZuZauber(spellID)
	if steinZauber[spellID] then return steinZauber[spellID] end
	if not GetItemSpellFn then return nil end
	for id in pairs(STEINE) do
		local ok, _, sid = pcall(GetItemSpellFn, id)
		if ok and sid and not Geheim(sid) then steinZauber[sid] = id end
	end
	return steinZauber[spellID]
end


-- 8 Dec 2026 (Andreas): every arc as thick as the druid's (4)
local siegelBogen = Bogen(160, 4)
local auraBogen = Bogen(146, 4)
local segenBogen = Bogen(132, 4)
-- Learned already? (17 Dec 2026, Andreas: a learned icon is on the arc at once, not only
-- after the first cast.) Either used before, or one of the ranks is in the spellbook.
-- PaladinErster = what a click casts as long as you have not chosen one yourself.
local PALADIN_ERSTE = {
	siegel = { 20293, 20292, 20291, 20290, 20289, 20288, 20287, 21084, 20154 }, -- Righteousness
	aura = { 10293, 10292, 1032, 10291, 643, 10290, 465 },                      -- Devotion Aura
	segen = { 25291, 19838, 19837, 19836, 19835, 19834, 19740 },                -- Blessing of Might
}
local function PaladinErster(key)
	for _, id in ipairs(PALADIN_ERSTE[key]) do
		if (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) then return id end
	end
end
local function PaladinKann(key)
	if not istPaladin then return false end
	if key == "siegel" and db.letztesSiegel then return true end
	if key == "aura" and db.letzteAura then return true end
	if key == "segen" and db.letzterSegen then return true end
	return PaladinErster(key) ~= nil
end
siegelBogen.setup = function() if not istPaladin then return false end return PaladinKann("siegel") and { 0.94, 0.62, 0.15 } or nil end
auraBogen.setup = function() if not istPaladin then return false end return PaladinKann("aura") and { 0.35, 0.6, 1 } or nil end
segenBogen.setup = function() if not istPaladin then return false end return PaladinKann("segen") and { 0.4, 0.85, 0.4 } or nil end
-- hover tooltips for the paladin's arcs
siegelBogen.info = function()
	local rest = siegelEnde and (siegelEnde - GetTime()) or 0
	if rest > 0 then return siegelName or T("Seal"), (T("%s left")):format(Dauer(rest)) end
	return T("Seal"), T("No seal active")
end
auraBogen.info = function()
	if auraAktiv then return (auraSpell and SpellName(auraSpell)) or T("Aura"), T("Active") end
	return T("Aura"), T("No aura active")
end
segenBogen.info = function()
	local rest = segenEnde and (segenEnde - GetTime()) or 0
	if rest > 0 then return segenName or T("Blessing"), (T("%s left")):format(Dauer(rest)) end
	return T("Blessing"), T("No blessing on you")
end


local auraKnopf = Symbol("SquaredAwayArcAuraSymbol", "iconX", "iconY", function()
	ZauberTooltip(auraSpell, auraAktiv, "Keine Aura aktiv")
end)
local auraBild = auraKnopf.bild

local siegelKnopf = Symbol("SquaredAwayArcSiegelSymbol", "siegelX", "siegelY", function()
	local laeuft = siegelEnde and siegelEnde > GetTime()
	ZauberTooltip(siegelSpell, laeuft and siegelName or nil, "Kein Siegel aktiv")
	if laeuft then
		GameTooltip:AddLine("Noch " .. RestText(siegelEnde - GetTime()), 0.94, 0.62, 0.15)
	end
end)

local steinKnopf = Symbol("SquaredAwayArcSteinSymbol", "steinX", "steinY", function()
	local art = Schneide()
	local wort = art == "sharp" and "Wetzstein" or "Gewichtsstein"
	local laeuft = steinEnde and steinEnde > GetTime()
	-- zuerst der normale Tooltip deiner Waffe
	local ok = GetInventoryItemID("player", 16) and pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", 16)
	if not ok then GameTooltip:ClearLines() else GameTooltip:AddLine(" ") end
	local fk = WaffenFertigkeit()
	if fk then
		local voll = fk.rang >= fk.max
		GameTooltip:AddDoubleLine("Waffenfertigkeit " .. fk.name, fk.rang .. " / " .. fk.max,
			1, 1, 1, voll and 0.4 or 0.95, voll and 0.85 or 0.8, voll and 0.4 or 0.2)
		if not voll then
			GameTooltip:AddLine("Steigt im Kampf mit dieser Waffe, am besten an Gegnern knapp unter deiner Stufe.", 0.7, 0.7, 0.7, true)
		end
		GameTooltip:AddLine(" ")
	end
	if laeuft then
		GameTooltip:AddLine((steinItem and ItemName(steinItem)) or (wort .. " auf der Waffe"), 1, 1, 1)
		GameTooltip:AddLine("Noch " .. RestText(steinEnde - GetTime()), 0.4, 0.85, 0.4)
	elseif Arc.Extra.MitWaffenzauber() then
		if Arc.Extra.WaffenzauberAktiv() then GameTooltip:AddLine(T("Weapon imbue active"), 0.4, 0.85, 0.4)
		else GameTooltip:AddLine(T("No weapon imbue"), 1, 0.3, 0.3) end
		return
	elseif art then
		GameTooltip:AddLine("Kein " .. wort .. " auf der Waffe", 1, 0.3, 0.3)
	else
		GameTooltip:AddLine("Keine Nahkampfwaffe in der Haupthand", 1, 0.3, 0.3)
	end
	if art then
		local _, bester = BesterStein(art)
		if bester then
			local n = GetItemCountFn(bester) or 0
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine("Bester für deine Stufe:", 0.8, 0.8, 0.8)
			if n > 0 then
				GameTooltip:AddLine((ItemName(bester) or ("Gegenstand " .. bester)) .. "  (du hast " .. n .. ")", 0.4, 0.85, 0.4)
			else
				GameTooltip:AddLine((ItemName(bester) or ("Gegenstand " .. bester)) .. "  (nicht in der Tasche)", 1, 0.6, 0.3)
			end
			if laeuft and steinItem and STEINE[steinItem] and steinItem ~= bester and SteinBesser(bester, steinItem) then
				GameTooltip:AddLine("Auf der Waffe ist ein schwächerer Stein.", 1, 0.82, 0)
			end
		end
	end
end)

-- Waffenfertigkeit oben auf dem Waffen-Symbol, immer (Andreas, 3 Dez 2026):
-- gelb solange sie steigt, grün wenn sie voll ist
do
	local streifen = steinKnopf:CreateTexture(nil, "ARTWORK", nil, 2)
	streifen:SetTexture("Interface\\Buttons\\WHITE8x8")
	streifen:SetVertexColor(0, 0, 0, 0.7)
	streifen:SetPoint("TOPLEFT", steinKnopf, "TOPLEFT", 0, 0)
	streifen:SetPoint("TOPRIGHT", steinKnopf, "TOPRIGHT", 0, 0)
	streifen:SetHeight(13)
	streifen:Hide()
	local text = steinKnopf:CreateFontString(nil, "OVERLAY", nil, 2)
	text:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
	text:SetPoint("CENTER", streifen, "CENTER", 0, 0)
	text:SetTextColor(0.95, 0.8, 0.2)
	steinKnopf.fertigkeit = function(fk)
		if fk then
			text:SetText(fk.rang .. "/" .. fk.max)
			if fk.rang < fk.max then text:SetTextColor(0.95, 0.8, 0.2)
			else text:SetTextColor(0.4, 0.85, 0.4) end
			streifen:Show()
		else
			text:SetText("")
			streifen:Hide()
		end
	end
end

local segenKnopf = Symbol("SquaredAwayArcSegenSymbol", "segenX", "segenY", function()
	ZauberTooltip(segenSpell, segenName, "Kein Segen auf dir")
	if segenEnde and segenEnde > GetTime() then
		GameTooltip:AddLine("Noch " .. RestText(segenEnde - GetTime()), 0.4, 0.85, 0.4)
	end
end)

-- Quadrants 2 and 4 (food, kits, stat buffs, potions, bandage, ...) live in ArcVorrat.lua
local Vorrat = Arc.Vorrat

-- Quadrant 1, class and race abilities: in ArcKlasse.lua
local Extra = Arc.Extra

-- Quadrant 1, hunter: in ArcKlasse.lua
local Jaeger = Arc.Jaeger

-- Alignment ring: invisible; shown thin while moving the arcs (/sqa bogen ziehen)
local Ring = {}
do
	local N = 120
	local punkte = {}
	for i = 1, N do
		local t = f:CreateTexture(nil, "BACKGROUND")
		t:SetTexture("Interface\\Buttons\\WHITE8x8")
		t:SetVertexColor(0.5, 0.83, 1, 0.5)
		t:Hide()
		punkte[i] = t
	end
	function Ring.Layout(r)
		local R = RingRadius(r)
		local laenge = 2 * math.pi * R / N
		for i, t in ipairs(punkte) do
			local w = 2 * math.pi * (i - 1) / N
			t:SetSize(laenge + 1, 1)
			t:ClearAllPoints()
			t:SetPoint("CENTER", f, "CENTER", math.cos(w) * R, math.sin(w) * R)
			if t.SetRotation then pcall(t.SetRotation, t, w + math.pi / 2) end
		end
	end
	local ist = false
	function Ring.Zeigen(an)
		an = an and true or false
		if an == ist then return end
		ist = an
		for _, t in ipairs(punkte) do t:SetShown(an) end
	end
end

-- Small dot right after the end of the arc at 5 o'clock, next to the bandage
-- (Andreas, 3 Dec 2026): left-click hides the arcs, right-click opens the
-- settings. It hides together with the arcs; it never replaces the minimap
-- button, which brings the arcs back.
local Punkt = {}
do
	local GROESSE = 8
	local p = CreateFrame("Button", "SquaredAwayArcPunkt", UIParent)
	p:SetSize(GROESSE + 8, GROESSE + 8) -- a bit bigger than the dot, easier to hit
	p:SetFrameStrata("MEDIUM")
	p:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local t = p:CreateTexture(nil, "ARTWORK")
	t:SetSize(GROESSE, GROESSE)
	t:SetPoint("CENTER")
	t:SetTexture("Interface\\Buttons\\WHITE8x8")
	if t.SetMask then pcall(t.SetMask, t, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end
	local function Farbe(hell)
		local a = db and db.bogenAus and 0.45 or 0.85
		if hell then a = 1 end
		t:SetVertexColor(0.50, 0.83, 1.00, a)
	end
	p:SetScript("OnClick", function(_, maus)
		if maus == "RightButton" then
			if ns.ArcSettings then ns.ArcSettings() end
		elseif InCombatLockdown() then
			Print("Im Kampf lassen sich die Bögen nicht ausblenden.")
		elseif ns.ArcToggle then
			ns.ArcToggle()
		end
		Farbe(true)
	end)
	p:SetScript("OnEnter", function(self)
		local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
		Farbe(true)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Squared Away", 1, 1, 1)
		GameTooltip:AddLine(db and db.bogenAus and L["Left-click: show the arcs"] or L["Left-click: hide the arcs"], 0.8, 0.8, 0.8)
		GameTooltip:AddLine(L["Right-click: settings"], 0.8, 0.8, 0.8)
		GameTooltip:Show()
	end)
	p:SetScript("OnLeave", function() Farbe(false); GameTooltip:Hide() end)
	p:Hide()

	-- right at the end of the outer arc (17 Dec 2026, Andreas: it had slipped). The last
	-- piece of the arc is a straight line around its middle point at 5 o'clock, and its length
	-- grows with the arc, so a fixed distance fitted one size only. Now: middle of the last
	-- piece + half its length + half the dot, along the piece: the dot touches the end.
	function Punkt.Setzen(r)
		local w = math.rad(START_WINKEL - BOGEN_WINKEL)
		local stueck = (2 * math.pi * r) * (BOGEN_WINKEL / 360) / PUNKTE + 1 -- as in BogenSetzen
		local d = stueck / 2 + GROESSE / 2
		p:ClearAllPoints()
		p:SetPoint("CENTER", f, "CENTER", math.cos(w) * r + math.sin(w) * d, math.sin(w) * r - math.cos(w) * d)
	end
	function Punkt.Zeigen(an)
		p:SetShown(an and true or false)
		Farbe(false)
	end
end

-- Range dot (Andreas, 6 Dec 2026): a small dot below the character, green when a
-- ranged pull works on the target (Charge, Shoot, Throw, Auto Shot, a spell), red
-- when not. The name of the ability that works stands below it; red says
-- "zu nah" or "zu weit". Only with an enemy as target. Settings: "Range dot".
local Reichweite = {}
do
	local KLASSE = select(2, UnitClass("player"))
	-- in order: the first one that is in range wins
	local FAEHIG = {
		WARRIOR = { 100, 2764, 2480, 7918, 7919 },  -- Charge, Throw, Shoot Bow/Gun/Crossbow
		HUNTER  = { 75 },                            -- Auto Shot
		ROGUE   = { 2764, 2480, 7918, 7919 },        -- Throw, Shoot
		PALADIN = { 20271 },                         -- Judgement
		DRUID   = { 5176, 8921 },                    -- Wrath, Moonfire
		MAGE    = { 116, 133, 5019 },                -- Frostbolt, Fireball, Shoot (wand)
		PRIEST  = { 585, 589, 5019 },                -- Smite, Shadow Word: Pain, Shoot
		WARLOCK = { 686, 172, 5019 },                -- Shadow Bolt, Corruption, Shoot
		SHAMAN  = { 403, 8042 },                     -- Lightning Bolt, Earth Shock
	}
	local liste = FAEHIG[KLASSE] or {}
	local GROESSE = 12

	local p = CreateFrame("Frame", "SquaredAwayReichweite", UIParent)
	p:SetSize(GROESSE + 6, GROESSE + 6) -- a bit bigger than the dot, easier to grab
	p:SetFrameStrata("MEDIUM")
	-- Shift + drag moves it, like the icons; "Reset icons" puts it back
	p:EnableMouse(true)
	p:SetMovable(true)
	p:RegisterForDrag("LeftButton")
	p:SetScript("OnDragStart", function(self)
		if IsShiftKeyDown() or (db and db.ziehen) then
			self.ziehtGerade = true
			self:StartMoving()
		end
	end)
	p:SetScript("OnDragStop", function(self)
		if not self.ziehtGerade then return end
		self.ziehtGerade = false
		self:StopMovingOrSizing()
		if self.SetUserPlaced then pcall(self.SetUserPlaced, self, false) end
		local bx, by = self:GetCenter()
		local fx, fy = f:GetCenter()
		db.reichweiteX, db.reichweiteY = math.floor(bx - fx + 0.5), math.floor(by - fy + 0.5)
		Layout()
	end)
	p:SetScript("OnEnter", function(self)
		local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(L["Range dot"], 1, 1, 1)
		GameTooltip:AddLine(L["Green: a ranged attack works on your target. Red: too close or too far."], 0.8, 0.8, 0.8, true)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Umschalt + ziehen: Punkt verschieben", 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	p:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local rand = p:CreateTexture(nil, "BACKGROUND")
	rand:SetSize(GROESSE + 4, GROESSE + 4)
	rand:SetPoint("CENTER")
	rand:SetTexture("Interface\\Buttons\\WHITE8x8")
	rand:SetVertexColor(0, 0, 0, 0.8)
	local t = p:CreateTexture(nil, "ARTWORK")
	t:SetSize(GROESSE, GROESSE)
	t:SetPoint("CENTER")
	t:SetTexture("Interface\\Buttons\\WHITE8x8")
	-- round: SetMask does nothing on Forever, a mask texture does
	if p.CreateMaskTexture then
		for _, tex in ipairs({ rand, t }) do
			local m = p:CreateMaskTexture()
			m:SetAllPoints(tex)
			m:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			tex:AddMaskTexture(m)
		end
	end
	local text = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	-- one word per line, right-aligned: the last letter stands below the dot and the
	-- text grows to the left, away from the arcs (Andreas, 18 Dec 2026)
	text:SetPoint("TOPRIGHT", p, "BOTTOM", 4, -3)
	text:SetJustifyH("RIGHT")
	p:Hide()

	-- true / false / nil (unknown, not learned, no ranged weapon)
	local function InRange(name)
		if not name then return nil end
		local ok, r
		if C_Spell and C_Spell.IsSpellInRange then
			ok, r = pcall(C_Spell.IsSpellInRange, name, "target")
		elseif IsSpellInRange then
			ok, r = pcall(IsSpellInRange, name, "target")
		end
		if not ok or r == nil or Geheim(r) then return nil end
		return r == true or r == 1
	end

	local function Nah()
		if not CheckInteractDistance then return false end
		local ok, r = pcall(CheckInteractDistance, "target", 3)
		if not ok or Geheim(r) then return false end
		return r and true or false
	end

	-- Throw and Shoot only with the right weapon (6 Dec 2026: "Werfen" showed without
	-- a throwing weapon). Weapon subclasses: 2 bow, 3 gun, 18 crossbow, 16 thrown, 19 wand.
	local WAFFE = { [2764] = 16, [2480] = 2, [7918] = 3, [7919] = 18, [5019] = 19 }
	local function HatWaffe(sub)
		for _, slot in ipairs({ 18, 16, 17 }) do
			local id = GetInventoryItemID("player", slot)
			if id and GetItemInfoInstantFn then
				local _, _, _, _, _, klasse, unter = GetItemInfoInstantFn(id)
				if klasse == 2 and unter == sub then return true end
			end
		end
		return false
	end

	local function Feind()
		return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDeadOrGhost("target")
	end

	-- the names and the weapon only now and then, the range itself ten times a second
	-- (the name of the rank you use; German: "Göttliche Pein", not "Heilige Pein")
	local Name = Arc.Merken(function(id)
		local hoch = Arc.HoechsterRang and Arc.HoechsterRang(id) or id
		return (not WAFFE[id] or HatWaffe(WAFFE[id])) and SpellName(hoch) or nil
	end, 2)
	Arc.Sparsam(t)
	Arc.Sparsam(text, true)
	local seit = 0
	local function Pruefen()
		if not db or db.reichweiteAus or aus or #liste == 0 then p:Hide(); return end
		-- always there like the settings dot; grey without an enemy as target
		if not Feind() then
			t:SetVertexColor(0.5, 0.5, 0.5, 0.8)
			text:SetText("")
			p:Show()
			return
		end
		local treffer, bekannt
		for _, id in ipairs(liste) do
			local name = Name(id)
			local r = InRange(name)
			if r ~= nil then bekannt = bekannt or name end
			if r then treffer = name; break end
		end
		if not bekannt then
			t:SetVertexColor(0.5, 0.5, 0.5, 0.8)
			text:SetText("")
			p:Show()
			return
		end
		local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
		if treffer then
			t:SetVertexColor(0.2, 1, 0.2, 1)
			text:SetText("|cff40ff40" .. (treffer:gsub(" +", "\n")) .. "|r")
		else
			t:SetVertexColor(1, 0.2, 0.2, 1)
			text:SetText("|cffff4040" .. (Nah() and L["too close"] or L["too far"]) .. "|r")
		end
		p:Show()
	end
	local uhr = CreateFrame("Frame")
	uhr:SetScript("OnUpdate", function(_, el)
		seit = seit + el
		if seit < 0.1 then return end
		seit = 0
		Pruefen()
	end)

	-- at 3 o'clock, a bit inside the innermost arc (Andreas, 6 Dec 2026), or where
	-- it was moved by hand; it stays visible when the arcs are hidden
	function Reichweite.Setzen(r)
		p:ClearAllPoints()
		if db and db.reichweiteX and db.reichweiteY then
			p:SetPoint("CENTER", f, "CENTER", db.reichweiteX, db.reichweiteY)
		else
			p:SetPoint("CENTER", f, "CENTER", r - 46, 0)
		end
	end
end

-- Griff zum Verschieben (nur bei /sqa bogen ziehen)
local griff = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
griff:SetSize(130, 24)
griff:SetPoint("CENTER")
if griff.SetBackdrop then
	griff:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
	griff:SetBackdropColor(0.9, 0.7, 0.2, 0.6)
end
local griffText = griff:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
griffText:SetPoint("CENTER")
griffText:SetText(T("Move the arc"))
griff:EnableMouse(true)
griff:RegisterForDrag("LeftButton")
griff:SetScript("OnDragStart", function() f:StartMoving() end)
griff:SetScript("OnDragStop", function()
	f:StopMovingOrSizing()
	if f.SetUserPlaced then pcall(f.SetUserPlaced, f, false) end
	-- Mitte des Rahmens relativ zur Bildschirmmitte merken
	local fx, fy = f:GetCenter()
	local ux, uy = UIParent:GetCenter()
	db.x, db.y = math.floor(fx - ux + 0.5), math.floor(fy - uy + 0.5)
	Layout()
	-- from the setup: stays loose until Done (17 Dec 2026)
	if ns.ArcVerschieben then return end
	-- nach dem Loslassen gleich festmachen
	db.ziehen = false
	griff:Hide()
	Print(("Bögen festgemacht. Position: x %d, y %d"):format(db.x, db.y))
end)
griff:Hide()

Layout = function()
	local r = db.radius
	f:ClearAllPoints()
	f:SetPoint("CENTER", UIParent, "CENTER", db.x, db.y)
	-- 8 Dec 2026 (Andreas): aura outside, seal in the middle, blessing inside
	BogenSetzen(auraBogen, r)
	BogenSetzen(siegelBogen, r - 14)
	BogenSetzen(segenBogen, r - 26)
	zahl:ClearAllPoints()
	zahl:SetPoint("CENTER", f, "CENTER", 0, -r + 4)
	-- paladin in quadrant 1, in the order of his arcs from outside in:
	-- 1 aura, 2 seal, 3 blessing (like the hunter: ammo, aspect, pet)
	SymbolPlatz(auraKnopf, "icon", 1, 1, r)
	SymbolPlatz(siegelKnopf, "siegel", 1, 2, r)
	SymbolPlatz(segenKnopf, "segen", 1, 3, r)
	SymbolPlatz(steinKnopf, "stein", 2, 1, r)
	Vorrat.Layout(r)
	Jaeger.Layout(r)
	Extra.Layout(r)
	if Arc.Totem then Arc.Totem.Layout(r) end
	Ring.Layout(r)
	Punkt.Setzen(r)
	Reichweite.Setzen(r)
end
Arc.SetzeLayout(Layout)

local tempo = Arc.tempo
local function Zeichnen()
	if not db then return end
	tempo.blinkt, tempo.zuegig, tempo.sofort = false, false, false
	-- the dot goes with the arcs; the way back is the minimap button (or /sqa)
	Punkt.Zeigen(not aus and not db.bogenAus and not Versteckt())
	if aus or db.bogenAus then f:Hide(); warnung:Hide(); return end
	local rest = 0
	if siegelEnde then
		rest = siegelEnde - GetTime()
		if rest <= 0 then rest = 0; siegelEnde = nil end
	end
	-- Siegel-Bogen: solange ein Siegel läuft (im Kampf auch leer als Spur)
	-- Aura-Bogen: immer, solange eine Aura aktiv ist (rot nur im Kampf)
	-- 30 Dec 2026 (Andreas): a new paladin was warned about an aura and a blessing he had not learned yet.
	-- Only what is in the spellbook can be missing (before: remembered, and taken over from other characters).
	local kannAura, kannSegen = PaladinKann("aura"), PaladinKann("segen")
	local zeigeSiegel = istPaladin and (db.ziehen or rest > 0 or (ImKampf() and PaladinKann("siegel")))
	local auraFehlt = istPaladin and Fehlt(auraAktiv, kannAura)
	local zeigeAura = istPaladin and (db.ziehen or auraAktiv or (ImKampf() and kannAura) or auraFehlt)
	-- Blinken: weich zwischen schwach und voll
	local puls = 0.3 + 0.7 * math.abs(math.sin(GetTime() * 4))
	local segenLaeuft = segenEnde and segenEnde > GetTime()
	local steinLaeuft = steinEnde and steinEnde > GetTime()
	-- Nahkampfwaffe ohne Stein: Symbol immer zeigen, als Erinnerung vor dem Kampf
	local schneide = Schneide()
	-- Rahmen bleibt sichtbar: Essen, Sets und Werte-Buffs sind immer da
	Vorrat.Zeichnen()
	if Arc.Totem then Arc.Totem.Zeichnen() end
	f:Show()
	-- 8 Dec 2026 (Andreas): an idle arc stays as a faint grey line, like the druid's
	for _, t in ipairs(siegelBogen) do if istPaladin then t:Show() else t:Hide() end end
	for _, t in ipairs(auraBogen) do if istPaladin then t:Show() else t:Hide() end end

	-- Segen-Bogen: solange ein Segen auf dir liegt, läuft über seine Dauer ab
	local segenRest = 0
	if segenEnde then
		segenRest = segenEnde - GetTime()
		if segenRest <= 0 then segenRest = 0; segenEnde = nil end
	end
	local segenFehlt = istPaladin and Fehlt(segenRest > 0, kannSegen)
	local zeigeSegen = istPaladin and (db.ziehen or segenRest > 0 or (ImKampf() and kannSegen) or segenFehlt)
	if zeigeSegen and not f:IsShown() then f:Show() end
	local sn = math.ceil(PUNKTE * segenRest / (segenDauer or SEGEN_DAUER))
	local sr, sg, sb = 0.4, 0.85, 0.4
	if segenRest <= 60 then sr, sg, sb = 0.89, 0.29, 0.29 elseif segenRest <= 300 then sr, sg, sb = 0.95, 0.8, 0.2 end
	for i, t in ipairs(segenBogen) do
		if not istPaladin then
			t:Hide()
		elseif not zeigeSegen then
			t:Show()
			t:SetVertexColor(0.25, 0.25, 0.25, A(0.35))
		else
			t:Show()
			if segenRest > 0 and i <= sn then t:SetVertexColor(sr, sg, sb, A(0.85))
			elseif segenRest > 0 then t:SetVertexColor(0.25, 0.25, 0.25, A(0.3))
			elseif segenFehlt then t:SetVertexColor(0.95, 0.2, 0.2, A(puls))
			else t:SetVertexColor(0.85, 0.2, 0.2, A(0.6)) end
		end
	end

	if segenFehlt or auraFehlt then tempo.blinkt = true end
	-- Meldung in der Mitte, blinkt im selben Takt
	local zeilen = {}
	if auraFehlt then zeilen[#zeilen + 1] = "Keine Aura aktiv!" end
	if segenFehlt then zeilen[#zeilen + 1] = "Kein Segen auf dir!" end
	for _, z in ipairs(Extra.Zeichnen(puls)) do zeilen[#zeilen + 1] = z end
	for _, z in ipairs(Jaeger.Zeichnen(puls)) do zeilen[#zeilen + 1] = z end
	if #zeilen > 0 then
		tempo.blinkt = true
		warnText:SetText(table.concat(zeilen, "\n"))
		warnung:SetAlpha(puls)
		warnung:Show()
	else
		warnung:Hide()
	end
	if zeigeSegen or PaladinKann("segen") then
		segenKnopf:Show()
		RandFarbe(segenKnopf, segenRest > 0)
		if segenRest > 0 then
			segenKnopf.bild:SetTexture(segenIcon or "Interface\\Icons\\Spell_Holy_FistOfJustice")
			segenKnopf.bild:SetDesaturated(false)
			segenKnopf:SetAlpha(1)
			segenKnopf.text:SetText(segenRest >= 60 and tostring(math.ceil(segenRest / 60)) or (math.ceil(segenRest) .. "s"))
			segenKnopf.text:SetTextColor(sr, sg, sb)
			Fluessig(segenKnopf, "segen", segenRest, segenDauer or SEGEN_DAUER, false, true)
		else
			Fluessig(segenKnopf, "segen", 0, 1, false)
			segenKnopf.bild:SetTexture(segenIcon or "Interface\\Icons\\Spell_Holy_FistOfJustice")
			segenKnopf.bild:SetDesaturated(true)
			segenKnopf:SetAlpha(0.7)
			segenKnopf.text:SetText("")
		end
	else
		segenKnopf:Hide()
	end

	local n = math.min(PUNKTE, math.ceil(PUNKTE * rest / (siegelDauer or SIEGEL_DAUER)))
	local r, g, b = 0.94, 0.62, 0.15
	if rest <= 5 then r, g, b = 0.89, 0.29, 0.29 end
	for i, t in ipairs(siegelBogen) do
		if i <= n then t:SetVertexColor(r, g, b, A(1)) else t:SetVertexColor(0.25, 0.25, 0.25, A(0.35)) end
	end
	if rest > 0 then
		zahl:SetText(tostring(math.ceil(rest)))
		zahl:SetTextColor(r, g, b)
	elseif not istJaeger then
		zahl:SetText("") -- the hunter shows the ammo count there (Jaeger.Zeichnen)
	end

	-- Siegel-Symbol: Bild des aktiven Siegels, im Kampf ohne Siegel grau
	-- das Symbol bleibt sichtbar, sobald ein Siegel bekannt ist (zum Anklicken)
	if zeigeSiegel or PaladinKann("siegel") then
		siegelKnopf:Show()
		siegelKnopf.bild:SetTexture(siegelIcon or SIEGEL_BILD)
		if rest > 0 then
			siegelKnopf.bild:SetDesaturated(false)
			siegelKnopf:SetAlpha(1)
		else
			siegelKnopf.bild:SetDesaturated(true)
			siegelKnopf:SetAlpha(0.7)
		end
		RandFarbe(siegelKnopf, rest > 0)
		Fluessig(siegelKnopf, "siegel", rest, siegelDauer or SIEGEL_DAUER, false, true)
	else
		siegelKnopf:Hide()
	end

	-- Stein-Symbol: Restminuten, im Kampf ohne Stein grau
	local steinRest = 0
	if steinEnde then
		steinRest = steinEnde - GetTime()
		if steinRest <= 0 then steinRest = 0; steinEnde = nil end
	end
	local zeigeStein = db.ziehen or steinRest > 0 or schneide ~= nil
	if zeigeStein then
		steinKnopf:Show()
		steinKnopf.fertigkeit(WaffenFertigkeit())
		-- Bild der Waffe in der Haupthand: farbig mit Stein, grau ohne
		local bild = GetInventoryItemTexture and GetInventoryItemTexture("player", 16)
		steinKnopf.bild:SetTexture(bild or STEIN_BILD[schneide or "blunt"])
		if steinRest > 0 then
			local tr, tg, tb = 0.4, 0.85, 0.4
			if steinRest <= 60 then tr, tg, tb = 0.89, 0.29, 0.29 elseif steinRest <= 300 then tr, tg, tb = 0.95, 0.8, 0.2 end
			steinKnopf.bild:SetDesaturated(ImKampf())
			steinKnopf:SetAlpha(1)
			RandFarbe(steinKnopf, true)
			steinKnopf.text:SetText(steinRest >= 60 and tostring(math.ceil(steinRest / 60)) or (math.ceil(steinRest) .. "s"))
			steinKnopf.text:SetTextColor(tr, tg, tb)
		elseif Extra.WaffenzauberAktiv() then
			-- shaman: imbued, nothing is missing (the time is on the class icon)
			steinKnopf.bild:SetDesaturated(ImKampf())
			steinKnopf:SetAlpha(1)
			RandFarbe(steinKnopf, true)
			steinKnopf.text:SetText("")
		else
			steinKnopf.bild:SetDesaturated(true)
			steinKnopf:SetAlpha(0.7)
			RandFarbe(steinKnopf, false)
			steinKnopf.text:SetText("")
		end
	else
		steinKnopf:Hide()
	end

	if zeigeAura or PaladinKann("aura") then
		auraKnopf:Show()
		RandFarbe(auraKnopf, auraAktiv and true or false)
		if auraAktiv then
			auraBild:SetTexture(auraIcon or "Interface\\Icons\\Spell_Holy_DevotionAura")
			auraBild:SetDesaturated(false)
			auraKnopf:SetAlpha(1)
		else
			auraBild:SetTexture("Interface\\Icons\\Spell_Holy_DevotionAura")
			auraBild:SetDesaturated(true)
			auraKnopf:SetAlpha(0.7)
		end
	else
		auraKnopf:Hide()
	end
	for _, t in ipairs(auraBogen) do
		if not zeigeAura then t:SetVertexColor(0.25, 0.25, 0.25, A(0.35))
		elseif auraAktiv then t:SetVertexColor(0.35, 0.6, 1, A(0.8))
		elseif auraFehlt then t:SetVertexColor(0.95, 0.2, 0.2, A(0.3 + 0.7 * math.abs(math.sin(GetTime() * 4))))
		else t:SetVertexColor(0.85, 0.2, 0.2, A(0.6)) end
	end

	Ring.Zeigen(db.ziehen)
	-- icons switched off in the settings
	if ns.ArcSymboleAus then ns.ArcSymboleAus() end
	-- not wanted in combat or in dungeons: everything was worked out above
	-- (so the warning in the middle still comes), now the arcs go away
	if Versteckt() and not ns.ArcVerschieben then f:Hide() end
end

local takt = 0
f:SetScript("OnUpdate", function(_, el)
	Extra.Aktionsleisten(el)
	takt = takt + el
	if takt < Arc.Tempo() then return end
	takt = 0
	Zeichnen()
end)

-- Ein unsichtbarer Wächter sorgt dafür, dass Zeichnen auch läuft, wenn f versteckt ist
local waechter = CreateFrame("Frame")
local wTakt = 0
waechter:SetScript("OnUpdate", function(_, el)
	wTakt = wTakt + el
	if wTakt < 0.25 then return end
	wTakt = 0
	if not f:IsShown() then Zeichnen() end
end)

---------------------------------------------------------------------------
-- Nachprüfen außerhalb des Kampfes
---------------------------------------------------------------------------
-- Stein auf der Haupthand auslesen (Restzeit kommt von WoW in Millisekunden)
local function SteinLesen()
	if not db or not GetWeaponEnchantInfo then return end
	local ok, has, ms, _, enchID = pcall(GetWeaponEnchantInfo)
	if not ok or Geheim(has) or Geheim(ms) then return end
	-- shaman: a weapon imbue is no stone, it has its own arc (ArcKlasse.lua)
	if has and Extra.IstWaffenzauber(enchID) then
		steinEnde, steinItem = nil, nil
		return
	end
	if has and ms and ms > 0 then
		steinEnde = GetTime() + ms / 1000
		if enchID and not Geheim(enchID) then
			db.steinEnchants = db.steinEnchants or {}
			if steinItem then
				db.steinEnchants[enchID] = steinItem
			elseif db.steinEnchants[enchID] then
				steinItem = db.steinEnchants[enchID]
			end
		end
	else
		steinEnde, steinItem = nil, nil
	end
end

local function Nachpruefen(grund)
	if ImKampf() then return end
	local liste = BuffsLesen(true)
	if not liste then return end
	local siegel, aura, segen
	for _, a in ipairs(liste) do
		local art = Art(a.name)
		if art == "segen" and not segen then segen = a end
		if art == "siegel" and not siegel and a.vonMir then siegel = a end
		-- nur deine eigene Aura zählt, nicht die eines anderen Paladins oder Jägers
		if art == "aura" and not aura and a.vonMir then aura = a end
	end
	if siegel then
		if siegel.ende and siegel.ende > 0 then siegelEnde = siegel.ende end
		siegelName = siegel.name
		siegelSpell = siegel.spell or siegelSpell
		if siegel.icon then siegelIcon = siegel.icon end
		if siegel.dauer and siegel.dauer > 0 then
			siegelDauer = siegel.dauer
			db.siegelDauern = db.siegelDauern or {}
			db.siegelDauern[siegel.name] = siegel.dauer
		end
	else
		siegelEnde = nil
	end
	auraAktiv = aura and aura.name or nil
	Arc.BuffsGeprueft(true)
	Vorrat.Buffs(liste)
	Extra.Buffs(liste)
	Jaeger.Buffs(liste)
	if segen and segen.ende and segen.ende > 0 then
		segenEnde = segen.ende
		segenDauer = (segen.dauer and segen.dauer > 0) and segen.dauer or SEGEN_DAUER
		segenName = segen.name
		segenSpell = segen.spell
		segenIcon = segen.icon
	else
		segenEnde, segenName = nil, nil
	end
	auraSpell = aura and aura.spell or nil
	auraIcon = aura and aura.icon or nil
	if nachUrteilPruefen then
		nachUrteilPruefen = false
		Test("Nach Richturteil: Siegel " .. (siegel and "ist noch aktiv." or "ist weg."))
	end
	if grund then Test("Nachgeprüft (" .. grund .. "): Siegel " .. (siegel and siegel.name or "keins")
		.. ", Aura " .. (aura and aura.name or "keine")) end
end

Extra.Nachpruefen = function() Nachpruefen() end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, a1, a2, a3)
	tempo.sofort = true -- something happened: draw at once, not only at the next turn
	if event == "PLAYER_LOGIN" then
		SquaredAwayDB = SquaredAwayDB or {}
		-- First start: take over the SiegelBogen settings as they are
		if not SquaredAwayDB.arc and type(SiegelBogenDB) == "table" then
			local function Kopie(t)
				local n = {}
				for k, v in pairs(t) do n[k] = type(v) == "table" and Kopie(v) or v end
				return n
			end
			SquaredAwayDB.arc = Kopie(SiegelBogenDB)
			Print("SiegelBogen-Einstellungen übernommen.")
		end
		SquaredAwayDB.arc = SquaredAwayDB.arc or {}
		-- settings per character, learned game data for the account (see Core.lua)
		SquaredAwayCharDB = SquaredAwayCharDB or {}
		local C = SquaredAwayCharDB
		local GEMEINSAM = { essenBuffs = true, essenBuffsV = true, wertBuffs = true, wertZauber = true,
			extraDauer = true, extraBuff = true, extraErkannt = true, extraKugeln = true, steinEnchants = true, siegelDauern = true }
		C.arc = C.arc or {}
		-- what a character remembers of its own (Andreas, 10 Dec 2026): never taken over from
		-- the old shared settings, or a new character "last ate" another one's Westfall Stew
		local ERINNERUNG = { letztesEssen = true, letzteWerte = true, letztesSiegel = true,
			letzteAura = true, letzterSegen = true, letzterAspekt = true }
		if not C.arcV then
			-- first login after the change: start with the old shared settings
			for k, v in pairs(SquaredAwayDB.arc) do
				if not GEMEINSAM[k] and not ERINNERUNG[k] and C.arc[k] == nil then C.arc[k] = ns.Kopie(v) end
			end
			if ns.KontoUndChar().minimapHidden == nil and SquaredAwayDB.arc.minimapAus then
				ns.KontoUndChar().minimapHidden = true
			end
			C.arcV = 1
		end
		-- once per character (0.4.4): drop memories that were copied from the old shared
		-- settings (same value as there). The old shared values stay, so every character can
		-- still tell what it inherited; nothing reads them any more (these keys are per character).
		if C.arcV < 2 then
			for k in pairs(ERINNERUNG) do
				local konto, eigen = SquaredAwayDB.arc[k], C.arc[k]
				if konto ~= nil and eigen ~= nil then
					if type(konto) == "table" and type(eigen) == "table" then
						for id, wert in pairs(eigen) do
							if konto[id] == wert then eigen[id] = nil end
						end
						if next(eigen) == nil then C.arc[k] = nil end
					elseif konto == eigen then
						C.arc[k] = nil
					end
				end
			end
			C.arcV = 2
		end
		if C.arcV < 3 then -- 1 Jan 2027: the place of the minimap button belongs to the character
			if C.arc.minimapWinkel == nil then C.arc.minimapWinkel = SquaredAwayDB.arc.minimapWinkel end
			C.arcV = 3
		end
		db = ns.Geteilt(SquaredAwayDB.arc, C.arc, GEMEINSAM)
		Arc.SetzeDB(db)
		-- 0.20.1: learned food buffs could contain scroll buffs; forget them
		-- once, they are learned again at the next meal
		-- 20 Dec 2026: the same once more, for camp buffs learned as food
		if (db.essenBuffsV or 1) < 3 then
			db.essenBuffs = nil
			db.essenBuffsV = 3
		end
		local geladen = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
		if geladen and geladen("SiegelBogen") then
			aus = true
			f:Hide()
			Print("SiegelBogen ist noch an. Bitte SiegelBogen im AddOn-Menü ausschalten und neu laden, dann übernimmt Squared Away die Bögen.")
			return
		end
		-- Testmeldungen sind aus (mit /sqa bogen test wieder einschaltbar)
		if not db.testAus then db.test = false; db.testAus = true end
		db.ziehen = false -- nach dem Einloggen sind die Bögen immer fest
		-- Segen-Symbol: neuer Standard rechts unter der Aura; einmalig die
		-- alte, von Hand gesetzte Stelle löschen (sie entspricht dem neuen Standard)
		if not db.steinStandard3 then
			db.steinX, db.steinY = nil, nil
			db.steinStandard3 = true
		end
		if not db.siegelStandard2 then
			db.siegelX, db.siegelY = nil, nil
			db.siegelStandard2 = true
		end
		if not db.segenStandard2 then
			db.segenX, db.segenY = nil, nil
			db.segenStandard2 = true
		end
		-- 3 Dec 2026: all icons on the alignment ring; hand-moved places once cleared
		if not db.ringLayout then
			SymboleZurueck()
			db.ringLayout = true
		end
		-- Standardgröße 250 (vorher 160, davor 110)
		if not db.radius or db.radius == 110 then db.radius = 250 end
		db.x = db.x or 0
		-- Standardhöhe jetzt +30 (etwas über der Mitte); die alte -20 wird mitgenommen
		if db.y == nil or (db.y == -20 and db.x == 0) then db.y = 30 end
		Extra.Pruefen()
		Layout()
		-- one settings window for every class (Core.lua routes there)
		ns.ArcAktiv = true
		if istJaeger then
			-- the hunter strip in Core.lua stays hidden; its minimap button
			-- (left-click) shows and hides the arcs instead of the strip
			-- below the hunter's own aspect reminder sits at 0, 120: go higher
			warnung:ClearAllPoints()
			warnung:SetPoint("CENTER", UIParent, "CENTER", 0, 170)
		elseif ns.ArcMinimap then
			ns.ArcMinimap()
		end
		self:RegisterEvent("SPELLS_CHANGED")
		self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
		self:RegisterUnitEvent("UNIT_AURA", "player")
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		self:RegisterEvent("PLAYER_REGEN_DISABLED")
		self:RegisterEvent("PLAYER_ENTERING_WORLD")
		self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
		self:RegisterEvent("PLAYER_DEAD")
		self:RegisterEvent("PLAYER_ALIVE")
		self:RegisterEvent("PLAYER_UNGHOST")
		self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
		self:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
		-- Stein außerhalb des Kampfes regelmäßig nachlesen
		C_Timer.NewTicker(2, function() if not ImKampf() then SteinLesen() end end)
		C_Timer.After(2, function() Nachpruefen() end)

	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		local spellID = a3
		if Geheim(spellID) then
			Test("Zauber-Meldung ist gesperrt (Kampf: " .. (ImKampf() and "ja" or "nein") .. "). Weg 2 geht so nicht.")
			return
		end
		Vorrat.Verbunden(spellID)
		Vorrat.Getrunken(spellID)
		Vorrat.Geheilt(spellID)
		if Arc.Totem then Arc.Totem.Zauber(spellID) end
		if not ImKampf() then Vorrat.Gegessen(spellID) end
		local stein = SteinZuZauber(spellID)
		if stein then
			steinItem = stein
			Test("Stein benutzt: " .. (ItemName(stein) or stein))
			C_Timer.After(0.5, SteinLesen)
			return
		end
		local name = SpellName(spellID)
		if Extra.Zauber(spellID, name) then return end
		if Jaeger.Zauber(spellID, name) then return end
		if Geheim(name) then Test("Zaubername ist gesperrt."); return end
		local art = Art(name)
		if not art then return end
		Test(("Erkannt: %s (ID %s), Kampf: %s"):format(name, tostring(spellID), ImKampf() and "ja" or "nein"))
		if art == "siegel" then
			siegelDauer = (db.siegelDauern and db.siegelDauern[name]) or SIEGEL_DAUER
			siegelEnde = GetTime() + siegelDauer
			siegelName = name
			siegelSpell = spellID
			if C_Spell and C_Spell.GetSpellTexture then
				local ok, t = pcall(C_Spell.GetSpellTexture, spellID)
				if ok and t and not Geheim(t) then siegelIcon = t end
			end
		elseif art == "aura" then
			auraAktiv = name
			auraSpell = spellID
			auraIcon = nil
			if C_Spell and C_Spell.GetSpellTexture then
				local ok, t = pcall(C_Spell.GetSpellTexture, spellID)
				if ok and not Geheim(t) then auraIcon = t end
			end
		elseif art == "segen" then
			-- auf dich selbst? Außerhalb des Kampfes prüfen wir gleich nach,
			-- im Kampf zählt es, wenn kein freundliches anderes Ziel gewählt ist
			if ImKampf() then
				local aufMich = not UnitExists("target") or UnitIsUnit("target", "player")
					or not UnitIsFriend("player", "target")
				if aufMich then
					segenEnde = GetTime() + (segenDauer or SEGEN_DAUER)
					segenName = name
					segenSpell = spellID
					if C_Spell and C_Spell.GetSpellTexture then
						local ok, t = pcall(C_Spell.GetSpellTexture, spellID)
						if ok and not Geheim(t) then segenIcon = t end
					end
				end
			else
				C_Timer.After(0.4, function() Nachpruefen() end)
			end
		elseif art == "urteil" then
			nachUrteilPruefen = true
			if not ImKampf() then C_Timer.After(0.5, function() Nachpruefen() end) end
		end

	elseif event == "SPELLS_CHANGED" then
		Extra.Pruefen()
		if not ImKampf() then Layout() end

	elseif event == "UNIT_AURA" then
		if not ImKampf() then Nachpruefen()
		elseif Extra.AuraImKampf then pcall(Extra.AuraImKampf, a2) end

	elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "UNIT_INVENTORY_CHANGED" then
		if not ImKampf() then SteinLesen() end

	elseif event == "PLAYER_REGEN_ENABLED" then
		if ns.ArcKlickTreiberOffen and ns.ArcKlickTreiberOffen() then ns.ArcKlickTreiber() end
		C_Timer.After(0.5, function() Nachpruefen("Kampfende") end)

	elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
		if ns.ArcKlickTreiber then ns.ArcKlickTreiber() end

	elseif event == "PLAYER_DEAD" then
		siegelEnde, auraAktiv, auraSpell, auraIcon = nil, nil, nil, nil
		segenEnde, segenName = nil, nil
		Extra.Tot()
		Jaeger.Tot()

	elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
		C_Timer.After(1, function() Nachpruefen() end)
	end
end)

---------------------------------------------------------------------------
-- Klick auf Essen, Rüstungsset, Werte-Buff oder Waffe benutzt den Gegenstand
-- Unsichtbare sichere Knöpfe liegen über den Symbolen. Sie hängen bewusst nicht
-- an den Symbolen selbst, damit Bögen und Symbole im Kampf frei bleiben.
-- Sie werden nur außerhalb des Kampfes neu gesetzt.
---------------------------------------------------------------------------
do
	local knoepfe = {}
	-- the click buttons sit in a secure frame: only a state driver can hide
	-- them in combat ("[combat] hide"), plain code may not touch them there
	local huelle = CreateFrame("Frame", "SquaredAwayArcKlicks", UIParent, "SecureHandlerStateTemplate")
	huelle:SetAllPoints(UIParent)
	local treiberOffen = false
	function ns.ArcKlickTreiber()
		if not db then return end
		if InCombatLockdown() then treiberOffen = true; return end
		treiberOffen = false
		local regel = "show"
		if db.instanzAus and InInstanz() then
			regel = "hide"
		elseif db.kampfAus then
			regel = "[combat] hide; show"
		end
		UnregisterStateDriver(huelle, "visibility")
		RegisterStateDriver(huelle, "visibility", regel)
	end
	function ns.ArcKlickTreiberOffen() return treiberOffen end

	-- art: "item" (Gegenstand benutzen) oder "spell" (Fähigkeit wirken)
	-- einheit "player": wirkt immer auf dich, auch wenn jemand anderes im Ziel ist
	-- (Andreas, 4 Dez 2026). Nicht bei Rüstungsset und Stein (zielen auf einen
	-- Ausrüstungsplatz) und nicht beim Tier (Tier heilen braucht das Tier).
	-- zweit (10 Dec 2026): optional function giving a spell for the right mouse button
	-- auswahl (21 Dec 2026): optional function giving all spells of this kind, for the
	-- right-click menu (see Menue below); not together with zweit
	local Menue -- set further down
	local function KlickKnopf(symbol, ziel, art, einheit, zweit, auswahl)
		art = art or "item"
		local b = CreateFrame("Button", nil, huelle, "SecureActionButtonTemplate")
		b:SetFrameStrata(symbol:GetFrameStrata())
		b:SetFrameLevel(symbol:GetFrameLevel() + 5)
		b:RegisterForClicks("AnyUp", "AnyDown")
		b:SetAttribute("type1", art)
		-- Umschalt + Klick benutzt nichts (Umschalt + ziehen verschiebt das Symbol)
		b:SetAttribute("shift-type1", "nichts")
		if einheit then b:SetAttribute("unit1", einheit) end
		if zweit then b:SetAttribute("type2", "spell") end
		local hell = b:CreateTexture(nil, "HIGHLIGHT")
		hell:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
		hell:SetBlendMode("ADD")
		hell:SetAllPoints()
		b:RegisterForDrag("LeftButton")
		b:SetScript("OnEnter", function(self)
			local h = symbol:GetScript("OnEnter")
			if h then h(symbol) end
			if self.itemName then
				GameTooltip:AddLine(" ")
				GameTooltip:AddLine("Klick: " .. self.itemName .. self.zusatz, 0.5, 0.83, 1)
			elseif not InCombatLockdown() and art == "item" then
				GameTooltip:AddLine(" ")
				GameTooltip:AddLine("Nichts Passendes in der Tasche zum Benutzen.", 0.6, 0.6, 0.6)
			end
			if self.zweitName then
				GameTooltip:AddLine("Rechtsklick: " .. self.zweitName .. " wirken", 0.5, 0.83, 1)
			end
			if (self.menueAnzahl or 0) > 1 then
				GameTooltip:AddLine(T("Right-click: choose from all of this kind"), 0.5, 0.83, 1)
			end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		-- Umschalt + ziehen an das Symbol weitergeben
		b:SetScript("OnDragStart", function()
			local h = symbol:GetScript("OnDragStart")
			if h then h(symbol) end
		end)
		b:SetScript("OnDragStop", function()
			local h = symbol:GetScript("OnDragStop")
			if h then h(symbol) end
		end)
		b:Hide()
		knoepfe[#knoepfe + 1] = { knopf = b, symbol = symbol, ziel = ziel, art = art, zweit = zweit,
			auswahl = auswahl, menue = auswahl and Menue(b) }
	end

	-- Auswahlmenü (Andreas, 21 Dec 2026): a right-click opens a row of icons next to the symbol
	-- with every spell of the same kind you know (the totems of one element, the weapon imbues,
	-- the shields). A click there casts it, and from then on the left-click casts it too.
	-- Works in combat: menu and buttons are secure frames, opened and closed by secure snippets;
	-- what is in them is only set out of combat. Closes by itself 1.5 s after the mouse leaves.
	local MENUE_MAX = 8
	function Menue(b)
		local m = CreateFrame("Frame", nil, huelle, "SecureFrameTemplate")
		m:SetFrameStrata("DIALOG")
		m:SetAttribute("anzahl", 0)
		m:Hide()
		m.knoepfe = {}
		for i = 1, MENUE_MAX do
			local mb = CreateFrame("Button", nil, m, "SecureActionButtonTemplate")
			mb:RegisterForClicks("AnyUp", "AnyDown")
			mb:SetAttribute("type1", "spell")
			local rand = mb:CreateTexture(nil, "BACKGROUND")
			rand:SetPoint("TOPLEFT", -2, 2)
			rand:SetPoint("BOTTOMRIGHT", 2, -2)
			rand:SetColorTexture(0, 0, 0, 0.85)
			mb.rand = rand
			local bild = mb:CreateTexture(nil, "ARTWORK")
			bild:SetAllPoints()
			bild:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			mb.bild = bild
			local hell = mb:CreateTexture(nil, "HIGHLIGHT")
			hell:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
			hell:SetBlendMode("ADD")
			hell:SetAllPoints()
			mb:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				if self.spellID then pcall(GameTooltip.SetSpellByID, GameTooltip, self.spellID) end
				GameTooltip:Show()
			end)
			mb:SetScript("OnLeave", function() GameTooltip:Hide() end)
			SecureHandlerSetFrameRef(mb, "haupt", b)
			SecureHandlerSetFrameRef(mb, "menue", m)
			-- after the cast: the left-click of the symbol casts this one from now on, also in combat
			huelle:WrapScript(mb, "OnClick", [[ return nil, true ]], [[
				if not down then
					local spell = self:GetAttribute("spell1")
					if spell then self:GetFrameRef("haupt"):SetAttribute("spell1", spell) end
					self:GetFrameRef("menue"):Hide()
				end
			]])
			mb:Hide()
			m.knoepfe[i] = mb
		end
		-- the one the left-click casts gets a golden frame
		m:HookScript("OnShow", function()
			local jetzt = b:GetAttribute("spell1")
			for _, mb in ipairs(m.knoepfe) do
				if jetzt ~= nil and mb:GetAttribute("spell1") == jetzt then mb.rand:SetColorTexture(1, 0.82, 0, 1)
				else mb.rand:SetColorTexture(0, 0, 0, 0.85) end
			end
		end)
		SecureHandlerSetFrameRef(b, "menue", m)
		huelle:WrapScript(b, "OnClick", [[
			if button == "RightButton" then
				local m = self:GetFrameRef("menue")
				if not down and (m:GetAttribute("anzahl") or 0) > 1 then
					if m:IsShown() then
						m:Hide()
					else
						m:Show()
						m:RegisterAutoHide(1.5)
						m:AddToAutoHide(self)
					end
				end
				return false
			end
		]])
		return m
	end

	-- fill the menu and put it next to the symbol, away from the character (out of combat)
	local function MenueFuellen(k, b, s)
		local m, liste = k.menue, k.auswahl() or {}
		local n = math.min(#liste, MENUE_MAX)
		-- nothing new since the last time: leave it alone
		local merk = {}
		for i = 1, n do merk[i] = liste[i] .. ":" .. (Arc.HoechsterRang(liste[i]) or 0) end
		merk[#merk + 1] = ("%.1f %.1f %.1f"):format(b.klickX or 0, b.klickY or 0, b:GetWidth() or 0)
		local jetzt = table.concat(merk, " ")
		if m.stand == jetzt and GetTime() - (m.um or 0) < 10 then return end
		m.stand, m.um = jetzt, GetTime()
		m:SetAttribute("anzahl", n)
		b.menueAnzahl = n
		if n < 2 then m:Hide() return end
		local g = b:GetWidth() * 0.9
		local rechts = true
		local fx, sx = f:GetCenter(), s:GetCenter()
		if fx and sx then rechts = sx * s:GetEffectiveScale() >= fx * f:GetEffectiveScale() end
		m:ClearAllPoints()
		m:SetSize(n * (g + 6), g)
		if rechts then m:SetPoint("LEFT", b, "RIGHT", 8, 0) else m:SetPoint("RIGHT", b, "LEFT", -8, 0) end
		for i, mb in ipairs(m.knoepfe) do
			local id = liste[i]
			if i <= n and id then
				local rangID, rang = Arc.HoechsterRang(id)
				local name = SpellName(id)
				mb:SetAttribute("spell1", rang and rangID or (name and not Geheim(name) and name) or id)
				mb.spellID = rangID or id
				local tex
				if C_Spell and C_Spell.GetSpellTexture then
					local ok, t = pcall(C_Spell.GetSpellTexture, mb.spellID)
					if ok and not Geheim(t) then tex = t end
				end
				mb.bild:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
				mb:SetSize(g, g)
				mb:ClearAllPoints()
				local schritt = (i - 1) * (g + 6)
				if rechts then mb:SetPoint("LEFT", m, "LEFT", schritt, 0) else mb:SetPoint("RIGHT", m, "RIGHT", -schritt, 0) end
				mb:Show()
			else
				mb:SetAttribute("spell1", nil)
				mb.spellID = nil
				mb:Hide()
			end
		end
	end

	-- Essen
	KlickKnopf(Vorrat.essen, function()
		local id = Vorrat.EssenZiel()
		if id then return id, nil, " essen (" .. (GetItemCountFn(id) or 0) .. " dabei)" end
	end, "item", "player")
	-- Rüstungsset: auf den ersten Platz ohne Set
	KlickKnopf(Vorrat.set, function()
		local id, slot, platz = Vorrat.SetZiel()
		if id then return id, slot, " auf " .. platz end
	end)
	-- Werte-Buff: für den ersten fehlenden Wert
	KlickKnopf(Vorrat.werte, function()
		local id, wert = Vorrat.WerteZiel()
		if id then return id, nil, " benutzen (" .. wert .. ")" end
	end, "item", "player")
	-- Heiltrank: trinken
	KlickKnopf(Vorrat.trank, function()
		local id = Vorrat.TrankZiel()
		if id then return id, nil, " trinken (" .. (GetItemCountFn(id) or 0) .. " dabei)" end
	end, "item", "player")
	-- Manatrank: trinken
	KlickKnopf(Vorrat.mana, function()
		local id = Vorrat.ManaZiel()
		if id then return id, nil, " trinken (" .. (GetItemCountFn(id) or 0) .. " dabei)" end
	end, "item", "player")
	-- Druide: Heilende Berührung, Verjüngung (höchster Rang, auf dich)
	for _, h in ipairs(Vorrat.heile) do
		KlickKnopf(h.knopf, function() return Vorrat.HeilID(h) end, "spell", "player")
	end
	-- Windstein: benutzen
	KlickKnopf(Vorrat.wind, function()
		local id = Vorrat.WindZiel()
		if id then return id, nil, " benutzen (" .. (GetItemCountFn(id) or 0) .. " dabei)" end
	end, "item", "player")
	-- Magier: Wasser trinken (links), neues herbeizaubern (rechts)
	KlickKnopf(Vorrat.wasser, function()
		local id = Vorrat.WasserZiel()
		if id then return id, nil, " trinken (" .. (GetItemCountFn(id) or 0) .. " dabei)" end
	end, "item", "player", function() return Vorrat.WasserZauber() end)
	-- Magier: herbeigezaubertes Essen essen (links), neues herbeizaubern (rechts)
	KlickKnopf(Vorrat.brot, function()
		local id = Vorrat.BrotZiel()
		if id then return id, nil, " essen (" .. (GetItemCountFn(id) or 0) .. " dabei)" end
	end, "item", "player", function() return Vorrat.BrotZauber() end)
	-- Verband: auf dich selbst
	KlickKnopf(Vorrat.verband, function()
		local id = Vorrat.VerbandZiel()
		if id then return id, nil, " auf dich (" .. (GetItemCountFn(id) or 0) .. " dabei)" end
	end, "item", "player")
	-- Paladin: Klick wirkt das zuletzt benutzte Siegel, die Aura, den Segen (auf dich)
	if istPaladin then
		KlickKnopf(siegelKnopf, function()
			if siegelSpell then db.letztesSiegel = siegelSpell end
			return db.letztesSiegel or PaladinErster("siegel")
		end, "spell", "player")
		KlickKnopf(auraKnopf, function()
			if auraSpell then db.letzteAura = auraSpell end
			return db.letzteAura or PaladinErster("aura")
		end, "spell", "player")
		KlickKnopf(segenKnopf, function()
			if segenSpell then db.letzterSegen = segenSpell end
			return db.letzterSegen or PaladinErster("segen")
		end, "spell", "player")
	end

	-- Ruhestein
	KlickKnopf(Vorrat.heim, function()
		if (GetItemCountFn(Vorrat.RUHESTEIN) or 0) > 0 then return Vorrat.RUHESTEIN, nil, " benutzen" end
	end, "item", "player")
	-- Waffe: bester Stein aus der Tasche auf die Haupthand
	KlickKnopf(steinKnopf, function()
		-- shaman: a stone would replace the weapon imbue
		if Extra.MitWaffenzauber() then return end
		local art = Schneide()
		if not art then return end
		local id = BesterStein(art)
		if id and (GetItemCountFn(id) or 0) > 0 then return id, 16, " auf die Waffe" end
	end)

	-- Jäger: Aspekt (zuletzt benutzter) und Tier (rufen, wiederbeleben, heilen)
	if istJaeger then
		KlickKnopf(Jaeger.aspekt, function() return Jaeger.AspektZauber() end, "spell", "player")
		KlickKnopf(Jaeger.tier, function() return Jaeger.TierZauber() end, "spell")
	end

	-- Warlock: summon the last demon, or heal it
	if Extra.Daemon then
		KlickKnopf(Extra.Daemon.knopf, function() return Extra.Daemon.Ziel() end, "spell")
	end

	-- Shaman: the last totem of each element
	for _, e in ipairs(Arc.Totem and Arc.Totem.liste or {}) do
		KlickKnopf(e.knopf, function() return Arc.Totem.Ziel(e) end, "spell", nil, nil,
			function() return Arc.Totem.Auswahl(e) end)
	end

	-- Elunes Licht, Schlachtruf: Klick wirkt die Fähigkeit
	for _, e in ipairs(Extra.Eintraege) do
		KlickKnopf(e.knopf, function()
			if e.spell then return e.spell end
		end, "spell", not e.dauerWechselt and "player" or nil, nil, e.varianten and not e.einzeln and function() return Extra.Auswahl(e) end or nil)
		-- 29 Dec 2026 (Andreas: the action bar renewed Read Leyline while the buff ran, this icon did
		-- not): cast it exactly like the action bar, by its ID and without a target
		if e.dauerWechselt then knoepfe[#knoepfe].genau = true end
		-- shaman imbues (21 Dec 2026): each icon casts its own imbue
		for _, v in ipairs(e.einzeln and e.varianten or {}) do
			KlickKnopf(v.knopf, function() return v.spell end, "spell", "player")
		end
	end

	-- only what is different (read from the button: the menu changes spell1 by itself)
	local function Setze(b, name, wert)
		if b:GetAttribute(name) ~= wert then b:SetAttribute(name, wert) end
	end
	local function Aktualisieren()
		if InCombatLockdown() then return end
		if aus then
			for _, k in ipairs(knoepfe) do k.knopf:Hide(); if k.menue then k.menue:Hide() end end
			return
		end
		local uiScale = UIParent:GetEffectiveScale()
		for _, k in ipairs(knoepfe) do
			local b, s = k.knopf, k.symbol
			if s:IsVisible() and s:GetCenter() then
				local x, y = s:GetCenter()
				local sc = s:GetEffectiveScale() / uiScale
				local kx, ky, kw, kh = x * sc, y * sc, s:GetWidth() * sc, s:GetHeight() * sc
				if kx ~= b.klickX or ky ~= b.klickY or kw ~= b.klickW or kh ~= b.klickH then
					b.klickX, b.klickY, b.klickW, b.klickH = kx, ky, kw, kh
					b:ClearAllPoints()
					b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", kx, ky)
					b:SetSize(kw, kh)
				end
				local id, slot, zusatz = k.ziel()
				if k.art == "spell" then
					local name = id and SpellName(id)
					if name and not Geheim(name) then
						-- the exact rank by its ID; without a known rank by name as before
						local rangID, rang = Arc.HoechsterRang(id)
						Setze(b, "spell1", rang and rangID or k.genau and id or name)
						b.itemName = rang and (name .. " (" .. (RANK or "Rang") .. " " .. rang .. ")") or name
						b.zusatz = " wirken"
					else
						Setze(b, "spell1", nil)
						b.itemName = nil
					end
				elseif id then
					Setze(b, "item1", "item:" .. id)
					Setze(b, "target-slot", slot)
					b.itemName = ItemName(id) or ("Gegenstand " .. id)
					b.zusatz = zusatz or ""
				else
					Setze(b, "item1", nil)
					Setze(b, "target-slot", nil)
					b.itemName = nil
				end
				if k.zweit then
					local zid = k.zweit()
					local zname = zid and SpellName(zid)
					if zname and not Geheim(zname) then
						Setze(b, "spell2", zname)
						b.zweitName = zname
					else
						Setze(b, "spell2", nil)
						b.zweitName = nil
					end
				end
				b:Show()
				if k.menue then MenueFuellen(k, b, s) end
			else
				b:Hide()
				if k.menue then k.menue:Hide() end
			end
		end
	end

	-- Regelmäßig außerhalb des Kampfes nachziehen (Position, Taschen, Buffs)
	C_Timer.NewTicker(0.5, Aktualisieren)
end

---------------------------------------------------------------------------
-- /sqa bogen (oder /sqa arc)
---------------------------------------------------------------------------
-- English and German words for the same command
local BEFEHLE = {
	move = "ziehen", size = "groesse", ["größe"] = "groesse", up = "hoch", down = "runter",
	left = "links", right = "rechts", alpha = "deckkraft", opacity = "deckkraft",
	transparenz = "deckkraft", warning = "warnung", icons = "symbol",
	skill = "fertigkeit", ["waffenfertigkeit"] = "fertigkeit",
}
ns.ArcCommand = function(msg)
	if not db then return end
	if aus then Print("SiegelBogen ist noch an. Bitte ausschalten und neu laden."); return end
	local befehl, rest = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
	befehl = BEFEHLE[befehl] or befehl
	if befehl == "test" then
		db.test = not db.test
		Print("Testmeldungen " .. (db.test and "an." or "aus."))
	elseif befehl == "ziehen" then
		db.ziehen = not db.ziehen
		if db.ziehen then griff:Show() else griff:Hide() end
		Print(db.ziehen and "Bögen sichtbar. Am gelben Griff in der Mitte ziehen, beim Loslassen werden sie festgemacht."
			or "Bögen festgemacht.")
	elseif befehl == "groesse" or befehl == "größe" then
		local n = tonumber(rest)
		if not n or n < 60 or n > 400 then Print("So geht's: /sqa bogen groesse 250 (zwischen 60 und 400)"); return end
		db.radius = n
		Layout()
		Print("Größe: " .. n)
	elseif befehl == "x" or befehl == "y" then
		local n = tonumber(rest)
		if not n or n < -1000 or n > 1000 then
			Print("So geht's: /sqa bogen " .. befehl .. " 40   (" .. (befehl == "x" and "minus = links, plus = rechts" or "minus = tiefer, plus = höher") .. ")")
			return
		end
		db[befehl] = n
		Layout()
		Print(("Position: x %d, y %d"):format(db.x, db.y))
	elseif befehl == "hoch" or befehl == "runter" or befehl == "links" or befehl == "rechts" then
		local schritt = tonumber(rest) or 10
		if befehl == "hoch" then db.y = db.y + schritt
		elseif befehl == "runter" then db.y = db.y - schritt
		elseif befehl == "links" then db.x = db.x - schritt
		else db.x = db.x + schritt end
		Layout()
		Print(("Position: x %d, y %d"):format(db.x, db.y))
	elseif befehl == "deckkraft" or befehl == "transparenz" or befehl == "alpha" then
		local n = tonumber((rest or ""):match("%d+"))
		if not n or n < 10 or n > 100 then
			Print("So geht's: /sqa bogen deckkraft 60   (10 = fast durchsichtig, 100 = voll). Jetzt: " .. (db.deckkraft or 100))
			return
		end
		db.deckkraft = n
		Print("Deckkraft der Bögen: " .. n .. " %")
	elseif befehl == "warnung" then
		db.warnung = (db.warnung == false) and true or false
		Print("Warnung bei fehlender Aura oder fehlendem Segen: " .. (db.warnung and "an" or "aus"))
	elseif befehl == "config" or befehl == "einstellungen" or befehl == "settings" then
		if ns.ArcSettings then ns.ArcSettings() end
	elseif befehl == "fertigkeit" then
		-- Prüfung: was liefert das Spiel zur Waffenfertigkeit?
		local id = GetInventoryItemID("player", 16)
		local classID, subID
		if id and GetItemInfoInstantFn then classID, subID = select(6, GetItemInfoInstantFn(id)) end
		Print("Waffe: " .. tostring(id and ItemName(id) or "keine") .. " (Klasse " .. tostring(classID) .. ", Unterklasse " .. tostring(subID) .. ")")
		local cs = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
		Print("C_SkillInfo.GetSkillLineInfoByID: " .. type(cs))
		if cs and subID and FERTIGKEIT_LINIE[subID] then
			local ok, a1, a2, a3, a4 = pcall(cs, FERTIGKEIT_LINIE[subID])
			Print("Linie " .. FERTIGKEIT_LINIE[subID] .. ": " .. (ok and (tostring(a1) .. ", " .. tostring(a2) .. ", " .. tostring(a3) .. ", " .. tostring(a4)) or "Fehler"))
		end
		Print("GetNumSkillLines: " .. type(GetNumSkillLines) .. ", GetSkillLineInfo: " .. type(GetSkillLineInfo))
		if GetNumSkillLines and GetSkillLineInfo then
			local ok, n = pcall(GetNumSkillLines)
			Print("Zeilen: " .. tostring(ok and n or "Fehler"))
			for i = 1, (ok and tonumber(n) or 0) do
				local ok2, name, header, expanded, rang, temp, mod, max = pcall(GetSkillLineInfo, i)
				if ok2 then
					print(("  %d: %s%s %s/%s"):format(i, tostring(name), header and " (Überschrift" .. (expanded and ", offen)" or ", zu)") or "", tostring(rang), tostring(max)))
				end
			end
		end
		fertigkeitZeit = 0
		local fk = WaffenFertigkeit()
		Print("Erkannt: " .. (fk and (fk.name .. " " .. fk.rang .. "/" .. fk.max) or "nichts"))
	elseif befehl == "symbol" then
		db.iconX, db.iconY, db.segenX, db.segenY, db.siegelX, db.siegelY, db.steinX, db.steinY = nil, nil, nil, nil, nil, nil, nil, nil
		db.essenX, db.essenY, db.setX, db.setY, db.werteX, db.werteY, db.heimX, db.heimY = nil, nil, nil, nil, nil, nil, nil, nil
		db.verbandX, db.verbandY, db.trankX, db.trankY, db.manaX, db.manaY = nil, nil, nil, nil, nil, nil
		db.munitionX, db.munitionY, db.aspektX, db.aspektY, db.tierX, db.tierY = nil, nil, nil, nil, nil, nil
		SymboleZurueck()
		Layout()
		Print("Icons zurück: ab 7 Uhr Klassen-Icons, ab 9 Uhr Waffe, Essen, Sets, Werte, Ruhestein; ab 5 Uhr Verband, Heiltrank, Manatrank.")
	elseif befehl == "reset" then
		db.x, db.y, db.radius = 0, 30, 250
		db.iconX, db.iconY, db.segenX, db.segenY, db.siegelX, db.siegelY, db.steinX, db.steinY = nil, nil, nil, nil, nil, nil, nil, nil
		db.essenX, db.essenY, db.setX, db.setY, db.werteX, db.werteY, db.heimX, db.heimY = nil, nil, nil, nil, nil, nil, nil, nil
		db.verbandX, db.verbandY, db.trankX, db.trankY, db.manaX, db.manaY = nil, nil, nil, nil, nil, nil
		db.munitionX, db.munitionY, db.aspektX, db.aspektY, db.tierX, db.tierY = nil, nil, nil, nil, nil, nil
		SymboleZurueck()
		Layout()
		Print("Position und Größe zurückgesetzt.")
	else
		Print("Befehle:")
		print("  /sqa bogen config   Einstellungen der Bögen (Größe, Deckkraft, Icons)")
		print("  /sqa bogen ziehen   Bögen zeigen und verschieben (nochmal: festmachen)")
		print("  /sqa bogen groesse <60-300>   Größe des Bogens")
		print("  /sqa bogen x <Zahl> | /sqa bogen y <Zahl>   Position genau setzen (y plus = höher)")
		print("  /sqa bogen hoch | runter | links | rechts [Schritt]   um 10 (oder Schritt) verschieben")
		print("  /sqa bogen symbol   alle Icons zurück an ihren Platz am Ausrichtungsring (verschieben: Umschalt + ziehen)")
		print("  /sqa bogen deckkraft <10-100>   Deckkraft der Bögen in Prozent")
		print("  /sqa bogen warnung   Blinken und Meldung bei fehlender Aura oder fehlendem Segen an/aus")
		print("  /sqa bogen reset   Position und Größe zurücksetzen")
		print("  /sqa bogen test   Testmeldungen im Chat an oder aus")
	end
	Zeichnen()
end

---------------------------------------------------------------------------
-- Settings and info window for the arcs (/sqa, /sqa config, /sqa info)
-- Same flat dark look as the hunter settings in Core.lua.
---------------------------------------------------------------------------
do
	local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
	local ACCENT = { 0.50, 0.83, 1.00 }
	local KREIS = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

	-- Which icon each switch hides
	-- left column: item icons in the order they sit on the arc (top to bottom),
	-- right column: auras, blessings, shouts and the like
	local SYMBOLE = {
		-- q = quadrant, nr = slot on the arc
		-- windstone always last in quadrant 4 (Andreas, 7 Dec 2026)
		{ key = "wind", q = 4, nr = 9, label = L["Windstone"], nurWind = true, frame = function() return Vorrat.wind end },
		{ key = "mana", q = 4, nr = 3, label = L["Mana potion"], nurMana = true, frame = function() return Vorrat.mana end },
		{ key = "trank", q = 4, nr = 2, label = L["Healing potion"], frame = function() return Vorrat.trank end },
		{ key = "verband", q = 4, nr = 1, label = L["Bandage"], frame = function() return Vorrat.verband end },
		{ key = "heim", q = 2, nr = 5, kann = function() return ((Arc.GetItemCountFn and Arc.GetItemCountFn(6948)) or 0) > 0 end, label = L["Hearthstone"], frame = function() return Vorrat.heim end },
		{ key = "werte", q = 2, nr = 4, label = L["Stat buffs"], frame = function() return Vorrat.werte end },
		{ key = "set", q = 2, nr = 3, label = L["Armor kits"], frame = function() return Vorrat.set end },
		{ key = "essen", q = 2, nr = 2, label = L["Food"], frame = function() return Vorrat.essen end },
		{ key = "wasser", q = 2, nr = 2.5, label = L["Conjured water"], nurWasser = true, frame = function() return Vorrat.wasser end },
		{ key = "brot", q = 2, nr = 2.7, label = L["Conjured food"], nurBrot = true, frame = function() return Vorrat.brot end },
		{ key = "stein", q = 2, nr = 1, kann = function() return (Schneide() or steinEnde) and true or false end, label = L["Weapon stone"], frame = function() return steinKnopf end },
	}
	for i, h in ipairs(Vorrat.heile) do
		tinsert(SYMBOLE, { key = h.key, q = 4, nr = 3 + i, label = L[h.label], heil = h, frame = function() return h.knopf end })
	end
	if istPaladin then
		tinsert(SYMBOLE, { key = "siegel", q = 1, nr = 2, bild = SIEGEL_BILD, kann = PaladinKann, label = L["Seal"], frame = function() return siegelKnopf end })
		tinsert(SYMBOLE, { key = "aura", q = 1, nr = 1, bild = "Interface\\Icons\\Spell_Holy_DevotionAura", kann = PaladinKann, label = L["Aura"], frame = function() return auraKnopf end })
		tinsert(SYMBOLE, { key = "segen", q = 1, nr = 3, bild = "Interface\\Icons\\Spell_Holy_FistOfJustice", kann = PaladinKann, label = L["Blessing"], frame = function() return segenKnopf end })
	end
	if istJaeger then
		tinsert(SYMBOLE, { key = "munition", q = 1, nr = 1, bild = "Interface\\Icons\\INV_Ammo_Arrow_02", label = L["Ammo"], frame = function() return Jaeger.munition end })
		tinsert(SYMBOLE, { key = "aspekt", q = 1, nr = 2, kann = Jaeger.Kann, label = L["Aspect"], frame = function() return Jaeger.aspekt end })
		tinsert(SYMBOLE, { key = "tier", q = 1, nr = 3, kann = Jaeger.Kann, label = L["Pet"], frame = function() return Jaeger.tier end })
	end
	for _, e in ipairs(Extra.Eintraege) do
		-- after the class icons in quadrant 1: Battle Shout, then Elune's Light
		tinsert(SYMBOLE, { key = e.key, extra = e, q = 1, nr = e.klasse and (9 + e.nr / 10) or (e.key == "ruestung" or e.key == "intelligenz" or e.key == "schlachtruf" or e.key == "mdw" or e.key == "dornen") and 10 or 11, label = L[e.label],
			frame = function() return e.knopf end })
	end
	for _, e in ipairs(Arc.Totem and Arc.Totem.liste or {}) do
		tinsert(SYMBOLE, { key = e.key, q = 3, nr = e.nr, bild = e.bild, kann = Arc.Totem.Kann, label = L[e.label], frame = function() return e.knopf end })
	end
	if Extra.Daemon then
		tinsert(SYMBOLE, { key = "daemon", q = 1, nr = 9.2, label = L["Demon"], nurDaemon = true, frame = function() return Extra.Daemon.knopf end })
	end

	-- Called at the end of Zeichnen: hide the icons that are switched off
	function ns.ArcSymboleAus()
		if not db or not db.symbolAus then return end
		for _, s in ipairs(SYMBOLE) do
			if db.symbolAus[s.key] then
				local k = s.frame()
				if k and k:IsShown() then k:Hide() end
			end
		end
	end

	local function Flach(fr, bg, rand)
		if not fr.SetBackdrop and BackdropTemplateMixin then Mixin(fr, BackdropTemplateMixin) end
		if fr.SetBackdrop then
			fr:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
			fr:SetBackdropColor(unpack(bg))
			fr:SetBackdropBorderColor(unpack(rand or { 0.22, 0.26, 0.32, 1 }))
		end
	end

	local function Fenster(name, breite, hoehe, titelText)
		local w = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
		w:SetSize(breite, hoehe)
		w:SetPoint("CENTER")
		w:SetFrameStrata("DIALOG")
		w:SetMovable(true)
		w:EnableMouse(true)
		w:RegisterForDrag("LeftButton")
		w:SetScript("OnDragStart", w.StartMoving)
		w:SetScript("OnDragStop", w.StopMovingOrSizing)
		w:SetClampedToScreen(true)
		Flach(w, { 0.06, 0.07, 0.09, 0.97 })
		w:Hide()
		tinsert(UISpecialFrames, name)
		local leiste = w:CreateTexture(nil, "ARTWORK")
		leiste:SetColorTexture(0.10, 0.12, 0.15, 1)
		leiste:SetPoint("TOPLEFT", 1, -1)
		leiste:SetPoint("TOPRIGHT", -1, -1)
		leiste:SetHeight(36)
		local linie = w:CreateTexture(nil, "ARTWORK")
		linie:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.7)
		linie:SetPoint("TOPLEFT", leiste, "BOTTOMLEFT")
		linie:SetPoint("TOPRIGHT", leiste, "BOTTOMRIGHT")
		linie:SetHeight(1)
		local titel = w:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		titel:SetPoint("LEFT", leiste, "LEFT", 14, 0)
		titel:SetTextColor(1, 1, 1)
		titel:SetText(titelText)
		local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
		local ver = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		ver:SetPoint("LEFT", titel, "RIGHT", 8, -1)
		ver:SetText(GetMeta and GetMeta(ADDON, "Version") or "")
		local zu = CreateFrame("Button", nil, w)
		zu:SetSize(28, 28)
		zu:SetPoint("RIGHT", leiste, "RIGHT", -6, 0)
		zu.text = zu:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		zu.text:SetPoint("CENTER")
		zu.text:SetText("X")
		zu.text:SetTextColor(0.6, 0.6, 0.6)
		zu:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
		zu:SetScript("OnLeave", function(self) self.text:SetTextColor(0.6, 0.6, 0.6) end)
		zu:SetScript("OnClick", function() w:Hide() end)
		return w
	end

	-- 29 Dec 2026 (Andreas): the setup always lies on top and is modal: a dark sheet over the whole
	-- screen takes every click beside it. In a fight the sheet goes away, so nothing is blocked.
	local function Modal(w)
		local sheet = CreateFrame("Frame", nil, UIParent)
		sheet:SetAllPoints(UIParent)
		sheet:SetFrameStrata("FULLSCREEN")
		sheet:EnableMouse(true)
		sheet:EnableMouseWheel(true)
		sheet:SetScript("OnMouseWheel", function() end)
		local dark = sheet:CreateTexture(nil, "BACKGROUND")
		dark:SetAllPoints()
		dark:SetColorTexture(0, 0, 0, 0.35)
		sheet:Hide()
		local function Put()
			w:SetFrameStrata("FULLSCREEN")
			w:SetFrameLevel(50)
			w:SetToplevel(true)
			w:Raise()
			sheet:SetFrameLevel(math.max(1, w:GetFrameLevel() - 2))
			sheet:SetShown(not InCombatLockdown())
		end
		w:HookScript("OnShow", Put)
		w:HookScript("OnHide", function() sheet:Hide() end)
		local ev = CreateFrame("Frame")
		ev:RegisterEvent("PLAYER_REGEN_DISABLED")
		ev:RegisterEvent("PLAYER_REGEN_ENABLED")
		ev:SetScript("OnEvent", function(_, e)
			if e == "PLAYER_REGEN_DISABLED" then sheet:Hide() elseif w:IsShown() then Put() end
		end)
	end

	local function Ueberschrift(w, text, y)
		local h = w:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		h:SetPoint("TOPLEFT", 18, y)
		h:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
		h:SetText(text:upper())
		local linie = w:CreateTexture(nil, "ARTWORK")
		linie:SetColorTexture(0.22, 0.26, 0.32, 1)
		linie:SetHeight(1)
		linie:SetPoint("LEFT", h, "RIGHT", 8, 0)
		linie:SetPoint("RIGHT", w, "RIGHT", -18, 0)
	end

	local elemente = {} -- refreshed when the window opens

	-- Sliding switch: blue with the knob on the right = on, grey = off
	-- tooltip on any control: label in white, explanation below
	local function Tipp(w, titel, text)
		if not text then return w end
		w:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(titel, 1, 1, 1)
			GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true)
			GameTooltip:Show()
		end)
		w:HookScript("OnLeave", function() GameTooltip:Hide() end)
		return w
	end

	local function Schalter(w, label, x, y, get, set, tipp)
		local b = CreateFrame("Button", nil, w)
		Tipp(b, label, tipp)
		b:SetSize(176, 22)
		b:SetPoint("TOPLEFT", x, y)
		local H, B = 14, 28
		local function Teil(breite)
			local t = b:CreateTexture(nil, "ARTWORK")
			t:SetSize(breite, H)
			return t
		end
		local links, mitte, rechts = Teil(H), Teil(B - H), Teil(H)
		links:SetTexture(KREIS); rechts:SetTexture(KREIS)
		mitte:SetTexture("Interface\\Buttons\\WHITE8x8")
		links:SetPoint("LEFT", b, "LEFT", 0, 0)
		mitte:SetPoint("LEFT", b, "LEFT", H / 2, 0)
		rechts:SetPoint("LEFT", b, "LEFT", B - H, 0)
		local knauf = b:CreateTexture(nil, "OVERLAY")
		knauf:SetTexture(KREIS)
		knauf:SetSize(H - 4, H - 4)
		knauf:SetVertexColor(1, 1, 1)
		local text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("LEFT", b, "LEFT", B + 8, 0)
		text:SetText(label)
		b.schrift = text
		function b:Auffrischen()
			local an = get() and true or false
			local r, g, bl = 0.30, 0.32, 0.36
			if an then r, g, bl = ACCENT[1] * 0.75, ACCENT[2] * 0.75, ACCENT[3] * 0.9 end
			for _, t in ipairs({ links, mitte, rechts }) do t:SetVertexColor(r, g, bl) end
			knauf:ClearAllPoints()
			knauf:SetPoint("CENTER", b, "LEFT", an and (B - H / 2) or (H / 2), 0)
			text:SetTextColor(an and 1 or 0.6, an and 1 or 0.6, an and 1 or 0.6)
		end
		b:SetScript("OnClick", function(self)
			set(not get())
			self:Auffrischen()
		end)
		elemente[#elemente + 1] = b
		return b
	end

	-- Flat slider with value text on the right
	-- (10 Dec 2026: all parts in one holder frame, returned, so a settings card can place it)
	local function Regler(w, label, x, y, breite, minV, maxV, schritt, get, set, anzeige, tipp)
		local halter = CreateFrame("Frame", nil, w)
		halter:SetSize(breite + 70, 40)
		halter:SetPoint("TOPLEFT", x, y)
		w = halter
		x, y = 0, 0
		local text = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("TOPLEFT", x, y)
		text:SetText(label)
		local wert = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		wert:SetPoint("TOPLEFT", x + breite + 12, y - 18)
		wert:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
		local s = CreateFrame("Slider", nil, w, BackdropTemplateMixin and "BackdropTemplate" or nil)
		s:SetOrientation("HORIZONTAL")
		s:SetSize(breite, 8)
		s:SetPoint("TOPLEFT", x, y - 22)
		Flach(s, { 0.10, 0.11, 0.14, 1 })
		s:SetThumbTexture("Interface\\Buttons\\WHITE8x8")
		Tipp(s, label, tipp)
		local daumen = s:GetThumbTexture()
		daumen:SetSize(10, 16)
		daumen:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3])
		s:SetMinMaxValues(minV, maxV)
		s:SetValueStep(schritt)
		if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
		s:EnableMouseWheel(true)
		local still = false
		s:SetScript("OnValueChanged", function(_, v)
			v = math.floor(v / schritt + 0.5) * schritt
			wert:SetText(anzeige and anzeige(v) or tostring(v))
			if not still then set(v) end
		end)
		s:SetScript("OnMouseWheel", function(self, d)
			self:SetValue(math.max(minV, math.min(maxV, self:GetValue() + d * schritt)))
		end)
		local e = {}
		function e:Auffrischen()
			still = true
			s:SetValue(get())
			wert:SetText(anzeige and anzeige(get()) or tostring(get()))
			still = false
		end
		elemente[#elemente + 1] = e
		halter.slider = s
		return halter
	end

	local function Knopf(w, label, breite)
		local b = CreateFrame("Button", nil, w, BackdropTemplateMixin and "BackdropTemplate" or nil)
		b:SetSize(breite, 24)
		Flach(b, { 0.12, 0.14, 0.18, 1 })
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.text:SetPoint("CENTER")
		b.text:SetText(label)
		b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 1) end)
		b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(0.22, 0.26, 0.32, 1) end)
		return b
	end

	-----------------------------------------------------------------------
	-- Settings window (rebuilt 10 Dec 2026, Andreas: same style as Fieldkit's, with lots of room):
	-- two columns of cards, each a framed panel with its title, one switch per row, the icon
	-- switches in a full-width card, laid out again every time the window opens.
	-- 17 Dec 2026 (Andreas, the window got too tall): two tabs, General (both columns) and
	-- Icons. The badge on top and the button bar at the bottom belong to both. The window is
	-- as tall as the taller tab, so it does not jump when you change tabs.
	-----------------------------------------------------------------------
	local SPALTE_B, KARTE_B, RAND = 450, 434, 14
	local FENSTER_B = SPALTE_B * 2 + 14
	local INNEN = KARTE_B - 2 * RAND
	local VOLL_B = FENSTER_B - 20
	local fenster = Fenster("SquaredAwayArcSettings", FENSTER_B, 600, "Squared Away")
	local karten = {}

	-- a card: spalte 1 or 2, or 0 for the full width below both columns; zeigen() can hide it
	local function Karte(titel, spalte, zeigen)
		local k = { spalte = spalte, zeigen = zeigen, teile = {} }
		local f = CreateFrame("Frame", nil, fenster)
		f:SetFrameLevel(fenster:GetFrameLevel() + 1)
		Flach(f, { 0.09, 0.11, 0.14, 0.95 })
		local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		t:SetPoint("TOPLEFT", RAND, -9)
		t:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
		t:SetText(titel)
		k.frame = f
		karten[#karten + 1] = k
		return k
	end
	-- a widget on its own row of a card (x: indent inside the card)
	local function Zeile(k, widget, hoehe, x, zeigen)
		k.teile[#k.teile + 1] = { w = widget, h = hoehe or 26, x = x or 0, zeigen = zeigen }
		return widget
	end
	-- a switch on its own row, as wide as the card
	local function KSchalter(k, label, get, set, tipp, zeigen)
		local b = Schalter(fenster, label, 0, 0, get, set, tipp)
		b:SetWidth(k.spalte == 0 and (VOLL_B - 2 * RAND) or INNEN)
		return Zeile(k, b, 26, 0, zeigen)
	end

	local unten -- the button bar at the bottom
	local kChar -- the badge
	-- tabs: flat buttons in the window's style, the open one in blue with a line below it
	local TABS = { L["General"], L["Icons"] }
	local aktivTab = 1
	local tabLeiste = CreateFrame("Frame", nil, fenster)
	tabLeiste:SetSize(VOLL_B, 30)
	local tabLinie = tabLeiste:CreateTexture(nil, "ARTWORK")
	tabLinie:SetColorTexture(0.22, 0.26, 0.32, 1)
	tabLinie:SetHeight(1)
	tabLinie:SetPoint("BOTTOMLEFT", 0, 0)
	tabLinie:SetPoint("BOTTOMRIGHT", 0, 0)
	local tabs = {}
	local Anordnen
	local function TabFarben()
		for i, b in ipairs(tabs) do
			local an = i == aktivTab
			b:SetBackdropColor(0.09, 0.11, 0.14, an and 1 or 0.5)
			if an then b.text:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3]) else b.text:SetTextColor(0.7, 0.7, 0.7) end
			b.strich:SetShown(an)
		end
	end
	for i, titel in ipairs(TABS) do
		local b = CreateFrame("Button", nil, tabLeiste, BackdropTemplateMixin and "BackdropTemplate" or nil)
		b:SetSize(140, 28)
		b:SetPoint("BOTTOMLEFT", (i - 1) * 146, 1)
		Flach(b, { 0.09, 0.11, 0.14, 1 })
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		b.text:SetPoint("CENTER")
		b.text:SetText(titel)
		b.strich = b:CreateTexture(nil, "OVERLAY")
		b.strich:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
		b.strich:SetHeight(2)
		b.strich:SetPoint("BOTTOMLEFT", 0, 0)
		b.strich:SetPoint("BOTTOMRIGHT", 0, 0)
		b:SetScript("OnEnter", function(self) if i ~= aktivTab then self.text:SetTextColor(1, 1, 1) end end)
		b:SetScript("OnLeave", TabFarben)
		b:SetScript("OnClick", function()
			aktivTab = i
			Anordnen()
		end)
		tabs[i] = b
	end
	Anordnen = function()
		local function Setzen(k, x0, top, breite)
			local y = top - (k.ohneTitel and 10 or 32)
			for _, t in ipairs(k.teile) do
				t.w:ClearAllPoints()
				if not t.zeigen or t.zeigen() then
					t.w:SetPoint("TOPLEFT", fenster, "TOPLEFT", x0 + RAND + t.x, y)
					t.w:SetFrameLevel(k.frame:GetFrameLevel() + 2)
					t.w:Show()
					y = y - t.h
				else
					t.w:Hide()
				end
			end
			y = y - 8
			k.frame:ClearAllPoints()
			k.frame:SetPoint("TOPLEFT", fenster, "TOPLEFT", x0, top)
			k.frame:SetSize(breite, top - y)
			k.frame:Show()
			return y - 10
		end
		local teil = kChar.teile[1]
		teil.w:Auffrischen()
		teil.h = teil.w:GetHeight() + 2
		local oben = Setzen(kChar, 10, -50, VOLL_B)
		tabLeiste:ClearAllPoints()
		tabLeiste:SetPoint("TOPLEFT", fenster, "TOPLEFT", 10, oben)
		oben = oben - 30 - 10
		local ys = { oben, oben }
		local function Weg(k)
			k.frame:Hide()
			for _, t in ipairs(k.teile) do t.w:Hide() end
		end
		-- lay out both tabs (for the height), then hide the cards of the closed one
		local yIcons = oben
		for _, k in ipairs(karten) do
			if k ~= kChar then
				if k.zeigen and not k.zeigen() then
					Weg(k)
				elseif k.spalte == 0 then
					yIcons = Setzen(k, 10, yIcons, VOLL_B)
				else
					ys[k.spalte] = Setzen(k, 10 + (k.spalte - 1) * SPALTE_B, ys[k.spalte], KARTE_B)
				end
				if (k.spalte == 0) ~= (aktivTab == 2) then Weg(k) end
			end
		end
		local y = math.min(ys[1], ys[2], yIcons)
		-- the picture of the arc (17 Dec 2026, Andreas): its card fills the window down to the
		-- buttons, and the middle of the arc sits exactly in the middle of the card
		for _, k in ipairs(karten) do
			if k.spalte == 0 and k.mitte and aktivTab == 2 then
				local hoch = oben - (y + 10)
				k.frame:SetHeight(hoch)
				local w = k.teile[1].w
				w:ClearAllPoints()
				w:SetPoint("TOPLEFT", fenster, "TOPLEFT", 10 + RAND, oben - math.max(2, hoch / 2 - k.mitte))
			end
		end
		TabFarben()
		unten:ClearAllPoints()
		unten:SetPoint("TOPLEFT", fenster, "TOPLEFT", 0, y)
		fenster:SetHeight(-y + 46)
		-- taller than the screen (large UI scale): shrink it so that everything stays visible
		local platz = (UIParent:GetHeight() or 0) - 20
		if platz > 100 then fenster:SetScale(math.min(1, platz / (-y + 46))) end
	end

	---------------- left column ----------------
	-- Badge on top (Andreas, 17 Dec 2026): name, race and class of this character, because
	-- Squared Away looks different for every class
	do
		kChar = Karte("", 1)
		kChar.ohneTitel = true
		local b = CreateFrame("Frame", nil, fenster)
		b:SetSize(VOLL_B - 2 * RAND, 44)
		local _, klasse = UnitClass("player")
		local farbe = (RAID_CLASS_COLORS and RAID_CLASS_COLORS[klasse]) or { r = 1, g = 1, b = 1 }
		local rand = b:CreateTexture(nil, "BACKGROUND")
		rand:SetSize(42, 42)
		rand:SetPoint("TOPLEFT", 0, -1)
		rand:SetColorTexture(farbe.r, farbe.g, farbe.b, 1)
		local bild = b:CreateTexture(nil, "ARTWORK")
		bild:SetSize(38, 38)
		bild:SetPoint("CENTER", rand, "CENTER", 0, 0)
		local ecke = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[klasse]
		if ecke then
			bild:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
			-- a little inside the tile, without its rounded edge
			local dx, dy = (ecke[2] - ecke[1]) * 0.08, (ecke[4] - ecke[3]) * 0.08
			bild:SetTexCoord(ecke[1] + dx, ecke[2] - dx, ecke[3] + dy, ecke[4] - dy)
		else
			bild:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
			bild:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		end
		local name = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		name:SetPoint("TOPLEFT", rand, "TOPRIGHT", 12, -3)
		name:SetTextColor(farbe.r, farbe.g, farbe.b)
		local art = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		art:SetPoint("BOTTOMLEFT", rand, "BOTTOMRIGHT", 12, 4)
		-- On the right: what this character can wear and wield (Andreas, 17 Dec 2026).
		-- What the class can use in Forever (rogues with one-handed axes, shamans with
		-- two-handers without a talent, druids with polearms): { subclass, skill line, spell }.
		-- White = usable now, grey = this class can still learn it.
		local RUESTUNG = { [1] = { 415, 9078, "Cloth" }, [2] = { 414, 9077, "Leather" }, [3] = { 413, 8737, "Mail" },
			[4] = { 293, 750, "Plate" }, [6] = { 433, 9116, "Shields" } }
		local WAFFE = { [15] = { 173, 1180, "Daggers" }, [13] = { 473, 15590, "Fist Weapons" },
			[0] = { 44, 196, "One-Handed Axes" }, [4] = { 54, 198, "One-Handed Maces" }, [7] = { 43, 201, "One-Handed Swords" },
			[1] = { 172, 197, "Two-Handed Axes" }, [5] = { 160, 199, "Two-Handed Maces" }, [8] = { 55, 202, "Two-Handed Swords" },
			[6] = { 229, 200, "Polearms" }, [10] = { 136, 227, "Staves" }, [2] = { 45, 264, "Bows" }, [18] = { 226, 5011, "Crossbows" },
			[3] = { 46, 266, "Guns" }, [16] = { 176, 2567, "Thrown" }, [19] = { 228, 5009, "Wands" } }
		local FOLGE = { 15, 13, 0, 4, 7, 1, 5, 8, 6, 10, 2, 18, 3, 16, 19 }
		local KANN = {
			WARRIOR = { { 1, 2, 3, 4, 6 }, { 15, 13, 0, 4, 7, 1, 5, 8, 6, 10, 2, 18, 3, 16 } },
			PALADIN = { { 1, 2, 3, 4, 6 }, { 0, 4, 7, 1, 5, 8, 6 } },
			HUNTER  = { { 1, 2, 3 }, { 15, 13, 0, 7, 1, 8, 6, 10, 2, 18, 3, 16 } },
			ROGUE   = { { 1, 2 }, { 15, 13, 0, 4, 7, 2, 18, 3, 16 } },
			PRIEST  = { { 1 }, { 15, 4, 10, 19 } },
			SHAMAN  = { { 1, 2, 3, 6 }, { 15, 13, 0, 4, 1, 5, 10 } },
			MAGE    = { { 1 }, { 15, 7, 10, 19 } },
			WARLOCK = { { 1 }, { 15, 7, 10, 19 } },
			DRUID   = { { 1, 2 }, { 15, 13, 4, 5, 6, 10 } },
		}
		local function Gelernt(d)
			if (IsPlayerSpell and IsPlayerSpell(d[2])) or (IsSpellKnown and IsSpellKnown(d[2])) then return true end
			local l = LinieLesen(d[1])
			return l and l.rang > 0 or false
		end
		local function Name(klasseID, sub, ersatz)
			local fn = (C_Item and C_Item.GetItemSubClassInfo) or GetItemSubClassInfo
			local ok, n
			if fn then ok, n = pcall(fn, klasseID, sub) end
			return ok and type(n) == "string" and n ~= "" and n or L[ersatz]
		end
		-- text of one line; second value: is something still to learn?
		local function Liste(klasseID, daten, folge, moeglich)
			local kann, gelernt, irgendeins = {}, {}, false
			for _, sub in ipairs(moeglich or {}) do kann[sub] = true end
			for _, sub in ipairs(folge) do
				if Gelernt(daten[sub]) then gelernt[sub], irgendeins = true, true end
			end
			if klasseID == 4 then gelernt[1] = true end -- everyone wears cloth
			local t, offen, ende = {}, false, nil
			for _, sub in ipairs(folge) do
				if gelernt[sub] or kann[sub] then
					-- the game said nothing at all: do not claim that something is missing
					local weiss = gelernt[sub] or not irgendeins
					-- the armor a class learns later: mail (hunter, shaman) or plate (warrior, paladin),
					-- both from level 40 (class trainer data in NexusDB, 20 Dec 2026)
					local spaeter = klasseID == 4 and (sub == 4 or (sub == 3 and (klasse == "HUNTER" or klasse == "SHAMAN")))
					local stufe = UnitLevel("player") or 1
					-- then only the level tells: the heaviest armor comes at 40
					if not gelernt[sub] and spaeter and stufe < 40 then weiss = false end
					if not weiss then offen = true end
					local text = (weiss and "|cffffffff" or "|cff7a7a7a") .. Name(klasseID, sub, daten[sub][3]) .. "|r"
					if spaeter and not weiss then
						-- last in the line and the level in front: clear that only this one is meant
						ende = "|cffffd100" .. (stufe < 40 and L["from level %d:"]:format(40) or L["now at the class trainer:"]) .. "|r " .. text
					else
						t[#t + 1] = text
					end
				end
			end
			if ende then t[#t + 1] = ende end
			return table.concat(t, ", "), offen
		end
		local kannText = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		kannText:SetPoint("TOPLEFT", 300, -2)
		kannText:SetWidth(VOLL_B - 2 * RAND - 300)
		kannText:SetJustifyH("LEFT")
		kannText:SetJustifyV("TOP")
		kannText:SetSpacing(3)
		b:EnableMouse(true)
		Tipp(b, L["Armor and weapons"], L["White: this character can use it now. Grey: your class can still learn it, weapons from a weapon master, armor from your class trainer."])
		function b:Auffrischen()
			local moeglich = KANN[klasse] or { {}, {} }
			local ruestung, offen1 = Liste(4, RUESTUNG, { 1, 2, 3, 4, 6 }, moeglich[1])
			local waffen, offen2 = Liste(2, WAFFE, FOLGE, moeglich[2])
			kannText:SetText("|cff7fd4ff" .. L["Armor"] .. ":|r " .. ruestung .. "\n|cff7fd4ff" .. L["Weapons"] .. ":|r " .. waffen
				.. ((offen1 or offen2) and ("  |cff7a7a7a(" .. L["grey: not learned yet"] .. ")|r") or ""))
			self:SetHeight(math.max(44, math.ceil(kannText:GetStringHeight() or 0) + 4))
			-- Forever: first name and surname; the surname comes where other clients give the realm
			local vor, nach = UnitName("player")
			vor = vor or ""
			if type(nach) == "string" and nach ~= "" and not vor:find(" ", 1, true) then vor = vor .. " " .. nach end
			name:SetText(vor)
			art:SetText((UnitRace("player") or "") .. ", " .. (UnitClass("player") or ""))
		end
		elemente[#elemente + 1] = b
		Zeile(kChar, b, 46)
	end

	-- Arcs: size, opacity, on/off, where they show
	local kBogen = Karte(L["Arcs"], 1)
	Zeile(kBogen, Regler(fenster, L["Size"], 0, 0, 250, 60, 400, 10,
		function() return db and db.radius or 250 end,
		function(v) db.radius = v; Layout() end, nil, L["How big the arcs are. The mouse wheel works too."]), 46)
	Zeile(kBogen, Regler(fenster, L["Opacity"], 0, 0, 250, 10, 100, 5,
		function() return db and db.deckkraft or 100 end,
		function(v) db.deckkraft = v end,
		function(v) return v .. " %" end, L["How strongly the arcs are drawn. Lower lets more of the game show through."]), 50)
	-- arcs on or off, the same as a left-click on the small dot at 5 o'clock
	local bogenSchalter = KSchalter(kBogen, L["Show the arcs"],
		function() return db and not db.bogenAus end,
		function(an)
			if InCombatLockdown() then
				Print("Im Kampf lassen sich die Bögen nicht ausblenden.")
				return
			end
			db.bogenAus = (not an) or nil
			if an then Zeichnen() end
		end, L["Shows or hides the arcs and icons. The same as a left-click on the small blue dot at 5 o'clock. Not possible in combat."])
	ns.ArcBogenSchalter = bogenSchalter
	-- show the arcs in combat / in dungeons and raids (Andreas, 4 Dec 2026)
	KSchalter(kBogen, L["Show in combat"],
		function() return db and not db.kampfAus end,
		function(an) db.kampfAus = (not an) or nil; ns.ArcKlickTreiber() end, L["Off: arcs, icons and the blue dot disappear while you fight and come back afterwards. Warnings in the middle of the screen still come."])
	KSchalter(kBogen, L["Show in dungeons"],
		function() return db and not db.instanzAus end,
		function(an) db.instanzAus = (not an) or nil; ns.ArcKlickTreiber() end, L["Off: arcs, icons and the blue dot stay hidden in dungeons and raids. Warnings in the middle of the screen still come."])
	if Arc.Totem then
		KSchalter(kBogen, L["Totem in reach"],
			function() return db and not db.totemSchlussAus end,
			function(an) db.totemSchlussAus = (not an) or nil end, L["Closes the outer arc at the bottom and shows the distance to the nearest totem. Green: a totem that protects, heals or strengthens you reaches you. Yellow: you are near the edge (30 yards). Red: too far away. In dungeons the game tells no distance, there it often stays off."])
	end
	if Arc.Totem or Vorrat.mitWind then -- only they see a distance (totem, leyline arrow)
		KSchalter(kBogen, L["Distance in metres, not yards"],
			function() return ns.Meter() end,
			function(an) ns.KontoUndChar().units = an and "m" or "yd" end, L["The unit of all distances. Yards are the game's own unit."])
	end
	-- Move / Reset position / Reset icons in one row
	local knopfReihe = CreateFrame("Frame", nil, fenster)
	knopfReihe:SetSize(INNEN, 30)
	local zieh = Knopf(knopfReihe, L["Move the arc"], 140)
	zieh:SetPoint("TOPLEFT", 0, -4)
	Tipp(zieh, L["Move the arc"], L["Closes the setup so that you can see the arcs, and lets you drag them. \"Done\" brings the setup back."])
	-- Moving (17 Dec 2026, Andreas: the setup covered the arcs). The setup steps aside, a
	-- small box under the handle has Done and Cancel, then the setup comes back. You can
	-- drag as often as you like. Escape or the start of a fight count as Done.
	do
		local kasten = CreateFrame("Frame", "SquaredAwayArcVerschieben", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
		kasten:SetSize(260, 104)
		kasten:SetFrameStrata("DIALOG")
		kasten:SetPoint("TOP", f, "CENTER", 0, -34)
		Flach(kasten, { 0.06, 0.07, 0.09, 0.97 })
		kasten:EnableMouse(true)
		kasten:RegisterForDrag("LeftButton")
		kasten:SetScript("OnDragStart", function() griff:GetScript("OnDragStart")(griff) end)
		kasten:SetScript("OnDragStop", function() griff:GetScript("OnDragStop")(griff) end)
		local text = kasten:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("TOP", 0, -12)
		text:SetText(L["Move the arc with the mouse"])
		local fertig = Knopf(kasten, L["Done"], 112)
		fertig:SetPoint("BOTTOMLEFT", 12, 10)
		local zurueck = Knopf(kasten, L["Cancel"], 112)
		zurueck:SetPoint("BOTTOMRIGHT", -12, 10)
		-- exactly the middle of the screen; the size stays as it is
		local zentrum = Knopf(kasten, L["Center exactly"], 236)
		zentrum:SetPoint("BOTTOM", 0, 40)
		Tipp(zentrum, L["Center exactly"], L["Puts the middle of the arc exactly in the middle of the screen. The size stays as it is."])
		zentrum:SetScript("OnClick", function()
			f:StopMovingOrSizing()
			if f.SetUserPlaced then pcall(f.SetUserPlaced, f, false) end
			db.x, db.y = 0, 0
			Layout()
		end)
		tinsert(UISpecialFrames, "SquaredAwayArcVerschieben")

		local altX, altY, warAus, ohneSetup, abbruch
		kasten:SetScript("OnHide", function()
			if not ns.ArcVerschieben then return end
			-- still holding the mouse (Escape while dragging): let go first
			if not abbruch then griff:GetScript("OnDragStop")(griff) end
			abbruch = nil
			ns.ArcVerschieben = nil
			db.ziehen = false
			griff:Hide()
			if warAus and ns.ArcToggle and not InCombatLockdown() then ns.ArcToggle() end
			-- one frame later: Escape is still closing windows right now
			if not ohneSetup then C_Timer.After(0, function() fenster:Show() end) end
		end)
		fertig:SetScript("OnClick", function() kasten:Hide() end)
		zurueck:SetScript("OnClick", function()
			f:StopMovingOrSizing()
			if f.SetUserPlaced then pcall(f.SetUserPlaced, f, false) end
			db.x, db.y = altX, altY
			Layout()
			abbruch = true
			kasten:Hide()
		end)
		kasten:SetScript("OnEvent", function()
			if not ns.ArcVerschieben then return end
			ohneSetup = true -- a fight starts: do not put the setup in the way
			kasten:Hide()
		end)
		kasten:RegisterEvent("PLAYER_REGEN_DISABLED")
		kasten:Hide()

		zieh:SetScript("OnClick", function()
			if InCombatLockdown() then
				Print(L["Not in combat."])
				return
			end
			altX, altY, ohneSetup = db.x, db.y, false
			-- arcs switched off: show them while you move them
			warAus = db.bogenAus and true or false
			if warAus and ns.ArcToggle then ns.ArcToggle() end
			ns.ArcVerschieben = true
			db.ziehen = true
			fenster:Hide()
			griff:Show()
			kasten:Show()
		end)
	end
	local mitte = Knopf(knopfReihe, L["Reset position"], 120)
	mitte:SetPoint("LEFT", zieh, "RIGHT", 8, 0)
	Tipp(mitte, L["Reset position"], L["Puts the arcs back in the middle of the screen at the normal size."])
	mitte:SetScript("OnClick", function()
		db.x, db.y, db.radius = 0, 30, 250
		Layout()
		for _, e in ipairs(elemente) do e:Auffrischen() end
	end)
	local symZurueck = Knopf(knopfReihe, L["Reset icons"], 120)
	symZurueck:SetPoint("LEFT", mitte, "RIGHT", 8, 0)
	Tipp(symZurueck, L["Reset icons"], L["Puts every icon you moved by hand back on its place at the arc."])
	symZurueck:SetScript("OnClick", function()
		for _, k in ipairs(SYMBOL_KEYS) do
			db[k .. "X"], db[k .. "Y"] = nil, nil
		end
		Layout()
	end)
	Zeile(kBogen, knopfReihe, 34)

	-- Hints: warning, range dot, minimap button
	local kHinweis = Karte(L["Hints"], 1)
	KSchalter(kHinweis, L["Warning in the middle of the screen"],
		function() return db and db.warnung ~= false end,
		function(an) db.warnung = an end, L["Flashing text in the middle of the screen when something important is missing, for example Battle Shout, your aura or your pet."])
	KSchalter(kHinweis, L["Range dot"],
		function() return db and not db.reichweiteAus end,
		function(an) db.reichweiteAus = (not an) or nil end, L["A dot below your character with an enemy as target: green when a ranged attack works (Charge, Shoot, Throw, Auto Shot or a spell), red when not. Below it the ability that works, or too close / too far."])
	KSchalter(kHinweis, L["Liquid in potions and bandage"],
		function() return db and not db.fluessigAus end,
		function(an) db.fluessigAus = (not an) or nil end, L["While the cooldown runs, the healing potion, mana potion and bandage icons fill up with liquid (red, blue, linen) from the bottom, with the seconds left on it. When it is full, the icon glints once. The windstone gets wind instead, which calms down. In the lower left, race abilities fill up the same way in their arc colour, buffs drain at the very end, and the hunter's pet and quiver show their level."])
	-- 13 Dec 2026 (Andreas): potions, elixirs and flasks in the action bars fill up too
	KSchalter(kHinweis, L["Liquid in action bar potions"],
		function() return not ns.KontoUndChar().leisteFluessigAus end,
		function(an)
			ns.KontoUndChar().leisteFluessigAus = (not an) or nil
			if ns.LeisteFluessig then ns.LeisteFluessig.Aktualisieren() end
		end, L["Potions, elixirs and flasks in your action bars fill up with liquid in their own colour while their cooldown runs. When it is full, the icon glints once."])
	-- the hunter uses the minimap button from Core.lua (arrow or rifle icon)
	KSchalter(kHinweis, L["Minimap button"],
		function()
			if istJaeger and ns.Hunter then return not ns.Hunter.MinimapHidden() end
			return not ns.KontoUndChar().minimapHidden
		end,
		function(an)
			if istJaeger and ns.Hunter then ns.Hunter.SetMinimapHidden(not an); return end
			ns.KontoUndChar().minimapHidden = (not an) or nil; if ns.ArcMinimap then ns.ArcMinimap() end
		end, L["The round button at the minimap. Left-click shows or hides the arcs, right-click opens these settings."])

	---------------- right column ----------------
	-- Shopping list
	local kListe = Karte(L["Shopping list"], 2)
	KSchalter(kListe, L["Open the shopping list at mailbox and auction house"],
		function() return not ns.KontoUndChar().shopAutoAus end,
		function(an) ns.KontoUndChar().shopAutoAus = (not an) or nil end, L["Opens the shopping list by itself when you open a mailbox or the auction house."])
	-- shopping list: open by itself at a vendor when something can be sold (Andreas, 4 Dec 2026)
	KSchalter(kListe, L["Open the shopping list at vendors"],
		function() return not ns.KontoUndChar().shopHaendlerAus end,
		function(an) ns.KontoUndChar().shopHaendlerAus = (not an) or nil end, L["Opens the shopping list by itself at a vendor when something on the sell list can be sold there."])

	-- At the vendor: sell junk and repair by themselves (Andreas, 8 Dec 2026), per character
	local kHaendler = Karte(L["At the vendor"], 2)
	KSchalter(kHaendler, L["Sell junk at vendors"],
		function() return not ns.KontoUndChar().junkAus end,
		function(an) ns.KontoUndChar().junkAus = (not an) or nil end, L["Sells every grey item in your bags by itself when you open a vendor. A line in the chat says what it brought."])
	KSchalter(kHaendler, L["Repair at vendors"],
		function() return not ns.KontoUndChar().reparierAus end,
		function(an) ns.KontoUndChar().reparierAus = (not an) or nil end, L["Repairs all your gear by itself at a vendor who can repair, if you have the gold. A line in the chat says what it cost."])

	-- Skyborne: leyline arrow (9 Dec 2026, Ley.lua); only for characters with the racial,
	-- greyed with a note while the marker addon is missing
	local kSky = Karte(L["Skyborne"], 2, function() return ns.Ley and ns.Ley.Known() end)
	local leyLabel = L["Leyline / convergence arrow"]
	local leySchalter = KSchalter(kSky, leyLabel,
		function() return ns.Ley and ns.Ley.IsOn() end,
		function(an) if ns.Ley then ns.Ley.Set(an) end end, L["Round arrow with your racial's icon to the nearest leyline (High Order) or elemental convergence (Windshaper), recently seen ones first. Needs the addon Skyborne Leyline & Convergence Marker, enabled for this character: it uses its locations. Stays out of the way while your long buff has more than 10 minutes left. Shift + drag moves it."])
	do
		local basis = leySchalter.Auffrischen
		function leySchalter:Auffrischen()
			basis(self)
			local da = ns.Ley and ns.Ley.MarkerOn and ns.Ley.MarkerOn()
			self:SetAlpha(da and 1 or 0.45)
		end
		local hinweis = fenster:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		hinweis:SetWidth(INNEN)
		hinweis:SetJustifyH("LEFT")
		hinweis:SetText(L["Needs the addon Skyborne Leyline & Convergence Marker."])
		local halter = CreateFrame("Frame", nil, fenster)
		halter:SetSize(INNEN, 18)
		hinweis:SetParent(halter); hinweis:SetPoint("TOPLEFT", halter, "TOPLEFT", 34, -2)
		Zeile(kSky, halter, 20, 0, function() return not (ns.Ley and ns.Ley.MarkerOn and ns.Ley.MarkerOn()) end)
	end

	-- Shaman: the sound when the shield is gone (23 Dec 2026, Andreas); priest: Inner Fire (26 Dec 2026)
	do
		local priester = select(2, UnitClass("player")) == "PRIEST"
		local kTon = Karte(priester and L["Priest"] or L["Shaman"], 2, Extra.MitTon)
		KSchalter(kTon, priester and L["Sound when Inner Fire runs out"] or L["Sound when the shield runs out"],
			function() return db and not db.schildTonAus end,
			function(an)
				db.schildTonAus = (not an) or nil
				if an then Extra.TonSpielen() end
			end, priester and L["A short sound in combat when Inner Fire ends or its charges are used up. Once each time."]
				or L["A short sound in combat when Lightning Shield or Water Shield ends or its orbs are used up. Once each time."])
		local tonReihe = CreateFrame("Frame", nil, fenster)
		tonReihe:SetSize(INNEN, 24)
		local hoeren = Knopf(tonReihe, L["Listen"], 90)
		hoeren:SetPoint("LEFT", 0, 0)
		Tipp(hoeren, L["Listen"], L["Plays the chosen sound."])
		hoeren:SetScript("OnClick", function() ns.TonProbe() end)
		local wahl = Knopf(tonReihe, "", 180)
		wahl:SetPoint("LEFT", hoeren, "RIGHT", 8, 0)
		Tipp(wahl, L["Other sound"], L["A click takes the next sound and plays it."])
		function tonReihe:Auffrischen()
			local nr = Extra.TonNr()
			wahl.text:SetText(nr .. ": " .. L[Extra.TOENE[nr][2]])
		end
		wahl:SetScript("OnClick", function()
			db.schildTon = Extra.TonNr() % #Extra.TOENE + 1
			tonReihe:Auffrischen()
			Extra.TonSpielen()
		end)
		elemente[#elemente + 1] = tonReihe
		Zeile(kTon, tonReihe, 34)
	end

	-- Hunter: reminders and how much ammo to carry
	if istJaeger and ns.Hunter then
		local H = ns.Hunter
		local kJaeger = Karte(L["Hunter"], 2)
		KSchalter(kJaeger, L["Flash \"No aspect active!\""],
			function() return H.Shown("aspect") end,
			function(an) H.SetShown("aspect", an) end, L["Flashing warning in the middle of the screen when no aspect is active."])
		KSchalter(kJaeger, L["Flash \"Set your pet to Passive!\" in dungeons"],
			function() return H.Shown("petpassive") end,
			function(an) H.SetShown("petpassive", an) end, L["In a dungeon or raid: flashing warning while your pet is not on Passive, so it does not pull by mistake. Only out of combat."])
		-- below the slider: what the choice means with the quiver worn now (29 Dec 2026, Andreas)
		local menge
		local plaetze = H.AmmoPlace() or 0
		local regler = Regler(fenster, L["Ammo to carry"], 0, 0, 250, 0, math.max(10, plaetze), 1,
			function() return H.AmmoStacks() end,
			function(v) H.SetAmmoStacks(v) end,
			function(v)
				local n, stapel, art = H.AmmoPlace()
				if menge then
					local muster = art == "bullet" and L["%d stacks (%d bullets)"] or L["%d stacks (%d arrows)"]
					if not n then menge:SetText("")
					elseif n == 0 then
						local k = v == 0 and 2 or v
						menge:SetText(L["No quiver, in your bags: %s"]:format(muster:format(k, k * stapel)))
					else
						local k = v == 0 and n or math.min(v, n)
						menge:SetText((v > n and L["More does not fit into the quiver: %s"] or L["In the quiver: %s"]):format(muster:format(k, k * stapel)))
					end
				end
				if v > 0 then return L["%d stacks"]:format(v) end
				return n == 0 and L["%d stacks"]:format(2) or L["fill the quiver"]
			end, L["How much ammo a click on the ammo icon buys at a vendor: 0 fills the quiver (without a quiver: two stacks), otherwise this many stacks."])
		menge = regler:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		menge:SetPoint("TOPLEFT", 0, -38)
		regler:SetHeight(52)
		Zeile(kJaeger, regler, 60)
	end

	---------------- tab 2, full width: icons ----------------
	-- built when the window opens, because only then we know what you have learned; built
	-- again when something was learned since (17 Dec 2026): spells, First Aid, the demon
	local kSymbole = Karte("", 0)
	kSymbole.ohneTitel = true -- the tab says it
	local symFeld = CreateFrame("Frame", nil, fenster)
	symFeld:SetSize(VOLL_B - 2 * RAND, 10)
	Zeile(kSymbole, symFeld, 10)
	local gebaut -- the icons the switches were built for
	local function SymbolSchalterBauen()
		-- Inside a quadrant slot 1 is at the bottom, as on the arc (hunter: ammo bottom left)
		local quad = { {}, {}, {}, {} }
		for _, sy in ipairs(SYMBOLE) do
			if (not sy.extra or sy.extra.spell) and not (sy.heil and not Vorrat.HeilID(sy.heil))
				and not (sy.kann and not sy.kann(sy.key))
				and not (sy.nurMana and not Vorrat.ManaGeht())
				-- windstone: in the bags and on Zephras Isle (the only place it works)
				and not (sy.nurWind and not Vorrat.WindDa())
				-- like a spell you have not learned: no switch without First Aid (Andreas, 17 Dec 2026)
				and not (sy.key == "verband" and not Vorrat.MitErsteHilfe())
				and not (sy.nurDaemon and not Extra.Daemon.Kennt())
				and not (sy.nurWasser and not Vorrat.WasserKennt())
				and not (sy.nurBrot and not Vorrat.BrotKennt()) then
				tinsert(quad[sy.q], sy)
			end
		end
		for _, l in ipairs(quad) do
			table.sort(l, function(x, y) return x.nr < y.nr end)
		end
		local stand = ""
		for q, l in ipairs(quad) do
			for _, sy in ipairs(l) do stand = stand .. q .. tostring(sy.key) .. " " end
		end
		for _, b in ipairs(alleBoegen) do
			if b.setup and b.setup() ~= false and (b.radius or 0) > 0 then stand = stand .. "b" end
		end
		if stand == gebaut then return end
		if gebaut then
			-- something new: a fresh field, the old switches go
			local altFeld = symFeld
			altFeld:Hide()
			for i = #elemente, 1, -1 do
				if elemente[i] == altFeld or (elemente[i].GetParent and elemente[i]:GetParent() == altFeld) then table.remove(elemente, i) end
			end
			symFeld = CreateFrame("Frame", nil, fenster)
			symFeld:SetSize(VOLL_B - 2 * RAND, 10)
			kSymbole.teile[1].w = symFeld
		end
		gebaut = stand
		-- what each icon does, shown in the switch tooltip
		local SYMBOL_TIPP = {
			mwschild = L["Power Word: Shield on you with the time left. When it is gone, the red seconds say when you can be shielded again. A click casts it on you."],
			seele = L["Power Word: Fortitude on you with the time left. Prayer of Fortitude or another priest's counts too. Flashes when it is missing. A click casts it on you."],
			ifeuer = L["Inner Fire with the time left. Flashes in combat when it is missing or used up. A click casts it."],
			willen = L["Divine Spirit on you with the time left. Prayer of Spirit or another priest's counts too. Flashes when it is missing. A click casts it on you."],
			dhaut = L["Demon Skin, later Demon Armor, with the time left. Flashes when it is missing. A click casts the best one you know."],
			daemon = L["Your demon. A click summons the one you used last, or heals it with Health Funnel. Without a demon the number shows your Soul Shards."],
			wzauber = L["Weapon imbue on your main hand with the time left, coloured by the spell. Flashes when it is missing. A click casts the one you used last."],
			schild = L["Lightning Shield or Water Shield with the time left. Flashes in combat when it is missing or used up. A click casts the one you used last."],
			terde = L["Totem of this element with the time left, grey when none is standing. A click sets up the one you used last."],
			tfeuer = L["Totem of this element with the time left, grey when none is standing. A click sets up the one you used last."],
			twasser = L["Totem of this element with the time left, grey when none is standing. A click sets up the one you used last."],
			tluft = L["Totem of this element with the time left, grey when none is standing. A click sets up the one you used last."],
			mana = L["Mana potion: always shown for classes with mana, grey without one. A click drinks it."],
			wind = L["Windstone (Skyborne): restores health and mana. Shown when you carry a windstone and are on Zephras Isle, the only place it works. While its cooldown runs, wind blows over the icon and calms down. A click uses it."],
			trank = L["Healing potion: always shown, grey with a red border when you have none. A click drinks it."],
			verband = L["Bandage: grey with a red border when you have none you can use. A click puts it on you. This switch shows once you have the profession First Aid."],
			heim = L["Hearthstone with its cooldown. A click uses it."],
			werte = L["Stat buffs from scrolls and elixirs. From other players only Fortitude, Arcane Intellect and Divine Spirit count, because a scroll does not stack with them. A click uses one for the first missing stat."],
			set = L["Armor kits on chest, legs, hands and feet. A click puts the best kit on the first slot without one."],
			essen = L["Well Fed with the minutes left. A click eats the best food in your bags."],
			stein = L["Weapon with stone and weapon skill (yellow while it rises, green when full). A click puts the best stone on your main hand."],
			siegel = L["Your seal. A click casts the seal you used last."],
			aura = L["Your aura. A click casts the aura you used last."],
			segen = L["Your blessing. A click casts the blessing you used last on you."],
			munition = L["Ammo and quiver fill. At a vendor a click buys the best ammo."],
			aspekt = L["Your aspect. A click casts the aspect you used last."],
			tier = L["Your pet. A click calls, revives or heals it."],
			schlachtruf = L["Battle Shout with the time left. A click casts it."],
			elune = L["Elune's Light: arc while it runs, then the cooldown. A click casts it."],
			dornen = L["Thorns with the time left. Flashes in combat when it is missing. A click casts it on you."],
			mdw = L["Mark of the Wild with the time left. Flashes when it is missing. A click casts it on you."],
			ruestung = L["Your armor spell (Frost Armor, later Ice Armor or Mage Armor) with the time left. Flashes when it is missing. A click casts the best one you know."],
			intelligenz = L["Arcane Intellect on you with the time left. Arcane Brilliance or Intellect from another mage counts too. Flashes when it is missing. A click casts it on you."],
			brot = L["Conjured food: how much you carry, red border below 5. Left-click eats it, right-click conjures new food. Shows once you know Conjure Food."],
			wasser = L["Conjured water: how much you carry, red border below 5. Left-click drinks it, right-click conjures new water. Shows once you know Conjure Water."],
			leyline = L["Read Ley Line: arc while the regeneration runs, then the cooldown. A click casts it (not in combat)."],
		}
		-- A picture of the arc (Andreas, 17 Dec 2026, from a mockup): the arcs of this character
		-- in the middle, every icon on its quadrant and in the order of the game, next to it
		-- the switch, then the text. Only what the character can use right now.
		local RING = 186                        -- circle through the middle of the icons
		local CX, CY = math.floor((VOLL_B - 2 * RAND) / 2), RING + 18
		local HOEHE = CY + math.floor(RING * math.sin(math.rad(60))) + 22
		local GR = 28                           -- icon size
		local function Teil(x, y) return CX + x, -CY + y end

		-- the arcs, outer one first, like on the screen
		local boegen = {}
		for _, b in ipairs(alleBoegen) do
			if b.setup and b.setup() ~= false and (b.radius or 0) > 0 then boegen[#boegen + 1] = b end
		end
		table.sort(boegen, function(x, y) return x.radius > y.radius end)
		local maler = {}
		for nr, b in ipairs(boegen) do
			local rad = RING - 28 - (nr - 1) * 12
			local laenge = (2 * math.pi * rad) * (BOGEN_WINKEL / 360) / PUNKTE + 1
			local stuecke = {}
			for i = 1, PUNKTE do
				local w = math.rad(START_WINKEL - BOGEN_WINKEL * (i - 1) / (PUNKTE - 1))
				local t = symFeld:CreateTexture(nil, "ARTWORK")
				t:SetTexture("Interface\\Buttons\\WHITE8x8")
				t:SetSize(laenge, 4)
				t:SetPoint("CENTER", symFeld, "TOPLEFT", Teil(math.cos(w) * rad, math.sin(w) * rad))
				if t.SetRotation then pcall(t.SetRotation, t, w + math.pi / 2) end
				stuecke[i] = t
			end
			maler[nr] = function()
				local c = b.setup()
				for _, t in ipairs(stuecke) do
					if c then t:SetVertexColor(c[1], c[2], c[3], 0.9) else t:SetVertexColor(0.3, 0.32, 0.36, 0.8) end
				end
			end
			if nr == 1 then
				-- the blue dot at the end of the outer arc
				local w = math.rad(START_WINKEL - BOGEN_WINKEL)
				local d = laenge / 2 + 4
				local p = symFeld:CreateTexture(nil, "OVERLAY")
				p:SetTexture(KREIS)
				p:SetSize(8, 8)
				p:SetVertexColor(0.50, 0.83, 1.00, 1)
				p:SetPoint("CENTER", symFeld, "TOPLEFT", Teil(math.cos(w) * rad + math.sin(w) * d, math.sin(w) * rad - math.cos(w) * d))
			end
		end
		-- your character in the middle
		local portrait = symFeld:CreateTexture(nil, "ARTWORK")
		portrait:SetSize(96, 96)
		portrait:SetPoint("CENTER", symFeld, "TOPLEFT", Teil(0, 0))
		function symFeld:Auffrischen()
			for _, m in ipairs(maler) do m() end
			if SetPortraitTexture then pcall(SetPortraitTexture, portrait, "player") end
		end
		elemente[#elemente + 1] = symFeld

		-- one short line under the name
		local KURZ = {
			stein = Extra.MitWaffenzauber() and L["Weapon skill"] or L["Sharpening stone and weapon skill"],
			essen = L["Food with a buff"], set = L["Missing armor kits"], werte = L["Scrolls and elixirs"],
			heim = L["Cooldown, a click uses it"], wasser = L["Left: drink, right: conjure"], brot = L["Left: eat, right: conjure"],
			verband = L["A click puts it on you"], trank = L["A click drinks it"], mana = L["A click drinks it"],
			wind = L["A click uses it"], munition = L["A click buys more at a vendor"],
			aspekt = L["A click casts the last one"], tier = L["A click calls or heals it"],
			daemon = L["A click summons or heals it"],
		}
		local function Kurz(sy)
			if KURZ[sy.key] then return KURZ[sy.key] end
			if sy.heil then return L["A click heals you"] end
			if sy.extra and sy.extra.abklingzeit ~= false then return L["Cooldown, a click uses it"] end
			return L["Time left, a click casts it"]
		end
		local GRAU = { 0.55, 0.57, 0.61 }

		-- seite: -1 left, 1 right; y = height above the middle of the arc
		local function Bauen(sy, seite, y)
			local tipp = SYMBOL_TIPP[sy.key]
				or (sy.heil and (sy.heil.hot and L["Healing spell over time, with the time left on you. A click casts the highest rank on you."]
					or L["Healing spell. A click casts the highest rank on you."]))
				or (sy.extra and L["Race ability with its cooldown. A click uses it."]) or nil
			tipp = (tipp and (tipp .. "\n\n") or "") .. L["Shows or hides this icon on the arc."]
			local x = math.sqrt(math.max(0, RING * RING - y * y)) * seite
			local ix, iy = Teil(x, y)

			-- 1. the icon, as on the arc; switched off = grey
			local rand = symFeld:CreateTexture(nil, "BORDER")
			rand:SetTexture("Interface\\Buttons\\WHITE8x8")
			rand:SetSize(GR + 2, GR + 2)
			rand:SetPoint("CENTER", symFeld, "TOPLEFT", ix, iy)
			local bild = symFeld:CreateTexture(nil, "ARTWORK")
			bild:SetSize(GR, GR)
			bild:SetPoint("CENTER", rand, "CENTER", 0, 0)
			bild:SetTexCoord(0.07, 0.93, 0.07, 0.93)

			-- 2. the switch (28 wide), 3. the text
			local sx = seite < 0 and (ix - GR / 2 - 8 - 28) or (ix + GR / 2 + 8)
			local b = Schalter(symFeld, sy.label, sx, iy + 11,
				function() return not (db and db.symbolAus and db.symbolAus[sy.key]) end,
				function(an)
					db.symbolAus = db.symbolAus or {}
					db.symbolAus[sy.key] = (not an) or nil
					-- quadrant 4 closes up: lay out again
					if sy.q == 4 and Layout then Layout() end
				end, tipp)
			b:SetSize(28, 22)
			local breite = math.min(230, seite < 0 and (sx - 8) or (VOLL_B - 2 * RAND - sx - 28 - 8))
			-- a click on the icon or the text switches too
			if b.SetHitRectInsets then
				if seite < 0 then b:SetHitRectInsets(-breite - 8, -GR - 8, -3, -3) else b:SetHitRectInsets(-GR - 8, -breite - 8, -3, -3) end
			end
			local name = b.schrift
			name:ClearAllPoints()
			name:SetWidth(breite)
			name:SetWordWrap(false)
			local kurz = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			kurz:SetWidth(breite)
			kurz:SetWordWrap(false)
			kurz:SetText(Kurz(sy))
			if seite < 0 then
				name:SetPoint("TOPRIGHT", b, "TOPLEFT", -8, 3)
				kurz:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", -8, -2)
				name:SetJustifyH("RIGHT")
				kurz:SetJustifyH("RIGHT")
			else
				name:SetPoint("TOPLEFT", b, "TOPRIGHT", 8, 3)
				kurz:SetPoint("BOTTOMLEFT", b, "BOTTOMRIGHT", 8, -2)
				name:SetJustifyH("LEFT")
				kurz:SetJustifyH("LEFT")
			end
			local basisAuf = b.Auffrischen
			function b:Auffrischen()
				basisAuf(self)
				local an = not (db and db.symbolAus and db.symbolAus[sy.key])
				local k = sy.frame()
				local tex = k and k.bild and k.bild:GetTexture()
				bild:SetTexture((tex and not Geheim(tex) and tex) or sy.bild or (sy.extra and sy.extra.bild) or "Interface\\Icons\\INV_Misc_QuestionMark")
				bild:SetDesaturated(not an)
				bild:SetAlpha(an and 1 or 0.55)
				if an then rand:SetVertexColor(0.35, 0.72, 0.31, 1) else rand:SetVertexColor(0.3, 0.32, 0.36, 1) end
				kurz:SetTextColor(GRAU[1], GRAU[2], GRAU[3], an and 1 or 0.7)
			end
		end
		-- even steps upwards, so the texts never overlap: quadrants 1 and 4 from 7 and
		-- 5 o'clock, quadrants 2 and 3 from 9 and 3 o'clock
		local UNTEN = -RING * math.sin(math.rad(60))
		local function Reihe(l, seite, start, ende)
			local schritt = math.min(33, (ende - start) / math.max(1, #l - 1))
			for i, sy in ipairs(l) do Bauen(sy, seite, start + (i - 1) * schritt) end
		end
		Reihe(quad[2], -1, 0, RING - 4)
		Reihe(quad[3], 1, 0, RING - 4)
		Reihe(quad[1], -1, UNTEN, -30)
		Reihe(quad[4], 1, UNTEN, #quad[3] > 0 and -30 or 10)
		symFeld:SetHeight(HOEHE)
		kSymbole.teile[1].h = HOEHE
		kSymbole.mitte = CY -- how far the middle of the arc is below the top of the picture
	end

	---------------- bottom bar ----------------
	unten = CreateFrame("Frame", nil, fenster)
	unten:SetSize(FENSTER_B, 40)
	local info = Knopf(unten, L["Info"], 112)
	info:SetPoint("TOPLEFT", 10, -4)
	Tipp(info, L["Info"], L["Explains what the arcs, icons and clicks mean."])
	local liste = Knopf(unten, L["Shopping list"], 120)
	liste:SetPoint("LEFT", info, "RIGHT", 8, 0)
	Tipp(liste, L["Shopping list"], L["Opens the shopping list: what to buy for your level and what you can sell."])
	liste:SetScript("OnClick", function()
		fenster:Hide() -- the setup is modal, the list would lie under it
		if ns.ToggleShopping then ns.ToggleShopping() end
	end)

	fenster:SetScript("OnShow", function()
		-- always opens in the middle of the screen, also after it was dragged (17 Dec 2026)
		fenster:ClearAllPoints()
		fenster:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
		SymbolSchalterBauen()
		Anordnen()
		for _, e in ipairs(elemente) do e:Auffrischen() end
	end)
	Modal(fenster)

	-----------------------------------------------------------------------
	-- Minimap button: left-click arcs on/off, right-click settings,
	-- Shift + right-click info, drag to move
	-----------------------------------------------------------------------
	local mm
	local function MinimapSetzen()
		if not mm then return end
		local a = math.rad(db.minimapWinkel or 200)
		local r = (Minimap:GetWidth() / 2) + 5
		mm:ClearAllPoints()
		mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
		mm:SetShown(not ns.KontoUndChar().minimapHidden)
	end
	function ns.ArcMinimap()
		if not db or not Minimap then return end
		if mm then MinimapSetzen(); return end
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
		local icon = b:CreateTexture(nil, "ARTWORK")
		icon:SetSize(18, 18)
		icon:SetPoint("TOPLEFT", 7, -6)
		icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
		local rand = b:CreateTexture(nil, "OVERLAY")
		rand:SetSize(53, 53)
		rand:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
		rand:SetPoint("TOPLEFT")
		b:SetScript("OnClick", function(_, maus)
			if maus == "RightButton" then
				if IsShiftKeyDown() then ns.ArcInfo() else ns.ArcSettings() end
			else
				db.bogenAus = (not db.bogenAus) or nil
				if not db.bogenAus then Zeichnen() end
			end
		end)
		b:SetScript("OnDragStart", function(self)
			self:SetScript("OnUpdate", function()
				local mx, my = Minimap:GetCenter()
				local px, py = GetCursorPosition()
				local sc = Minimap:GetEffectiveScale()
				local atan2 = math.atan2 or math.atan
				db.minimapWinkel = math.deg(atan2(py / sc - my, px / sc - mx))
				MinimapSetzen()
			end)
		end)
		b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:AddLine("Squared Away", 1, 1, 1)
			GameTooltip:AddLine(db.bogenAus and L["Left-click: show the arcs"] or L["Left-click: hide the arcs"], 0.8, 0.8, 0.8)
			GameTooltip:AddLine(L["Right-click: settings"], 0.8, 0.8, 0.8)
			GameTooltip:AddLine(L["Shift + right-click: info"], 0.8, 0.8, 0.8)
			GameTooltip:AddLine(L["Drag: move this button"], 0.6, 0.6, 0.6)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		mm = b
		MinimapSetzen()
	end

	-- for the hunter's minimap button in Core.lua
	function ns.ArcToggle()
		db.bogenAus = (not db.bogenAus) or nil
		if not db.bogenAus then Zeichnen() end
		-- keep the switch in an open settings window in step
		if ns.ArcBogenSchalter and ns.ArcBogenSchalter.Auffrischen then ns.ArcBogenSchalter:Auffrischen() end
	end
	function ns.ArcHidden() return db and db.bogenAus end
	-- icon switch in the settings (key as in SYMBOLE), for the shopping list
	function ns.ArcSymbolAn(key) return not (db and db.symbolAus and db.symbolAus[key]) end

	function ns.ArcSettings()
		-- while moving the arcs: the same as Done, the setup comes back
		if ns.ArcVerschieben then SquaredAwayArcVerschieben:Hide() return end
		if fenster:IsShown() then fenster:Hide() else fenster:Show() end
	end

	-----------------------------------------------------------------------
	-- Info window: what the arcs and icons mean
	-----------------------------------------------------------------------
	local infoFenster = Fenster("SquaredAwayArcInfo", 520, 520, L["Squared Away: info"])
	-- scrolling text with a slider on the right
	local scroll = CreateFrame("ScrollFrame", nil, infoFenster)
	scroll:SetPoint("TOPLEFT", 18, -50)
	scroll:SetPoint("BOTTOMRIGHT", -36, 52)
	local inhalt = CreateFrame("Frame", nil, scroll)
	inhalt:SetSize(520 - 18 - 36, 10)
	scroll:SetScrollChild(inhalt)
	local text = inhalt:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("TOPLEFT", 0, 0)
	text:SetWidth(520 - 18 - 36 - 4)
	text:SetJustifyH("LEFT")
	text:SetJustifyV("TOP")
	text:SetSpacing(3)
	local leiste = CreateFrame("Slider", nil, infoFenster, BackdropTemplateMixin and "BackdropTemplate" or nil)
	leiste:SetOrientation("VERTICAL")
	leiste:SetWidth(8)
	leiste:SetPoint("TOPRIGHT", -16, -52)
	leiste:SetPoint("BOTTOMRIGHT", -16, 54)
	Flach(leiste, { 0.10, 0.11, 0.14, 1 })
	leiste:SetThumbTexture("Interface\\Buttons\\WHITE8x8")
	local daumen = leiste:GetThumbTexture()
	daumen:SetSize(8, 40)
	daumen:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3])
	leiste:SetMinMaxValues(0, 1)
	leiste:SetValueStep(1)
	leiste:SetValue(0)
	leiste:SetScript("OnValueChanged", function(_, v) scroll:SetVerticalScroll(v) end)
	local function Rad(_, d)
		local _, max = leiste:GetMinMaxValues()
		leiste:SetValue(math.max(0, math.min(max, leiste:GetValue() - d * 40)))
	end
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", Rad)
	leiste:EnableMouseWheel(true)
	leiste:SetScript("OnMouseWheel", Rad)
	local function Bereich()
		local h = text:GetStringHeight() + 8
		inhalt:SetHeight(h)
		local max = math.max(0, h - scroll:GetHeight())
		leiste:SetMinMaxValues(0, max)
		leiste:SetShown(max > 0)
		if leiste:GetValue() > max then leiste:SetValue(max) end
	end
	local blau = "|cff7fd4ff"
	-- built when the window opens: only what this character has
	local function InfoText()
		local z = {}
		local function Add(t) z[#z + 1] = t end
		local extras = {}
		for _, e in ipairs(Extra.Eintraege) do
			if e.spell then extras[#extras + 1] = L[e.label] end
		end
		if istPaladin or istJaeger or #extras > 0 then
			Add(blau .. L["Arcs"] .. "|r")
			if istJaeger then
				Add(L["Hunter: outer arc = ammo (fills with your quiver, number = shots left), middle = aspect (red when none), inner = pet (fills with its health, colour = happiness)."])
			end
			if istPaladin then
				Add(L["Paladin: outer arc = aura (blue on, red missing), middle = seal, inner = blessing. An idle arc stays as a faint grey line."])
			end
			for _, e in ipairs(Extra.Eintraege) do
				if e.spell and e.key == "schlachtruf" then
					Add(L["Battle Shout: the arc counts down while it runs and turns red when it is missing."])
				elseif e.spell and e.key == "elune" then
					Add(L["Elune's Light: the arc counts down while it runs, then a grey arc counts up the cooldown."])
				elseif e.spell and e.klasse then
					Add(L["%s: the arc counts down while it runs and turns red when it is missing."]:format(L[e.label]))
				elseif e.spell then
					Add(L["%s: the arc counts down while it runs, then a grey arc counts up the cooldown."]:format(L[e.label]))
				end
			end
			if Extra.Daemon and Extra.Daemon.Kennt() then
				Add(L["Demon: the arc fills with its health and turns red without a living demon."])
			end
			Add(" ")
		end
		Add(blau .. L["Icons"] .. "|r")
		Add(L["Green border: active or ready. Red border: missing or on cooldown."])
		Add(L["The number at the bottom is the time left in minutes."])
		Add(L["Bandage and healing potion are always shown: grey with a red border when you have none."])
		Add(L["The weapon icon shows your weapon skill: yellow while it rises, green when it is full."])
		Add(L["From other players only Fortitude, Arcane Intellect and Divine Spirit count for the stat buffs: a scroll does not stack with them. Buffs like Mark of the Wild or Blessing of Kings do not count, because a scroll still adds on top."])
		Add(L["In combat the icons turn grey but stay clickable, unless \"Show in combat\" is off."])
		Add(L["Shift + drag moves a single icon. \"Reset icons\" in the settings puts them back."])
		Add(" ")
		Add(blau .. L["Clicks"] .. "|r")
		Add(L["Food and stat buffs: uses the item you used last, or the best one in your bags."])
		Add(L["Armor kits: puts the best kit on the first slot without one."])
		Add(L["Weapon: puts the best stone on your main hand."])
		Add(L["Hearthstone: uses it."])
		Add(L["Bandage: puts it on you."])
		Add(L["Healing potion: drinks it."])
		if Vorrat.mitMana then Add(L["Mana potion: drinks it (same cooldown as healing potions)."]) end
		if Extra.Daemon then Add(L["Demon: summons the one you used last, or heals it."]) end
		if Vorrat.mitWind then Add(L["Windstone: uses it (only on Zephras Isle)."]) end
		local zauber = {}
		if istPaladin then zauber = { L["Seal"], L["Aura"], L["Blessing"] } end
		if istJaeger then
			Add(L["Ammo: at a vendor buys the best ammo for your quiver."])
			Add(L["Pet: calls, revives or heals your pet."])
			zauber[#zauber + 1] = L["Aspect"]
		end
		for _, n in ipairs(extras) do zauber[#zauber + 1] = n end
		if #zauber > 0 then
			Add(table.concat(zauber, ", ") .. ": " .. L["casts the one you used last."])
		end
		Add(L["In combat a click uses what was set before the fight."])
		Add(" ")
		Add(blau .. L["Settings"] .. "|r")
		Add(L["Show in combat: off hides arcs, icons and the blue dot while you fight."])
		Add(L["Show in dungeons: off hides them in dungeons and raids."])
		Add(L["Warnings in the middle of the screen still come in both cases."])
		Add(L["Shopping list: opens by itself at mailbox and auction house, and at a vendor when you can sell something. Each can be switched off."])
		Add(L["Hover over any switch in the settings for a short explanation."])
		Add(" ")
		Add(blau .. L["Blue dot at 5 o'clock"] .. "|r")
		Add(L["Left-click: hide the arcs (not in combat)"])
		Add(L["Right-click: settings"])
		Add(" ")
		Add(blau .. L["Commands"] .. "|r")
		Add(L["/sqa   this window"])
		Add(L["/sqa info   this info"])
		Add(L["/sqa arc help   all arc commands"])
		Add(" ")
		Add(blau .. L["Minimap button"] .. "|r")
		Add(L["Left-click: show or hide the arcs"])
		Add(L["Right-click: settings"])
		Add(L["Shift + right-click: this info"])
		Add(L["Drag: move the button"])
		text:SetText(table.concat(z, "\n"))
	end
	infoFenster:SetScript("OnShow", function() InfoText(); C_Timer.After(0, Bereich) end)
	local zurueck = Knopf(infoFenster, L["Settings"], 112)
	zurueck:SetPoint("BOTTOMLEFT", 18, 16)
	zurueck:SetScript("OnClick", function() infoFenster:Hide(); fenster:Show() end)
	info:SetScript("OnClick", function() fenster:Hide(); infoFenster:Show() end)

	function ns.ArcInfo()
		if infoFenster:IsShown() then infoFenster:Hide() else infoFenster:Show() end
	end
end

---------------------------------------------------------------------------
-- Hover tooltip on the arcs (10 Dec 2026, Andreas): what the arc is for and how long it
-- still runs. Not in combat. Nothing takes the mouse: the cursor position is only read, so
-- clicks in the middle of the screen still reach the game.
---------------------------------------------------------------------------
do
	local NAH = 6 -- pixels off the arc that still count
	local schau = CreateFrame("Frame")
	local aktiv, takt = nil, 0
	local function Weg()
		if aktiv then
			if GameTooltip:GetOwner() == UIParent then GameTooltip:Hide() end
			aktiv = nil
		end
	end
	local function UeberWelt()
		if GetMouseFoci then
			local foci = GetMouseFoci()
			local erster = foci and foci[1]
			return not erster or erster == WorldFrame
		end
		if GetMouseFocus then
			local fokus = GetMouseFocus()
			return not fokus or fokus == WorldFrame
		end
		return true
	end
	local function Finden()
		if not (db and f:IsShown()) or db.bogenAus or ImKampf() then return end
		if IsMouseButtonDown and (IsMouseButtonDown("RightButton") or IsMouseButtonDown("LeftButton")) then return end
		if not UeberWelt() then return end
		local fx, fy = f:GetCenter()
		if not fx then return end
		local sk = f:GetEffectiveScale()
		local cx, cy = GetCursorPosition()
		local dx, dy = cx / sk - fx, cy / sk - fy
		local d = math.sqrt(dx * dx + dy * dy)
		-- the arcs run from 7 o'clock (240 degrees) over 12 to 5 o'clock (-60), open at the bottom
		local atan2 = math.atan2 or math.atan
		local w = math.deg(atan2(dy, dx))
		-- into (240 - 360, 240]: 7 to 9 o'clock (-180 to -120 from atan2) becomes 180 to 240
		if w <= START_WINKEL - 360 then w = w + 360 elseif w > START_WINKEL then w = w - 360 end
		if w < START_WINKEL - BOGEN_WINKEL - 2 then return end
		local best, bd
		for _, b in ipairs(alleBoegen) do
			if b.info and b.radius and b[1] and b[1]:IsShown() then
				local ab = math.abs(d - b.radius)
				if ab <= NAH and (not bd or ab < bd) then best, bd = b, ab end
			end
		end
		return best
	end
	schau:SetScript("OnUpdate", function(_, el)
		takt = takt + el
		if takt < 0.1 then return end
		takt = 0
		local b = Finden()
		if not b then Weg(); return end
		local ok, titel, text = pcall(b.info)
		if not ok or not titel then Weg(); return end
		GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
		GameTooltip:ClearLines()
		GameTooltip:AddLine(titel, 1, 1, 1)
		if text then GameTooltip:AddLine(text, 0.8, 0.8, 0.8) end
		GameTooltip:Show()
		aktiv = b
	end)
end
