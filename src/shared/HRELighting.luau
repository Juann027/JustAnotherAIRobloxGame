-- Pure ranking and intensity policy. Only additive light is budgeted here.
local L = {}
L.budget = {Low=1, Medium=2, High=3, Ultra=4}

function L.kind(group, name)
    if group=="Supermarket" and name=="FluorescentTube" then return "SurfaceLight" end
    if group=="ShelterLantern" and name:sub(1,15)=="BatteryLantern_" then return "PointLight" end
    return nil
end

function L.rank(entries, p, market, quality)
    local near = {}
    local count = L.budget[quality] or 0
    if count == 0 then return near end
    for _,e in ipairs(entries) do
        local pos = e.position
        local dy = math.abs(p.Y-pos.Y)
        if e.enabled and e.market==market and (market or dy<=7) then
            local dx,dz = p.X-pos.X,p.Z-pos.Z
            local d = math.sqrt(dx*dx+dy*dy+dz*dz)
            local radius = market and 34 or 19
            if d < radius then
                local u = 1-d/radius
                e.weight = u*u*(3-2*u)
                e.score = d - (e.active and 1.5 or 0)
                local at = #near+1
                while at>1 do
                    local prev = near[at-1]
                    if prev.score<e.score or (prev.score==e.score and prev.id<=e.id) then break end
                    at=at-1
                end
                if at<=count then
                    table.insert(near,at,e)
                    if #near>count then table.remove(near) end
                end
            end
        end
    end
    return near
end

function L.intensity(e, t, reduced, fill)
    local power = 1
    if not reduced then
        local x = t + e.seed
        if e.flicker then
            -- A smooth dip in the extra light, never a strobe on the source.
            power = 1-0.38*((1+math.sin(x*1.7))*0.5)^6
        elseif not e.market then
            power = 0.97+0.03*math.sin(x*1.2)
        end
    end
    return math.max(0,math.min(fill,e.brightness*0.35))*e.weight*power
end

return L
