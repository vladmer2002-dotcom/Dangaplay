-- NaturalAirScrubber - control.lua
--
-- Adds directed pollution flow towards working air scrubbers (add-on for atan-air-scrubbing).
--
-- How it works:
--  * Scrubbers are registered per chunk. One chunk is processed once per cycle,
--    no matter how many scrubbers it contains.
--  * Each chunk with a working scrubber is processed once every INTERVAL ticks. The work is
--    spread over those ticks (every chunk has its own "phase"), so there is no single big spike.
--  * Pollution is read in one pass (snapshot), moved one chunk towards the scrubber,
--    and written back with a single net pollute() call per chunk.
--  * Registration relies on build/destroy events plus an optional periodic rescan
--    (see the "Scrubber Rescan Interval" map setting), because some quality scrubbers
--    are not reported by build events.

---------------------------------------------------------------------------
-- CONSTANTS (adjust if needed)
---------------------------------------------------------------------------
local CHUNK = 32
local INTERVAL = 60          -- ticks between two updates of the same chunk
local MAX_POLLUTION = 250    -- do not push pollution into a chunk that already holds more than this
local MIN_MOVE = 0.01        -- pollution amounts below this are not moved
local CHECK_STATUS = true    -- true = scrubbers without power / disabled do not pull pollution

-- Entity names of the scrubbers from atan-air-scrubbing (one per quality level).
-- If this list is empty, every entity with "scrubber" in its name is used instead.
local EXPLICIT_NAMES = {
    "atan-air-scrubber",
    "uncommon-atan-air-scrubber",
    "rare-atan-air-scrubber",
    "epic-atan-air-scrubber",
    "legendary-atan-air-scrubber",
}

local SETTING_RADIUS = "natural-air-scrubber-radius"
local SETTING_DEBUG = "natural-air-scrubber-debug"
local SETTING_RESYNC = "natural-air-scrubber-resync-seconds" -- 0 = rescan disabled

local RATE_SCALE = INTERVAL / 60  -- keeps the overall speed the same if INTERVAL is changed

---------------------------------------------------------------------------
-- SCRUBBER NAMES
---------------------------------------------------------------------------
local IGNORED_TYPES = {
    ["corpse"] = true,
    ["entity-ghost"] = true,
    ["item-request-proxy"] = true,
    ["item-entity"] = true,
}

local name_set, name_list

