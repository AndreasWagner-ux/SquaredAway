-- Squared Away - Liquid.lua
-- Liquid that refills an icon while its cooldown runs (Andreas, 10 Dec 2026):
-- healing potion red, mana potion blue, bandage linen. Idea seen in ManaRise;
-- this is our own code and our own textures (Media/liquid_*.tga, drawn by
-- tools/make_liquid.py).
--
-- How it works, per icon:
--   * The fill level is worked out in Lua from the time left (no secret values
--     here: the cooldown comes from GetItemCooldown / the bandage debuff).
--   * Plain layers: dark above the liquid, the liquid colour below, darker
--     toward the bottom.
--   * A wave band on the fill line: dark above the curve, liquid below, a bright
--     crest on the curve and a dimmer back wave. The wave textures are two icons
--     wide and slide sideways by one icon width per loop with a native
--     Translation animation (TextureCoordTranslation from Lua does not work on
--     the Forever client). A mask the size of the icon clips them.
--   * Bubbles rise with Translation + Alpha loops, clipped by a second mask that
--     ends just below the wave troughs.
--   * When the cooldown ends: one glint across the icon.
--   * In combat the waves and bubbles slow down, the level keeps rising.
-- No Lua runs per frame for the motion; Arc.lua sets the level 20 times a second.
-- If the client lacks anything (mask textures), the icon stays as it was.

local _, ns = ...

local Fl = {}
ns.Fluessig = Fl

local MEDIA = "Interface\\AddOns\\SquaredAway\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"

local HALB = 3        -- half the height of the wave band (pixels on a 34 px icon)
local TAL = 1.6       -- deepest point of the front wave below the fill line
local HINTEN = 0.8    -- the back wave sits a little higher
local WELLE = 2.8     -- seconds for one wave loop (front); the back wave is slower
local RUHIG = 1.9     -- in combat everything moves this much slower

-- colours: liquid, crest, back wave, bubbles
local FARBEN = {
	heil = { 0.86, 0.07, 0.09 },
	mana = { 0.16, 0.42, 1.00 },
	verband = { 0.93, 0.89, 0.80 },
	-- quadrant 1 (10 Dec 2026): paladin blessing and seal, hunter pet and ammo;
	-- the other quadrant 1 icons pass their arc colour as a table
	segen = { 0.95, 0.82, 0.35 },
	siegel = { 0.94, 0.62, 0.15 },
	tier = { 0.80, 0.10, 0.10 },
	munition = { 0.80, 0.55, 0.25 },
}
local FUELL_ALPHA = { heil = 0.62, mana = 0.62, verband = 0.50 }

local function Hell(c, k)
	return math.min(1, c[1] + k), math.min(1, c[2] + k), math.min(1, c[3] + k)
end

local function ImKampf()
	return InCombatLockdown() or UnitAffectingCombat("player")
end

-- bubbles: x as a share of the icon width from the centre, size, seconds, rise (share of the height)
local BLASEN = {
	{ -0.25, 4, 2.4, 0.75 }, { 0.05, 3, 3.0, 0.60 }, { 0.28, 4, 2.7, 0.70 }, { -0.08, 3, 3.3, 0.55 },
}

-- the number sits in the middle, white, without the dark stripe (shared with the wind)
local function ZahlMitte(k)
	if not k.text then return end
	k.text.ohneStreifen = true
	if k.streifen then k.streifen:Hide() end
	k.text:ClearAllPoints()
	k.text:SetPoint("CENTER", k, "CENTER", 0, 0)
end
local function ZahlZurueck(k)
	if not k.text then return end
	k.text.ohneStreifen = nil
	k.text:ClearAllPoints()
	if k.streifen then
		k.text:SetPoint("CENTER", k.streifen, "CENTER", 0, 0)
		local t = k.text:GetText()
		if t and t ~= "" then k.streifen:Show() end
	else
		k.text:SetPoint("BOTTOM", k, "BOTTOM", 0, 2)
	end
end

local Obj = {}
Obj.__index = Obj

