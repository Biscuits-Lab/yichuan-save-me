extends RefCounted

# Registered sprite bounds, cast mask and contact mask.
const PROPS := {
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/produce.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/produce.png", [0, 0, 128, 192], [2, 1, 124, 124], [2, 127, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/parcels.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/parcels.png", [0, 0, 146, 192], [130, 1, 124, 124], [130, 127, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/settee.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/settee.png", [0, 0, 192, 146], [258, 1, 124, 124], [258, 127, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/breakfast.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/breakfast.png", [0, 0, 192, 155], [386, 1, 124, 124], [386, 127, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/reading_desk.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/reading_desk.png", [0, 0, 176, 192], [2, 153, 124, 124], [2, 279, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/map_drawers.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/map_drawers.png", [0, 0, 192, 139], [130, 153, 124, 124], [130, 279, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/chart_cart.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/chart_cart.png", [0, 0, 180, 192], [258, 153, 124, 124], [258, 279, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/boot_bench.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/boot_bench.png", [0, 0, 187, 192], [386, 153, 124, 124], [386, 279, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/relay_bench.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/relay_bench.png", [0, 0, 191, 192], [2, 305, 124, 124], [2, 431, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/water_jars.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/water_jars.png", [0, 0, 192, 190], [130, 305, 124, 124], [130, 431, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/rope_bench.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/rope_bench.png", [0, 0, 192, 182], [258, 305, 124, 124], [258, 431, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/mining_bench.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/mining_bench.png", [0, 0, 192, 176], [386, 305, 124, 124], [386, 431, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/planters.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/planters.png", [0, 0, 192, 148], [2, 457, 124, 124], [2, 583, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/book_cart.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/book_cart.png", [0, 0, 189, 192], [130, 457, 124, 124], [130, 583, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/washstand.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/washstand.png", [0, 0, 171, 192], [258, 457, 124, 124], [258, 583, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/firewood.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/firewood.png", [0, 0, 192, 143], [386, 457, 124, 124], [386, 583, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/doorways/shop_door.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/doorways/shop_door.png", [0, 0, 250, 116], [2, 609, 124, 124], [2, 735, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/doorways/inn_door.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/doorways/inn_door.png", [0, 0, 250, 116], [130, 609, 124, 124], [130, 735, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/doorways/archive_door.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/doorways/archive_door.png", [0, 0, 250, 116], [258, 609, 124, 124], [258, 735, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/doorways/relay_door.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/doorways/relay_door.png", [0, 0, 250, 116], [386, 609, 124, 124], [386, 735, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/guest_screen.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/guest_screen.png", [0, 0, 192, 90], [2, 761, 124, 124], [2, 887, 124, 24], true],
	"res://assets/generated/tideward/map_kit/indoor_grounds/furniture/book_island.png": ["res://assets/generated/tideward/map_kit/indoor_grounds/furniture/book_island.png", [0, 0, 192, 78], [130, 761, 124, 124], [130, 887, 124, 24], true]
}
