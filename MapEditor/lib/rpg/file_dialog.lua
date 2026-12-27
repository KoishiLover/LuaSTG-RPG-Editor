local api = require("api")
local UI = require("lib.rpg.ui")
local MapIO = require("lib.rpg.map_io")
local Dialog = require("lib.rpg.text_dialog")
local utf8 = require("utf8")

-- 与图层、事件弹窗共用输入法、文本选区和按键边沿处理。
local FileDialog = setmetatable({}, {__index = Dialog})
FileDialog.__index = FileDialog

local overlay = api.Color(165, 10, 12, 18)
local panel = api.Color(255, 45, 49, 60)
local field = api.Color(255, 28, 32, 41)
local hot = api.Color(255, 62, 71, 88)
local selected = api.Color(255, 39, 74, 73)
local text = api.Color(255, 224, 230, 240)
local muted = api.Color(255, 161, 174, 195)
local accent = api.Color(255, 131, 218, 196)
local warning = api.Color(255, 255, 160, 145)
local key = api.Keyboard
local titles = {new = "新建地图", load = "打开地图", save_as = "地图另存为", confirm = "有未保存的修改"}
local labels = {new = "创建", load = "打开", save_as = "保存", confirm = "保存并继续"}
local heights = {new = 332, save_as = 238, load = 486, confirm = 210}
local rows = 8

local function contains(self, x, y, w, h)
    local mx, my = self.editor.mouse_x - self.x, self.editor.mouse_y - self.y
    return mx >= x and mx < x+w and my > y and my <= y+h
end

local function shorten(s, n)
    local cut = utf8.offset(s, n+1)
    return cut and cut <= #s and s:sub(1, cut-1) .. "…" or s
end

function FileDialog:focus(index)
    local box = self.fields[index]
    self.index = index
    self:focus_text(box.value, self.x+box.x+10, self.y+box.y)
end

function FileDialog.new(editor, action, pending)
    local self = setmetatable({}, FileDialog)
    self.editor, self.action, self.pending = editor, action, pending
    self.height = heights[action]
    self.x, self.y = editor.width/2-280, (editor.height-self.height)/2
    -- 切换弹窗时，长按回车不能代替下一次确认。
    self.keys = {[key.Enter] = api.GetKeyState(key.Enter), [key.Escape] = api.GetKeyState(key.Escape)}
    if action == "load" then
        self.files = MapIO.list()
        self.index, self.scroll = 1, 0
        for i, name in ipairs(self.files) do
            if name == editor:filename() then self.index = i end
        end
        self.scroll = math.max(0, self.index-rows)
    elseif action == "new" or action == "save_as" then
        local name = ""
        if action == "save_as" and editor.map_path then
            name = shorten(editor:filename():sub(1,-6), 24) .. "_副本"
        end
        self.fields = {{label = "文件名", value = name, x = 24, y = self.height-136, w = 512}}
        if action == "new" then
            self.fields[2] = {label = "宽度（格）", value = "30", x = 24, y = 102, w = 246}
            self.fields[3] = {label = "高度（格）", value = "17", x = 290, y = 102, w = 246}
        end
        self:focus(1)
    end
    return self
end

local function row_y(row)
    return 396 - row*38
end

function FileDialog:update_list(clicked)
    local count = #self.files
    if count == 0 then return end
    local wheel = api.GetMouseWheelDelta()
    if wheel ~= 0 then
        self.scroll = math.max(0, math.min(count-rows, self.scroll + (wheel > 0 and -3 or 3)))
        self.index = math.max(self.scroll+1, math.min(self.index, self.scroll+rows))
    end
    local up, down = self:pressed(key.Up), self:pressed(key.Down)
    if up or down then
        self.index = math.max(1, math.min(count, self.index + (up and -1 or 1)))
        self.scroll = math.max(self.index-rows, math.min(self.scroll, self.index-1))
    elseif clicked then
        for i = 1, math.min(rows, count-self.scroll) do
            if contains(self, 24, row_y(i), 512, 36) then self.index = self.scroll+i end
        end
    end
end

