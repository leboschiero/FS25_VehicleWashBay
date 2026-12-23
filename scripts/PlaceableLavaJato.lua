--[[
    FS25_LavaJato - PlaceableLavaJato  (v1.1)

    Lava-jato de portico com escovas. Ciclo completo:
      0. Medicao  - sensores (raycasts) leem o contorno do conjunto: altura e laterais a cada 25 cm
      1. Espuma   - o portico avanca aplicando espuma (a sujeira fica branca)
      2. Escovas  - volta com escova de teto e 2 escovas laterais seguindo o contorno medido
      3. Enxague  - avanca com agua limpa (sujeira vai a zero)
      4. Secagem  - volta com o secador de teto seguindo a altura do veiculo

    - Comprado pelo dono da propriedade (modo construcao > Ferramentas); qualquer fazenda pode usar.
    - Taxa opcional por lavagem para outras fazendas, creditada a fazenda dona.
    - Multiplayer: logica e medicao no servidor. Os clientes recebem estado, progresso e o contorno
      medido (uma vez) e calculam sozinhos a posicao das escovas -> movimento suave e pouco trafego.

    Coordenadas locais: x = transversal, y = altura, z = ao longo da pista (entrada em +z).
]]

PlaceableLavaJato = {}
PlaceableLavaJato.MOD_NAME = g_currentModName
PlaceableLavaJato.MOD_DIR = g_currentModDirectory

local LJ = PlaceableLavaJato

-- pista
LJ.BAY_HALF_X = 3.4
LJ.BAY_Z_MIN = -10.4
LJ.BAY_Z_MAX = 10.4
LJ.BAY_TOLERANCE = 0.6
LJ.TERMINAL_RADIUS = 2.5
LJ.MAX_HEIGHT = 4.65          -- altura maxima (escova de teto estacionada)
LJ.MAX_HALF = 2.95            -- meia largura maxima (escovas laterais estacionadas)

-- portico (coordenadas locais do portico)
LJ.GANTRY_PARK = -8.6
LJ.GANTRY_FAR = 8.3
LJ.ARCH_Z = -1.35
LJ.DRY_Z = -0.75
LJ.ROOF_Z = 0.0
LJ.SIDE_Z = 1.15
LJ.REACH = 0.8

-- escovas
LJ.BRUSH_R = 0.55
LJ.BRUSH_REST_SCALE = 0.55    -- cerdas penduradas (parada) -> raio 0,30
LJ.BRUSH_RAD = 9.0            -- rad/s girando
LJ.SPIN_RAMP = 1.2            -- aceleracao do giro (fator por segundo)
LJ.LOOK = 0.8                 -- olha a frente para subir antes de bater na frente do veiculo
LJ.ROOF_PARK_Y = 5.25
LJ.ROOF_MIN_Y = 0.75
LJ.ROOF_PRESS = 0.12
LJ.ROOF_SPEED = 1.6
LJ.SIDE_PARK_X = 3.30
LJ.SIDE_MIN_X = 0.62
LJ.SIDE_PRESS = 0.15
LJ.SIDE_SPEED = 1.3
LJ.SIDE_Y0 = 0.30
LJ.SIDE_Y1 = 4.80
LJ.DRY_PARK_Y = 5.40
LJ.DRY_MIN_Y = 0.85
LJ.DRY_GAP = 0.45             -- centro do secador acima do teto do veiculo
LJ.DRY_SPEED = 1.4

-- medicao
LJ.SCAN_Z0 = -10.5
LJ.SCAN_STEP = 0.25
LJ.SCAN_N = 85
LJ.SCAN_X0, LJ.SCAN_X1, LJ.SCAN_DX = -3.2, 3.2, 0.4
LJ.SCAN_Y0, LJ.SCAN_Y1, LJ.SCAN_DY = 0.35, 4.75, 0.4
LJ.SCAN_TOP_Y = 6.0
LJ.SCAN_SIDE_X = 4.1
LJ.SCAN_FLOOR_Y = 0.12
LJ.SCAN_PER_FRAME = 2        -- ~82 raycasts/frame; 85 fatias em ~43 frames (< SCAN_MIN_TIME)
LJ.SCAN_MIN_TIME = 2500       -- ms (o painel mostra "MEDINDO")
LJ.Q_TOP = 0.025
LJ.Q_SIDE = 0.015

-- limpeza
LJ.FOAM_COLOR = { 0.93, 0.93, 0.92 }
LJ.FOAM_RATE = 0.8
LJ.BRUSH_LEVEL = 0.45
LJ.BRUSH_RATE = 0.5
LJ.RINSE_RATE = 0.8
LJ.WETNESS_AFTER = 0.25

-- rede
LJ.STATE_IDLE, LJ.STATE_SCAN, LJ.STATE_WASH = 0, 1, 2
LJ.PROGRESS_BITS = 12
LJ.PROGRESS_MAX = 4095
LJ.SYNC_INTERVAL = 300
LJ.CHECK_INTERVAL = 400

-- ciclo: fracoes do tempo total, posicao do portico (de -> para)
LJ.PHASES = {
    { name = "foam", t0 = 0.00, t1 = 0.17, from = LJ.GANTRY_PARK, to = LJ.GANTRY_FAR },
    { name = "brush", t0 = 0.17, t1 = 0.50, from = LJ.GANTRY_FAR, to = LJ.GANTRY_PARK },
    { name = "rinse", t0 = 0.50, t1 = 0.71, from = LJ.GANTRY_PARK, to = LJ.GANTRY_FAR },
    { name = "dry", t0 = 0.71, t1 = 0.96, from = LJ.GANTRY_FAR, to = LJ.GANTRY_PARK },
    { name = "finish", t0 = 0.96, t1 = 1.01, from = LJ.GANTRY_PARK, to = LJ.GANTRY_PARK },
}

LJ.MESSAGES = {
    "lavaJato_msg_noVehicle",   -- 1
    "lavaJato_msg_multi",       -- 2
    "lavaJato_msg_moving",      -- 3
    "lavaJato_msg_outside",     -- 4
    "lavaJato_msg_busy",        -- 5
    "lavaJato_msg_noMoney",     -- 6
    "lavaJato_msg_notAllowed",  -- 7
    "lavaJato_msg_noAccess",    -- 8
    "lavaJato_msg_left",        -- 9
    "lavaJato_msg_stopped",     -- 10
    "lavaJato_msg_done",        -- 11
    "lavaJato_msg_doneFee",     -- 12
    "lavaJato_msg_spectator",   -- 13
    "lavaJato_msg_tooHigh",     -- 14
    "lavaJato_msg_tooWide",     -- 15
}
LJ.MSG = {}
for i, key in ipairs(LJ.MESSAGES) do
    LJ.MSG[key] = i
end
LJ.MSG_BITS = 4
LJ.SUCCESS_MESSAGES = { [11] = true, [12] = true }

LJ.SCREENS = { idle = "screenIdle", scan = "screenScan", foam = "screenFoam", brush = "screenBrush", rinse = "screenRinse", dry = "screenDry", finish = "screenDry" }
LJ.SOUNDS = { "wash", "brush", "dryer", "motor", "beep" }

---------------------------------------------------------------------------------------------------
-- Utilidades
---------------------------------------------------------------------------------------------------
local function getNode(self, id)
    local node = I3DUtil.indexToObject(self.components, id, self.i3dMappings)
    if node ~= nil and node ~= 0 then
        return node
    end
    Logging.warning("[LavaJato] No '%s' nao encontrado no i3d", tostring(id))
    return nil
end

local function vehicleIsValid(v)
    return v ~= nil and not v.isDeleted and not v.isDeleting and v.rootNode ~= nil and entityExists(v.rootNode)
end

local function clamp(v, a, b)
    if v < a then return a end
    if v > b then return b end
    return v
end

local function lerp(a, b, t)
    return a + (b - a) * t
end

local function moveToward(current, target, maxStep)
    if math.abs(target - current) <= maxStep then
        return target
    end
    return current + (target > current and maxStep or -maxStep)
end

local function ease(t)
    -- partida e parada suaves do portico
    return t - math.sin(2 * math.pi * t) / (2 * math.pi)
