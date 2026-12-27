local api = require("api")
local UI = require("lib.rpg.ui")
local Dialog = require("lib.rpg.text_dialog")
local utf8 = require("utf8")

local BlockDialog = setmetatable({}, {__index = Dialog})
BlockDialog.__index = BlockDialog

local key = api.Keyboard
local overlay = api.Color(165, 10, 12, 18)
local panel = api.Color(255, 45, 49, 60)
local field = api.Color(255, 26, 30, 39)
local grid = api.Color(130, 112, 128, 148)
local text = api.Color(255, 224, 230, 240)
local muted = api.Color(255, 161, 174, 195)
local accent = api.Color(255, 131, 218, 196)
local warning = api.Color(255, 255, 160, 145)
local orange = api.Color(255, 255, 172, 65)
local fill = api.Color(85, 255, 146, 40)
local fields = {"x", "y", "w", "h"}
local labels = {"X 偏移", "Y 偏移", "宽度", "高度"}
local function row(i) return 338 - (i-1)*54 end

-- 预览和画布共用同一套换算，原点在物件左上角，向下为正。
function BlockDialog.draw_box(b, left, top, w, h, thickness)
    local x, y = left+b.x*w, top-(b.y+b.h)*h
    UI.rect(x, y, b.w*w, b.h*h, fill)
    UI.border(x, y, b.w*w, b.h*h, orange, math.min(thickness, b.w*w, b.h*h))
end

function BlockDialog:focus(i)
    self.index = i
    self:focus_text(self.values[i], self.x+516, self.y+row(i))
end

function BlockDialog.new(editor, obj)
    local self = setmetatable({}, BlockDialog)
    self.editor, self.obj = editor, obj
    self.x, self.y = editor.width/2-350, editor.height/2-240
    self.keys = {[key.Enter] = api.GetKeyState(key.Enter)}
    self.size = math.min(320/obj.w, 320/obj.h)
    self.left = self.x + 196 - self.size*obj.w/2
    self.top = self.y + 250 + self.size*obj.h/2
    -- 独立草稿。按确定前不触碰物件、碰撞检测或撤销栈。
    self.block = obj.block or {x=0, y=0, w=obj.w, h=obj.h}
    self.values = {}
    for i, name in ipairs(fields) do self.values[i] = tostring(self.block[name]) end
    self:focus(1)
    return self
end

function BlockDialog:read_fields()
    local b = {}
    for i, name in ipairs(fields) do
        local s = self.values[i]
        local number = s:match("^%d*%.?%d*$") and tonumber(s)
        if not number then return nil, "请输入非负数" end
        b[name] = number
    end
    if b.w <= 0 or b.h <= 0 then return nil, "宽度和高度必须大于 0" end
    if b.x+b.w > self.obj.w or b.y+b.h > self.obj.h then
        return nil, "碰撞框超出物件范围"
    end
    return b
end

local function over(self, x, y, w, h)
    local mx, my = self.editor.mouse_x-self.x, self.editor.mouse_y-self.y
    return mx >= x and mx < x+w and my > y and my <= y+h
end

local function shift()
    return api.GetKeyState(key.LeftShift) or api.GetKeyState(key.RightShift)
end

-- 用两个网格交点框选，允许从任意方向拖动。单击或零宽拖动不修改草稿。
function BlockDialog:drag_box(mx, my)
    local d = self.drag
    local function snap(v, limit)
        return math.max(0, math.min(limit, math.floor(v*d.steps+0.5)/d.steps))
    end
    local x1, y1 = snap(d.x, self.obj.w), snap(d.y, self.obj.h)
    local x2, y2 = snap(mx, self.obj.w), snap(my, self.obj.h)
    if x1 == x2 or y1 == y2 then return end
    self.block = {x=math.min(x1,x2), y=math.min(y1,y2), w=math.abs(x2-x1), h=math.abs(y2-y1)}
    self.problem = nil
    for i, name in ipairs(fields) do self.values[i] = tostring(self.block[name]) end
end

