-- Squared Away: ArcBasis.lua, the shared tools of the arcs (split from Arc.lua, 0.4.4).
-- Drawing arcs, icons (Symbol), borders, the liquid helper, slot places, little helpers.
-- Moved unchanged from Arc.lua; only the export table at the end is new.
-- Settings (db), Layout and buffsGeprueft are set from Arc.lua through the setters below,
-- because they change after loading (db only exists after login).
-- License: GPL-3.0-or-later

local ADDON, ns = ...

local istJaeger = select(2, UnitClass("player")) == "HUNTER"

local PUNKTE = 48
local START_WINKEL = 240 -- 7 Uhr
local BOGEN_WINKEL = 300 -- bis 5 Uhr

local db

-- Siegel, Aura und Segen nur beim Paladin
local istPaladin = select(2, UnitClass("player")) == "PALADIN"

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

---------------------------------------------------------------------------
-- Less work for the computer (27 Dec 2026, Andreas: 5 % CPU). Three tools:
--   Sparsam(t, text): a texture (or text = true: a text) only passes a colour, picture or word on when it is new
--   Merken(fn, sec): keeps the answer of a search (bags, item list) until something changes
--     (Neu: bags, gear, spells, level, fight, zone) or it is sec seconds old
--   Arc.Tempo(): how soon Arc.lua draws again: usually 5 times a second, 20 times while
--     something flashes or right after a cast (the numbers and arcs need no more)
---------------------------------------------------------------------------
local function Sparsam(t, text)
	local setVC, setTex, setGrau, zeigen, weg = t.SetVertexColor, t.SetTexture, t.SetDesaturated, t.Show, t.Hide
	local setText, setTC = t.SetText, t.SetTextColor
	if not text then
		local r, g, b, a
		t.SetVertexColor = function(self, nr, ng, nb, na)
			na = na or 1
			if nr == r and ng == g and nb == b and na == a then return end
			r, g, b, a = nr, ng, nb, na
			setVC(self, nr, ng, nb, na)
		end
		local bild, grau
		t.SetTexture = function(self, neu, ...)
			if Geheim(neu) then bild = nil; return setTex(self, neu, ...) end
			if neu ~= nil and neu == bild then return end
			bild = neu
			return setTex(self, neu, ...)
		end
		t.SetDesaturated = function(self, neu)
			if Geheim(neu) then grau = nil; return setGrau(self, neu) end
			neu = neu and true or false
			if neu == grau then return end
			grau = neu
			setGrau(self, neu)
		end
		local da
		t.Show = function(self) if da ~= true then da = true; zeigen(self) end end
		t.Hide = function(self) if da ~= false then da = false; weg(self) end end
	else
		local wort, r, g, b, a
		t.SetText = function(self, neu)
			if Geheim(neu) then wort = nil; return setText(self, neu) end
			if neu ~= nil and neu == wort then return end
			wort = neu
			setText(self, neu)
		end
		t.SetTextColor = function(self, nr, ng, nb, na)
			na = na or 1
			if nr == r and ng == g and nb == b and na == a then return end
			r, g, b, a = nr, ng, nb, na
			setTC(self, nr, ng, nb, na)
		end
	end
	return t
end

local stand = 0
local function Neu() stand = stand + 1 end
local function Merken(fn, sek)
	local alt = {}
	return function(a)
		local k = a == nil and "" or a
		local e, jetzt = alt[k], GetTime()
		if e and e.stand == stand and jetzt - e.um < sek then return e[1], e[2], e[3] end
		e = e or {}
		e.stand = stand
		e[1], e[2], e[3] = fn(a)
		e.um = jetzt
		alt[k] = e
		return e[1], e[2], e[3]
	end
end
do
	local h = CreateFrame("Frame")
	for _, n in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "SPELLS_CHANGED",
		"SKILL_LINES_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD",
		"ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA" }) do pcall(h.RegisterEvent, h, n) end
	pcall(h.RegisterUnitEvent, h, "UNIT_INVENTORY_CHANGED", "player")
	h:SetScript("OnEvent", Neu)
end

local tempo = { blinkt = false, zuegig = false, sofort = false }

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

-- Buffs lesen, nur wenn das Spiel es erlaubt; sonst nil ("weiß nicht")
local function BuffsHolen()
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
			instanz = not Geheim(a.auraInstanceID) and a.auraInstanceID or nil, index = i,
			anzahl = not Geheim(a.applications) and a.applications or nil }
	end
	return liste
