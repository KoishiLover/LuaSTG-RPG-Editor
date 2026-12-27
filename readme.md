# LuaSTG-RPG-Editor

基于 LuaSTG Sub 的图块地图编辑器和 Lua RPG 库。用编辑器绘制地图、摆放物件、标记碰撞和事件，再用 RPG 库在游戏里加载同一份 JSON，控制角色并执行事件回调。

示例使用 [ぴぽや (Pipoya)](https://pipoya.net/) 的地图图块和角色部件。仓库不含 PIPOYA 图集和示例角色行走图。首次启动前请先准备运行组件和地图图集，使用素材时请阅读 [素材来源与版权声明](COPYRIGHT)。

[下载和安装素材](#下载和安装素材) · [开始绘图](#开始绘图) · [常用快捷键](#常用快捷键) · [设置碰撞和事件](#设置碰撞和事件) · [接入 LuaSTG](#接入-luastg) · [常见问题](#常见问题)

![编辑器打开 forest.json，左侧是图集，中间是地图，右侧是图层，底部显示坐标](docs/editor.jpg)

## 下载和安装素材

### Windows 运行组件

仓库不附带引擎和 DLL。已有 LuaSTG Sub 的用户可从引擎目录复制以下三个文件，放到项目根目录，与 `run.cmd` 并列。

- `LuaSTGSub.exe`
- `d3dcompiler_47.dll`
- `xaudio2_9redist.dll`

开发环境使用 LuaSTG Sub 0.21.103.0。没有本地引擎时可从 [LuaSTG Sub 官方发布页](https://github.com/Legacy-LuaSTG-Engine/LuaSTG-Sub/releases/tag/v0.21.105) 获取相近版本 0.21.105，解压后复制上述文件。该版本尚未在本项目中验证。

### 地图图集（编辑器必需）

1. 从 [FREE RPG Tileset 32x32](https://pipoya.itch.io/pipoya-rpg-tileset-32x32) 下载 `Pipoya RPG Tileset 32x32.zip`。
2. 解压后找到包含 `SampleMap` 的文件夹，将它命名为 `Pipoya RPG Tileset 32x32`，放入项目根目录下的 `resources/RPG/`。保留原有的 `tilesets.json` 和其他图片。
3. 对照下方路径检查 [图集配置](resources/RPG/tilesets.json) 需要的 8 张图片。注意解压时不要多套一层同名目录，也不要去掉文件名里的方括号。

```text
resources/RPG/Pipoya RPG Tileset 32x32/SampleMap/
├── [Base]BaseChip_pipo.png
├── [A]Grass_pipo.png
├── [A]Dirt_pipo.png
├── [A]Flower_pipo.png
├── [A]Wall-Up_pipo.png
├── [A]Water_pipo.png
├── [A]WaterFall_pipo.png
└── LightShadow_pipo.png
```

双击 [run.cmd](run.cmd)，打开 `forest.json`。如果左侧能预览图集，画布上能看到草地、树木和池塘，就可以开始绘图了。

### 角色行走图（仅运行下方 LuaSTG 示例时需要）

可以使用自己的行走图，也可以从 [PIPOYA FREE RPG Character Sprites 32x32](https://pipoya.itch.io/pipoya-free-rpg-character-sprites-32x32) 下载带角色部件的 CharaMEL，搭配角色后导出 PNG。截图中爱丽丝的裙子和蝴蝶结为定制部件，官方下载包不含这张成图。

按示例准备一张 **96 × 128 像素**的透明 PNG，每帧 32 × 32 像素，横向 3 帧，从上到下 4 行依次为向下、向左、向右、向上。新建 `resources/RPG/Character/` 目录，将图片保存为 `Alice_walk.png`，再按[接入步骤](#接入-luastg)复制资源。

## 开始绘图

Windows 下双击根目录的 [run.cmd](run.cmd)。它会切换到 `MapEditor/`，用根目录中的 `LuaSTGSub.exe` 启动编辑器。保留引擎旁边的 DLL 和项目目录结构。

### 先在示例地图上试一遍

1. 按 **Ctrl+O**，选择 [forest.json](MapEditor/userdata/forest.json)，按回车打开。按 **Ctrl+Shift+S** 另存为 `forest_test`，避免改动示例。
2. 在右侧选择「装饰」层。从左侧下拉菜单切换图集，选一朵花，按 **B** 在草地上点几下。右键擦除，**Ctrl+Z** 撤销。
3. 在「基础图块」里选一棵完整的树，按 **O** 放在空地。按 **M** 选中它，拖动整棵树，按 **F2** 给树干画一个小碰撞框。
4. 按 **V** 选择「面朝目标按 Z」，点击「事件 ID」输入 `Tree`，确认后左键涂在树干所在格。再按 **V** 返回绘图。
5. 按 **Ctrl+S**。地图保存在 `MapEditor/userdata/forest_test.json`。角色走到树前按键后的行为由游戏脚本注册，见下方接入示例。

从空白地图开始时按 **Ctrl+N**，输入文件名、列数和行数，按 **Tab** 切换输入框。每格为 **32 × 32 像素**，扩展名 `.json` 会自动补上。

### 图块、物件和图层

- **地面和装饰**适合用图块。按住左键在图集里拖动框选，再按 **B** 把选区铺到当前图层。要从预设组合中只取一格，按住 **Alt** 点击那一格。
- **树、桌椅和宝箱**适合用物件。同一格可以叠放多个物件。按 **M** 后用 **Alt+左键** 轮选下方的物件。物件与角色按脚底位置排序，给树干设置碰撞后，角色可走到树冠后面。
- **池塘**可以按 **A** 选择水面样式。先选地面层，再点「新建水面层」，拖动绘制水域，同层同样式的岸线会自动连接。按住 **Shift** 拖动绘制矩形池塘。水面动画和通行限制分别配置。
- **光照和前景**可放在物件层上方。右侧面板支持添加、删除、重命名和上下移动图层。默认物件层位于 `z = 50`，图块层的 `z ≤ 50` 时先绘制，`z > 50` 时盖在角色和物件上方。

## 常用快捷键

| 操作 | 按键 |
| --- | --- |
| 平移、缩放画布 | 中键拖动、滚轮缩放，缩放以鼠标位置为中心 |
| 浏览左侧图集 | 滚轮上下滚动，Shift+滚轮横向滚动 |
| 画笔、橡皮擦 | B、E |
| 矩形、油漆桶 | R、G，使用单格图块。油漆桶填充上下左右连通的相同图块 |
| 吸管 | I 后左键取样，按住 Alt 可跳过物件 |
| 放置物件、选择和移动物件 | O、M |
| 编辑选中物件的碰撞、删除物件 | M 模式下按 F2、Delete |
| 左转、右转 | Q、W。有方向素材的物件会切换朝向，其他选区按 90° 旋转 |
| 自动水面 | A，左键绘制，右键擦除 |
| 碰撞模式、事件模式 | C、V，再按当前模式键返回图块模式 |
| 新建、打开、保存、另存为 | Ctrl+N、Ctrl+O、Ctrl+S、Ctrl+Shift+S |
| 撤销、重做 | Ctrl+Z、Ctrl+Y 或 Ctrl+Shift+Z |
| 重命名图层 | 选中图块层后按 F2 |
| 关闭对话框、退出编辑器 | Esc |

保存会更新当前文件，上一版保存在同目录的 `.json.bak` 中。要恢复备份，可将它复制为新名称并以 `.json` 结尾。直接关闭窗口且仍有未保存修改时，编辑器会尝试写出 `恢复-日期-时间.json`。

## 设置碰撞和事件

**格子碰撞**和**物件碰撞**会同时生效。

- 按 **C**，选「禁止通行」后在墙壁或水域上涂抹。右键恢复格子的普通通行。
- 按 **M** 选中物件，右侧可选「整件」「底行」「关闭」。按 **F2** 可拖出自定义矩形，按住 **Shift** 细调，回车应用。矩形的 X、Y 从物件左上角起算，宽高和偏移都以格为单位。
- 角色默认使用以脚底为中心的 16 × 8 像素碰撞框。可通过 `player.half_width`、`player.half_height` 调整两个半尺寸。

按 **V** 选择触发方式，先填事件 ID，再在地图上绘制。每格保存一个事件，多个格子可以共用同一个 ID。右键只擦除事件，保留碰撞。

| 触发方式 | 游戏中的判定 | 适合放置的位置 |
| --- | --- | --- |
| 进入格子 `ENTER` | 脚底中心跨入该格时触发一次 | 可走进的门口、陷阱、传送点 |
| 面朝目标按 Z `ACTION` | 按下 `shoot` 时检查前方一格。脚底框横跨多个格子时优先正对的目标，长按不会重复触发 | 可以被阻挡的树干、床、宝箱 |

### 坐标怎么填

底栏「地图坐标」可直接用作角色的 `x, y`，拖动和缩放画布后也适用。「格子」显示从 **0** 开始的列号和行号，向右列号增加，向下行号增加。地图世界坐标的 Y 轴向上。

以截图中的格子 `(12, 11)` 为例，地图左上角是 `(0, 544)`，格子中心是 `(400, 176)`。任意地图都可以按下面的公式换算。

```lua
local x = map.ox + (col + 0.5) * map.w
local y = map.oy - (row + 0.5) * map.h
local col2, row2 = map.collision:get_cell(x, y)
```

## 接入 LuaSTG

下面的示例面向已加载基础脚本和 THlib 的 **LuaSTG Sub** 工程。它从家里的床旁开始，能按 Z 测试床事件、走出房门进入森林，再从森林顶部的小路回家。

### 1. 复制库、素材和地图

请先[安装地图图集并准备角色行走图](#下载和安装素材)。以下目录以游戏工作目录 `game/` 为基准。示例使用已有的 `packages/thlib-scripts/` 脚本目录和 `packages/thlib-resources/` 资源目录。

| 从本项目复制 | 放到目标工程 |
| --- | --- |
| [RPG/](RPG/) 整个目录 | `game/packages/thlib-scripts/RPG/` |
| [TaskManager.lua](TaskManager.lua) | `game/packages/thlib-scripts/TaskManager.lua` |
| [resources/RPG/](resources/RPG/) 整个目录 | `game/packages/thlib-resources/RPG/` |
| [home.json](MapEditor/userdata/home.json) 和 [forest.json](MapEditor/userdata/forest.json) | `game/packages/thlib-resources/maps/` |

脚本目录和资源目录都要在游戏可访问的路径下。检查游戏 `config.json` 的 `file_system.resources` 是否已挂载 `packages/thlib-resources/`。按上表放置后，资源路径写成 `RPG/tilesets.json` 和 `maps/home.json`，无需在路径前加磁盘目录。

游戏端无需复制编辑器界面。`RPG.Character` 依赖独立的 `TaskManager.lua`，`RPG.MapLoader` 使用 `cjson`。如果你的工程直接使用裸引擎，还需要提供纹理加载、分图、渲染和按键等全局接口，具体列表见 [api.installRPG()](MapEditor/api/init.lua)。下例的 `stage`、`SetViewMode` 和 `RenderClearViewMode` 由游戏基础脚本提供。

### 2. 新建地图场景

把以下代码保存为 `game/packages/thlib-scripts/rpg_demo.lua`。地图回调只记录切换请求，在当前帧地图更新结束后再转移角色，避免在遍历角色列表时修改列表。

```lua
local RPG = require("RPG")
local demo = stage.New("rpg_demo", false, true)

function demo:init()
    local loader = RPG.MapLoader.new("demo.map.")
    loader:load_tilesets("RPG/tilesets.json")
    local home = loader:load_map("maps/home.json")
    local forest = loader:load_map("maps/forest.json")

    LoadTexture("demo.alice", "RPG/Character/Alice_walk.png", false)
    SetTextureSamplerState("demo.alice", "point+clamp")
    local player = RPG.Character.new("Alice", "demo.alice", 3, 4, 624, 304)
    player.orient = "right"
    home:add_character(player)
    self.map, self.player, self.pending = home, player, nil

    home.events:register("StartGame", function(character, col, row, event)
        lstg.Log(2, string.format("%s (%d, %d)", event.id, col, row))
    end)

    home.events:register("Enter", function()
        self.pending = {map = forest, x = 752, y = 496, orient = "front"}
    end)

    forest.events:register("回家", function()
        self.pending = {map = home, x = 465, y = 81, orient = "back"}
    end)
end

function demo:frame()
    self.map:update()
    local dest = self.pending
    if not dest then return end
    self.pending = nil

    local player = self.player
    self.map:remove_character(player.name)
    self.map = dest.map
    player.x, player.y, player.orient = dest.x, dest.y, dest.orient
    self.map:add_character(player)
end

function demo:render()
    SetViewMode("ui")
    RenderClearViewMode(Color(255, 0, 0, 0))
    self.map:render()
    SetViewMode("world")
end
```

### 3. 注册并进入场景

在基础脚本和 THlib 加载完毕后，执行一次下面的代码。如果工程已经配置了这两条 Lua 搜索路径，可省略第一行。

```lua
package.path = "packages/thlib-scripts/?.lua;packages/thlib-scripts/?/init.lua;" .. package.path
require("rpg_demo")
```

最后，用下面这行代码从现有菜单的确认回调进入示例场景。

```lua
stage.Set("rpg_demo", "none")
```

### 4. 验证运行效果

进入后用方向键行走，按住 `slow` 加速，按 `shoot` 交互。常用绑定是左 Shift 和 Z，实际按键取决于游戏设置。

- 出生后直接**按 Z 调查床**，日志应出现 `StartGame (20, 7)`。示例只记录事件，可换成自己的菜单逻辑。
- 从家里下方的**门口** `(14, 15)` 走出去，角色会出现在森林小路。向上走进「回家」事件格即可返回。

![从家出门后，爱丽丝站在森林右上方的小路上](docs/forest.jpg)

如果要测试开头的**树木事件**，把 `forest_test.json` 也复制到游戏的 `maps/`，将示例中的 `maps/forest.json` 改为 `maps/forest_test.json`，并在 `demo:init()` 中加入下面的回调。

```lua
forest.events:register("Tree", function(character, col, row, event)
    lstg.Log(2, character.name .. " 调查了树")
end)
```

地图 JSON 中的事件记录包含格子坐标、触发方式和可选的 ID。示例地图中的「溺亡」、音乐室、符卡练习等行为需要游戏自行绑定。也可以传入 `loader:load_map(path, on_event)`，让没有单独注册处理函数的事件调用默认回调。

## 常见问题

| 现象 | 检查方法 |
| --- | --- |
| 找不到 `RPG` 或 `TaskManager` | 检查脚本根目录下是否同时有 `RPG/init.lua` 和 `TaskManager.lua`。Lua 搜索路径要包含 `?.lua` 和 `?/init.lua` 两种模式。 |
| 图集配置能打开，图片却找不到 | [tilesets.json](resources/RPG/tilesets.json) 的 `base_path` 与每项的 `image` 拼成资源路径。复制整个资源目录，保留图片名和子目录。 |
| 角色移动或动画速度翻倍 | `map:update()` 已更新所有加入地图的角色，`map:render()` 也会绘制它们。每帧各调用一次即可。 |
| 走不到入口或按 Z 没反应 | 检查格子和物件碰撞、事件 ID 的大小写、触发方式及朝向。进入事件要留出能走进去的空间。 |
| 修改编辑器里的地图后游戏没变化 | 编辑器保存到 `MapEditor/userdata/`。把新 JSON 同步到游戏实际读取的 `maps/`，再重新加载。 |
| 重进场景后纹理失效 | 在同一资源池内复用加载器。资源池销毁后重新创建加载器并加载地图。 |

## 许可证

本项目的原创代码和文档采用 [MIT 许可证](LICENSE)。图片、字体和第三方运行组件各自的使用与分发条件见 [COPYRIGHT](COPYRIGHT)，不在代码许可范围内。