function FileDialog:update(clicked)
    if self:pressed(key.Escape) or (clicked and contains(self, 274, 18, 124, 36)) then
        self:close()
        return
    end
    if self.fields then
        self:edit()
        self.fields[self.index].value = self.selection or self.input:toString()
        if self:pressed(key.Tab) then
            local shift = api.GetKeyState(key.LeftShift) or api.GetKeyState(key.RightShift)
            self:focus((self.index-1 + (shift and -1 or 1)) % #self.fields + 1)
        elseif clicked then
            for i, box in ipairs(self.fields) do
                if contains(self, box.x, box.y, box.w, 40) then self:focus(i) end
            end
        end
    elseif self.files then
        local old = self.index
        self:update_list(clicked)
        if self.index ~= old then self.error = nil end
    elseif clicked and contains(self, 24, 18, 134, 36) then
        self.editor:submit_file(self.pending, "discard")
        return
    end
    if not (self:pressed(key.Enter) or (clicked and contains(self, 412, 18, 124, 36))) then return end
    if self.action == "confirm" then
        self.editor:submit_file(self.pending, "save")
    elseif self.files then
        local name = self.files[self.index]
        if name then self.editor:submit_file({action = "load", name = name}) end
    else
        local boxes = self.fields
        self.editor:submit_file({
            action = self.action, name = boxes[1].value, pending = self.pending,
            width = boxes[2] and boxes[2].value, height = boxes[3] and boxes[3].value,
        })
    end
end

function FileDialog:render_list()
    local x, y, count = self.x, self.y, #self.files
    UI.text("userdata/    " .. count .. " 张地图", x+24, y+402, 512, 30, muted)
    if count == 0 then UI.text("还没有地图，按 Ctrl+N 新建", x+24, y+220, 512, 44, muted, 0x05) end
    for i = 1, math.min(rows, count-self.scroll) do
        local index, top = self.scroll+i, row_y(i)
        local name = self.files[index]
        local hover = contains(self, 24, top, 512, 36)
        local active = index == self.index
        UI.rect(x+24, y+top, 512, 36, active and selected or (hover and hot or field))
        UI.text(shorten(name, 26), x+36, y+top, 416, 36, active and accent or text)
        if name == self.editor:filename() then UI.text("当前", x+458, y+top, 72, 36, accent, 0x05) end
    end
    if count > rows then
        local step = rows*38/count
        UI.rect(x+540, y+396-step*(self.scroll+rows), 3, step*rows, muted)
    end
end

function FileDialog:render()
    local x, y, action = self.x, self.y, self.action
    UI.rect(0, 0, self.editor.width, self.editor.height, overlay)
    UI.rect(x, y, 560, self.height, panel)
    UI.text(titles[action], x+24, y+self.height-54, 512, 44, accent)
    local hint
    if self.fields then
        for i, box in ipairs(self.fields) do
            local active = i == self.index
            local value = box.value
            if active and not self.selection then
                local pos = utf8.offset(value, self.input:getCursorPosition()+1) or #value+1
                value = value:sub(1,pos-1) .. "|" .. value:sub(pos)
            end
            UI.text(box.label, x+box.x, y+box.y+42, box.w, 32, muted)
            UI.rect(x+box.x, y+box.y, box.w, 40, field)
            if active then UI.border(x+box.x, y+box.y, box.w, 40, accent) end
            UI.text(shorten(value, i == 1 and 29 or 12), x+box.x+10, y+box.y, box.w-20, 40,
                active and self.selection and accent or text)
        end
        hint = action == "new" and "每格 32 × 32 像素    Tab 切换输入框    自动添加 .json"
            or "保存到 userdata/，随后编辑新文件"
    elseif self.files then
        self:render_list()
        hint = "用鼠标或上下键选择，回车打开"
    else
        UI.text("要先保存「" .. shorten(self.editor:filename(), 22) .. "」吗？", x+24, y+108, 512, 40, text)
        hint = "放弃后，本次未保存的修改将丢失"
    end
    UI.text(self.error or hint, x+24, y+60, 512, 36, self.error and warning or muted)
    local function button(offset, width, label, color)
        UI.rect(x+offset, y+18, width, 36, contains(self, offset, 18, width, 36) and text or color)
        UI.text(label, x+offset, y+18, width, 36, field, 0x05)
    end
    if action == "confirm" then button(24, 134, "放弃修改", warning) end
    button(274, 124, "取消", muted)
    button(412, 124, labels[action], accent)
end

return FileDialog
