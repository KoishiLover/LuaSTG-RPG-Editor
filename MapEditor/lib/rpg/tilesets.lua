local api = require("api")
local RPG = require("RPG")
local Stamp = require("lib.rpg.stamp")
local json = require("cjson")

local Tilesets = {}

-- 组合图块以图集左上角为 (0, 0)。点中矩形内的任一格都能找到同一个组合。
local function index_stamps(entry, areas)
    local lookup = entry.stamp_by_id
    for _, area in ipairs(areas) do
        assert(type(area.name) == "string" and area.name ~= "", entry.id .. " 组合图块缺少名称")
        for _, key in ipairs({"x", "y", "w", "h"}) do
            local n = area[key]
            assert(type(n) == "number" and n % 1 == 0, area.name .. " 无效字段 " .. key)
        end
        assert(area.x >= 0 and area.y >= 0 and area.w > 0 and area.h > 0
            and area.x + area.w <= entry.columns and area.y + area.h <= entry.rows,
            area.name .. " 组合图块范围无效")
        RPG.ObjectLayer.check_block(area.block, area.w, area.h)
        for row = area.y, area.y + area.h - 1 do
            for col = area.x, area.x + area.w - 1 do
                local id = row * entry.columns + col
                assert(not lookup[id], area.name .. " 与其他组合图块重叠，ID " .. id)
                lookup[id] = area
            end
        end
    end
end

-- 正面和侧面可以来自不同图集。按屏幕顺时针顺序登记每个朝向的左上格。
local directions = {"down", "left", "up", "right"}
local function index_facings(config, catalog, group)
    local views = {}
    for i, direction in ipairs(directions) do
        local key = group[direction]
        assert(type(key) == "string", "缺少物件朝向 " .. direction)
        local set_id, id = key:match("^(.+):(%d+)$")
        local entry = assert(config.by_id[set_id], "无效的朝向图块 " .. key)
        id = tonumber(id)
        local side = direction == "left" or direction == "right"
        local width = (side and group.side_width) or group.w or 1
        local area = {
            name = group.name, set_id = set_id, catalog = catalog.id, facing = i, views = views,
            x = id % entry.columns, y = math.floor(id / entry.columns),
            w = width, h = group.h or 1,
            block = Stamp.resize_block(group.block, group.w or 1, width),
        }
        views[i] = area
        index_stamps(entry, {area})
    end
    catalog.facing_rows = catalog.facing_rows or {}
    table.insert(catalog.facing_rows, views)
end

-- JSON 对象的键是字符串。转换后可直接用图块 ID 查询四个角。
local function read_corners(entry)
    local corners = {}
    for key, values in pairs(entry.terrain_corners) do
        local id = tonumber(key)
        assert(id and id % 1 == 0 and id >= 0 and id < entry.tile_count
            and #values == 4, entry.id .. " 地形标记无效 " .. key)
        corners[id] = values
    end
    return corners
end

---@param path string
---@return table<string, rpg.TileSet> sets
---@return table config
function Tilesets.load(path)
    local source = assert(api.LoadTextFile(path), "无法读取图集配置 " .. path)
    local ok, config = pcall(json.decode, source)
    assert(ok, path .. " 解析错误 " .. tostring(config))
    assert(type(config) == "table" and type(config.tilesets) == "table"
        and type(config.base_path) == "string", path .. " 缺少 tilesets 或 base_path")

    -- 保留原数组供 Palette 按顺序列出图集，同时提供按名称查询的索引。
    config.by_id = {}
    for i, entry in ipairs(config.tilesets) do
        local id = entry.id
        assert(type(id) == "string" and id ~= "", "缺少图集 ID，序号 " .. i)
        assert(not config.by_id[id], "重复的图集 ID " .. id)
        for _, key in ipairs({"tile_width", "tile_height", "columns", "rows", "tile_count"}) do
            local n = entry[key]
            assert(type(n) == "number" and n > 0 and n % 1 == 0, id .. " 无效字段 " .. key)
        end
        assert(entry.columns * entry.rows == entry.tile_count, id .. " 图块总数不匹配")
        entry.stamp_by_id = {}
        index_stamps(entry, entry.stamps or {})
        assert(type(entry.image) == "string" and api.FileExist(config.base_path .. entry.image),
            id .. " 找不到图集图片 " .. tostring(entry.image))
        if entry.terrain_corners then
            entry.terrain_corners = read_corners(entry)
        end
        config.by_id[id] = entry
    end
    assert(config.by_id[config.default], "找不到默认图集 " .. tostring(config.default))
    for _, entry in ipairs(config.tilesets) do
        for _, group in ipairs(entry.facings or {}) do index_facings(config, entry, group) end
    end

    local sets = {}
    for _, entry in ipairs(config.tilesets) do
        -- 同名的整图供 Palette 预览，单格图片由 TileSet:LoadTile 按需创建。
        local name = "palette." .. entry.id
        api.LoadImageFromFile(name, config.base_path .. entry.image, false)
        api.SetTextureSamplerState(name, "point+clamp")
        local set = RPG.TileSet.new(name, name, entry.tile_width, entry.tile_height)
        assert(set.columns == entry.columns and set.rows == entry.rows,
            entry.image .. " 图片尺寸与图集配置不符")
        sets[entry.id] = set
    end
    return sets, config
end

return Tilesets
