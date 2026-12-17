-- Additional grade over the server's lighting. RGB, lift, contrast, saturation,
-- bloom, local fill and edge opacity are interpolated as independent channels.
local H = {}
H.profiles = {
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
    for _, room in ipairs(config.Shelter.Rooms) do
        local b = room.Bounds
        if b and room.RoomType ~= "Garden" and room.RoomType ~= "WaterCollector" then
            local c, size = b.CenterOffset, b.Size
            if math.abs(position.X-origin.X-c.X) <= size.X/2
                and math.abs(position.Y-origin.Y-c.Y) <= size.Y/2
                and math.abs(position.Z-origin.Z-c.Z) <= size.Z/2 then
                return room
            end
        end
    end
end

function H.resolve(phase, room)
    if phase == "DayZero" then return "Supermarket" end
    if phase == "MatchEnd" or not phase then return nil end
    if room then return "Interior" end
    if phase == "Night" then return "Night" end
    return "Day"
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
