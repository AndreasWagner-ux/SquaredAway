-- Squared Away: ArcTotem.lua, quadrant 3 of the arcs: the shaman's totems (Andreas, 20 Dec 2026).
-- One icon per element, from 3 o'clock up in the order you learn them: earth, fire, water, air.
--   standing = coloured, green border, time left; drains at the very end like a buff
--   none     = grey, no red border and no warning (totems do not stand all the time)
--   click    = sets up the totem of this element you used last
--   right-click = menu with every totem of this element you know (Arc.lua, 21 Dec 2026)
-- The game hides totem data in combat (secret values). There the time counts from your own
-- cast; how long each totem really lasts is remembered whenever the game shows it.
-- License: GPL-3.0-or-later

local ADDON, ns = ...
if select(2, UnitClass("player")) ~= "SHAMAN" then return end
local Arc = ns.Arc
local Geheim, ImKampf, SpellName, T, Symbol, RandFarbe = Arc.Geheim, Arc.ImKampf, Arc.SpellName, Arc.T, Arc.Symbol, Arc.RandFarbe
local Fluessig, ZauberTooltip, SymbolPlatz = Arc.Fluessig, Arc.ZauberTooltip, Arc.SymbolPlatz
local db, Layout
Arc.Teilen(function(neuDB, neuLayout) db, Layout = neuDB, neuLayout end)

local Totem = {}
Arc.Totem = Totem

-- slot = number of the element in GetTotemInfo. ids: rank 1 of every totem, first one = the
-- click before you have used any. Other ranks are found by their name.
local LISTE = {
	{ key = "terde", slot = 2, nr = 1, label = "Earth totem", farbe = { 0.75, 0.55, 0.3 },
		bild = "Interface\\Icons\\Spell_Nature_StoneSkinTotem",
		ids = { 8071, 8075, 2484, 5730, 8143 } },  -- Stoneskin, Strength of Earth, Earthbind, Stoneclaw, Tremor
	{ key = "tfeuer", slot = 1, nr = 2, label = "Fire totem", farbe = { 1, 0.45, 0.15 },
		bild = "Interface\\Icons\\Spell_Fire_SearingTotem",
		ids = { 3599, 8190, 8227, 8181 } },        -- Searing, Magma, Flametongue, Frost Resistance
	{ key = "twasser", slot = 3, nr = 3, label = "Water totem", farbe = { 0.3, 0.6, 1 },
		bild = "Interface\\Icons\\INV_Spear_04",
		ids = { 5394, 5675, 8166, 8170, 8184, 16190 } }, -- Healing Stream, Mana Spring, Poison and Disease Cleansing, Fire Resistance, Mana Tide
	{ key = "tluft", slot = 4, nr = 4, label = "Air totem", farbe = { 0.8, 0.9, 0.95 },
		bild = "Interface\\Icons\\Spell_Nature_Windfury",
		ids = { 8512, 8835, 8177, 10595, 15107, 6495 } }, -- Windfury, Grace of Air, Grounding, Nature Resistance, Windwall, Sentry
}
Totem.liste = LISTE
-- first guess of the length until the game has shown it once (ForeverDB, 20 Dec 2026: Stoneskin
-- 5 min, the short ones below; Grounding and Mana Tide from Classic, not checked)
local DAUER = { [3599] = 30, [2484] = 45, [5730] = 15, [8190] = 20, [8177] = 45, [16190] = 12 }
local STANDARD = 300
local RUECKRUF = 36936 -- Totemic Recall: all totems go

local function Kennt(id)
	return ((IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id))) and true or false
end

-- name -> { element, first ID }, in the client language (some names come late after login)
local namen, offen = {}, true
local function NamenLaden()
	if not offen then return end
	offen = false
	for _, e in ipairs(LISTE) do
		for _, id in ipairs(e.ids) do
			local n = SpellName(id)
			if type(n) == "string" and not Geheim(n) and n ~= "" then namen[n] = { e, id } else offen = true end
		end
	end
