# 《未刊之路》群昵称 NPC

角色名来自用户提供的昵称截图。造型采取同一套漫画像素比例，保留地图上的工作场景、工具和服装。Rogier、锈斑金币等人的出处和在游戏里的位置如下。

- **Rogier** 在纸桥镇广场负责走图和复核地图接缝。公开原型是调查异常线索的《艾尔登法环》魔法师 Rogier。靛色短外套、斜戴的布帽、黄铜罗盘和卷图对应本作的制图工作。[魔法师 Rogier](https://eldenring.fandom.com/wiki/Sorcerer_Rogier)
- **海德骑士** 在回声海湾守航标。参考《黑暗之魂 II》中海德骑士与被海淹没的海德。水手外套、开放式防风盔、浅色围巾和引航灯组成新轮廓。[海德骑士资料](https://darksouls2.wikidot.com/heide-knight)
- **罗德** 在研发办公室分派工单。沿用仓库中已有的职能，截图里的蓝灰猫头像转成拿工单板的拟人猫。使用橙棕外套和青绿领巾。
- **锈斑金币** 在纸桥镇图版库鉴定旧版图。昵称对应《黑暗之魂 III》的旧金币道具。设计为戴双色眼镜的旧物修复师，用磨损的铜币压住地图一角。[锈斑金币道具资料](https://darksouls3.wikidot.com/tool%3Arusted-gold-coin)
- **菈雅** 在归档村广场负责外测交接。参考《艾尔登法环》中担任斥候的 Rya，在这里以编发、短雨披和折起的路图表现熟悉村路的向导。[菈雅原型](https://www.neoseeker.com/elden-ring/NPCs/Rya)
- **Moon Presence 月之血姬** 在办公室试玩区做 QA。外部原型是《血源诅咒》的 Moon Presence，取其与血月的关联做成暗红月牙胸针和带月相旋钮的测试设备。[月之血姬资料](https://wiki.biligame.com/xyzz/%E6%9C%88%E4%B9%8B%E8%A1%80%E5%A7%AC)
- **Sekiro** 在雾杉林巡林工棚，是提醒旅人带水的信使。原型为《只狼》的独臂忍者。截图中的浅色斗笠和白猫轮廓启发尖角草帽，义肢改为测距工具，并随身挂水壶。[Activision 的《只狼》发售资料](https://investor.activision.com/node/32351/pdf)
- **燃烬者** 在矿井值班室维护构建机。昵称的具体出处仍有不确定性，此稿从《黑暗之魂 III》的灰烬主题与截图里圆形头盔的轮廓取意，设计成带翻盖铜面罩的检修员。[Bandai Namco 的灰烬主题介绍](https://en.bandainamcoent.eu/dark-souls/news/choose-your-allegiance)
- **火防** 在归档村旅店旁为夜归的人留灯。参考《黑暗之魂 III》照看火的 Fire Keeper。原型意象转成浅布眼罩、酒红工围裙和暖色油灯。[防火女资料](https://darksouls.fandom.com/wiki/Fire_Keeper_%28Dark_Souls_III%29)
- **狮子猿** 在雾杉镇巡线站维护桥绳。参考《只狼》中的 Guardian Ape 以及原名「獅子猿」。本作使用完整、友好的浅色猿形和巡线工作背心，让角色能在安全区交流。[Guardian Ape 资料](https://sekiro-shadows-die-twice.fandom.com/wiki/Guardian_Ape) · [原名考据](https://multilingual.com/wp-content/uploads/2023/07/217_July.pdf)
- **洋葱骑士** 在回声港给船工送便当。参考《黑暗之魂》系列卡塔利纳骑士共有的圆甲形象。昵称没有指定具体一位，以敞脸铜帽、潮间工作的叠片衣甲和青色水囊区别本作角色。[Siegmeyer](https://darksouls.fandom.com/wiki/Siegmeyer_of_Catarina) · [Siegward](https://darksouls.fandom.com/wiki/Siegward_of_Catarina)

## 回访对话

纸桥镇的 Rogier 会指向交付簿与签注。锈斑金币在图版库把旧币的渡口印记与出库抄件联系起来。雾杉镇的狮子猿会随冷却阀和回传塔的状态改变指路内容。试印后再回访，可以听到他们如何使用新路图。

洋葱骑士会在航标点亮后指向矿洞栈道。Sekiro 会从提醒回传箱旁的脚印，改为介绍穿过沙海时的补水路线。燃烬者会聊起构建机、制版所和交接。归档村的火防会在报告交付后谈及归档与旅店留灯。

## 图集和提示词

通过内置 imagegen 生成一张图集，再对同一张图去除底色。导入文件位于 `assets/generated/tideward/npcs/work-order-cast.png`。图集为 4 列 × 3 行，单格 208 × 232。程序按输入顺序裁切人物，统一脚底位置，第 12 格为空。

### 生成提示词

```text
Use case: illustration-story. Asset: one production cutout sprite atlas for eleven original friendly NPCs in an office-fantasy pixel RPG called 未刊之路. Draw a 4 columns by 3 rows, perfectly regular grid on a genuine TRANSPARENT background, landscape 3:2 composition. Each cell has exactly one separate full-body cartoon person, with hands and both boots inside its own cell, centered horizontally, eye-level 3/4 front pose, a common foot baseline near the bottom of its row, and broad empty gutters. Keep at least 10% padding clear on all four sides of every cell. Cell twelve is wholly transparent. No grid lines, boxes, scenery, type, logos, numbers, floor, border or opaque background. No objects floating outside the bodies/hands. Plot each row left to right in the exact order below. Original new costumes and characters with distinct silhouettes, charming hand-placed pixel clusters, crisp dark outlines, limited amber/teal/cream palette with some complementary accents, late-1990s handheld RPG field proportions and clear expressions like small illustrated manga figurines. Faces still readable when downsized. Keep costumes designed for the office village in the game.
Row 1:
1. Rogier, friendly young atlas debugger, indigo short traveling coat with ochre trim, unusual off-center fabric cap with tiny brass compass, pale wool scarf, rolled survey paper and chalk, charcoal boots.
2. Heide, tall harbor beacon keeper, slate teal waterproof coat under silver half-armor, cream scarf and open-faced arched weather helmet, carries a brass pilot lantern with glass panes, visible face.
3. Rhode, round slate-blue anthropomorphic cat producer with a neat cream muzzle, terracotta blazer and seafoam neckerchief, takes notes with a pencil on a small work-order board, compact humanlike limbs.
4. Rusted Gold Coin, middle-aged human curio restorer in ochre vest over dark olive sleeves, warm brown skin, bicolor glasses, holds a single large copper-green coin and wears cloth working gloves.
Row 2:
5. Rya, quiet young village route leader, auburn side braid, cream blouse under short sage travel cape, braided-cord leaf pin on shoulder, holds a folded survey map and wears short hiking boots.
6. Moon Presence, human QA engineer, dark bob haircut, plum hoodless travel jacket with cranberry crescent lapel pin and a single yellow sleeve band, carries a small tester with a moon-shaped dial and has observant expression.
7. Sekiro, quiet human forest courier with light straw traveling hat with subtle twin upturned corners, off-white overshirt, navy trousers and left brass measuring prosthesis, carries a small blue water flask, no combat pose.
8. Ember, mine machine technician, charcoal-padded work suit with ochre stitching, round liftable bronze visor lifted above visible face, short rolled-up slate sleeve, carries a little red-orange inspection lamp.
Row 3:
9. Fire Keeper, kind female evening lamplighter, chin-length charcoal hair, plain dark blue dress and wine apron, narrow pale fabric eye veil and square amber oil lamp, friendly upright posture.
10. Guardian Ape, broad, friendly cream-furred anthropomorphic gorilla bridge rigger, no wounds, peach face with humorous eyebrows, dark green belt and russet work vest, both hands supporting a tidy coil of rope.
11. Onion Knight, round friendly human wharf courier with overlapping scalloped semicircular tide plates, dome cap in copper and pale steel with a large open face, light mittens, sea-green flask, gentle stout stance.
12. Empty transparent cell.
These are original inhabitants of a paper-map village, influenced by broad archetypes of magic mapmakers, marine watchkeepers, vintage tools, night sky and heroic silhouettes. Do not copy commercial game costume details or any existing image. Render clean, authentic pixel artwork with generous boundary space.
```

### 透明背景处理提示词

```text
Use case: background-extraction. Input image 1 is the exact 4-column by 3-row sprite sheet to edit. Remove only the gray gradient backdrop, every cast shadow, the gray texture in the spaces between silhouettes, and every pixel in the unused bottom-right cell. Produce actual PNG alpha. Empty pixels and all cell gutters must be fully transparent with alpha 0. Inside each of the eleven pixel-art characters the color and opacity should be solid and preserved. Keep identical 1536 by 1024 canvas framing, count, ordering, dimensions, positions, feet, small costume details, palette, objects held by each NPC and clear black outlines. Keep transparent gaps between legs and limbs. All characters must remain complete within their original cells. No new scene, glow, vignette, white, gray, checkerboard pattern, outline or drop shadow outside the artwork. This is a game-engine cutout atlas.
```

