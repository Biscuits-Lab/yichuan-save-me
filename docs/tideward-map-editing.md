# 未刊之路地图编辑

在 Godot 中打开 `scenes/tideward/maps/forest.tscn`，或同目录下的其他区域场景。

- `Ground` 是只含地表材质的底图。`Roads` 放连接道路的地面。展开并显示 `Walkable`，可以在 2D 编辑器里查看和调整可走地表的多边形。
- `Elements` 下的树、建筑、桥、桌椅和装饰都能单独拖动。复制一个现有元素，将它的 `Texture` 换成新贴图，并把节点原点对齐物件的脚底。元素可以放进同一个 Node2D 组里一起移动。
- 用 `Passage` 选择 `Passable`、`Floor` 或 `Solid`。花草可以通过，桥面为原本不能通行的水面补地表，墙和树干用 `Footprints` 指定阻挡范围。打开 `Preview Footprints` 可在编辑器里查看范围。
- 用 `Draw Order` 选择 `Ground`、`Feet` 或 `Foreground`。按脚底排序的物件在人物身前时遮住人物，人物绕到前方后会盖住物件。桥栏可用前景层。
- 入口、传送点和其他已有交互可以通过 `Site Id` 绑定。用 `Site Offset` 调整交互点和元素原点的距离。摆放桥面时，让它的通行范围与两岸地表重叠。

正式贴图位于 `assets/generated/tideward/map_kit/`。生成记录见 [地图素材提示词](tideward-map-kit-imagegen.json)。

## 门口、拐角和随行路线

在雾杉林遗迹从 `(315, 211)` 按住向上，旧版会停在门柱南侧。同样的直行比门洞只偏了几像素，正面走向长柜台则确实应该停住。Godot 的角色移动示例会在受阻后保留沿障碍边缘可走的分量。本项目把这个原则用于现有的脚底多边形、桥面和巡逻人物。[Godot 4.5 角色碰撞与滑动](https://docs.godotengine.org/en/4.5/tutorials/physics/using_character_body_2d.html)

1. 每段直行最多扫过 1.5 个地图像素。受阻时先处理道路接缝和斜向输入中可走的分量，再在左右各 5 像素内找最近的可通行位置。只有侧向整段和朝输入方向的后续 7 像素都通畅才辅助靠边。实际位移受本步速度限制。
2. 跟随轨迹记录玩家的转折点。伙伴看不到目标时，先收拢到路线中心，再寻找队形目标后方、从自己当前位置能直达的最近一段已走路线。人物、伙伴与巡逻 NPC 使用相同的沿途通行检查。
3. 在 `tools/test_tideward_map_layout.gd` 中用 30、60、120 Hz 重放雾杉林两侧门柱、归档杂货铺柜角、正面柜台和桥栏。用 `tools/test_tideward.gd` 检查办公室门口、跨图和进度门，用房间与巡逻测试检查交互面和活动人物。