end

local function getText(self, key)
    return g_i18n:getText(key, self.customEnvironment)
end

local function formatMoney(value)
    if g_i18n ~= nil and g_i18n.formatMoney ~= nil then
        local s = g_i18n:formatMoney(value, 0, true, true)
        if s ~= nil then
            return s
        end
    end
    return tostring(value)
end

-- fase atual e posicao do portico; deterministico (servidor e clientes calculam igual)
function PlaceableLavaJato.getPhaseInfo(state, progress)
    if state == LJ.STATE_SCAN then
        return "scan", 0, LJ.GANTRY_PARK
    elseif state ~= LJ.STATE_WASH then
        return "idle", 0, LJ.GANTRY_PARK
    end
    for _, ph in ipairs(LJ.PHASES) do
        if progress < ph.t1 then
            local t = clamp((progress - ph.t0) / (ph.t1 - ph.t0), 0, 1)
            return ph.name, t, lerp(ph.from, ph.to, ease(t))
        end
    end
    return "finish", 1, LJ.GANTRY_PARK
end

local function getFarmBalance(farmId)
    local farm = g_farmManager ~= nil and g_farmManager:getFarmById(farmId) or nil
    if farm == nil then
        return 0
    end
    if farm.getBalance ~= nil then
        local value = farm:getBalance()
        if value ~= nil then
            return value
        end
    end
    return farm.money or 0
end

local function addMoney(amount, farmId)
    if amount == 0 or farmId == nil or farmId == FarmManager.SPECTATOR_FARM_ID then
        return
    end
    local moneyType = MoneyType.OTHER or MoneyType.PROPERTY_MAINTENANCE
    g_currentMission:addMoney(amount, farmId, moneyType, true, true)
end

local function getFarmIdForConnection(connection, fallback)
    if connection == nil then
        return g_currentMission:getFarmId()
    end
    -- jogador que enviou o pedido (servidor): usuario da conexao -> fazenda dele
    local userManager = g_currentMission.userManager
    if userManager ~= nil and userManager.getUserIdByConnection ~= nil and g_farmManager ~= nil and g_farmManager.getFarmByUserId ~= nil then
        local userId = userManager:getUserIdByConnection(connection)
        if userId ~= nil then
            local farm = g_farmManager:getFarmByUserId(userId)
            if farm ~= nil and farm.farmId ~= nil then
                return farm.farmId
            end
        end
    end
    return fallback
end

---------------------------------------------------------------------------------------------------
-- Contorno medido: consultas (usadas pelas escovas nos clientes)
---------------------------------------------------------------------------------------------------
local function sliceRange(z0, z1)
    local i0 = math.floor((z0 - LJ.SCAN_Z0) / LJ.SCAN_STEP) + 1
    local i1 = math.floor((z1 - LJ.SCAN_Z0) / LJ.SCAN_STEP) + 1
    return math.max(1, i0), math.min(LJ.SCAN_N, i1)
end

function PlaceableLavaJato.profileMax(profile, key, z0, z1)
    if profile == nil then
        return nil
    end
    local i0, i1 = sliceRange(z0, z1)
    local best = nil
    local list = profile[key]
    for i = i0, i1 do
        local v = list[i]
        if v ~= nil and (best == nil or v > best) then
            best = v
        end
    end
    return best
end

function PlaceableLavaJato.getRoofBrushTarget(profile, zc)
    local w = LJ.BRUSH_R + LJ.LOOK
    local top = LJ.profileMax(profile, "top", zc - w, zc + w)
    if top == nil then
        return LJ.ROOF_PARK_Y
    end
    return clamp(top + LJ.BRUSH_R - LJ.ROOF_PRESS, LJ.ROOF_MIN_Y, LJ.ROOF_PARK_Y)
end

function PlaceableLavaJato.getSideBrushTarget(profile, zc, key)
    local w = LJ.BRUSH_R + LJ.LOOK
    local ext = LJ.profileMax(profile, key, zc - w, zc + w)
    local x = LJ.SIDE_PARK_X
    if ext ~= nil then
        x = clamp(ext + LJ.BRUSH_R - LJ.SIDE_PRESS, LJ.SIDE_MIN_X, LJ.SIDE_PARK_X)
    end
    return key == "left" and -x or x
end

function PlaceableLavaJato.getDryerTarget(profile, zc)
    local w = 0.4 + LJ.LOOK
    local top = LJ.profileMax(profile, "top", zc - w, zc + w)
    if top == nil then
        return LJ.DRY_PARK_Y
    end
    return clamp(top + LJ.DRY_GAP, LJ.DRY_MIN_Y, LJ.DRY_PARK_Y)
end

---------------------------------------------------------------------------------------------------
-- Eventos de rede
---------------------------------------------------------------------------------------------------
LavaJatoRequestEvent = {}
local LavaJatoRequestEvent_mt = Class(LavaJatoRequestEvent, Event)
InitEventClass(LavaJatoRequestEvent, "LavaJatoRequestEvent")

function LavaJatoRequestEvent.emptyNew()
    return Event.new(LavaJatoRequestEvent_mt)
end

function LavaJatoRequestEvent.new(placeable, isStart, farmId)
    local self = LavaJatoRequestEvent.emptyNew()
    self.placeable = placeable
    self.isStart = isStart
    self.farmId = farmId
    return self
end

function LavaJatoRequestEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.placeable)
    streamWriteBool(streamId, self.isStart)
    streamWriteUIntN(streamId, self.farmId or 0, FarmManager.FARM_ID_SEND_NUM_BITS)
end

function LavaJatoRequestEvent:readStream(streamId, connection)
    self.placeable = NetworkUtil.readNodeObject(streamId)
    self.isStart = streamReadBool(streamId)
    self.farmId = streamReadUIntN(streamId, FarmManager.FARM_ID_SEND_NUM_BITS)
    self:run(connection)
end

function LavaJatoRequestEvent:run(connection)
    if connection:getIsServer() then
        return
    end
    local p = self.placeable
    if p == nil or p.spec_lavaJato == nil then
        return
    end
    local farmId = getFarmIdForConnection(connection, self.farmId)
    if self.isStart then
        p:startLavaJatoWash(farmId, connection)
    else
        p:stopLavaJatoWash(farmId, connection)
    end
end

LavaJatoMessageEvent = {}
local LavaJatoMessageEvent_mt = Class(LavaJatoMessageEvent, Event)
InitEventClass(LavaJatoMessageEvent, "LavaJatoMessageEvent")

function LavaJatoMessageEvent.emptyNew()
    return Event.new(LavaJatoMessageEvent_mt)
end

function LavaJatoMessageEvent.new(placeable, messageId, value)
    local self = LavaJatoMessageEvent.emptyNew()
    self.placeable = placeable
    self.messageId = messageId
    self.value = value or 0
    return self
end

function LavaJatoMessageEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.placeable)
    streamWriteUIntN(streamId, self.messageId, LJ.MSG_BITS)
    streamWriteInt32(streamId, self.value)
end

function LavaJatoMessageEvent:readStream(streamId, connection)
    self.placeable = NetworkUtil.readNodeObject(streamId)
    self.messageId = streamReadUIntN(streamId, LJ.MSG_BITS)
    self.value = streamReadInt32(streamId)
    self:run(connection)
end

function LavaJatoMessageEvent:run(connection)
    if self.placeable ~= nil and self.placeable.showLavaJatoMessageLocal ~= nil then
        self.placeable:showLavaJatoMessageLocal(self.messageId, self.value)
    end
end

---------------------------------------------------------------------------------------------------
-- Botao de acao (terminal a pe ou de dentro do veiculo na pista)
---------------------------------------------------------------------------------------------------
LavaJatoActivatable = {}
local LavaJatoActivatable_mt = Class(LavaJatoActivatable)

function LavaJatoActivatable.new(placeable, isStart)
    local self = setmetatable({}, LavaJatoActivatable_mt)
    self.placeable = placeable
    self.isStart = isStart
    self.baseText = getText(placeable, isStart and "lavaJato_action_start" or "lavaJato_action_stop")
    self.activateText = self.baseText
    self.shownFee = nil
    return self