end
-- element and rank 1 of a totem spell; nil = no totem (or one we do not know yet)
local function Finden(spellID)
	if not spellID or Geheim(spellID) then return end
	NamenLaden()
	for _, e in ipairs(LISTE) do
		for _, id in ipairs(e.ids) do if id == spellID then return e, id end end
	end
	local n = SpellName(spellID)
	local t = type(n) == "string" and not Geheim(n) and namen[n]
	if t then return t[1], t[2] end
	-- a totem that is not in the list: the game told its element before
	local slot = db and db.totemPlatz and db.totemPlatz[spellID]
	for _, e in ipairs(LISTE) do if e.slot == slot then return e, spellID end end
end

-- is there a totem of this element in the spellbook?
local function Lernen()
	local neu = false
	for _, e in ipairs(LISTE) do
		local erster
		for _, id in ipairs(e.ids) do if Kennt(id) then erster = id break end end
		if not erster and db and db.totemPlatz then
			for id, slot in pairs(db.totemPlatz) do if slot == e.slot and Kennt(id) then erster = id break end end
		end
		-- a higher rank may replace rank 1 in the book: what you used once counts too
		local z = db and db.letztesTotem and db.letztesTotem[e.key]
		if z and not erster and Kennt(Arc.HoechsterRang(z)) then erster = z end
		if (erster ~= nil) ~= (e.erster ~= nil) then neu = true end
		e.erster = erster
	end
	return neu
end
function Totem.Kann(key)
	for _, e in ipairs(LISTE) do if e.key == key then return e.erster ~= nil end end
	return false
end
-- what a click sets up
local function Ziel(e)
	local z = db and db.letztesTotem and db.letztesTotem[e.key]
	if z and (Kennt(z) or Kennt((Arc.HoechsterRang(z)))) then return z end
	return e.erster
end
Totem.Ziel = Ziel

-- right-click menu (Andreas, 21 Dec 2026): every totem of this element you know, rank 1 each
-- (the click buttons cast the best rank)
function Totem.Auswahl(e)
	local out, da = {}, {}
	local function Dazu(id)
		if id and not da[id] and (Kennt(id) or Kennt((Arc.HoechsterRang(id)))) then
			da[id] = true
			out[#out + 1] = id
		end
	end
	for _, id in ipairs(e.ids) do Dazu(id) end
	for id, slot in pairs(db and db.totemPlatz or {}) do if slot == e.slot then Dazu(id) end end
	return out
end

local function Uhr(rest)
	rest = math.ceil(rest)
	if rest >= 60 then return ("%d:%02d"):format(math.floor(rest / 60), rest % 60) end
	return rest .. "s"
end

for _, e in ipairs(LISTE) do
	e.knopf = Symbol("SquaredAwayArc_" .. e.key, e.key .. "X", e.key .. "Y", function()
		local id = e.ende and e.spell or Ziel(e)
		local name = id and SpellName(id)
		ZauberTooltip(id and (Arc.HoechsterRang(id)), name, name or T(e.label))
		if e.ende and e.ende > GetTime() then
			GameTooltip:AddLine(T("Standing, time left: ") .. Uhr(e.ende - GetTime()), 0.4, 0.85, 0.4)
			if e.geschaetzt then GameTooltip:AddLine(T("Counted from your cast: in combat the game does not say whether the totem was destroyed."), 0.6, 0.6, 0.6, true) end
		else
			GameTooltip:AddLine(T("No totem of this element is standing."), 0.7, 0.7, 0.7)
		end
	end)
	e.knopf:Hide()
end

-- In reach? (Andreas, 20 Dec 2026): the gap at the bottom of the outer arc closes with a coloured
-- piece. Green = a totem that does something for you reaches you, yellow = you are close to the
-- edge, red = it stands, but you are too far away. No piece: none is standing, or the game does
-- not say. The distance counts from where you set the totem up; in dungeons there is no position,
-- there only the totem's buff helps (not in combat).
-- Tried before and dropped: a glowing ring, a circle at the feet (the camera tilt is unknown).
local FUER_DICH = { [8071] = true, [8075] = true, [8143] = true, [8227] = true, [8181] = true, [5394] = true,
	[5675] = true, [8166] = true, [8170] = true, [8184] = true, [16190] = true, [8512] = true, [8835] = true,
	[8177] = true, [10595] = true, [15107] = true }
local WEITE = 30 -- yards (ForeverDB: Stoneskin and Healing Stream, 20 in Classic)
local KNAPP = 24 -- from here on yellow
local VERSETZEN = 437009 -- Totemic Projection: the totems stand somewhere else afterwards
local FARBEN = { gruen = { 0.2, 0.9, 0.3 }, gelb = { 1, 0.82, 0.1 }, rot = { 0.95, 0.2, 0.15 } }

-- where you stand: continent, x, y in yards; nil = the game does not say
local function Ort()
	if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition and C_Map.GetWorldPosFromMapPos) then return end
	local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
	if not ok or Geheim(map) or type(map) ~= "number" then return end
	local ok2, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
	if not ok2 or Geheim(pos) or not pos then return end
	local ok3, cont, w = pcall(C_Map.GetWorldPosFromMapPos, map, pos)
	if not ok3 or Geheim(cont) or Geheim(w) or not w then return end
	local x, y = w.x, w.y
	if Geheim(x) or Geheim(y) or type(x) ~= "number" or type(y) ~= "number" then return end
	return cont, x, y
