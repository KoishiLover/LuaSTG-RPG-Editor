---@class rpg.Tile
local Tile = {}
Tile.__index = Tile 

---@param frames string[]
---@param interval int
---@param offset int 
function Tile.new(frames, interval, offset)
    assert(#frames>0,"至少要有一动画帧")
    local self = setmetatable({},Tile)
    self.interval = interval or 8
    self.frames = frames
    self.color = {255,255,255,255}
    self.offset = offset or 0
    self.blend = ""
    self.turns = 0
    return self
end

-- turns 是顺时针旋转的四分之一圈数。未旋转的图块保留原存档键。
function Tile.key(set_id, id, turns)
    local key = set_id .. ":" .. id
    if not turns or turns == 0 then return key end
    assert(turns == 1 or turns == 2 or turns == 3, "图块旋转量无效")
    return key .. "@" .. turns
end

---@param blend lstg.BlendMode
---@param color number[]
function Tile:set_color(blend,color)
    self.blend = blend
    self.color = color
end 

-- 每行由等宽的动画帧组组成。stride 是相邻两帧相同图块之间的列数。
-- 从手选的图块开始，在当前行循环。例如水面 454 → 462 → … → 510 → 454。
---@param set rpg.TileSet
---@param id integer
---@param entry table
---@param turns? integer
---@return rpg.Tile
function Tile.from_tileset(set, id, entry, turns)
    local anim = entry.animation
    local stride, interval = set.columns, nil
    if anim ~= nil then
        assert(type(anim) == "table", "无效的图块动画配置 " .. entry.id)
        stride, interval = anim.stride, anim.interval
        assert(type(stride) == "number" and stride > 0 and stride % 1 == 0
            and set.columns % stride == 0, "动画步长必须整除图集列数 " .. entry.id)
        assert(type(interval) == "number" and interval > 0 and interval % 1 == 0,
            "动画间隔必须是正整数 " .. entry.id)
    end
    local frames = {}
    local col = id % set.columns
    for dx = 0, set.columns - 1, stride do
        local frame = id - col + (col + dx) % set.columns
        set:LoadTile(frame)
        frames[#frames + 1] = set:GetTile(frame)
    end
    local tile = Tile.new(frames, interval)
    tile.set_id, tile.id, tile.turns = entry.id, id, turns or 0
    local alpha = entry.additive_alpha
    if alpha ~= nil then
        assert(type(alpha) == "number" and alpha >= 0 and alpha <= 255, "图集的加法混合强度应在 0 到 255 之间")
        tile:set_color("mul+add", {alpha, 255, 255, 255})
    end
    return tile
end

function Tile:draw(x,y,timer,alpha,rot,scale)
    local step = math.floor((timer+self.offset) / self.interval) 
    local index = step % #self.frames + 1 
    local img = self.frames[index] 
    local a,r,g,b = unpack(self.color)
    a = a*(alpha or 1) 
    SetImageState(img,self.blend,Color(a,r,g,b))
    Render(img, x, y, (rot or 0) - self.turns * 90, scale or 1)
end

return Tile