local function get_names()
    if name_set then return name_set, name_list end
    name_set, name_list = {}, {}
    if #EXPLICIT_NAMES > 0 then
        for _, n in ipairs(EXPLICIT_NAMES) do
            name_set[n] = true
            name_list[#name_list + 1] = n
        end
    else
        for name, proto in pairs(prototypes.entity) do
            if not IGNORED_TYPES[proto.type] and name:find("scrubber", 1, true) then
                name_set[name] = true
                name_list[#name_list + 1] = name
            end
        end
    end
    return name_set, name_list
end

---------------------------------------------------------------------------
-- STATUSES THAT MEAN "NOT WORKING"
---------------------------------------------------------------------------
local INACTIVE = {}
do
    local es = defines.entity_status
    for _, n in ipairs{"no_power", "disabled_by_control_behavior", "disabled_by_script"} do
        if es[n] then INACTIVE[es[n]] = true end
    end
end

---------------------------------------------------------------------------
-- REGISTRY: storage.chunks[key] = {s, cx, cy, phase, n, scrubbers = {[unit_number] = entity}}
--           storage.unit_key[unit_number] = key
--           storage.buckets[phase + 1][key] = true
---------------------------------------------------------------------------
local function chunk_key(s, cx, cy)
    return s .. ":" .. cx .. ":" .. cy
end

local function remove_chunk(key)
    local chunk = storage.chunks[key]
    if not chunk then return end
    for un in pairs(chunk.scrubbers) do
        storage.unit_key[un] = nil
    end
    local bucket = storage.buckets[chunk.phase + 1]
    if bucket then bucket[key] = nil end
    storage.chunks[key] = nil
end

local function register(entity)
    if not (entity and entity.valid) then return end
    if not get_names()[entity.name] then return end
    local un = entity.unit_number
    if not un or storage.unit_key[un] then return end

    local pos = entity.position
    local s = entity.surface_index
    local cx = math.floor(pos.x / CHUNK)
    local cy = math.floor(pos.y / CHUNK)
    local key = chunk_key(s, cx, cy)

    local chunk = storage.chunks[key]
    if not chunk then
        local phase = storage.next_phase
        storage.next_phase = (phase + 1) % INTERVAL
        chunk = {s = s, cx = cx, cy = cy, phase = phase, n = 0, scrubbers = {}}
        storage.chunks[key] = chunk
        local bucket = storage.buckets[phase + 1]
        if not bucket then
            bucket = {}
            storage.buckets[phase + 1] = bucket
        end
        bucket[key] = true
    end

    chunk.scrubbers[un] = entity
    chunk.n = chunk.n + 1
    storage.unit_key[un] = key
end

local function unregister(entity)
    if not (entity and entity.valid) then return end
    local un = entity.unit_number
    if not un then return end
    local key = storage.unit_key[un]
    if not key then return end
    storage.unit_key[un] = nil
    local chunk = storage.chunks[key]
    if not chunk then return end
    if chunk.scrubbers[un] then
        chunk.scrubbers[un] = nil
        chunk.n = chunk.n - 1
    end
    if chunk.n <= 0 then
        remove_chunk(key)
    end
end

local function rebuild_all()
    rendering.clear(script.mod_name) -- also removes leftover debug objects from older versions
    storage.scrubbers = nil          -- old storage format
    storage.debug_renderings = nil   -- old storage format
    storage.chunks = {}
    storage.unit_key = {}
    storage.buckets = {}
    storage.next_phase = 0

    local _, list = get_names()
    if #list == 0 then return end
    for _, surface in pairs(game.surfaces) do
        for _, entity in pairs(surface.find_entities_filtered{name = list}) do
            register(entity)
        end
    end
end

---------------------------------------------------------------------------
-- DEBUG OVERLAY
---------------------------------------------------------------------------
local function draw_debug(surface, chunk, entity, radius, active)
    local pos = entity.position
    rendering.draw_text{
        text = active and "ACTIVE" or "INACTIVE",
        surface = surface,
        target = {x = pos.x, y = pos.y - 1.5},
        color = active and {r = 0, g = 255, b = 0} or {r = 255, g = 0, b = 0},
        scale = 1.0,
        alignment = "center",
        time_to_live = INTERVAL + 1
    }
    if active then
        rendering.draw_rectangle{
            surface = surface,
            left_top = {x = (chunk.cx - radius) * CHUNK, y = (chunk.cy - radius) * CHUNK},
            right_bottom = {x = (chunk.cx + radius + 1) * CHUNK, y = (chunk.cy + radius + 1) * CHUNK},
            color = {r = 0, g = 255, b = 0, a = 100},
            width = 2,
            filled = false,
            time_to_live = INTERVAL + 1
        }
    end
end

---------------------------------------------------------------------------
-- PROCESSING OF ONE CHUNK THAT CONTAINS SCRUBBERS
---------------------------------------------------------------------------
local function process_chunk(key, chunk, radius, show_debug)
    local surface = game.get_surface(chunk.s)
    if not surface then
        remove_chunk(key)
        return
    end

    -- find the first scrubber that is actually working (and clean up invalid ones on the way)
    local active, anchor
    for un, e in pairs(chunk.scrubbers) do
        if e.valid then
            anchor = anchor or e
            if not CHECK_STATUS or not INACTIVE[e.status] then
                active = e
                break
            end
        else
            chunk.scrubbers[un] = nil
            chunk.n = chunk.n - 1
            storage.unit_key[un] = nil
        end
    end

    if chunk.n <= 0 then
        remove_chunk(key)
        return
    end

    if not active then
        if show_debug and anchor then
            draw_debug(surface, chunk, anchor, radius, false)
        end
        return
    end

    if show_debug then
        draw_debug(surface, chunk, active, radius, true)
    end

    local size = radius * 2 + 1
    local base_x = (chunk.cx - radius) * CHUNK + CHUNK / 2
    local base_y = (chunk.cy - radius) * CHUNK + CHUNK / 2
    local pos = {x = 0, y = 0}

    -- 1) snapshot of the pollution in the whole square
    local p = {}
    for gx = 0, size - 1 do
        pos.x = base_x + gx * CHUNK
        local row = gx * size
        for gy = 0, size - 1 do
            pos.y = base_y + gy * CHUNK
            p[row + gy + 1] = surface.get_pollution(pos)
        end
    end

    -- 2) calculate the moves (every chunk moves one step towards the center)
    local d = {}
    local denom = radius * 2
    for gx = 0, size - 1 do
        local x = gx - radius
        local sx = (x > 0 and 1) or (x < 0 and -1) or 0
        local row = gx * size
        for gy = 0, size - 1 do
            local y = gy - radius
            if x ~= 0 or y ~= 0 then
                local idx = row + gy + 1
                local a = p[idx]
                if a > MIN_MOVE then
                    local sy = (y > 0 and 1) or (y < 0 and -1) or 0
                    local nidx = (gx - sx) * size + (gy - sy) + 1
                    if p[nidx] < MAX_POLLUTION then
                        local amount
                        if a < 2 then
                            amount = a
                        else
                            local dist = math.abs(x) + math.abs(y)
                            local rate = math.max(0.05, 0.45 - dist * (0.35 / denom))
                            amount = a * math.min(1, rate * RATE_SCALE)
                        end
                        d[idx] = (d[idx] or 0) - amount
                        d[nidx] = (d[nidx] or 0) + amount
                    end
                end
            end
        end
    end

    -- 3) one net pollute() call per chunk
    for gx = 0, size - 1 do
        local row = gx * size
        pos.x = base_x + gx * CHUNK
        for gy = 1, size do
            local delta = d[row + gy]
            if delta and delta ~= 0 then
                pos.y = base_y + (gy - 1) * CHUNK
                surface.pollute(pos, delta)
            end
        end
    end
