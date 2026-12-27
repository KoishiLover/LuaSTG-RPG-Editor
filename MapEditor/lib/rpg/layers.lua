local MapIO = require("lib.rpg.map_io")
local utf8 = require("utf8")

local Layers = {}

function Layers.index(editor)
    for i, layer in ipairs(editor.map.render_list) do
        if layer == editor.selected_layer then return i end
    end
end

-- 物件和角色共用绘制位置。面板将它们显示成一行，地图仍只保存图块层的 z。
function Layers.object_index(editor)
    local map = editor.map
    for i, layer in ipairs(map.render_list) do
        if layer.z > map.character_z then return i end
    end
    return #map.render_list + 1
end

-- 只记录图层引用、名称和顺序。格子仍由画笔历史管理，删除后也能找回原对象。
local function snapshot(editor)
    local state = {selected = editor.selected_layer}
    for i, layer in ipairs(editor.map.render_list) do
        state[i] = {layer = layer, name = layer.name, z = layer.z}
    end
    return state
end

local function restore(entry, field)
    local state = entry[field]
    local map = entry.editor.map
    map.layers, map.render_list = {}, {}
    for i, item in ipairs(state) do
        local layer = item.layer
        layer.name, layer.z = item.name, item.z
        map.layers[item.name] = layer
        map.render_list[i] = layer
    end
    entry.editor.selected_layer = state.selected
end

local function record(editor, before)
    editor.history:push({
        editor = editor, before = before, after = snapshot(editor), apply = restore,
    })
    return true
end

function Layers.add(editor, name, z)
    local map = editor.map
    local list = map.render_list
    if (#list + 1) * map.columns * map.rows > MapIO.max_cells then
        return false, "添加后将超过地图格数上限"
    end
    local prefix = name or "图层"
    local n = 1
    if not name or map.layers[name] then
        while map.layers[prefix .. " " .. n] do n = n + 1 end
        name = prefix .. " " .. n
    end
    local before = snapshot(editor)
    editor.selected_layer = map:create_layer(name, z or list[#list].z + 10)
    return record(editor, before)
end

function Layers.remove(editor)
    local list = editor.map.render_list
    if #list <= 1 then return false, "至少保留一个图层" end
    local before = snapshot(editor)
    local index = Layers.index(editor)
    editor.map:remove_layer(editor.selected_layer.name)
    editor.selected_layer = list[index - 1] or list[1]
    return record(editor, before)
end

function Layers.rename(editor, name)
    name = name:match("^%s*(.-)%s*$")
    local layer = editor.selected_layer
    if name == layer.name then return true end
    if name == "" or name:find("%c") then return false, "请输入有效的图层名称" end
    if utf8.len(name) > 20 then return false, "名称最多 20 个字符" end
    local layers = editor.map.layers
    if layers[name] then return false, "已存在同名图层" end
    local before = snapshot(editor)
    layers[layer.name] = nil
    layer.name = name
    layers[name] = layer
    return record(editor, before)
end

-- 跨过物件时只调整当前层的 z。与物件同 z 的图块在物件下方绘制。
function Layers.move(editor, step)
    local list = editor.map.render_list
    local i = Layers.index(editor)
    local j = i + step
    local objects = Layers.object_index(editor)
    local cross_up = step == 1 and j == objects
    local cross_down = step == -1 and i == objects
    if not (cross_up or cross_down or list[j]) then return false end
    local before = snapshot(editor)
    local z = editor.map.character_z
    if cross_up then
        list[i].z = math.min(z + 10, list[j] and list[j].z or math.huge)
    elseif cross_down then
        list[i].z = math.min(z, list[j] and list[j].z + 10 or z - 10)
    else
        list[i], list[j] = list[j], list[i]
        list[i].z, list[j].z = list[j].z, list[i].z
    end
    return record(editor, before)
end

return Layers
