# 毅川揍我

九号港区是本作唯一的战斗地图。战斗按《Lunatic》更新，保留柴犬拳手、奶蛙王、独立标题和存档。柴犬、小怪、奶蛙王分别有 150、18、48 点生命。三次有效命中后进入 126 BPM 音乐连段。前四拍按 J，第五拍用 B 或 K 选招，击晕后再次按 B 或 K 终结。断拍时按 F 格挡或 Z 闪避，完美闪避接连环飞踹。按 U 发动震潮，F6 切换音乐。暂停菜单按 I 或手柄 R3 切换敌人攻击。第三波迎战奶蛙王，练习和限时模式沿用同一场地。战斗中按 Esc 暂停，再按退格键回标题。网页版可从标题返回游戏库。

## 本地开发

使用 Godot 4.7.2 标准版打开 source/project.godot。上级目录的 .gdignore 让游戏库的 Godot 4.5.2 工程跳过这个独立项目。Windows 和 Web 的导出预设使用对应版本的标准模板。若要重建网页，在本目录运行以下命令。

    godot --headless --path source --import
    godot --headless --path source --export-release Web ../web/index.html
    godot --headless --path source --fixed-fps 60 --script res://qa/check_mix.gd -- --verify

Web 使用单线程和 WebGL 2。tools/build_pages.py 将 web 下的静态文件复制到站点的 fighter/ 目录。HTTP 服务器需要为 .js 提供 application/javascript，为 .wasm 提供 application/wasm。游戏库封面使用 cover.png。重建后保留 web 下的开源许可文件。

音效按短时响度平衡，分开管理击打、落地、动作、提示和脚步。重新开局会清除上局的尾音。网页包含 Noto Sans SC 字体子集，使用的字体字形来自游戏内文本。
