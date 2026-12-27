local json = require("cjson")
local TileMap = require("RPG.TileMap")
local TileSet = require("RPG.TileSet")
local Tile = require("RPG.Tile")
local Kind = require("RPG.Collision").type
local Trigger = require("RPG.EventSystem").trigger

---@class rpg.MapLoader
local MapLoader = {}
MapLoader.__index = MapLoader
MapLoader.max_cells = 1000000

-- 开发时可传入相对于游戏工作目录的文件名，打包时也支持 LuaSTG 资源路径。
local function read_text(path)
    local file = io.open(path, "rb")
    local source
    if file then
        source = file:read("*a")
        file:close()
    else
        source = lstg.LoadTextFile(path)
    end
    assert(source, "无法读取文件 " .. path)
    return source
end

-- 渲染会遍历每一层的全部格子，读写使用同一上限。
function MapLoader.check_size(count, layers)
    assert(type(layers) == "table" and #layers > 0, "地图缺少图层")
    assert(count * #layers <= MapLoader.max_cells, "地图总格数超过限制")
end

local function finite(n)
    return type(n) == "number" and math.abs(n) < math.huge
end

local function positive_int(n)
    return finite(n) and n > 0 and n % 1 == 0
end

local function restore_collision(map, cells, version)
    local count = map.columns * map.rows
    assert(type(cells) == "table" and #cells == count, "碰撞格子数量不符")
    for index = 1, count do
        local kind = cells[index]
        if kind == Kind.BLOCK then
            map.collision.data[index] = Kind.BLOCK
        elseif version == 2 and kind == 3 then
            -- 旧版 SPECIAL 表示可通行的进入事件。
            local x = (index - 1) % map.columns
            local y = math.floor((index - 1) / map.columns)
            map.events:set_event(x, y, {trigger = Trigger.ENTER})
        elseif kind ~= Kind.NORMAL then
            error("无效的碰撞类型，索引 " .. index)
        end
    end
end

local function restore_events(map, events)
    assert(type(events) == "table" and #events <= map.columns * map.rows, "地图事件列表无效")
    for i, event in pairs(events) do
        assert(positive_int(i) and i <= #events and type(event) == "table", "地图事件格式无效")
        local x, y = event.x, event.y
        assert(finite(x) and finite(y) and map.collision:in_bounds(x, y), "事件坐标无效")
        assert(not map.events:get_event(x, y), "同一格子存在重复事件")
        map.events:set_event(x, y, event)
    end
end

-- 同一张地图中，图块层和物件层共用图块缓存。
local function tile_reader(resolve_tile, version)
    local tiles = {}
    return function(key)
        assert(type(key) == "string", "图块数据无效")
        if not tiles[key] then
            local set, id = key:match("^(.+):(%d+)$")
            local turns
            if not set and version >= 5 then
                set, id, turns = key:match("^(.+):(%d+)@([123])$")
            end
            assert(set, "图块编号格式错误")
            tiles[key] = assert(resolve_tile(set, tonumber(id), tonumber(turns) or 0), "图块不存在")
        end
        return tiles[key]
    end
end

local function restore_objects(layer, objects, read_tile)
    assert(type(objects) == "table" and #objects <= MapLoader.max_cells, "物件列表无效")
    for i in pairs(objects) do
        assert(positive_int(i) and i <= #objects, "物件序号无效")
    end
    -- 数组顺序决定同一行的遮挡关系。
    for i = 1, #objects do
        local data = objects[i]
        assert(type(data) == "table" and positive_int(data.w) and positive_int(data.h)
            and layer:fits(data, data.x, data.y), "物件范围无效，序号 " .. i)
        local count = data.w * data.h
        assert(layer.cell_count + count <= MapLoader.max_cells, "物件总格数超过限制")
        assert(type(data.tiles) == "table" and #data.tiles == count, "物件图块数量不符")
        local tiles = {}
        for j = 1, count do tiles[j] = read_tile(data.tiles[j]) end
        layer:add({
            x = data.x, y = data.y, w = data.w, h = data.h,
            name = data.name, block = data.block, tiles = tiles,
        })
    end
end

-- 编辑器和游戏共用解码。v1 没有碰撞数据，沿用新地图默认的普通通行。
---@param source string
---@param resolve_tile fun(set_id: string, id: integer, turns: integer): rpg.Tile
---@param on_event? fun(character: rpg.Character, x: integer, y: integer, event: rpg.MapEvent)
---@return rpg.TileMap map
---@return rpg.TileLayer selected
function MapLoader.decode(source, resolve_tile, on_event)
    local ok, data = pcall(json.decode, source)
    assert(ok and type(data) == "table", "地图 JSON 格式错误")
    assert(positive_int(data.version) and data.version <= 5, "不支持的地图版本")
    assert(positive_int(data.columns) and positive_int(data.rows)
        and positive_int(data.tile_width) and positive_int(data.tile_height)
        and finite(data.ox) and finite(data.oy), "地图尺寸或原点无效")
    local count = data.columns * data.rows
    MapLoader.check_size(count, data.layers)

    -- 始终在新地图上还原，失败时编辑器仍持有原来的地图。
    local map = TileMap.new(data.columns, data.rows, data.tile_width, data.tile_height, data.ox, data.oy)
    map.events.on_event = on_event
    if data.version >= 2 then restore_collision(map, data.collision, data.version) end
    if data.version >= 3 then restore_events(map, data.events) end
    local read_tile = tile_reader(resolve_tile, data.version)
    if data.version >= 4 then restore_objects(map.objects, data.objects, read_tile) end
    for _, layer in ipairs(data.layers) do
        assert(type(layer) == "table" and type(layer.name) == "string" and layer.name ~= ""
            and not map.layers[layer.name] and finite(layer.z)
            and type(layer.visible) == "boolean", "图层信息无效或重名")
        assert(type(layer.cells) == "table" and #layer.cells == count, "图层格子数量不符")
        local target = map:create_layer(layer.name, layer.z)
        target.visible = layer.visible
        for index, key in ipairs(layer.cells) do
            if key ~= 0 then target.data[index] = read_tile(key) end
        end
    end
    local selected = assert(map:get_layer(data.selected_layer), "找不到选中的图层")
    return map, selected
end

---同一资源池内复用一个加载器。资源池销毁后需重新创建。
---@param prefix string|nil 纹理名称前缀，默认 "map."
---@return rpg.MapLoader
function MapLoader.new(prefix)
    return setmetatable({prefix = prefix or "map.", entries = {}, sets = {}, tiles = {}}, MapLoader)
end

-- 只登记图集，地图实际用到某个图块时才加载纹理。
---@param path string 图集配置 JSON 路径
function MapLoader:load_tilesets(path)
    local config = json.decode(read_text(path))
    assert(type(config) == "table" and type(config.base_path) == "string"
        and type(config.tilesets) == "table", "无效图集配置 " .. path)
    local entries = {}
    for _, entry in ipairs(config.tilesets) do
        assert(type(entry.id) == "string" and entry.id ~= "" and type(entry.image) == "string"
            and positive_int(entry.tile_width) and positive_int(entry.tile_height)
            and positive_int(entry.columns) and positive_int(entry.rows)
            and entry.tile_count == entry.columns * entry.rows, "无效图集信息 " .. path)
        assert(not entries[entry.id] and not self.entries[entry.id], "重复的图集 " .. entry.id)
        entry.path = config.base_path .. entry.image
        entries[entry.id] = entry
    end
    for id, entry in pairs(entries) do self.entries[id] = entry end
end

---@param set_id string
---@param id integer
---@param turns? integer
---@return rpg.Tile
function MapLoader:get_tile(set_id, id, turns)
    local entry = assert(self.entries[set_id], "未知图集 " .. set_id)
    local key = Tile.key(set_id, id, turns)
    assert(id >= 0 and id < entry.tile_count and id % 1 == 0, "图块编号越界 " .. key)
    if self.tiles[key] then return self.tiles[key] end
    local set = self.sets[set_id]
    if not set then
        local name = self.prefix .. set_id
        LoadTexture(name, entry.path, false)
        SetTextureSamplerState(name, "point+clamp")
        set = TileSet.new(name, name, entry.tile_width, entry.tile_height)
        assert(set.columns == entry.columns and set.rows == entry.rows, "图集尺寸不符 " .. set_id)
        self.sets[set_id] = set
    end
    local tile = Tile.from_tileset(set, id, entry, turns)
    self.tiles[key] = tile
    return tile
end

---返回独立地图，共享本加载器已缓存的图块。
---@param path string 编辑器保存的 v1 至 v5 地图 JSON 路径
---@param on_event? fun(character: rpg.Character, x: integer, y: integer, event: rpg.MapEvent) 未单独注册的事件回调
---@return rpg.TileMap
function MapLoader:load_map(path, on_event)
    local map = MapLoader.decode(read_text(path), function(set_id, id, turns)
        return self:get_tile(set_id, id, turns)
    end, on_event)
    return map
end

return MapLoader
