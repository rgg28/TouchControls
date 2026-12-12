--[[
  Touch Controls 1.1 — WoW Mists of Pandaria 5.4.8 (build 18414, Interface 50400)
]]

local ADDON_NAME = ...
local max, min, sqrt, floor = math.max, math.min, math.sqrt, math.floor

local TEX_CIRCLE = "Interface\\AddOns\\TouchControls\\circle"
local TEX_RING   = "Interface\\AddOns\\TouchControls\\ring"

------------------------------------------------------------------------
-- Config / utilidades
------------------------------------------------------------------------
local DB_VERSION = 3
local DEFAULTS = {
    scale     = 1,
    hideBlizz = true,   -- reemplaza la interfaz de Blizzard
    bars      = 2,      -- cuántas barras de acción mostrar (1-4)
    pos       = {},
}
local db

local GOLD = { 0.82, 0.68, 0.38 }
local BACKDROP = {
    bgFile   = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffd2ad62TouchControls|r: " .. msg)
end

local function Skin(f, a)
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(0.05, 0.08, 0.07, a or 0.78)
    f:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.9)
end

local function Num(n)
    if BreakUpLargeNumbers then return BreakUpLargeNumbers(n) end
    return tostring(n)
end

local function Safe(fn, ...)
    if type(fn) == "function" then fn(...) return true end
end

------------------------------------------------------------------------
-- Grupos movibles
------------------------------------------------------------------------
local groups = {}

local function NewGroup(key, label, w, h, point, x, y)
    local g = CreateFrame("Frame", "TouchControls_" .. key, UIParent)
    g:SetSize(w, h)
    g:SetMovable(true)
    g:SetClampedToScreen(true)
    g.key, g.label, g.default = key, label, { point, x, y }
    g:SetPoint(point, UIParent, point, x, y)
    groups[key] = g
    return g
end

local gAct    = NewGroup("act",    "Acciones",           200, 190, "BOTTOMRIGHT", -30, 130)
local gPlayer = NewGroup("player", "Jugador",            190,  50, "TOP",        -205,  -8)
local gTarget = NewGroup("target", "Objetivo",           190,  50, "TOP",         205,  -8)
local gCast   = NewGroup("cast",   "Lanzamiento",        190,  20, "BOTTOM",        0, 310)
local gMenu   = NewGroup("menu",   "Menú rápido",        204,  34, "TOPRIGHT",   -240, -12)

local BAR_DEFS = {
    { key = "bar1", label = "Barra 1 (principal)", first = 1,  paged = true, point = "BOTTOM", x = -142, y = 110 },
    { key = "bar2", label = "Barra 2 (inf. izq.)", first = 61, point = "BOTTOM", x =  142, y = 110 },
    { key = "bar3", label = "Barra 3 (inf. der.)", first = 49, point = "BOTTOM", x = -142, y = 210 },
    { key = "bar4", label = "Barra 4 (der.)",      first = 25, point = "BOTTOM", x =  142, y = 210 },
}

------------------------------------------------------------------------
-- Botón genérico
------------------------------------------------------------------------
local function NewButton(parent, name, w, h, text, template)
    local b = CreateFrame("Button", name, parent, template)
    b:SetSize(w, h)
    Skin(b)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("CENTER")
    b.text:SetText(text or "")
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:RegisterForClicks("AnyUp")
    b:HookScript("OnMouseDown", function(s) if not s.active then s:SetBackdropColor(0.35, 0.3, 0.15, 0.95) end end)
    b:HookScript("OnMouseUp",   function(s) if not s.active then s:SetBackdropColor(0.05, 0.08, 0.07, 0.78) end end)
    return b
end

local function SetActive(b, on)
    on = on and true or false
    if b.active == on then return end
    b.active = on
    if on then
        b:SetBackdropColor(GOLD[1], GOLD[2], GOLD[3], 0.95)
        b.text:SetTextColor(0.12, 0.09, 0.03)
    else
        b:SetBackdropColor(0.05, 0.08, 0.07, 0.78)
        b.text:SetTextColor(1, 1, 1)
    end
end

------------------------------------------------------------------------
-- BARRAS DE ACCIÓN
------------------------------------------------------------------------
local allButtons = {}
local SIZE, GAP = 42, 4

