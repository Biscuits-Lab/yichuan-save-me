# 《未刊之路》室内建筑与外景

九间可探索房间各自采用所在区域的实机画面作为外景绘制参考。三组图片的行序、生成提示词和对应房间见[外景生成记录](imagegen-prompts.json)。同目录的 `site-reference-*.jpg` 是输入参考，`exterior-*.png` 是 ImageGen 返回的完整母图。

旅店的东侧为客房，西侧为登记与用餐区。档案阅览室向西增设查阅区，图版库向东增设平面图柜和运图车。沙海帐篷、航标塔与矿井值班室分别采用帆布、白垩石和矿木支护的剖面。南门对接原室外入口。

- 帐篷、塔楼和矿井的建筑原稿与提示词见 [shells.png](shells.png) 和 [shells-prompt.txt](shells-prompt.txt)。
- 家具原稿与提示词见 [furniture.png](furniture.png) 和 [furniture-prompt.txt](furniture-prompt.txt)。
- 门框、客房屏风和图版岛柜见 [doorways.png](doorways.png) 和 [doorways-prompt.txt](doorways-prompt.txt)。
- [拼装坐标](registration.json)使用世界坐标标注底图边界、门槛和侧厅宽度。[烘焙脚本](../../tools/bake_tideward_indoor_grounds.py)裁切母图、拼合建筑与外景，并从实际物件的透明轮廓导出投影和接触阴影。
- 在 [Godot 地图场景](../../scenes/tideward/maps/)内调整家具、可走地面和出入口。镜头与小地图读取场景中的 `Ground` 范围。

## 阿渡的室内比例参照

在正常探索镜头下，阿渡站高约 37 个世界像素。归档杂货铺、归档旅店、图版库和巡线值班室的门，从中央门槛到门楣下沿约 53～54 个世界像素。检查柜台时，让阿渡站在顾客一侧，以承放账本的台沿判断操作高度，花瓶与柜铃单独看。

旅店东西两组各有两张单人床，每张连床柱宽约 47 个世界像素。让阿渡绕到两组床的两侧，核对床垫挡住穿行、伙伴能从床边跟上。九间室内的[门口同框图](../../output/previews/weikan-indoor-scale-20261201/doors.jpg)、[柜台与工作桌同框图](../../output/previews/weikan-indoor-scale-20261201/work-surfaces.jpg)和[调整前后对照](../../output/previews/weikan-indoor-scale-20261201/before-after.jpg)保留了相同的游戏倍率。