end

-- mostra o custo da lavagem no botao de iniciar (ex.: "Iniciar lavagem (R$ 50)")
function LavaJatoActivatable:updateFeeText()
    if not self.isStart then
        return
    end
    local fee = self.placeable:getLavaJatoFee(g_currentMission:getFarmId())
    if fee ~= self.shownFee then
        self.shownFee = fee
        if fee > 0 then
            self.activateText = string.format("%s (%s)", self.baseText, formatMoney(fee))
        else
            self.activateText = self.baseText
        end
    end
end

function LavaJatoActivatable:getIsActivatable()
    local p = self.placeable
    local spec = p.spec_lavaJato
    if spec == nil or not spec.isFinalized then
        return false
    end
    local busy = spec.netState ~= LJ.STATE_IDLE
    if busy == self.isStart then
        return false
    end
    if g_currentMission == nil or g_currentMission:getFarmId() == FarmManager.SPECTATOR_FARM_ID then
        return false
    end
    if not p:getIsLocalPlayerAtLavaJato() then
        return false
    end
    self:updateFeeText()
    return true
end

function LavaJatoActivatable:run()
    if self.isStart then
        self.placeable:requestLavaJatoStart()
    else
        self.placeable:requestLavaJatoStop()
    end
end

function LavaJatoActivatable:getDistance(x, y, z)
    local spec = self.placeable.spec_lavaJato
    if spec ~= nil and spec.localDistance ~= nil then
        return spec.localDistance
    end
    if spec ~= nil and spec.terminalNode ~= nil then
        local tx, ty, tz = getWorldTranslation(spec.terminalNode)
        return MathUtil.vector3Length(x - tx, y - ty, z - tz)
    end
    return math.huge
end

---------------------------------------------------------------------------------------------------
-- Especializacao
---------------------------------------------------------------------------------------------------
function PlaceableLavaJato.prerequisitesPresent(specializations)
    return true
end

function PlaceableLavaJato.initSpecialization()
    local schema = Placeable.xmlSchema
    local base = "placeable.lavaJato"
    schema:setXMLSpecializationType("LavaJato")
    schema:register(XMLValueType.FLOAT, base .. "#washDuration", "Duracao do ciclo completo (s)", 90)
    schema:register(XMLValueType.INT, base .. "#feeOwnFarm", "Custo por lavagem para a fazenda dona (agua/energia)", 50)
    schema:register(XMLValueType.INT, base .. "#feeOtherFarms", "Custo por lavagem para outras fazendas (vai para a dona)", 50)
    schema:register(XMLValueType.BOOL, base .. "#allowOtherFarms", "Outras fazendas podem usar", true)
    schema:register(XMLValueType.STRING, base .. ".beacon#filename", "Giroflex do jogo base (i3d)")
    for _, name in ipairs(LJ.SOUNDS) do
        SoundManager.registerSampleXMLPaths(schema, base .. ".sounds", name)
    end
    schema:setXMLSpecializationType()
end

function PlaceableLavaJato.registerFunctions(placeableType)
    local f = {
        "requestLavaJatoStart", "requestLavaJatoStop", "startLavaJatoWash", "stopLavaJatoWash", "finishLavaJatoWash",
        "sendLavaJatoMessage", "showLavaJatoMessageLocal", "getIsLocalPlayerAtLavaJato", "getLavaJatoLocalPosition",
        "getLavaJatoFee", "updateLavaJatoVisuals", "lavaJatoRaycastCallback", "setLavaJatoState",
    }
    for _, name in ipairs(f) do
        SpecializationUtil.registerFunction(placeableType, name, PlaceableLavaJato[name])
    end
end

function PlaceableLavaJato.registerEventListeners(placeableType)
    for _, name in ipairs({ "onLoad", "onFinalizePlacement", "onDelete", "onUpdate", "onReadStream", "onWriteStream", "onReadUpdateStream", "onWriteUpdateStream" }) do
        SpecializationUtil.registerEventListener(placeableType, name, PlaceableLavaJato)
    end
end

function PlaceableLavaJato:onLoad(savegame)
    self.spec_lavaJato = {}
    local spec = self.spec_lavaJato
    local xmlFile = self.xmlFile
    local base = "placeable.lavaJato"

    spec.washDuration = math.max(30, xmlFile:getValue(base .. "#washDuration", 90)) * 1000
    spec.feeOwnFarm = math.max(0, xmlFile:getValue(base .. "#feeOwnFarm", 50))
    spec.feeOtherFarms = math.max(0, xmlFile:getValue(base .. "#feeOtherFarms", 50))
    spec.allowOtherFarms = xmlFile:getValue(base .. "#allowOtherFarms", true)

    spec.nodes = {}
    for _, id in ipairs({ "gantry", "foamSpray", "waterSpray", "waterSide", "roofBrush", "roofBrushSpin", "roofBrushBristles",
                          "sideBrushL", "sideBrushLSpin", "sideBrushLBristles", "sideBrushR", "sideBrushRSpin",
                          "sideBrushRBristles", "dryer", "beaconFront", "beaconRear",
                          "lampRed", "lampGreen", "terminalNode",
                          "screenIdle", "screenScan", "screenFoam", "screenBrush", "screenRinse", "screenDry" }) do
        spec.nodes[id] = getNode(self, id)
    end
    spec.terminalNode = spec.nodes.terminalNode
    spec.beacons = {}

    -- servidor
    spec.state = LJ.STATE_IDLE
    spec.progress = 0
    spec.vehicles = {}
    spec.comboSet = {}
    spec.washData = {}
    spec.payFarmId = nil
    spec.fee = 0
    spec.requester = nil
    spec.requesterIsLocal = false
    spec.scan = nil
    spec.syncTimer = 0
    spec.checkTimer = 0
    spec.dirtyFlag = self:getNextDirtyFlag()
    spec.profileDirtyFlag = self:getNextDirtyFlag()

    -- replicado
    spec.netState = LJ.STATE_IDLE
    spec.netProgress = 0
    spec.profile = nil

    -- visual (clientes)
    spec.vis = {
        roofY = LJ.ROOF_PARK_Y, leftX = -LJ.SIDE_PARK_X, rightX = LJ.SIDE_PARK_X, dryY = LJ.DRY_PARK_Y,
        spin = 0, roofAngle = 0, sideAngle = 0, lastGantryZ = LJ.GANTRY_PARK,
        state = nil, phase = nil, busy = false,
    }
    spec.isFinalized = false
    spec.samples = {}

    if self.isClient then
        for _, name in ipairs(LJ.SOUNDS) do
            local loops = name == "beep" and 1 or 0
            spec.samples[name] = g_soundManager:loadSampleFromXML(xmlFile, base .. ".sounds", name, self.baseDirectory, self.components, loops, AudioGroup.ENVIRONMENT, self.i3dMappings, self)
        end
        spec.fx = { foam = LJ.loadParticles(spec.nodes.foamSpray), water = LJ.loadParticles(spec.nodes.waterSpray),
                    waterSide = LJ.loadParticles(spec.nodes.waterSide) }
        spec.fxState = {}
        spec.foamVis = { list = nil }
        spec.activatableStart = LavaJatoActivatable.new(self, true)
        spec.activatableStop = LavaJatoActivatable.new(self, false)
        LJ.loadBeacons(self, spec, xmlFile:getValue(base .. ".beacon#filename"))
    end

    self:updateLavaJatoVisuals(0, true)
end

-- Giroflex do jogo base: carrega o i3d compartilhado em cada ponto de montagem.
-- Fica so a variacao giratoria; a luz real acende e a parte interna gira durante a lavagem.
LJ.BEACON_ROTATE_SPEED = 0.015   -- rad/ms, igual ao beaconLight01.xml