end

-- the list is kept for up to a second; frisch = read it again now (after UNIT_AURA)
local buffListe, buffUm
local function BuffsLesen(frisch)
	if not frisch and buffUm and GetTime() - buffUm < 1 and not ImKampf() then return buffListe end
	buffListe, buffUm = BuffsHolen(), GetTime()
	return buffListe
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
		punkte[i] = Sparsam(t)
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
	Sparsam(k.bild)
	local setAlpha, deck = k.SetAlpha, nil
	k.SetAlpha = function(self, a)
		if a == deck then return end
		deck = a
		setAlpha(self, a)
	end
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
	Sparsam(k.text, true)
	local setText = k.text.SetText
	local wort, ohne
	k.text.SetText = function(self, t)
		if not Geheim(t) then
			if t ~= nil and t == wort and ohne == self.ohneStreifen then return end
			wort, ohne = t, self.ohneStreifen
		else wort = nil end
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
	gut = gut or false
	if k.duennRand and k.randGut == gut then return end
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
	-- gut == "unklar": not known (secret in combat): no border instead of a wrong one
	local c = gut and RAND_GRUEN or RAND_ROT
	k.randGut = gut
	for _, t in ipairs(k.duennRand) do t:SetVertexColor(c[1], c[2], c[3], gut == "unklar" and 0 or 1) end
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
	-- a short time left: draw a bit more often, so the level moves smoothly
	if rest and rest > 0 and (leeren and (dauer or 60) or math.max(dauer or 0, rest)) <= 45 then tempo.zuegig = true end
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
	"hlicht", "lblitz", "pheil", "pblitz", "erneuerung", "welle", "kwelle", "ruestung", "intelligenz", "wasser", "brot",
	"seele", "ifeuer", "willen", "dhaut", "daemon", "wzauber", "wzauber1", "wzauber2", "wzauber3", "wzauber4", "schild", "mwschild",
	"terde", "tfeuer", "twasser", "tluft" }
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

-- "siegel", "aura", "urteil" oder nil
local function Art(name)
	if type(name) ~= "string" or Geheim(name) then return nil end
	local l = name:lower()
	if l:find("siegel", 1, true) or l:find("seal", 1, true) then return "siegel" end
	if l:find("richturteil", 1, true) or l:find("judgement", 1, true) then return "urteil" end
	if l:find("segen", 1, true) or l:find("blessing", 1, true) then return "segen" end
	if l:find("aura", 1, true) then return "aura" end
end

---------------------------------------------------------------------------
-- For the other Arc files: one table with every shared tool
---------------------------------------------------------------------------
local Arc = {}
ns.Arc = Arc
Arc.istJaeger = istJaeger
Arc.istPaladin = istPaladin
Arc.PUNKTE = PUNKTE
Arc.START_WINKEL = START_WINKEL
Arc.BOGEN_WINKEL = BOGEN_WINKEL
Arc.Print = Print
Arc.Test = Test
Arc.Geheim = Geheim
-- metres or yards (20 Dec 2026): your choice here, otherwise what you chose in Fieldkit or Where to Train?
function ns.Meter()
	local u = SquaredAwayDB and SquaredAwayDB.units
	if not u and type(FieldkitDB) == "table" and type(FieldkitDB.settings) == "table" then u = FieldkitDB.settings.units end
	if not u and type(WhereToTrainDB) == "table" and type(WhereToTrainDB.settings) == "table" then u = WhereToTrainDB.settings.units end
	return u == "m"
end
Arc.A = A
Arc.ImKampf = ImKampf
Arc.InInstanz = InInstanz
Arc.Versteckt = Versteckt
Arc.SpellName = SpellName
Arc.GetItemInfoInstantFn = GetItemInfoInstantFn
Arc.GetItemCountFn = GetItemCountFn
Arc.GetItemIconFn = GetItemIconFn
Arc.GetItemSpellFn = GetItemSpellFn
Arc.ItemName = ItemName
Arc.BuffsLesen = BuffsLesen
Arc.Sparsam = Sparsam
Arc.Merken = Merken
Arc.Neu = Neu
Arc.tempo = tempo
function Arc.Tempo()
	if tempo.blinkt or tempo.sofort or (db and db.ziehen) or ns.ArcVerschieben then return 0.05 end
	return tempo.zuegig and 0.1 or 0.2
