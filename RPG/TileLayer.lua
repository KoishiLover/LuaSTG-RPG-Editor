---@class rpg.TileLayer
local TileLayer = {} 
TileLayer.__index = TileLayer 

---创建一个Tile层
---@param columns int 地图列数
---@param rows int  地图行数
---@param w int 宽
---@param h int 高
function TileLayer.new(columns, rows, w,h)
    local self = setmetatable({},TileLayer)
    assert(columns > 0 and columns == math.floor(columns),
        "图层列数必须是正整数")
    assert(rows > 0 and rows == math.floor(rows),
        "图层行数必须是正整数")
    self.columns = columns 
    self.rows = rows 
    self.w = w 
    self.h = h
    self.visible =true 
    self.data = {}
    return self
end
---获取坐标对应的ID
---@param x int
---@param y int 
function TileLayer:get_index(x,y)
    assert(x == math.floor(x) and y == math.floor(y),"坐标必须是整数")
    assert(x >= 0 and x < self.columns, "横坐标越界")
    assert(y >= 0 and y < self.rows, "纵坐标越界")

    return y*self.columns + x + 1 
end

function TileLayer:set_tile(x,y,tile)
    local index = self:get_index(x,y) 
    self.data[index] = tile 
end
---@param x int 
---@param y int 
---@return Tile|nil
function TileLayer:get_tile(x,y)
    local index = self:get_index(x,y) 
    return self.data[index]
end

---@param tile Tile|nil
function TileLayer:fill(tile)
    for i = 1, self.columns * self.rows do 
        self.data[i] = tile
    end
end

---@param ox number
---@param oy number
---@param timer number 
---@param alpha number
function TileLayer:render(ox,oy,timer,alpha)

    if not self.visible then 
        return 
    end

    local w,h = self.w ,self.h
    for y = 0, self.rows - 1 do 
        local row = y * self.columns
        local py = oy - (y+0.5)*h 
        for x = 0, self.columns - 1 do 
            local tile = self.data[row + x + 1]
            if tile then
                local px = ox + (x + 0.5) * w  
                tile:draw(px,py,timer,alpha) 
            end
        end
    end
end

return TileLayer 