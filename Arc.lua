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
--   quadrant 3 (right top, from 3 o'clock up): free for now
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

local istJaeger = select(2, UnitClass("player")) == "HUNTER"

-- While the old SiegelBogen addon is still on, the arcs stay off here
-- (only its settings are copied once), so nothing shows twice.
local aus = false

local SIEGEL_DAUER = 30 -- bis die echte Dauer einmal gesehen wurde
local siegelDauer
local PUNKTE = 48
local START_WINKEL = 240 -- 7 Uhr
local BOGEN_WINKEL = 300 -- bis 5 Uhr

local db
local siegelEnde, siegelName, siegelSpell, siegelIcon
local SIEGEL_BILD = "Interface\\Icons\\Ability_ThunderBolt"
local auraAktiv, auraSpell, auraIcon
local segenEnde, segenDauer, segenName, segenSpell, segenIcon
local SEGEN_DAUER = 3600
-- Siegel, Aura und Segen nur beim Paladin
local istPaladin = select(2, UnitClass("player")) == "PALADIN"
local nachUrteilPruefen = false

local function Print(m)
	DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4ffSquared Away:|r " .. m)
end

local function Test(m)
	if db and db.test then DEFAULT_CHAT_FRAME:AddMessage("|cff999999[Test] " .. m .. "|r") end
end

local function Geheim(v)
	return issecretvalue and issecretvalue(v) or false
end

-- Deckkraft der Bögen (10 bis 100 Prozent, /sqa bogen deckkraft)
local function A(wert)
	return wert * ((db and db.deckkraft or 100) / 100)
end

local function ImKampf()
	return InCombatLockdown() or UnitAffectingCombat("player")
end

-- in a dungeon or raid ("Ini")
local function InInstanz()
	local drin, typ = IsInInstance()
	return drin and (typ == "party" or typ == "raid") or false
end

-- switched off in the settings for combat or for dungeons and raids
-- (Andreas, 4 Dec 2026): arcs, icons and the dot go away, the warnings stay
local function Versteckt()
	if not db then return false end
	return (db.kampfAus and ImKampf()) or (db.instanzAus and InInstanz()) or false
end

local function SpellName(id)
	if C_Spell and C_Spell.GetSpellName then
		local ok, n = pcall(C_Spell.GetSpellName, id)
		if ok then return n end
	end
	if GetSpellInfo then
		local ok, n = pcall(GetSpellInfo, id)
		if ok then return n end
	end
end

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

local GetItemInfoInstantFn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetItemCountFn = (C_Item and C_Item.GetItemCount) or GetItemCount
local GetItemIconFn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
local GetItemSpellFn = (C_Item and C_Item.GetItemSpell) or GetItemSpell

local function ItemName(id)
	if C_Item and C_Item.GetItemNameByID then
		local n = C_Item.GetItemNameByID(id)
		if n then return n end
	end
	if GetItemInfo then
		local n = GetItemInfo(id)
		if n then return n end
	end
	-- Name noch nicht geladen: beim Spiel anfordern, beim nächsten Mal ist er da
	if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end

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

-- "siegel", "aura", "urteil" oder nil
local function Art(name)
	if type(name) ~= "string" or Geheim(name) then return nil end
	local l = name:lower()
	if l:find("siegel", 1, true) or l:find("seal", 1, true) then return "siegel" end
	if l:find("richturteil", 1, true) or l:find("judgement", 1, true) then return "urteil" end
	if l:find("segen", 1, true) or l:find("blessing", 1, true) then return "segen" end
	if l:find("aura", 1, true) then return "aura" end
end

-- Buffs lesen, nur wenn das Spiel es erlaubt; sonst nil ("weiß nicht")
local function BuffsLesen()
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
	if C_Secrets and C_Secrets.ShouldAurasBeSecret then
		local ok, geheim = pcall(C_Secrets.ShouldAurasBeSecret)
		if ok and geheim then return nil end
	end
	local liste = {}
	for i = 1, 40 do
		local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
		if not ok then return nil end
		if not a then break end
		if Geheim(a.name) or Geheim(a.expirationTime) or Geheim(a.spellId) or Geheim(a.icon) or Geheim(a.duration) then return nil end
		-- von dir selbst gewirkt? (unbekannt zählt als ja)
		local vonMir = true
		if not Geheim(a.sourceUnit) and not Geheim(a.isFromPlayerOrPlayerPet) then
			if a.sourceUnit ~= nil then
				vonMir = (a.sourceUnit == "player")
			elseif a.isFromPlayerOrPlayerPet ~= nil then
				vonMir = a.isFromPlayerOrPlayerPet and true or false
			end
		end
		liste[#liste + 1] = { name = a.name, ende = a.expirationTime, dauer = a.duration, spell = a.spellId, icon = a.icon, vonMir = vonMir,
			instanz = not Geheim(a.auraInstanceID) and a.auraInstanceID or nil, index = i }
	end
	return liste
end

---------------------------------------------------------------------------
-- Anzeige
---------------------------------------------------------------------------
local f = CreateFrame("Frame", "SquaredAwayArcFrame", UIParent)
f:SetSize(1, 1)
f:SetFrameStrata("MEDIUM")
f:SetMovable(true)
f:Hide()

-- every arc, for the hover tooltip (10 Dec 2026); an arc's .info() gives its title and state
local alleBoegen = {}
-- text from the locales (they load before this file)
local function T(k) return (ns.L and ns.L[k]) or k end
-- "23 Min." / "45 Sek." / "1 Std. 5 Min."
local function Dauer(sek)
	sek = math.max(0, math.floor(sek + 0.5))
	if sek >= 3600 then return (T("%d h %d min")):format(math.floor(sek / 3600), math.floor(sek % 3600 / 60)) end
	if sek >= 60 then return (T("%d min")):format(math.ceil(sek / 60)) end
	return (T("%d sec")):format(sek)
end

local function Bogen(radius, dicke)
	local punkte = {}
	alleBoegen[#alleBoegen + 1] = punkte
	local laenge = (2 * math.pi * radius) * (BOGEN_WINKEL / 360) / PUNKTE
	for i = 1, PUNKTE do
		local t = f:CreateTexture(nil, "ARTWORK")
		t:SetTexture("Interface\\Buttons\\WHITE8x8")
		t:SetSize(laenge + 1, dicke)
		punkte[i] = t
	end
	return punkte
end

local function BogenSetzen(punkte, radius)
	punkte.radius = radius
	local laenge = (2 * math.pi * radius) * (BOGEN_WINKEL / 360) / PUNKTE
	for i, t in ipairs(punkte) do
		t:SetWidth(laenge + 1)
		local w = math.rad(START_WINKEL - BOGEN_WINKEL * (i - 1) / (PUNKTE - 1))
		t:ClearAllPoints()
		t:SetPoint("CENTER", f, "CENTER", math.cos(w) * radius, math.sin(w) * radius)
		if t.SetRotation then pcall(t.SetRotation, t, w + math.pi / 2) end
	end
end

-- 8 Dec 2026 (Andreas): every arc as thick as the druid's (4)
local siegelBogen = Bogen(160, 4)
local auraBogen = Bogen(146, 4)
local segenBogen = Bogen(132, 4)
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

local zahl = f:CreateFontString(nil, "OVERLAY")
zahl:SetFont(STANDARD_TEXT_FONT, 22, "OUTLINE")

-- Warnung in der Bildschirmmitte, wie die Aspekt-Erinnerung beim Jäger
local warnung = CreateFrame("Frame", nil, UIParent)
warnung:SetSize(400, 60)
warnung:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
warnung:SetFrameStrata("HIGH")
local warnText = warnung:CreateFontString(nil, "OVERLAY")
warnText:SetFont(STANDARD_TEXT_FONT, 24, "OUTLINE")
warnText:SetPoint("CENTER")
warnText:SetTextColor(1, 0.25, 0.25)
warnung:Hide()

-- fehlt etwas, das wir schon einmal gesehen haben? (nicht tot, nicht im Flug)
local buffsGeprueft = false -- erst warnen, wenn die Buffs nach dem Einloggen einmal gelesen wurden
local function Fehlt(aktiv, kennt)
	if aktiv or not kennt or not db or db.warnung == false or not buffsGeprueft then return false end
	if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end
	if UnitOnTaxi and UnitOnTaxi("player") then return false end
	return true
end

local Layout -- weiter unten gesetzt, der Griff braucht es schon hier

-- Symbole (Aura bei 7:30, Segen rechts darunter): Tooltip beim Drüberfahren,
-- mit gedrückter Umschalttaste verschiebbar
local function Symbol(globalName, keyX, keyY, tooltip)
	local k = CreateFrame("Button", globalName, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
	k:SetSize(34, 34)
	k.bild = k:CreateTexture(nil, "ARTWORK")
	k.bild:SetAllPoints()
	k.bild:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	-- Rahmen wie bei den Aktionsleisten
	k.rahmen = k:CreateTexture(nil, "OVERLAY", nil, -1)
	k.rahmen:SetTexture("Interface\\Buttons\\UI-Quickslot2")
	k.rahmen:SetSize(34 * 64 / 36, 34 * 64 / 36)
	k.rahmen:SetPoint("CENTER", k, "CENTER", 0, 0)
	-- Aufhellen beim Drüberfahren, wie bei den Aktionsleisten
	local hell = k:CreateTexture(nil, "HIGHLIGHT")
	hell:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	hell:SetBlendMode("ADD")
	hell:SetAllPoints()
	-- Zahlen wie beim Jäger: dunkler Streifen unten im Symbol, Schrift mit Umrandung
	local streifen = k:CreateTexture(nil, "ARTWORK", nil, 2)
	streifen:SetTexture("Interface\\Buttons\\WHITE8x8")
	streifen:SetVertexColor(0, 0, 0, 0.7)
	streifen:SetPoint("BOTTOMLEFT", k, "BOTTOMLEFT", 0, 0)
	streifen:SetPoint("BOTTOMRIGHT", k, "BOTTOMRIGHT", 0, 0)
	streifen:SetHeight(14)
	streifen:Hide()
	k.streifen = streifen -- the liquid (Liquid.lua) hides it while it shows
	k.text = k:CreateFontString(nil, "OVERLAY", nil, 2)
	k.text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
	k.text:SetPoint("CENTER", streifen, "CENTER", 0, 0)
	-- Streifen nur zeigen, wenn eine Zahl da ist
	local setText = k.text.SetText
	k.text.SetText = function(self, t)
		setText(self, t)
		if t and t ~= "" and not self.ohneStreifen then streifen:Show() else streifen:Hide() end
	end
	k:RegisterForDrag("LeftButton")
	k:SetMovable(true)
	k:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		tooltip()
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Umschalt + ziehen: Icon verschieben", 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	k:SetScript("OnLeave", function() GameTooltip:Hide() end)
	k:SetScript("OnDragStart", function(self)
		if IsShiftKeyDown() or (db and db.ziehen) then
			self.ziehtGerade = true
			self:StartMoving()
		end
	end)
	k:SetScript("OnDragStop", function(self)
		if not self.ziehtGerade then return end
		self.ziehtGerade = false
		self:StopMovingOrSizing()
		if self.SetUserPlaced then pcall(self.SetUserPlaced, self, false) end
		local bx, by = self:GetCenter()
		local fx, fy = f:GetCenter()
		db[keyX], db[keyY] = math.floor(bx - fx + 0.5), math.floor(by - fy + 0.5)
		Layout()
	end)
	return k
end

-- Thin 1px border around an icon: green = active, red = missing
local RAND_GRUEN, RAND_ROT = { 0.15, 0.9, 0.2 }, { 0.95, 0.1, 0.1 }
local function RandFarbe(k, gut)
	if not k.duennRand then
		k.duennRand = {}
		for i = 1, 4 do
			local t = k:CreateTexture(nil, "OVERLAY", nil, 3)
			t:SetTexture("Interface\\Buttons\\WHITE8x8")
			k.duennRand[i] = t
		end
		local r, D = k.duennRand, 1
		r[1]:SetPoint("TOPLEFT", k, "TOPLEFT", -D, D); r[1]:SetPoint("TOPRIGHT", k, "TOPRIGHT", D, D); r[1]:SetHeight(D)
		r[2]:SetPoint("BOTTOMLEFT", k, "BOTTOMLEFT", -D, -D); r[2]:SetPoint("BOTTOMRIGHT", k, "BOTTOMRIGHT", D, -D); r[2]:SetHeight(D)
		r[3]:SetPoint("TOPLEFT", k, "TOPLEFT", -D, D); r[3]:SetPoint("BOTTOMLEFT", k, "BOTTOMLEFT", -D, -D); r[3]:SetWidth(D)
		r[4]:SetPoint("TOPRIGHT", k, "TOPRIGHT", D, D); r[4]:SetPoint("BOTTOMRIGHT", k, "BOTTOMRIGHT", D, -D); r[4]:SetWidth(D)
	end
	local c = gut and RAND_GRUEN or RAND_ROT
	for _, t in ipairs(k.duennRand) do t:SetVertexColor(c[1], c[2], c[3], 1) end
end

-- Liquid in an icon while its cooldown runs (Liquid.lua, 10 Dec 2026): healing potion,
-- mana potion, bandage. rest = seconds left, dauer = the whole cooldown. Without a
-- cooldown (or switched off) the liquid goes away; fertig = the cooldown just ended,
-- then it glints once. Built the first time it is needed; nil if the client can't.
-- art "wind": wind over the windstone instead of liquid (the same switch).
-- leeren (10 Dec 2026, quadrant 1 buffs): the other way round, the icon drains at the
-- end of a buff: in the last minute, at most the last third (a 30 s seal: 10 s).
local function Fluessig(k, art, rest, dauer, fertig, leeren)
	if k.fl == nil then
		local F = ns.Fluessig
		if art == "wind" then
			k.fl = (F and F.WindAnbringen and F.WindAnbringen(k)) or false
		else
			k.fl = (F and F.Anbringen(k, art)) or false
		end
	end
	if not k.fl then return end
	if leeren then
		local fenster = math.min(60, (dauer or 60) / 3)
		if rest and rest > 0 and rest <= fenster and not (db and db.fluessigAus) then
			k.fl:Zeigen(rest / fenster)
		else
			k.fl:Aus(false)
		end
	elseif rest and rest > 0 and not (db and db.fluessigAus) then
		k.fl:Zeigen(1 - rest / math.max(dauer, rest))
	else
		k.fl:Aus(fertig)
	end
end

local function ZauberTooltip(spell, name, ersatz)
	local ok = false
	if name and spell and GameTooltip.SetSpellByID then
		ok = pcall(GameTooltip.SetSpellByID, GameTooltip, spell)
	end
	if not ok then
		GameTooltip:ClearLines()
		if name then GameTooltip:AddLine(name, 1, 1, 1) else GameTooltip:AddLine(ersatz, 1, 0.3, 0.3) end
	end
end

local function RestText(sek)
	if sek >= 60 then return math.ceil(sek / 60) .. " Min." end
	return math.ceil(sek) .. " Sek."
end

-- Alignment ring (invisible, shown while moving the arcs), Andreas 3 Dec 2026.
-- The ring runs just outside the outer arc; every icon sits outside it and
-- its nearest point (a corner, or the flat side at 3, 6, 9 and 12 o'clock)
-- just touches the ring. So the gap between arc and icons is the same all
-- the way round. (First try had the outer corners on an outer ring: at
-- 9 o'clock that pushed the icons too far out.)
-- Ring radius = r + 30 - 17 * sqrt 2: at 45 degrees the centre stays r + 30.
local HALB = 17 -- half the icon size (34)
local function RingRadius(r) return r + 30 - HALB * math.sqrt(2) end

-- nearest point of an icon centred at distance d, angle w
local function Naechster(d, w)
	local x = math.max(0, math.abs(d * math.cos(w)) - HALB)
	local y = math.max(0, math.abs(d * math.sin(w)) - HALB)
	return math.sqrt(x * x + y * y)
end

-- distance of the icon centre for angle w (radians) so the nearest point
-- lies on the ring (found by halving, it grows with d)
local function RingAbstand(w, r)
	local R = RingRadius(r)
	local lo, hi = R, R + 2 * HALB
	for _ = 1, 30 do
		local m = (lo + hi) / 2
		if Naechster(m, w) < R then lo = m else hi = m end
	end
	return (lo + hi) / 2
end

-- Slot nr in quadrant q (see the top of this file), r = arc radius.
-- Slots are about 52 apart (centre to centre), slot 1 at the lower end.
local function Platz(q, nr, r)
	local schritt = math.deg(2 * math.asin(math.min(1, 26 / (r + 30))))
	local w
	if q == 1 then w = 240 - (nr - 1) * schritt      -- 7 o'clock, upwards
	elseif q == 2 then w = 180 - (nr - 1) * schritt  -- 9 o'clock, upwards
	elseif q == 3 then w = 0 + (nr - 1) * schritt    -- 3 o'clock, upwards
	else w = -60 + (nr - 1) * schritt end            -- 5 o'clock, upwards
	w = math.rad(w)
	local d = RingAbstand(w, r)
	return math.cos(w) * d, math.sin(w) * d
end

-- all icons that can be moved by hand (db[key .. "X"], db[key .. "Y"])
local SYMBOL_KEYS = { "icon", "segen", "siegel", "stein", "essen", "set", "werte", "heim",
	"verband", "trank", "mana", "elune", "schlachtruf", "munition", "aspekt", "tier",
	"blutrausch", "berserker", "eureka", "leyline", "mdw", "dornen", "wind", "reichweite", "heilber", "verjuengung",
	"hlicht", "lblitz", "pheil", "erneuerung", "welle", "kwelle", "ruestung", "intelligenz", "wasser" }
local function SymboleZurueck()
	for _, k in ipairs(SYMBOL_KEYS) do db[k .. "X"], db[k .. "Y"] = nil, nil end
end

-- put an icon on its slot, or where it was moved by hand (Shift + drag)
local function SymbolPlatz(k, key, q, nr, r)
	k:ClearAllPoints()
	if db[key .. "X"] and db[key .. "Y"] then
		k:SetPoint("CENTER", f, "CENTER", db[key .. "X"], db[key .. "Y"])
	else
		k:SetPoint("CENTER", f, "CENTER", Platz(q, nr, r))
	end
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
		if db and gegessenUm and GetTime() - gegessenUm < 60 and db.letztesEssen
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
		for bag = 0, 4 do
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
			if classID == 0 and subID == 5 and not IstGetraenk(id) then
				local minL = (ITEMS[id] and ITEMS[id].lvl)
					or select(5, (C_Item and C_Item.GetItemInfo or GetItemInfo)(id)) or 0
				if minL <= stufe then
					local w = EssenRang(id, minL)
					if w and (not best or w > bestWert) then best, bestWert = id, w end
				end
			end
		end
		if not best and db and db.letztesEssen and (GetItemCountFn(db.letztesEssen) or 0) > 0 then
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
					if subID == 5 and IstGetraenk(id) then
						-- a drink: not food, nothing to remember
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
				for _, idx in ipairs({ a, b, c, d, e, erste }) do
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

	local function Benutzbar(id)
		local fn = (C_Item and C_Item.IsUsableItem) or IsUsableItem
		if not fn then return true end
		local ok, usable = pcall(fn, id)
		if not ok or Geheim(usable) then return true end
		return usable and true or false
	end

	-- Mage: conjured water (Andreas, 10 Dec 2026). Quadrant 2 right after the food.
	-- Shows how much you carry (red border below 5); left-click drinks the best one,
	-- right-click conjures new water. Only once Conjure Water is known. In its own block:
	-- Arc.lua is close to Lua's limit of 200 local variables.
	do
		-- best first: Crystal, Sparkling, Mineral, Spring, Purified, Fresh, Conjured Water
		local WASSER = { 8079, 8078, 8077, 3772, 2136, 2288, 5350 }
		local ZAUBER = { 10140, 10139, 10138, 6127, 5506, 5505, 5504 }
		local MINDEST = 5
		local istWasser = {}
		for _, id in ipairs(WASSER) do istWasser[id] = true end
		-- other clients or new waters: conjured + water in the name
		local function WasserName(id)
			if istWasser[id] ~= nil then return istWasser[id] end
			local fn = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
			local ok, name = pcall(fn, id)
			if not ok or type(name) ~= "string" or Geheim(name) then return false end
			local l = name:lower()
			local ja = (l:find("herbeigezaubert", 1, true) or l:find("conjured", 1, true))
				and (l:find("wasser", 1, true) or l:find("water", 1, true)) and true or false
			istWasser[id] = ja
			return ja
		end
		function Vorrat.WasserZauber()
			for _, id in ipairs(ZAUBER) do
				if (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) then return id end
			end
		end
		function Vorrat.WasserKennt() return Vorrat.WasserZauber() ~= nil end
		-- best water you can drink, and how many conjured waters you carry in all
		function Vorrat.WasserZiel()
			local best, rang, alle = nil, 99, 0
			for id in pairs(TaschenIDs()) do
				if WasserName(id) then
					alle = alle + (GetItemCountFn(id) or 0)
					local r = 50
					for i, w in ipairs(WASSER) do if w == id then r = i end end
					if Benutzbar(id) and r < rang then best, rang = id, r end
				end
			end
			return best, alle
		end
		local k = Symbol("SquaredAwayArcWasserSymbol", "wasserX", "wasserY", function()
			GameTooltip:ClearLines()
			local id, alle = Vorrat.WasserZiel()
			if id then
				pcall(GameTooltip.SetItemByID, GameTooltip, id)
			else
				GameTooltip:AddLine("Herbeigezaubertes Wasser", 1, 1, 1)
			end
			GameTooltip:AddLine("Du hast " .. alle .. " dabei.", alle >= MINDEST and 0.4 or 1, alle >= MINDEST and 0.85 or 0.3, alle >= MINDEST and 0.4 or 0.3)
			GameTooltip:AddLine("Linksklick: trinken, Rechtsklick: neues herbeizaubern.", 0.6, 0.6, 0.6)
		end)
		k:Hide()
		Vorrat.wasser = k
		function Vorrat.WasserZeichnen()
			if not Vorrat.WasserKennt() then k:Hide(); return end
			k:Show()
			local id, alle = Vorrat.WasserZiel()
			local zauber = Vorrat.WasserZauber()
			local bild = (id and GetItemIconFn and GetItemIconFn(id))
				or (C_Spell and C_Spell.GetSpellTexture and zauber and C_Spell.GetSpellTexture(zauber))
				or "Interface\\Icons\\INV_Drink_06"
			k.bild:SetTexture(bild)
			k.bild:SetDesaturated(id == nil)
			k:SetAlpha(id and 1 or 0.7)
			RandFarbe(k, alle >= MINDEST)
			k.text:SetText(tostring(alle))
			if alle >= MINDEST then k.text:SetTextColor(1, 1, 1) else k.text:SetTextColor(0.89, 0.29, 0.29) end
		end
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
	-- then the icon is only shown there). Three ways: the zone name has "zephra"; the
	-- map layer (instance) learned earlier; the stone usable right now (then that map
	-- layer is learned, for all characters, so it is known without a stone too).
	local function AufZephyr()
		for _, fn in ipairs({ GetRealZoneText, GetZoneText }) do
			if fn then
				local ok, z = pcall(fn)
				if ok and type(z) == "string" and not Geheim(z) and z:lower():find("zephra", 1, true) then return true end
			end
		end
		local okI, _, _, _, _, _, _, _, inst = pcall(GetInstanceInfo)
		if not okI or type(inst) ~= "number" or Geheim(inst) then inst = nil end
		local gemerkt = SquaredAwayDB and SquaredAwayDB.zephyrInstanz
		if inst and type(gemerkt) == "table" and gemerkt[inst] then return true end
		local wid = Windstein()
		if wid and Benutzbar(wid) then
			if inst and SquaredAwayDB then
				SquaredAwayDB.zephyrInstanz = SquaredAwayDB.zephyrInstanz or {}
				SquaredAwayDB.zephyrInstanz[inst] = true
			end
			return true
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
	-- highest rank you know (for the tooltip): the client returns it for the plain name
	local function HoechsterRang(id)
		local name = SpellName(id)
		if name and not Geheim(name) and C_Spell and C_Spell.GetSpellInfo then
			local ok, info = pcall(C_Spell.GetSpellInfo, name)
			if ok and type(info) == "table" and info.spellID and not Geheim(info.spellID) then return info.spellID end
		end
		return id
	end
	Vorrat.HeilID = HeilID
	for _, h in ipairs(HEILE) do
		h.knopf = Symbol("SquaredAwayArc_" .. h.key, h.key .. "X", h.key .. "Y", function()
			local id = HeilID(h)
			local name = id and SpellName(id) or h.label
			ZauberTooltip(id and HoechsterRang(id), name, name)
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
		-- mage: conjured water right after the food, the others one slot further
		local w = 0
		if Vorrat.WasserKennt() and not Aus("wasser") then
			SymbolPlatz(Vorrat.wasser, "wasser", 2, 3, r)
			w = 1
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
		if mitMana then Naechster(manaK, "mana") end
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
		if db and db.letztesEssen and Vorrat.IstGetraenk(db.letztesEssen) then db.letztesEssen = nil end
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
		local mitWasser = Vorrat.WasserKennt()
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
		local tid, tirgend = BesterTrank()
		trank:Show()
		if tid or tirgend then
			local zeigen = tid or tirgend
			trank.bild:SetTexture((GetItemIconFn and GetItemIconFn(zeigen)) or BILD_TRANK)
			local rest = TrankSperre(zeigen)
			local bereit = tid ~= nil and rest <= 0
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
		local mid, mirgend = nil, nil
		if mitMana then mid, mirgend = BesterManatrank() end
		if not mitMana then
			manaK:Hide()
		elseif not (mid or mirgend) then
			Fluessig(manaK, "mana", 0, 120, false)
			manaK:Show()
			manaK.bild:SetTexture(BILD_MANA)
			manaK.bild:SetDesaturated(true)
			manaK:SetAlpha(0.7)
			RandFarbe(manaK, false)
			manaK.text:SetText("")
		else
			manaK:Show()
			local zeigen = mid or mirgend
			manaK.bild:SetTexture((GetItemIconFn and GetItemIconFn(zeigen)) or BILD_MANA)
			local rest = TrankSperre(zeigen)
			local bereit = mid ~= nil and rest <= 0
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
				local ok, nutzbar
				if C_Spell and C_Spell.IsSpellUsable then ok, nutzbar = pcall(C_Spell.IsSpellUsable, h.id)
				elseif IsUsableSpell then ok, nutzbar = pcall(IsUsableSpell, h.id) end
				local bereit = not ok or Geheim(nutzbar) or nutzbar and true or false
				h.knopf.bild:SetDesaturated(not bereit)
				h.knopf:SetAlpha(bereit and 1 or 0.7)
				-- thin border: green = castable now, red = not (HoTs: green while on you)
				if not h.hot then RandFarbe(h.knopf, bereit) end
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
					RandFarbe(h.knopf, rest > 0)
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

---------------------------------------------------------------------------
-- Extra-Bögen für andere Klassen und Völker:
--   Elunes Licht (Nachtelf): Wirkung, danach Abklingzeit
--   Schlachtruf (Krieger): Restzeit, im Kampf Warnung wenn er fehlt
-- Jeder Bogen erscheint nur, wenn du die Fähigkeit kennst.
---------------------------------------------------------------------------
local Extra = {}
do
	local LISTE = {
		{
			key = "elune", label = "Elune's Light", namen = { "elunes licht", "elune's light" }, ersatzDauer = 15,
			farbe = { 0.75, 0.82, 1 }, abklingzeit = true, warnen = false, randWennBereit = true,
			winkel = -35, platz = "aura", bild = "Interface\\Icons\\Spell_Holy_ElunesGrace",
		},
		{
			key = "schlachtruf", label = "Battle Shout", namen = { "schlachtruf", "battle shout" }, ersatzDauer = 120,
			farbe = { 0.95, 0.45, 0.2 }, abklingzeit = false, warnen = true,
			warnText = "Kein Schlachtruf!",
			winkel = 0, platz = "segen", bild = "Interface\\Icons\\Ability_Warrior_BattleShout",
		},
		-- Forever race burst abilities (Andreas, 3 Dec 2026): like Elune's Light,
		-- arc for the running buff, icon with cooldown, click uses it, no warning.
		-- Only shown when the character knows the spell, so only for that race.
		{
			key = "blutrausch", label = "Blood Fury", namen = { "kochendes blut", "blood fury" }, ids = { 20572 },
			-- not "blutrausch": that is the German name of the warrior's Bloodrage
			ersatzDauer = 15, farbe = { 0.9, 0.3, 0.2 }, abklingzeit = true, warnen = false, randWennBereit = true,
			winkel = -35, platz = "aura", bild = "Interface\\Icons\\Racial_Orc_BerserkerStrength",
		},
		{
			key = "berserker", label = "Berserking", namen = { "berserking", "berserker" }, ids = { 26297, 26296, 20554 },
			ersatzDauer = 15, farbe = { 0.95, 0.6, 0.2 }, abklingzeit = true, warnen = false, randWennBereit = true,
			winkel = -35, platz = "aura", bild = "Interface\\Icons\\Racial_Troll_Berserk",
		},
		{
			key = "eureka", label = "Eureka!", namen = { "heureka!", "heureka", "eureka!", "eureka" }, -- German client: Heureka!
			ersatzDauer = 8, farbe = { 0.3, 0.85, 0.8 }, abklingzeit = true, warnen = false, randWennBereit = true,
			winkel = -35, platz = "aura", bild = "Interface\\Icons\\INV_Misc_Gear_01",
		},
		-- Skyborne (Alliance, 5 Dec 2026): Read Ley Line, 2 s cast, 2 min cooldown, out of combat.
		-- Buff "Energized": 15 s, near a ley line much longer. German spell name not known yet:
		-- if none of the names fits, the spellbook is searched for "ley" + "lin".
		{
			key = "leyline", label = "Read Ley Line",
			namen = { "read ley line", "read leyline", "ley-linie lesen", "leylinie lesen", "ley linie lesen",
				"kraftlinie lesen" },
			buffNamen = { "energized", "energiegeladen", "energetisiert", "eingestimmt", "attuned" },
			suchen = { "ley", "lin" },
			dauerWechselt = true,
			ersatzDauer = 15, farbe = { 0.7, 0.45, 1 }, abklingzeit = true, warnen = false, randWennBereit = true,
			winkel = -35, platz = "aura", bild = "Interface\\Icons\\Spell_Arcane_Arcane04",
		},
		-- Mage (Andreas, 10 Dec 2026): armor spell, quadrant 1 slot 1. Frost Armor, later Ice
		-- Armor or Mage Armor: one arc for all three, any of them counts as active. A click
		-- casts the best one you know (cast by name: highest rank). Like Mark of the Wild:
		-- arc with the time left, flashing with a warning when missing, also out of combat.
		{
			key = "ruestung", label = "Armor spell",
			namen = { "magierüstung", "magische rüstung", "mage armor", "eisrüstung", "ice armor",
				"frostrüstung", "frost armor" },
			ids = { 22783, 22782, 6117, 10220, 10219, 7320, 7302, 7301, 7300, 168 },
			ersatzDauer = 1800, farbe = { 0.45, 0.78, 1 }, abklingzeit = false, warnen = true, warnenImmer = true,
			warnText = "Keine Rüstung aktiv!",
			winkel = 0, platz = "segen", bild = "Interface\\Icons\\Spell_Frost_FrostArmor02",
		},
		-- Mage (10 Dec 2026): Arcane Intellect on you, slot 2 and the arc inside the armor.
		-- Arcane Brilliance or Intellect from another mage counts too. Like the armor:
		-- time left, flashing with a warning when missing. A click casts it on you.
		{
			key = "intelligenz", label = "Arcane Intellect", namen = { "arkane intelligenz", "arcane intellect" },
			buffNamen = { "arkane brillanz", "arcane brilliance" },
			ids = { 10157, 10156, 1461, 1460, 1459 },
			ersatzDauer = 1800, farbe = { 1, 0.5, 0.85 }, abklingzeit = false, warnen = true, warnenImmer = true,
			warnText = "Keine Arkane Intelligenz!",
			winkel = 0, platz = "segen", bild = "Interface\\Icons\\Spell_Holy_MagicalSentry",
		},
		-- Druid (5 Dec 2026): Mark of the Wild, the outer arc (slot 1), Read Ley Line inside Thorns.
		-- Like the paladin blessing: arc with the time left, flashing with a warning in the
		-- middle when it is missing, also out of combat (after death or login).
		-- Gift of the Wild from you or another druid counts too.
		{
			key = "mdw", label = "Mark of the Wild", namen = { "mal der wildnis", "mark of the wild" },
			buffNamen = { "gabe der wildnis", "gift of the wild" },
			ersatzDauer = 1800, farbe = { 0.85, 0.45, 0.95 }, abklingzeit = false, warnen = true, warnenImmer = true,
			warnText = "Kein Mal der Wildnis!",
			winkel = 0, platz = "segen", bild = "Interface\\Icons\\Spell_Nature_Regeneration",
		},
		-- Druid (5 Dec 2026): Thorns, the arc inside Mark of the Wild.
		-- Like Battle Shout: arc with the time left, flashing with a warning only in combat.
		{
			key = "dornen", label = "Thorns", namen = { "dornen", "thorns" },
			ersatzDauer = 600, farbe = { 0.47, 0.52, 0.24 }, abklingzeit = false, warnen = true,
			warnText = "Keine Dornen!",
			winkel = 0, platz = "segen", bild = "Interface\\Icons\\Spell_Nature_Thorns",
		},
	}

	local function PasstName(e, name)
		if type(name) ~= "string" or Geheim(name) then return false end
		local l = name:lower()
		for _, n in ipairs(e.namen) do if l == n then return true end end
		return false
	end

	-- Search the spellbook for a spell whose name contains all parts (e.g. "ley", "lin")
	local function AusZauberbuch(teile)
		local SB = C_SpellBook
		if not (SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo and SB.GetSpellBookItemInfo) then return end
		local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
		local ok, anzahl = pcall(SB.GetNumSpellBookSkillLines)
		if not ok or type(anzahl) ~= "number" then return end
		for i = 1, anzahl do
			local ok2, zeile = pcall(SB.GetSpellBookSkillLineInfo, i)
			if ok2 and type(zeile) == "table" and zeile.itemIndexOffset and zeile.numSpellBookItems then
				for j = zeile.itemIndexOffset + 1, zeile.itemIndexOffset + zeile.numSpellBookItems do
					local ok3, info = pcall(SB.GetSpellBookItemInfo, j, bank)
					if ok3 and type(info) == "table" and info.spellID and type(info.name) == "string"
						and not Geheim(info.name) and not Geheim(info.spellID) then
						local l = info.name:lower()
						local alle = true
						for _, t in ipairs(teile) do
							if not l:find(t, 1, true) then alle = false break end
						end
						if alle then return info.spellID, l end
					end
				end
			end
		end
	end

	-- Zauber-ID über den Namen suchen; bekannt, wenn sie im Zauberbuch steht
	local function Kennen(e)
		-- Classic spell IDs as a fallback, in case the client uses another name
		for _, id in ipairs(e.ids or {}) do
			if (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) then return id end
		end
		for _, n in ipairs(e.namen) do
			local id
			if C_Spell and C_Spell.GetSpellInfo then
				local ok, info = pcall(C_Spell.GetSpellInfo, n)
				if ok and info and not Geheim(info.spellID) then id = info.spellID end
			elseif GetSpellInfo then
				id = select(7, GetSpellInfo(n))
			end
			if id then
				local bekannt = (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id))
				if bekannt then return id end
			end
		end
		if e.suchen then
			local id, name = AusZauberbuch(e.suchen)
			if id then
				-- remember the client's name, so casts and the click find it
				local neu = true
				for _, n in ipairs(e.namen) do if n == name then neu = false end end
				if neu then tinsert(e.namen, name) end
				return id
			end
		end
	end

	for _, e in ipairs(LISTE) do
		e.bogen = Bogen(120, 4)
		for _, t in ipairs(e.bogen) do t:Hide() end
		e.bogen.info = function()
			local titel = (e.spell and SpellName(e.spell)) or T(e.label)
			local jetzt = GetTime()
			if e.ende and e.ende > jetzt then return titel, (T("%s left")):format(Dauer(e.ende - jetzt)) end
			if e.cdEnde and e.cdEnde > jetzt then return titel, (T("Cooldown: %s left")):format(Dauer(e.cdEnde - jetzt)) end
			if e.warnen then return titel, T("Not active") end
			return titel, T("Ready")
		end
		e.knopf = Symbol("SquaredAwayArc_" .. e.key, e.key .. "X", e.key .. "Y", function()
			local name = SpellName(e.spell) or e.namen[1]
			ZauberTooltip(e.spell, name, name)
			local jetzt = GetTime()
			if e.ende and e.ende > jetzt then
				GameTooltip:AddLine("Aktiv: noch " .. RestText(e.ende - jetzt), e.farbe[1], e.farbe[2], e.farbe[3])
			elseif e.abklingzeit and e.cdEnde and e.cdEnde > jetzt then
				GameTooltip:AddLine("Abklingzeit: noch " .. RestText(e.cdEnde - jetzt), 0.7, 0.7, 0.7)
			elseif e.abklingzeit then
				GameTooltip:AddLine("Bereit", 0.4, 0.85, 0.4)
			else
				GameTooltip:AddLine("Nicht aktiv", 1, 0.3, 0.3)
			end
		end)
		e.knopf:Hide()
		-- dicker roter Rand, wenn die Fähigkeit fehlt
		local rand = {}
		local D = 1
		for i = 1, 4 do
			local t = e.knopf:CreateTexture(nil, "OVERLAY", nil, 3)
			t:SetTexture("Interface\\Buttons\\WHITE8x8")
			t:SetVertexColor(0.95, 0.1, 0.1, 1)
			rand[i] = t
		end
		rand[1]:SetPoint("TOPLEFT", e.knopf, "TOPLEFT", -D, D)
		rand[1]:SetPoint("TOPRIGHT", e.knopf, "TOPRIGHT", D, D)
		rand[1]:SetHeight(D)
		rand[2]:SetPoint("BOTTOMLEFT", e.knopf, "BOTTOMLEFT", -D, -D)
		rand[2]:SetPoint("BOTTOMRIGHT", e.knopf, "BOTTOMRIGHT", D, -D)
		rand[2]:SetHeight(D)
		rand[3]:SetPoint("TOPLEFT", e.knopf, "TOPLEFT", -D, D)
		rand[3]:SetPoint("BOTTOMLEFT", e.knopf, "BOTTOMLEFT", -D, -D)
		rand[3]:SetWidth(D)
		rand[4]:SetPoint("TOPRIGHT", e.knopf, "TOPRIGHT", D, D)
		rand[4]:SetPoint("BOTTOMRIGHT", e.knopf, "BOTTOMRIGHT", D, -D)
		rand[4]:SetWidth(D)
		e.rand = rand
	end

	local ROT, GRUEN = { 0.95, 0.1, 0.1 }, { 0.15, 0.9, 0.2 }

	-- Kann die Fähigkeit jetzt gewirkt werden? (genug Wut, nicht gesperrt)
	local function Wirkbar(e)
		local ok, nutzbar
		if C_Spell and C_Spell.IsSpellUsable then
			ok, nutzbar = pcall(C_Spell.IsSpellUsable, e.spell)
		elseif IsUsableSpell then
			ok, nutzbar = pcall(IsUsableSpell, e.spell)
		end
		if not ok or Geheim(nutzbar) then return false end
		return nutzbar and true or false
	end
	local function Rand(e, farbe)
		for _, t in ipairs(e.rand) do
			if farbe then
				t:SetVertexColor(farbe[1], farbe[2], farbe[3], 1)
				t:Show()
			else
				t:Hide()
			end
		end
	end

	-- für die Klick-Knöpfe
	Extra.Eintraege = LISTE

	-- beim Einloggen und wenn sich das Zauberbuch ändert
	function Extra.Pruefen()
		for _, e in ipairs(LISTE) do e.spell = Kennen(e) end
	end

	-- Plätze: beim Paladin innerhalb seiner drei Bögen, sonst ganz außen
	-- plaetze: Stellen der Paladin-Symbole { siegel = {x, y}, segen = {x, y} }
	function Extra.Layout(r)
		local radius = (istPaladin or istJaeger) and (r - 40) or r
		-- ohne Paladin: quadrant 1, Schlachtruf on slot 1, Elunes Licht above;
		-- the hunter has ammo, aspect and pet on slots 1 to 3 first
		local linksNr = {}
		local n = (istJaeger or istPaladin) and 3 or 0
		-- One order for icons and arcs (Andreas, 10 Dec 2026): the class spell you learn
		-- first is slot 1 and the outer arc, then the next class spell, then the race
		-- ability last (slot after the class icons, innermost arc). Before, the arcs
		-- followed the list above, so a race arc sat outside the class arc.
		for _, key in ipairs({ "ruestung", "intelligenz", "schlachtruf", "mdw", "dornen", "elune", "blutrausch", "berserker", "eureka", "leyline" }) do
			for _, e in ipairs(LISTE) do
				if e.key == key and e.spell then
					n = n + 1
					linksNr[key] = n
					BogenSetzen(e.bogen, radius)
					radius = radius - 12
				end
			end
		end
		for _, e in ipairs(LISTE) do
			e.knopf:ClearAllPoints()
			if db[e.key .. "X"] and db[e.key .. "Y"] then
				e.knopf:SetPoint("CENTER", f, "CENTER", db[e.key .. "X"], db[e.key .. "Y"])
			else
				e.knopf:SetPoint("CENTER", f, "CENTER", Platz(1, linksNr[e.key] or 1, r))
			end
		end
	end

	-- Passt ein Buff zur Fähigkeit? Über Namen, Zauber-ID, gemerkte Buff-ID oder Bild
	local function PasstBuff(e, a)
		if PasstName(e, a.name) then return true end
		if e.buffNamen and type(a.name) == "string" and not Geheim(a.name) then
			local l = a.name:lower()
			for _, n in ipairs(e.buffNamen) do if l == n then return true end end
		end
		if a.spell and (a.spell == e.spell or (db.extraBuff and a.spell == db.extraBuff[e.key])) then return true end
		return false
	end

	-- Buffs außerhalb des Kampfes: echte Restzeit und Dauer
	function Extra.Buffs(liste)
		local jetzt = GetTime()
		for _, e in ipairs(LISTE) do
			if e.spell then
				local gefunden
				for _, a in ipairs(liste) do
					if PasstBuff(e, a) then gefunden = a break end
				end
				-- Kurz nach dem Wirken: neuen Buff mit demselben Bild als "den" Buff merken
				if not gefunden and e.gewirktUm and jetzt - e.gewirktUm < 3 then
					local bild = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(e.spell)
					for _, a in ipairs(liste) do
						if a.vonMir and a.icon and bild and a.icon == bild and (a.dauer or 0) > 0 then
							gefunden = a
							db.extraBuff = db.extraBuff or {}
							db.extraBuff[e.key] = a.spell
							break
						end
					end
				end
				if gefunden and gefunden.ende and gefunden.ende > 0 then
					e.ende = gefunden.ende
					-- this run's real length (Read Ley Line: 15 s or much longer at a ley line)
					e.laufDauer = (gefunden.dauer and gefunden.dauer > 0) and gefunden.dauer or nil
					if gefunden.dauer and gefunden.dauer > 0 then
						db.extraDauer = db.extraDauer or {}
						db.extraDauer[e.key] = gefunden.dauer
					end
				elseif e.gewirktUm and e.ende and e.ende > jetzt and not (db.extraBuff and db.extraBuff[e.key]) then
					-- Buff noch nicht sicher erkannt: die selbst gezählte Zeit behalten
				else
					e.ende = nil
				end
			end
		end
	end

	-- Zauber gewirkt (auch im Kampf, solange WoW die ID verrät)
	function Extra.Zauber(spellID, name)
		for _, e in ipairs(LISTE) do
			if e.spell and (spellID == e.spell or PasstName(e, name)) then
				-- length changes per cast (Read Ley Line): start with the short one, the buff check corrects it
				local dauer = (not e.dauerWechselt and db.extraDauer and db.extraDauer[e.key]) or e.ersatzDauer
				e.laufDauer = nil
				e.ende = GetTime() + dauer
				e.gewirktUm = GetTime()
				-- gleich danach die echte Dauer aus dem Buff holen
				if not ImKampf() then C_Timer.After(0.3, function() if Extra.Nachpruefen then Extra.Nachpruefen() end end) end
				return true
			end
		end
	end

	-------------------------------------------------------------------
	-- Derselbe Rand auch um die Knöpfe in den Aktionsleisten
	-------------------------------------------------------------------
	local LEISTEN_NAMEN = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
		"MultiBarRightButton", "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" }
	local platzKey = {}   -- Aktionsplatz -> key (nur außerhalb des Kampfes gelesen)
	local leistenTakt = 0

	local function KnopfPlatz(b)
		local slot = b.action
		if type(slot) ~= "number" and b.GetAttribute then
			local ok, a = pcall(b.GetAttribute, b, "action")
			if ok then slot = a end
		end
		if type(slot) ~= "number" or Geheim(slot) then return nil end
		return slot
	end

	local function KnopfRand(b)
		if b.siegelBogenRand then return b.siegelBogenRand end
		local rand, D = {}, 2
		for i = 1, 4 do
			local t = b:CreateTexture(nil, "OVERLAY", nil, 7)
			t:SetTexture("Interface\\Buttons\\WHITE8x8")
			t:Hide()
			rand[i] = t
		end
		rand[1]:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
		rand[1]:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
		rand[1]:SetHeight(D)
		rand[2]:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
		rand[2]:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
		rand[2]:SetHeight(D)
		rand[3]:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
		rand[3]:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
		rand[3]:SetWidth(D)
		rand[4]:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
		rand[4]:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
		rand[4]:SetWidth(D)
		b.siegelBogenRand = rand
		return rand
	end

	-- Welche Aktionsplätze tragen Elunes Licht oder Schlachtruf? (außerhalb des Kampfes)
	local function PlaetzeLesen()
		wipe(platzKey)
		for slot = 1, 180 do
			local ok, typ, id = pcall(GetActionInfo, slot)
			if ok and typ == "spell" and id and not Geheim(id) then
				local name = SpellName(id)
				for _, e in ipairs(LISTE) do
					if e.spell and (id == e.spell or PasstName(e, name)) then platzKey[slot] = e.key end
				end
			end
		end
	end

	function Extra.Aktionsleisten(el)
		leistenTakt = leistenTakt + (el or 0)
		if leistenTakt < 0.2 then return end
		leistenTakt = 0
		if not ImKampf() then PlaetzeLesen() end
		local farbeVon = {}
		for _, e in ipairs(LISTE) do farbeVon[e.key] = e.randFarbe end
		for _, n in ipairs(LEISTEN_NAMEN) do
			for i = 1, 12 do
				local b = _G[n .. i]
				if b then
					local slot = KnopfPlatz(b)
					local key = slot and platzKey[slot]
					local farbe = key and farbeVon[key]
					if farbe then
						for _, t in ipairs(KnopfRand(b)) do
							t:SetVertexColor(farbe[1], farbe[2], farbe[3], 1)
							t:Show()
						end
					elseif b.siegelBogenRand then
						for _, t in ipairs(b.siegelBogenRand) do t:Hide() end
					end
				end
			end
		end
	end

	function Extra.Tot()
		for _, e in ipairs(LISTE) do e.ende = nil end
	end

	local function Abklingzeit(e)
		if not (C_Spell and C_Spell.GetSpellCooldown) then return end
		local ok, cd = pcall(C_Spell.GetSpellCooldown, e.spell)
		if not ok or not cd then return end
		if Geheim(cd.startTime) or Geheim(cd.duration) then return end
		-- globale Abklingzeit (1,5 Sek.) zählt nicht
		if cd.duration and cd.duration > 2 and cd.startTime and cd.startTime > 0 then
			e.cdEnde = cd.startTime + cd.duration
			e.cdDauer = cd.duration
		elseif cd.duration == 0 then
			e.cdEnde = nil
		end
	end

	-- gibt Warnzeilen für die Mitte zurück
	function Extra.Zeichnen(puls)
		local zeilen = {}
		local jetzt = GetTime()
		local kampf = ImKampf()
		for _, e in ipairs(LISTE) do
			if not e.spell then
				for _, t in ipairs(e.bogen) do t:Hide() end
				e.knopf:Hide()
			else
				if e.abklingzeit then Abklingzeit(e) end
				local rest = (e.ende and e.ende > jetzt) and (e.ende - jetzt) or 0
				if rest == 0 then e.ende = nil; e.laufDauer = nil end
				local cdRest = (e.cdEnde and e.cdEnde > jetzt) and (e.cdEnde - jetzt) or 0
				-- fehlt: Buff-Fähigkeit (z. B. Schlachtruf) ist nicht aktiv
				local fehltRuhig = e.warnen and rest == 0
				local fehlt = fehltRuhig and (kampf or (e.warnenImmer and Fehlt(false, true))) -- blinken und warnen (nicht tot, nicht im Flug)
				-- bereit: nicht aktiv und keine Abklingzeit (z. B. Elunes Licht wieder frei)
				local bereitRand = e.randWennBereit and rest == 0 and cdRest == 0
				local zeigen = db.ziehen or rest > 0 or cdRest > 0 or kampf or fehltRuhig or bereitRand
				local r, g, b = e.farbe[1], e.farbe[2], e.farbe[3]
				if not zeigen then
					-- known but idle: a faint grey line keeps the arc's place (8 Dec 2026)
					for _, t in ipairs(e.bogen) do t:Show(); t:SetVertexColor(0.25, 0.25, 0.25, A(0.35)) end
					Fluessig(e.knopf, e.farbe, 0, 1, false)
					e.knopf:Hide()
				else
					local dauer = e.laufDauer or (db.extraDauer and db.extraDauer[e.key]) or e.ersatzDauer
					if rest > dauer then dauer = rest end
					local n
					if rest > 0 then n = math.ceil(PUNKTE * rest / dauer)
					elseif cdRest > 0 then n = math.ceil(PUNKTE * (1 - cdRest / (e.cdDauer or cdRest))) end
					for i, t in ipairs(e.bogen) do
						t:Show()
						if rest > 0 then
							if i <= n then t:SetVertexColor(r, g, b, A(0.9)) else t:SetVertexColor(0.25, 0.25, 0.25, A(0.3)) end
						elseif cdRest > 0 then
							-- lädt sich wieder auf
							if i <= n then t:SetVertexColor(0.5, 0.5, 0.55, A(0.5)) else t:SetVertexColor(0.2, 0.2, 0.2, A(0.25)) end
						elseif fehlt then
							t:SetVertexColor(0.95, 0.2, 0.2, A(puls))
						elseif fehltRuhig then
							-- außerhalb des Kampfes: ruhiges Rot
							t:SetVertexColor(0.85, 0.2, 0.2, A(0.6))
						else
							-- bereit
							t:SetVertexColor(r, g, b, A(0.35))
						end
					end
					e.knopf:Show()
					e.knopf.bild:SetTexture((e.spell and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(e.spell)) or e.bild)
					if rest > 0 then
						e.knopf.bild:SetDesaturated(false)
						e.knopf:SetAlpha(1)
						e.knopf.text:SetText(rest >= 60 and tostring(math.ceil(rest / 60)) or (math.ceil(rest) .. "s"))
						e.knopf.text:SetTextColor(r, g, b)
					elseif cdRest > 0 then
						e.knopf.bild:SetDesaturated(true)
						e.knopf:SetAlpha(0.7)
						e.knopf.text:SetText(cdRest >= 60 and tostring(math.ceil(cdRest / 60)) or (math.ceil(cdRest) .. "s"))
						e.knopf.text:SetTextColor(0.8, 0.8, 0.8)
					else
						e.knopf.bild:SetDesaturated(fehltRuhig)
						-- grau, aber voll sichtbar, damit der rote Rand kräftig bleibt
						e.knopf:SetAlpha(1)
						e.knopf.text:SetText("")
					end
					-- liquid (10 Dec 2026): race abilities fill up in their arc colour while
					-- the cooldown runs (glint when ready); buffs drain at the very end
					if rest > 0 and e.warnen then
						Fluessig(e.knopf, e.farbe, rest, dauer, false, true)
					elseif rest > 0 then
						Fluessig(e.knopf, e.farbe, 0, 1, false)
					elseif cdRest > 0 then
						Fluessig(e.knopf, e.farbe, cdRest, e.cdDauer or cdRest, true)
					else
						Fluessig(e.knopf, e.farbe, 0, 1, true)
					end
				end
				-- Rand: rot = fehlt bzw. lädt nach, grün = wieder bereit (Elunes Licht)
				local farbe
				if zeigen then
					if fehltRuhig then
						-- fehlt: grün, wenn du ihn jetzt wirken kannst (genug Wut), sonst rot
						farbe = Wirkbar(e) and GRUEN or ROT
					elseif e.randWennBereit and cdRest > 0 and rest == 0 then farbe = ROT
					elseif bereitRand then farbe = GRUEN end
				end
				Rand(e, farbe)
				e.randFarbe = farbe
				if fehlt and e.warnText then zeilen[#zeilen + 1] = e.warnText end
			end
		end
		return zeilen
	end
end

---------------------------------------------------------------------------
-- Hunter: three arcs and three icons in quadrant 1
--   outer arc  = ammo: fills with the quiver, number in the gap = shots left
--                (green from half, yellow under half or no quiver,
--                 red under 200 or 15 %)
--   middle arc = aspect: colour of the active aspect, red and flashing without
--   inner arc  = pet: fills with the pet's health, colour = happiness;
--                red without a living pet (flashes in combat, with a warning)
--   icons: 1 ammo (click at a vendor buys), 2 aspect (click casts the last
--          aspect), 3 pet (click: Call Pet, Revive Pet or Mend Pet)
-- The data (ammo count, pet happiness) comes from Core.lua (ns.Hunter).
---------------------------------------------------------------------------
local Jaeger = {}
do
	local H = function() return ns.Hunter end
	local ASPEKT_FARBE = {
		hawk = { 0.35, 0.6, 1 }, monkey = { 0.4, 0.85, 0.4 },
		cheetah = { 0.95, 0.8, 0.2 }, pack = { 0.95, 0.8, 0.2 },
		beast = { 0.35, 0.6, 1 }, wild = { 0.35, 0.6, 1 },
	}
	local ASPEKT_KEY = { [13165] = "hawk", [13163] = "monkey", [5118] = "cheetah",
		[13159] = "pack", [13161] = "beast", [20043] = "wild" }
	local RUF_TIER, WIEDERBELEBEN, HEILEN = 883, 982, 136
	local BILD_MUNITION = "Interface\\Icons\\INV_Ammo_Arrow_02"
	local BILD_ASPEKT = "Interface\\Icons\\Spell_Nature_RavenForm"
	local BILD_TIER = "Interface\\Icons\\Ability_Hunter_BeastCall"

	local munBogen, aspBogen, tierBogen
	if istJaeger then
		munBogen = Bogen(160, 4) -- same thickness as every arc (8 Dec 2026)
		aspBogen = Bogen(146, 4)
		tierBogen = Bogen(132, 4)
	end

	local aspekt          -- { name, spell, icon, key } of the active aspect
	local aspektNamen     -- spell name -> key
	local munition, munZeit = nil, 0
	local tierGesundheit = 1
	local tierTot = false -- pet died and was not revived yet

	local function Kennt(id)
		return (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) or false
	end

	local function Namen()
		if aspektNamen then return aspektNamen end
		local t, voll = {}, true
		for id, key in pairs(ASPEKT_KEY) do
			local n = SpellName(id)
			if n and not Geheim(n) then t[n] = key else voll = false end
		end
		if voll then aspektNamen = t end
		return t
	end

	-- key of an aspect name, or nil
	local function AspektKey(name)
		if type(name) ~= "string" or Geheim(name) then return nil end
		local k = Namen()[name]
		if k then return k end
		local l = name:lower()
		if l:find("^aspect of") or l:find("^aspekt de") then return "hawk" end
	end

	local function KenntAspekt()
		for id in pairs(ASPEKT_KEY) do if Kennt(id) then return true end end
		return false
	end

	local function Kurz(n)
		if n >= 10000 then return string.format("%.1fk", n / 1000) end
		return tostring(n)
	end

	Jaeger.munition = Symbol("SquaredAwayArcMunitionSymbol", "munitionX", "munitionY", function()
		if H() then H().AmmoTooltip() end
	end)
	Jaeger.aspekt = Symbol("SquaredAwayArcAspektSymbol", "aspektX", "aspektY", function()
		ZauberTooltip(aspekt and aspekt.spell, aspekt and aspekt.name, "Kein Aspekt aktiv")
	end)
	Jaeger.tier = Symbol("SquaredAwayArcTierSymbol", "tierX", "tierY", function()
		if H() then H().PetTooltip() end
		if UnitExists("pet") and not UnitIsDead("pet") and tierGesundheit < 1 then
			GameTooltip:AddLine("Gesundheit: " .. math.floor(tierGesundheit * 100 + 0.5) .. " %", 1, 1, 1)
		end
	end)
	for _, k in ipairs({ Jaeger.munition, Jaeger.aspekt, Jaeger.tier }) do k:Hide() end

	-- ammo icon: a left-click at a vendor buys the best ammo (no secure button needed)
	Jaeger.munition:RegisterForClicks("LeftButtonUp")
	Jaeger.munition:SetScript("OnClick", function()
		if IsShiftKeyDown() then return end
		if H() and H().Offer() then H().Buy() end
	end)

	-- the spell a click on the pet icon casts (set out of combat only)
	function Jaeger.TierZauber()
		if not UnitExists("pet") then
			if tierTot and Kennt(WIEDERBELEBEN) then return WIEDERBELEBEN end
			if Kennt(RUF_TIER) then return RUF_TIER end
		elseif UnitIsDead("pet") then
			if Kennt(WIEDERBELEBEN) then return WIEDERBELEBEN end
		elseif Kennt(HEILEN) then
			return HEILEN
		end
	end

	-- the aspect a click casts: the last one you used, otherwise Hawk or Monkey
	function Jaeger.AspektZauber()
		if aspekt and aspekt.spell then db.letzterAspekt = aspekt.spell end
		if db.letzterAspekt then return db.letzterAspekt end
		if Kennt(13165) then return 13165 end
		if Kennt(13163) then return 13163 end
	end

	-- hover tooltips for the hunter's arcs
	if istJaeger then
		munBogen.info = function()
			if munition then return T("Ammo"), (T("%d left"):format(munition.count)) end
			return T("Ammo"), T("No ammo")
		end
		aspBogen.info = function()
			if aspekt then return aspekt.name or T("Aspect"), T("Active") end
			return T("Aspect"), T("No aspect active")
		end
		tierBogen.info = function()
			if UnitExists("pet") and not UnitIsDead("pet") then
				local name = UnitName("pet")
				if Geheim(name) then name = nil end
				return name or T("Pet"), (T("Health: %d%%")):format(math.floor(tierGesundheit * 100 + 0.5))
			end
			return T("Pet"), T("No pet")
		end
	end

	function Jaeger.Layout(r)
		if not istJaeger then return end
		BogenSetzen(munBogen, r)
		BogenSetzen(aspBogen, r - 14)
		BogenSetzen(tierBogen, r - 26)
		SymbolPlatz(Jaeger.munition, "munition", 1, 1, r)
		SymbolPlatz(Jaeger.aspekt, "aspekt", 1, 2, r)
		SymbolPlatz(Jaeger.tier, "tier", 1, 3, r)
	end

	-- out of combat: the real buffs
	function Jaeger.Buffs(liste)
		if not istJaeger then return end
		local neu
		for _, a in ipairs(liste) do
			local k = a.vonMir and AspektKey(a.name)
			if k then neu = { name = a.name, spell = a.spell, icon = a.icon, key = k } break end
		end
		aspekt = neu
		if aspekt and aspekt.spell then db.letzterAspekt = aspekt.spell end
	end

	-- a cast, also in combat while WoW tells the spell
	function Jaeger.Zauber(spellID, name)
		if not istJaeger then return end
		local k = ASPEKT_KEY[spellID] or AspektKey(name)
		if k then
			local icon
			if C_Spell and C_Spell.GetSpellTexture then
				local ok, t = pcall(C_Spell.GetSpellTexture, spellID)
				if ok and not Geheim(t) then icon = t end
			end
			aspekt = { name = name, spell = spellID, icon = icon, key = k }
			db.letzterAspekt = spellID
			return true
		end
	end

	function Jaeger.Tot() aspekt = nil end

	local function Fuellen(bogen, anteil, r, g, b, alpha)
		local n = math.ceil(PUNKTE * math.max(0, math.min(1, anteil)))
		for i, t in ipairs(bogen) do
			t:Show()
			if i <= n then t:SetVertexColor(r, g, b, A(alpha))
			else t:SetVertexColor(0.25, 0.25, 0.25, A(0.3)) end
		end
	end
	local function Voll(bogen, r, g, b, alpha)
		for _, t in ipairs(bogen) do t:Show(); t:SetVertexColor(r, g, b, A(alpha)) end
	end
	local function Weg(bogen)
		for _, t in ipairs(bogen) do t:Hide() end
	end

	-- draws the hunter arcs and icons; returns warning lines for the middle
	function Jaeger.Zeichnen(puls)
		local zeilen = {}
		if not istJaeger then return zeilen end
		local kampf = ImKampf()
		local ruhig = UnitIsDeadOrGhost("player") or (UnitOnTaxi and UnitOnTaxi("player"))

		-- ammo (bag scan twice a second is enough)
		if GetTime() - munZeit > 0.5 then
			munZeit = GetTime()
			munition = H() and H().Ammo() or nil
		end
		local k = Jaeger.munition
		if munition then
			local st = munition
			local r, g, b = 0.4, 0.85, 0.4
			if st.count < 200 or st.ratio < 0.15 then r, g, b = 0.89, 0.29, 0.29
			elseif st.ratio < 0.5 or st.quiverSlots == 0 then r, g, b = 0.95, 0.8, 0.2 end
			Fuellen(munBogen, st.ratio, r, g, b, 1)
			zahl:SetText(Kurz(st.count))
			zahl:SetTextColor(r, g, b)
			k:Show()
			k.bild:SetTexture((st.main and GetItemIconFn and GetItemIconFn(st.main)) or BILD_MUNITION)
			k.bild:SetDesaturated(false)
			k:SetAlpha(1)
			local angebot = H() and H().Offer()
			if angebot then
				k.text:SetText("+" .. Kurz(angebot.amount))
				if angebot.worse then k.text:SetTextColor(0.6, 0.6, 0.6) else k.text:SetTextColor(0.4, 1, 0.4) end
			else
				k.text:SetText(Kurz(st.count))
				k.text:SetTextColor(r, g, b)
			end
			RandFarbe(k, not (st.count < 200 or st.ratio < 0.15))
			-- liquid (10 Dec 2026): the quiver fill in bronze, only below half
			Fluessig(k, "munition", (st.ratio < 0.5) and (1 - st.ratio) or 0, 1, false)
		else
			Weg(munBogen)
			zahl:SetText("")
			Fluessig(k, "munition", 0, 1, false)
			k:Hide()
		end

		-- aspect
		k = Jaeger.aspekt
		if KenntAspekt() then
			if aspekt then
				local c = ASPEKT_FARBE[aspekt.key] or ASPEKT_FARBE.hawk
				Voll(aspBogen, c[1], c[2], c[3], 0.8)
				k.bild:SetTexture(aspekt.icon or BILD_ASPEKT)
				k.bild:SetDesaturated(false)
				k:SetAlpha(1)
				RandFarbe(k, true)
			else
				local fehlt = Fehlt(false, true) and not ruhig
				Voll(aspBogen, 0.95, 0.2, 0.2, fehlt and puls or 0.6)
				local letzter = db.letzterAspekt
				local bild = letzter and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(letzter)
				k.bild:SetTexture((not Geheim(bild) and bild) or BILD_ASPEKT)
				k.bild:SetDesaturated(true)
				k:SetAlpha(1)
				RandFarbe(k, false)
			end
			k.text:SetText("")
			k:Show()
		else
			Weg(aspBogen)
			k:Hide()
		end

		-- pet
		k = Jaeger.tier
		if Kennt(RUF_TIER) then
			local da = UnitExists("pet")
			local lebt = da and not UnitIsDead("pet")
			if da and UnitIsDead("pet") then tierTot = true end
			if lebt then tierTot = false end
			if lebt then
				local hp, max = UnitHealth("pet"), UnitHealthMax("pet")
				if not Geheim(hp) and not Geheim(max) and max and max > 0 then tierGesundheit = hp / max end
				local zustand = H() and H().Pet() or "ok"
				local r, g, b = 0.4, 0.85, 0.4
				if zustand == "warn" then r, g, b = 0.95, 0.8, 0.2 elseif zustand == "missing" then r, g, b = 0.89, 0.29, 0.29 end
				Fuellen(tierBogen, tierGesundheit, r, g, b, 0.85)
				local bild = GetPetIcon and GetPetIcon()
				k.bild:SetTexture((not Geheim(bild) and bild) or BILD_TIER)
				k.bild:SetDesaturated(false)
				k:SetAlpha(1)
				if tierGesundheit < 1 then
					k.text:SetText(math.floor(tierGesundheit * 100 + 0.5) .. "%")
					k.text:SetTextColor(r, g, b)
				else
					k.text:SetText("")
				end
				RandFarbe(k, zustand ~= "missing")
				-- liquid (10 Dec 2026): the pet's health in red, only when it is hurt
				Fluessig(k, "tier", (tierGesundheit < 1) and (1 - tierGesundheit) or 0, 1, false)
			else
				Fluessig(k, "tier", 0, 1, false)
				local blinkt = kampf and not ruhig
				Voll(tierBogen, 0.95, 0.2, 0.2, blinkt and puls or 0.6)
				k.bild:SetTexture(BILD_TIER)
				k.bild:SetDesaturated(true)
				k:SetAlpha(1)
				k.text:SetText("")
				RandFarbe(k, false)
				if blinkt and db.warnung ~= false then
					zeilen[#zeilen + 1] = (da or tierTot) and "Dein Tier ist tot!" or "Kein Tier da!"
				end
			end
			k:Show()
		else
			Weg(tierBogen)
			k:Hide()
		end
		return zeilen
	end
end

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
	function Ring.Zeigen(an)
		for _, t in ipairs(punkte) do t:SetShown(an and true or false) end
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

	-- on the arc line, a few degrees past its end at 5 o'clock (-60 degrees)
	function Punkt.Setzen(r)
		local w = math.rad(-60 - math.deg(2 * math.asin(math.min(1, 7 / r))))
		p:ClearAllPoints()
		p:SetPoint("CENTER", f, "CENTER", math.cos(w) * r, math.sin(w) * r)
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
	text:SetPoint("TOP", p, "BOTTOM", 0, -3)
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
			local name = (not WAFFE[id] or HatWaffe(WAFFE[id])) and SpellName(id) or nil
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
			text:SetText("|cff40ff40" .. treffer .. "|r")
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
griff:SetSize(60, 24)
griff:SetPoint("CENTER")
if griff.SetBackdrop then
	griff:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
	griff:SetBackdropColor(0.9, 0.7, 0.2, 0.6)
end
local griffText = griff:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
griffText:SetPoint("CENTER")
griffText:SetText("ziehen")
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
	Ring.Layout(r)
	Punkt.Setzen(r)
	Reichweite.Setzen(r)
end

local function Zeichnen()
	if not db then return end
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
	local zeigeSiegel = istPaladin and (db.ziehen or rest > 0 or ImKampf())
	local auraFehlt = istPaladin and Fehlt(auraAktiv, db.kenntAura)
	local zeigeAura = istPaladin and (db.ziehen or auraAktiv or ImKampf() or auraFehlt)
	-- Blinken: weich zwischen schwach und voll
	local puls = 0.3 + 0.7 * math.abs(math.sin(GetTime() * 4))
	local segenLaeuft = segenEnde and segenEnde > GetTime()
	local steinLaeuft = steinEnde and steinEnde > GetTime()
	-- Nahkampfwaffe ohne Stein: Symbol immer zeigen, als Erinnerung vor dem Kampf
	local schneide = Schneide()
	-- Rahmen bleibt sichtbar: Essen, Sets und Werte-Buffs sind immer da
	Vorrat.Zeichnen()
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
	local segenFehlt = istPaladin and Fehlt(segenRest > 0, db.kenntSegen)
	local zeigeSegen = istPaladin and (db.ziehen or segenRest > 0 or ImKampf() or segenFehlt)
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

	-- Meldung in der Mitte, blinkt im selben Takt
	local zeilen = {}
	if auraFehlt then zeilen[#zeilen + 1] = "Keine Aura aktiv!" end
	if segenFehlt then zeilen[#zeilen + 1] = "Kein Segen auf dir!" end
	for _, z in ipairs(Extra.Zeichnen(puls)) do zeilen[#zeilen + 1] = z end
	for _, z in ipairs(Jaeger.Zeichnen(puls)) do zeilen[#zeilen + 1] = z end
	if #zeilen > 0 then
		warnText:SetText(table.concat(zeilen, "\n"))
		warnung:SetAlpha(puls)
		warnung:Show()
	else
		warnung:Hide()
	end
	if zeigeSegen or (istPaladin and db.letzterSegen) then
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
	if zeigeSiegel or (istPaladin and db.letztesSiegel) then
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
		else
			steinKnopf.bild:SetDesaturated(true)
			steinKnopf:SetAlpha(0.7)
			RandFarbe(steinKnopf, false)
			steinKnopf.text:SetText("")
		end
	else
		steinKnopf:Hide()
	end

	if zeigeAura or (istPaladin and db.letzteAura) then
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
		elseif Fehlt(auraAktiv, db.kenntAura) then t:SetVertexColor(0.95, 0.2, 0.2, A(0.3 + 0.7 * math.abs(math.sin(GetTime() * 4))))
		else t:SetVertexColor(0.85, 0.2, 0.2, A(0.6)) end
	end

	Ring.Zeigen(db.ziehen)
	-- icons switched off in the settings
	if ns.ArcSymboleAus then ns.ArcSymboleAus() end
	-- not wanted in combat or in dungeons: everything was worked out above
	-- (so the warning in the middle still comes), now the arcs go away
	if Versteckt() then f:Hide() end
end

local takt = 0
f:SetScript("OnUpdate", function(_, el)
	Extra.Aktionsleisten(el)
	takt = takt + el
	if takt < 0.05 then return end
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
	local liste = BuffsLesen()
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
	if auraAktiv then db.kenntAura = true end
	buffsGeprueft = true
	Vorrat.Buffs(liste)
	Extra.Buffs(liste)
	Jaeger.Buffs(liste)
	if segen and segen.ende and segen.ende > 0 then
		segenEnde = segen.ende
		db.kenntSegen = true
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
			extraDauer = true, extraBuff = true, steinEnchants = true, siegelDauern = true, minimapWinkel = true }
		C.arc = C.arc or {}
		if not C.arcV then
			-- first login after the change: start with the old shared settings
			for k, v in pairs(SquaredAwayDB.arc) do
				if not GEMEINSAM[k] and C.arc[k] == nil then C.arc[k] = ns.Kopie(v) end
			end
			-- the minimap button is one setting for the whole account now
			if SquaredAwayDB.minimapHidden == nil and SquaredAwayDB.arc.minimapAus then
				SquaredAwayDB.minimapHidden = true
			end
			C.arcV = 1
		end
		db = ns.Geteilt(SquaredAwayDB.arc, C.arc, GEMEINSAM)
		-- 0.20.1: learned food buffs could contain scroll buffs; forget them
		-- once, they are learned again at the next meal
		if (db.essenBuffsV or 1) < 2 then
			db.essenBuffs = nil
			db.essenBuffsV = 2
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
			db.kenntAura = true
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
					db.kenntSegen = true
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
		if not ImKampf() then Nachpruefen() end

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
	local function KlickKnopf(symbol, ziel, art, einheit, zweit)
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
		knoepfe[#knoepfe + 1] = { knopf = b, symbol = symbol, ziel = ziel, art = art, zweit = zweit }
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
	-- Verband: auf dich selbst
	KlickKnopf(Vorrat.verband, function()
		local id = Vorrat.VerbandZiel()
		if id then return id, nil, " auf dich (" .. (GetItemCountFn(id) or 0) .. " dabei)" end
	end, "item", "player")
	-- Paladin: Klick wirkt das zuletzt benutzte Siegel, die Aura, den Segen (auf dich)
	if istPaladin then
		KlickKnopf(siegelKnopf, function()
			if siegelSpell then db.letztesSiegel = siegelSpell end
			return db.letztesSiegel
		end, "spell", "player")
		KlickKnopf(auraKnopf, function()
			if auraSpell then db.letzteAura = auraSpell end
			return db.letzteAura
		end, "spell", "player")
		KlickKnopf(segenKnopf, function()
			if segenSpell then db.letzterSegen = segenSpell end
			return db.letzterSegen
		end, "spell", "player")
	end

	-- Ruhestein
	KlickKnopf(Vorrat.heim, function()
		if (GetItemCountFn(Vorrat.RUHESTEIN) or 0) > 0 then return Vorrat.RUHESTEIN, nil, " benutzen" end
	end, "item", "player")
	-- Waffe: bester Stein aus der Tasche auf die Haupthand
	KlickKnopf(steinKnopf, function()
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

	-- Elunes Licht, Schlachtruf: Klick wirkt die Fähigkeit
	for _, e in ipairs(Extra.Eintraege) do
		KlickKnopf(e.knopf, function()
			if e.spell then return e.spell end
		end, "spell", "player")
	end

	local function Aktualisieren()
		if InCombatLockdown() then return end
		if aus then
			for _, k in ipairs(knoepfe) do k.knopf:Hide() end
			return
		end
		local uiScale = UIParent:GetEffectiveScale()
		for _, k in ipairs(knoepfe) do
			local b, s = k.knopf, k.symbol
			if s:IsVisible() and s:GetCenter() then
				local x, y = s:GetCenter()
				local sc = s:GetEffectiveScale() / uiScale
				b:ClearAllPoints()
				b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * sc, y * sc)
				b:SetSize(s:GetWidth() * sc, s:GetHeight() * sc)
				local id, slot, zusatz = k.ziel()
				if k.art == "spell" then
					local name = id and SpellName(id)
					if name and not Geheim(name) then
						b:SetAttribute("spell1", name)
						b.itemName = name
						b.zusatz = " wirken"
					else
						b:SetAttribute("spell1", nil)
						b.itemName = nil
					end
				elseif id then
					b:SetAttribute("item1", "item:" .. id)
					b:SetAttribute("target-slot", slot)
					b.itemName = ItemName(id) or ("Gegenstand " .. id)
					b.zusatz = zusatz or ""
				else
					b:SetAttribute("item1", nil)
					b:SetAttribute("target-slot", nil)
					b.itemName = nil
				end
				if k.zweit then
					local zid = k.zweit()
					local zname = zid and SpellName(zid)
					if zname and not Geheim(zname) then
						b:SetAttribute("spell2", zname)
						b.zweitName = zname
					else
						b:SetAttribute("spell2", nil)
						b.zweitName = nil
					end
				end
				b:Show()
			else
				b:Hide()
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
		{ key = "heim", q = 2, nr = 5, label = L["Hearthstone"], frame = function() return Vorrat.heim end },
		{ key = "werte", q = 2, nr = 4, label = L["Stat buffs"], frame = function() return Vorrat.werte end },
		{ key = "set", q = 2, nr = 3, label = L["Armor kits"], frame = function() return Vorrat.set end },
		{ key = "essen", q = 2, nr = 2, label = L["Food"], frame = function() return Vorrat.essen end },
		{ key = "wasser", q = 2, nr = 2.5, label = L["Conjured water"], nurWasser = true, frame = function() return Vorrat.wasser end },
		{ key = "stein", q = 2, nr = 1, label = L["Weapon stone"], frame = function() return steinKnopf end },
	}
	for i, h in ipairs(Vorrat.heile) do
		tinsert(SYMBOLE, { key = h.key, q = 4, nr = 3 + i, label = L[h.label], heil = h, frame = function() return h.knopf end })
	end
	if istPaladin then
		tinsert(SYMBOLE, { key = "siegel", q = 1, nr = 1, label = L["Seal"], frame = function() return siegelKnopf end })
		tinsert(SYMBOLE, { key = "aura", q = 1, nr = 2, label = L["Aura"], frame = function() return auraKnopf end })
		tinsert(SYMBOLE, { key = "segen", q = 1, nr = 3, label = L["Blessing"], frame = function() return segenKnopf end })
	end
	if istJaeger then
		tinsert(SYMBOLE, { key = "munition", q = 1, nr = 1, label = L["Ammo"], frame = function() return Jaeger.munition end })
		tinsert(SYMBOLE, { key = "aspekt", q = 1, nr = 2, label = L["Aspect"], frame = function() return Jaeger.aspekt end })
		tinsert(SYMBOLE, { key = "tier", q = 1, nr = 3, label = L["Pet"], frame = function() return Jaeger.tier end })
	end
	for _, e in ipairs(Extra.Eintraege) do
		-- after the class icons in quadrant 1: Battle Shout, then Elune's Light
		tinsert(SYMBOLE, { key = e.key, extra = e, q = 1, nr = (e.key == "ruestung" or e.key == "intelligenz" or e.key == "schlachtruf" or e.key == "mdw" or e.key == "dornen") and 10 or 11, label = L[e.label],
			frame = function() return e.knopf end })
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
	-- switches in a full-width card below, laid out again every time the window opens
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
	local function Anordnen()
		local ys = { -50, -50 }
		local function Setzen(k, x0, top, breite)
			local y = top - 32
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
		local function Weg(k)
			k.frame:Hide()
			for _, t in ipairs(k.teile) do t.w:Hide() end
		end
		for _, k in ipairs(karten) do
			if k.spalte > 0 then
				if k.zeigen and not k.zeigen() then Weg(k)
				else ys[k.spalte] = Setzen(k, 10 + (k.spalte - 1) * SPALTE_B, ys[k.spalte], KARTE_B) end
			end
		end
		local y = math.min(ys[1], ys[2])
		for _, k in ipairs(karten) do
			if k.spalte == 0 then
				if k.zeigen and not k.zeigen() then Weg(k) else y = Setzen(k, 10, y, VOLL_B) end
			end
		end
		unten:ClearAllPoints()
		unten:SetPoint("TOPLEFT", fenster, "TOPLEFT", 0, y)
		fenster:SetHeight(-y + 46)
	end

	---------------- left column ----------------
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
	-- Move / Reset position / Reset icons in one row
	local knopfReihe = CreateFrame("Frame", nil, fenster)
	knopfReihe:SetSize(INNEN, 30)
	local zieh = Knopf(knopfReihe, L["Move"], 112)
	zieh:SetPoint("TOPLEFT", 0, -4)
	local function ZiehText() zieh.text:SetText(db and db.ziehen and L["Lock"] or L["Move"]) end
	Tipp(zieh, L["Move"] .. " / " .. L["Lock"], L["Move: drag the arcs with the mouse, the alignment ring shows. Click again (Lock) when you are done."])
	zieh:SetScript("OnClick", function()
		db.ziehen = not db.ziehen
		if db.ziehen then griff:Show() else griff:Hide() end
		ZiehText()
	end)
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
	-- the hunter uses the minimap button from Core.lua (arrow or rifle icon)
	KSchalter(kHinweis, L["Minimap button"],
		function()
			if istJaeger and ns.Hunter then return not ns.Hunter.MinimapHidden() end
			return not (SquaredAwayDB and SquaredAwayDB.minimapHidden)
		end,
		function(an)
			if istJaeger and ns.Hunter then ns.Hunter.SetMinimapHidden(not an); return end
			SquaredAwayDB.minimapHidden = (not an) or nil; if ns.ArcMinimap then ns.ArcMinimap() end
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
		Zeile(kJaeger, Regler(fenster, L["Ammo to carry"], 0, 0, 250, 0, 10, 1,
			function() return H.AmmoStacks() end,
			function(v) H.SetAmmoStacks(v) end,
			function(v) return v == 0 and L["fill the quiver"] or L["%d stacks"]:format(v) end, L["How much ammo a click on the ammo icon buys at a vendor: 0 fills the quiver, otherwise this many stacks."]), 48)
	end

	---------------- full width: icons ----------------
	-- built when the window opens the first time, because only then we know whether you
	-- have Battle Shout or Elune's Light
	local kSymbole = Karte(L["Icons"], 0)
	local symFeld = CreateFrame("Frame", nil, fenster)
	symFeld:SetSize(VOLL_B - 2 * RAND, 10)
	Zeile(kSymbole, symFeld, 10)
	local gebaut = false
	local function SymbolSchalterBauen()
		if gebaut then return end
		gebaut = true
		-- Laid out like the arc (Andreas, 3 Dec 2026): left column = quadrant 2
		-- above quadrant 1, right column = quadrant 3 above quadrant 4. Inside a
		-- quadrant slot 1 is at the bottom, as on the arc (hunter: ammo bottom left).
		local quad = { {}, {}, {}, {} }
		for _, sy in ipairs(SYMBOLE) do
			if (not sy.extra or sy.extra.spell) and not (sy.heil and not Vorrat.HeilID(sy.heil))
				and not (sy.nurMana and not Vorrat.mitMana)
				and not (sy.nurWind and not Vorrat.mitWind)
				and not (sy.nurWasser and not Vorrat.WasserKennt()) then
				tinsert(quad[sy.q], sy)
			end
		end
		for _, l in ipairs(quad) do
			table.sort(l, function(x, y) return x.nr < y.nr end)
		end
		local oben = math.max(#quad[2], #quad[3])
		local untenZ = math.max(#quad[1], #quad[4])
		local LUECKE = (oben > 0 and untenZ > 0) and 14 or 0
		local HALB = math.floor((VOLL_B - 2 * RAND) / 2)
		-- what each icon does, shown in the switch tooltip
		local SYMBOL_TIPP = {
			mana = L["Mana potion: always shown for classes with mana, grey without one. A click drinks it."],
			wind = L["Windstone (Skyborne): restores health and mana. Shown when you carry a windstone and are on Zephras Isle, the only place it works; otherwise this switch stays off. While its cooldown runs, wind blows over the icon and calms down. A click uses it."],
			trank = L["Healing potion: always shown, grey with a red border when you have none. A click drinks it."],
			verband = L["Bandage: shown when you have the profession First Aid, grey with a red border when you have none you can use. A click puts it on you. Without First Aid this switch stays off."],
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
			wasser = L["Conjured water: how much you carry, red border below 5. Left-click drinks it, right-click conjures new water. Shows once you know Conjure Water."],
			leyline = L["Read Ley Line: arc while the regeneration runs, then the cooldown. A click casts it (not in combat)."],
		}
		local function Bauen(sy, spalte, zeile, versatz)
			local tipp = SYMBOL_TIPP[sy.key]
				or (sy.heil and (sy.heil.hot and L["Healing spell over time, with the time left on you. A click casts the highest rank on you."]
					or L["Healing spell. A click casts the highest rank on you."]))
				or (sy.extra and L["Race ability with its cooldown. A click uses it."]) or nil
			tipp = (tipp and (tipp .. "\n\n") or "") .. L["Shows or hides this icon on the arc."]
			local b = Schalter(symFeld, sy.label, spalte * HALB + (spalte == 1 and 12 or 0), -zeile * 26 - versatz,
				function()
					if sy.key == "verband" and not Vorrat.MitErsteHilfe() then return false end
					if sy.key == "wind" and not Vorrat.WindDa() then return false end
					return not (db and db.symbolAus and db.symbolAus[sy.key])
				end,
				function(an)
					db.symbolAus = db.symbolAus or {}
					db.symbolAus[sy.key] = (not an) or nil
					-- quadrant 4 closes up: lay out again
					if sy.q == 4 and Layout then Layout() end
				end, tipp)
			b:SetWidth(HALB - 16)
			-- bandage (10 Dec 2026): only with the profession First Aid. Without it the
			-- switch shows off, greyed, and a click says why (WoW only says "cannot use")
			-- windstone (10 Dec 2026): the same, only on Zephras Isle
			local bedingung = (sy.key == "verband" and Vorrat.MitErsteHilfe)
				or (sy.key == "wind" and Vorrat.WindDa) or nil
			if bedingung then
				local meldung = sy.key == "verband"
					and L["Bandages need the profession First Aid. Learn it from a First Aid trainer first."]
					or L["The windstone icon needs a windstone in your bags, and it only works on Zephras Isle. There you can switch it on."]
				local basisKlick, basisAuf = b:GetScript("OnClick"), b.Auffrischen
				function b:Auffrischen()
					basisAuf(self)
					self:SetAlpha(bedingung() and 1 or 0.45)
				end
				b:SetScript("OnClick", function(self, ...)
					if not bedingung() then
						Print(meldung)
						self:Auffrischen()
						return
					end
					basisKlick(self, ...)
				end)
			end
		end
		for i, sy in ipairs(quad[2]) do Bauen(sy, 0, oben - i, 0) end
		for i, sy in ipairs(quad[3]) do Bauen(sy, 1, oben - i, 0) end
		for i, sy in ipairs(quad[1]) do Bauen(sy, 0, oben + untenZ - i, LUECKE) end
		for i, sy in ipairs(quad[4]) do Bauen(sy, 1, oben + untenZ - i, LUECKE) end
		-- a cross in the slider blue splits the list into the four quadrants:
		-- horizontal = 9 to 3 o'clock, vertical = 12 to 6 o'clock
		local hoehe = (oben + untenZ) * 26 + LUECKE
		if LUECKE > 0 then
			local quer = symFeld:CreateTexture(nil, "ARTWORK")
			quer:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
			quer:SetHeight(1)
			quer:SetPoint("TOPLEFT", 0, -oben * 26 - 5)
			quer:SetPoint("TOPRIGHT", 0, -oben * 26 - 5)
		end
		local laengs = symFeld:CreateTexture(nil, "ARTWORK")
		laengs:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
		laengs:SetWidth(1)
		laengs:SetPoint("TOPLEFT", HALB, 2)
		laengs:SetHeight(hoehe)
		local hinweis = symFeld:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		hinweis:SetPoint("TOPLEFT", 0, -hoehe - 8)
		hinweis:SetText(L["Move a single icon: Shift + drag it."])
		symFeld:SetHeight(hoehe + 24)
		kSymbole.teile[1].h = hoehe + 24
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
		if ns.ToggleShopping then ns.ToggleShopping() end
	end)

	fenster:SetScript("OnShow", function()
		SymbolSchalterBauen()
		Anordnen()
		for _, e in ipairs(elemente) do e:Auffrischen() end
		ZiehText()
	end)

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
		mm:SetShown(not SquaredAwayDB.minimapHidden)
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
				elseif e.spell then
					Add(L["%s: the arc counts down while it runs, then a grey arc counts up the cooldown."]:format(L[e.label]))
				end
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
