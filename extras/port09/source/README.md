# 毅川揍我  /  PORT 09

Godot 4.7.2 · 3D · GDScript · GL Compatibility · 60 Hz 物理

## 开始战斗

- F1 打开操作说明，Esc 暂停或继续，F2 回到练习，F3 收起练习招式表，F4 切换漫画滤镜，F5 重置本局。结算后按 Enter 再战。

## DualSense 手柄

使用 Windows 和 Godot 已识别的手柄。可先用支持数据传输的 USB 线连接，或完成蓝牙配对后按任一手柄键。按键图标随当前输入设备切换。Options 暂停并查看操作，暂停中 □ 重开，△ 返回练习，× 或 ○ 继续。结算时按 × 再战。游戏中拔掉当前手柄会暂停。

| 操作 | 用途 |
| --- | --- |
| 左摇杆 / 右摇杆 | 模拟移动 / 转动视角。锁定时横拨右杆切敌，回中后再拨 |
| R3 / 方向键左右 | 锁定与解除 / 切换目标 |
| □ / △ | 连拳 / 连踢，空中为连打 / 下劈 |
| R1 / L1 | 重砸 / 挑空或空中追敌 |
| R2 / L3 | 冲膝，击倒后按提示转火 / 能量满时爆气 |
| × / ○ | 跳跃与跳取消 / 闪避，按住疾跑 |
| L2 加 □、△、L1、R1 | 摆拳、正踹、高扫、旋风踢。QTE 期间优先响应画面提示的按键 |
| 方向键上 / 下 | 从练习开始三波闯关 / 45 秒挑战 |

- 近身按 R1 → △ → △，追踹后接旋风踢。挑空用 L1 → L1 → □ → △。连续三次 □ 突进后，满足处决条件时按画面提示补 □ 和 △。
- 单次攻击预输入最多保留 155 毫秒，闪避最多保留 115 毫秒。第二拳尚未命中时提前输入的第三拳可接招，时机奖励需要在提示出现后主动按下。
- 左右杆有 16% 径向死区，扳机按下与释放使用不同阈值。使用 Godot 标准双马达震动接口。振动支持依赖连接方式及驱动，未实现原生自适应扳机。若系统将同一只手柄映射为多个虚拟设备，建议只保留一套输入映射。

## 拳腿与切敌

WASD 移动，Shift 闪避，按住疾跑。空格跳跃、二段跳或命中后取消。鼠标转动镜头，按 Tab 选中敌人，再按 Tab 循环切敌，滚轮可双向切换。Q 或中键锁定与解除。切换目标保留当前攻击方向，下一招在距离允许时转向新目标。

| 按键 | 地面动作 | 空中动作 |
| --- | --- | --- |
| G | 直拳 | 连打 |
| H | 摆拳 | |
| J | 重砸 | |
| K | 低扫 | 下劈 |
| L | 高扫 | |
| V | 冲膝，未锁定时自动寻找前方 8.75 米内的目标 | |
| B | 挑空 | 追敌 |
| N | 正踹 | |
| M | 旋风踢 | 下劈 |

鼠标左、右键保留原有的情境拳腿连招。九个键直接起招，命中后可按连段表衔接。按住键不会重复触发。

## 看时机接招

留意画面下方的按键提示。竖线进入亮色段时按键可获得 PERFECT、回复 3 点生命并增加能量。提前预输入可衔接部分招式，但拿不到相应的时机奖励。

| 顺序 | 操作 |
| --- | --- |
| J → N → M | 重砸命中后看提示追踹，再旋风踢收尾 |
| M → J | 旋风踢第二击命中后补重砸 |
| B → B → G → M | 挑空，追上对手，空中连打，再下劈砸落 |
| G → H → C → G → K | 近身对普通敌人打出两拳，按提示突进。敌人进入处决时再按两拍，全部命中额外回复 9 点生命 |
| K → H → N → M | 低扫起手，摆拳接正踹与旋风踢 |
| Shift → G | 对方出手时精准闪避，再按提示反击 |
| 击倒后 R | 附近还有敌人时按提示转火，最多连续追击 3 次 |

能量满后按 X 爆气 6 秒，增加 35% 伤害并重置闪避和冲膝冷却。暂停和双拍处决不消耗爆气时间。单关最高分单独保存于 `user://yichuan_port09.cfg`。测试使用 --verify 跳过读写纪录。

## 在 Godot 里调整战斗手感

打开 `Fight.tscn`，在场景树选择根节点 `Fight`，展开检查器的 **战斗手感**。保存场景后按 F5 试玩。游戏运行时在游戏窗口按 F5 会重开回合。

| 参数 | 默认值 | 用途 |
| --- | --- | --- |
| Hit Stop Scale | 1.0 | 对每招的命中停顿时长应用相同倍率 |
| Camera Impact Scale | 1.0 | 调整受击和命中的镜头变化，设为 0 可单独观察动作 |
| Jump Cancel Window | 0.325 秒 | 从有效命中开始计算的跳跃取消时间，包含停顿 |
| Rush Cooldown | 0.82 秒 | 锁定冲膝冷却时间，与 HUD 同步 |
| Print Strength | 0.90 | 漫画滤镜浓度，位于“漫画镜头”组 |
| Show Panels | 开 | 启用技能与处决的实时特写 |
| Show Reactions | 开 | 同时启用撷取实际受击骨骼的怪物镜头 |
| Rumble Strength | 0.80 | 调整手柄震动比例，设为 0 关闭 |