end

-- "gruen", "gelb", "rot" or nil; with several totems the one nearest to you counts
local function Naehe()
	local cont, x, y = Ort()
	local buffs, gemessen, perBuff
	for _, e in ipairs(LISTE) do
		if e.ende and e.ende > GetTime() and e.spell then
			local _, erste = Finden(e.spell)
			if FUER_DICH[erste] then
				if e.ort and cont == e.ort[1] then
					local d = math.sqrt((x - e.ort[2]) ^ 2 + (y - e.ort[3]) ^ 2)
					if not gemessen or d < gemessen then gemessen = d end
				elseif not ImKampf() then
					buffs = buffs or Arc.BuffsLesen() or {}
					local ok, bild = pcall(C_Spell.GetSpellTexture, e.spell)
					for _, a in ipairs(buffs) do if ok and bild and a.icon == bild then perBuff = true end end
				end
			end
		end
	end
	if perBuff and gemessen and gemessen > WEITE then gemessen = nil end -- another one still reaches you
	Totem.abstand = gemessen -- nil: in reach, but the game says no distance
	local kuerzeste = gemessen or perBuff and 0
	if not kuerzeste then return end
	-- a yard of play, so it does not flicker at the edges
	if kuerzeste > WEITE + (Totem.naehe ~= "rot" and 1 or 0) then return "rot" end
	if kuerzeste > KNAPP + (Totem.naehe == "gruen" and 1 or 0) then return "gelb" end
	return "gruen"
end

-- the piece that closes the outer arc at the bottom, up to the blue dot
local STUECKE = 16
local schluss = {}
for i = 1, STUECKE do
	local t = Arc.f:CreateTexture(nil, "ARTWORK")
	t:SetTexture("Interface\\Buttons\\WHITE8x8")
	schluss[i] = Arc.Sparsam(t)
	t:Hide()
end
Totem.schluss = schluss
-- how far away, at 6 o'clock in the middle of the piece
local weite = Arc.f:CreateFontString(nil, "OVERLAY")
weite:SetFont(STANDARD_TEXT_FONT, 18, "THICKOUTLINE")
weite:SetShadowColor(0, 0, 0, 1)
weite:SetShadowOffset(1, -1)
Totem.weite = weite
local radius, mitZahl
local function SchlussLegen()
	local r = radius
	if not r then return end
	-- the last pieces of the arc reach half their length into the gap; on the right the dot
	-- follows, on the left the same space stays free, so both sides look alike (Andreas)
	local halb = Arc.BOGEN_WINKEL / Arc.PUNKTE / 2
	local frei = halb + math.deg(11 / r)
	local von, bis = Arc.START_WINKEL + frei, Arc.START_WINKEL + 360 - Arc.BOGEN_WINKEL - frei
	local platz = mitZahl and math.deg(32 / r) or 0 -- room for the number
	local n = STUECKE / 2
	for i, t in ipairs(schluss) do
		local a, b, j = von, 270 - platz, i
		if i > n then a, b, j = 270 + platz, bis, i - n end
		local w = math.rad(a + (b - a) * (j - 0.5) / n)
		t:SetSize(2 * math.pi * r * ((b - a) / 360) / n + 1, 4)
		t:ClearAllPoints()
		t:SetPoint("CENTER", Arc.f, "CENTER", math.cos(w) * r, math.sin(w) * r)
		if t.SetRotation then pcall(t.SetRotation, t, w + math.pi / 2) end
	end
	weite:ClearAllPoints()
	weite:SetPoint("CENTER", Arc.f, "CENTER", 0, -r)
