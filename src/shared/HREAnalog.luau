-- Deterministic sampling. Time is supplied by the presentation layer.
local A = {}
local rates = {Medium=6, High=9, Ultra=12}

function A.sample(quality, seconds, reduced, grain, tracking)
    local rate = rates[quality]
    if not rate or reduced then return nil, nil end
    local frame = grain and math.floor(seconds*rate) or nil
    local phase = seconds % 12
    -- A single quiet sweep every twelve seconds, opt-in only.
    local band = nil
    if tracking and quality ~= "Medium" and phase < 2 then
        band = phase*0.54-0.08
    end
    return frame, band
end

function A.offset(frame)
    return -(frame*47 % 128), -((frame*73+math.floor(frame/128)*31) % 128)
end

return A
