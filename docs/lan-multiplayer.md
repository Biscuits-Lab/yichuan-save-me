# 局域网联机框架

一名玩家同时担任房主和参赛者。客机直接连接房主，房主收取指令、运行玩法规则并发送权威状态。大厅在模式注册表里查找可联机的场景，作者可以给新模式或已有玩法单独提供联机场景。

## 账号和房间

首次进入大厅时，系统生成一个可修改的玩家 ID。玩家可以填写昵称、选择头像，再点「保存资料」。建房和加入也会保存当前填写的资料。原生版的本地资料写入 `user://lan-profile.json`，更新时保留一份上次有效资料。网页版随当前浏览器和站点保存。[Godot Web 数据持久化](https://docs.godotengine.org/en/4.5/tutorials/export/exporting_for_web.html#using-cookies-for-data-persistence)

玩家 ID 最多 20 个字符，可使用汉字、字母、数字、下划线和连字符。同一房间中的 ID 唯一，比较时忽略字母大小写。房间名单显示昵称、ID 和头像。协议版本 2 的房主和客机使用同一版游戏。

房主选择模式并点「开房」。同一局域网的玩家在「附近的房间」点一行即可加入，列表显示房主、模式、房间编号、人数和开局状态。客机准备后，由房主按模式要求开始。满员和对局中的房间会显示状态并暂停接受新玩家，房主关房后列表自动移除该行。

「分享房间」生成可复用的邀请。网页邀请自带局域网游戏地址、房间编号和连接方式，朋友打开链接后自动进入目标房间。从本机 localhost 开房时，服务会提供其他设备可访问的地址。同一条邀请可发给多个玩家，关闭并重开房间会更换编号。原生 WebSocket 房主发现房间服务后也能分享网页链接。ENet 房间可复制原生邀请码，在原生大厅粘贴加入。

## 设备与连接

| 房间传输 | 谁能开房 | 谁能加入 |
| --- | --- | --- |
| ENet / UDP | 支持 ENet 的 Godot 原生构建 | 使用 ENet 的原生构建 |
| WebSocket / TCP | 支持 WebSocket 监听的 Godot 原生构建 | 原生构建和浏览器 |
| WebRTC 数据通道 | 支持 WebRTC 的浏览器 | 支持 WebRTC 的浏览器 |

原生大厅默认创建 WebSocket 房间，可以在「高级网络设置」选择 ENet。建房会从 24770 起查找可用游戏端口，邀请和列表记录实际端口。高级设置也支持指定端口、用 IP 直连或使用完整的 WebSocket URL。

同一局域网运行一份房间服务即可。它提供游戏网页，维护附近的房间列表，并按玩家单独交换 WebRTC 连接信息。服务还提供局域网 STUN 地址查询，浏览器可通过它取得自己的 UDP 端点。默认使用与网页相同的数字端口，UDP 端口冲突时会自动选择并公布可用端口。房主和每位客机通过独立的数据通道直接收发游戏数据。服务重启后，打开着的大厅会自动重新登记房间。网络须允许设备互访。[STUN Binding 协议](https://www.rfc-editor.org/rfc/rfc8489.html)

原生大厅每秒通过 IPv4 UDP 广播查询房间，房主在 24760–24767 中使用一个发现端口，客机从应答来源取得地址。连续四秒未收到应答就移除该房间。局域网屏蔽广播、仅支持 IPv6 或本机发现端口都被占用时，可以使用房间邀请。[Godot PacketPeerUDP](https://docs.godotengine.org/en/4.5/classes/class_packetpeerudp.html)

### 启动局域网服务

1. 在房主或另一台电脑上解压[局域网联机包](https://biscuits-lab.github.io/yichuan-save-me/lan-game.zip)。Windows x64 可直接双击「启动局域网房间服务.cmd」。macOS 和 Linux 可在解压目录运行 `python3 serve_lan_web.py`（Python 3.9 或更高版本）。
2. 让玩家打开启动窗口显示的游戏链接。保持这个窗口运行，一份服务可以列出多个房间。当默认端口 8000 被占用，服务会显示实际使用的端口。
3. 进入大厅后选择「开房」，或在「附近的房间」点选。加入指定房间时，所有朋友都可以直接打开房主分享的同一条邀请。

从源码运行时，先执行 `python tools/build_web.py`，再执行 `python tools/serve_lan_web.py --open`。使用 `--directory` 可指定已有的 Web 导出。打包会校验并收录 [Python 官方 Windows 便携运行时](https://www.python.org/downloads/release/python-31410/)。游戏、目录和 WebRTC 的连接协商均在局域网内完成。普通局域网 HTTP 使用静音模式，HTTPS 保留网页音频。[局域网服务源码](../tools/serve_lan_web.py)

## 添加模式

1. 在模式注册表中声明稳定的 ID、显示名、场景路径、联机协议版本和人数。房主计入人数，范围为 2–32 人。[模式注册表](../scripts/lan/modes.gd)
2. 在模式场景根节点下添加名为 `LanMode` 的直接子节点。让其脚本继承基础适配器。场景根节点可按需使用 `Control`、`Node2D` 或 `Node3D`。[基础适配器](../scripts/lan/mode.gd)
3. 实现模式所需的回调。蹦蹦炸弹把规则、适配器和画面分别放在示例目录中。[示例适配器](../scripts/modes/blast_arena/mode.gd) · [示例规则](../scripts/modes/blast_arena/rules.gd)

| 回调或方法 | 用途 |
| --- | --- |
| `prepare()` | 场景准备后收到房间成员、本地玩家 ID 和房主身份。房主可在这里建立权威状态 |
| `initial_state(player_id)` | 房主给指定玩家生成一次可靠的初始状态，客机用 `apply_state()` 应用 |
| `begin()` | 所有客机确认初始状态后开局 |
| `send_command(payload, latest_only)` | 本地输入交给框架。房主和客机的输入都进入房主侧 `receive_command(player_id, payload)` |
| `publish_state(payload, latest_only, target_player)` | 房主给所有客机或指定客机发状态。客机在 `apply_state(payload)` 验证及渲染 |
| `player_left(player_id)` | 房主处理对局中退出的玩家，例如判负、移除实体或调用 `session.return_to_lobby()` |

适配器的 `roster` 以本次连接的 Godot 玩家编号为键。每项提供 `account_id`、`name`、`avatar_id`、`slot` 和 `ready`。模式可以显示账号资料，网络指令仍用会话分配的玩家编号标识发送者。本地账号用于展示，房主仅校验房间内的资料格式和 ID 唯一性。[头像目录](../scripts/lan/avatars.gd)

注册表可以声明如下条目。

```gdscript
"example_mode": {
    "title": "示例模式",
    "scene": "res://scenes/modes/example_mode.tscn",
    "version": 1,
    "min_players": 2,
    "max_players": 4,
},
```

模式自行定义字节消息和业务状态。处理指令时用适配器传入的玩家 ID，并在房主侧校验该角色当前能否执行。可靠消息适合放弹、购买和回合指令。可覆盖的移动输入及快照可设 `latest_only`。ENet 使用独立的顺序不可靠通道，WebSocket 用可靠通道发送。建议给实时快照编号，以便客机丢弃比当前画面更旧的状态。

单条指令和实时状态限 1024 字节，可靠状态限 64 KiB。较大的模式可以先同步地图 ID 或种子，再在玩法层按块发送地图。联机玩法自行决定房主存档的格式，示例每局使用临时状态。

蹦蹦炸弹的模式版本为 2。房主保存箱内零件并处理爆风、拾取、装备和淘汰掉落。611 字节的对局快照包含公开的地面零件、四名玩家的升级和防护状态。开箱前的奖励只保存在房主进程。其他模式可以独立选择自己的消息布局和版本。

## 扩展传输

传输适配器创建 Godot `MultiplayerPeer`，声明本平台可用的角色和消息能力。新增传输时实现 `transport.gd` 的方法，并在 `transports.gd` 注册。默认以传输 ID 标识邀请，并将发现的 IP 和端口传给适配器。需要地址前缀的传输可登记 `schemes`，实现 `room_scheme()` 和 `guest_address()`。房间发现、邀请、准备、加载确认和退出清理由框架统一管理，模式作者只需注册自己的玩法。[传输接口](../scripts/lan/transport.gd) · [会话](../scripts/lan/session.gd)

## 验证

网页联机的跨设备验收使用本机四台独立 QEMU 虚拟机。每台各运行一个 Chromium，独享操作系统、网卡和局域网 IP。游戏期间虚拟交换机没有外网出口。房主点击「开房」，三台客机依次从「附近的房间」点选加入并准备，由房主启动对局。第二局让三位客机依次打开同一条房间邀请。两次都核对房间人数和每位客机收到的对局快照。

安装 QEMU、Python 包 `pycdlib` 和 Node 包 `playwright` 后，用 Debian 12 amd64 genericcloud 镜像运行下面两步。第一步需要联网安装虚拟机里的浏览器，可以复用生成的磁盘。第二步使用实际交付的联机包，输出目录须为新目录。传入 `--baseline 旧版联机包.zip` 可在同四台机器上复测旧版房间列表。

```text
python tools/test_lan_vms.py --qemu <qemu-system-x86_64路径> --work <镜像目录> prepare <Debian镜像>
python tools/test_lan_vms.py --qemu <qemu-system-x86_64路径> --work <镜像目录> play build/web/lan-game.zip <结果目录>
```

先用 Godot 导入项目，再运行 `python tools/test_lan.py`。测试用两个房主检查自动分配端口、网页房间列表和独立关房。随后分别用 ENet 和 WebSocket 跑四人两局，并从其他游戏进程检查列表加入、邀请加入、旧邀请失效、满房和开局状态、关房后移除、取消重连、资料保存及断线。可用 `--godot` 指定 Godot，或用 `--transport enet`、`--transport websocket` 选择对局传输。Windows 使用 `--capture output/previews/lan` 可在隔离桌面记录主菜单、房间列表和对局。

测试还会检查箱内分配、连锁爆风、同格争抢、升级上限、推弹碰撞、装甲保护、电池重启及淘汰回收。四个游戏进程在第一局核对开箱后的拾取物、所在格和获得者的属性，第二局核对客机消耗电池后的恢复状态。
