local function f(n) return string.format('%.6f', n) end

local function hasPermission(src)
    if not Config.UseAce then return true end
    return IsPlayerAceAllowed(src, 'ymapbuilder.use')
end

RegisterNetEvent('ymapbuilder:checkPermission', function()
    local src = source
    TriggerClientEvent('ymapbuilder:permission', src, hasPermission(src))
end)

RegisterNetEvent('ymapbuilder:export', function(name, props)
    local src = source
    if not hasPermission(src) then return end
    if type(props) ~= 'table' or #props == 0 then return end

    name = tostring(name):gsub('[^%w_%-]', '')
    if name == '' then name = 'mymap' end

    local clean = {}
    for _, p in ipairs(props) do
        local x, y, z, h = tonumber(p.x), tonumber(p.y), tonumber(p.z), tonumber(p.heading)
        local model = tostring(p.model or ''):gsub('[^%w_%-]', '')
        if x and y and z and h and model ~= '' then
            clean[#clean + 1] = { model = model, x = x, y = y, z = z, heading = h }
        end
    end
    if #clean == 0 then return end

    local minX, minY, minZ = math.huge, math.huge, math.huge
    local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
    for _, p in ipairs(clean) do
        minX, minY, minZ = math.min(minX, p.x), math.min(minY, p.y), math.min(minZ, p.z)
        maxX, maxY, maxZ = math.max(maxX, p.x), math.max(maxY, p.y), math.max(maxZ, p.z)
    end
    local pad = Config.ExtentsPad

    local out = {}
    local function add(s) out[#out + 1] = s end

    add('<?xml version="1.0" encoding="UTF-8"?>')
    add('<CMapData>')
    add('  <name>' .. name .. '</name>')
    add('  <parent />')
    add('  <flags value="0" />')
    add('  <contentFlags value="0" />')
    add(('  <streamingExtentsMin x="%s" y="%s" z="%s" />'):format(f(minX - pad), f(minY - pad), f(minZ - pad)))
    add(('  <streamingExtentsMax x="%s" y="%s" z="%s" />'):format(f(maxX + pad), f(maxY + pad), f(maxZ + pad)))
    add(('  <entitiesExtentsMin x="%s" y="%s" z="%s" />'):format(f(minX), f(minY), f(minZ)))
    add(('  <entitiesExtentsMax x="%s" y="%s" z="%s" />'):format(f(maxX), f(maxY), f(maxZ)))
    add('  <entities>')

    for i, p in ipairs(clean) do
        local h = math.rad(p.heading) / 2
        local qz, qw = math.sin(h), math.cos(h)
        add('    <Item type="CEntityDef">')
        add('      <archetypeName>' .. p.model .. '</archetypeName>')
        add('      <flags value="1572864" />')
        add('      <guid value="' .. (1000000 + i) .. '" />')
        add(('      <position x="%s" y="%s" z="%s" />'):format(f(p.x), f(p.y), f(p.z)))
        add(('      <rotation x="0" y="0" z="%s" w="%s" />'):format(f(qz), f(qw)))
        add('      <scaleXY value="1" />')
        add('      <scaleZ value="1" />')
        add('      <parentIndex value="-1" />')
        add('      <lodDist value="' .. Config.LodDistance .. '" />')
        add('      <childLodDist value="0" />')
        add('      <lodLevel>LODTYPES_DEPTH_ORPHANHD</lodLevel>')
        add('      <numChildren value="0" />')
        add('      <priorityLevel>PRI_REQUIRED</priorityLevel>')
        add('      <extensions />')
        add('      <ambientOcclusionMultiplier value="255" />')
        add('      <artificialAmbientOcclusion value="255" />')
        add('      <tintValue value="0" />')
        add('    </Item>')
    end

    add('  </entities>')
    add('  <containerLods />')
    add('  <boxOccluders />')
    add('  <occludeModels />')
    add('  <physicsDictionaries />')
    add('  <instancedData><ImapLink /><PropInstanceList /><GrassInstanceList /></instancedData>')
    add('  <timeCycleModifiers />')
    add('  <carGenerators />')
    add('  <LODLightsSOA />')
    add('  <DistantLODLightsSOA />')
    add('  <block><version value="0" /><flags value="0" /><name>' .. name .. '</name><exportedBy>ymapbuilder</exportedBy><owner /><time /></block>')
    add('</CMapData>')

    local file = name .. '.ymap.xml'
    SaveResourceFile(GetCurrentResourceName(), file, table.concat(out, '\n'), -1)
    TriggerClientEvent('ymapbuilder:exported', src, GetCurrentResourceName() .. '/' .. file)
end)
