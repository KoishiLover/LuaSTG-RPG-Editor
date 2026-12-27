local Collision = require("RPG.Collision")
local EventSystem = require("RPG.EventSystem")
local TileLayer = require("RPG.TileLayer")
local ObjectLayer = require("RPG.ObjectLayer")

---@class rpg.TileMap
local TileMap = {}
TileMap.__index = TileMap 

---创建一张地图;
---一张地图是一个由宽为w，高为h的格子组成的columns x rows 二维平面 
---@param columns int 地图行数
---@param rows int 地图列数
---@param w number 每一格的宽度
---@param h number 每一格的高度
---@param ox number 地图的初始坐标
---@param oy number 地图的初始坐标
---@return rpg.TileMap
function TileMap.new(columns, rows, w, h, ox, oy)
    local self = setmetatable({},TileMap)  
    self.columns = columns 
    self.rows = rows
    self.w = w 
    self.h = h 
    self.ox = ox 
    self.oy = oy
    self.layers = {}
    self.render_list = {}
    self.characters = {}
    self.objects = ObjectLayer.new(columns, rows, w, h)
    self.collision = Collision.new(columns,rows,w,h,ox,oy)
    self.collision.objects = self.objects
    self.events = EventSystem.new(self.collision)
    self.character_z = 50
    self.timer = 0
    self.alpha = 1
    return self 
end
---为地图创建一个地图层级
---@param name string 层级名称
---@param z number 渲染优先级
function TileMap:create_layer(name,z)
    assert(not self.layers[name],"层级:"..name,"已经存在")
    local layer = TileLayer.new(self.columns,self.rows,self.w,self.h) 
    layer.name = name 
    layer.z = z 
    self.layers[name] = layer  
    -- 相同 z 按创建顺序绘制，读取 JSON 时保留图层数组中已有的顺序。
    local list = self.render_list
    local index = #list + 1
    while index > 1 and list[index - 1].z > z do
        index = index - 1
    end
    table.insert(list, index, layer)
    return layer 
end

---获取一个地图层级
function TileMap:get_layer(name)
    return self.layers[name]
end

---移除一个层级
function TileMap:remove_layer(name)
    local layer = self.layers[name] 
    
    if not layer then 
        return false 
    end 

    for i, item in ipairs(self.render_list) do 
        if item == layer then 
            table.remove(self.render_list, i) 
            self.layers[name] = nil 
            return true 
        end 
    end
    return false 
end

function TileMap:add_character(character)
    if character.map then 
        return 
    end 
    character.map = self 
    character.collision = self.collision 
    table.insert(self.characters , character) 
end

function TileMap:remove_character(name)
    for i,character in ipairs(self.characters) do
        if character.name == name then 
            table.remove(self.characters,i)  
            character.map = nil 
            character.collision = nil
            return 
        end 
    end
end

function TileMap:update()
    self.timer = self.timer + 1 
    
    for _,character in ipairs(self.characters) do
        if character.update then 
            character:update()
        end 
    end
    table.sort(self.characters,function(a,b)return a.y > b.y end)
end

function TileMap:render()
    local list = self.render_list 
    local i =  1
    while list[i] and list[i].z <= self.character_z do 
        list[i]:render(self.ox,self.oy,self.timer,self.alpha)
        i = i + 1 
    end

    self.objects:render(self.ox, self.oy, self.timer, self.alpha, self.characters)

    while list[i] do 
        list[i]:render(self.ox,self.oy,self.timer,self.alpha)
        i = i + 1 
    end
end

return TileMap 
