-- Squared Away: leyline arrow for Skyborne (9 Dec 2026, Andreas)
-- A round arrow like Fieldkit's herb arrow, with the racial's icon: it points to the nearest
-- node. High Order (Alliance): leylines, Read Leyline. Windshaper (Horde): elemental
-- convergences, Skysight.
-- Needs the addon "Skyborne Leyline & Convergence Marker" (tr0tsky), loaded for this character:
-- the arrow reads its locations (SLLCM_Data, minus the ones it retired), its self-found and shared
-- lists and its "last seen" stamps (SkyborneMarkerDB). It adds nothing to them.
-- Leylines come and go at fixed spots (no addon can see which are up), so: recently seen ones first,
-- an empty one is skipped for 30 minutes, and so is one you just used. The arrow stays on while the
-- long buff runs (13 Dec 2026: it can be charged again at any time).
-- Left-click casts the racial, Shift + drag moves the arrow, right-click skips the leyline for ten minutes.
-- License: GPL-3.0-or-later

local ADDON, ns = ...
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })

-- per faction: racial, long buff, the marker addon's data key, ring colour
local KINDS = {
    Alliance = { spell = 1259705, buff = 1259691, key = "LeyLines", icon = 236219, color = { 0.7, 0.45, 1 },
        name = "Leyline" },
    Horde = { spell = 1259686, buff = 1270893, key = "ElementalConvergences", color = { 0.3, 0.85, 0.8 },
        name = "Elemental Convergence" },
}
local function Kind() return KINDS[UnitFactionGroup("player")] or KINDS.Alliance end
local SAME = 70      -- yards: closer than this is the same node (the racial reaches about 30 yd)
local RETIRED = 30   -- yards: a point the marker addon retired as a bad report
local REACHED = 12   -- yards: you are there
local SKIP = 600     -- seconds a skipped leyline stays skipped
local RECENT = 3600  -- seconds: seen this lately by anyone counts as "recently seen"
local LEVELS = 2     -- a zone whose lowest level is more than this above yours is left out
local GROUP = 200    -- yards: "more nearby" in the tooltip
local MARKER = "SkyborneLeyLineConvergenceMarker"
local LONG = 60      -- a buff longer than this means "at a leyline"
local floor, sqrt, sin, cos, atan2, abs, pi = math.floor, math.sqrt, math.sin, math.cos, math.atan2, math.abs, math.pi

local function DB()
    SquaredAwayDB = SquaredAwayDB or {}
    local d = SquaredAwayDB
    -- own finds of the first builds: the marker addon keeps those now
    d.ley, d.leyOwn = nil, nil
    return d
end

-- the marker addon, loaded for this character?
local function MarkerOn()
    local loaded
    if C_AddOns and C_AddOns.IsAddOnLoaded then loaded = C_AddOns.IsAddOnLoaded(MARKER)
    elseif IsAddOnLoaded then loaded = IsAddOnLoaded(MARKER) end
    return loaded and type(SLLCM_Data) == "table" and true or false
end
local function MarkerDB() return type(SkyborneMarkerDB) == "table" and SkyborneMarkerDB or nil end
-- points found not to be there (9 Dec 2026): never shown again, per faction
local function Bad()
    local d = DB()
    d.leyBad = d.leyBad or {}
    d.leyBad[Kind().key] = d.leyBad[Kind().key] or {}
    return d.leyBad[Kind().key]
end
-- empty when you got there: leylines come and go at fixed spots, so skipped for a while, not for good
local MISS = 30 * 60
local function Miss()
    local d = DB()
    d.leyMiss = d.leyMiss or {}
    d.leyMiss[Kind().key] = d.leyMiss[Kind().key] or {}
    local m, now = d.leyMiss[Kind().key], GetServerTime()
    for k, t in pairs(m) do if t <= now then m[k] = nil end end
    -- the first build of 9 Dec marked empty points as bad for good: make those a miss too
    if not d.leyBadFixed then
        for _, list in pairs(d.leyBad or {}) do wipe(list) end
        d.leyBadFixed = true
    end
    return m
