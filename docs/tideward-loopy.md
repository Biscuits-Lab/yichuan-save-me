# 《未刊之路》Loopy

## 形象与出没地点

Loopy 是冷系传说伙伴，在野外属于精英。粉色大脸、两缕橙色头毛、深紫鼻子和一颗门牙参照 ICONIX 的动画形象。游戏里的 Loopy 系青绿短领巾，在礁石之间用桨形尾巴拨水。觉醒后换成浪纹短雨披，领口挂一盏贝壳潮灯。 [ICONIX 的 Loopy 角色介绍](https://www.iconix.co.kr/bbs/pop-character.php?idx=38&p_idx=30) · [ICONIX 联名提供的赞萌露比形象](https://static.wadiz.kr/landing/media/lupi-characters-introduce-01.9d1ae6ad.jpg)

点亮回声海湾航标后，可在潮间带遇见并捕获。归档村杂货铺的传说卡池和奶蛋也能获得 Loopy。野外刷新沿用潮间带的传说总概率，和同区的雪王、高雅人士企鹅平分该档权重。

## 招式与成长

- **桨尾拍击** 先俯身抬尾，再转身用扁尾近击。使用物理威力。
- **回潮泡浪** 先在两爪之间聚出一颗泡，再向前推出冷属性水浪。在偶数回合施放时，还能抵消下一次所受伤害的一半。
- **潮灯护岸** 升到 Lv.6 且亲自参战取得三胜后，可觉醒为潮灯 Loopy。战前可将这招装进第二格，每战能用一次。架盾时即时回 3 点体力，Lv.8 和 Lv.10 时分别提高到 4 点和 5 点。

基础体力为 28，攻击修正为 1。觉醒加 8 点体力上限、2 点攻击。额外技能沿用传说伙伴的等级和星级解锁规则。

## 动作图集

正式图集由内置 ImageGen 绘制。原形 4 列 × 3 行，觉醒形 4 列 × 4 行。每格 112 × 88 像素，脚底锚在 (59, 75)。第一行两帧待机、两帧走路。后续每行对应一招，前两帧蓄力，后两帧出招。原形和觉醒形均保持 57 像素的中立站姿高度，包括头毛。 [原形图集](../assets/generated/tideward/monsters/loopy.png) · [觉醒图集](../assets/generated/tideward/awakened/loopy.png)

### 原形生成提示词

```text
Use case: style-transfer.
Asset type: production pixel-art game sprite sheet for a Tideward coast companion named Loopy, based on the pink animation character references.
Input 1 is the ICONIX animated Loopy character introduction image, for head, body and tail proportions. Input 2 is the ICONIX collaboration image of neutral Zanmang Loopy, for the face and pink palette. Transform this animated character into newly drawn compact RPG pixel sprites with original coastal scout clothing and game actions. Preserve the unmistakable big pear-shaped pastel-pink head with rounded lower cheeks, exactly TWO very thin orange hair shoots making a fork at the crown, two small round ears with pale interiors, tiny widely-spaced black bead eyes, a prominent dark plum oval nose, ONE single wide ivory front tooth, a small mouth, a simple pink body with an oval ivory belly, short fingers and feet, and the small rounded coral-pink beaver paddle tail. The cheeks are pink, smooth and free of spots. Keep her neutral sweet, slightly surprised expression and tiny eyes, with a closed-eye smile when appropriate. The large plum nose and forked orange tuft must read at small size. Add a NEW short sea-green neckerchief with a tiny amber tide-marker clasp; keep the ivory belly visible. Keep the figure free of the references' logos, typography, head accessories and dresses.
Use warm upper-left light, crisp low-res handheld RPG pixel clusters, a thin muted plum outline, a soft salmon-pink body, and at most four flat shades per material. No 3D rendering or realism. Mild overhead three-quarter view with the nose tilted toward screen LEFT about 20 degrees so BOTH black eyes stay visible when open. Retain the exact head shape, clothing and palette across all twelve frames. Make the complete character and feet in each cell.
One transparent RGBA image, EXACTLY 4 columns by 3 rows, 12 sprites. Keep each sprite centered on its own boot/heel center and leave at least 10 percent transparent space between sprites. The same size and sole baseline in every cell. No surface, cast shadow, colored matte, border, grid, type, watermark, labels or loose particles.
Row 1 (left to right): open-eyed, sweet neutral stance; friendly squint and slightly lifted shoulders; left foot forward; right foot forward with the small coral paddle swung back. Keep the two idle poses designed for a readable portrait.
Row 2 «桨尾拍击», left to right: glance across shoulder with small paddle raised; low crouch with paddle visibly cocked upward; rotate body and sweep paddle forward toward the left at ankle height; settle after the sweep with its paddle still visible left and paws down. Two anticipation frames, two distinct strike/follow-through frames. Keep the head shape recognizable.
Row 3 «回潮泡浪», left to right: cup empty paws at chest; gather one compact pale blue bubble between paws behind the nose line; push both paws out left and cast a short water curl; open one paw left after the cast with a little turquoise foam just by its hand. Two anticipation frames and two releases. Keep every effect above the foot baseline and well inside its cell.
```

### 觉醒图集生成提示词

```text
Use case: identity-preserve.
Asset type: final transparent 16-bit RPG 4-by-4 sprite atlas of 潮灯 Loopy, the evolved version of the exact pink companion in Image 1.
Input 1 is the authoritative newly created game sprite sheet for identity and the first three rows of action references. Keep the exact smooth oversized pastel-pink pear face, TWO thin forked orange hair shoots, small round pale-inner ears, tiny widely set bead eyes, prominent dark plum oval nose, ONE single wide ivory tooth, oval ivory belly, short pink paws and feet and small smooth coral paddle tail. Maintain the same scale of face and torso, modest left-facing three-quarter angle, clean warm outlines and chunky low-res pixels. Evolve the sea-green neckerchief into an original short deep teal waterproof cape, cream wave trim and a small glowing amber seashell tide lamp clipped below the original clasp, with the oval belly and tail still visible. The cape and lamp must be present in all sixteen poses. Eyes are tiny open dots or the exact gentle smile shown in Image 1. Do not add freckles, large anime eye whites, hats, bows, fur mass or extra teeth.
ONE square sheet, EXACTLY four columns and four rows, all sixteen full body poses. Separate each cell with wide truly transparent clear margins. Keep the comparable head crown, body scale, foot root and sole baseline. All limbs, tail, mantle, tuft and small effects stay inside the cell. No surface, cast shadow, border, colored matte, labels, pixel noise, grid lines, text or watermarks. A crisp game silhouette at 22 pixels tall.
Row 1: open-eyed neutral stance with lamp clipped, happy blink and lifted shoulders, near foot steps left, far foot steps left with a short cape swing.
Row 2 «桨尾拍击»: look over shoulder and lift small coral paddle tail, crouch with tail cocked upright, sweep paddle sharply to the left at ankle height, follow through with paddle still forward and shoulders recoiled. Two wind-ups and two different releases.
Row 3 «回潮泡浪»: cup paws at chest, gather a compact ice-blue bubble, push both paws left to cast a small foamy curl, release an open paw with only the small residual foam next to it. Blue water stays above the feet; two wind-ups and two different releases.
Row 4 «潮灯护岸»: reach for her seashell lamp, raise the golden seashell lamp with both paws, plant feet and raise a visibly distinct translucent teal shell-shaped shield against the left side of her torso, brace behind the shield with feet wide and lamp lower. Two anticipation poses and two clearly different shield poses. Keep the forehead, ears, plum nose, tooth and soles easy to see.
```
