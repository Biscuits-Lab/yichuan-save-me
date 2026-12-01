# 未刊之路地图编辑

在 Godot 中打开 `scenes/tideward/maps/forest.tscn`，或同目录下的其他区域场景。

- `Ground` 是只含地表材质的底图。`Roads` 放连接道路的地面。展开并显示 `Walkable`，可以在 2D 编辑器里查看和调整可走地表的多边形。
- `Elements` 下的树、建筑、桥、桌椅和装饰都能单独拖动。复制一个现有元素，将它的 `Texture` 换成新贴图，并把节点原点对齐物件的脚底。元素可以放进同一个 Node2D 组里一起移动。
- 用 `Passage` 选择 `Passable`、`Floor` 或 `Solid`。花草可以通过，桥面为原本不能通行的水面补地表，墙和树干用 `Footprints` 指定阻挡范围。打开 `Preview Footprints` 可在编辑器里查看范围。
- 用 `Draw Order` 选择 `Ground`、`Feet` 或 `Foreground`。按脚底排序的物件在人物身前时遮住人物，人物绕到前方后会盖住物件。桥栏可用前景层。
- 入口、传送点和其他已有交互可以通过 `Site Id` 绑定。用 `Site Offset` 调整交互点和元素原点的距离。摆放桥面时，让它的通行范围与两岸地表重叠。

正式贴图位于 `assets/generated/tideward/map_kit/`。生成记录见 [地图素材提示词](tideward-map-kit-imagegen.json)。