local function UpdateButton(b)
    local a = b:GetAttribute("action")
    if not a then return end
    if HasAction(a) then
        b.icon:SetTexture(GetActionTexture(a))
        b.icon:Show()
        if IsConsumableAction(a) or IsStackableAction(a) then
            local c = GetActionCount(a)
            b.count:SetText((c and c > 0) and c or "")
        else
            b.count:SetText("")
        end
        local usable, nomana = IsUsableAction(a)
        if IsActionInRange(a) == 0 then
            b.icon:SetVertexColor(0.8, 0.1, 0.1)
        elseif nomana then
            b.icon:SetVertexColor(0.3, 0.3, 0.9)
        elseif not usable then
            b.icon:SetVertexColor(0.4, 0.4, 0.4)
        else
            b.icon:SetVertexColor(1, 1, 1)
        end
        local start, dur, enable = GetActionCooldown(a)
        if b.cdStart ~= start or b.cdDur ~= dur then
            b.cdStart, b.cdDur = start, dur
            CooldownFrame_SetTimer(b.cd, start, dur, enable)
        end
        if IsCurrentAction(a) or IsAutoRepeatAction(a) then
            b:SetBackdropBorderColor(1, 1, 0.4, 1)
        else
            b:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.9)
        end
    else
        b.icon:Hide()
        b.count:SetText("")
        if b.cdStart then
            b.cdStart, b.cdDur = nil, nil
            CooldownFrame_SetTimer(b.cd, 0, 0, 0)
        end
        b:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.35)
    end
end