## 工程结构

- 启动场景 `Start.tscn` 进入战斗场景 `Fight.tscn`，后者加载唯一战斗关卡 `stages/duel.tscn`。关卡根节点管理敌我出生点。主战场地面、边界、坡道和高台具有碰撞，街屋和货箱作背景使用。街景由 `stages/backstreet.gd` 生成。
- `code/game.gd` 处理输入、连段、处决与镜头，`code/moves.gd` 管理帧表和动作过渡，`code/foe.gd` 处理追击、硬直和受身，`code/circuit.gd` 管理波次、评级和爆气。
- `code/ink_panel.gd` 使用专用相机观察当前角色骨骼，分镜退出后停用小视口。需要修改角色渲染层时请同步设置相机可见层。场景调色和网点在 `code/print.gdshader`，打击效果在 `code/surge_fx.gd`，提示在 `code/hud.gd`。
- `hero/fist.glb` 包含柴犬拳手的蒙皮、26 根骨骼与 32 段动作。导入时保留 60 FPS 采样率和骨骼轨道。为沿用战斗逻辑，玩家节点仍命名为 ST。
- 角色使用两套 UV 和顶点色的 Alpha 通道。hero/ink.gdshader 用第二套 UV 融合侧面毛色和缝线。重新导出模型时要保留这两套 UV 及顶点色。

- `code/pad.gd` 管理手柄、动作缓存和震动，`code/reaction_strip.gd` 和 `code/reaction.gdshader` 实时拍摄命中的敌人，关闭画格后恢复其渲染层。头部朝向根据每个 NPC 出生时的骨骼方向校准。
- `audio/SW_Press_*.wav` 使用项目已有素材重混。角色受击、击飞、终结、落地分别触发不同声音。

## 奶蛙王的攻击

奶蛙王只在闯关第三波登场。它会先沉身扎马步，右掌前推、左手护腹。1.6 秒的登场镜头期间双方暂停交手，回到跟随镜头后恢复操作。它的双眼会追踪玩家的头部，跳跃时也会抬眼。自由练习、限时挑战和前两波继续使用原来的怪物和近战动作。奶蛙王远距离先用冲撞，进入近身后依次打出横拍、连环掌、泰山压顶。半血后近身跳过单掌。

| 招式 | 奶蛙王伤害 | 应对 |
| --- | --- | --- |
| 横拍 | 21 | 右手抬起后向侧面闪避，完美闪避接反击 |
| 连环掌 | 21 + 21 | 注意两次独立预警，第一掌后可打断第二掌 |
| 挺肚冲撞 | 21 | 等地面指向固定后侧闪，避开直线冲撞 |
| 泰山压顶 | 25 | 落地前跳起，或撤出地面圆圈 |

- 首领使用 `monster/goldpear.tscn`。模型和 26 段动画在 `monster/goldpear.glb` 中，面朝局部 -Z，脚底为原点。
- 进场使用 `Entrance`，前掌在第 16 帧推出。眼球由 `monster/goldpear.gd` 驱动。重新导出时保留 `pupilR` 和 `pupilL` 骨骼，去除这两根骨骼的静态动画轨道，避免覆盖实时追踪。模型的颜色和肚皮分区依赖顶点色与第一套 UV。
- `code/pear_moves.gd` 统一设置每段的动画时间、伤害、距离和位移。`code/pear_boss.gd` 管理首领攻击轮换和节奏，`code/game.gd` 负责命中判定。跳砸在动画中抬高身体，位移由角色控制。
- 原来的怪物场景 `monster/monster.tscn` 继续用于所有非首领战斗。

## 回归测试

在项目根目录执行以下命令。将 godot 替换为本机 Godot 4.7.2 控制台程序即可。

```sh
godot --headless --path . --import
godot --headless --path . --script res://qa/check_stages.gd
godot --headless --path . --fixed-fps 60 --script res://qa/check_menu.gd -- --verify
godot --headless --path . --fixed-fps 60 --script res://qa/check_pear.gd -- --verify
godot --headless --path . --fixed-fps 60 --script res://qa/check_intro.gd -- --verify
godot --headless --path . --fixed-fps 60 --script res://qa/check_gaze.gd -- --verify
godot --headless --path . --fixed-fps 60 --script res://qa/check_combat.gd -- --verify
godot --headless --path . --fixed-fps 60 --script res://qa/check_keys.gd -- --verify
godot --headless --path . --fixed-fps 60 --script res://qa/check_pad.gd -- --verify
godot --headless --path . --fixed-fps 60 --script res://qa/check_route.gd -- --verify
godot --headless --path . --fixed-fps 60 --script res://qa/playthrough.gd -- --verify
```

关卡脚本检查出生位置、训练标记、地面、坡道、高台和边界。check_pad.gd 通过 Godot 模拟手柄事件和断开重连，不替代实体设备延迟、驱动与振动测试。玩法脚本覆盖连招、空中取消与下劈、闪避反击、双拍处决、挑战结算、鼠键事件、切敌与各模式切换。闯关脚本会缩短部分敌人的血条以便单独检查流程。playthrough.gd 则以默认血量和伤害，通过自动输入完成整轮挑战。失败时进程退出码非零。
