-- ============================================================
-- State
-- ============================================================
local editorOpen = false
local cam = nil
local camPos = vector3(0.0, 0.0, 0.0)
local camPitch, camYaw = 0.0, 0.0
local camSpeed = Config.CamSpeed
local keys = {}
local looking = false

local props, nextId = {}, 1       -- id -> record
local ymaps, ymapOrder = {}, {}   -- name -> true / ordered list of names
local activeYmap = nil
local selectedId = nil

local cursor = { x = 0.5, y = 0.5, aspect = 16 / 9, overUI = false }
local mouseDown = false
local gizmo = nil                 -- per-frame gizmo screen data
local hoverAxis = nil
local drag = nil
local snap = Config.DefaultSnap
local allowed = not Config.UseAce
local lastPush = 0

-- Red = X (right/left), Blue = Y (forward/back), Green = Z (up/down)
local AXES = {
    { vec = vector3(1.0, 0.0, 0.0), p1 = vector3(0.0, 1.0, 0.0), p2 = vector3(0.0, 0.0, 1.0), col = { 255, 45, 45 },  name = 'X' },
    { vec = vector3(0.0, 1.0, 0.0), p1 = vector3(1.0, 0.0, 0.0), p2 = vector3(0.0, 0.0, 1.0), col = { 60, 120, 255 }, name = 'Y' },
    { vec = vector3(0.0, 0.0, 1.0), p1 = vector3(1.0, 0.0, 0.0), p2 = vector3(0.0, 1.0, 0.0), col = { 50, 220, 70 },  name = 'Z' },
}

-- ============================================================
-- Helpers
-- ============================================================
local function toast(msg)
    SendNUIMessage({ action = 'toast', text = msg })
end

local function camForward()
    local p, y = math.rad(camPitch), math.rad(camYaw)
    return vector3(-math.sin(y) * math.cos(p), math.cos(y) * math.cos(p), math.sin(p))
end

local function camRight()
    local y = math.rad(camYaw)
    return vector3(math.cos(y), math.sin(y), 0.0)
end

local function raycast(from, to, ignore)
    local h = StartShapeTestRay(from.x, from.y, from.z, to.x, to.y, to.z, -1, ignore or PlayerPedId(), 0)
    local result, hit, coords
    for _ = 1, 10 do
        result, hit, coords = GetShapeTestResult(h)
        if result ~= 1 then break end
        Wait(0)
    end
    if hit == 1 then return coords end
    return nil
end

local function toScreen(v)
    local ok, sx, sy = GetScreenCoordFromWorldCoord(v.x, v.y, v.z)
    return ok, sx, sy
end

local function sanitize(s)
    return (tostring(s or ''):gsub('[^%w_%-]', ''))
end

