-- One local RGBA tile. No downloads or pixel writes in the animation loop.
local Grain = {}
function Grain.new(gui)
    local image, label, last
    local failed = false
    local function release()
        if label then label:Destroy() end
        if image then image:Destroy() end
        label, image, last = nil, nil, nil
    end
    local function create()
        local size = Vector2.new(128,128)
        image = assert(game:GetService("AssetService"):CreateEditableImage({Size=size}),"No image budget")
        local pixels = buffer.create(128*128*4)
        local rng = Random.new(3103)
        for i=0,128*128-1 do
            local value = rng:NextInteger(0,255)
            buffer.writeu32(pixels,i*4,4278190080+value*65793)
        end
        image:WritePixelsBuffer(Vector2.zero,size,pixels)
        label = Instance.new("ImageLabel")
        label.Name = "FilmGrain"
        label.BackgroundTransparency = 1
        label.ImageContent = Content.fromObject(image)
        label.ImageTransparency = 0.956
        label.ScaleType = Enum.ScaleType.Tile
        label.TileSize = UDim2.fromOffset(128,128)
        label.Size = UDim2.new(1,128,1,128)
        label.Parent = gui
    end
    local function update(frame,analog)
        if frame == nil then
            if label then release() end
            return
        end
        if failed or frame == last then return end
        if not label then
            local ok,err = pcall(create)
            if not ok then
                failed = true
                release()
                warn("[HRE] Grain unavailable, keeping remaining effects",err)
                return
            end
        end
        last = frame
        local x,y = analog.offset(frame)
        label.Position = UDim2.fromOffset(x,y)
    end
    return update,release
end
return Grain