local function Bauen(k, art)
	local icon = k.bild or k
	local o = setmetatable({ k = k, icon = icon, art = art, aktiv = false, anteil = 0 }, Obj)
	local farbe = (type(art) == "table" and art) or FARBEN[art] or FARBEN.heil
	o.farbe = farbe

	-- the icon's shape: everything is clipped to it
	local maske = k:CreateMaskTexture()
	maske:SetTexture(WHITE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	maske:SetAllPoints(icon)
	o.maske = maske
	-- the liquid only, below the wave troughs: for the bubbles
	local innen = k:CreateMaskTexture()
	innen:SetTexture(WHITE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	o.innen = innen

	o.alle = {}
	local function Tex(ebene, datei, mischung, m)
		local t = k:CreateTexture(nil, "ARTWORK", nil, ebene)
		t:SetTexture(datei)
		t:SetBlendMode(mischung)
		t:AddMaskTexture(m or maske)
		t:Hide()
		o.alle[#o.alle + 1] = t
		return t
	end

	o.dunkel = Tex(1, WHITE, "BLEND")
	o.dunkel:SetVertexColor(0, 0, 0)
	o.dunkel:SetAlpha(0.55)
	o.fuell = Tex(1, WHITE, "BLEND")
	o.fuell:SetVertexColor(farbe[1], farbe[2], farbe[3])
	o.fuell:SetAlpha(FUELL_ALPHA[art] or 0.6)
	o.tiefe = Tex(3, MEDIA .. "liquid_depth", "BLEND")
	o.tiefe:SetVertexColor(farbe[1] * 0.2, farbe[2] * 0.2, farbe[3] * 0.25)
	o.tiefe:SetAlpha(0.55)

	o.hinten = Tex(4, MEDIA .. "liquid_back", "ADD")
	o.hinten:SetVertexColor(Hell(farbe, 0.25))
	o.hinten:SetAlpha(0.45)
	o.oben = Tex(5, MEDIA .. "liquid_top", "BLEND")
	o.oben:SetVertexColor(0, 0, 0)
	o.oben:SetAlpha(0.55)               -- the same as the dark layer above it
	o.koerper = Tex(5, MEDIA .. "liquid_body", "BLEND")
	o.koerper:SetVertexColor(farbe[1], farbe[2], farbe[3])
	o.koerper:SetAlpha(FUELL_ALPHA[art] or 0.6)   -- the same as the liquid below it
	o.kamm = Tex(6, MEDIA .. "liquid_crest", "ADD")
	o.kamm:SetVertexColor(Hell(farbe, 0.4))
	o.kamm:SetAlpha(0.9)

	-- waves: front three move left together, the back wave right and slower
	o.wellen = {}
	local function Welle(t, richtung, dauer, heben)
		local g = t:CreateAnimationGroup()
		g:SetLooping("REPEAT")
		local a = g:CreateAnimation("Translation")
		a:SetDuration(dauer)
		o.wellen[#o.wellen + 1] = { t = t, g = g, a = a, richtung = richtung, dauer = dauer, heben = heben }
	end
	Welle(o.oben, 1, WELLE, 0)
	Welle(o.koerper, 1, WELLE, 0)
	Welle(o.kamm, 1, WELLE, 0)
	Welle(o.hinten, -1, WELLE * 1.6, HINTEN)

	-- bubbles (extra: if the client refuses them, the waves stay)
	o.blasen = {}
	pcall(function()
		for i, b in ipairs(BLASEN) do
			local t = Tex(6, MEDIA .. "liquid_bubble", "ADD", innen)
			t:SetVertexColor(Hell(farbe, 0.5))
			t:SetSize(b[2], b[2])
			local g = t:CreateAnimationGroup()
			g:SetLooping("REPEAT")
			local hoch = g:CreateAnimation("Translation")
			hoch:SetSmoothing("IN")
			hoch:SetOrder(1)
			local ein = g:CreateAnimation("Alpha")
			ein:SetFromAlpha(0)
			ein:SetToAlpha(0.9)
			ein:SetDuration(0.4)
			ein:SetOrder(1)
			local aus = g:CreateAnimation("Alpha")
			aus:SetFromAlpha(0.9)
			aus:SetToAlpha(0)
			aus:SetDuration(0.6)
			aus:SetOrder(1)
			o.blasen[i] = { t = t, g = g, hoch = hoch, ein = ein, aus = aus, b = b, verzug = (i * 0.83) % 2.2 }
		end
	end)

	-- the glint when the cooldown is over
	-- vertex colour first, then alpha 0: only their animations make them visible
	o.glanz = Tex(7, MEDIA .. "liquid_glint", "ADD")
	o.glanz:SetVertexColor(1, 1, 1)
	o.glanz:SetAlpha(0)
	o.blitz = Tex(7, WHITE, "ADD")
	o.blitz:SetVertexColor(Hell(farbe, 0.6))
	o.blitz:SetAlpha(0)
	o.blitz:SetAllPoints(icon)
	do
		local g = o.glanz:CreateAnimationGroup()
		local zug = g:CreateAnimation("Translation")
		zug:SetDuration(0.55)
		zug:SetSmoothing("IN_OUT")
		zug:SetOrder(1)
		local ein = g:CreateAnimation("Alpha")
		ein:SetFromAlpha(0)
		ein:SetToAlpha(1)
		ein:SetDuration(0.12)
		ein:SetOrder(1)
		local aus = g:CreateAnimation("Alpha")
		aus:SetFromAlpha(1)
		aus:SetToAlpha(0)
		aus:SetStartDelay(0.35)
		aus:SetDuration(0.2)
		aus:SetOrder(1)
		g:SetScript("OnFinished", function() o.glanz:Hide() end)
		g:SetScript("OnStop", function() o.glanz:Hide() end)
		o.glanzG, o.glanzZug = g, zug
		local bg = o.blitz:CreateAnimationGroup()
		local b1 = bg:CreateAnimation("Alpha")
		b1:SetFromAlpha(0)
		b1:SetToAlpha(0.45)
		b1:SetDuration(0.08)
		b1:SetOrder(1)
		local b2 = bg:CreateAnimation("Alpha")
		b2:SetFromAlpha(0.45)
		b2:SetToAlpha(0)
		b2:SetDuration(0.35)
		b2:SetOrder(2)
		bg:SetScript("OnFinished", function() o.blitz:Hide() end)
		bg:SetScript("OnStop", function() o.blitz:Hide() end)
		o.blitzG = bg
	end
	return o
end

-- Build the liquid for one icon. art: a name from FARBEN, or a colour { r, g, b }.
-- Returns nil if this client cannot do it (the icon then works as before).
function Fl.Anbringen(k, art)
	if not (k and k.CreateMaskTexture) then return nil end
	local ok, o = pcall(Bauen, k, art)
	if ok then return o end
	return nil
end

-- size of the icon right now (it can change with the arc size)
function Obj:Masse()
	local w, h = self.icon:GetWidth(), self.icon:GetHeight()
	if type(w) ~= "number" or w <= 0 then w = 34 end
	if type(h) ~= "number" or h <= 0 then h = 34 end
	return w, h
end

-- Start the loops (or restart them after a size or combat change).
function Obj:Starten()
	local w, h = self:Masse()
	local tempo = ImKampf() and RUHIG or 1
	self.w, self.h, self.tempo = w, h, tempo
	for _, wl in ipairs(self.wellen) do
		wl.g:Stop()
		wl.a:SetOffset(-wl.richtung * w, 0)
		wl.a:SetDuration(wl.dauer * tempo)
		wl.t:SetWidth(2 * w)
		wl.t:SetHeight(2 * HALB)
	end
	for _, bl in ipairs(self.blasen) do
		local b = bl.b
		bl.g:Stop()
		bl.t:ClearAllPoints()
		bl.t:SetPoint("BOTTOM", self.icon, "BOTTOM", b[1] * w, 1)
		local dauer = b[3] * tempo
		bl.hoch:SetOffset((b[1] > 0) and -1 or 1, b[4] * h)
		bl.hoch:SetDuration(dauer)
		bl.hoch:SetStartDelay(bl.verzug)
		bl.ein:SetStartDelay(bl.verzug)
		bl.aus:SetStartDelay(bl.verzug + dauer - 0.6)
		bl.t:SetAlpha(0)
	end
	-- level last: it shows the bubbles (only now set up) when there is room
	self.blasenAn = nil
	self.pegel = nil
	self:Pegel(true)
	for _, wl in ipairs(self.wellen) do
		wl.t:Show()
		wl.g:Play()
	end
end

-- bubbles only where there is enough liquid for them
function Obj:BlasenZeigen()
	local an = self.aktiv and (self.anteil * self.h) > (HALB + 4)
	if an == self.blasenAn then return end
	self.blasenAn = an
	for _, bl in ipairs(self.blasen) do
		if an then
			bl.t:Show()
			bl.g:Play()
		else
			bl.g:Stop()
			bl.t:Hide()
		end
	end
end

-- Put every layer at the current fill level (only when it moved a little).
function Obj:Pegel(immer)
	local w, h = self.w, self.h
	local y = self.anteil * h
	if not immer and self.pegel and math.abs(self.pegel - y) < 0.2 then return end
	self.pegel = y
	local icon = self.icon
	-- dark above the wave band, liquid and depth below it
	local obenH = h - y - HALB
	if obenH > 0.05 then
		self.dunkel:ClearAllPoints()
		self.dunkel:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
		self.dunkel:SetPoint("TOPRIGHT", icon, "TOPRIGHT", 0, 0)
		self.dunkel:SetHeight(obenH)
		self.dunkel:Show()
	else
		self.dunkel:Hide()
	end
	local untenH = y - HALB
	if untenH > 0.05 then
		for _, t in ipairs({ self.fuell, self.tiefe }) do
			t:ClearAllPoints()
			t:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 0, 0)
			t:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
			t:SetHeight(untenH)
			t:Show()
		end
	else
		self.fuell:Hide()
		self.tiefe:Hide()
	end
	-- the wave band, centred on the fill line
	for _, wl in ipairs(self.wellen) do
		local x0 = (wl.richtung > 0) and 0 or -w
		wl.t:ClearAllPoints()
		wl.t:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", x0, y - HALB + wl.heben)
	end
	-- the bubbles' mask: from the bottom up to just below the wave troughs
	self.innen:ClearAllPoints()
	self.innen:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 0, 0)
	self.innen:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
	self.innen:SetHeight(math.max(0.1, y - TAL - 0.5))
	self:BlasenZeigen()
end

-- Show the liquid at a fill level (0 = just used, 1 = ready).
function Obj:Zeigen(anteil)
	if anteil < 0 then anteil = 0 elseif anteil > 1 then anteil = 1 end
	self.anteil = anteil
	local k = self.k
	if not self.aktiv then
		self.aktiv = true
		self.glanzG:Stop()
		self.blitzG:Stop()
		self:Starten()
		ZahlMitte(k)
	else
		local w, h = self:Masse()
		local tempo = ImKampf() and RUHIG or 1
		if w ~= self.w or h ~= self.h or tempo ~= self.tempo then
			self:Starten()
		else
			self:Pegel(false)
		end
	end
	k:SetAlpha(1)
	if k.text then k.text:SetTextColor(1, 1, 1) end
end

-- Take the liquid away. fertig = the cooldown is over (not: potion gone):
-- then one glint, if the liquid was nearly full.
function Obj:Aus(fertig)
	if not self.aktiv then return end
	local voll = self.anteil >= 0.9
	self.aktiv = false
	self.blasenAn = nil
	for _, wl in ipairs(self.wellen) do wl.g:Stop() end
	for _, bl in ipairs(self.blasen) do bl.g:Stop() end
	for _, t in ipairs(self.alle) do
		if t ~= self.glanz and t ~= self.blitz then t:Hide() end
	end
	ZahlZurueck(self.k)
	if fertig and voll then
		local w, h = self:Masse()
		self.glanz:ClearAllPoints()
		self.glanz:SetSize(w, h)
		self.glanz:SetPoint("CENTER", self.icon, "CENTER", -w, 0)
		self.glanzZug:SetOffset(2 * w, 0)
		self.glanz:Show()
		self.glanzG:Play()
		self.blitz:Show()
		self.blitzG:Play()
	end
end

function Obj:IstAktiv() return self.aktiv end

-- New colour for an existing liquid (13 Dec 2026: action bar slots can get another potion)
function Obj:Farbe(farbe)
	if not farbe or farbe == self.farbe then return end
	self.farbe = farbe
	self.fuell:SetVertexColor(farbe[1], farbe[2], farbe[3])
	self.tiefe:SetVertexColor(farbe[1] * 0.2, farbe[2] * 0.2, farbe[3] * 0.25)
	self.hinten:SetVertexColor(Hell(farbe, 0.25))
	self.koerper:SetVertexColor(farbe[1], farbe[2], farbe[3])
	self.kamm:SetVertexColor(Hell(farbe, 0.4))
	for _, bl in ipairs(self.blasen) do bl.t:SetVertexColor(Hell(farbe, 0.5)) end
	self.blitz:SetVertexColor(Hell(farbe, 0.6))
end

---------------------------------------------------------------------------
-- Wind for the windstone (Andreas, 10 Dec 2026): liquid would look odd there.
-- While the cooldown runs, pale wind streaks blow over the darkened icon from
-- right to left, two layers (near fast and strong, far slow and faint). The
-- closer the end of the cooldown, the fainter they get: the wind calms down.
-- When the stone is ready: a short swirl. Same building blocks as the liquid:
-- icon mask, Translation loops on textures two icons wide, no Lua per frame.
---------------------------------------------------------------------------
local WIND_FARBE = { 0.80, 0.94, 1.00 }

local Wind = {}
Wind.__index = Wind

local function WindBauen(k)
	local icon = k.bild or k
	local o = setmetatable({ k = k, icon = icon, aktiv = false, anteil = 0 }, Wind)
	local maske = k:CreateMaskTexture()
	maske:SetTexture(WHITE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	maske:SetAllPoints(icon)
	o.alle = {}
	local function Tex(ebene, datei, mischung)
		local t = k:CreateTexture(nil, "ARTWORK", nil, ebene)
		t:SetTexture(datei)
		t:SetBlendMode(mischung)
		t:AddMaskTexture(maske)
		t:Hide()
		o.alle[#o.alle + 1] = t
		return t
	end
	o.dunkel = Tex(1, WHITE, "BLEND")
	o.dunkel:SetVertexColor(0, 0, 0)
	o.dunkel:SetAlpha(0.35)
	o.dunkel:SetAllPoints(icon)
	o.schichten = {}
	local function Schicht(datei, ebene, dauer, staerke)
		local t = Tex(ebene, MEDIA .. datei, "ADD")
		t:SetVertexColor(WIND_FARBE[1], WIND_FARBE[2], WIND_FARBE[3])
		local g = t:CreateAnimationGroup()
		g:SetLooping("REPEAT")
		local a = g:CreateAnimation("Translation")
		a:SetDuration(dauer)
		o.schichten[#o.schichten + 1] = { t = t, g = g, a = a, staerke = staerke }
	end
	Schicht("wind_far", 4, 2.6, 0.55)
	Schicht("wind_near", 5, 1.5, 1.0)
	-- the swirl when the stone is ready
	o.wirbel = Tex(7, MEDIA .. "wind_swirl", "ADD")
	o.wirbel:SetVertexColor(WIND_FARBE[1], WIND_FARBE[2], WIND_FARBE[3])
	o.wirbel:SetAlpha(0)
	o.wirbel:SetAllPoints(icon)
	local g = o.wirbel:CreateAnimationGroup()
	local dreh = g:CreateAnimation("Rotation")
	dreh:SetDegrees(-300)
	dreh:SetDuration(0.7)
	dreh:SetSmoothing("OUT")
	dreh:SetOrder(1)
	local ein = g:CreateAnimation("Alpha")
	ein:SetFromAlpha(0)
	ein:SetToAlpha(1)
	ein:SetDuration(0.15)
	ein:SetOrder(1)
	local aus = g:CreateAnimation("Alpha")
	aus:SetFromAlpha(1)
	aus:SetToAlpha(0)
	aus:SetStartDelay(0.4)
	aus:SetDuration(0.3)
	aus:SetOrder(1)
	g:SetScript("OnFinished", function() o.wirbel:Hide() end)
	g:SetScript("OnStop", function() o.wirbel:Hide() end)
	o.wirbelG = g
	return o
end

-- Build the wind for one icon; nil if this client cannot do it.
function Fl.WindAnbringen(k)
	if not (k and k.CreateMaskTexture) then return nil end
	local ok, o = pcall(WindBauen, k)
	if ok then return o end
	return nil
end

function Wind:Starten()
	local w, h = Obj.Masse(self)
	self.w, self.h = w, h
	for _, sc in ipairs(self.schichten) do
		sc.g:Stop()
		sc.t:ClearAllPoints()
		sc.t:SetPoint("TOPLEFT", self.icon, "TOPLEFT", 0, 0)
		sc.t:SetSize(2 * w, h)
		sc.a:SetOffset(-w, 0)
		sc.t:Show()
		sc.g:Play()
	end
	self.dunkel:Show()
end

-- anteil: 0 = just used (strong wind), 1 = ready (calm)
function Wind:Zeigen(anteil)
	if anteil < 0 then anteil = 0 elseif anteil > 1 then anteil = 1 end
	self.anteil = anteil
	local k = self.k
	if not self.aktiv then
		self.aktiv = true
		self.wirbelG:Stop()
		self:Starten()
		ZahlMitte(k)
	else
		local w, h = Obj.Masse(self)
		if w ~= self.w or h ~= self.h then self:Starten() end
	end
	-- the wind calms down: strong right after use, a breath at the end
	local kraft = 0.2 + 0.8 * (1 - anteil)
	for _, sc in ipairs(self.schichten) do sc.t:SetAlpha(sc.staerke * kraft) end
	k:SetAlpha(1)
	if k.text then k.text:SetTextColor(1, 1, 1) end
end

-- fertig = the cooldown just ended: one swirl
function Wind:Aus(fertig)
	if not self.aktiv then return end
	local voll = self.anteil >= 0.9
	self.aktiv = false
	for _, sc in ipairs(self.schichten) do sc.g:Stop() end
	for _, t in ipairs(self.alle) do
		if t ~= self.wirbel then t:Hide() end
	end
	ZahlZurueck(self.k)
	if fertig and voll then
		self.wirbel:Show()
		self.wirbelG:Play()
	end
end

function Wind:IstAktiv() return self.aktiv end
