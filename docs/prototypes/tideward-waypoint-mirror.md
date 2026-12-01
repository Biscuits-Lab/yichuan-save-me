# 传送阵圆镜

镜框图 `assets/generated/tideward/waypoint-mirror-frame.png` 由内置 ImageGen 生成。输入是确认的圆镜原型与游戏内传送点小图 `assets/generated/tideward/waypoint.png`。镜框以 RGBA 导入，玻璃内的地图取自游戏场景。

## 镜框生成提示词

```text
Use case: precise-object-edit. Extract the approved teleport mirror UI's physical frame as one finished, transparent game overlay sprite. Reference 1 is the approved two-state UI. Use its TOP mirror as the asset to edit. Reference 2 is the original small in-world pixel sprite and guides the rim and stone feet. Output a single centered front-facing upright circular frame and low stone plinth on a true transparent RGBA canvas. NO user interface or diagram around it. Preserve the approved turquoise metal rim, its teal luminous inset line with natural worn edges, the bronze bottom mounts and low, horizontal, rough grey stone step. Preserve the crafted illustrated pixel RPG look of the screenshot at its original clarity. The rim is a true circle, not an ellipse. Keep the narrow rim profile and the low base, use a few moss pixels on the stone. No long handle. Smooth, light edge highlights only, no luminous halo outside. Keep the frame large on the canvas with small transparent padding and do not clip any pixels.

Completely remove the map picture, the entire glass, its reflections, background, text, plaques, navigation buttons, all UI ornaments, and all scenery. Critically, make the circular aperture a genuinely EMPTY TRANSPARENT alpha hole, where another live texture can be placed in game. The aperture occupies at least about 86% of the width of the outer circle. BOTH the exterior and the interior hole must have actual zero alpha. Do not paint black, white, teal or a checkerboard through the aperture. No enclosed tint or glass, no text, no forest, no props beyond the faithful frame and stone base. The only visible pixels are the rim, the two short paired mounts and the stone plinth. One asset, orthographic, perfectly circular aperture as seen from straight ahead, with crisp natural pixel art edges.
```
