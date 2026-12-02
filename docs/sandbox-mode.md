# 像素旷野：2D 沙盒模式

## 现有游戏分析

当前主场景为 `scenes/main.tscn`，由 `scripts/dungeon_run.gd` 驱动；`dungeon_data.gd` 生成俯视房间与走廊，`dungeon_view.gd` 负责世界和固定屏幕 UI。它的战斗、碰撞、导航、房间封路和装备交易都以俯视平面为前提。早期 `game.gd` / `samurai.gd` 虽然提供横版跳跃，但依赖关卡、房门和旧战斗状态，直接复用会让可破坏地形与旧逻辑互相牵制。

沙盒采用独立场景、数据和运行状态。在游戏库选择「像素旷野」或按 B 打开详情，再点「进入沙盒」。横版毅川与战斗角色使用旷野专用图集，沿用项目字体、音效和图集切片工具。世界保存在独立存档中。0.7.1 的成长、住房、液体、装备和怪物扩充见 [sandbox-adventure.md](sandbox-adventure.md)。

## 防火女与系统故障

主角第一次死亡时，长发防火女出现在身边，约 1.8 秒后复活主角并恢复全部生命。如果死亡位置缺少净空或处在危险液体中，会先找附近的安全站位。复活后，她在主角家的床边提供疗愈。没有设置床时，她会在初始营地等候。靠近按 E 或手柄交互键，每个游戏日可免费回满一次生命。满血时不消耗机会，读档后沿用当天的使用记录。回城仅传送，不回复生命或推进复活计数。

死亡令「内存泄漏」增加 1 层，第 10 次复活后地图转入里世界「系统故障」。天气变为浓雾，地形和墙壁显现血肉纹理，普通刷新改为夜班尸、窥雾复眼、多手林孽、蜕形体和异色漂影。怪物的生命、伤害和移速随已完成的主线阶段加强。神父的日常补给暂停，原有建筑、库存、存档和地形编辑继续使用当前世界。

左侧目标栏分别提示神父和狮子猿的方向。循暖灯可找到神父，请他解除故障。接近另一侧时，狮子猿会从雾里现身，用扑袭、重拳和吼叫出招。击败狮子猿也能恢复世界，并得到 120 旧银币。两种方式都会清除本轮泄漏，保留已解锁的防火女。退出后再次累计 10 次复活会开启新一轮。已在进行的普通入侵会在脱离后继续。

进出里世界都有约 2.25 秒的过渡。雾幕向毅川收拢并显示故障状态，完全遮住画面时切换景色、怪物和神父，随后从中心揭开目标世界。两种离开方式有各自的提示。过渡期间停止输入、战斗和游戏日计时。切换时自动保存，正常关窗会先完成切换再存档，读档直接进入已保存的世界。

旧存档从零层泄漏开始。死亡动画之间保存会恢复待复活状态，已进入里世界的存档会恢复故障、出口位置和狮子猿剩余生命。正式素材与内置 imagegen 提示词见 [sandbox-system-fault-imagegen.md](sandbox-system-fault-imagegen.md)。

## 实现结构

| 文件 | 职责 |
| --- | --- |
| `scenes/sandbox.tscn` | 沙盒场景入口 |
| `scripts/sandbox_data.gd` | 方块与物品、配方、商人物资、带种子的地形、游戏日到访与 Review 参数 |
| `scripts/sandbox_run.gd` | 横版移动、扫掠碰撞、挖掘放置、制作、战斗、商人、持久化和输入 |
| `scripts/sandbox_art.gd` | 读取地层、树冠、剪影和图标，按世界坐标裁切，衔接昼夜视差与洞壁 |
| `scripts/sandbox_interface.gd` | 工具栏、生命魔力、地图与目标折叠、行囊穿戴、配方详情及键盘焦点 |
| `scripts/sandbox_view.gd` | 像素方块贴图、可见分块缓存、昼夜天空、照明、地图、背包与交易 UI |
| `assets/generated/sandbox/friday-priest.png` | 神父透明像素立绘 |
| `tools/test_sandbox.gd` | 沙盒自动检查 |
| `tools/test_modes.gd` | 主菜单进入、保存退出、返回地牢后的开局检查 |
| `tools/test_sandbox_regressions.gd` | 存档异常、鼠标操作、到访周期及 Code Review 回归检查 |
| `tools/render_sandbox.gd` | 实机渲染与界面截图 |

