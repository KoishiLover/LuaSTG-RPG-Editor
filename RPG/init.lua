---@desc 适用于LuaSTG Sub的RPG库(雾)
---@author AshiyaYuki (Ashiya雪)
---@date 2026.12.25 

---@class rpg
local rpg = {}

rpg.Tile = require("RPG.Tile")
rpg.TileSet = require("RPG.TileSet")
rpg.TileLayer = require("RPG.TileLayer")
rpg.ObjectLayer = require("RPG.ObjectLayer")
rpg.Character = require("RPG.Character")
rpg.Collision = require("RPG.Collision")
rpg.EventSystem = require("RPG.EventSystem")
rpg.TileMap = require("RPG.TileMap")
rpg.MapLoader = require("RPG.MapLoader")

return rpg
