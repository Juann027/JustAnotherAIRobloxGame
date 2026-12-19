-- Additional grade over the server's lighting. RGB, lift, contrast, saturation,
-- bloom, local fill and edge opacity are interpolated as independent channels.
local H = {}
H.profiles = {
    Lobby = {230, 246, 241, 0.011, 0.092, -0.145, 0.095, 0.36, 0.15},
    Kitchen =     {232, 248, 214,  0.006, 0.070, -0.19, 0.060, 0.44, 0.15},
    Basement =    {203, 224, 232,  0.008, 0.090, -0.26, 0.035, 0.26, 0.23},
    Bedroom =     {255, 231, 211,  0.000, 0.055, -0.22, 0.045, 0.32, 0.18},
    Garage =      {229, 230, 224,  0.004, 0.100, -0.30, 0.040, 0.36, 0.17},
    Day =         {255, 237, 207,  0.016, 0.100, -0.12, 0.100, 0,    0.14},
    Night =       {202, 226, 239,  0.012, 0.045, -0.14, 0.035, 0,    0.21},
    Interior =    {255, 241, 202, -0.004, 0.075, -0.17, 0.055, 0.46, 0.19},
    Supermarket = {223, 244, 215,  0.002, 0.085, -0.21, 0.070, 0.38, 0.16},
}
H.quality = {
    Low = {hz=10, bloom=false, shadows=false, lines=0},
    Medium = {hz=15, bloom=true, shadows=false, lines=0},
    High = {hz=24, bloom=true, shadows=false, lines=80},
    Ultra = {hz=30, bloom=true, shadows=true, lines=120},
}

function H.room(config, position)
    if not position then return nil end
    local origin = config.World.ShelterOrigin
    local best, depth = nil, -1
    for _, room in ipairs(config.Shelter.Rooms) do
        local b = room.Bounds
        if b and room.FloorId ~= "exterior" and room.RoomType ~= "Garden" and room.RoomType ~= "WaterCollector" then
            local c, size = b.CenterOffset, b.Size
            local d = math.min(size.X/2-math.abs(position.X-origin.X-c.X),
                size.Z/2-math.abs(position.Z-origin.Z-c.Z))
            if d >= 0 and d > depth and math.abs(position.Y-origin.Y-c.Y) <= size.Y/2 then
                best, depth = room, d
            end
        end
    end
    -- Feather inward only. Never sample another floor through a ceiling.
    local u = math.min(1,math.max(0,depth/2))
    return best, u*u*(3-2*u)
end

local types = {Kitchen="Kitchen",Bedroom="Bedroom",MainBedroom="Bedroom",Garage="Garage"}
function H.resolve(phase, room)
    if phase == "DayZero" then return "Supermarket" end
    if phase == "MatchEnd" or not phase then return nil end
    if room then
        if room.FloorId == "basement" then return "Basement" end
        return types[room.RoomType] or "Interior"
    end
    if phase == "Night" then return "Night" end
    return "Day"
end

function H.sample(phase, name, weight, out)
    local base = H.profiles[phase == "Night" and "Night" or "Day"]
    local target = H.profiles[name]
    for i, v in ipairs(target) do
        out[i] = base[i] + (v-base[i])*weight
    end
    return out
end

function H.blend(current, target, dt, instant)
    local weight = instant and 1 or 1 - math.exp(-math.max(dt, 0)*4)
    for i, value in ipairs(target) do
        current[i] = (current[i] or value) * (1-weight) + value * weight
    end
    return current
end

function H.power(t, reduced)
    if reduced then return 1 end
    return 0.97 + 0.02*math.sin(t*2.3) + 0.01*math.sin(t*5.1)
end

return H