function PlaceableLavaJato.loadBeacons(self, spec, filename)
    if filename == nil or g_i3DManager == nil then
        return
    end
    filename = Utils.getFilename(filename, self.baseDirectory)
    for _, id in ipairs({ "beaconFront", "beaconRear" }) do
        local mount = spec.nodes[id]
        if mount ~= nil then
            local root, requestId = g_i3DManager:loadSharedI3DFile(filename, false, false)
            if root ~= nil and root ~= 0 then
                local beacon = getChildAt(root, 0)
                link(mount, beacon)
                delete(root)
                -- 0 surfaceMount, 1 poleMount, 2 variationRotate, 3 variationBlink
                setVisibility(getChildAt(beacon, 1), false)
                setVisibility(getChildAt(beacon, 3), false)
                local rotator = getChildAt(beacon, 2)
                local realLight = getChildAt(rotator, 1)
                setVisibility(realLight, false)
                table.insert(spec.beacons, { requestId = requestId, rotator = rotator, realLight = realLight, angle = 0 })
            end
        end
    end
end

function PlaceableLavaJato.updateBeacons(spec, dt, running)
    for _, b in ipairs(spec.beacons) do
        if b.isOn ~= running then
            b.isOn = running
            setVisibility(b.realLight, running)
        end
        if running then
            b.angle = (b.angle + LJ.BEACON_ROTATE_SPEED * dt) % (2 * math.pi)
            setRotation(b.rotator, 0, b.angle, 0)
        end
    end
end

function PlaceableLavaJato:onFinalizePlacement()
    local spec = self.spec_lavaJato
    spec.isFinalized = true
    if self.isClient then
        g_currentMission.activatableObjectsSystem:addActivatable(spec.activatableStart)
        g_currentMission.activatableObjectsSystem:addActivatable(spec.activatableStop)
    end
end

function PlaceableLavaJato:onDelete()
    local spec = self.spec_lavaJato
    if spec == nil then
        return
    end
    if self.isServer and spec.state ~= LJ.STATE_IDLE then
        self:finishLavaJatoWash(false, nil)
    end
    if self.isClient then
        if g_currentMission ~= nil and g_currentMission.activatableObjectsSystem ~= nil then
            g_currentMission.activatableObjectsSystem:removeActivatable(spec.activatableStart)
            g_currentMission.activatableObjectsSystem:removeActivatable(spec.activatableStop)
        end
        for _, b in ipairs(spec.beacons or {}) do
            if b.requestId ~= nil and g_i3DManager ~= nil then
                g_i3DManager:releaseSharedI3DFile(b.requestId)
            end
        end
        spec.beacons = {}
        for _, sample in pairs(spec.samples) do
            g_soundManager:deleteSample(sample)
        end
        spec.samples = {}
        LJ.restoreFoamColor(spec)
        if spec.fx ~= nil and ParticleUtil ~= nil and ParticleUtil.deleteParticleSystem ~= nil then
            for _, ps in pairs(spec.fx) do
                ParticleUtil.deleteParticleSystem(ps)
            end
        end
        spec.fx = {}
    end
end

---------------------------------------------------------------------------------------------------
-- Jogador local
---------------------------------------------------------------------------------------------------
function PlaceableLavaJato:getLavaJatoLocalPosition(node)
    local x, y, z = getWorldTranslation(node)
    return worldToLocal(self.rootNode, x, y, z)
end

local function getLocalPlayerVehicle()
    local player = g_localPlayer
    if player == nil or player.getCurrentVehicle == nil then
        return nil
    end
    return player:getCurrentVehicle()
end

local function getLocalPlayerPosition()
    local player = g_localPlayer
    if player == nil then
        return nil
    end
    if player.getPosition ~= nil then
        local x, y, z = player:getPosition()
        if x ~= nil then
            return x, y, z
        end
    end
    if player.rootNode ~= nil and entityExists(player.rootNode) then
        return getWorldTranslation(player.rootNode)
    end
    return nil
end

function PlaceableLavaJato:getIsLocalPlayerAtLavaJato()
    local spec = self.spec_lavaJato
    spec.localDistance = nil
    local vehicle = getLocalPlayerVehicle()
    if vehicle ~= nil then
        local root = vehicle.getRootVehicle ~= nil and vehicle:getRootVehicle() or vehicle
        if vehicleIsValid(root) then
            local lx, _, lz = self:getLavaJatoLocalPosition(root.rootNode)
            if math.abs(lx) < LJ.BAY_HALF_X + LJ.BAY_TOLERANCE and lz > LJ.BAY_Z_MIN - 2 and lz < LJ.BAY_Z_MAX + 2 then
                spec.localDistance = 0.5
                return true
            end
        end
        return false
    end
    if spec.terminalNode == nil then
        return false
    end
    local px, py, pz = getLocalPlayerPosition()
    if px == nil then
        return false
    end
    local tx, ty, tz = getWorldTranslation(spec.terminalNode)
    local dist = MathUtil.vector3Length(px - tx, py - ty, pz - tz)
    if dist < LJ.TERMINAL_RADIUS then
        spec.localDistance = dist
        return true
    end
    return false
end

---------------------------------------------------------------------------------------------------
-- Pedidos (cliente) e mensagens
---------------------------------------------------------------------------------------------------
function PlaceableLavaJato:requestLavaJatoStart()
    local farmId = g_currentMission:getFarmId()
    if self.isServer then
        self:startLavaJatoWash(farmId, nil)
    else
        g_client:getServerConnection():sendEvent(LavaJatoRequestEvent.new(self, true, farmId))
    end
end

function PlaceableLavaJato:requestLavaJatoStop()
    local farmId = g_currentMission:getFarmId()
    if self.isServer then
        self:stopLavaJatoWash(farmId, nil)
    else
        g_client:getServerConnection():sendEvent(LavaJatoRequestEvent.new(self, false, farmId))
    end
end

function PlaceableLavaJato:sendLavaJatoMessage(messageId, value, connection)
    if connection ~= nil then
        connection:sendEvent(LavaJatoMessageEvent.new(self, messageId, value))
    elseif self.isClient then
        self:showLavaJatoMessageLocal(messageId, value)
    end
end

function PlaceableLavaJato:showLavaJatoMessageLocal(messageId, value)
    local key = LJ.MESSAGES[messageId]
    if key == nil or g_currentMission == nil then
        return
    end
    local text = getText(self, key)
    if messageId == LJ.MSG.lavaJato_msg_doneFee then
        text = string.format(text, formatMoney(value or 0))
    end
    if LJ.SUCCESS_MESSAGES[messageId] and g_currentMission.addIngameNotification ~= nil and FSBaseMission ~= nil and FSBaseMission.INGAME_NOTIFICATION_OK ~= nil then
        g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_OK, text)
    else
        g_currentMission:showBlinkingWarning(text, 4000)
    end
end

---------------------------------------------------------------------------------------------------
-- Servidor: iniciar / parar
---------------------------------------------------------------------------------------------------
function PlaceableLavaJato:getLavaJatoFee(farmId)
    local spec = self.spec_lavaJato
    if farmId == self:getOwnerFarmId() then
        return spec.feeOwnFarm
    end
    return spec.feeOtherFarms
end

local function vehicleEnds(self, v)
    local size = v.size or {}
    local len = size.length or 4
    local off = size.lengthOffset or 0
    local fx, fy, fz = localToWorld(v.rootNode, 0, 0, off + len * 0.5)
    local rx, ry, rz = localToWorld(v.rootNode, 0, 0, off - len * 0.5)
    local flx, _, flz = worldToLocal(self.rootNode, fx, fy, fz)
    local rlx, _, rlz = worldToLocal(self.rootNode, rx, ry, rz)
    return flx, flz, rlx, rlz
end

local function isInsideBay(lx, lz, tolerance)
    return math.abs(lx) <= LJ.BAY_HALF_X + tolerance and lz >= LJ.BAY_Z_MIN - tolerance and lz <= LJ.BAY_Z_MAX + tolerance
end

local function getVehicleList()
    if g_currentMission.vehicleSystem ~= nil and g_currentMission.vehicleSystem.vehicles ~= nil then
        return g_currentMission.vehicleSystem.vehicles
    end
    return g_currentMission.vehicles or {}
end

