local TaskManager = require('TaskManager')

---@class rpg.Character
local Character = {}

Character.__index = Character 

---创建一个rpg角色
---@param name string 角色名称
---@param tex string 角色行走图纹理
---@param columns int 行走图行数
---@param rows int 行走图列数
---@param x number|nil 初始坐标
---@param y number|nil 初始坐标
---@param collision rpg.Collision|nil 碰撞系统
---@param sv number|nil 走路速度
---@param hv number|nil 奔跑速度
function Character.new(name,tex,columns,rows,x,y,collision,sv,hv)
    local self = setmetatable({},Character) 
    self.name = name
    self.texture = tex
    self.columns = columns 
    self.rows = rows 
    self.imgs = {}
    self.x = x 
    self.y = y
    -- 脚底中心仍用于渲染排序和跨格事件。移动和面朝交互共用这两个半尺寸（像素）。
    self.half_width = 8
    self.half_height = 4
    self.sv = sv or 1 
    self.hv = hv or 2
    self.moving = false 
    local prefix = "char."..name 
    local tw,th = GetTextureSize(tex)
    local w,h = tw/columns , th/rows
    LoadImageGroup(prefix,tex,0,0,w,h,columns,rows)
    for i = 1 , columns * rows do 
        self.imgs[i] = prefix..i
        SetImageCenter(self.imgs[i],w/2,h)
    end
    self.orientations = { ["front"] = 1,["left"] = 2,["right"] =3,["back"] =4}
    self.orient = "front"
    self.idle_frame = 2
    self.frames_order = {1,2,3,2} 
    self.ani_timer = 0
    self.timer = 0
    self.interval = 8
    self.color = {255,255,255,255}
    self.blend = ""
    self.scale = 1 
    self.rot = 0
    self.collision = collision
    self.map = nil
    self.action_down = false
    self.tasks = TaskManager.create()
    return self 
end
---设置每一行的朝向
---@param front int 
---@param left int 
---@param right int 
---@param back int 
function Character:set_orientations(front,left,right,back)
    self.orientations["front"] =front
    self.orientations["left"] = left 
    self.orientations["right"] = right 
    self.orientations["back"] = back  
end

function Character:update()

    self.tasks:resume()

    self:move()

    -- 使用游戏的确认键（默认 Z），长按只触发一次。静止和被阻挡时也可交互。
    local down = KeyIsDown("shoot")
    local pressed = down and not self.action_down
    self.action_down = down
    if pressed and self.map then
        self.map.events:interact(self)
    end

    if self.moving then 
        self.ani_timer = self.ani_timer + 1
    else
        self.ani_timer = 0
    end

    self.timer = self.timer + 1 

end

function Character:move()
    local v = self.sv 
    if KeyIsDown('slow') then 
        v = self.hv 
    end
    local x ,y = 0, 0 
    if KeyIsDown('left') then x = x-1 end 
    if KeyIsDown('right') then x = x+1 end 
    if KeyIsDown('up') then y = y+1 end 
    if KeyIsDown('down') then y = y-1 end

    if x == 0 and y == 0 then
        self.moving = false  
        return 
    end

    local orient = self.orient
    local keep = (x < 0 and orient == "left") or 
                 (x > 0 and orient == "right") or 
                 (y < 0 and orient == "front") or 
                 (y > 0 and orient == "back")

    if not keep then 
        if x > 0 then 
            self.orient = "right"
        elseif x < 0 then 
            self.orient = "left"
        elseif y < 0 then 
            self.orient = "front"
        elseif y > 0 then 
            self.orient = "back"
        end
    end 

    local scale =v / sqrt(x*x+y*y)
    local dx = x * scale 
    local dy = y * scale 

    local collision = self.collision
    local old_x ,old_y = self.x ,self.y 

    if dx ~= 0 and (not collision or collision:can_move(old_x + dx, old_y, self.half_width, self.half_height)) then
        self.x = self.x + dx 
    end

    if dy ~= 0 and (not collision or collision:can_move(self.x, old_y + dy, self.half_width, self.half_height)) then
        self.y = self.y + dy 
    end

    self.moving = old_x ~= self.x or old_y ~= self.y 

    if self.map and self.moving then
        self.map.events:on_enter(self,old_x,old_y)
    end 

end

function Character:get_frame()
    local row = self.orientations[self.orient] 
    local column = self.idle_frame 
    if self.moving then 
        local index = math.floor((self.ani_timer-1) / self.interval) 
        local order = self.frames_order 
        column = order[index % #order + 1]
    end

    return (row - 1) * self.columns + column 
end 

function Character:set_order(order)
    self.frames_order = order 
end 

function Character:set_color(blend,a,r,g,b)
    self.blend = blend 
    self.color = {a,r,g,b}
end

function Character:render(alpha) 
    local img = self.imgs[self:get_frame()] 
    local a,r,g,b = unpack(self.color)
    SetImageState(img,self.blend,Color(a*alpha,r,g,b)) 
    Render(img,self.x,self.y,self.rot,self.scale)
end 

return Character