local function CreateActionBar(def)
    local g = NewGroup(def.key, def.label, 6 * SIZE + 5 * GAP, 2 * SIZE + GAP, def.point, def.x, def.y)
    g.isBar = true

    local container = g
    if def.paged then
        container = CreateFrame("Frame", "TouchControlsPager", g, "SecureHandlerStateTemplate")
        container:SetAllPoints(g)
    end

    for i = 1, 12 do
        local b = CreateFrame("Button", "TouchControls_" .. def.key .. "_" .. i, container, "SecureActionButtonTemplate")
        b:SetSize(SIZE, SIZE)
        Skin(b, 0.6)
        local col, row = (i - 1) % 6, floor((i - 1) / 6)
        b:SetPoint("TOPLEFT", g, "TOPLEFT", col * (SIZE + GAP), -row * (SIZE + GAP))

        b:SetAttribute("type", "action")
        b:SetAttribute("action", def.first + i - 1)
        b:SetAttribute("checkselfcast", true)
        b:SetAttribute("checkfocuscast", true)
        b:RegisterForClicks("AnyUp")
        b:RegisterForDrag("LeftButton")

        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 3, -3)
        b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
        b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

        b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cd:SetAllPoints(b.icon)

        local over = CreateFrame("Frame", nil, b)
        over:SetAllPoints()
        over:SetFrameLevel(b.cd:GetFrameLevel() + 2)
        b.num = over:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.num:SetPoint("TOPLEFT", 4, -3)
        b.num:SetText(i)
        b.count = over:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", -3, 3)

        b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

        b:HookScript("OnAttributeChanged", function(self, name)
            if name == "action" then UpdateButton(self) end
        end)
        b:SetScript("OnEnter", function(self)
            local a = self:GetAttribute("action")
            if a and HasAction(a) then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetAction(a)
            end
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnReceiveDrag", function(self)
            if InCombatLockdown() then return end
            local a = self:GetAttribute("action")
            if a and GetCursorInfo() then PlaceAction(a) UpdateButton(self) end
        end)
        b:SetScript("OnDragStart", function(self)
            if InCombatLockdown() or not IsShiftKeyDown() then return end
            local a = self:GetAttribute("action")
            if a then PickupAction(a) UpdateButton(self) end
        end)

        if def.paged then container:SetFrameRef("b" .. i, b) end
        allButtons[#allButtons + 1] = b
    end

    if def.paged then
        container:SetAttribute("manualpage", 1)
        container:SetAttribute("maxpages", 2)
        container:SetAttribute("statepage", 1)
        -- "apply": calcula la página (estado de Blizzard o página manual) y reasigna las acciones
        container:SetAttribute("apply", [[
            local sp = tonumber(self:GetAttribute("statepage")) or 1
            local mp = tonumber(self:GetAttribute("manualpage")) or 1
            local page = sp
            if sp == 1 then page = mp end
            for i = 1, 12 do
                local b = self:GetFrameRef("b" .. i)
                b:SetAttribute("action", (page - 1) * 12 + i)
            end
        ]])
        container:SetAttribute("_onstate-page", [[
            self:SetAttribute("statepage", tonumber(newstate) or 1)
            self:RunAttribute("apply")
        ]])

        -- botón para cambiar a la segunda disposición de la barra (seguro, funciona en combate)
        local pb = NewButton(g, "TouchControlsPageButton", 34, 2 * SIZE + GAP, "Pág.\n1/2", "SecureHandlerClickTemplate")
        pb:SetPoint("RIGHT", g, "LEFT", -6, 0)
        pb:SetFrameRef("pager", container)
        pb:SetAttribute("_onclick", [[
            local bar = self:GetFrameRef("pager")
            local mp = tonumber(bar:GetAttribute("manualpage")) or 1
            local mx = tonumber(bar:GetAttribute("maxpages")) or 2
            mp = mp + 1
            if mp > mx then mp = 1 end
            bar:SetAttribute("manualpage", mp)
            bar:RunAttribute("apply")
        ]])
        container:HookScript("OnAttributeChanged", function(_, name, value)
            if name == "manualpage" then
                pb.text:SetText("Pág.\n" .. tostring(value) .. "/2")
                SetActive(pb, tonumber(value) == 2)
            end
        end)
        RegisterStateDriver(container, "page",
            "[vehicleui][possessbar] 12; [overridebar] 14; [shapeshift] 13; " ..
            "[bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6; " ..
            "[bonusbar:1] 7; [bonusbar:2] 8; [bonusbar:3] 9; [bonusbar:4] 10; 1")
    end
end

for _, def in ipairs(BAR_DEFS) do CreateActionBar(def) end

local refresher = CreateFrame("Frame")
local rTimer = 0
refresher:SetScript("OnUpdate", function(_, elapsed)
    rTimer = rTimer + elapsed
    if rTimer < 0.1 then return end
    rTimer = 0
    for i = 1, #allButtons do
        local b = allButtons[i]
        if b:IsVisible() then UpdateButton(b) end
    end
end)

------------------------------------------------------------------------
-- BOTONES DE ACCIÓN
------------------------------------------------------------------------
-- En MoP las monturas se manejan con la API de compañeros (no existe C_MountJournal).
-- Se arma una macro segura "/dismount + /cast <montura>" fuera de combate y se
-- renueva (nueva montura al azar) después de cada uso.
local mountButtons = {}
local mountMacro = "/dismount"
local mountEmpty = true

local function BuildMountMacro()
    local flyable = IsFlyableArea and IsFlyableArea()
    local fly, ground = {}, {}
    local n = GetNumCompanions and GetNumCompanions("MOUNT") or 0
    for i = 1, n do
        local _, _, spellID, _, _, mtype = GetCompanionInfo("MOUNT", i)
        if spellID and IsUsableSpell(spellID) then
            local name = GetSpellInfo(spellID)
            if name then
                if bit.band(mtype or 0, 2) ~= 0 then fly[#fly + 1] = name else ground[#ground + 1] = name end
            end
        end
    end
    local list = (flyable and #fly > 0) and fly or ((#ground > 0) and ground or fly)
    mountEmpty = (#list == 0)
    mountMacro = "/dismount"
    if not mountEmpty then
        mountMacro = mountMacro .. "\n/cast [nomounted] " .. list[math.random(#list)]
    end
end

local function RefreshMounts()
    if InCombatLockdown() then return end
    BuildMountMacro()
    for _, b in ipairs(mountButtons) do b:SetAttribute("macrotext", mountMacro) end
end

local function RegisterMountButton(b)
    b:SetAttribute("type", "macro")
    b:SetAttribute("macrotext", mountMacro)
    b:HookScript("PostClick", function()
        if InCombatLockdown() then return end
        if mountEmpty and not IsMounted() then Print("No tenés ninguna montura utilizable acá.") end
        RefreshMounts()
    end)
    mountButtons[#mountButtons + 1] = b
end

local mount = NewButton(gAct, "TouchControlsMount", 68, 68, "Montura", "SecureActionButtonTemplate")
mount:SetPoint("BOTTOMRIGHT", 0, 0)
mount.text:SetFontObject("GameFontNormal")
RegisterMountButton(mount)

local mountEv = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED",
                     "COMPANION_LEARNED", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED" }) do
    mountEv:RegisterEvent(e)
end
mountEv:SetScript("OnEvent", RefreshMounts)

local attack = NewButton(gAct, "TouchControlsAttack", 46, 46, "Atacar", "SecureActionButtonTemplate")
attack:SetPoint("BOTTOMRIGHT", -78, 0)
attack:SetAttribute("type", "spell")
attack:SetAttribute("spell", GetSpellInfo(6603) or "Attack")

local tab = NewButton(gAct, "TouchControlsTab", 46, 46, "Tab", "SecureActionButtonTemplate")
tab:SetPoint("BOTTOMRIGHT", -66, 58)
tab:SetAttribute("type", "macro")
tab:SetAttribute("macrotext", "/targetenemy")

local follow = NewButton(gAct, "TouchControlsFollow", 46, 46, "Seguir", "SecureActionButtonTemplate")
follow:SetPoint("BOTTOMRIGHT", 0, 78)
follow:SetAttribute("type", "macro")
follow:SetAttribute("macrotext", "/follow")

-- Mover con toque: activa el "clic para mover" nativo del cliente (autoInteract)
local ctm = NewButton(gAct, "TouchControlsCTM", 62, 46, "Tocar\npara mover")
ctm:SetPoint("BOTTOMRIGHT", -2, 132)
ctm:SetScript("OnClick", function()
    local before = GetCVar("autoInteract")
    SetCVar("autoInteract", (before == "1") and "0" or "1")
    local after = GetCVar("autoInteract")
    if after == before then
        Print("|cffff4040El cliente no cambió 'autoInteract'|r (valor: " .. tostring(after) ..
              "). Probá activarlo en Opciones > Interfaz > Ratón > Click para mover.")
    elseif after == "1" then
        Print("Tocar para mover ACTIVADO: tocá el suelo para caminar.")
    else
        Print("Tocar para mover desactivado.")
    end
end)

local vexit = NewButton(gAct, "TouchControlsVehicleExit", 60, 30, "Bajar")
vexit:SetPoint("BOTTOMRIGHT", -78, 116)
vexit:SetScript("OnClick", function() VehicleExit() end)
vexit:Hide()

local aTimer = 0
local aDriver = CreateFrame("Frame")
aDriver:SetScript("OnUpdate", function(_, elapsed)
    aTimer = aTimer + elapsed
    if aTimer < 0.2 then return end
    aTimer = 0
    SetActive(attack, IsCurrentSpell(6603))
    SetActive(ctm, GetCVar("autoInteract") == "1")
    local can = CanExitVehicle and CanExitVehicle()
    if can then vexit:Show() else vexit:Hide() end
end)

------------------------------------------------------------------------
-- MARCOS DE UNIDAD
------------------------------------------------------------------------
local function ReactionColor(unit)
    if UnitIsDeadOrGhost(unit) then return 0.45, 0.45, 0.45 end
    if UnitIsPlayer(unit) and not UnitIsEnemy("player", unit) then return 0.25, 0.68, 0.32 end
    local r = UnitReaction(unit, "player")
    if r and r >= 5 then return 0.25, 0.68, 0.32 end
    if r == 4 then return 0.9, 0.8, 0.2 end
    return 0.77, 0.28, 0.24
end

local function MakeAuraRow(parent, unit, yOff, filter, r, g, b)
    local row = { unit = unit, filter = filter, icons = {} }
    for i = 1, 8 do
        local a = CreateFrame("Frame", nil, parent)
        a:SetSize(22, 22)
        a:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", (i - 1) * 25, yOff)
        a:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        a:SetBackdropBorderColor(r, g, b, 1)
        a.tex = a:CreateTexture(nil, "ARTWORK")
        a.tex:SetPoint("TOPLEFT", 1, -1); a.tex:SetPoint("BOTTOMRIGHT", -1, 1)
        a.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        a.count = a:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        a.count:SetPoint("BOTTOMRIGHT", 0, 0)
        a:Hide()
        row.icons[i] = a
    end
    return row
end

local function UpdateAuras(row)
    for i = 1, 8 do
        local name, _, icon, count = UnitAura(row.unit, i, row.filter)
        local a = row.icons[i]
        if name then
            a.tex:SetTexture(icon)
            a.count:SetText((count and count > 1) and count or "")
            a:Show()
        else
            a:Hide()
        end
    end
end

local function CreateUnitFrame(name, unit, parent, withPower)
    local f = CreateFrame("Button", name, parent, "SecureUnitButtonTemplate")
    f:SetAllPoints(parent)
    Skin(f)
    f.unit = unit
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:RegisterForClicks("AnyUp")

    local face = CreateFrame("Frame", nil, f)
    face:SetSize(38, 38)
    face:SetPoint("LEFT", 6, 0)
    face:SetBackdrop(BACKDROP)
    face:SetBackdropColor(0.16, 0.1, 0.28, 1)
    face:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 1)
    f.level = face:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.level:SetPoint("CENTER")

    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.name:SetPoint("TOPLEFT", face, "TOPRIGHT", 6, 0)
    f.name:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    f.name:SetJustifyH("LEFT")

    local function MakeBar(yOff)
        local sb = CreateFrame("StatusBar", nil, f)
        sb:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        sb:SetHeight(11)
        sb:SetPoint("TOPLEFT", face, "TOPRIGHT", 6, yOff)
        sb:SetPoint("RIGHT", f, "RIGHT", -8, 0)
        local bg = sb:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetTexture(0, 0, 0, 0.55)
        sb.text = sb:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        sb.text:SetPoint("CENTER")
        return sb
    end
    f.hp = MakeBar(-14)
    if withPower then f.mp = MakeBar(-27) end

    if unit == "target" then
        f.buffs   = MakeAuraRow(f, unit, -3,  "HELPFUL", 0.2, 0.8, 0.3)
        f.debuffs = MakeAuraRow(f, unit, -28, "HARMFUL", 0.8, 0.2, 0.2)
    end

    local t = 0
    f:SetScript("OnUpdate", function(self, elapsed)
        t = t + elapsed
        if t < 0.1 then return end
        t = 0
        if not UnitExists(self.unit) then return end
        self.name:SetText(UnitName(self.unit))
        local lvl = UnitLevel(self.unit)
        self.level:SetText((lvl and lvl > 0) and lvl or "??")
        local hp, hm = UnitHealth(self.unit), UnitHealthMax(self.unit)
        self.hp:SetMinMaxValues(0, max(hm, 1))
        self.hp:SetValue(hp)
        self.hp:SetStatusBarColor(ReactionColor(self.unit))
        self.hp.text:SetText(Num(hp) .. " / " .. Num(hm))
        if self.mp then
            local pt = UnitPowerType(self.unit)
            local pm = UnitPowerMax(self.unit)
            local pv = UnitPower(self.unit)
            local c = PowerBarColor[pt] or PowerBarColor["MANA"]
            self.mp:SetMinMaxValues(0, max(pm, 1))
            self.mp:SetValue(pv)
            self.mp:SetStatusBarColor(c.r, c.g, c.b)
            self.mp.text:SetText(pm > 0 and (Num(pv) .. " / " .. Num(pm)) or "")
        end
        if self.buffs then UpdateAuras(self.buffs) UpdateAuras(self.debuffs) end
    end)
    return f
end

local playerFrame = CreateUnitFrame("TouchControlsPlayer", "player", gPlayer, true)
local targetFrame = CreateUnitFrame("TouchControlsTarget", "target", gTarget, false)
RegisterUnitWatch(targetFrame)

------------------------------------------------------------------------
-- BARRA DE LANZAMIENTO (el OnUpdate va en un frame aparte para que
-- seguir funcionando aunque la barra esté oculta)
------------------------------------------------------------------------
local cast = CreateFrame("StatusBar", "TouchControlsCast", gCast)
cast:SetAllPoints(gCast)
cast:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
cast:SetStatusBarColor(0.88, 0.71, 0.28)
cast:Hide()
local cbg = cast:CreateTexture(nil, "BACKGROUND")
cbg:SetAllPoints(); cbg:SetTexture(0, 0, 0, 0.6)
local cborder = CreateFrame("Frame", nil, cast)
cborder:SetPoint("TOPLEFT", -3, 3); cborder:SetPoint("BOTTOMRIGHT", 3, -3)
cborder:SetBackdrop({ edgeFile = BACKDROP.edgeFile, edgeSize = 12 })
cborder:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.9)
cast.text = cast:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
cast.text:SetPoint("CENTER")

local castDriver = CreateFrame("Frame")
castDriver:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
castDriver:SetScript("OnEvent", function(_, _, unit)
    if unit == "player" then
        cast.failUntil = GetTime() + 0.6
        cast:SetStatusBarColor(0.77, 0.28, 0.24)
        cast:SetMinMaxValues(0, 1); cast:SetValue(1)
        cast.text:SetText("Interrumpido")
        cast:Show()
    end
end)
castDriver:SetScript("OnUpdate", function()
    if cast.failUntil then
        if GetTime() < cast.failUntil then return end
        cast.failUntil = nil
        cast:SetStatusBarColor(0.88, 0.71, 0.28)
    end
    local name, _, _, _, st, et = UnitCastingInfo("player")
    local channel = false
    if not name then
        name, _, _, _, st, et = UnitChannelInfo("player")
        channel = true
    end
    if not name or not st or not et then
        cast:Hide()
        return
    end
    local now = GetTime() * 1000
    cast:SetMinMaxValues(0, et - st)
    cast:SetValue(channel and (et - now) or (now - st))
    cast.text:SetText(name)
    cast:Show()
end)

------------------------------------------------------------------------
-- XP
------------------------------------------------------------------------
local xp = CreateFrame("StatusBar", "TouchControlsXP", UIParent)
xp:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
xp:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, 0)
xp:SetHeight(4)
xp:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
xp:SetStatusBarColor(0.42, 0.27, 0.76)
xp:SetFrameStrata("BACKGROUND")
local xbg = xp:CreateTexture(nil, "BACKGROUND")
xbg:SetAllPoints(); xbg:SetTexture(0, 0, 0, 0.5)
local function UpdateXP()
    local cur, maxv = UnitXP("player"), UnitXPMax("player")
    if not maxv or maxv <= 0 or (IsXPUserDisabled and IsXPUserDisabled()) then
        xp:Hide()
    else
        xp:SetMinMaxValues(0, maxv)
        xp:SetValue(cur)
        xp:Show()
    end
end
local xpEv = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD", "UPDATE_EXHAUSTION" }) do
    xpEv:RegisterEvent(e)
end
xpEv:SetScript("OnEvent", UpdateXP)

------------------------------------------------------------------------
-- ZOOM DEL MINIMAPA
------------------------------------------------------------------------
local function ZoomButton(text, yOff, delta)
    local b = NewButton(UIParent, nil, 30, 30, text)
    b.text:SetFontObject("GameFontNormalLarge")
    b:SetPoint("RIGHT", Minimap, "LEFT", -6, yOff)
    b:SetScript("OnClick", function()
        local z = Minimap:GetZoom() + delta
        Minimap:SetZoom(max(0, min(Minimap:GetZoomLevels() - 1, z)))
    end)
    return b
end
ZoomButton("+", 18, 1)
ZoomButton("−", -18, -1)

------------------------------------------------------------------------
-- MENÚ RÁPIDO
------------------------------------------------------------------------
local chipQuest = NewButton(gMenu, "TouchControlsChipQuest", 64, 34, "Misiones")
chipQuest:SetPoint("LEFT", 0, 0)
local chipMenu = NewButton(gMenu, "TouchControlsChipMenu", 64, 34, "Menú")
chipMenu:SetPoint("LEFT", chipQuest, "RIGHT", 6, 0)
local chipChat = NewButton(gMenu, "TouchControlsChipChat", 64, 34, "Chat")
chipChat:SetPoint("LEFT", chipMenu, "RIGHT", 6, 0)

local function Run(fn)
    return function()
        local ok, err = pcall(fn)
        if not ok then Print("|cffff4040Error:|r " .. tostring(err)) end
    end
end

local menuItems = {
    { "Montura",   mount = true },
    { "Personaje", function() ToggleCharacter("PaperDollFrame") end },
    { "Hechizos",  function() ToggleSpellBook(BOOKTYPE_SPELL) end },
    { "Talentos",  function() Safe(ToggleTalentFrame) end },
    { "Logros",    function() Safe(ToggleAchievementFrame) end },
    { "Diario",    function() Safe(ToggleQuestLog) end },
    { "Hermandad", function() Safe(ToggleGuildFrame) end },
    { "Mapa",      function() ToggleFrame(WorldMapFrame) end },
    { "Mochila",   function() ToggleAllBags() end },
    { "Buscador",  function() if not Safe(PVEFrame_ToggleFrame) then Safe(ToggleLFDParentFrame) end end },
    { "Mascotas",  function() Safe(TogglePetJournal, 1) end },
    { "Ajustes",   function() Safe(ToggleGameMenu) end },
}

local grid = CreateFrame("Frame", "TouchControlsGrid", gMenu)
grid:SetSize(250, 4 * 34 + 3 * 5 + 12)
grid:SetPoint("TOPRIGHT", gMenu, "BOTTOMRIGHT", 0, -4)
grid:SetFrameStrata("HIGH")
Skin(grid, 0.9)
grid:Hide()
for i, item in ipairs(menuItems) do
    local col, row = (i - 1) % 3, floor((i - 1) / 3)
    local c = NewButton(grid, "TouchControlsMenu" .. i, 76, 34, item[1], item.mount and "SecureActionButtonTemplate" or nil)
    c:SetPoint("TOPLEFT", 6 + col * 81, -6 - row * 39)
    if item.mount then
        RegisterMountButton(c)
        c:HookScript("PostClick", function()
            if not InCombatLockdown() then grid:Hide() SetActive(chipMenu, false) end
        end)
    else
        local fn = Run(item[2])
        c:SetScript("OnClick", function()
            grid:Hide()
            SetActive(chipMenu, false)
            fn()
        end)
    end
end

chipMenu:SetScript("OnClick", function()
    if InCombatLockdown() then return end
    if grid:IsShown() then grid:Hide() else grid:Show() end
    SetActive(chipMenu, grid:IsShown())
end)

chipQuest:SetScript("OnClick", function()
    local f = WatchFrame or ObjectiveTrackerFrame
    if not f then return end
    if f:IsShown() then f:Hide() else f:Show() end
    SetActive(chipQuest, not f:IsShown())
end)

local chatHidden = false
chipChat:SetScript("OnClick", function()
    chatHidden = not chatHidden
    local a = chatHidden and 0 or 1
    for _, fr in ipairs({ ChatFrame1, ChatFrame1Tab, GeneralDockManager, ChatFrame1ButtonFrame }) do
        if fr then fr:SetAlpha(a) end
    end
    if ChatFrame1 then ChatFrame1:EnableMouse(not chatHidden) end
    SetActive(chipChat, chatHidden)
end)

------------------------------------------------------------------------
-- Atajos de teclado: las teclas de las barras de Blizzard pasan a pulsar
-- los botones de ESTAS barras (así respetan la página 1/2 elegida)
------------------------------------------------------------------------
local bindOwner = CreateFrame("Frame", "TouchControlsBindOwner", UIParent)
local BIND_PREFIX = { bar1 = "ACTIONBUTTON", bar2 = "MULTIACTIONBAR1BUTTON",
                      bar3 = "MULTIACTIONBAR2BUTTON", bar4 = "MULTIACTIONBAR3BUTTON" }
local pendingBind = false

local function UpdateBindings()
    if InCombatLockdown() then pendingBind = true return end
    pendingBind = false
    ClearOverrideBindings(bindOwner)
    for i, def in ipairs(BAR_DEFS) do
        if i <= db.bars then
            for n = 1, 12 do
                local k1, k2 = GetBindingKey(BIND_PREFIX[def.key] .. n)
                local btn = "TouchControls_" .. def.key .. "_" .. n
                if k1 then SetOverrideBindingClick(bindOwner, true, k1, btn, "LeftButton") end
                if k2 then SetOverrideBindingClick(bindOwner, true, k2, btn, "LeftButton") end
            end
        end
    end
end

------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------
local function ApplyLayout()
    for key, g in pairs(groups) do
        g:SetScale(db.scale)
        g:ClearAllPoints()
        local p = db.pos[key]
        if p then
            g:SetPoint(p[1], UIParent, p[2], p[3], p[4])
        else
            local d = g.default
            g:SetPoint(d[1], UIParent, d[1], d[2], d[3])
        end
    end
    for i, def in ipairs(BAR_DEFS) do
        local g = groups[def.key]
        if i <= db.bars then g:Show() else g:Hide() end
    end
end

local movers, unlocked = {}, false

local function GetMover(g)
    if movers[g.key] then return movers[g.key] end
    local m = CreateFrame("Frame", nil, UIParent)
    m:SetAllPoints(g)
    m:SetFrameStrata("DIALOG")
    m:EnableMouse(true)
    m:RegisterForDrag("LeftButton")
    local bg = m:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); bg:SetTexture(0.1, 0.9, 0.2, 0.35)
    local t = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t:SetPoint("CENTER"); t:SetText(g.label)
    m:SetScript("OnDragStart", function() g:StartMoving() end)
    m:SetScript("OnDragStop", function()
        g:StopMovingOrSizing()
        local point, _, rel, x, y = g:GetPoint()
        db.pos[g.key] = { point, rel, x, y }
    end)
    m:Hide()
    movers[g.key] = m
    return m
end

local function SetUnlocked(on)
    if on and InCombatLockdown() then
        Print("No se puede desbloquear en combate.")
        return
    end
    unlocked = on
    for _, g in pairs(groups) do
        local m = GetMover(g)
        if on and g:IsShown() then m:Show() else m:Hide() end
    end
    Print(on and "Arrastrá los bloques verdes. /tc lock para guardar." or "Posiciones guardadas.")
end

------------------------------------------------------------------------
-- Reemplazo de la interfaz de Blizzard
------------------------------------------------------------------------
local function Banish(f)
    -- Solo transparencia: no se reparentan ni se mueven marcos protegidos de Blizzard,
    -- así no se contamina (taint) el código seguro de la interfaz.
    if f and f.SetAlpha then f:SetAlpha(0) end
end

local function HideBlizzard()
    -- barras (se mantienen vivas y ocultas para que los atajos de teclado sigan funcionando)
    for _, n in ipairs({ "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft",
                         "MultiBarRight", "MainMenuExpBar", "ReputationWatchBar", "MainMenuBarMaxLevelBar" }) do
        Banish(_G[n])
    end
    -- menú de iconos y bolsas (reemplazados por el botón Menú / Mochila)
    for _, n in ipairs({ "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton",
                         "AchievementMicroButton", "QuestLogMicroButton", "GuildMicroButton",
                         "PVPMicroButton", "LFDMicroButton", "CompanionsMicroButton", "EJMicroButton",
                         "StoreMicroButton", "MainMenuMicroButton", "HelpMicroButton",
                         "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot",
                         "CharacterBag2Slot", "CharacterBag3Slot" }) do
        Banish(_G[n])
    end
    -- marcos de unidad y lanzamiento
    Banish(PlayerFrame)
    Banish(TargetFrame)
    Banish(CastingBarFrame)
    -- zoom diminuto del minimapa (ya tenemos botones grandes)
    if MinimapZoomIn then MinimapZoomIn:Hide() end
    if MinimapZoomOut then MinimapZoomOut:Hide() end
end

------------------------------------------------------------------------
-- Eventos y comandos
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("UPDATE_BINDINGS")
ev:RegisterEvent("ADDON_ACTION_FORBIDDEN")
ev:RegisterEvent("ADDON_ACTION_BLOCKED")
ev:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED" then
        if arg1 == ADDON_NAME then
            Print("|cffff4040BLOQUEO|r función: " .. tostring(arg2))
            local st = debugstack and debugstack(3, 6, 0)
            if st then Print(st) end
        end
        return
    end
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        TouchControlsDB = TouchControlsDB or {}
        db = TouchControlsDB
        if db.ver ~= DB_VERSION then
            wipe(db)
            db.ver = DB_VERSION
        end
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then
                db[k] = (type(v) == "table") and {} or v
            end
        end
    elseif event == "PLAYER_LOGIN" then
        ApplyLayout()
        if db.hideBlizz then HideBlizzard() end
        UpdateXP()
        UpdateBindings()
        RefreshMounts()
        Print("cargado. Escribí /tc para ver los comandos.")
    elseif event == "UPDATE_BINDINGS" then
        UpdateBindings()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingBind then UpdateBindings() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if unlocked then SetUnlocked(false) end
    end
end)

SLASH_TOUCHCONTROLS1 = "/tc"
SLASH_TOUCHCONTROLS2 = "/touchcontrols"
SlashCmdList["TOUCHCONTROLS"] = function(msg)
    local cmd, arg = (msg or ""):match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if cmd == "unlock" then
        SetUnlocked(true)
    elseif cmd == "lock" then
        SetUnlocked(false)
    elseif cmd == "scale" then
        local s = tonumber(arg)
        if not s or s < 0.5 or s > 2 then
            Print("Uso: /tc scale 0.5 - 2.0")
        elseif InCombatLockdown() then
            Print("No se puede en combate.")
        else
            db.scale = s
            ApplyLayout()
        end
    elseif cmd == "bars" then
        local n = tonumber(arg)
        if not n or n < 1 or n > 4 then
            Print("Uso: /tc bars 1-4")
        elseif InCombatLockdown() then
            Print("No se puede en combate.")
        else
            db.bars = floor(n)
            ApplyLayout()
            UpdateBindings()
        end
    elseif cmd == "blizz" then
        db.hideBlizz = not db.hideBlizz
        Print("Ocultar interfaz de Blizzard: " .. (db.hideBlizz and "SÍ" or "NO") .. " (hacé /reload)")
    elseif cmd == "reset" then
        if InCombatLockdown() then Print("No se puede en combate.") return end
        wipe(db.pos)
        db.scale = 1
        ApplyLayout()
        Print("Diseño restablecido.")
    else
        Print("Comandos:")
        Print("  /tc unlock | lock  - mover los bloques")
        Print("  /tc bars <1-4>     - cantidad de barras de acción")
        Print("  /tc scale <0.5-2>  - tamaño de los controles")
        Print("  /tc blizz          - reemplazar / restaurar la interfaz de Blizzard (/reload)")
        Print("  /tc reset          - restablece posiciones y tamaño")
    end
end