local function collectCombination(root)
    local list, seen = { root }, { [root] = true }
    if root.getChildVehicles ~= nil then
        local children = root:getChildVehicles()
        if children ~= nil then
            for _, v in pairs(children) do
                if seen[v] == nil and vehicleIsValid(v) then
                    seen[v] = true
                    table.insert(list, v)
                end
            end
        end
    end
    return list, seen
end

-- conjuntos (veiculo raiz) com o centro na pista; paletes e objetos soltos ficam de fora
function PlaceableLavaJato.findBayRoots(self)
    local roots, count = {}, 0
    for _, v in pairs(getVehicleList()) do
        local isMachine = v.spec_washable ~= nil or v.spec_enterable ~= nil or v.spec_attachable ~= nil
        if isMachine and vehicleIsValid(v) then
            local lx, _, lz = self:getLavaJatoLocalPosition(v.rootNode)
            if isInsideBay(lx, lz, 0) then
                local root = v.getRootVehicle ~= nil and v:getRootVehicle() or v
                if vehicleIsValid(root) and roots[root] == nil then
                    roots[root] = true
                    count = count + 1
                end
            end
        end
    end
    return roots, count
end

local function canFarmAccess(farmId, vehicle)
    if g_currentMission.accessHandler == nil or g_currentMission.accessHandler.canFarmAccess == nil then
        return true
    end
    return g_currentMission.accessHandler:canFarmAccess(farmId, vehicle)
end

function PlaceableLavaJato:setLavaJatoState(state)
    local spec = self.spec_lavaJato
    spec.state = state
    spec.netState = state
    spec.progress = 0
    spec.netProgress = 0
    spec.syncTimer = 0
    self:raiseDirtyFlags(spec.dirtyFlag)
    self:raiseActive()
end

function PlaceableLavaJato:startLavaJatoWash(farmId, connection)
    if not self.isServer then
        return
    end
    local spec = self.spec_lavaJato
    if spec.state ~= LJ.STATE_IDLE then
        self:sendLavaJatoMessage(LJ.MSG.lavaJato_msg_busy, 0, connection)
        return
    end
    if farmId == nil or farmId == FarmManager.SPECTATOR_FARM_ID then
        self:sendLavaJatoMessage(LJ.MSG.lavaJato_msg_spectator, 0, connection)
        return
    end
    if not spec.allowOtherFarms and farmId ~= self:getOwnerFarmId() then
        self:sendLavaJatoMessage(LJ.MSG.lavaJato_msg_notAllowed, 0, connection)
        return
    end

    local roots, count = LJ.findBayRoots(self)
    if count == 0 then
        self:sendLavaJatoMessage(LJ.MSG.lavaJato_msg_noVehicle, 0, connection)
        return
    elseif count > 1 then
        self:sendLavaJatoMessage(LJ.MSG.lavaJato_msg_multi, 0, connection)
        return
    end
    local root = next(roots)
    local list, set = collectCombination(root)

    if not canFarmAccess(farmId, root) then
        self:sendLavaJatoMessage(LJ.MSG.lavaJato_msg_noAccess, 0, connection)
        return
    end
    for _, v in ipairs(list) do
        local flx, flz, rlx, rlz = vehicleEnds(self, v)
        if not isInsideBay(flx, flz, LJ.BAY_TOLERANCE) or not isInsideBay(rlx, rlz, LJ.BAY_TOLERANCE) then
            self:sendLavaJatoMessage(LJ.MSG.lavaJato_msg_outside, 0, connection)
            return
        end
        if v.getLastSpeed ~= nil and v:getLastSpeed() > 1.0 then
            self:sendLavaJatoMessage(LJ.MSG.lavaJato_msg_moving, 0, connection)
            return
        end
    end

    local fee = self:getLavaJatoFee(farmId)
    if fee > 0 and getFarmBalance(farmId) < fee then
        self:sendLavaJatoMessage(LJ.MSG.lavaJato_msg_noMoney, 0, connection)
        return
    end

    spec.vehicles = list
    spec.comboSet = set
    spec.washData = {}
    spec.payFarmId = farmId
    spec.fee = fee
    spec.requester = connection
    spec.requesterIsLocal = connection == nil
    spec.checkTimer = 0
    spec.profile = nil
    spec.scan = { i = 1, time = 0, top = {}, left = {}, right = {}, hits = 0, failed = false }
    self:setLavaJatoState(LJ.STATE_SCAN)
end

function PlaceableLavaJato:stopLavaJatoWash(farmId, connection)
    if not self.isServer then
        return
    end
    local spec = self.spec_lavaJato
    if spec.state == LJ.STATE_IDLE then
        return
    end
    if farmId ~= spec.payFarmId and farmId ~= self:getOwnerFarmId() then
        self:sendLavaJatoMessage(LJ.MSG.lavaJato_msg_busy, 0, connection)
        return
    end
    local sameAsRequester = connection == spec.requester
    self:finishLavaJatoWash(false, LJ.MSG.lavaJato_msg_stopped)
    if not sameAsRequester then
        self:sendLavaJatoMessage(LJ.MSG.lavaJato_msg_stopped, 0, connection)
    end
end

---------------------------------------------------------------------------------------------------
-- Servidor: medicao do contorno (raycasts distribuidos em varios frames)
---------------------------------------------------------------------------------------------------
function PlaceableLavaJato:lavaJatoRaycastCallback(hitObjectId, x, y, z, distance)
    local spec = self.spec_lavaJato
    if hitObjectId ~= nil and hitObjectId ~= 0 then
        local obj = g_currentMission:getNodeObject(hitObjectId)
        if obj ~= nil and obj.getRootVehicle ~= nil and spec.comboSet[obj] == nil then
            return true   -- outro veiculo: ignora
        end
        spec.rcHit = true
        spec.rcX, spec.rcY, spec.rcZ = x, y, z
        return false
    end
    return true
end

local function getRaycastMask()
    if CollisionFlag ~= nil then
        return (CollisionFlag.VEHICLE or 65536) + (CollisionFlag.DYNAMIC_OBJECT or 262144)
    end
    return 65536 + 262144
end

local function castLocal(self, ox, oy, oz, dx, dy, dz, dist)
    local spec = self.spec_lavaJato
    local wx, wy, wz = localToWorld(self.rootNode, ox, oy, oz)
    local wdx, wdy, wdz = localDirectionToWorld(self.rootNode, dx, dy, dz)
    spec.rcHit = false
    raycastClosest(wx, wy, wz, wdx, wdy, wdz, dist, "lavaJatoRaycastCallback", self, spec.rcMask)
    if spec.rcHit then
        return worldToLocal(self.rootNode, spec.rcX, spec.rcY, spec.rcZ)
    end
    return nil
end

local function scanSlice(self, i)
    local sc = self.spec_lavaJato.scan
    local z = LJ.SCAN_Z0 + (i - 1) * LJ.SCAN_STEP
    local top, left, right = nil, nil, nil
    local x = LJ.SCAN_X0
    while x <= LJ.SCAN_X1 + 0.001 do
        local _, hy = castLocal(self, x, LJ.SCAN_TOP_Y, z, 0, -1, 0, LJ.SCAN_TOP_Y)
        if hy ~= nil and hy > LJ.SCAN_FLOOR_Y and (top == nil or hy > top) then
            top = hy
        end
        x = x + LJ.SCAN_DX
    end
    local h = LJ.SCAN_Y0
    while h <= LJ.SCAN_Y1 + 0.001 do
        local rx = castLocal(self, LJ.SCAN_SIDE_X, h, z, -1, 0, 0, LJ.SCAN_SIDE_X * 2)
        if rx ~= nil and (right == nil or rx > right) then
            right = rx
        end
        local lx = castLocal(self, -LJ.SCAN_SIDE_X, h, z, 1, 0, 0, LJ.SCAN_SIDE_X * 2)
        if lx ~= nil and (left == nil or -lx > left) then
            left = -lx
        end
        h = h + LJ.SCAN_DY
    end
    sc.top[i] = top
    sc.left[i] = left ~= nil and math.max(0, left) or nil
    sc.right[i] = right ~= nil and math.max(0, right) or nil
    if top ~= nil or left ~= nil or right ~= nil then
        sc.hits = sc.hits + 1
    end