end

---------------------------------------------------------------------------
-- MAIN LOOP: every tick only one "bucket" of chunks is processed
---------------------------------------------------------------------------
local function resync()
    local _, list = get_names()
    if #list == 0 then return end
    for _, surface in pairs(game.surfaces) do
        for _, entity in pairs(surface.find_entities_filtered{name = list}) do
            register(entity) -- already registered scrubbers are skipped
        end
    end
end

script.on_event(defines.events.on_tick, function(event)
    if not storage.chunks then
        rebuild_all()
    else
        local secs = settings.global[SETTING_RESYNC].value
        if secs > 0 and event.tick % (secs * 60) == 0 then
            resync()
        end
    end

    local bucket = storage.buckets[event.tick % INTERVAL + 1]
    if not bucket or next(bucket) == nil then return end

    local radius = settings.global[SETTING_RADIUS].value
    local show_debug = settings.global[SETTING_DEBUG].value

    for key in pairs(bucket) do
        local chunk = storage.chunks[key]
        if chunk then
            process_chunk(key, chunk, radius, show_debug)
        else
            bucket[key] = nil
        end
    end
end)

---------------------------------------------------------------------------
-- INIT / EVENTS
---------------------------------------------------------------------------
script.on_init(rebuild_all)
script.on_configuration_changed(rebuild_all)

script.on_event({
    defines.events.on_built_entity,
    defines.events.on_robot_built_entity,
    defines.events.script_raised_built,
    defines.events.script_raised_revive
}, function(event)
    if storage.chunks then register(event.entity) end
end)

script.on_event(defines.events.on_entity_cloned, function(event)
    if storage.chunks then register(event.destination) end
end)

script.on_event({
    defines.events.on_pre_player_mined_item,
    defines.events.on_robot_pre_mined,
    defines.events.on_entity_died,
    defines.events.script_raised_destroy
}, function(event)
    if storage.chunks then unregister(event.entity) end
end)

script.on_event(defines.events.on_surface_deleted, function(event)
    if not storage.chunks then return end
    local to_remove = {}
    for key, chunk in pairs(storage.chunks) do
        if chunk.s == event.surface_index then
            to_remove[#to_remove + 1] = key
        end
    end
    for _, key in ipairs(to_remove) do
        remove_chunk(key)
    end
end)

---------------------------------------------------------------------------
-- COMMANDS AND HOTKEY
---------------------------------------------------------------------------

-- /nas-inspect: hover over an entity and run the command to print its name, quality
-- and whether it is registered as a scrubber.
commands.add_command("nas-inspect", "Inspect the entity under the cursor (NaturalAirScrubber).", function(cmd)
    local player = game.get_player(cmd.player_index)
    if not player then return end
    local e = player.selected
    if not (e and e.valid) then
        player.print("NaturalAirScrubber: hover over an entity first.")
        return
    end
    local un = e.unit_number
    player.print(string.format(
        "name=%s type=%s quality=%s unit_number=%s status=%s registered=%s name_matches=%s",
        e.name, e.type, e.quality and e.quality.name or "?", tostring(un), tostring(e.status),
        tostring(un ~= nil and storage.unit_key[un] ~= nil), tostring(get_names()[e.name] == true)))
end)

-- Manual rescan of the whole map (command and hotkey). Admins only in multiplayer.
local function manual_rebuild(player_index)
    local player = player_index and game.get_player(player_index)
    if player and game.is_multiplayer() and not player.admin then
        player.print("NaturalAirScrubber: only admins can rescan scrubbers.")
        return
    end
    rebuild_all()
    game.print("NaturalAirScrubber: registry rebuilt, " .. table_size(storage.unit_key) .. " scrubbers found.")
end

-- /nas-rebuild: manually rescan for scrubbers (if something gets stuck)
commands.add_command("nas-rebuild", "Rebuild the NaturalAirScrubber scrubber registry.", function(cmd)
    manual_rebuild(cmd.player_index)
end)

-- Hotkey (default CTRL + SHIFT + R, can be changed in Settings > Controls > Mods)
script.on_event("natural-air-scrubber-rescan", function(event)
    manual_rebuild(event.player_index)
end)