local function sendState()
    local list = {}
    for id, p in pairs(props) do
        list[#list + 1] = { id = id, model = p.model, ymap = p.ymap }
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    SendNUIMessage({
        action = 'state',
        ymaps = ymapOrder,
        active = activeYmap,
        props = list,
        selected = selectedId,
    })
    local rec = props[selectedId]
    if rec then
        SendNUIMessage({ action = 'transform', x = rec.x, y = rec.y, z = rec.z, h = rec.h })
    end
end

local function pushTransform(force)
    local now = GetGameTimer()
    if not force and now - lastPush < 80 then return end
    lastPush = now
    local rec = props[selectedId]
    if rec then
        SendNUIMessage({ action = 'transform', x = rec.x, y = rec.y, z = rec.z, h = rec.h })
    end
end

local function applyRecord(rec)
    if rec.entity and DoesEntityExist(rec.entity) then
        SetEntityCoordsNoOffset(rec.entity, rec.x, rec.y, rec.z, false, false, false)
        SetEntityHeading(rec.entity, rec.h)
    end
end

-- ============================================================
-- Props
-- ============================================================
local function spawnProp(model)
    model = sanitize(model)
    if model == '' then return toast('Enter a model name.') end

    local hash = GetHashKey(model)
    if not IsModelInCdimage(hash) then return toast('Model not found: ' .. model) end

    RequestModel(hash)
    local t = GetGameTimer()
    while not HasModelLoaded(hash) do
        Wait(10)
        if GetGameTimer() - t > 5000 then return toast('Failed to load model.') end
    end

    local from = camPos
    local to = camPos + camForward() * Config.SpawnDistance
    local pos = raycast(from, to) or to

    local entity = CreateObject(hash, pos.x, pos.y, pos.z, false, false, false)
    SetEntityCollision(entity, false, false)
    FreezeEntityPosition(entity, true)
    SetModelAsNoLongerNeeded(hash)

    local rec = {
        id = nextId, model = model, entity = entity,
        x = pos.x, y = pos.y, z = pos.z, h = 0.0, ymap = nil,
    }
    local ok, mn, mx = pcall(GetModelDimensions, hash)
    if ok and mn and mx then rec.bmin, rec.bmax = mn, mx end

    props[nextId] = rec
    selectedId = nextId
    nextId = nextId + 1
    applyRecord(rec)
    sendState()
    toast('Spawned ' .. model)
end

local function deleteProp(id)
    local rec = props[id]
    if not rec then return end
    if rec.entity and DoesEntityExist(rec.entity) then DeleteEntity(rec.entity) end
    props[id] = nil
    if selectedId == id then selectedId = nil end
    drag = nil
    sendState()
end

local function createYmap(name)
    name = sanitize(name)
    if name == '' then return toast('Enter a YMap name (letters, numbers, _ -).') end
    if ymaps[name] then
        activeYmap = name
        sendState()
        return toast('YMap already exists, selected it.')
    end
    ymaps[name] = true
    ymapOrder[#ymapOrder + 1] = name
    activeYmap = name
    sendState()
    toast('Created YMap: ' .. name)
end

local function deleteYmap(name)
    if not ymaps[name] then return end
    ymaps[name] = nil
    for i, n in ipairs(ymapOrder) do
        if n == name then table.remove(ymapOrder, i) break end
    end
    for _, p in pairs(props) do
        if p.ymap == name then p.ymap = nil end
    end
    if activeYmap == name then activeYmap = ymapOrder[1] end
    sendState()
    toast('Deleted YMap: ' .. name .. ' (props kept, now unassigned)')
end

local function addToYmap()
    local rec = props[selectedId]
    if not rec then return toast('Select a prop first.') end
    if not activeYmap then return toast('Create a YMap first.') end
    rec.ymap = activeYmap
    SetEntityCollision(rec.entity, true, true)
    sendState()
    toast(('Added %s to %s'):format(rec.model, activeYmap))
end

local function snapToGround()
    local rec = props[selectedId]
    if not rec then return end
    local hit = raycast(vector3(rec.x, rec.y, rec.z + 5.0), vector3(rec.x, rec.y, rec.z - 200.0), rec.entity)
    if not hit then return toast('No ground found below the prop.') end
    local offset = rec.bmin and rec.bmin.z or 0.0
    rec.z = hit.z - offset
    applyRecord(rec)
    pushTransform(true)
end

local function exportYmap(name)
    name = name or activeYmap
    if not name then return toast('Select a YMap first.') end
    local data = {}
    for _, id in ipairs((function()
        local ids = {}
        for k in pairs(props) do ids[#ids + 1] = k end
        table.sort(ids)
        return ids
    end)()) do
        local p = props[id]
        if p.ymap == name then
            data[#data + 1] = { model = p.model, x = p.x, y = p.y, z = p.z, heading = p.h }
        end
    end
    if #data == 0 then return toast('This YMap has no props.') end
    TriggerServerEvent('ymapbuilder:export', name, data)
end

-- ============================================================
-- Camera
-- ============================================================
local function updateCamera()
    local dt = GetFrameTime()
    local speed = camSpeed * (keys.shift and Config.ShiftMultiplier or 1.0)
    local fwd, right = camForward(), camRight()
    local move = vector3(0.0, 0.0, 0.0)

    if keys.w then move = move + fwd end
    if keys.s then move = move - fwd end
    if keys.d then move = move + right end
    if keys.a then move = move - right end
    if keys.e then move = move + vector3(0.0, 0.0, 1.0) end
    if keys.q then move = move - vector3(0.0, 0.0, 1.0) end

    camPos = camPos + move * speed * dt
    SetCamCoord(cam, camPos.x, camPos.y, camPos.z)
    SetCamRot(cam, camPitch, 0.0, camYaw, 2)
end

-- ============================================================
-- Drawing: selection box + gizmo
-- ============================================================
local function line(a, b, c, alpha)
    DrawLine(a.x, a.y, a.z, b.x, b.y, b.z, c[1], c[2], c[3], alpha or 255)
end

local function drawSelectionBox(rec)
    if not rec.bmin or not DoesEntityExist(rec.entity) then return end
    local mn, mx = rec.bmin, rec.bmax
    local c = {}
    for xi = 0, 1 do
        for yi = 0, 1 do
            for zi = 0, 1 do
                c[xi * 4 + yi * 2 + zi + 1] = GetOffsetFromEntityInWorldCoords(
                    rec.entity,
                    xi == 0 and mn.x or mx.x,
                    yi == 0 and mn.y or mx.y,
                    zi == 0 and mn.z or mx.z
                )
            end
        end
    end
    local col = { 255, 215, 0 }
    for i = 0, 7 do
        for _, bit in ipairs({ 1, 2, 4 }) do
            if math.floor(i / bit) % 2 == 0 then
                line(c[i + 1], c[i + bit + 1], col, 200)
            end
        end
    end
end

local function distToSegment(px, py, ax, ay, bx, by)
    local abx, aby = bx - ax, by - ay
    local l2 = abx * abx + aby * aby
    local t = 0.0
    if l2 > 0 then
        t = math.max(0.0, math.min(1.0, ((px - ax) * abx + (py - ay) * aby) / l2))
    end
    local cx, cy = ax + abx * t, ay + aby * t
    return math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)
end

local function drawAxis(origin, len, axis, col)
    local tip = origin + axis.vec * len
    local base = origin + axis.vec * (len * 0.82)
    local r = len * 0.055
    local e = len * 0.006

    -- Thick shaft
    local offs = {
        vector3(0, 0, 0), axis.p1 * e, axis.p1 * -e, axis.p2 * e, axis.p2 * -e,
    }
    for _, o in ipairs(offs) do
        line(origin + o, base + o, col)
    end

    -- Arrow head (cone)
    local ring = {
        base + axis.p1 * r, base + axis.p2 * r,
        base - axis.p1 * r, base - axis.p2 * r,
    }
    for i = 1, 4 do
        line(ring[i], tip, col)
        line(ring[i], ring[(i % 4) + 1], col)
    end
end

local function updateGizmo()
    local rec = props[selectedId]
    gizmo, hoverAxis = nil, nil
    if not rec then return end

    drawSelectionBox(rec)

    local origin = vector3(rec.x, rec.y, rec.z)
    local dist = #(origin - camPos)
    local len = math.max(0.4, dist * Config.GizmoScale)
    if drag then len = drag.len end

    local okO, ox, oy = toScreen(origin)
    gizmo = { origin = origin, len = len, scr = {} }

    for i, axis in ipairs(AXES) do
        local ok1, tx, ty = toScreen(origin + axis.vec * len)
        if okO and ok1 then
            gizmo.scr[i] = { x0 = ox, y0 = oy, x1 = tx, y1 = ty }
        end
    end

    -- Hover detection
    if not drag and not cursor.overUI and not looking then
        local best, bestDist = nil, Config.GizmoPickRadius
        for i, s in pairs(gizmo.scr) do
            local d = distToSegment(
                cursor.x * cursor.aspect, cursor.y,
                s.x0 * cursor.aspect, s.y0,
                s.x1 * cursor.aspect, s.y1
            )
            if d < bestDist then best, bestDist = i, d end
        end
        hoverAxis = best
    end

    -- Drag update
    if drag then
        if not mouseDown then
            drag = nil
        else
            local dx = (cursor.x - drag.cx) * cursor.aspect
            local dy = cursor.y - drag.cy
            local t = (dx * drag.dirx + dy * drag.diry) * drag.wps
            if snap > 0.0 then t = math.floor(t / snap + 0.5) * snap end
            local p = drag.start + AXES[drag.axis].vec * t
            rec.x, rec.y, rec.z = p.x, p.y, p.z
            applyRecord(rec)
            pushTransform(false)
        end
    end

    -- Draw
    for i, axis in ipairs(AXES) do
        local col = axis.col
        if (drag and drag.axis == i) or (not drag and hoverAxis == i) then
            col = { 255, 255, 120 }
        end
        drawAxis(origin, len, axis, col)
    end
end

local function startDrag(axisIndex)
    local rec = props[selectedId]
    local s = gizmo and gizmo.scr[axisIndex]
    if not rec or not s then return end

    local vx, vy = (s.x1 - s.x0) * cursor.aspect, s.y1 - s.y0
    local screenLen = math.sqrt(vx * vx + vy * vy)
    if screenLen < 0.02 then
        return toast('Rotate the camera: this axis points at/away from you.')
    end

    drag = {
        axis = axisIndex,
        start = vector3(rec.x, rec.y, rec.z),
        cx = cursor.x, cy = cursor.y,
        dirx = vx / screenLen, diry = vy / screenLen,
        wps = gizmo.len / screenLen,
        len = gizmo.len,
    }
end

local function pickProp()
    local bestId, bestDist = nil, Config.SelectRadius
    for id, p in pairs(props) do
        local ok, sx, sy = toScreen(vector3(p.x, p.y, p.z))
        if ok then
            local d = math.sqrt(((sx - cursor.x) * cursor.aspect) ^ 2 + (sy - cursor.y) ^ 2)
            if d < bestDist then bestId, bestDist = id, d end
        end
    end
    if bestId then
        selectedId = bestId
        sendState()
    end
end

-- ============================================================
-- Editor open / close
-- ============================================================
local function openEditor()
    if editorOpen then return end
    if not allowed then return toast('You do not have permission.') end

    camPos = GetGameplayCamCoord()
    local r = GetGameplayCamRot(2)
    camPitch, camYaw = r.x, r.z

    cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', camPos.x, camPos.y, camPos.z, camPitch, 0.0, camYaw, Config.CamFov, false, 2)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, false)
    FreezeEntityPosition(PlayerPedId(), true)

    editorOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open' })
    sendState()
end

local function closeEditor()
    if not editorOpen then return end
    editorOpen, drag, mouseDown, looking, keys = false, nil, false, false, {}
    SetNuiFocus(false, false)
    RenderScriptCams(false, false, 0, true, false)
    if cam then DestroyCam(cam, false) cam = nil end
    ClearFocus()
    FreezeEntityPosition(PlayerPedId(), false)
    SendNUIMessage({ action = 'close' })
end

RegisterCommand(Config.Command, function()
    if editorOpen then closeEditor() else openEditor() end
end, false)

-- ============================================================
-- Main loop
-- ============================================================
CreateThread(function()
    local focusTimer = 0
    while true do
        if editorOpen and cam then
            Wait(0)
            updateCamera()
            updateGizmo()
            local now = GetGameTimer()
            if now - focusTimer > 500 then
                focusTimer = now
                SetFocusPosAndVel(camPos.x, camPos.y, camPos.z, 0.0, 0.0, 0.0)
            end
        else
            Wait(300)
        end
    end
end)

-- ============================================================
-- NUI callbacks
-- ============================================================
RegisterNUICallback('close', function(_, cb) closeEditor() cb('ok') end)

RegisterNUICallback('spawn', function(data, cb)
    CreateThread(function() spawnProp(data.model) end)
    cb('ok')
end)

RegisterNUICallback('createYmap', function(data, cb) createYmap(data.name) cb('ok') end)
RegisterNUICallback('deleteYmap', function(data, cb) deleteYmap(data.name) cb('ok') end)

RegisterNUICallback('selectYmap', function(data, cb)
    if ymaps[data.name] then activeYmap = data.name sendState() end
    cb('ok')
end)

RegisterNUICallback('addToYmap', function(_, cb) addToYmap() cb('ok') end)

RegisterNUICallback('selectProp', function(data, cb)
    if props[data.id] then selectedId = data.id sendState() end
    cb('ok')
end)

RegisterNUICallback('deleteProp', function(data, cb) deleteProp(data.id or selectedId) cb('ok') end)

RegisterNUICallback('setTransform', function(data, cb)
    local rec = props[selectedId]
    if rec then
        rec.x = tonumber(data.x) or rec.x
        rec.y = tonumber(data.y) or rec.y
        rec.z = tonumber(data.z) or rec.z
        rec.h = (tonumber(data.h) or rec.h) % 360.0
        applyRecord(rec)
    end
    cb('ok')
end)

RegisterNUICallback('snapGround', function(_, cb)
    CreateThread(snapToGround)
    cb('ok')
end)

RegisterNUICallback('setSnap', function(data, cb)
    snap = math.max(0.0, tonumber(data.value) or 0.0)
    cb('ok')
end)

RegisterNUICallback('export', function(data, cb) exportYmap(data.name) cb('ok') end)

-- Input
RegisterNUICallback('keys', function(data, cb) keys = data or {} cb('ok') end)

RegisterNUICallback('look', function(data, cb) looking = data.down and true or false cb('ok') end)

RegisterNUICallback('cursor', function(data, cb)
    cursor.x, cursor.y = data.x or 0.5, data.y or 0.5
    cursor.aspect = data.aspect or cursor.aspect
    cursor.overUI = data.overUI and true or false
    if looking then
        camYaw = camYaw - (data.dx or 0) * Config.LookSensitivity
        camPitch = math.max(-89.0, math.min(89.0, camPitch - (data.dy or 0) * Config.LookSensitivity))
    end
    cb('ok')
end)

RegisterNUICallback('mouse', function(data, cb)
    if data.btn == 0 then
        if data.type == 'down' then
            mouseDown = true
            if hoverAxis then startDrag(hoverAxis) else pickProp() end
        else
            mouseDown = false
            drag = nil
        end
    end
    cb('ok')
end)

RegisterNUICallback('wheel', function(data, cb)
    local factor = (data.d or 0) > 0 and 0.85 or 1.18
    camSpeed = math.max(Config.CamSpeedMin, math.min(Config.CamSpeedMax, camSpeed * factor))
    SendNUIMessage({ action = 'speed', value = camSpeed })
    cb('ok')
end)

-- ============================================================
-- Server events
-- ============================================================
if Config.UseAce then
    CreateThread(function()
        Wait(1000)
        TriggerServerEvent('ymapbuilder:checkPermission')
    end)
    RegisterNetEvent('ymapbuilder:permission', function(ok) allowed = ok end)
end

RegisterNetEvent('ymapbuilder:exported', function(file)
    toast('Saved: ' .. file)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    closeEditor()
    for _, p in pairs(props) do
        if p.entity and DoesEntityExist(p.entity) then DeleteEntity(p.entity) end
    end
end)