end
Arc.f = f
Arc.alleBoegen = alleBoegen
Arc.T = T
Arc.Dauer = Dauer
Arc.Bogen = Bogen
Arc.BogenSetzen = BogenSetzen
Arc.zahl = zahl
Arc.warnung = warnung
Arc.warnText = warnText
Arc.Fehlt = Fehlt
Arc.Symbol = Symbol
Arc.RandFarbe = RandFarbe
Arc.Fluessig = Fluessig
Arc.ZauberTooltip = ZauberTooltip

-- Highest rank you know of a spell (17 Dec 2026, Andreas: Lesser Heal stayed on rank 1).
-- Read from the spellbook, because the client may answer a plain name with rank 1.
-- Returns id, rank; rank is nil when the book gives none (then cast by name as before).
do
	local buch, gelesen = {}, nil
	-- the book only changes with SPELLS_CHANGED; some ranks come late, so for half a minute
	-- after it every 3 s, later once a minute
	local oftBis = 0
	local horch = CreateFrame("Frame")
	for _, n in ipairs({ "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD", "LEARNED_SPELL_IN_TAB", "PLAYER_LEVEL_UP" }) do pcall(horch.RegisterEvent, horch, n) end
	horch:SetScript("OnEvent", function() oftBis = GetTime() + 30 end)
	-- 18 Dec 2026 (Andreas): in the German client rank 1 of Smite has another name ("Heilige
	-- Pein", from rank 2 on "Göttliche Pein"), so the name alone does not find the higher rank
	local GRUPPE = {}
	for _, id in ipairs({ 585, 591, 598, 984, 1004, 6060, 10933, 10934 }) do GRUPPE[id] = "smite" end
	local function RangVon(id)
		local fn = (C_Spell and C_Spell.GetSpellSubtext) or GetSpellSubtext
		if not fn then return 0 end
		local ok, sub = pcall(fn, id)
		if not ok or Geheim(sub) or type(sub) ~= "string" then return 0 end
		return tonumber(sub:match("(%d+)")) or 0
	end
	local function Lesen()
		local SB = C_SpellBook
		if not (SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo and SB.GetSpellBookItemInfo) then return end
		local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
		local neu = {}
		for l = 1, SB.GetNumSpellBookSkillLines() do
			local z = SB.GetSpellBookSkillLineInfo(l)
			if z and not z.offSpecID and z.itemIndexOffset and z.numSpellBookItems then
				for i = z.itemIndexOffset + 1, z.itemIndexOffset + z.numSpellBookItems do
					local ok, it = pcall(SB.GetSpellBookItemInfo, i, bank)
					local id = ok and type(it) == "table" and it.spellID
					if id and not Geheim(id) and not it.isPassive
						and ((IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id))) then
						local name, rang = GRUPPE[id] or SpellName(id), RangVon(id)
						if name and not Geheim(name) and rang > 0 and (not neu[name] or rang > neu[name].rang) then
							neu[name] = { id = id, rang = rang }
						end
					end
				end
			end
		end
		buch = neu
	end
	function Arc.HoechsterRang(id)
		if not id then return end
		if not InCombatLockdown() and (not gelesen or GetTime() - gelesen > (GetTime() < oftBis and 3 or 60)) then
			gelesen = GetTime()
			pcall(Lesen)
		end
		local name = GRUPPE[id] or SpellName(id)
		local b = name and not Geheim(name) and buch[name]
		if b then return b.id, b.rang end
		return id
	end
end
Arc.RestText = RestText
Arc.RingRadius = RingRadius
Arc.Platz = Platz
Arc.SYMBOL_KEYS = SYMBOL_KEYS
Arc.SymboleZurueck = SymboleZurueck
Arc.SymbolPlatz = SymbolPlatz
Arc.Art = Art
-- state that changes after loading
-- every Arc file registers once and gets db and Layout whenever they change
local hoerer = {}
local function Weitergeben() for _, fn in ipairs(hoerer) do fn(db, Layout) end end
function Arc.Teilen(fn) hoerer[#hoerer + 1] = fn; fn(db, Layout) end
function Arc.SetzeDB(neu) db = neu; Weitergeben() end
function Arc.SetzeLayout(fn) Layout = fn; Weitergeben() end
function Arc.BuffsGeprueft(ja) buffsGeprueft = ja end