end

-- contorno aproximado pelas medidas do veiculo (se os raycasts nao encontrarem nada)
local function profileFromSizes(self)
    local spec = self.spec_lavaJato
    local p = { top = {}, left = {}, right = {} }
    for _, v in ipairs(spec.vehicles) do
        if vehicleIsValid(v) then
            local size = v.size or {}
            local flx, flz, rlx, rlz = vehicleEnds(self, v)
            local cx = (flx + rlx) * 0.5
            local half = (size.width or 2.5) * 0.5
            local top = (size.heightOffset or 0) + (size.height or 3)
            local i0, i1 = sliceRange(math.min(flz, rlz), math.max(flz, rlz))
            for i = i0, i1 do
                p.top[i] = math.max(p.top[i] or 0, top)
                p.left[i] = math.max(p.left[i] or 0, half - cx)
                p.right[i] = math.max(p.right[i] or 0, half + cx)
            end
        end
    end
    return p
end

local function finishScan(self)
    local spec = self.spec_lavaJato
    local sc = spec.scan
    local profile
    if sc.failed or sc.hits == 0 then
        -- sensores sem leitura: usa as medidas dos veiculos
        profile = profileFromSizes(self)
    else
        profile = { top = sc.top, left = sc.left, right = sc.right }
    end
    spec.scan = nil

    local maxTop, maxHalf = 0, 0
    for i = 1, LJ.SCAN_N do
        maxTop = math.max(maxTop, profile.top[i] or 0)
        maxHalf = math.max(maxHalf, profile.left[i] or 0, profile.right[i] or 0)
    end
    if maxTop > LJ.MAX_HEIGHT then
        self:finishLavaJatoWash(false, LJ.MSG.lavaJato_msg_tooHigh)
        return
    end
    if maxHalf > LJ.MAX_HALF then
        self:finishLavaJatoWash(false, LJ.MSG.lavaJato_msg_tooWide)
        return
    end
    spec.profile = profile
    self:raiseDirtyFlags(spec.profileDirtyFlag)
    self:setLavaJatoState(LJ.STATE_WASH)
end

local function updateScan(self, dt)
    local spec = self.spec_lavaJato
    local sc = spec.scan
    sc.time = sc.time + dt
    if sc.i <= LJ.SCAN_N and not sc.failed then
        if raycastClosest == nil or localDirectionToWorld == nil then
            sc.failed = true
        else
            spec.rcMask = spec.rcMask or getRaycastMask()
            for _ = 1, LJ.SCAN_PER_FRAME do
                if sc.i > LJ.SCAN_N then
                    break
                end
                scanSlice(self, sc.i)
                sc.i = sc.i + 1
            end
        end
    end
    if (sc.i > LJ.SCAN_N or sc.failed) and sc.time >= LJ.SCAN_MIN_TIME then
        finishScan(self)
    end
end

---------------------------------------------------------------------------------------------------
-- Camada de sujeira: espuma (cor branca) -> escovas -> enxague
---------------------------------------------------------------------------------------------------
local function getWashableNodes(v)
    local s = v.spec_washable
    if s == nil or s.washableNodes == nil or v.setNodeDirtAmount == nil then
        return nil
    end
    return s.washableNodes
end

local function beginFoam(v, data)
    local nodes = getWashableNodes(v)
    if nodes == nil or data.orig ~= nil then
        return
    end
    data.orig = {}
    for i, nd in ipairs(nodes) do
        data.orig[i] = nd.dirtAmount or 0
    end
end

local function setAllNodes(v, amount)
    local nodes = getWashableNodes(v)
    if nodes == nil then
        return false
    end
    for _, nd in ipairs(nodes) do
        v:setNodeDirtAmount(nd, amount, true)
    end
    return true
end

local function restoreNodes(v, data, cleaned)
    local nodes = getWashableNodes(v)
    if nodes == nil or data.orig == nil then
        return
    end
    for i, nd in ipairs(nodes) do
        local o = data.orig[i]
        if o ~= nil then
            local amount = 0
            if not cleaned then
                -- interrompida: volta a sujeira original, menos o que escovas/enxague ja tiraram
                amount = math.min(o, data.reduced and data.level or o)
            end
            v:setNodeDirtAmount(nd, amount, true)
        end
    end
    data.orig = nil
end

-- ferramenta do portico (deslocada toolZ) alcancou o veiculo (centro lz, meio comprimento half)?
local function reachedTool(gz, lz, half, toolZ)
    return math.abs(gz + toolZ - lz) <= half + LJ.REACH
end

local function washVehicles(self, dt)
    local spec = self.spec_lavaJato
    local dtS = dt * 0.001
    local phase, _, gz = LJ.getPhaseInfo(spec.state, spec.progress)

    for _, v in ipairs(spec.vehicles) do
        if vehicleIsValid(v) then
            local data = spec.washData[v]
            if data == nil then
                data = { level = 0, foamed = false, brushed = false, rinsed = false, reduced = false }
                spec.washData[v] = data
            end
            local _, _, lz = self:getLavaJatoLocalPosition(v.rootNode)
            local half = ((v.size ~= nil and v.size.length) or 4) * 0.5
            if not data.foamed and (phase ~= "foam" or reachedTool(gz, lz, half, LJ.ARCH_Z)) then
                data.foamed = true
                beginFoam(v, data)
                data.level = 0
                if data.orig ~= nil and data.orig[1] ~= nil then
                    data.level = data.orig[1]
                end
            end

            local target = data.level
            local rate = 0
            if phase == "foam" and data.foamed then
                target, rate = 1, LJ.FOAM_RATE
            elseif phase == "brush" then
                data.brushed = data.brushed or reachedTool(gz, lz, half, LJ.ROOF_Z) or reachedTool(gz, lz, half, LJ.SIDE_Z)
                if data.brushed then
                    target, rate = math.min(data.level, LJ.BRUSH_LEVEL), LJ.BRUSH_RATE
                end
            elseif phase == "rinse" or phase == "dry" or phase == "finish" then
                data.rinsed = data.rinsed or phase ~= "rinse" or reachedTool(gz, lz, half, LJ.ARCH_Z)
                if data.rinsed then
                    target, rate = 0, LJ.RINSE_RATE
                end
            end
            if rate > 0 and target ~= data.level then
                if target < data.level then
                    data.reduced = true
                end
                data.level = moveToward(data.level, target, rate * dtS)
                if not setAllNodes(v, data.level) and v.cleanVehicle ~= nil and target < 1 then
                    v:cleanVehicle(rate * dtS)
                end
            end
        end
    end
end

function PlaceableLavaJato:finishLavaJatoWash(completed, messageId)
    local spec = self.spec_lavaJato
    for _, v in ipairs(spec.vehicles) do
        if vehicleIsValid(v) then
            local data = spec.washData[v] or {}
            restoreNodes(v, data, completed)
            if completed then
                if v.setDirtAmount ~= nil then
                    v:setDirtAmount(0, true)
                end
                if v.addWetnessAmount ~= nil then
                    v:addWetnessAmount(LJ.WETNESS_AFTER)   -- secador tira quase toda a agua
                end
            end
        end
    end

    local requester = spec.requester
    if completed then
        local fee = spec.fee or 0
        if fee > 0 then
            addMoney(-fee, spec.payFarmId)
            local owner = self:getOwnerFarmId()
            if owner ~= nil and owner ~= spec.payFarmId then
                addMoney(fee, owner)
            end
            messageId = LJ.MSG.lavaJato_msg_doneFee
        else
            messageId = messageId or LJ.MSG.lavaJato_msg_done
        end
    end
    local value = completed and (spec.fee or 0) or 0
    local requesterIsLocal = spec.requesterIsLocal

    spec.vehicles = {}
    spec.comboSet = {}
    spec.washData = {}
    spec.scan = nil
    spec.profile = nil
    spec.requester = nil
    spec.requesterIsLocal = false
    spec.fee = 0
    spec.payFarmId = nil
    self:setLavaJatoState(LJ.STATE_IDLE)

    if messageId ~= nil then
        if requester ~= nil then
            if LJ.getIsConnectionActive(requester) then
                self:sendLavaJatoMessage(messageId, value, requester)
            end
        elseif requesterIsLocal then
            self:sendLavaJatoMessage(messageId, value, nil)
        end
    end