function BlockDialog:update(clicked)
    if self:pressed(key.Escape) or (clicked and over(self, 406, 19, 126, 38)) then
        self:close()
        return
    end
    local mx = (self.editor.mouse_x-self.left)/self.size
    local my = (self.top-self.editor.mouse_y)/self.size
    if clicked and mx >= 0 and mx <= self.obj.w and my >= 0 and my <= self.obj.h then
        self.drag = {x=mx, y=my, steps=shift() and 32 or 8}
    end
    if self.drag then
        self:drag_box(mx, my)
        if not api.GetMouseState(0) then
            self.drag = nil
            self:focus(self.index)
        end
        return
    end
    self:edit()
    self.values[self.index] = self.selection or self.input:toString()
    if self:pressed(key.Tab) then
        self:focus((self.index-1 + (shift() and -1 or 1)) % 4 + 1)
    elseif clicked then
        for i = 1, 4 do
            if over(self, 500, row(i), 176, 40) then self:focus(i) end
        end
    end
    self.block, self.problem = self:read_fields()
    if (self:pressed(key.Enter) or (clicked and over(self, 548, 19, 128, 38))) and self.block then
        self.editor.tools.by_id.move:set_block(self.obj, self.block)
        self:close()
    end
end

function BlockDialog:render_preview()
    local obj, size = self.obj, self.size
    local left, top = self.left, self.top
    UI.rect(self.x+24, self.y+78, 344, 344, field)
    for i, tile in ipairs(obj.tiles) do
        local dx, dy = (i-1)%obj.w, math.floor((i-1)/obj.w)
        tile:draw(left+(dx+0.5)*size, top-(dy+0.5)*size, self.editor.map.timer, 1, 0, size/32)
    end
    local w, h = obj.w*size, obj.h*size
    for i = 1, obj.w-1 do UI.rect(left+i*size, top-h, 1, h, grid) end
    for i = 1, obj.h-1 do UI.rect(left, top-i*size, w, 1, grid) end
    UI.border(left, top-h, w, h, accent)
    if self.block then BlockDialog.draw_box(self.block, left, top, size, size, 2) end
end

function BlockDialog:render()
    local x, y = self.x, self.y
    UI.rect(0, 0, self.editor.width, self.editor.height, overlay)
    UI.rect(x, y, 700, 480, panel)
    UI.text("编辑物件碰撞", x+24, y+426, 220, 44, accent)
    UI.text(self.obj.w.." × "..self.obj.h.." 格", x+240, y+426, 128, 44, muted, 0x06)
    self:render_preview()
    UI.text("拖动框选    按住 Shift 精细调整", x+24, y+20, 350, 38, muted)
    UI.text("以左上角为原点，单位为格", x+406, y+389, 270, 34, muted)
    for i, label in ipairs(labels) do
        local fy = y+row(i)
        local active = self.index == i and not self.drag
        UI.text(label, x+406, fy, 90, 40, text)
        UI.rect(x+500, fy, 176, 40, field)
        local value = self.values[i]
        if active then
            UI.border(x+500, fy, 176, 40, accent)
            if not self.selection then
                local pos = utf8.offset(value, self.input:getCursorPosition()+1) or #value+1
                value = value:sub(1,pos-1) .. "|" .. value:sub(pos)
            end
        end
        local cut = utf8.offset(value, 13)
        if cut and cut <= #value then value = value:sub(1,cut-1) .. "…" end
        UI.text(value, x+512, fy, 156, 40, active and self.selection and accent or text)
    end
    UI.text("X 向右，Y 向下", x+406, y+128, 270, 36, muted)
    UI.text(self.problem or "Tab 切换输入框，回车应用", x+406, y+83, 270, 36, self.problem and warning or muted)
    UI.rect(x+406, y+19, 126, 38, over(self,406,19,126,38) and text or muted)
    UI.text("取消", x+406, y+19, 126, 38, field, 0x05)
    UI.rect(x+548, y+19, 128, 38, self.problem and muted or (over(self,548,19,128,38) and text or accent))
    UI.text("应用", x+548, y+19, 128, 38, field, 0x05)
end

return BlockDialog