end
local staerke, farbe, schau = 0, nil, 0
local function SchlussZeichnen()
	if GetTime() - schau >= 0.2 then
		schau = GetTime()
		Totem.naehe = Naehe()
		local d = Totem.abstand
		if d then weite:SetText(ns.Meter() and (math.floor(d * 0.9144 + 0.5) .. " m") or (math.floor(d + 0.5) .. " yd"))
		elseif Totem.naehe then weite:SetText("") end
		if Totem.naehe and (d ~= nil) ~= mitZahl then mitZahl = d ~= nil; SchlussLegen() end
	end
	local n = not db.totemSchlussAus and Totem.naehe or nil
	if n then farbe = FARBEN[n] end
	staerke = math.max(0, math.min(1, staerke + (n and 0.15 or -0.15)))
	if staerke > 0 and staerke < 1 then Arc.tempo.blinkt = true end -- fading in or out
	for _, t in ipairs(schluss) do
		if staerke > 0 then
			t:Show()
			t:SetVertexColor(farbe[1], farbe[2], farbe[3], Arc.A(0.9 * staerke))
		else
			t:Hide()
		end
	end
	if staerke > 0 then
		weite:Show()
		weite:SetTextColor(farbe[1], farbe[2], farbe[3], Arc.A(staerke))
	else
		weite:Hide()
	end
end

function Totem.Layout(r)
	radius = r
	SchlussLegen()
	for _, e in ipairs(LISTE) do SymbolPlatz(e.knopf, e.key, 3, e.nr, r) end
end

local function Weg(e) e.ende, e.spell, e.geschaetzt, e.icon, e.ort = nil, nil, nil, nil, nil end

-- you cast something: a totem? (works in combat, the game tells your own casts)
function Totem.Zauber(spellID)
	if not db or Geheim(spellID) or not spellID then return end
	if spellID == RUECKRUF then
		for _, e in ipairs(LISTE) do Weg(e) end
		Totem.gewirktUm = GetTime()
		return
	end
	if spellID == VERSETZEN then
		for _, e in ipairs(LISTE) do e.ort = nil end
		db.totemOrt = nil
		return
	end
	local e, erste = Finden(spellID)
	if not e then return end
	local c, x, y = Ort()
	e.ort = c and { c, x, y } or nil
	-- also kept over a /reload, with the clock time of the cast (20 Dec 2026)
	db.totemOrt = db.totemOrt or {}
	db.totemOrt[e.key] = c and { c, x, y, time() } or nil
	local dauer = (db.totemDauer and db.totemDauer[spellID]) or DAUER[erste] or STANDARD
	e.spell, e.dauer, e.ende = spellID, dauer, GetTime() + dauer
	e.gewirktUm, e.geschaetzt, e.icon = GetTime(), true, nil
	Totem.gewirktUm = GetTime()
	db.letztesTotem = db.letztesTotem or {}
	db.letztesTotem[e.key] = erste
	if not e.erster then e.erster = erste end
end