世界为 576×192 格、每格 24 像素，使用 `PackedByteArray` 保存方块和探索迷雾。地表丘陵、洞穴、矿脉使用带固定种子的 FastNoiseLite；出生地附近提供平地、向东延伸的洞口及基础矿脉，深处固定生成一颗大地之心。随机生成同时包含森林、沙漠和雪原。FastNoiseLite 接口参考 [Godot 4.5 官方文档](https://docs.godotengine.org/en/4.5/classes/class_fastnoiselite.html)。

角色以脚底为位置基准，使用 16×36 像素碰撞体。移动分轴处理，每次至多推进 4 像素，在发生碰撞时二分细化；提供跳跃缓冲和离地宽限。可挖掘目标同时受到距离、视线、方块硬度和工具等级限制。实体方块不能放进角色体内，方块放置需要相邻支撑和实际库存。树木不阻挡行走，砍断树干会收集连接的上部原木。

制作按配方扣除材料，必须靠近实际放下的工作台或熔炉；背包内携带设施不算。铜、铁镐原位升级并解锁下一矿物等级，剑也可升级。基础资源、方块和设施可装备到十格快捷栏，其他矿物、消耗品和货币留在行囊。击败怪物直接获得凝胶和旧银币。护符和提灯只需留在背包即可生效。

每格 24 像素，每个分块缓存 16×16 格。泥土与板岩连续铺设 32×16 格，矿脉叠在同一层板岩上。树冠按实际树干高度绘制，采去一格叶片或在分块交界砍树时，相关分块会一起刷新。木屋墙板与地牢砖按世界坐标取样，两格高的门共用一幅门画。

旷野、沙丘、雪原、丛林、海岸和侵蚀区各有远景和近处山林。浅土、深洞、熔火和侵蚀洞壁随位置过渡。火把、信标和大地之心保留局部照明。毅川的奔跑、腾空、采掘和挥剑使用横版动作。战斗图集按物种分行，盾卫的举盾和格挡、突进者的冲锋、施法者的释放以及首领召援对应实际战斗状态。

正式素材位于 `assets/generated/sandbox/wilderness/`，内置 imagegen 的[完整提示词](sandbox-wilderness-imagegen.json)随项目保存。运行 `tools/test_sandbox_art.gd` 可检查道具映射、透明帧、材质接缝和分块失效。在图形桌面上加 `-- --capture <目录>` 会记录十二张实机截图。

## 探索与行囊界面

左上十格工具栏支持点击、数字键、滚轮和手柄肩键。右上显示生命与魔力的当前值和上限。点击小地图标题可以折叠，点地图本身或按 M 打开全图。左下角的目标可以展开，查看步骤、神父补给和住房检查。遇到首领时，血条出现在下方中央。

Tab 或手柄 Y 打开行囊。默认列出持有物品，切换「全部物品」可查阅目录。选中物品后可以放入快捷栏，或穿脱护甲和五件饰品。右侧选择配方后会显示所需设施以及每种材料的持有量和需求量。键盘 1–4 切换制作分类，方向键与 Enter 或手柄方向键与确认键操作格子和按钮。

## 神父与五日到访

神父按用户要求采用加斯科因神父形象：宽檐帽、蒙眼绷带、灰白胡须、猎人长衣、斧和枪。立绘使用内置 `image_gen` 生成，保留透明背景，原始提示词见 [sandbox-priest-imagegen-prompt.txt](sandbox-priest-imagegen-prompt.txt)。图像没有在运行时依赖生成目录，已复制到项目资产目录。

主线是游戏公司开发团队的救援喜剧：ChatGPT 公主被策划杨梓亮带进需求城堡，毅川穿过需求办公室、迭代工坊和策划城堡救回她，结局是「保存，提交，今晚准时下班」。神父在设定中是 CTO，界面身份栏只显示「CTO」。店内台词为「毅川，物资备好了。需求我来挡，公主你去救。」

到访使用存档中的世界时间：第 5、10、15……个游戏日出现，每次停留一天。游戏从第 1 天上午开始，世界在午夜换日；每轮昼夜 600 秒。暂停、背包、商店和 Code Review 不推进世界时间。商人位于出生地左侧约七格，接近后 E 打开交易；菜单、HUD、指南和商店显示下次到访日。地形被挖空时会选择附近安全地表，避免落到矿坑底部。

每份世界存档记录上次到访的游戏日与各商品剩余份数。同次到访重新交互、回到菜单或读档不会补货，下次到访重新补货。交易验证到访、距离、视线、库存、货币和唯一物品后再扣款，保存失败回滚物品、货币和库存。旧版按现实日期保存的世界可以继续读取，已有建筑和物品保留，商人切换到游戏日规则。

## Code Review 彩蛋

神父商店的「Code Review · 挑战」打开高难记忆翻牌小游戏。20 张牌、10 组 Bug，限时 60 秒、最多 16 回合。每回合翻两张，相同则配对，不同则展示 0.7 秒后盖回；展示期间不能翻第三张。完成至少需要 10 回合，因此最多容许 6 次配错。时间或回合耗尽可以重新挑战，Esc 返回商店。

全部配对后显示「Code Review 通关」，从神父货架免费任选一个物品，数量为 1。奖励由 CTO 单独提供，不扣旧银币和商店库存，已拥有的提灯或护符不能重复领。每次到访可领取一次，下次到访重新开放。通关资格与待领奖状态保存，退出后可以回来领取；领奖保存失败时回滚发放并保留资格。进行中的牌局不保存。

## 存档与边界

沙盒采用独立的 `user://sandbox-v1.save`，含地形、探索迷雾、背包、装备、快捷栏、位置、生命、游戏时间、里程碑、商人库存和 Review 资格。每 30 秒自动保存，F5 手动保存，退出、交易和领奖也保存。先写临时文件，校验旧主档后备份并替换；损坏主档不会覆盖有效备份。读取使用 `get_var(false)`，检查类型、尺寸、方块编号、工具等级、数量、位置、库存和奖励状态。死亡存档按正常复活恢复，保留建筑与物品。文件接口参考 [Godot 4.5 FileAccess](https://docs.godotengine.org/en/4.5/classes/class_fileaccess.html)。

当前一个世界槽；创建新世界有替换确认。地牢纪录与早期横版纪录保持独立。v0.6.0 加入液体、住房、种植与八场 Boss 成长树；仍不含联网或无限世界。沙块为静态可建造方块，没有重力模拟。新增数据放在可选 `adventure` 字段中，旧档继续读取，详见扩充说明。

## 验证与本地构建

```powershell
.\.tools\godot\Godot_v4.5.2-stable_win64_console.exe --headless --path . --log-file .tools/sandbox-tests.log --script tools/test_sandbox.gd -- --no-audio
.\.tools\godot\Godot_v4.5.2-stable_win64_console.exe --headless --path . --log-file .tools/fault-test.log --script tools/test_sandbox_fault.gd -- --no-audio
.\.tools\godot\Godot_v4.5.2-stable_win64_console.exe --headless --path . --log-file .tools/dungeon-regression.log --script tools/test_dungeon.gd -- --no-audio
python tools/run_godot_offscreen.py -- .tools/godot/Godot_v4.5.2-stable_win64_console.exe --path . --audio-driver Dummy --log-file .tools/sandbox-render.log --script tools/render_sandbox.gd -- --no-audio
python tools/run_godot_offscreen.py -- .tools/godot/Godot_v4.5.2-stable_win64_console.exe --path . --audio-driver Dummy --log-file .tools/fault-render.log --script tools/render_sandbox_fault.gd -- --no-audio
python tools/run_godot_offscreen.py -- .tools/godot/Godot_v4.5.2-stable_win64_console.exe --path . --audio-driver Dummy --log-file .tools/sandbox-audit.log --script tools/test_sandbox_regressions.gd -- --no-audio
python tools/build_windows.py
```

自动检查涵盖地形、碰撞、挖掘、制作、战斗、昼夜、五日到访、库存持久化、存档异常、真实鼠标和键盘事件，以及 Review 配对、超时、回合限制、最后一回合获胜、领奖、防重复领取和旧存档兼容。

测试不得弹窗到使用者的屏幕。纯逻辑使用 `--headless`；需要 GPU 和实际输入的检查统一通过 `run_godot_offscreen.py` 在 Windows 隔离桌面创建窗口，绝不切换活动桌面。单纯把窗口移到负坐标或最小化不作为离屏方案。渲染结果保存为图片，日志写入 `.tools`。

自检中复现的问题、修复和本轮检查结果见 [sandbox-self-check.md](sandbox-self-check.md)。

截图输出到 `output/previews/sandbox-*.png`，包含模式菜单、地表、制作、神父商店、洞穴、地图、指南、Code Review 和领奖。Windows 导出使用原有官方模板下载器，只下载匹配 Godot 4.5.2 的 Windows x64 模板，校验 ZIP 成员 CRC，再生成内嵌资源 EXE 和便携 ZIP。下载器使用 Python 标准库，无需额外安装 requests。本地构建不会提交或发布。
