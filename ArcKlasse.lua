-- Squared Away: ArcKlasse.lua, quadrant 1 of the arcs (split from Arc.lua, 0.4.4):
-- class and race abilities (Extra: armor, Arcane Intellect, Battle Shout, Mark of the Wild,
-- Thorns, Elune's Light, Read Leyline, ...) and the hunter (Jaeger: ammo, aspect, pet).
-- Moved unchanged from Arc.lua; only this header and the last lines are new.
-- The paladin stays in Arc.lua (its drawing is part of the main loop).
-- License: GPL-3.0-or-later

local ADDON, ns = ...
local Arc = ns.Arc
local L = ns.L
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
			key = "schlachtruf", klasse = "WARRIOR", nr = 1, stufe = 1, ids = { 25289, 11551, 11550, 11549, 6192, 5242, 6673 }, label = "Battle Shout", namen = { "schlachtruf", "battle shout" }, ersatzDauer = 120,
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
			key = "leyline", label = "Read Ley Line", ids = { 1259705 }, -- the same spell as the arrow (Ley.lua)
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
			key = "ruestung", klasse = "MAGE", nr = 1, stufe = 1, label = "Armor spell",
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
			key = "intelligenz", klasse = "MAGE", nr = 2, stufe = 1, label = "Arcane Intellect", namen = { "arkane intelligenz", "arcane intellect" }, fremd = true,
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
			key = "mdw", klasse = "DRUID", nr = 1, stufe = 1, ids = { 9885, 9884, 8907, 5234, 6756, 5232, 1126 }, label = "Mark of the Wild", namen = { "mal der wildnis", "mark of the wild" }, fremd = true,
			buffNamen = { "gabe der wildnis", "gift of the wild" },
			ersatzDauer = 1800, farbe = { 0.85, 0.45, 0.95 }, abklingzeit = false, warnen = true, warnenImmer = true,
			warnText = "Kein Mal der Wildnis!",
			winkel = 0, platz = "segen", bild = "Interface\\Icons\\Spell_Nature_Regeneration",
		},
		-- Druid (5 Dec 2026): Thorns, the arc inside Mark of the Wild.
		-- Like Battle Shout: arc with the time left, flashing with a warning only in combat.
		{
			key = "dornen", klasse = "DRUID", nr = 2, stufe = 6, ids = { 9910, 9756, 8914, 1075, 782, 467 }, label = "Thorns", namen = { "dornen", "thorns" }, fremd = true,
			ersatzDauer = 600, farbe = { 0.47, 0.52, 0.24 }, abklingzeit = false, warnen = true,
			warnText = "Keine Dornen!",
			winkel = 0, platz = "segen", bild = "Interface\\Icons\\Spell_Nature_Thorns",
		},

		-------------------------------------------------------------------
		-- 17 Dec 2026 (Andreas): priest, warlock, shaman. Spell IDs of Forever
		-- (method.gg / foreverdb.net), strongest first; the client's own names come from
		-- these IDs (NamenLaden), so every language works.
		--   klasse    only for this class (other classes do not even build it)
		--   nr        place among the class icons (1 = outer arc)
		--   stufe     level the spell comes at; until it is learned the arc is a faint grey line
		--   fremd     can be cast on other players: only a buff really on you counts
		--   ladungen  used up by hits: watched in combat too (Extra.AuraImKampf); kugelnVoll = how many after a cast
		--   varianten one arc for several spells, colour per spell; a click casts the last one
		--   waffe     sits on the main hand weapon, not in the buff list
		--   einzeln   with varianten: one icon per known variant instead of one icon and a menu
		-------------------------------------------------------------------
		{
			key = "seele", stufe = 1, klasse = "PRIEST", nr = 1, fremd = true, label = "Fortitude",
			namen = { "machtwort: seelenstärke", "power word: fortitude" }, buffNamen = {},
			ids = { 10938, 10937, 2791, 1245, 1244, 1243 }, buffIds = { 21562, 21564 },
			ersatzDauer = 1800, farbe = { 1, 0.93, 0.7 }, abklingzeit = false, warnen = true, warnenImmer = true,
			warnText = T("No Fortitude!"), bild = "Interface\\Icons\\Spell_Holy_WordFortitude",
		},
		{
			key = "ifeuer", stufe = 12, klasse = "PRIEST", nr = 2, ton = true, ladungen = true, label = "Inner Fire",
			namen = { "inneres feuer", "inner fire" }, ids = { 10952, 10951, 1006, 602, 7128, 588 },
			ersatzDauer = 600, farbe = { 1, 0.6, 0.2 }, abklingzeit = false, warnen = true,
			warnText = T("No Inner Fire!"), bild = "Interface\\Icons\\Spell_Holy_InnerFire",
		},
		{
			key = "willen", stufe = 30, klasse = "PRIEST", nr = 3, fremd = true, label = "Divine Spirit",
			namen = { "göttlicher willen", "divine spirit" }, buffNamen = {},
			ids = { 27841, 14819, 14818, 14752 }, buffIds = { 27681 },
			ersatzDauer = 1800, farbe = { 0.55, 0.75, 1 }, abklingzeit = false, warnen = true, warnenImmer = true,
			warnText = T("No Divine Spirit!"), bild = "Interface\\Icons\\Spell_Holy_DivineSpirit",
		},
		-- Power Word: Shield (Andreas, 17 Dec 2026): a buff of your own, so quadrant 1, not with
		-- the heals. Innermost arc, 30 s. No warning. sperre = after a cast on you there is
		-- no new shield for 15 s; when the shield is gone before that, the rest counts in red.
		{
			key = "mwschild", stufe = 6, klasse = "PRIEST", nr = 4, fremd = true, ladungen = true, sperre = 15,
			label = "Power Word: Shield", namen = { "machtwort: schild", "power word: shield" },
			ids = { 10901, 10900, 10899, 10898, 6066, 6065, 3747, 600, 592, 17 },
			ersatzDauer = 30, farbe = { 1, 0.8, 0.15 }, abklingzeit = false, randWennBereit = true,
			bild = "Interface\\Icons\\Spell_Holy_PowerWordShield",
		},
		{
			key = "dhaut", stufe = 1, klasse = "WARLOCK", nr = 1, label = "Demon armor",
			namen = { "dämonenrüstung", "demon armor", "dämonenhaut", "demon skin" },
			ids = { 11735, 11734, 11733, 1086, 706, 696, 687 },
			ersatzDauer = 1800, farbe = { 0.65, 0.4, 0.95 }, abklingzeit = false, warnen = true, warnenImmer = true,
			warnText = T("No demon armor!"), bild = "Interface\\Icons\\Spell_Shadow_RagingScream",
		},
		{
			-- einzeln (21 Dec 2026, Andreas): one icon per imbue you know, side by side; only one can be
			-- on the weapon, that one is coloured, a click on another one changes it. One arc, one warning.
			key = "wzauber", stufe = 1, klasse = "SHAMAN", nr = 1, waffe = true, einzeln = true, label = "Weapon imbue",
			namen = { "rockbiter weapon" },
			varianten = {
				{ ids = { 16316, 16315, 16314, 10399, 8019, 8018, 8017 }, farbe = { 0.8, 0.6, 0.35 } }, -- Rockbiter
				{ ids = { 16342, 16341, 16339, 8030, 8027, 8024 }, farbe = { 1, 0.45, 0.15 } },        -- Flametongue
				{ ids = { 16356, 16355, 10456, 8038, 8033 }, farbe = { 0.5, 0.85, 1 } },               -- Frostbrand
				{ ids = { 16362, 10486, 8235, 8232 }, farbe = { 0.85, 0.9, 0.95 } },                   -- Windfury
			},
			ersatzDauer = 3600, farbe = { 0.8, 0.6, 0.35 }, abklingzeit = false, warnen = true, warnenImmer = true,
			warnText = T("No weapon imbue!"), bild = "Interface\\Icons\\Spell_Nature_RockBiter",
		},
		{
			key = "schild", stufe = 8, klasse = "SHAMAN", nr = 2, ton = true, ladungen = true, kugelnVoll = 3, label = "Elemental shield",
			namen = { "lightning shield" },
			varianten = {
				{ ids = { 10432, 10431, 8134, 945, 905, 325, 324 }, farbe = { 0.4, 0.6, 1 } }, -- Lightning Shield
				{ ids = { 408510 }, farbe = { 0.2, 0.9, 0.8 } },                                -- Water Shield
			},
			ersatzDauer = 600, farbe = { 0.4, 0.6, 1 }, abklingzeit = false, warnen = true,
			warnText = T("No shield active!"), bild = "Interface\\Icons\\Spell_Nature_LightningShield",
		},
	}
	-- entries of other classes go away before anything is built for them
	local KLASSE = select(2, UnitClass("player"))
	for i = #LISTE, 1, -1 do
		if LISTE[i].klasse and LISTE[i].klasse ~= KLASSE then table.remove(LISTE, i) end
	end

	-- the client's names for the IDs of an entry (once each; early after login some are missing)
	local function NamenLaden(e)
		e.geladen = e.geladen or {}
		local function Laden(ids, ziel, v)
			for _, id in ipairs(ids or {}) do
				if not e.geladen[id] then
					local n = SpellName(id)
					if type(n) == "string" and not Geheim(n) and n ~= "" then
						e.geladen[id] = true
						n = n:lower()
						local neu = true
						for _, m in ipairs(ziel) do if m == n then neu = false end end
						if neu then tinsert(ziel, n) end
						if v then v.namen = v.namen or {}; v.namen[n] = true end
					end
				end
			end
		end
		Laden(e.ids, e.namen)
		if e.buffIds then Laden(e.buffIds, e.buffNamen) end
		for _, v in ipairs(e.varianten or {}) do Laden(v.ids, e.namen, v) end
	end

	-- which of the spells of this arc is it? sets its colour; gewaehlt = remember for the click
	local function Variante(e, name, gewaehlt)
		if not e.varianten or type(name) ~= "string" or Geheim(name) then return end
		local l = name:lower()
		for i, v in ipairs(e.varianten) do
			if v.namen and v.namen[l] then
				e.farbe = v.farbe
				if gewaehlt then
					db.letzteWahl = db.letzteWahl or {}
					if db.letzteWahl[e.key] ~= i then
						db.letzteWahl[e.key] = i
						if Extra.Pruefen then Extra.Pruefen() end
					end
				end
				return i
			end
		end
	end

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
	local function Kennt(id)
		return (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) or false
	end
	local function Kennen(e)
		if e.klasse then NamenLaden(e) end
		if e.varianten then
			-- the one you used last, otherwise the first one you know
			local wahl = db and db.letzteWahl and e.varianten[db.letzteWahl[e.key] or 0]
			for _, id in ipairs(wahl and wahl.ids or {}) do if Kennt(id) then return id end end
			for _, v in ipairs(e.varianten) do
				for _, id in ipairs(v.ids) do if Kennt(id) then return id end end
			end
		end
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
		-- for the picture in the setup: full colour, nil = grey, false = not there
		e.bogen.setup = function()
			if e.spell then return e.farbe end
			if not e.klasse then return false end
		end
		for _, t in ipairs(e.bogen) do t:Hide() end
		e.bogen.info = function()
			local titel = (e.spell and SpellName(e.spell)) or T(e.label)
			local jetzt = GetTime()
			if not e.spell then return titel, (T("Not learned yet (from level %d)")):format(e.stufe or 1) end
			if e.ende and e.ende > jetzt then return titel, (T("%s left")):format(Dauer(e.ende - jetzt)) end
			if e.cdEnde and e.cdEnde > jetzt then return titel, (T("Cooldown: %s left")):format(Dauer(e.cdEnde - jetzt)) end
			if e.warnen then return titel, T("Not active") end
			return titel, T("Ready")
		end
		e.knopf = Symbol("SquaredAwayArc_" .. e.key, e.key .. "X", e.key .. "Y", function()
			local name = SpellName(e.spell) or e.namen[1]
			ZauberTooltip((Arc.HoechsterRang(e.spell)), name, name)
			local jetzt = GetTime()
			if e.ende and e.ende > jetzt then
				GameTooltip:AddLine("Aktiv: noch " .. RestText(e.ende - jetzt), e.farbe[1], e.farbe[2], e.farbe[3])
				if e.dauerWechselt then
					if e.cdEnde and e.cdEnde > jetzt then
						GameTooltip:AddLine((T("Can be renewed in %s (cooldown).")):format(RestText(e.cdEnde - jetzt)), 1, 0.3, 0.3)
					else
						GameTooltip:AddLine(T("Can be renewed now."), 0.4, 0.85, 0.4)
					end
				end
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
		if e.einzeln then
			for i, v in ipairs(e.varianten) do
				v.knopf = Symbol("SquaredAwayArc_" .. e.key .. i, e.key .. i .. "X", e.key .. i .. "Y", function()
					local id = v.spell or v.ids[#v.ids]
					local name = SpellName(id)
					ZauberTooltip((Arc.HoechsterRang(id)), name, name)
					local jetzt = GetTime()
					if e.ende and e.ende > jetzt and e.aktiv == i then
						GameTooltip:AddLine(T("Active, time left: ") .. RestText(e.ende - jetzt), v.farbe[1], v.farbe[2], v.farbe[3])
					elseif e.ende and e.ende > jetzt then
						GameTooltip:AddLine(T("Another imbue is on your weapon. A click replaces it with this one."), 0.7, 0.7, 0.7, true)
					else
						GameTooltip:AddLine(T("No imbue on your weapon."), 1, 0.3, 0.3)
					end
				end)
				v.knopf:Hide()
			end
		end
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
		if not ok or Geheim(nutzbar) then return false, true end -- true = not known
		return nutzbar and true or false
	end
	local function Rand(e, farbe)
		if e.randIst == (farbe or false) then return end
		e.randIst = farbe or false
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
		for _, e in ipairs(LISTE) do
			e.spell = Kennen(e)
			if e.einzeln then
				for _, v in ipairs(e.varianten) do
					v.spell = nil
					for _, id in ipairs(v.ids) do if Kennt(id) then v.spell = id break end end
				end
			end
		end
	end

	-- right-click menu (Andreas, 21 Dec 2026): every spell of this arc you know, one per kind
	-- (Rockbiter, Flametongue ...), each as its best known rank
	function Extra.Auswahl(e)
		local out = {}
		if e.einzeln then return out end
		for _, v in ipairs(e.varianten or {}) do
			for _, id in ipairs(v.ids) do
				if Kennt(id) then out[#out + 1] = id break end
			end
		end
		return out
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
		for _, key in ipairs({ "ruestung", "intelligenz", "schlachtruf", "mdw", "dornen",
			"seele", "ifeuer", "willen", "mwschild", "dhaut", "daemon", "wzauber", "schild", "elune", "blutrausch", "berserker", "eureka", "leyline" }) do
			-- warlock: the demon comes after the armor (its own block below)
			if key == "daemon" and Extra.Daemon then
				if Extra.Daemon.Kennt() then n = n + 1 end
				Extra.Daemon.Layout(radius, n, r)
				radius = radius - 12
			end
			for _, e in ipairs(LISTE) do
				-- an arc of this class keeps its place also before the spell is learned
				if e.key == key and (e.spell or e.klasse) then
					if e.spell then
						n = n + 1
						linksNr[key] = n
						-- one slot per known imbue (21 Dec 2026)
						if e.einzeln then
							local j = 0
							for i, v in ipairs(e.varianten) do
								if v.spell then
									j = j + 1
									SymbolPlatz(v.knopf, e.key .. i, 1, n + j - 1, r)
								end
							end
							if j > 1 then n = n + j - 1 end
						end
					end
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
		if Extra.Daemon then Extra.Daemon.Buffs(liste) end
		for _, e in ipairs(LISTE) do
			if e.spell and not e.waffe then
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
				e.instanz = gefunden and gefunden.instanz or nil
				if e.ladungen and gefunden then
					-- 0 = the game gives no number: keep the own count, or start full
					if (gefunden.anzahl or 0) > 1 or (gefunden.anzahl == 1 and e.kugelnVoll) then e.kugeln = gefunden.anzahl
					else e.kugeln = e.kugelnVoll and (e.kugeln or e.kugelnVoll) or nil end
					if e.kugeln and e.kugeln > ((db.extraKugeln or {})[e.key] or 0) then
						db.extraKugeln = db.extraKugeln or {}
						db.extraKugeln[e.key] = e.kugeln
					end
				end
				if gefunden then
					e.warDa = true
					-- this buff can be found in the list: from now on a missing one is really gone
					db.extraErkannt = db.extraErkannt or {}
					db.extraErkannt[e.key] = true
				end
				if gefunden then Variante(e, gefunden.name, gefunden.vonMir) end
				if gefunden and gefunden.ende and gefunden.ende > 0 then
					e.ende = gefunden.ende
					-- after /reload the 15 s are not known any more: count them from the buff
					if e.sperre and not e.cdEnde and (gefunden.dauer or 0) > 0 then
						local frei = gefunden.ende - gefunden.dauer + e.sperre
						if frei > jetzt then e.cdEnde, e.cdDauer = frei, e.sperre end
					end
					-- this run's real length (Read Ley Line: 15 s or much longer at a ley line)
					e.laufDauer = (gefunden.dauer and gefunden.dauer > 0) and gefunden.dauer or nil
					if gefunden.dauer and gefunden.dauer > 0 then
						db.extraDauer = db.extraDauer or {}
						db.extraDauer[e.key] = gefunden.dauer
					end
				elseif e.fremd and e.gewirktUm and jetzt - e.gewirktUm > 1 then
					-- 17 Dec 2026: cast on somebody else, it is not on you
					e.ende = nil
					if e.sperre and not e.warDa then e.cdEnde = nil end
				elseif e.gewirktUm and e.ende and e.ende > jetzt and (jetzt - e.gewirktUm < 1
					or not (db.extraBuff and db.extraBuff[e.key]) and not (db.extraErkannt and db.extraErkannt[e.key])) then
					-- Buff noch nicht sicher erkannt: die selbst gezählte Zeit behalten
					-- (20 Dec 2026, Andreas: Lightning Shield ran on after its three orbs were used up)
				else
					e.ende = nil
				end
			end
		end
	end

	-- Zauber gewirkt (auch im Kampf, solange WoW die ID verrät)
	function Extra.Zauber(spellID, name)
		if Extra.Daemon and Extra.Daemon.Zauber(spellID) then return true end
		for _, e in ipairs(LISTE) do
			if e.spell and (spellID == e.spell or PasstName(e, name)) then
				-- in combat the buffs cannot be read: with a friendly player as target the
				-- spell went there, not on you (like the paladin's blessing)
				if e.fremd and ImKampf() and UnitExists("target") and not UnitIsUnit("target", "player")
					and UnitIsFriend("player", "target") then return true end
				Variante(e, name, true)
				e.instanz = nil
				if e.ladungen then e.kugeln = math.max((db.extraKugeln or {})[e.key] or 0, e.kugelnVoll or 0); if e.kugeln == 0 then e.kugeln = nil end end
				-- length changes per cast (Read Ley Line): start with the short one, the buff check corrects it
				local dauer = (not e.dauerWechselt and db.extraDauer and db.extraDauer[e.key]) or e.ersatzDauer
				e.laufDauer = nil
				e.ende = GetTime() + dauer
				e.gewirktUm = GetTime()
				if e.sperre then e.cdEnde, e.cdDauer, e.warDa = GetTime() + e.sperre, e.sperre, ImKampf() end
				-- gleich danach die echte Dauer aus dem Buff holen
				if not ImKampf() then C_Timer.After(0.3, function() if Extra.Nachpruefen then Extra.Nachpruefen() end end) end
				if e.fremd and not ImKampf() then C_Timer.After(1.5, function() if Extra.Nachpruefen then Extra.Nachpruefen() end end) end
				return true
			end
		end
	end

	-------------------------------------------------------------------
	-- Shaman: the weapon imbue sits on the main hand (GetWeaponEnchantInfo), like a
	-- sharpening stone. Which one it is tells the enchant ID; IDs that are not in the
	-- list are learned right after a cast (db.waffenZauber).
	-------------------------------------------------------------------
	local WAFFE
	for _, e in ipairs(LISTE) do if e.waffe then WAFFE = e end end
	local WAFFEN_ID = {
		[29] = 1, [6] = 1, [1] = 1, [503] = 1, [1663] = 1, [683] = 1, [1664] = 1,
		[5] = 2, [4] = 2, [3] = 2, [523] = 2, [1665] = 2, [1666] = 2,
		[2] = 3, [12] = 3, [524] = 3, [1667] = 3, [1668] = 3,
		[283] = 4, [284] = 4, [525] = 4, [1669] = 4,
	}
	-- does this character imbue weapons? Then the weapon icon does not ask for a stone
	function Extra.MitWaffenzauber() return WAFFE and WAFFE.spell and true or false end
	function Extra.WaffenzauberAktiv() return WAFFE and WAFFE.ende and WAFFE.ende > GetTime() or false end
	-- is the enchantment on the weapon an imbue (and not a stone)?
	function Extra.IstWaffenzauber(enchID)
		if not Extra.MitWaffenzauber() then return false end
		if not enchID or Geheim(enchID) then return true end
		if WAFFEN_ID[enchID] or (db.waffenZauber and db.waffenZauber[enchID]) then return true end
		if WAFFE.gewirktUm and GetTime() - WAFFE.gewirktUm < 3 then return true end
		return not (db.steinEnchants and db.steinEnchants[enchID])
	end
	local waffeTakt = 0
	local function WaffeLesen()
		local e = WAFFE
		if not e or not e.spell or not GetWeaponEnchantInfo or GetTime() - waffeTakt < 0.5 then return end
		waffeTakt = GetTime()
		-- nothing to imbue: no weapon in the main hand, or a fishing pole
		local id = GetInventoryItemID("player", 16)
		local klasse, unter
		if id and Arc.GetItemInfoInstantFn then klasse, unter = select(6, Arc.GetItemInfoInstantFn(id)) end
		e.ruhe = not id or (klasse == 2 and unter == 20)
		local ok, has, ms, _, enchID = pcall(GetWeaponEnchantInfo)
		if not ok or Geheim(has) or Geheim(ms) then return end
		local frisch = e.gewirktUm and GetTime() - e.gewirktUm < 1.5
		if has and ms and ms > 0 and Extra.IstWaffenzauber(enchID) then
			e.ende = GetTime() + ms / 1000
			if enchID and not Geheim(enchID) then
				if frisch and db.letzteWahl and db.letzteWahl[e.key] and not WAFFEN_ID[enchID] then
					db.waffenZauber = db.waffenZauber or {}
					db.waffenZauber[enchID] = db.letzteWahl[e.key]
				end
				e.aktiv = WAFFEN_ID[enchID] or (db.waffenZauber and db.waffenZauber[enchID]) or nil
				local v = e.varianten[e.aktiv or 0]
				if v then e.farbe = v.farbe end
			end
			-- the game did not say which one: the one you cast last
			if not e.aktiv then e.aktiv = db.letzteWahl and db.letzteWahl[e.key] end
		elseif not frisch then
			e.ende, e.aktiv = nil, nil
		end
	end

	-------------------------------------------------------------------
	-- A buff with charges (Lightning Shield, Inner Fire) used up in combat (20 Dec 2026, Andreas).
	-- There the game hides which buff a UNIT_AURA is about, even its number, and every question
	-- about your buffs is refused. It does tell whether something is new, changed or gone. A log
	-- of four shields showed the same trace each time: changed, changed, gone = three orbs. So:
	-- count the changes, and when only one charge is left, the next buff that goes is this one.
	-- Blizzard's own buff bar tells how many buffs there are: a debuff that ends does not count.
	-------------------------------------------------------------------
	local function Etwas(v) return Geheim(v) or (type(v) == "table" and next(v) ~= nil) or false end
	local function BuffZahl()
		local l = _G.BuffFrame and _G.BuffFrame.auraInfo
		if Geheim(l) or type(l) ~= "table" then return end
		return #l
	end
	local zahlVorher -- as of the last drawing, so from before the message
	function Extra.AuraImKampf(info)
		if Geheim(info) or type(info) ~= "table" then return end
		local jetzt = GetTime()
		local neu, anders, weg = Etwas(info.addedAuras), Etwas(info.updatedAuraInstanceIDs), Etwas(info.removedAuraInstanceIDs)
		for _, e in ipairs(LISTE) do
			-- right after the cast the changes come from the cast itself
			if e.ladungen and e.kugeln and e.ende and not (e.gewirktUm and jetzt - e.gewirktUm < 0.5) then
				if anders then e.kugeln = math.max(1, e.kugeln - 1) end
				Arc.Test(("%s: %s, noch %d"):format(e.label, weg and "etwas ist weg" or anders and "etwas hat sich geändert" or "etwas ist neu", e.kugeln))
				if weg and e.kugeln <= 1 then
					local vor, ende = zahlVorher, e.ende
					C_Timer.After(0.2, function()
						local nach = BuffZahl()
						if e.ende ~= ende or (vor and nach and nach >= vor and not neu) then return end
						e.ende, e.instanz, e.kugeln = nil, nil, nil
					end)
				end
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
	-- 27 Dec 2026: the 180 places are only read when something on the bars changed (before: five
	-- times a second), and a border is only touched when its colour is a new one
	local platzAlt, platzUm = true, -100
	local leisten, hatRand = {}, false
	do
		local h = CreateFrame("Frame")
		for _, n in ipairs({ "ACTIONBAR_SLOT_CHANGED", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
			"UPDATE_BONUS_ACTIONBAR" }) do pcall(h.RegisterEvent, h, n) end
		h:SetScript("OnEvent", function() platzAlt = true end)
	end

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
					-- one arc for several spells: only the chosen one gets the border
					local passt
					if e.varianten then passt = id == e.spell or (name and not Geheim(name) and name == SpellName(e.spell))
					else passt = id == e.spell or PasstName(e, name) end
					if e.spell and passt then platzKey[slot] = e.key end
				end
			end
		end
	end

	function Extra.Aktionsleisten(el)
		leistenTakt = leistenTakt + (el or 0)
		if leistenTakt < 0.2 then return end
		leistenTakt = 0
		for _, e in ipairs(LISTE) do
			if e.spell ~= e.platzSpell then e.platzSpell = e.spell; platzAlt = true end
		end
		local jetzt = GetTime()
		if not ImKampf() and ((platzAlt and jetzt - platzUm > 0.4) or jetzt - platzUm > 10) then
			platzAlt, platzUm = false, jetzt
			PlaetzeLesen()
			wipe(leisten)
			for _, n in ipairs(LEISTEN_NAMEN) do
				for i = 1, 12 do leisten[#leisten + 1] = _G[n .. i] end
			end
		end
		if not hatRand and not next(platzKey) then return end
		hatRand = false
		local farbeVon = {}
		for _, e in ipairs(LISTE) do farbeVon[e.key] = e.randFarbe end
		for _, b in ipairs(leisten) do
			local slot = KnopfPlatz(b)
			local key = slot and platzKey[slot]
			local farbe = key and farbeVon[key] or false
			if farbe then hatRand = true end
			if (farbe or b.siegelBogenRand) and farbe ~= KnopfRand(b).farbe then
				local rand = KnopfRand(b)
				rand.farbe = farbe
				for _, t in ipairs(rand) do
					if farbe then
						t:SetVertexColor(farbe[1], farbe[2], farbe[3], 1)
						t:Show()
					else
						t:Hide()
					end
				end
			end
		end
	end

	function Extra.Tot()
		for _, e in ipairs(LISTE) do if not e.waffe then e.ende = nil end end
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
	-- the single imbue icons (21 Dec 2026): the one on the weapon coloured with its time and a green
	-- frame, the others grey; all with a red frame while none is on the weapon
	local function Einzeln(e, zeigen, rest, fehltRuhig)
		e.knopf:Hide()
		local an = zeigen and e.spell and (not ns.ArcSymbolAn or ns.ArcSymbolAn(e.key))
		local dauer = e.laufDauer or (db.extraDauer and db.extraDauer[e.key]) or e.ersatzDauer
		if rest > dauer then dauer = rest end
		for i, v in ipairs(e.varianten) do
			local k = v.knopf
			if not (an and v.spell) then
				k:Hide()
			else
				k:Show()
				local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(v.spell)
				k.bild:SetTexture((tex and not Geheim(tex) and tex) or e.bild)
				if rest > 0 and e.aktiv == i then
					k.bild:SetDesaturated(false)
					k:SetAlpha(1)
					k.text:SetText(rest >= 60 and tostring(math.ceil(rest / 60)) or (math.ceil(rest) .. "s"))
					k.text:SetTextColor(v.farbe[1], v.farbe[2], v.farbe[3])
					Fluessig(k, v.farbe, rest, dauer, false, true)
					RandFarbe(k, true)
				else
					k.bild:SetDesaturated(true)
					k:SetAlpha(rest > 0 and 0.6 or 1)
					k.text:SetText("")
					Fluessig(k, v.farbe, 0, 1, false)
					if rest == 0 and fehltRuhig then RandFarbe(k, false) else RandFarbe(k, "unklar") end
				end
			end
		end
	end

	-------------------------------------------------------------------
	-- A sound when the shield is gone (23 Dec 2026, Andreas): once each time, only in combat.
	-- Since 26 Dec 2026 for Inner Fire (priest) too: every entry with ton = true.
	-- db.schildTonAus = switched off, db.schildTon = number of the sound
	-------------------------------------------------------------------
	local TOENE = {
		{ 23287, "Power aura" }, { 18871, "Alarm clock 1" }, { 12867, "Alarm clock 2" },
		{ 34468, "Loss of control" }, { 8959, "Raid warning" },
	}
	Extra.TOENE = TOENE
	function Extra.TonNr() return TOENE[db and db.schildTon or 1] and (db and db.schildTon or 1) or 1 end
	-- true when the game says that it plays it
	function Extra.TonSpielen(nr)
		local t = TOENE[nr or Extra.TonNr()] or TOENE[1]
		for _, kanal in ipairs({ "Master", "SFX" }) do
			local ok, spielt = pcall(PlaySound, t[1], kanal)
			if ok and spielt then return true end
		end
		return false
	end
	-- does this character have a spell with a sound?
	function Extra.MitTon()
		for _, e in ipairs(LISTE) do if e.ton and e.spell then return true end end
		return false
	end
	-- /sqa sound [1-5]: listen, and say what is wrong when nothing can be heard
	function ns.TonProbe(nr)
		nr = tonumber(nr)
		if nr and not TOENE[nr] then nr = nil end
		nr = nr or Extra.TonNr()
		local spielt = Extra.TonSpielen(nr)
		Arc.Print(L["Sound %d of %d: %s"]:format(nr, #TOENE, L[TOENE[nr][2]]))
		local wert = GetCVar and GetCVar("Sound_EnableAllSound")
		if wert == "0" then Arc.Print(L["The sound of the game is switched off."])
		elseif not spielt then Arc.Print(L["The game did not play this sound."]) end
	end
	local function TonPruefen(e, rest, kampf)
		if rest > 0 then e.tonDa = true return end
		if not e.tonDa then return end
		e.tonDa = nil
		if kampf and not db.schildTonAus and not UnitIsDeadOrGhost("player") then Extra.TonSpielen() end
	end

	function Extra.Zeichnen(puls)
		local zeilen = {}
		local jetzt = GetTime()
		local kampf = ImKampf()
		WaffeLesen()
		zahlVorher = BuffZahl()
		for _, e in ipairs(LISTE) do
			if not e.spell then
				-- 17 Dec 2026 (Andreas): not learned yet: faint grey line, like an idle arc
				for _, t in ipairs(e.bogen) do
					if e.klasse then t:Show(); t:SetVertexColor(0.25, 0.25, 0.25, A(0.35)) else t:Hide() end
				end
				e.knopf:Hide()
				if e.einzeln then Einzeln(e, false, 0, false) end
			else
				if e.abklingzeit then Abklingzeit(e) end
				local rest = (e.ende and e.ende > jetzt) and (e.ende - jetzt) or 0
				if rest == 0 then e.ende = nil; e.laufDauer = nil end
				if e.ton then TonPruefen(e, rest, kampf) end
				local cdRest = (e.cdEnde and e.cdEnde > jetzt) and (e.cdEnde - jetzt) or 0
				-- fehlt: Buff-Fähigkeit (z. B. Schlachtruf) ist nicht aktiv
				local fehltRuhig = e.warnen and rest == 0 and not e.ruhe
				local fehlt = fehltRuhig and (kampf or (e.warnenImmer and Fehlt(false, true))) -- blinken und warnen (nicht tot, nicht im Flug)
				-- bereit: nicht aktiv und keine Abklingzeit (z. B. Elunes Licht wieder frei)
				local bereitRand = e.randWennBereit and rest == 0 and cdRest == 0
				local zeigen = db.ziehen or rest > 0 or cdRest > 0 or kampf or fehltRuhig or bereitRand
				local r, g, b = e.farbe[1], e.farbe[2], e.farbe[3]
				-- 18 Dec 2026 (Andreas): the shield still holds, but a new one is possible again:
				-- the rest of the arc and the seconds turn green (not when mana is missing)
				if e.sperre and rest > 0 and cdRest == 0 then
					local kann, unklar = Wirkbar(e)
					if kann or unklar then r, g, b = GRUEN[1], GRUEN[2], GRUEN[3] end
				end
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
							Arc.tempo.blinkt = true
							t:SetVertexColor(0.95, 0.2, 0.2, A(puls))
						elseif fehltRuhig then
							-- außerhalb des Kampfes: ruhiges Rot
							t:SetVertexColor(0.85, 0.2, 0.2, A(0.6))
						elseif e.sperre then
							t:SetVertexColor(0.25, 0.25, 0.25, A(0.35))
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
						if e.sperre then e.knopf.text:SetTextColor(0.89, 0.29, 0.29) else e.knopf.text:SetTextColor(0.8, 0.8, 0.8) end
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
					-- 29 Dec 2026 (Andreas: no click while the buff runs): the time of the long buff hid the
					-- 2 min cooldown. Red = still on cooldown, green = can be renewed now.
					elseif e.dauerWechselt and rest > 0 then farbe = cdRest > 0 and ROT or GRUEN
					elseif bereitRand then farbe = GRUEN
					-- shield still on you, but a new one is possible again (Andreas, 17 Dec 2026)
					elseif e.sperre and rest > 0 and cdRest == 0 then farbe = GRUEN end
				end
				-- shield: a new one is possible, but is there enough mana?
				if e.sperre and farbe == GRUEN then
					local kann, unklar = Wirkbar(e)
					if unklar then farbe = nil elseif not kann then farbe = ROT end
				end
				Rand(e, farbe)
				e.randFarbe = farbe
				if e.einzeln then Einzeln(e, zeigen, rest, fehltRuhig) end
				if fehlt and e.warnText then zeilen[#zeilen + 1] = e.warnText end
			end
		end
		if Extra.Daemon then Extra.Daemon.Zeichnen(puls, zeilen) end
		return zeilen
	end
end

---------------------------------------------------------------------------
-- Warlock (17 Dec 2026): the demon, the arc inside the demon armor, like the hunter's pet.
--   arc  = the demon's health (green, yellow under half, red under a quarter);
--          red without a living demon (flashes in combat, with a warning)
--   icon = click summons the demon you used last, or heals it (Health Funnel)
-- With Demonic Sacrifice no demon is missing: the arc stays as a faint grey line.
---------------------------------------------------------------------------
if select(2, UnitClass("player")) == "WARLOCK" then
	local Daemon = {}
	Extra.Daemon = Daemon
	local WICHTEL, SPLITTER = 688, 6265
	local RUFEN = { 688, 697, 712, 713, 691 } -- Imp, Voidwalker, Succubus, Incubus, Felhunter
	local HEILEN = { 11695, 11694, 11693, 3700, 3699, 3698, 755 } -- Health Funnel
	local OPFER = { [18789] = true, [18790] = true, [18791] = true, [18792] = true }
	local BILD = "Interface\\Icons\\Spell_Shadow_SummonImp"
	local gesundheit, tot, geopfert = 1, false, false
	local bogen = Bogen(120, 4)
	for _, t in ipairs(bogen) do t:Hide() end
	bogen.setup = function() return Daemon.Kennt() and { 0.4, 0.85, 0.4 } or nil end

	local function Kann(id)
		return (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) or false
	end
	function Daemon.Kennt()
		for _, id in ipairs(RUFEN) do if Kann(id) then return true end end
		return false
	end
	-- the demon a click summons: the last one you used, otherwise the first one you know
	local function Letzter()
		if db.letzterDaemon and Kann(db.letzterDaemon) then return db.letzterDaemon end
		for _, id in ipairs(RUFEN) do if Kann(id) then return id end end
	end
	local function Lebt()
		return UnitExists("pet") and not UnitIsDead("pet")
	end
	local function Splitter() return (Arc.GetItemCountFn and Arc.GetItemCountFn(SPLITTER)) or 0 end

	-- the spell of the click (set out of combat only)
	function Daemon.Ziel()
		if not Lebt() then return Letzter() end
		for _, id in ipairs(HEILEN) do if Kann(id) then return id end end
	end

	Daemon.knopf = Symbol("SquaredAwayArcDaemonSymbol", "daemonX", "daemonY", function()
		local name = Lebt() and UnitName("pet") or nil
		GameTooltip:ClearLines()
		if Lebt() then
			GameTooltip:AddLine((name and not Geheim(name)) and name or T("Demon"), 1, 1, 1)
			GameTooltip:AddLine((T("Health: %d%%")):format(math.floor(gesundheit * 100 + 0.5)), 0.8, 0.8, 0.8)
		else
			GameTooltip:AddLine(T("No demon"), 1, 0.3, 0.3)
		end
		local n = Splitter()
		GameTooltip:AddLine((T("Soul Shards: %d")):format(n), n > 0 and 0.8 or 1, n > 0 and 0.8 or 0.3, n > 0 and 0.8 or 0.3)
	end)
	Daemon.knopf:Hide()
	bogen.info = function()
		if Lebt() then
			local name = UnitName("pet")
			if Geheim(name) then name = nil end
			return name or T("Demon"), (T("Health: %d%%")):format(math.floor(gesundheit * 100 + 0.5))
		end
		if not Daemon.Kennt() then return T("Demon"), (T("Not learned yet (from level %d)")):format(1) end
		return T("Demon"), T("No demon")
	end

	function Daemon.Layout(radius, nr, r)
		BogenSetzen(bogen, radius)
		SymbolPlatz(Daemon.knopf, "daemon", 1, nr, r)
	end
	function Daemon.Buffs(liste)
		geopfert = false
		for _, a in ipairs(liste) do if OPFER[a.spell] then geopfert = true end end
	end
	function Daemon.Zauber(spellID)
		for _, id in ipairs(RUFEN) do
			if id == spellID then db.letzterDaemon = id; tot = false; return true end
		end
	end

	function Daemon.Zeichnen(puls, zeilen)
		local k = Daemon.knopf
		if not Daemon.Kennt() then
			for _, t in ipairs(bogen) do t:Show(); t:SetVertexColor(0.25, 0.25, 0.25, A(0.35)) end
			k:Hide()
			return
		end
		local ruhig = UnitIsDeadOrGhost("player") or (UnitOnTaxi and UnitOnTaxi("player"))
		local da = UnitExists("pet")
		local bild = Letzter() and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(Letzter())
		k.bild:SetTexture((not Geheim(bild) and bild) or BILD)
		k:SetAlpha(1)
		k:Show()
		if Lebt() then
			tot = false
			local hp, max = UnitHealth("pet"), UnitHealthMax("pet")
			if not Geheim(hp) and not Geheim(max) and max and max > 0 then gesundheit = hp / max end
			local r, g, b = 0.4, 0.85, 0.4
			if gesundheit < 0.25 then r, g, b = 0.89, 0.29, 0.29 elseif gesundheit < 0.5 then r, g, b = 0.95, 0.8, 0.2 end
			local n = math.ceil(PUNKTE * math.max(0, math.min(1, gesundheit)))
			for i, t in ipairs(bogen) do
				t:Show()
				if i <= n then t:SetVertexColor(r, g, b, A(0.85)) else t:SetVertexColor(0.25, 0.25, 0.25, A(0.3)) end
			end
			k.bild:SetDesaturated(false)
			k.text:SetText(gesundheit < 1 and (math.floor(gesundheit * 100 + 0.5) .. "%") or "")
			k.text:SetTextColor(r, g, b)
			RandFarbe(k, true)
			Fluessig(k, "tier", (gesundheit < 1) and (1 - gesundheit) or 0, 1, false)
			return
		end
		if da then tot = true end
		Fluessig(k, "tier", 0, 1, false)
		k.bild:SetDesaturated(true)
		-- every demon but the imp costs a soul shard: show how many you carry
		if Letzter() and Letzter() ~= WICHTEL then
			local n = Splitter()
			k.text:SetText(tostring(n))
			if n > 0 then k.text:SetTextColor(0.8, 0.6, 1) else k.text:SetTextColor(0.89, 0.29, 0.29) end
		else
			k.text:SetText("")
		end
		RandFarbe(k, geopfert)
		local blinkt = ImKampf() and not ruhig and not geopfert
		if blinkt then Arc.tempo.blinkt = true end
		for _, t in ipairs(bogen) do
			t:Show()
			if geopfert then t:SetVertexColor(0.25, 0.25, 0.25, A(0.35))
			else t:SetVertexColor(0.95, 0.2, 0.2, A(blinkt and puls or 0.6)) end
		end
		if blinkt and db.warnung ~= false then
			zeilen[#zeilen + 1] = tot and T("Your demon is dead!") or T("No demon!")
		end
	end
end

---------------------------------------------------------------------------
-- Hunter: three arcs and three icons in quadrant 1
--   outer arc  = ammo: fills with the quiver, number in the gap = shots left
--                (white from half, yellow under half or no quiver,
--                 red under 200 or 15 %, see AmmoStatus)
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
		munBogen.setup = function() return { 0.95, 0.95, 0.95 } end
		tierBogen.setup = function() return Jaeger.Kann("tier") and { 0.4, 0.85, 0.4 } or nil end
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
		-- 17 Dec 2026: a faint grey line keeps its place, like the other classes
		for _, t in ipairs(bogen) do t:Show(); t:SetVertexColor(0.25, 0.25, 0.25, A(0.35)) end
	end

	-- draws the hunter arcs and icons; returns warning lines for the middle
	-- learned already? (for the setup)
	function Jaeger.Kann(key)
		if key == "aspekt" then return KenntAspekt() and true or false end
		if key == "tier" then return Kennt(RUF_TIER) and true or false end
		return true
	end

	if aspBogen then
		aspBogen.setup = function() return Jaeger.Kann("aspekt") and ((aspekt and ASPEKT_FARBE[aspekt.key]) or ASPEKT_FARBE.hawk) or nil end
	end

	function Jaeger.Zeichnen(puls)
		local zeilen = {}
		if not istJaeger then return zeilen end
		local kampf = ImKampf()
		local ruhig = UnitIsDeadOrGhost("player") or (UnitOnTaxi and UnitOnTaxi("player"))

		-- ammo (bag scan twice a second is enough)
		if GetTime() - munZeit > 1 then
			munZeit = GetTime()
			munition = H() and H().Ammo() or nil
		end
		local k = Jaeger.munition
		if munition then
			local st = munition
			-- white (29 Dec 2026, Andreas): green looked the same as the pet's health
			local r, g, b = 0.95, 0.95, 0.95
			if st.low then r, g, b = 0.89, 0.29, 0.29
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
			RandFarbe(k, not st.low)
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
				if fehlt then Arc.tempo.blinkt = true end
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
				if blinkt then Arc.tempo.blinkt = true end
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