end
local function PKey(p) return p.m .. ":" .. p.x .. ":" .. p.y end
local function Secret(v) return issecretvalue and issecretvalue(v) end
local function Char() return ns.KontoUndChar and ns.KontoUndChar() or {} end
local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4ffSquared Away:|r " .. msg) end

local function Knows()
    local id = Kind().spell
    if IsPlayerSpell then return IsPlayerSpell(id) end
    return IsSpellKnown and IsSpellKnown(id)
end

------------------------------------------------------------
-- positions
------------------------------------------------------------
local function World(map, x, y)
    if not (map and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
    local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not ok or not cont or not pos then return end
    local wx, wy = pos.x, pos.y
    if pos.GetXY then wx, wy = pos:GetXY() end
    if type(wx) ~= "number" then return end
    return cont, wx, wy
end

local function PlayerMapPos()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or type(map) ~= "number" then return end
    local ok2, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
    if not ok2 or not pos or not pos.GetXY then return end
    local x, y = pos:GetXY()
    if type(x) ~= "number" then return end
    return map, x, y
end

local function ZoneName(map)
    local ok, info = pcall(C_Map.GetMapInfo, map)
    return ok and info and info.name or "?"
end

-- every known node of this faction with its world position, from the marker addon:
-- its list, your self-found ones and the ones other players shared (unless it is set to self-found only)
local nodes, nodesAt = {}, 0
local function NewestSeen(seen, c, wx, wy)
    local t
    for _, q in ipairs(seen) do
        if q.c == c and (q.wx - wx) ^ 2 + (q.wy - wy) ^ 2 < SAME * SAME then
            if not t or q.t > t then t = q.t end
        end
    end
    return t
end
local function BuildNodes()
    wipe(nodes)
    nodesAt = GetTime()
    if not MarkerOn() then return end
    local key, mdb = Kind().key, MarkerDB()
    local lists = {}
    if mdb and mdb.selfOnly then
        lists[1] = mdb.found and mdb.found[key]
    else
        lists[1] = SLLCM_Data[key]
        lists[2] = mdb and mdb.found and mdb.found[key]
        lists[3] = mdb and mdb.shared and mdb.shared[key]
    end
    local seenAll = mdb and mdb.seen and mdb.seen[key] or {}
    for _, maps in ipairs(lists) do
        for map, list in pairs(maps or {}) do
            -- this zone's sightings, with the map on each, for NewestSeen
            local seen = {}
            for _, q in ipairs(seenAll[map] or {}) do
                if type(q) == "table" and type(q[1]) == "number" and type(q[2]) == "number" and type(q[3]) == "number" then
                    local c, wx, wy = World(map, q[1], q[2])
                    if c then seen[#seen + 1] = { c = c, wx = wx, wy = wy, t = q[3] } end
                end
            end
            for _, p in ipairs(list) do
                local x, y = p[1], p[2]
                if type(x) == "number" and type(y) == "number" then
                    local c, wx, wy = World(map, x, y)
                    if c then
                        -- the same node twice (self-found and in the list): keep one
                        local dup
                        for _, o in ipairs(nodes) do
                            if o.m == map and o.c == c and (o.wx - wx) ^ 2 + (o.wy - wy) ^ 2 < SAME * SAME then dup = o; break end
                        end
                        if not dup then
                            nodes[#nodes + 1] = { m = map, x = x, y = y, c = c, wx = wx, wy = wy,
                                seen = NewestSeen(seen, c, wx, wy) }
                        end
                    end
                end
            end
        end
    end
end

-- lowest level of a zone (nil: not known), cached
local minLevel = {}
local function ZoneMin(map)
    if minLevel[map] == nil then
        local v = false
        if C_Map and C_Map.GetMapLevels then
            local ok, lo = pcall(C_Map.GetMapLevels, map)
            if ok and type(lo) == "number" and lo > 0 then v = lo end
        end
        minLevel[map] = v
    end
    return minLevel[map] or nil
end

-- the long buff (Attuned / Charged, 60 min): seconds left, or nil.
-- In combat Forever hides auras from addons: then the end time seen last out of combat counts
-- (10 Dec 2026: the arrow came up in every fight because the buff looked gone).
local buffEnde
local function LongBuff()
    local kampf = InCombatLockdown() or UnitAffectingCombat("player")
    local U = C_UnitAuras
    local a
    if U and U.GetPlayerAuraBySpellID then
        local ok, r = pcall(U.GetPlayerAuraBySpellID, Kind().buff)
        if ok and r and not Secret(r) then a = r end
    end
    if a then
        local e = a.expirationTime
        if Secret(e) or type(e) ~= "number" or e <= 0 then
            if not (buffEnde and buffEnde > GetTime()) then buffEnde = GetTime() + 3600 end
        else
            buffEnde = e
        end
    elseif not kampf then
        buffEnde = nil
    end
    if buffEnde and buffEnde > GetTime() then return buffEnde - GetTime() end
    buffEnde = nil
end

------------------------------------------------------------
-- the arrow
------------------------------------------------------------
local frame, ring, icon, arrow, dist, label
local target, nextPick = nil, 0
local skipped = {}

-- round, the same way as Fieldkit's arrow: a mask texture on the frame
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local function Round(tex)
    if tex.AddMaskTexture and frame and frame.CreateMaskTexture then
        local m = frame:CreateMaskTexture()
        m:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(tex)
        tex:AddMaskTexture(m)
    elseif tex.SetMask then
        tex:SetMask(MASK)
    end
end

local function Place()
    local c = Char()
    frame:ClearAllPoints()
    frame:SetPoint("TOP", UIParent, "TOP", c.leyX or 120, c.leyY or -150)
end

-- 15 Dec 2026 (Andreas): left-click on the arrow casts the racial. Only a secure button may cast,
-- so an invisible one lies over the arrow. It belongs to UIParent and is placed by coordinates
-- (the arrow stays a normal frame that may hide in a fight); the game locks its place in combat.
local castBtn, SyncCast
local function RacialName()
    local id = Kind().spell
    local n
    if C_Spell and C_Spell.GetSpellName then n = C_Spell.GetSpellName(id)
    elseif GetSpellInfo then n = GetSpellInfo(id) end
    if n and not Secret(n) and n ~= "" then return n end
end
SyncCast = function()
    if InCombatLockdown() or frame.moving then return end
    local x, y = frame:GetCenter()
    local spell = RacialName()
    if not (frame:IsShown() and x and spell) then
        if castBtn then castBtn:Hide() end
        return
    end
    local b = castBtn
    if not b then
        b = CreateFrame("Button", "SquaredAwayLeyCast", UIParent, "SecureActionButtonTemplate")
        castBtn = b
        b:SetSize(frame:GetWidth(), frame:GetHeight())
        b:SetFrameStrata(frame:GetFrameStrata())
        b:SetFrameLevel(frame:GetFrameLevel() + 5)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:RegisterForDrag("LeftButton")
        b:SetAttribute("type1", "spell")
        b:SetAttribute("shift-type1", "none") -- Shift + drag moves the arrow
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
        hl:SetBlendMode("ADD")
        hl:SetSize(48, 48)
        hl:SetPoint("CENTER", b, "TOP", 0, -32)
        -- everything else goes on to the arrow: tooltip, right-click, moving
        for _, s in ipairs({ "OnEnter", "OnLeave", "OnMouseUp", "OnDragStart", "OnDragStop" }) do
            b:HookScript(s, function(_, ...)
                local h = frame:GetScript(s)
                if h then h(frame, ...) end
                if s == "OnDragStop" then SyncCast() end
            end)
        end
    end
    if b.spell ~= spell then b.spell = spell; b:SetAttribute("spell1", Kind().spell) end
    -- by its ID and without a target, like the action bar: by name and on "player" the buff could
    -- not be renewed while it ran (29 Dec 2026, Andreas)
    if b.x ~= x or b.y ~= y then
        b.x, b.y = x, y
        b:ClearAllPoints()
        b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    end
    b:Show()
end

local Update
local function Make()
    frame = CreateFrame("Frame", "SquaredAwayLeyArrow", UIParent)
    frame:SetSize(64, 90)
    frame:SetFrameStrata("DIALOG") -- 23 Dec 2026 (Andreas): always above every window
    frame:SetFrameLevel(400)
    frame:SetClampedToScreen(true)
    local gold = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    gold:SetSize(40, 40); gold:SetPoint("TOP", 0, -12)
    gold:SetTexture("Interface\\Buttons\\WHITE8x8")
    local col = Kind().color
    gold:SetVertexColor(col[1], col[2], col[3], 1)
    Round(gold)
    ring = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    ring:SetSize(36, 36); ring:SetPoint("CENTER", gold, "CENTER")
    ring:SetTexture("Interface\\Buttons\\WHITE8x8"); ring:SetVertexColor(0.05, 0.05, 0.05, 1)
    Round(ring)
    icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(32, 32); icon:SetPoint("CENTER", ring, "CENTER")
    icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(Kind().spell)) or "Interface\\Icons\\Spell_Arcane_Arcane04")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    Round(icon)
    arrow = frame:CreateTexture(nil, "OVERLAY")
    local ok = pcall(arrow.SetAtlas, arrow, "Navigation-Tracked-Arrow", false)
    if not ok or not arrow:GetAtlas() then arrow:SetTexture("Interface\\Minimap\\MinimapArrow") end
    arrow:SetSize(22, 18)
    dist = ns.Arc.Sparsam(frame:CreateFontString(nil, "OVERLAY", "GameFontNormal"), true)
    dist:SetPoint("TOP", ring, "BOTTOM", 0, -6)
    label = ns.Arc.Sparsam(frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), true)
    label:SetPoint("TOP", dist, "BOTTOM", 0, -1)

    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if IsShiftKeyDown() and not InCombatLockdown() then self.moving = true; self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if not self.moving then return end
        self.moving = nil
        local x, top = self:GetCenter(), self:GetTop()
        local mid, st = UIParent:GetCenter(), UIParent:GetTop()
        if x and top then Char().leyX, Char().leyY = floor(x - mid + 0.5), floor(top - st + 0.5) end
        Place()
    end)
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and target then
            if IsShiftKeyDown() then
                -- not there: never again
                Bad()[PKey(target)] = true
                Print((L["Marked as not there: %s. /sqa ley reset brings all back."]):format(ZoneName(target.m)))
            else
                skipped[PKey(target)] = GetTime() + SKIP
            end
            target, nextPick = nil, 0
        end
    end)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L[Kind().name .. " arrow"], 1, 1, 1)
        if target then
            GameTooltip:AddLine(("%s  %.1f, %.1f"):format(ZoneName(target.m), target.x * 100, target.y * 100), 1, 0.82, 0)
            if target.seen then
                local m = math.max(0, floor((GetServerTime() - target.seen) / 60))
                local ago = m < 60 and (L["%d min"]):format(m) or m < 2880 and (L["%d h"]):format(floor(m / 60))
                    or (L["%d days"]):format(floor(m / 1440))
                GameTooltip:AddLine((L["Last seen %s ago"]):format(ago), m * 60 < RECENT and 0.3 or 0.8, m * 60 < RECENT and 1 or 0.8, m * 60 < RECENT and 0.3 or 0.8)
            else
                GameTooltip:AddLine(L["Not seen lately"], 0.6, 0.6, 0.6)
            end
            local more = 0
            for _, p in ipairs(nodes) do
                if p ~= target and p.c == target.c and (p.wx - target.wx) ^ 2 + (p.wy - target.wy) ^ 2 < GROUP * GROUP then more = more + 1 end
            end
            if more > 0 then GameTooltip:AddLine((L["%d more nearby (within 200 yd)"]):format(more), 0.8, 0.8, 0.8) end
        end
        -- blocks with a blank line between, easier to read (10 Dec 2026)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine((L["%d locations known"]):format(#nodes), 0.6, 0.6, 0.6)
        GameTooltip:AddLine(L["Locations: Skyborne Leyline & Convergence Marker by tr0tsky."], 0.6, 0.6, 0.6, true)
        GameTooltip:AddLine(" ")
        local spell = RacialName()
        if spell then GameTooltip:AddLine((L["Click: cast %s."]):format(spell), 0.3, 1, 0.3) end
        GameTooltip:AddLine(L["Right-click: skip this one for 10 minutes."], 0.5, 0.75, 1)
        GameTooltip:AddLine(L["Shift + right-click: not there, never again."], 0.5, 0.75, 1)
        GameTooltip:AddLine(L["Shift + drag: move."], 0.5, 0.75, 1)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", GameTooltip_Hide)
    local acc = 0
    frame:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 0.05 then return end
        acc = 0
        Update()
    end)
    Place()
    C_Timer.NewTicker(0.5, SyncCast)
end

-- nearest known leyline on this continent: one seen lately counts as half as far,
-- zones well above your level are left out (not the one you are in)
local function Pick(pc, px, py, here)
    local best, bd
    local now, miss, bad, st = GetTime(), Miss(), Bad(), GetServerTime()
    local lvl = UnitLevel("player") or 0
    for _, p in ipairs(nodes) do
        local k = PKey(p)
        if p.c == pc and not bad[k] and not miss[k] and not (skipped[k] and skipped[k] > now) then
            local lo = p.m ~= here and ZoneMin(p.m)
            if not (lo and lo > lvl + LEVELS) then
                local d = (p.wx - px) ^ 2 + (p.wy - py) ^ 2
                if p.seen and st - p.seen < RECENT then d = d / 4 end
                if not bd or d < bd then best, bd = p, d end
            end
        end
    end
    return best
end

local function WantedNow()
    if Char().leyAus or not Knows() or not MarkerOn() then return false end
    if IsInInstance and IsInInstance() then return false end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end
    return true
end

-- asked 20 times a second, worked out twice a second (27 Dec 2026)
local wanted, wantedAt
local function Wanted()
    if not wantedAt or GetTime() - wantedAt > 0.5 then wanted, wantedAt = WantedNow(), GetTime() end
    return wanted
end
local buffLeft, buffAt
local function BuffLeft()
    if not buffAt or GetTime() - buffAt > 1 then buffLeft, buffAt = LongBuff(), GetTime() end
    return buffLeft
end

Update = function()
    if not Wanted() then frame:Hide(); return end
    local map, mx, my = PlayerMapPos()
    local pc, px, py
    if map then pc, px, py = World(map, mx, my) end
    if not pc then arrow:Hide(); dist:SetText(""); label:SetText(""); return end
    local now = GetTime()
    if now - nodesAt > 60 then BuildNodes() end
    -- 13 Dec 2026 (Andreas): the arrow stays on while the long buff runs too, because it can be
    -- charged again at any time (also at three quarters); the label shows how long it still lasts
    local left = BuffLeft()
    frame:SetAlpha(1)
    frame:EnableMouse(true)
    if now >= nextPick or not target then
        nextPick = now + 2
        target = Pick(pc, px, py, map)
    end
    if not target then
        arrow:Hide()
        icon:SetDesaturated(true)
        dist:SetText(L["None known here"])
        dist:SetTextColor(0.7, 0.7, 0.7)
        label:SetText("")
        return
    end
    icon:SetDesaturated(false)
    local dx, dy = target.wx - px, target.wy - py
    local yards = sqrt(dx * dx + dy * dy)
    dist:SetText(ns.Meter() and (floor(yards * 0.9144 + 0.5) .. " m") or (floor(yards + 0.5) .. " yd"))
    if left and left > 0 then
        label:SetText(L[Kind().key == "LeyLines" and "Attuned: %d min" or "Charged: %d min"]:format(math.ceil(left / 60)))
    else
        label:SetText(ZoneName(target.m))
    end
    if yards <= REACHED then
        arrow:Hide()
        dist:SetTextColor(0.3, 1, 0.3)
        dist:SetText(L["Here: use your racial"])
        return
    end
    local facing = GetPlayerFacing and GetPlayerFacing()
    if type(facing) ~= "number" then arrow:Hide(); return end
    local rel = atan2(dy, dx) - facing
    rel = (rel + pi) % (2 * pi) - pi
    arrow:Show()
    arrow:ClearAllPoints()
    arrow:SetPoint("CENTER", ring, "CENTER", -sin(rel) * 27, cos(rel) * 27)
    arrow:SetRotation(rel)
    local a = abs(rel)
    if a < pi / 6 then arrow:SetVertexColor(0.3, 1, 0.3); dist:SetTextColor(0.3, 1, 0.3)
    elseif a < pi / 2 then arrow:SetVertexColor(1, 0.85, 0.2); dist:SetTextColor(1, 0.85, 0.2)
    else arrow:SetVertexColor(1, 0.3, 0.3); dist:SetTextColor(1, 0.3, 0.3) end
end

local function Refresh()
    wantedAt = nil -- an event: ask again now
    if not Wanted() then if frame then frame:Hide() end; return end
    if not frame then Make() end
    frame:Show()
    Update()
end

------------------------------------------------------------
-- events
------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("PLAYER_ALIVE")
ev:RegisterEvent("PLAYER_UNGHOST")
ev:RegisterEvent("PLAYER_DEAD")
ev:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
pcall(ev.RegisterEvent, ev, "SPELLS_CHANGED")
ev:SetScript("OnEvent", function(_, event, unit, _, spellID)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if unit ~= "player" or Secret(spellID) or spellID ~= Kind().spell then return end
        -- the long buff means a node right here. Like the marker addon: look a few times (the buff
        -- can come late), and in combat wait until it ends; a fight never counts as "empty"
        -- (10 Dec 2026: a real leyline was marked empty because the buff came late / in a fight)
        local map, x, y = PlayerMapPos()
        local cast, castAt, tries = target, GetServerTime(), 0
        local function Found()
            -- 13 Dec 2026: the node just used is skipped for 30 minutes, so the arrow (always on now)
            -- points on to the next one instead of "here"
            if cast then skipped[PKey(cast)] = GetTime() + 1800 end
            target, nextPick = nil, 0
        end
        local function Empty()
            if not (cast and map) then return end
            -- the marker addon saw it (its own check, or another player) since the cast: not empty
            local mdb = MarkerDB()
            local seen = mdb and mdb.seen and mdb.seen[Kind().key] and mdb.seen[Kind().key][map]
            for _, q in ipairs(seen or {}) do
                if type(q) == "table" and type(q[3]) == "number" and q[3] >= castAt - 5 then
                    local c, wx, wy = World(map, q[1], q[2])
                    local pc, px, py = World(map, x, y)
                    if c and c == pc and (wx - px) ^ 2 + (wy - py) ^ 2 < SAME * SAME then Found(); return end
                end
            end
            local c, wx, wy = World(map, x, y)
            if c == cast.c and (cast.wx - wx) ^ 2 + (cast.wy - wy) ^ 2 < 25 * 25 then
                Miss()[PKey(cast)] = GetServerTime() + MISS
                Print((L["No leyline here right now: this spot in %s is skipped for 30 minutes."]):format(ZoneName(cast.m)))
                if target == cast then target, nextPick = nil, 0 end
            end
        end
        local function Check()
            tries = tries + 1
            local left = LongBuff()
            if left and left > LONG then Found(); return end
            if InCombatLockdown() or UnitAffectingCombat("player") then
                -- auras are hidden in a fight: decide when it is over
                local w = CreateFrame("Frame")
                w:RegisterEvent("PLAYER_REGEN_ENABLED")
                w:SetScript("OnEvent", function(self)
                    self:UnregisterAllEvents()
                    C_Timer.After(1, function()
                        local l2 = LongBuff()
                        if l2 and l2 > LONG then Found() else Empty() end
                    end)
                end)
                return
            end
            if tries < 6 then C_Timer.After(0.5, Check) else Empty() end
        end
        C_Timer.After(0.5, Check)
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        BuildNodes()
    end
    target, nextPick = nil, 0
    Refresh()
end)

-- /sqa ley probe (9 Dec 2026): which game data shows an active node? Run it once beside an active
-- leyline and once far from any, and compare.
local function Show(v)
    if Secret(v) then return "secret" end
    return tostring(v)
end
local function Probe()
    local Kp = Kind()
    Print("|cffffd100Leyline probe|r")
    local map, x, y = PlayerMapPos()
    Print(("  you: map %s (%.2f, %.2f)"):format(Show(map), (x or 0) * 100, (y or 0) * 100))
    -- 1. the racial: usable or in range only near a node?
    if C_Spell then
        local ok, usable, noMana = pcall(C_Spell.IsSpellUsable, Kp.spell)
        Print("  racial usable: " .. (ok and (Show(usable) .. " / no power " .. Show(noMana)) or "error"))
        if C_Spell.IsSpellInRange then
            local ok2, r = pcall(C_Spell.IsSpellInRange, Kp.spell)
            Print("  racial in range: " .. (ok2 and Show(r) or "error"))
        end
        if C_Spell.GetSpellCooldown then
            local ok3, cd = pcall(C_Spell.GetSpellCooldown, Kp.spell)
            if ok3 and type(cd) == "table" then
                Print("  racial cooldown: start " .. Show(cd.startTime) .. ", length " .. Show(cd.duration)
                    .. ", enabled " .. Show(cd.isEnabled))
            end
        end
    end
    -- 2. vignettes (rare mobs, treasures, special objects on map and minimap)
    if C_VignetteInfo and C_VignetteInfo.GetVignettes then
        local ok, list = pcall(C_VignetteInfo.GetVignettes)
        if ok and type(list) == "table" then
            Print("  vignettes: " .. #list)
            for i, guid in ipairs(list) do
                if i > 15 then break end
                local okI, info = pcall(C_VignetteInfo.GetVignetteInfo, guid)
                local okP, pos = pcall(C_VignetteInfo.GetVignettePosition, guid, map)
                local name, atlas, id, onMini, onMap = "?", "?", "?", "?", "?"
                if okI and type(info) == "table" then
                    name, atlas, id = Show(info.name), Show(info.atlasName), Show(info.vignetteID)
                    onMini, onMap = Show(info.onMinimap), Show(info.onWorldMap)
                end
                local where = ""
                if okP and pos and not Secret(pos) then
                    local okX, px, py = pcall(pos.GetXY, pos)
                    if okX and not Secret(px) then where = (" at %.2f, %.2f"):format(px * 100, py * 100) end
                end
                Print(("    %d. %s [atlas %s, id %s, minimap %s, map %s]%s"):format(i, name, atlas, id, onMini, onMap, where))
            end
        else
            Print("  vignettes: " .. (ok and "none" or "error"))
        end
    end
    -- 3. minimap tracking types (a Skyborne one?)
    if C_Minimap and C_Minimap.GetNumTrackingTypes then
        local n = C_Minimap.GetNumTrackingTypes() or 0
        for i = 1, n do
            local ok, info = pcall(C_Minimap.GetTrackingInfo, i)
            if ok and type(info) == "table" then
                local nm = Show(info.name)
                local low = nm:lower()
                if low:find("ley") or low:find("konverg") or low:find("converg") or low:find("sky") or low:find("element") then
                    Print(("  tracking %d: %s, active %s"):format(i, nm, Show(info.active)))
                end
            end
        end
        Print("  tracking types: " .. n)
    end
    -- 4. soft target on objects (what the interact key would pick)
    for _, u in ipairs({ "softinteract", "softenemy", "softfriend", "target", "mouseover" }) do
        local ok, e = pcall(UnitExists, u)
        if ok and e and not Secret(e) then
            local okN, nm = pcall(UnitName, u)
            Print(("  %s: %s"):format(u, okN and Show(nm) or "error"))
        end
    end
    -- 5. area POIs on this map
    if C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIForMap and map then
        local ok, ids = pcall(C_AreaPoiInfo.GetAreaPOIForMap, map)
        if ok and type(ids) == "table" then
            Print("  area POIs: " .. #ids)
            for i, id in ipairs(ids) do
                if i > 10 then break end
                local okI, info = pcall(C_AreaPoiInfo.GetAreaPOIInfo, map, id)
                if okI and type(info) == "table" then
                    Print(("    %s: %s [%s]"):format(Show(id), Show(info.name), Show(info.atlasName)))
                end
            end
        end
    end
    Print("  long buff: " .. (LongBuff() and (floor(LongBuff() / 60) .. " min") or "none"))
end

-- for the settings window and /sqa ley
ns.Ley = {
    Probe = Probe,
    Reset = function()
        wipe(Bad())
        wipe(Miss())
        target, nextPick = nil, 0
        Print(L["All left-out points are back."])
    end,
    IsOn = function() return not Char().leyAus and MarkerOn() end,
    Set = function(on)
        if on and not MarkerOn() then
            Print(L["The leyline arrow needs the addon Skyborne Leyline & Convergence Marker, enabled for this character."])
            return
        end
        Char().leyAus = (not on) or nil; Refresh()
    end,
    MarkerOn = MarkerOn,
    Known = Knows,
    Debug = function()
        BuildNodes()
        local map, x, y = PlayerMapPos()
        local recent, st = 0, GetServerTime()
        for _, p in ipairs(nodes) do if p.seen and st - p.seen < RECENT then recent = recent + 1 end end
        local bad = 0
        for _ in pairs(Bad()) do bad = bad + 1 end
        local miss = 0
        for _ in pairs(Miss()) do miss = miss + 1 end
        Print(("%s: racial known %s; marker addon %s; nodes %d (seen in the last hour %d), not there %d, empty for now %d"):format(
            Kind().name, tostring(Knows()), MarkerOn() and "on" or "MISSING", #nodes, recent, bad, miss))
        Print(("  map %s (%.1f, %.1f), long buff: %s"):format(tostring(map), (x or 0) * 100, (y or 0) * 100,
            LongBuff() and (floor(LongBuff() / 60) .. " min") or "none"))
    end,
}

-- for Fieldkit (10 Dec 2026, Andreas): junk selling, repair and the leyline arrow are in both
-- addons; while one is on here, Fieldkit leaves it off. Only reads the switches.
function SquaredAway_On(key)
    -- only once Squared Away has read its own saved settings
    if not (ns.KontoUndChar and ns.kcDB) then return false end
    local ok, on = pcall(function()
        local c = ns.KontoUndChar() or {}
        if key == "junk" then return not c.junkAus end
        if key == "repair" then return not c.reparierAus end
        if key == "ley" then return ns.Ley and ns.Ley.IsOn() end
        return false
    end)
    return ok and on == true
end
