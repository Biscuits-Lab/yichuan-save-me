# 毅川起飞

[在线试玩](https://biscuits-lab.github.io/yichuan-save-me/flight/) · [游戏库](https://biscuits-lab.github.io/yichuan-save-me/#flight)

来自 Aurelis Foundry 的 CloudAerobatics「北海岸拦截」。使用桌面浏览器和键鼠游玩。

## 本地运行

从仓库根目录执行 `python -B extras/flight/serve.py`，使用桌面浏览器打开 [127.0.0.1:8787](http://127.0.0.1:8787/)。按 Ctrl+C 停止本地服务。网页依赖 WebAssembly、WebGL 2 浮点渲染目标、DecompressionStream 与 Web Audio。全部运行资源随包提供，无需远程播放器或 CDN。首次点击捕获鼠标并启用音频。

按住 W 加速，达到 90 km/h 后轻按空格抬头。爬升到 35 米后开始拦截，清除两波后可以返航降落。过快着陆或俯冲会导致坠毁。

| 操作 | 按键 |
| --- | --- |
| 油门、收油、刹车 | W、S、B |
| 转向、横滚 | 鼠标或 ↑ ↓ Q E，按住 A D，双击 A D 快滚 |
| 追尾视角、座舱放大、左右看 | Tab、按住右键、Z C |
| 切换目标、开火、导弹 | 1、鼠标左键、X |
| 任务提示、天气、维修 | V、H、按住 J |
| 增压、特技、拉烟 | G、F、T |
| 失事后重新出击 | R |
| 浏览器暂停、静音、显示帧间隔 | P、M、F3 |

按 Esc 解锁鼠标并暂停。点击画面恢复。从游戏库启动时，在暂停状态再按 Esc 返回详情页。游戏跟随浏览器刷新，按经过的时间推进飞行，不设帧率上限。GPU 积压时保留输入，到下次可绘制时处理，单次最多追赶约 83 毫秒。实际帧率取决于浏览器刷新调度、显示器和设备性能。F3 显示浏览器提交画面的时间间隔，无法代表显示器的呈现耗时。

## 验证和重建

`node extras/flight/tests.mjs` 直接测试随包的 WASM，包括天气、重开、穿云、射击、增援、击落与返航。Pages 构建会复制 `web` 和两张封面，按文件内容更新封面与启动脚本的网址，入口为 `#flight` 和 `./flight/`。Godot 无需导入此目录。

浏览器包已预编译。仅重新提取资源时需要 Aurelis 源码与 Foundry 工程。以下命令在 Aurelis 根目录执行，`$flight` 指向本目录。

```powershell
& Build/Python/python.exe -I -B "$flight/cook.py"
python "$flight/cook_hud.py" .
& Build/Python/python.exe -I -B "$flight/cook_vfx.py" .
python "$flight/cook_audio.py" .
python "$flight/build_sim.py" . --zig <zig.exe>
```

音频提取依赖 numpy 和 soundfile，模拟编译依赖 LLVM 22、wasm-ld 和 Zig 0.14.1 头文件。浏览器渲染依赖随包的 Three.js r180，许可在 `web/vendor/three-LICENSE.txt`。该适配使用航空运行时代码和本关蓝图生成 WASM，加载原关卡网格、材质、音效、粒子和 HUD 数据。它只覆盖本关使用的节点，不提供任意工程的通用导出。

## 仍需验收

浏览器直接解码无损材质包。机场静态阴影只在加载时生成，机体使用独立动态阴影。主相机使用对数深度。近场遮蔽用屏幕深度估计，火光对周边表面的影响取两个最强发光源。透明物按自身到镜头的距离计算云雾透射和散射，普通粒子按顶点计算，闪电按像素计算。太阳日面按光源视角和照度进入 HDR，云和实体遮挡会影响光晕和镜头眩光。第三人称队友姓名保持 55% 不透明度，只在名牌之间避让。

WebGL 的云层光照、地面和机体反射、透明烟雾及镜头后处理与 D3D12 的 Aether Lite、时域重建和曝光存在差异。浏览器字体栅格化、音频空间混合和指针锁定也受平台影响。比对时用相同模拟步和视角，分别覆盖大雨、晴天、座舱、追尾、闪电、战斗、穿云和坠毁。