end

-- o cliente que pediu a lavagem ainda esta no servidor?
function PlaceableLavaJato.getIsConnectionActive(connection)
    return connection.isConnected ~= false
end

local function checkVehiclesStillInBay(self)
    local spec = self.spec_lavaJato
    for _, v in ipairs(spec.vehicles) do
        if not vehicleIsValid(v) then
            return false
        end
        local lx, _, lz = self:getLavaJatoLocalPosition(v.rootNode)
        if not isInsideBay(lx, lz, LJ.BAY_TOLERANCE + 0.5) then
            return false
        end
    end
    return true
end

local function serverUpdate(self, dt)
    local spec = self.spec_lavaJato
    spec.checkTimer = spec.checkTimer + dt
    if spec.checkTimer >= LJ.CHECK_INTERVAL then
        spec.checkTimer = 0
        if not checkVehiclesStillInBay(self) then
            self:finishLavaJatoWash(false, LJ.MSG.lavaJato_msg_left)
            return
        end
    end

    if spec.state == LJ.STATE_SCAN then
        updateScan(self, dt)
        return
    end

    spec.progress = math.min(1, spec.progress + dt / spec.washDuration)
    washVehicles(self, dt)
    if spec.progress >= 1 then
        self:finishLavaJatoWash(true, nil)
        return
    end
    spec.netProgress = spec.progress
    spec.syncTimer = spec.syncTimer + dt
    if spec.syncTimer >= LJ.SYNC_INTERVAL then
        spec.syncTimer = 0
        self:raiseDirtyFlags(spec.dirtyFlag)
    end
end

---------------------------------------------------------------------------------------------------
-- Visual (clientes): portico, escovas, secador, giroflex, painel, sons
---------------------------------------------------------------------------------------------------
-- particulas (sistema de particulas do jogo, carregado do proprio i3d)
function PlaceableLavaJato.loadParticles(node)
    if node == nil or ParticleUtil == nil or ParticleUtil.loadParticleSystemFromNode == nil then
        return nil
    end
    local ps = {}
    ParticleUtil.loadParticleSystemFromNode(node, ps, false, true)
    ParticleUtil.setEmittingState(ps, false)
    return ps
end

function PlaceableLavaJato.setParticles(spec, name, state, scale)
    local ps = spec.fx ~= nil and spec.fx[name] or nil
    if ps == nil then
        return
    end
    scale = scale or 1
    local key = name .. "Scale"
    if state and spec.fxState[key] ~= scale and ParticleUtil.setEmitCountScale ~= nil then
        spec.fxState[key] = scale
        ParticleUtil.setEmitCountScale(ps, scale)
    end
    if spec.fxState[name] == state then
        return
    end
    spec.fxState[name] = state
    ParticleUtil.setEmittingState(ps, state)
end

-- Espuma branca: a cor da sujeira fica no material de cada peca (parametro "dirtColor").
-- E so visual, entao cada computador pinta e despinta sozinho; a quantidade de sujeira
-- vem do servidor. Funciona tambem com o Real Dirt Color, que bloqueia setNodeDirtColor.
local function collectDirtColorNodes(v, out)
    local s = v.spec_washable
    if s == nil or s.washableNodes == nil then
        return
    end
    for _, nd in ipairs(s.washableNodes) do
        for _, key in ipairs({ "nodes", "mudNodes" }) do
            local t = nd[key]
            if type(t) == "table" then
                for node, _ in pairs(t) do
                    if type(node) == "number" and out[node] == nil and entityExists(node)
                        and getHasShaderParameter(node, "dirtColor") then
                        out[node] = { getShaderParameter(node, "dirtColor") }
                    end
                end
            end
        end
        local single = nd.node
        if type(single) == "number" and out[single] == nil and entityExists(single)
            and getHasShaderParameter(single, "dirtColor") then
            out[single] = { getShaderParameter(single, "dirtColor") }
        end
    end
end

function PlaceableLavaJato.restoreFoamColor(spec)
    local fv = spec.foamVis
    if fv == nil or fv.list == nil then
        return
    end
    for _, d in pairs(fv.list) do
        for node, c in pairs(d.nodes) do
            if entityExists(node) then
                setShaderParameter(node, "dirtColor", c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 0, false)
            end
        end
    end
    fv.list = nil
end

function PlaceableLavaJato.updateFoamColor(self, phase, gz)
    local spec = self.spec_lavaJato
    local fv = spec.foamVis
    if fv == nil then
        return
    end
    local washing = phase == "foam" or phase == "brush" or phase == "rinse"
    if not washing then
        LJ.restoreFoamColor(spec)
        return
    end
    if fv.list == nil then
        fv.list = {}
        local roots = LJ.findBayRoots(self)
        for root, _ in pairs(roots) do
            local list = collectCombination(root)
            for _, v in ipairs(list) do
                fv.list[v] = { applied = false, nodes = {} }
            end
        end
    end
    local c = LJ.FOAM_COLOR
    for v, d in pairs(fv.list) do
        if not d.applied and vehicleIsValid(v) then
            local _, _, lz = self:getLavaJatoLocalPosition(v.rootNode)
            local half = ((v.size ~= nil and v.size.length) or 4) * 0.5
            if phase ~= "foam" or math.abs(gz + LJ.ARCH_Z - lz) <= half + LJ.REACH then
                d.applied = true
                collectDirtColorNodes(v, d.nodes)
                for node, _ in pairs(d.nodes) do
                    setShaderParameter(node, "dirtColor", c[1], c[2], c[3], 0, false)
                end
            end
        end
    end
end

local function setVisible(node, state)
    if node ~= nil then
        setVisibility(node, state)
    end
end

local function setSample(spec, name, state)
    local sample = spec.samples[name]
    if sample == nil then
        return
    end
    if state then
        if not g_soundManager:getIsSamplePlaying(sample) then
            g_soundManager:playSample(sample)
        end
    elseif g_soundManager:getIsSamplePlaying(sample) then
        g_soundManager:stopSample(sample)
    end
end