-- what the game says about one element; false = it keeps it secret
local function Lesen(e)
	if not GetTotemInfo then return false end
	local ok, da, name, start, dauer, icon, _, spell = pcall(GetTotemInfo, e.slot)
	if not ok or Geheim(da) or Geheim(name) or Geheim(start) or Geheim(dauer) then return false end
	local jetzt = GetTime()
	if type(start) == "number" and type(dauer) == "number" and dauer > 0 and start > 0 and start + dauer > jetzt then
		e.ende, e.dauer, e.geschaetzt = start + dauer, dauer, nil
		-- after a /reload: the same totem as before? Then its place is known
		local o = db.totemOrt and db.totemOrt[e.key]
		if o and not e.ort and not e.gewirktUm and math.abs(time() - (jetzt - start) - o[4]) < 4 then e.ort = { o[1], o[2], o[3] } end
		if Geheim(icon) then icon = nil end
		if Geheim(spell) then spell = nil end
		e.icon = icon
		if type(spell) == "number" and spell > 0 then
			e.spell = spell
			local _, erste = Finden(spell)
			if not erste then
				db.totemPlatz = db.totemPlatz or {}
				db.totemPlatz[spell] = e.slot
				erste = spell
			end
			db.letztesTotem = db.letztesTotem or {}
			db.letztesTotem[e.key] = erste
		end
		if e.spell and (not db.totemDauer or db.totemDauer[e.spell] ~= dauer) then
			db.totemDauer = db.totemDauer or {}
			db.totemDauer[e.spell] = dauer
		end
	elseif not (e.gewirktUm and jetzt - e.gewirktUm < 1) then
		Weg(e) -- nothing stands (right after the cast the game needs a moment)
	end
	return true
end

-- The game reports a change for an element in combat, and you cast no totem: then it is gone
-- (destroyed). Andreas tests whether Forever sends this; /sqa bogen test shows the messages.
local function Aenderung(slot)
	if not db then return end
	local e
	if not Geheim(slot) then for _, x in ipairs(LISTE) do if x.slot == slot then e = x end end end
	if not e then
		Arc.Test("Totem-Meldung ohne lesbaren Platz (Kampf: " .. (ImKampf() and "ja" or "nein") .. ").")
		return
	end
	if Lesen(e) then
		Arc.Test("Totem-Meldung Platz " .. slot .. ", lesbar: " .. (e.ende and "steht" or "weg"))
		return
	end
	local eigen = Totem.gewirktUm and GetTime() - Totem.gewirktUm < 1.5
	Arc.Test("Totem-Meldung Platz " .. slot .. " im Kampf, geheim, " .. (eigen and "eigener Zauber" or "ohne eigenen Zauber: weg"))
	if not eigen then Weg(e) end
end

local takt, gelernt = 0, -100
function Totem.Zeichnen()
	local jetzt = GetTime()
	if jetzt - takt >= 0.5 then
		takt = jetzt
		if not ImKampf() and jetzt - gelernt > 3 then gelernt = jetzt; Lernen() end
		for _, e in ipairs(LISTE) do if e.erster then Lesen(e) end end
	end
	SchlussZeichnen()
	for _, e in ipairs(LISTE) do
		local k = e.knopf
		if not e.erster then
			k:Hide()
		else
			k:Show()
			local rest = e.ende and e.ende - jetzt or 0
			if e.ende and rest <= 0 then Weg(e); rest = 0 end
			local id = rest > 0 and e.spell or Ziel(e)
			local tex = rest > 0 and e.icon or nil
			if not tex and id and C_Spell and C_Spell.GetSpellTexture then
				local ok, t = pcall(C_Spell.GetSpellTexture, id)
				if ok and t and not Geheim(t) then tex = t end
			end
			k.bild:SetTexture(tex or e.bild)
			if rest > 0 then
				k.bild:SetDesaturated(false)
				k:SetAlpha(1)
				RandFarbe(k, true)
				k.text:SetText(Uhr(rest))
				if rest <= 10 then k.text:SetTextColor(0.89, 0.29, 0.29) else k.text:SetTextColor(0.4, 0.85, 0.4) end
				Fluessig(k, e.farbe, rest, e.dauer, false, true)
			else
				k.bild:SetDesaturated(true)
				k:SetAlpha(0.7)
				RandFarbe(k, "unklar") -- no border: nothing is wrong
				k.text:SetText("")
				Fluessig(k, e.farbe, 0, 1, false, true)
			end
		end
	end
end

local ev = CreateFrame("Frame")
for _, n in ipairs({ "PLAYER_TOTEM_UPDATE", "SPELLS_CHANGED" }) do pcall(ev.RegisterEvent, ev, n) end
ev:SetScript("OnEvent", function(_, event, slot)
	Arc.tempo.sofort = true
	if event == "PLAYER_TOTEM_UPDATE" then pcall(Aenderung, slot)
	elseif db then Lernen() end
end)
