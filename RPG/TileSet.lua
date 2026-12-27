---@class rpg.TileSet
local TileSet = {} 

TileSet.__index = TileSet 

function TileSet.new(name,tex,w,h)
    local self = setmetatable({},TileSet) 
    self.name = name 
    self.tex = tex 
    self.w = w 
    self.h = h 
    ---格式必须符合要求
    local width,height = GetTextureSize(tex) 
    assert(width%w == 0 and height % h == 0,"纹理宽高必须可以被tile的宽高整除")
  
    self.columns =  width / w 
    self.rows = height / h
    self.count = self.columns * self.rows 

    self.tiles = {}
    self.map = {}
    return self
end
---获取tile在纹理左上角的坐标
---@param id int 待获取的tile的id
---@return number x tile左上角的x坐标 
---@return number y tile右上角的y坐标
function TileSet:GetTilePos(id)
    assert(id >=0 and id < self.count,"无效的Tile ID") 
    assert(id == math.floor(id), "Tile ID 必须是整数")
    local row = math.floor(id/self.columns) 
    local column = id % self.columns 

    return column*self.w , row*self.h
end

---从纹理加载一个tile
---@param id int
function TileSet:LoadTile(id)
    if self.tiles[id] then 
        return 
    end
    local x,y = self:GetTilePos(id)
    local w,h = self.w,self.h
    local img = self.name..':'..id
    LoadImage(img,self.tex,x,y,w,h) 
    self.tiles[id] = img
end
---加载所有Tile
function TileSet:LoadAllTiles()
    for i = 0, self.count-1 do 
        self:LoadTile(i)
    end
end

function TileSet:GetTile(id)
    local img
    if type(id) == "number" then 
        img = self.tiles[id] or nil 
    elseif type(id) =="string" then 
        img = self.map[id] or nil 
    end
    assert(img ~= nil, id.." 不存在")
    return img
end

function TileSet:SetAlias(id,name)
    assert(self.tiles[id]~=nil,"别名"..name.."设置失败,ID为 "..id.."的tile不存在")
    assert(self.map[name]==nil, "别名 "..name.." 已经存在")
    self.map[name] = self.tiles[id]
end

return TileSet