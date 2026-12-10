-- Squared Away: ArcKlasse.lua, quadrant 1 of the arcs (split from Arc.lua, 0.4.4):
-- class and race abilities (Extra: armor, Arcane Intellect, Battle Shout, Mark of the Wild,
-- Thorns, Elune's Light, Read Leyline, ...) and the hunter (Jaeger: ammo, aspect, pet).
-- Moved unchanged from Arc.lua; only this header and the last lines are new.
-- The paladin stays in Arc.lua (its drawing is part of the main loop).
-- License: GPL-3.0-or-later

local ADDON, ns = ...
local Arc = ns.Arc
local istJaeger, istPaladin, PUNKTE, Geheim, A, ImKampf = Arc.istJaeger, Arc.istPaladin, Arc.PUNKTE, Arc.Geheim, Arc.A, Arc.ImKampf
local SpellName, GetItemIconFn, f, T, Dauer, Bogen = Arc.SpellName, Arc.GetItemIconFn, Arc.f, Arc.T, Arc.Dauer, Arc.Bogen
local BogenSetzen, zahl, Fehlt, Symbol, RandFarbe, Fluessig = Arc.BogenSetzen, Arc.zahl, Arc.Fehlt, Arc.Symbol, Arc.RandFarbe, Arc.Fluessig
local ZauberTooltip, RestText, Platz, SymbolPlatz = Arc.ZauberTooltip, Arc.RestText, Arc.Platz, Arc.SymbolPlatz
-- the settings exist only after login: ArcBasis hands them on
local db
Arc.Teilen(function(neuDB) db = neuDB end)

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

Arc.Extra = Extra
Arc.Jaeger = Jaeger
