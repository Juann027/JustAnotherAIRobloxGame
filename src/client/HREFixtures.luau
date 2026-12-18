-- Index only the authored Lighting folders. Never change a replicated Light.
local F = {}
-- visible(part, p): optional line-of-sight test, refreshed with the index (INC-17).
local CHECK_RADIUS = 36
function F.new(policy, world, makeLight, visible)
    world = world or workspace
    makeLight = makeLight or Instance.new
    local entries, active = {}, {}
    local group, refresh = nil, 0
    local function drop(source)
        local extra = active[source]
        if extra then extra:Destroy() end
        active[source] = nil
    end
    local function clear()
        if group == nil then return end
        for source in pairs(active) do drop(source) end
        entries, group, refresh = {}, nil, 0
    end
    local function scan(market)
        local map = world:FindFirstChild("AuthoredMap")
        local area = map and map:FindFirstChild(market and "Supermarket" or "Shelter")
        local folder = area and area:FindFirstChild("Lighting")
        entries = {}
        if not folder then return end
        for _,part in ipairs(folder:GetChildren()) do
            local kind = policy.kind(part:GetAttribute("LightGroup"),part.Name)
            if kind and part:IsA("BasePart") then
                for _,source in ipairs(part:GetChildren()) do
                    if source:IsA(kind) and source.Name ~= "HREAccent"
                        and type(source:GetAttribute("BaseBrightness")) == "number" then
                        local p = part.Position
                        table.insert(entries,{
                            source=source, part=part, position=p, market=market,
                            id=part.Name.."/"..tostring(p), seed=p.X*0.41+p.Z*0.17,
                            flicker=part:GetAttribute("Flicker")==true,
                        })
                        break
                    end
                end
            end
        end
    end
    local function update(dt,p,market,preset,t,reduced,fill)
        if group~=market then clear() group=market end
        refresh = refresh-dt
        if refresh<=0 then
            scan(market)
            refresh=0.5
            -- A light behind a wall is never reinforced: accents have no shadows.
            for _,e in ipairs(entries) do
                local q = e.position
                local dx,dy,dz = p.X-q.X,p.Y-q.Y,p.Z-q.Z
                e.seen = not visible or dx*dx+dy*dy+dz*dz>=CHECK_RADIUS*CHECK_RADIUS
                    or visible(e.part,p)
            end
        end
        for _,e in ipairs(entries) do
            local s=e.source
            e.active = active[s]~=nil
            e.enabled = e.seen~=false and s.Parent==e.part and s.Enabled and s.Brightness>0
                and e.part:IsDescendantOf(world)
            e.brightness = s.Brightness
        end
        local selected = policy.rank(entries,p,market,preset)
        local keep = {}
        for _,e in ipairs(selected) do keep[e.source]=true end
        for source in pairs(active) do
            if not keep[source] then drop(source) end
        end
        for _,e in ipairs(selected) do
            local s=e.source
            local light = active[s]
            if not light then
                light = makeLight(s.ClassName)
                light.Name = "HREAccent"
                light.Shadows = false
                light.Brightness = 0
                if s:IsA("SurfaceLight") then
                    light.Face,light.Angle = s.Face,s.Angle
                end
                light.Parent = e.part
                active[s] = light
            end
            light.Color,light.Range = s.Color,s.Range
            local target = policy.intensity(e,t,reduced,fill)
            local k = reduced and 1 or 1-math.exp(-dt*6)
            light.Brightness = light.Brightness+(target-light.Brightness)*k
        end
    end
    return update, clear
end
return F