function PlaceableLavaJato:updateLavaJatoVisuals(dt, force)
    local spec = self.spec_lavaJato
    if not self.isClient then
        return
    end
    local n = spec.nodes
    local vis = spec.vis
    local dtS = dt * 0.001
    local state = spec.netState
    local phase, _, gz = LJ.getPhaseInfo(state, spec.netProgress)
    local running = state ~= LJ.STATE_IDLE
    local profile = spec.profile

    -- portico
    if n.gantry ~= nil then
        setTranslation(n.gantry, 0, 0, gz)
    end
    local gantryMoving = math.abs(gz - vis.lastGantryZ) > 0.0005
    vis.lastGantryZ = gz

    -- alvos de escovas e secador a partir do contorno medido
    local brushing = phase == "brush" and profile ~= nil
    local roofT, leftT, rightT, dryT = LJ.ROOF_PARK_Y, -LJ.SIDE_PARK_X, LJ.SIDE_PARK_X, LJ.DRY_PARK_Y
    if brushing then
        roofT = LJ.getRoofBrushTarget(profile, gz + LJ.ROOF_Z)
        leftT = LJ.getSideBrushTarget(profile, gz + LJ.SIDE_Z, "left")
        rightT = LJ.getSideBrushTarget(profile, gz + LJ.SIDE_Z, "right")
    end
    if phase == "dry" and profile ~= nil then
        dryT = LJ.getDryerTarget(profile, gz + LJ.DRY_Z)
    end
    if force then
        vis.roofY, vis.leftX, vis.rightX, vis.dryY = roofT, leftT, rightT, dryT
    else
        vis.roofY = moveToward(vis.roofY, roofT, LJ.ROOF_SPEED * dtS)
        vis.leftX = moveToward(vis.leftX, leftT, LJ.SIDE_SPEED * dtS)
        vis.rightX = moveToward(vis.rightX, rightT, LJ.SIDE_SPEED * dtS)
        vis.dryY = moveToward(vis.dryY, dryT, LJ.DRY_SPEED * dtS)
    end
    vis.spin = moveToward(vis.spin, phase == "brush" and 1 or 0, LJ.SPIN_RAMP * dtS)
    local scale = LJ.BRUSH_REST_SCALE + (1 - LJ.BRUSH_REST_SCALE) * vis.spin
    vis.roofAngle = (vis.roofAngle + vis.spin * LJ.BRUSH_RAD * dtS) % (2 * math.pi)
    vis.sideAngle = (vis.sideAngle + vis.spin * LJ.BRUSH_RAD * dtS) % (2 * math.pi)

    if n.roofBrush ~= nil then setTranslation(n.roofBrush, 0, vis.roofY, LJ.ROOF_Z) end
    if n.roofBrushSpin ~= nil then setRotation(n.roofBrushSpin, -vis.roofAngle, 0, 0) end
    if n.roofBrushBristles ~= nil then setScale(n.roofBrushBristles, 1, scale, scale) end
    if n.sideBrushL ~= nil then setTranslation(n.sideBrushL, vis.leftX, 0, LJ.SIDE_Z) end
    if n.sideBrushR ~= nil then setTranslation(n.sideBrushR, vis.rightX, 0, LJ.SIDE_Z) end
    if n.sideBrushLSpin ~= nil then setRotation(n.sideBrushLSpin, 0, vis.sideAngle, 0) end
    if n.sideBrushRSpin ~= nil then setRotation(n.sideBrushRSpin, 0, -vis.sideAngle, 0) end
    if n.sideBrushLBristles ~= nil then setScale(n.sideBrushLBristles, scale, 1, scale) end
    if n.sideBrushRBristles ~= nil then setScale(n.sideBrushRBristles, scale, 1, scale) end
    if n.dryer ~= nil then setTranslation(n.dryer, 0, vis.dryY, LJ.DRY_Z) end

    -- jatos de espuma e agua (particulas) e espuma branca nos veiculos.
    -- Nas escovas a agua e fraca (so molha) para as escovas aparecerem; no enxague e forte.
    LJ.setParticles(spec, "foam", phase == "foam")
    local wet = phase == "brush" or phase == "rinse"
    local wetScale = phase == "brush" and 0.3 or 1
    LJ.setParticles(spec, "water", wet, wetScale)
    LJ.setParticles(spec, "waterSide", wet, wetScale)
    LJ.updateFoamColor(self, phase, gz)

    -- giroflex
    LJ.updateBeacons(spec, dt, running)

    -- semaforo, painel e luzes: so quando muda
    if force or vis.phase ~= phase then
        if vis.state == LJ.STATE_IDLE and state == LJ.STATE_SCAN then
            setSample(spec, "beep", false)
            setSample(spec, "beep", true)
        end
        vis.phase = phase
        vis.state = state
        setVisible(n.lampRed, running)
        setVisible(n.lampGreen, not running)
        local screen = LJ.SCREENS[phase] or "screenIdle"
        for _, id in pairs(LJ.SCREENS) do
            setVisible(n[id], false)
        end
        setVisible(n[screen], true)
    end

    if not force then
        setSample(spec, "wash", phase == "foam" or phase == "rinse" or phase == "brush")
        setSample(spec, "brush", vis.spin > 0.25)
        setSample(spec, "dryer", phase == "dry")
        setSample(spec, "motor", gantryMoving)
    end

    vis.busy = running or vis.spin > 0
        or math.abs(vis.roofY - LJ.ROOF_PARK_Y) > 0.001 or math.abs(vis.dryY - LJ.DRY_PARK_Y) > 0.001
        or math.abs(vis.leftX + LJ.SIDE_PARK_X) > 0.001 or math.abs(vis.rightX - LJ.SIDE_PARK_X) > 0.001
        or gantryMoving
end

---------------------------------------------------------------------------------------------------
-- Update
---------------------------------------------------------------------------------------------------
function PlaceableLavaJato:onUpdate(dt)
    local spec = self.spec_lavaJato
    if self.isServer and spec.state ~= LJ.STATE_IDLE then
        serverUpdate(self, dt)
    end

    if self.isClient then
        if spec.netState == LJ.STATE_WASH and not self.isServer then
            -- previsao local entre as sincronizacoes do servidor
            spec.netProgress = math.min(0.999, spec.netProgress + dt / spec.washDuration)
        end
        self:updateLavaJatoVisuals(dt, false)
    end

    if spec.state ~= LJ.STATE_IDLE or spec.netState ~= LJ.STATE_IDLE or spec.vis.busy then
        self:raiseActive()
    end
end

---------------------------------------------------------------------------------------------------
-- Rede
---------------------------------------------------------------------------------------------------
local function writeState(streamId, spec)
    streamWriteUIntN(streamId, spec.netState, 2)
    streamWriteUIntN(streamId, math.floor(clamp(spec.netProgress, 0, 1) * LJ.PROGRESS_MAX + 0.5), LJ.PROGRESS_BITS)
end

local function readState(streamId, spec)
    local state = streamReadUIntN(streamId, 2)
    local progress = streamReadUIntN(streamId, LJ.PROGRESS_BITS) / LJ.PROGRESS_MAX
    return state, progress
end

local function quant(v, q, maxValue)
    if v == nil then
        return 0
    end
    return clamp(math.floor(v / q + 0.5) + 1, 1, maxValue)
end

local function writeProfile(streamId, profile)
    if streamWriteBool(streamId, profile ~= nil) then
        for i = 1, LJ.SCAN_N do
            streamWriteUInt8(streamId, quant(profile.top[i], LJ.Q_TOP, 255))
            streamWriteUInt8(streamId, quant(profile.left[i], LJ.Q_SIDE, 255))
            streamWriteUInt8(streamId, quant(profile.right[i], LJ.Q_SIDE, 255))
        end
    end
end

local function readProfile(streamId)
    if not streamReadBool(streamId) then
        return nil
    end
    local p = { top = {}, left = {}, right = {} }
    for i = 1, LJ.SCAN_N do
        local t, l, r = streamReadUInt8(streamId), streamReadUInt8(streamId), streamReadUInt8(streamId)
        p.top[i] = t > 0 and (t - 1) * LJ.Q_TOP or nil
        p.left[i] = l > 0 and (l - 1) * LJ.Q_SIDE or nil
        p.right[i] = r > 0 and (r - 1) * LJ.Q_SIDE or nil
    end
    return p
end

function PlaceableLavaJato:onWriteStream(streamId, connection)
    local spec = self.spec_lavaJato
    writeState(streamId, spec)
    writeProfile(streamId, spec.netState == LJ.STATE_WASH and spec.profile or nil)
end

function PlaceableLavaJato:onReadStream(streamId, connection)
    local spec = self.spec_lavaJato
    spec.netState, spec.netProgress = readState(streamId, spec)
    spec.profile = readProfile(streamId)
    self:raiseActive()
end

function PlaceableLavaJato:onWriteUpdateStream(streamId, connection, dirtyMask)
    local spec = self.spec_lavaJato
    if not connection:getIsServer() then
        if streamWriteBool(streamId, bitAND(dirtyMask, spec.dirtyFlag) ~= 0) then
            writeState(streamId, spec)
        end
        if streamWriteBool(streamId, bitAND(dirtyMask, spec.profileDirtyFlag) ~= 0) then
            writeProfile(streamId, spec.profile)
        end
    end
end

function PlaceableLavaJato:onReadUpdateStream(streamId, timestamp, connection)
    local spec = self.spec_lavaJato
    if connection:getIsServer() then
        if streamReadBool(streamId) then
            local state, progress = readState(streamId, spec)
            -- so corrige se a previsao local estiver longe (evita "tranco" no portico)
            if state ~= spec.netState or math.abs(progress - spec.netProgress) > 0.01 then
                spec.netProgress = progress
            end
            spec.netState = state
            if state == LJ.STATE_IDLE then
                spec.profile = nil
            end
        end
        if streamReadBool(streamId) then
            spec.profile = readProfile(streamId)
        end
        self:raiseActive()
    end
end
