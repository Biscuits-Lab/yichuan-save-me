extends "res://scripts/tideward_ui.gd"

const World = preload("res://scripts/tideward_world.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")
const Atlas = preload("res://scripts/sprite_atlas.gd")
const Panels = preload("res://scripts/tideward_panels.gd")
const PetPanels = preload("res://scripts/tideward_pet_panels.gd")
const FusionPanel = preload("res://scripts/tideward_fusion_panel.gd")
const RecruitFolio = preload("res://scripts/tideward_recruit_folio.gd")
const Counter = preload("res://scripts/tideward_shop_counter.gd")
const CoopShed = preload("res://scripts/tideward_coop_shed.gd")
const FarmPanel = preload("res://scripts/tideward_farm_panel.gd")
const FarmField = preload("res://scripts/tideward_farm_field.gd")
const MapPanel = preload("res://scripts/tideward_map_panel.gd")
const WaypointPanel = preload("res://scripts/tideward_waypoint_panel.gd")
const WaypointFx = preload("res://scripts/tideward_waypoint_fx.gd")
const RecoveryPanel = preload("res://scripts/tideward_recovery_panel.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const FogfirGrass = preload("res://scripts/tideward_fogfir_grass.gd")
const CanopyVisibility = preload("res://scripts/tideward_fogfir_canopy_visibility.gd")
const RelayMirrorFx = preload("res://scripts/tideward_relay_mirror_fx.gd")
const CoastBridge = preload("res://scripts/tideward_coast_bridge.gd")
const CoastEnvironment = preload("res://scripts/tideward_coast_environment.gd")
const OfficeA03 = preload("res://scripts/tideward_research_office_a03.gd")
const COAST_CONTACTS = preload("res://assets/generated/tideward/map_kit/coast_b01_p22/shore-contacts.png")
const BRIDGE_CONTACT = preload("res://assets/generated/tideward/map_kit/coast_b01_p22/bridge-contact.png")
const BRIDGE_CAST = preload("res://assets/generated/tideward/map_kit/coast_b01_p22/bridge-cast.png")
const FieldArt = preload("res://scripts/tideward_field_art.gd")
const ENCOUNTER_INK = preload("res://assets/generated/tideward/encounter/ink-wipe.png")
const INK_CELL := Vector2(480, 270)
const INK_COLUMNS := 6
const INK_FRAMES := 24
const EnvironmentAnimation = preload("res://scripts/tideward_environment_animation.gd")
const MapMotion = preload("res://scripts/tideward_map_motion.gd")
const MapLayout = preload("res://scripts/tideward_map_layout.gd")
var scene_repaint := preload("res://scripts/tideward_scene_repaint.gd").new()
const FIELD_WIDTH := 700.0
const BOUNDARY_SHADE := Color("171511")
const FIELD_MAX_HEIGHT := 456.0
const ROAD_CAMERA_BLEND_RADIUS := 120.0
const HERO_WALK_FRAME_DISTANCE := 14.0
const HERO_WALK_ROWS := {
	Vector2i.RIGHT: 0, Vector2i.UP: 1, Vector2i.LEFT: 2, Vector2i.DOWN: 3,
	Vector2i(-1, -1): 4, Vector2i(-1, 1): 5, Vector2i(1, -1): 6, Vector2i(1, 1): 7,
}
const PET_WALK_FRAME_DISTANCE := 12.0
const MINIMAP_SIZE := Vector2(174, 128)
const MINIMAP_CELL := 8.0
const WAYPOINT_HEIGHT := 56.0
const WAYPOINT_ART = preload("res://assets/generated/tideward/waypoint.png")
const CONTACT_SHADOW = preload("res://assets/generated/tideward/inner/contact_shadow.png")
const ARROWS := {Vector2.UP: "↑", Vector2.DOWN: "↓", Vector2.LEFT: "←", Vector2.RIGHT: "→"}
const ARENA_ART := {
	"office": preload("res://assets/generated/tideward/studio-stage.png"),
	"village": preload("res://assets/generated/tideward/forest-arena.png"),
	"forest": preload("res://assets/generated/tideward/forest-arena.png"),
	"desert": preload("res://assets/generated/tideward/desert-arena.png"),
	"coast": preload("res://assets/generated/tideward/coast-arena.png"),
	"mine": preload("res://assets/generated/tideward/mine-arena.png"),
}
const OPPONENT_FOOT_Y := {
	"office": 428.0, "village": 360.0, "forest": 360.0, "desert": 356.0, "coast": 352.0, "mine": 344.0,
	Inner.RELAY: 354.0, Inner.PRESS: 361.0,
}
const HERO_ART = preload("res://assets/generated/dungeon/hero.png")
const HERO_DIAGONALS = preload("res://assets/generated/tideward/hero-diagonal-walk.png")
const CAST_ART = preload("res://assets/generated/dungeon/cast.png")
const SERVICE_CAST = preload("res://assets/generated/tideward/interiors/service_cast.png")
const PROFILE_CAST = preload("res://assets/generated/tideward/npcs/work-order-cast.png")
const PROFILE_FRAMES := {
	"rogier": 0, "beacon": 1, "rhode": 2, "rusted_coin": 3,
	"steward": 4, "sekiro": 6, "ashen_worker": 7,
	"fire_keeper": 8, "guardian_ape": 9, "onion_knight": 10,
}
const JIAHAO_ART = preload("res://assets/generated/dungeon/jiahao.png")
const RUOYU_QA_ART = preload("res://assets/generated/tideward/npcs/ruoyu-qa.png")
const YANG_ART = preload("res://assets/generated/tideward/npcs/yang-reviewer.png")
const YANG_ACTIONS := {
	"texture": preload("res://assets/generated/tideward/npcs/yang-office-actions.png"),
	"columns": 6, "cell": Vector2(30, 34), "anchor": Vector2(15, 33),
}
const RESIDENT_ACTIONS := {
	"texture": preload("res://assets/generated/tideward/npcs/resident-field-actions.png"),
	"columns": 6, "cell": Vector2(40, 34), "anchor": Vector2(20, 33),
}
const RESIDENT_ACTION_OVERRIDES := {
	"ruoyu": {
		"texture": preload("res://assets/generated/tideward/npcs/ruoyu-qa-actions.png"),
		"columns": 6, "cell": Vector2(40, 34), "anchor": Vector2(20, 33),
	},
	"yang": YANG_ACTIONS,
	"priest": {
		"texture": preload("res://assets/generated/tideward/npcs/priest-actions.png"),
		"columns": 6, "cell": Vector2(40, 34), "anchor": Vector2(20, 33),
	},
}
const NAIWA_SIDESTEP = preload("res://assets/generated/tideward/naiwa-sidestep.png")
const FOOD_REACTIONS = preload("res://assets/generated/tideward/meal-reactions.png")
const SPRITES := {
	"moss": preload("res://assets/generated/tideward/starters/nuonuo-turtle.png"),
	"ember": preload("res://assets/generated/tideward/starters/rongrong-moth.png"),
	"tide": preload("res://assets/generated/tideward/starters/paopao-newt.png"),
	"nailong": preload("res://assets/generated/tideward/milk-dragon.png"),
	"naidan": preload("res://assets/generated/tideward/milk-egg.png"),
	"naidou": preload("res://assets/generated/tideward/milk-bean.png"),
	"niulai": preload("res://assets/generated/tideward/niulai.png"),
	"banana_cat": preload("res://assets/generated/tideward/banana-cat.png"),
	"shiba": preload("res://assets/generated/tideward/shiba.png"),
	"apple_cat": preload("res://assets/generated/tideward/apple-cat.png"),
	"gpt_princess": preload("res://assets/generated/tideward/gpt-princess.png"),
	"naiwa": preload("res://assets/generated/tideward/naiwa.png"),
	"doubao": preload("res://assets/generated/tideward/doubao.png"),
	"milk_hen": preload("res://assets/generated/tideward/milk-hen.png"),
	"milk_mouse": preload("res://assets/generated/tideward/milk-mouse.png"),
	"skate_cat": preload("res://assets/generated/tideward/skate-cat.png"),
	"maodie": preload("res://assets/generated/tideward/maodie.png"),
}
const MONSTER_SPRITES := {
	"keycap_cat": preload("res://assets/generated/tideward/monsters/keycap-cat.png"),
	"rest_capybara": preload("res://assets/generated/tideward/monsters/rest-capybara.png"),
	"cone_goose": preload("res://assets/generated/tideward/monsters/cone-goose.png"),
	"dramatic_prairie_dog": preload("res://assets/generated/tideward/monsters/dramatic-prairie-dog.png"),
	"sneeze_panda": preload("res://assets/generated/tideward/monsters/sneeze-panda.png"),
	"slice_rat": preload("res://assets/generated/tideward/monsters/slice-rat.png"),
	"pop_mouth_cat": preload("res://assets/generated/tideward/monsters/pop-mouth-cat.png"),
	"belly_seal": preload("res://assets/generated/tideward/monsters/belly-seal.png"),
	"dance_roach": preload("res://assets/generated/tideward/monsters/dance-roach.png"),
	"party_kakapo": preload("res://assets/generated/tideward/monsters/party-kakapo.png"),
	"spin_raccoon": preload("res://assets/generated/tideward/monsters/spin-raccoon.png"),
	"shout_goat": preload("res://assets/generated/tideward/monsters/shout-goat.png"),
	"wrong_way_penguin": preload("res://assets/generated/tideward/monsters/wrong-way-penguin.png"),
	"overheat_kiln": preload("res://assets/generated/tideward/monsters/overheat-kiln.png"),
	"spindle_cat": preload("res://assets/generated/tideward/monsters/spindle-cat.png"),
	"happy_cat": preload("res://assets/generated/tideward/monsters/happy-cat.png"),
	"jerry_mouse": preload("res://assets/generated/tideward/monsters/jerry-mouse.png"),
	"tom_cat": preload("res://assets/generated/tideward/monsters/tom-cat.png"),
	"moo_calf": preload("res://assets/generated/tideward/monsters/moo-calf.png"),
	Monsters.XIAOBA: preload("res://assets/generated/tideward/monsters/xiaomao-xiaoba.png"),
	Monsters.HACHIWARE: preload("res://assets/generated/tideward/monsters/hachiware-cat.png"),
	Monsters.USAGI: preload("res://assets/generated/tideward/monsters/chiikawa-usagi.png"),
	"yellow_chick": preload("res://assets/generated/tideward/monsters/yellow-chick.png"),
	"qq_yellow_face": preload("res://assets/generated/tideward/monsters/qq-yellow-face.png"),
	"elegant_penguin": preload("res://assets/generated/tideward/monsters/elegant-penguin.png"),
	"fire_fan_inspector": preload("res://assets/generated/tideward/monsters/fire-fan-inspector.png"),
	"chiikawa_cloud": preload("res://assets/generated/tideward/monsters/chiikawa-cloud.png"),
	"snow_king": preload("res://assets/generated/tideward/monsters/snow-king.png"),
	"luo_xiaohei": preload("res://assets/generated/tideward/monsters/luo-xiaohei.png"),
	"heixiu": preload("res://assets/generated/tideward/monsters/heixiu.png"),
	"loopy": preload("res://assets/generated/tideward/monsters/loopy.png"),
	"court_cockerel": preload("res://assets/generated/tideward/monsters/court_cockerel.png"),
	"fold_guard_dog": preload("res://assets/generated/tideward/monsters/fold_guard_dog.png"),
	"ink_mask_panda": preload("res://assets/generated/tideward/monsters/ink_mask_panda.png"),
	"pod_slinger": preload("res://assets/generated/tideward/monsters/pod_slinger.png"),
	"sun_lantern_bloom": preload("res://assets/generated/tideward/monsters/sun_lantern_bloom.png"),
	"wind_fan_finch": preload("res://assets/generated/tideward/monsters/wind_fan_finch.png"),
	"pebble_ponderer": preload("res://assets/generated/tideward/monsters/pebble_ponderer.png"),
	"pocket_bell_cat": preload("res://assets/generated/tideward/monsters/pocket_bell_cat.png"),
	"nightledger_mage": preload("res://assets/generated/tideward/monsters/nightledger_mage.png"),
	"trailbell_fox": preload("res://assets/generated/tideward/monsters/trailbell_fox.png"),
	"redclay_scout": preload("res://assets/generated/tideward/monsters/redclay_scout.png"),
	"rivet_automaton": preload("res://assets/generated/tideward/monsters/rivet_automaton.png"),
	"burr_hedgehog": preload("res://assets/generated/tideward/monsters/burr_hedgehog.png"),
	"buoy_otter": preload("res://assets/generated/tideward/monsters/buoy_otter.png"),
	"tiderig_hare": preload("res://assets/generated/tideward/monsters/tiderig_hare.png"),
	"gauge_froglit": preload("res://assets/generated/tideward/monsters/gauge_froglit.png"),
	"bold_brow_painter": preload("res://assets/generated/tideward/monsters/bold_brow_painter.png"),
	"snowmail_pup": preload("res://assets/generated/tideward/monsters/snowmail_pup.png"),
	"starclip_hatchling": preload("res://assets/generated/tideward/monsters/starclip_hatchling.png"),
	"ricepaper_trainee": preload("res://assets/generated/tideward/monsters/ricepaper_trainee.png"),
	"blue_quill_pupil": preload("res://assets/generated/tideward/monsters/blue_quill_pupil.png"),
	"ribbon_puppeteer": preload("res://assets/generated/tideward/monsters/ribbon_puppeteer.png"),
	"brick_bell_mole": preload("res://assets/generated/tideward/monsters/brick_bell_mole.png"),
	"petal_puff": preload("res://assets/generated/tideward/monsters/petal_puff.png"),
	"golden_morsel": preload("res://assets/generated/tideward/monsters/golden_morsel.png"),
	"apricot_courier": preload("res://assets/generated/tideward/monsters/apricot_courier.png"),
}
var field_hero_art: Dictionary
var staff_art: Dictionary = {}
var field_staff_art: Dictionary = {}
var field_pet_art: Dictionary = {}
var evolved_atlases: Dictionary = {}
var panels: RefCounted
var pet_panels: RefCounted
var fusion_panel: RefCounted
var recruit_folio: RecruitFolio
var shop_counter: Counter
var coop_shed: RefCounted
var farm_panel: RefCounted
var farm_field: RefCounted
var map_panel: RefCounted
var waypoint_panel: WaypointPanel
var recovery_panel: RecoveryPanel
var map_motion: RefCounted
var environment_animation := EnvironmentAnimation.new()
var village_environment := preload("res://scripts/tideward_village_environment.gd").new()
var canopy := CanopyVisibility.new()
var relay_gate_canopy := CanopyVisibility.new()
var office_a03 := OfficeA03.new()
var fogfir_grass: FogfirGrass
var coast_bridge: CoastBridge
var coast_environment := CoastEnvironment.new()
var relay_mirror_fx := RelayMirrorFx.new()
var _relay_visual_first_field := false
var _relay_visual_slot := ""
var field_camera := World.MAP_BOUNDS
var minimap_cache: Dictionary = {}

func _ready() -> void:
	super._ready()
	panels = Panels.new(self)
	pet_panels = PetPanels.new(self)
	fusion_panel = FusionPanel.new(self)
	recruit_folio = RecruitFolio.new(self)
	shop_counter = Counter.new(self)
	coop_shed = CoopShed.new(self)
	farm_panel = FarmPanel.new(self)
	farm_field = FarmField.new(self)
	map_panel = MapPanel.new(self)
	waypoint_panel = WaypointPanel.new(self)
	recovery_panel = RecoveryPanel.new(self)
	map_motion = MapMotion.new(self)
	field_hero_art = FieldArt.hero_sprite(HERO_ART, HERO_DIAGONALS)
	fogfir_grass = FogfirGrass.new(self)
	coast_bridge = CoastBridge.new(self)
	canopy.prepare_hero(field_hero_art)
	relay_gate_canopy.prepare_hero(field_hero_art)
	var cast := Atlas.new(CAST_ART, 4, 4)
	var keepers := Atlas.new(SERVICE_CAST, 2, 1)
	var profile_cast := Atlas.new(PROFILE_CAST, 4, 3)
	staff_art = {
		"jiahao": {"atlas": Atlas.new(JIAHAO_ART, 2, 1), "frame": 0},
		"ruoyu": {"atlas": Atlas.new(RUOYU_QA_ART, 1, 1), "frame": 0},
		"yang": {"atlas": Atlas.new(YANG_ART, 1, 1), "frame": 0, "field_cell_width": 30},
		"priest": {"atlas": Atlas.new(RESIDENT_ACTION_OVERRIDES.priest.texture, 6, 1), "frame": 0},
		"apprentice": {"atlas": cast, "frame": 0},
		"archivist": {"atlas": cast, "frame": 10},
		"map_reader": {"atlas": cast, "frame": 2},
		"lineman": {"atlas": cast, "frame": 6},
		"relay_host": {"atlas": cast, "frame": 12},
		"printer": {"atlas": cast, "frame": 4},
		"merchant": {"atlas": keepers, "frame": 0},
		"inn": {"atlas": keepers, "frame": 1},
		"dock_vendor": {"atlas": keepers, "frame": 1},
		"tide_watcher": {"atlas": cast, "frame": 10},
	}
	for id in PROFILE_FRAMES:
		staff_art[id] = {"atlas": profile_cast, "frame": PROFILE_FRAMES[id]}
	for id in staff_art:
		var staff: Dictionary = staff_art[id]
		field_staff_art[id] = FieldArt.staff_sprite(staff.atlas, staff.frame, staff.get("field_cell_width", 0))

func _draw() -> void:
	buttons.clear()
	var state: int = game.state
	if state in [game.State.DEFEAT, game.State.REWIND_REVIEW, game.State.WAYPOINT_CONFIRM, game.State.WAYPOINT_SAVED, game.State.WAYPOINT_ERROR]:
		scene_material(game.location)
		recovery_panel.draw()
		draw_menu_focus()
		return
	shop_counter.advance()
	if state == game.State.DRAW:
		recruit_folio.draw()
		return
	var at_opening_plaza: bool = state in [game.State.OPENING, game.State.STARTER]
	environment_animation.sample_clock(game.clock, at_opening_plaza or state in [game.State.EXPLORE, game.State.CROSSING])
	var in_village: bool = game.location == "village" and game.room_id.is_empty()
	village_environment.enabled = environment_animation.enabled
	village_environment.tick(game.clock, at_opening_plaza or (in_village and state == game.State.EXPLORE))
	coast_environment.tick(game.clock, game.location == "coast" and game.room_id.is_empty() and game.state == game.State.EXPLORE)
	office_a03.track(game.location, game.room_id, game.player, get_process_delta_time())
	if game.location not in ["forest", "relay", "desert", "village"] or not game.room_id.is_empty() or at_opening_plaza or state in [game.State.CROSSING, game.State.SAVE_SLOTS] or game.battle_active():
		canopy.clear()
	scene_material("village" if at_opening_plaza else game.location)
	if at_opening_plaza or state == game.State.SAVE_SLOTS:
		_relay_visual_first_field = false
	if state == game.State.EXPLORE and (not _relay_visual_first_field or _relay_visual_slot != game.save_path):
		_relay_visual_first_field = true
		_relay_visual_slot = game.save_path
		# Saved, already-discovered gates are ready on their first visible frame.
		# A gate first discovered later in actual play still uses its short visual ramp.
		var discovered: bool = Inner.RELAY in game.visited or game.location == Inner.RELAY
		var surface_ready: bool = Inner.surface_link_open(Inner.PORTALS.fold_relay, game.inner_unlocked(), game.visited)
		relay_mirror_fx.seed_restored_field(surface_ready, discovered, game.clock, game.get_instance_id())
	var boundary_cut: bool = game.is_boundary_crossing()
	var fade: float = game.boundary_crossing_opacity() if boundary_cut else 0.0
	if boundary_cut and fade >= 1.0:
		# Rebase the projection while the doorway shadow is opaque.
		field_frame(World.MAP_BOUNDS, game.player)
		draw_rect(scene_bounds, BOUNDARY_SHADE)
		return
	if state == game.State.COOP:
		coop_shed.draw()
		draw_atlas_registration()
		return
	var location_name: String = game.field_name()
	if at_opening_plaza:
		var travel := 1.0
		if state == game.State.OPENING:
			travel = smoothstep(0.0, 1.2, game.clock - game.opening.started_at)
		game.OpeningScene.draw_plaza(self, travel)
	elif state == game.State.TEAM and game.menu_origin == game.State.DRAW:
		recruit_folio.backdrop()
	elif state == game.State.SAVE_SLOTS:
		draw_backdrop(ARENA_ART.office, scene_bounds, 35)
	elif game.battle_active():
		draw_battle_scene()
	elif state == game.State.CROSSING:
		if boundary_cut:
			draw_exploration(true)
		else:
			draw_crossing()
	else:
		draw_exploration(state in [game.State.EXPLORE, game.State.ENCOUNTER, game.State.FIELD_RETURN, game.State.WORLD_MAP])

	if game.field_book_active():
		draw_field_hud(location_name, false)
		buttons.clear()
		draw_rect(scene_bounds, Color(Color("100f0a"), 0.37 * pet_panels.book_shade()))
		pet_panels.draw_book()
		draw_menu_focus()
		return

	if state in [game.State.READ_BOOK, game.State.OBSERVATIONS]:
		draw_rect(scene_bounds, Color("100f0a32"))
	elif state == game.State.WORLD_MAP:
		draw_field_hud(location_name)
		buttons.clear()
		draw_rect(scene_bounds, Color(Color("132217"), .75 * map_panel.compositor.shade()))
	elif state in [game.State.STARTER, game.State.SAVE_SLOTS, game.State.TEAM, game.State.CARRY, game.State.BAG, game.State.ITEM_USE, game.State.FUSION, game.State.PAUSE, game.State.RESTART, game.State.WAYPOINT, game.State.ECHO_SPRING]:
		draw_rect(scene_bounds, Color("100f0a5e"))
	if state in [game.State.CARRY, game.State.BAG, game.State.ITEM_USE] and not game.battle_active():
		draw_follower_list(Vector2(scene_bounds.position.x + 22, scene_bounds.end.y - 19), false)
	match state:
		game.State.SAVE_SLOTS: panels.save_slots()
		game.State.OPENING: game.opening.draw_dialogue(self)
		game.State.STARTER: panels.starters()
		game.State.TEAM: panels.team()
		game.State.CARRY: panels.carried_party()
		game.State.WORLD_MAP: map_panel.draw()
		game.State.WAYPOINT: waypoint_panel.draw()
		game.State.BAG: pet_panels.pack_battle()
		game.State.ITEM_USE: pet_panels.item_use()
		game.State.SHOP_SERVICES: game.dialogue.draw_shop_question()
		game.State.SHOP: panels.shop()
		game.State.FUSION: fusion_panel.draw()
		game.State.FARM_TRADE: farm_panel.trade()
		game.State.TRADE_CONFIRM: shop_counter.confirmation()
		game.State.INN_SERVICE: panels.inn_register()
		game.State.ECHO_SPRING: panels.echo_spring()
		game.State.READ_BOOK: panels.record_book()
		game.State.OBSERVATIONS: panels.observations()
		game.State.DIALOGUE:
			if game.save_failed:
				draw_notice()
			game.village_fx.draw_notice(self, {})
		game.State.SURFACE_CLEAR:
			if not game.dialogue.presenting():
				panels.surface_clear()
			game.village_fx.draw_notice(self, {})
		game.State.PAUSE, game.State.RESTART: panels.pause(state == game.State.RESTART)
		game.State.ENCOUNTER, game.State.FIELD_RETURN:
			draw_field_hud(location_name)
			if state == game.State.ENCOUNTER:
				draw_encounter_cue()
			draw_encounter_ink()
			buttons.clear()
			return
		game.State.BATTLE, game.State.BATTLE_CLOSING:
			draw_battle_hud()
			if state == game.State.BATTLE_CLOSING or game.encounter_reveal_until > 0.0:
				draw_encounter_ink()
				buttons.clear()
				return
		game.State.CROSSING:
			draw_field_hud(location_name)
			if boundary_cut:
				draw_boundary_shadow(fade)
			return
		game.State.DOORWAY:
			var progress := clampf((game.clock - game.door_started) / game.door_duration, 0.0, 1.0)
			var darkness := smoothstep(0.0, 1.0, 1.0 - absf(2.0 * progress - 1.0))
			var tone := Color("18192e") if game.door_duration == game.FOLD_TIME else Color("150e09")
			draw_rect(scene_bounds, Color(tone, darkness))
		game.State.EXPLORE:
			draw_field_hud(location_name)
			draw_atlas_registration()
			var shade: float = map_panel.compositor.field_shade()
			if shade > 0.0:
				draw_rect(scene_bounds, Color(Color("132217"), .75 * shade))
	draw_menu_focus()

func draw_atlas_registration() -> void:
	var elapsed: float = game.clock - game.atlas_registered_at
	if game.atlas_registration.is_empty() or elapsed >= 3.6:
		return
	var lift := 8.0 * (1.0 - smoothstep(0.0, 0.22, elapsed)) - 6.0 * smoothstep(3.15, 3.6, elapsed)
	var rect := Rect2(scene_bounds.get_center().x - 155, scene_bounds.position.y + 24 + lift, 310, 37)
	hud_plate(rect, true)
	centered("地图登记 · " + game.atlas_registration, rect, 17, TEXT, true)

func draw_boundary_shadow(opacity: float) -> void:
	var arriving: bool = game.crossing.boundary_phase == 3
	var right_edge: bool = (game.crossing.direction.x > 0.0) != arriving
	var falloff := sin(PI * opacity)
	var near := Color(BOUNDARY_SHADE, minf(1.0, opacity + 0.22 * falloff))
	var far := Color(BOUNDARY_SHADE, maxf(0.0, opacity - 0.15 * falloff))
	var left := far if right_edge else near
	var right := near if right_edge else far
	var top_left := scene_bounds.position
	var bottom_right := scene_bounds.end
	draw_polygon(PackedVector2Array([
		top_left, Vector2(bottom_right.x, top_left.y), bottom_right, Vector2(top_left.x, bottom_right.y),
	]), PackedColorArray([left, right, right, left]))

func draw_menu_focus() -> void:
	if game.pad.active or keyboard_focus:
		var focus: Dictionary = game.pad.focused(buttons, focus_context())
		if not focus.is_empty():
			var rect: Rect2 = focus.rect
			if focus.get("circular", false):
				draw_arc(rect.get_center(), rect.size.x * 0.5 - 4.0, 0.0, TAU, 96, Color("b5eed9"), 2.0, true)
			else:
				paint_focus(self, rect)

func sprite(atlas: Texture2D, frame: int, foot: Vector2, scale_factor: float, mirror: bool = false, tint: Color = Color.WHITE, rotation: float = 0.0, cell: Vector2 = Vector2(112, 88), columns: int = 4, surface: CanvasItem = null) -> void:
	var target := self if surface == null else surface
	@warning_ignore("integer_division")
	var source := Rect2(Vector2(frame % columns, frame / columns) * cell, cell)
	target.draw_set_transform(foot.round(), rotation, Vector2(-scale_factor if mirror else scale_factor, scale_factor))
	target.draw_texture_rect_region(atlas, Rect2(Vector2(-59, -75) * (cell / Vector2(112, 88)), cell), source, tint)
	target.draw_set_transform(Vector2.ZERO)

func creature_atlas(id: String, evolved: bool = false) -> Texture2D:
	if evolved and not Data.Evolution.uses_base_art(id):
		if not evolved_atlases.has(id):
			evolved_atlases[id] = load(Data.Evolution.ATLAS_DIRECTORY.path_join(id + ".png"))
		return evolved_atlases[id]
	return MONSTER_SPRITES[id] if id in MONSTER_SPRITES else SPRITES[id]

func creature_portrait(id: String, foot: Vector2, scale_factor: float, tint := Color.WHITE, evolved := false, surface: CanvasItem = null) -> void:
	var has_evolved_art := evolved and not Data.Evolution.uses_base_art(id)
	sprite(creature_atlas(id, has_evolved_art), 0 if has_evolved_art else Data.portrait_frame(id), foot, scale_factor, false, tint, 0.0, Vector2(112, 88), 4, surface)

func field_pet(id: String, frame: int, foot: Vector2, scale: float, facing: bool, light: Color, evolved := false) -> void:
	var key := id + "/evolved" if evolved else id
	if key not in field_pet_art:
		field_pet_art[key] = FieldArt.pet_sprite(creature_atlas(id, evolved))
	FieldArt.draw(self, field_pet_art[key], frame, foot, scale, light, facing)

func contact(foot: Vector2, width: float, zoom: float, opacity: float = 0.51) -> void:
	var size := Vector2(width, width * 0.33) * zoom
	var beneath := foot.round() + Vector2(1, 1)
	draw_texture_rect(CONTACT_SHADOW, Rect2(beneath - size / 2.0, size), false, Color(0.59, 0.51, 0.47, opacity))

func map_point(point: Vector2) -> Vector2:
	return project_point(point, field_camera)

func project_point(point: Vector2, camera: Rect2) -> Vector2:
	return scene_bounds.position + (point - camera.position) * (scene_bounds.size / camera.size)

func map_label(value: String, pos: Vector2, color: Color, keep_clear: Array[Rect2] = []) -> void:
	var width := ceilf(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x) + 26
	var x := clampf(pos.x - width / 2.0, scene_bounds.position.x + 6, scene_bounds.end.x - width - 6)
	var y := clampf(pos.y, scene_bounds.position.y + 6, scene_bounds.end.y - 28)
	var box := Rect2(x, y, width, 25)
	for silhouette in keep_clear:
		if silhouette.intersects(box):
			return
	hud_plate(box)
	draw_rect(Rect2(box.position + Vector2(7, 10), Vector2(4, 4)), color.lerp(BRIGHT, 0.25))
	centered(value, Rect2(box.position + Vector2(11, 0), box.size - Vector2(11, 0)), 14, BRIGHT)

func marker(value: String, point: Vector2, color: Color, label_height: float = 35.0, keep_clear: Array[Rect2] = []) -> void:
	if not field_camera.grow(12).has_point(point):
		return
	var pos := map_point(point).round()
	map_label(value, pos - Vector2(0, label_height), color, keep_clear)
	draw_rect(Rect2(pos - Vector2(3, 3), Vector2(6, 6)), BG)
	draw_rect(Rect2(pos - Vector2(2, 2), Vector2(4, 4)), color)

func staff_sprite(id: String, foot: Vector2, height: float) -> void:
	var art: Dictionary = staff_art[id]
	art.atlas.draw(self, art.frame, foot.round(), height)

func draw_map_texture(texture: Texture2D, world_rect: Rect2, camera: Rect2, viewport: Rect2 = Rect2(), clip: Rect2 = Rect2(), target: CanvasItem = null) -> void:
	var visible := world_rect.intersection(camera)
	if clip.has_area():
		visible = visible.intersection(clip)
	if not visible.has_area():
		return
	var texture_scale := texture.get_size() / world_rect.size
	var source := Rect2((visible.position - world_rect.position) * texture_scale, visible.size * texture_scale)
	var surface := viewport if viewport.has_area() else scene_bounds
	var zoom := surface.size / camera.size
	var screen_rect := Rect2(surface.position + (visible.position - camera.position) * zoom, visible.size * zoom)
	var painter: CanvasItem = self if target == null else target
	painter.draw_texture_rect_region(texture, screen_rect, source)

func draw_terrain(location: String, origin: Vector2, camera: Rect2, viewport: Rect2 = Rect2(), room_id: String = "") -> Array[Dictionary]:
	var layout := World.layout(location, room_id)
	var ground := layout.texture_rect
	ground.position += origin
	var area := location if room_id.is_empty() else room_id
	var texture := scene_repaint.ground(area, layout.texture)
	if room_id.is_empty() and not viewport.has_area() and ground.intersects(camera):
		texture = map_motion.texture_for(location, texture, game.clock, environment_animation.time if environment_animation.enabled else -1.0)
	draw_map_texture(texture, ground, camera, viewport)
	for strip in layout.road_art:
		var road: Rect2 = strip.rect
		if room_id.is_empty() and World.beyond_boundary_fade_side(location, road.get_center()):
			continue
		road.position += origin
		draw_map_texture(scene_repaint.road(strip.texture), road, camera, viewport)
	if room_id.is_empty() and ground.intersects(camera):
		match location:
			"forest":
				var turf := fogfir_grass.sample(layout, game.clock, game.state in [game.State.EXPLORE, game.State.CROSSING])
				draw_map_texture(turf, Rect2(origin, Vector2(FogfirGrass.MAP_SIZE)), camera, viewport)
			"coast":
				draw_map_texture(COAST_CONTACTS, Rect2(origin + Vector2(187, 225), Vector2(457, 114)), camera, viewport)
				var cast_bounds := Rect2(origin + Vector2(187, 224), Vector2(464, 112))
				draw_map_texture(BRIDGE_CAST, cast_bounds, camera, viewport)
				draw_map_texture(BRIDGE_CONTACT, cast_bounds, camera, viewport)
			Inner.RELAY:
				draw_inner_relay_weather(layout, origin, camera, viewport)
	if location == "village" and room_id.is_empty():
		farm_field.draw(origin, camera, viewport)
		if origin == Vector2.ZERO and not viewport.has_area() and game.state != game.State.CROSSING:
			village_environment.draw_leaves(self, camera, scene_bounds)
	elif room_id.is_empty() and not viewport.has_area():
		environment_animation.draw_ground(self, layout, location, origin, camera, scene_bounds)
	return scenery_in_view(layout, location, origin, camera, area)

func draw_inner_relay_weather(layout: MapLayout, origin: Vector2, camera: Rect2, viewport: Rect2) -> void:
	for lamp: Dictionary in layout.elements.values():
		if not lamp.id.begins_with("NightLamp"):
			continue
		var shadow: Vector2 = lamp.point + origin - Vector2(24, 11)
		draw_map_texture(relay_mirror_fx.wet_pool(), Rect2(shadow, Vector2(48, 38)), camera, viewport)
	if viewport.has_area():
		return
	# Sparse scene-space rain beneath silhouettes, not a screen overlay.
	# Keep true walking lanes and the return/activation aperture clear.
	var step := floori(game.clock * 24.0)
	for i in range(204):
		var p := Vector2(posmod(i*137 + step*3, 768), posmod(i*109 + step*14, 512))
		if p.y >= 225.0 and p.y <= 291.0:
			continue
		if p.distance_squared_to(Vector2(418.0, 348.0)) < 8100.0:
			continue
		var drop := float(i % 5)
		var start := p + origin
		var end := start + Vector2(-0.8 - drop * 0.26, 3.5 + drop * 0.62)
		if camera.has_point(start) and camera.has_point(end):
			draw_line(project_point(start, camera), project_point(end, camera), Color(0.48, 0.66, 0.80, 0.047 + drop * 0.008), 1.0, false)

func scenery_in_view(layout: MapLayout, location: String, origin: Vector2, camera: Rect2, area: String = "") -> Array[Dictionary]:
	var visible: Array[Dictionary] = []
	var local_camera := Rect2(camera.position - origin, camera.size).grow(80.0)
	var art_area := location if area.is_empty() else area
	var owns_shadows := art_area == "coast" and scene_repaint.has_registered_coast_shadows(layout.texture)
	var forest := art_area == "forest"
	for raw: Dictionary in layout.elements.values():
		if location in World.ExpeditionBook.MAPS and not game.expedition.visible_prop(raw.id): continue
		var source := canopy.render_source(raw) if forest else raw
		if source.is_empty():
			continue
		if (location == "village" and source.id.begins_with("RoadsideToOffice/")) or (location == "office" and source.id.begins_with("RoadsideToVillage/")):
			continue
		if source.texture == null or not local_camera.intersects(source.bounds):
			continue
		if source.site_id == "farm" or source.site_id.begins_with("farm_plot_"):
			continue
		if source.site_id == World.ECHO_SPRING_SITE and not World.echo_spring_present(location, game.chapter, game.inner_step):
			continue
		var item := source.duplicate()
		if item.site_id == World.WAYPOINT_SITE:
			WaypointFx.apply(item, location in game.active_waypoints, game.clock, game.dialogue.reduced_motion)
		elif item.site_id == World.ECHO_SPRING_SITE and location in game.echo_springs_used:
			item.source.position.x += item.source.size.x
		item.wind_map = art_area
		item.wind_foot = source.point
		item.point += origin
		var pose: Transform2D = item.pose
		pose.origin += origin
		item.pose = pose
		if item.draw_order == MapLayout.DrawOrder.FEET and origin == Vector2.ZERO:
			if forest:
				var tree := canopy.owner_id(item.id)
				if not tree.is_empty():
					item.fogfir_tree = tree
			elif (location in ["village", "desert"] and item.id.begins_with("ConceptCutaway")) or (location == "relay" and item.id in ["A02PineWestShelf", "A02PineMiddleShelf", "A02PineEastShelf"]):
				item.fogfir_tree = item.id
		if location == Inner.RELAY and item.id in ["RoadsideToInnerArchive/Scenery07", "RoadsideToInnerPress/Scenery03"]:
			item.relay_gate_tree = true
			item.fogfir_tree = "R14_" + item.id

		if relay_mirror_fx.matches(location, item.site_id) and game.location == location and game.room_id.is_empty():
			item.relay_mirror_blue = relay_mirror_fx.amount(location, game.portal_open(RelayMirrorFx.SITE), game.state in [game.State.EXPLORE, game.State.DOORWAY], game.clock, game.get_instance_id())
		scene_repaint.place(art_area, item, origin, owns_shadows or layout.elements.has(str(item.id) + "_cast"), visible)
	return visible

func draw_placement(item: Dictionary, camera: Rect2, viewport: Rect2 = Rect2(), target: CanvasItem = null) -> void:
	var surface := viewport if viewport.has_area() else scene_bounds
	var painter: CanvasItem = self if target == null else target
	var zoom := surface.size / camera.size
	var pos := surface.position - camera.position * zoom
	var canvas := Transform2D(Vector2(zoom.x, 0), Vector2(0, zoom.y), pos)
	var pose: Transform2D = item.pose
	var rect: Rect2 = item.rect
	var source: Rect2 = item.source
	var texture: Texture2D = item.texture
	var in_village: bool = item.get("wind_map", game.location) == "village" and game.room_id.is_empty()
	if in_village and not viewport.has_area() and game.state != game.State.CROSSING and item.tint.a > 0.0:
		var sheet: Texture2D = village_environment.tree(texture)
		if sheet != null:
			source.position.x += village_environment.frame_offset(sheet, item.id)
			texture = sheet
	if viewport.has_area():
		var bounds := pose * rect
		if not bounds.intersects(camera):
			return
		if not camera.encloses(bounds) and (not is_zero_approx(pose.x.y) or not is_zero_approx(pose.y.x)):
			draw_clipped_preview_placement(item, camera, canvas, painter)
			return
		var part := rect.intersection(pose.affine_inverse() * camera)
		if not part.has_area():
			return
		var uv_scale := source.size / rect.size
		source = Rect2(source.position + (part.position - rect.position) * uv_scale, part.size * uv_scale)
		rect = part
	var at_counter: bool = not viewport.has_area() and game.room_id == Rooms.STORE and item.id == Counter.ELEMENT
	if at_counter:
		var bounds: Rect2 = item.bounds
		var foot := map_point(Vector2(bounds.get_center().x + 1, bounds.end.y))
		var shade := Vector2(bounds.size.x * zoom.x * 1.01, 7.0 * zoom.y)
		draw_texture_rect(CONTACT_SHADOW, Rect2(foot - shade / 2.0, shade), false, Color(0.46, 0.37, 0.29, 0.59))
	painter.draw_set_transform_matrix(canvas * pose)
	if not viewport.has_area():
		var mirror_amount: float = item.get("relay_mirror_blue", 0.0)
		if mirror_amount > 0.0:
			painter.draw_texture_rect(relay_mirror_fx.texture(), rect, false, Color(1.0, 1.0, 1.0, mirror_amount))
	if viewport.has_area() or in_village or not environment_animation.draw_tree(painter, item, rect, source):
		painter.draw_texture_rect_region(texture, rect, source, item.tint)
	painter.draw_set_transform(Vector2.ZERO)
	if at_counter:
		shop_counter.draw_objects(item.bounds)

func draw_clipped_preview_placement(item: Dictionary, camera: Rect2, canvas: Transform2D, painter: CanvasItem) -> void:
	var pose: Transform2D = item.pose
	var rect: Rect2 = item.rect
	var source: Rect2 = item.source
	var texture: Texture2D = item.texture
	while texture is AtlasTexture:
		var atlas: AtlasTexture = texture
		texture = atlas.atlas
		var region := atlas.region if atlas.region.has_area() else Rect2(Vector2.ZERO, texture.get_size())
		var visible := source.intersection(Rect2(atlas.margin.position, region.size))
		if not visible.has_area():
			return
		var scale_to_rect := rect.size / source.size
		rect = Rect2(rect.position + (visible.position - source.position) * scale_to_rect, visible.size * scale_to_rect)
		source = Rect2(visible.position + region.position - atlas.margin.position, visible.size)
	# A rectangle clipped in sprite space can still cross the thumbnail after rotation or shear.
	var quad := MapLayout.transform_polygon(preview_rect_corners(rect), pose)
	var inverse := pose.affine_inverse()
	var texture_size := texture.get_size()
	for polygon in Geometry2D.intersect_polygons(quad, preview_rect_corners(camera)):
		var uv := PackedVector2Array()
		for point in polygon:
			var fraction := (inverse * point - rect.position) / rect.size
			uv.append((source.position + fraction * source.size) / texture_size)
		painter.draw_polygon(MapLayout.transform_polygon(polygon, canvas), PackedColorArray([item.tint]), uv, texture)

func preview_rect_corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])

func draw_map_preview(location: String, viewport: Rect2, camera: Rect2 = World.MAP_BOUNDS, target: CanvasItem = null, room: String = "") -> void:
	var layout := World.layout(location, room)
	var area := location if room.is_empty() else room
	draw_map_texture(scene_repaint.ground(area, layout.texture), layout.texture_rect, camera, viewport, Rect2(), target)
	if location == "village" and room.is_empty():
		farm_field.draw(Vector2.ZERO, camera, viewport, target)
	var scenery := scenery_in_view(layout, location, Vector2.ZERO, camera, room)
	scenery.sort_custom(MapLayout.draw_before)
	for item in scenery:
		draw_placement(item, camera, viewport, target)

func draw_map_backdrop(location: String, viewport: Rect2, source_y: float, target: CanvasItem = null) -> void:
	var layout := World.layout(location)
	var crop := backdrop_region(layout.texture, viewport, source_y)
	# Convert the texture crop to the coordinate space used by map scenery.
	var pixel_to_map := layout.texture_rect.size / layout.texture.get_size()
	var camera := Rect2(layout.texture_rect.position + crop.position * pixel_to_map, crop.size * pixel_to_map)
	draw_map_preview(location, viewport, camera, target)

func field_extent(indoor: bool = false, map_id: String = "") -> Vector2:
	var width := 704.0 if indoor else FIELD_WIDTH
	var location: String = game.location if map_id.is_empty() and game != null else map_id
	if not indoor and OfficeA03.applies(location, "" if game == null else game.room_id):
		width = OfficeA03.CAMERA_WIDTH
	var height := 444.0 if indoor else FIELD_MAX_HEIGHT
	var ratio := maxf(scene_bounds.size.x / width, scene_bounds.size.y / height)
	return scene_bounds.size / ratio

func field_frame(bounds: Rect2, hero: Vector2, indoor: bool = false) -> void:
	var size := field_extent(indoor)
	if indoor:
		size *= minf(1.0, minf(bounds.size.x / size.x, bounds.size.y / size.y))
	var top_left := (hero - size / 2.0).clamp(bounds.position, bounds.end - size)
	field_camera = Rect2(top_left, size)

func minimap_bounds(hero: Vector2) -> Rect2:
	var corner := Rect2(scene_bounds.end.x - MINIMAP_SIZE.x - 22.0, scene_bounds.position.y + 20.0, MINIMAP_SIZE.x, MINIMAP_SIZE.y)
	if corner.grow(30).has_point(hero) and (game == null or not OfficeA03.applies(game.location, game.room_id)):
		corner.position.y = scene_bounds.end.y - MINIMAP_SIZE.y - 85.0
	return corner

func frame_exploration_camera(location: String, room: String, hero: Vector2) -> Dictionary:
	var indoor := not room.is_empty()
	field_frame(World.layout(location, room).texture_rect, hero, indoor)
	if indoor:
		return {}
	for id in World.LOCATIONS[location].gates:
		var gate: Dictionary = World.GATES[id]
		if World.boundary_fade_gate(gate):
			continue
		var road_point := Geometry2D.get_closest_point_to_segment(hero, gate.core_edge, gate.edge)
		var weight := 1.0 - smoothstep(gate.width, ROAD_CAMERA_BLEND_RADIUS, hero.distance_to(road_point))
		if weight <= 0.0:
			continue
		var map_position := field_camera.position
		field_frame(World.passage_bounds(gate), hero)
		field_camera.position = map_position.lerp(field_camera.position, weight)
		return gate
	return {}

func draw_adjacent(gate: Dictionary, items: Array[Dictionary], actors: bool) -> void:
	if gate.is_empty() or World.boundary_fade_gate(gate):
		return
	var target: String = gate.target
	var offset: Vector2 = gate.edge - World.GATES[gate.other].edge
	items.append_array(draw_terrain(target, offset, field_camera))
	if actors:
		collect_field_staff(target, "", offset, items)

func collect_field_staff(location: String, room: String, offset: Vector2, items: Array[Dictionary], focused: String = "") -> void:
	var area: Dictionary = game.residents.area(location, room)
	var points: Dictionary = area.points
	for id in points:
		if id not in staff_art:
			continue
		var foot: Vector2 = offset + points[id].pos
		if field_camera.grow(52).has_point(foot):
			var light := FieldArt.light(location, room)
			if OfficeA03.applies(location, room):
				light *= office_a03.entity_tint(foot)
			items.append({"id": id, "point": foot, "kind": "staff", "light": light,
				"focused": id == focused, "patrol": area.actors.get(id)})

func draw_crossing() -> void:
	var crossing: Dictionary = game.crossing
	var offset: Vector2 = crossing.offset
	var progress := clampf(1.0 - game.timer / game.CROSSING_TIME, 0.0, 1.0)
	var start: Vector2 = game.player
	var finish: Vector2 = offset + crossing.arrival
	var hero := start.lerp(finish, progress)
	var gate: Dictionary = World.GATES[crossing.gate]
	field_frame(World.passage_bounds(gate), hero)
	var items := draw_terrain(game.location, Vector2.ZERO, field_camera)
	draw_adjacent(gate, items, true)
	collect_field_staff(game.location, "", Vector2.ZERO, items)
	draw_party(hero, game.gait + start.distance_to(hero), true, field_camera, items)

func draw_exploration(labels: bool) -> void:
	var location: String = game.location
	var outside: bool = game.room_id.is_empty()
	var nearby: String = game.interaction() if labels else ""
	var gate_view := frame_exploration_camera(location, game.room_id, game.player)
	if game.room_id == Rooms.STORE:
		field_camera = shop_counter.frame(field_camera)
	var items := draw_terrain(location, Vector2.ZERO, field_camera, Rect2(), game.room_id)
	draw_adjacent(gate_view, items, not gate_view.is_empty() and game.can_cross(gate_view))
	if OfficeA03.applies(location, game.room_id):
		office_a03.draw_light(self, field_camera, scene_bounds)
		for item in items:
			if item.draw_order != MapLayout.DrawOrder.GROUND:
				item.tint *= office_a03.entity_tint(item.point)
	collect_field_staff(location, game.room_id, Vector2.ZERO, items, focused_staff(nearby))
	if outside and game.wildlife.visible_map == location:
		for animal: Dictionary in game.wildlife.visible:
			if field_camera.grow(36).has_point(animal.point):
				items.append(animal)
	draw_party(game.player, game.gait, game.walking, field_camera, items)
	var area: Dictionary = game.residents.area(location, game.room_id)
	var points: Dictionary = game.field_points()
	var speaker: String = area.speaker
	var murmur := ""
	var murmur_head := Vector2.ZERO
	var keep_clear: Array[Rect2] = []
	var scale := actor_scale(field_camera, not outside)
	if labels:
		var hero_size := Vector2(27, FieldArt.PERSON_HEIGHT) * scale
		keep_clear.append(Rect2(map_point(game.player) - Vector2(hero_size.x / 2.0, hero_size.y), hero_size).grow(4.0))
		var closest_wild := {}
		var best_distance := 95.0 * 95.0
		for actor in items:
			if actor.kind != "wild" or actor.opacity < 0.99:
				continue
			var foot := map_point(actor.point)
			keep_clear.append(Rect2(foot - Vector2(16, 24) * scale, Vector2(32, 26) * scale))
			var distance: float = actor.point.distance_squared_to(game.player)
			if distance < best_distance:
				best_distance = distance
				closest_wild = actor
		for id in area.actors:
			var point: Vector2 = points[id].pos
			if field_camera.grow(20).has_point(point):
				var body := Vector2(maxf(field_staff_art[id].cell.x, 32.0), FieldArt.PERSON_HEIGHT) * scale
				keep_clear.append(Rect2(map_point(point) - Vector2(body.x / 2.0, body.y), body).grow(2.0))
		if not closest_wild.is_empty():
			var rarity := Data.rarity(closest_wild.id)
			var title := "野生 · %s　%s Lv.%d" % [Data.creature(closest_wild.id).name, rarity, closest_wild.level]
			map_label(title, map_point(closest_wild.point) - Vector2(0, 25 * scale + 27), Data.RARITY_COLORS[rarity], keep_clear)
	if labels and not speaker.is_empty() and nearby not in staff_art and not game.dialogue.presenting():
		var foot: Vector2 = points[speaker].pos
		if game.player.distance_to(foot) <= 146.0 and field_camera.grow(14).has_point(foot):
			murmur = area.actors[speaker].line
			murmur_head = map_point(foot) - Vector2(0, FieldArt.PERSON_HEIGHT * scale)
			var width: float = maxf(40.0 * scale, font.get_string_size(murmur, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 24.0)
			keep_clear.append(Rect2(murmur_head - Vector2(width / 2.0, 46), Vector2(width, 50)))
	if labels and outside and (location in World.ExpeditionBook.MAPS or location==Inner.RELAY):
		for rail: Array in World.layout(location).route_barriers:
			if field_camera.grow(30).has_point((rail[0]+rail[1])*0.5):
				draw_dashed_line(map_point(rail[0]),map_point(rail[1]),Color("ebc78d"),3.0,7.0,true)
	if labels and outside:
		if location in World.HABITAT:
			var habitat: Vector2 = World.HABITAT[location].get_center()
			if game.player.distance_to(habitat) <= 146.0:
				marker(World.WILD[location].name, habitat, World.WILD[location].color, 35.0, keep_clear)
	if labels and outside:
		for id in Monsters.bosses_by_map.get(location, []):
			var clue: Dictionary = Monsters.ROSTER[id]
			if id != nearby and game.meme_available(id) and game.player.distance_to(clue.pos) <= 105.0:
				marker(clue.clue, clue.pos, clue.color, 35.0, keep_clear)
		for id in World.LOCATIONS[location].gates:
			var gate: Dictionary = World.GATES[id]
			var point := World.gate_sign_position(location, id)
			if id == nearby or game.player.distance_to(point) > 153.0:
				continue
			var label: String = "%s  %s" % [ARROWS[gate.dir], World.LOCATIONS[gate.target].name]
			var accessible: bool = game.can_cross(gate)
			if not accessible:
				label += " · 未通行"
			marker(label, point, Color("c9e4a9") if accessible else Color("c5b7a5"), 55.0, keep_clear)
	for id in points:
		var spec: Dictionary = points[id]
		if spec.has("farm_slot") or id == "farm" and game.farm.plots[0].open:
			continue
		var label: String = spec.name
		var show_label: bool = labels and id != nearby and game.player.distance_to(spec.pos) <= 146.0
		if id == World.WAYPOINT_SITE:
			if show_label:
				map_label(label, map_point(spec.pos) - Vector2(0, waypoint_visual_height(location) * field_zoom(field_camera) + 29.0), spec.color, keep_clear)
		elif id == World.ECHO_SPRING_SITE and show_label:
			var spring: Rect2 = World.layout(location).elements[id].bounds
			map_label(label, map_point(Vector2(spec.pos.x, spring.position.y)) - Vector2(0, 28), spec.color, keep_clear)
		elif id in staff_art and field_camera.grow(14).has_point(spec.pos):
			if show_label and nearby not in staff_art and (id != speaker or murmur.is_empty()):
				var head := map_point(spec.pos) - Vector2(0, FieldArt.PERSON_HEIGHT * scale)
				map_label(label, head - Vector2(0, 34.0), spec.color, keep_clear)
		elif id not in staff_art and show_label:
			var height := 74.0 if id == "nest" else (52.0 if spec.has("room") else 35.0)
			marker(label, spec.pos, spec.color, height, keep_clear)
	if labels and game.zone == "forest" and game.clock < game.meadow_hint_until:
		map_label("靠近巡游的伙伴可进入战斗", map_point(game.player) - Vector2(0, 84), World.WILD.forest.color, keep_clear)
	if not murmur.is_empty():
		draw_murmur(murmur, murmur_head)

func draw_murmur(words: String, head: Vector2) -> void:
	var width := ceilf(font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x) + 24.0
	var x := clampf(head.x - width / 2.0, scene_bounds.position.x + 8.0, scene_bounds.end.x - width - 8.0)
	var box := Rect2(x, head.y - 45.0, width, 32.0)
	var tip_x := clampf(head.x, box.position.x + 10.0, box.end.x - 10.0)
	var tail := PackedVector2Array([Vector2(tip_x - 6, box.end.y - 2), Vector2(tip_x, box.end.y + 5), Vector2(tip_x + 6, box.end.y - 2)])
	panel(box, Color("fff2d7"), Color("624a3b"))
	draw_colored_polygon(tail, Color("fff2d7"))
	draw_polyline(tail, Color("624a3b"), 1.0)
	centered(words, box, 17, Color("392d29"))

func field_zoom(camera: Rect2) -> float:
	return scene_bounds.size.x / camera.size.x

func actor_scale(camera: Rect2, indoor: bool) -> float:
	return field_zoom(camera) * (FieldArt.INDOOR_SCALE if indoor else 1.0)

func focused_staff(nearby: String) -> String:
	match game.shop_state():
		game.State.EXPLORE: return nearby if nearby in staff_art else ""
		game.State.SHOP_SERVICES, game.State.SHOP: return game.shop_site
		game.State.INN_SERVICE: return "inn"
		game.State.FARM_TRADE: return "merchant"
		game.State.DIALOGUE: return game.note_speaker
		game.State.OBSERVATIONS: return game.interaction()
	return ""

func field_staff(id: String, foot: Vector2, scale: float, ambient: Color, focused: bool, patrol) -> void:
	contact(foot, 18.0, scale)
	if patrol != null and not focused:
		var action: int = patrol.action_frame()
		if action >= 0:
			var atlas: Dictionary = RESIDENT_ACTION_OVERRIDES.get(id, RESIDENT_ACTIONS)
			var row: int = 0 if id in RESIDENT_ACTION_OVERRIDES else patrol.row
			FieldArt.draw(self, atlas, row * atlas.columns + action, foot, scale, ambient, patrol.walking and patrol.facing_left)
			return
	var pose := FieldArt.staff_pose(id, game.clock)
	var art: Dictionary = field_staff_art[id]
	if id == "merchant" and shop_counter.serving():
		var handoff := shop_counter.handoff_phase()
		if handoff < 1.0 and patrol != null:
			foot += Vector2(1.8, 1.5) * sin(PI * handoff) * scale
			FieldArt.draw(self, RESIDENT_ACTIONS, patrol.row * 6 + mini(2, floori(handoff * 3)), foot, scale, ambient)
			return
	elif focused:
		FieldArt.draw(self, art, pose + FieldArt.STAFF_POSES, foot, scale, FieldArt.FOCUS_INK)
	FieldArt.draw(self, art, pose, foot, scale, ambient)

func draw_encounter_cue() -> void:
	var elapsed: float = game.ENCOUNTER_TIME - game.timer
	var cue := 1.0 if game.dialogue.reduced_motion else smoothstep(0.0, 0.10, elapsed)
	var head := map_point(game.player) - Vector2(0, FieldArt.PERSON_HEIGHT * actor_scale(field_camera, not game.room_id.is_empty()))
	var tip := head - Vector2(0, 7.0 + roundf(7.0 * cue))
	var size := Vector2(28, roundf(lerpf(24, 32, cue)))
	var tag := Rect2((tip - Vector2(size.x / 2.0, size.y)).round(), size)
	panel(tag, Color("f9d483"), Color("744122"))
	centered("!", tag, 20, TEXT, true)

func draw_encounter_ink() -> void:
	var cover: float = game.battle_ink_coverage()
	if cover <= 0.0:
		return
	var reduced: bool = game.dialogue.reduced_motion
	var frame := INK_FRAMES - 1 if reduced else roundi(cover * (INK_FRAMES - 1))
	var origin := Vector2(frame % INK_COLUMNS, floori(float(frame) / INK_COLUMNS)) * INK_CELL
	# Cover the whole window without stretching the circular seal on different aspect ratios.
	var scale_to_fill := maxf(scene_bounds.size.x / INK_CELL.x, scene_bounds.size.y / INK_CELL.y)
	var crop := scene_bounds.size / scale_to_fill
	var region := Rect2(origin + (INK_CELL - crop) * 0.5, crop)
	var opacity := smoothstep(0.0, 1.0, cover) if reduced else 1.0
	draw_texture_rect_region(ENCOUNTER_INK, scene_bounds, region, Color(1, 1, 1, opacity))

func draw_notice() -> void:
	if game.dialogue.presenting() and not game.save_failed:
		return
	if not game.save_failed and game.village_fx.covered_note_started == game.note_started:
		return
	var duration := clampf(4.0 + game.note.length() / 10.0, 5.0, 11.0)
	if not game.save_failed and (game.note.is_empty() or game.clock - game.note_started > duration):
		return
	var message: String = "存档写入失败。可按 F5 重试。" if game.save_failed else game.note
	var reward: String = "" if game.save_failed else game.note_reward
	var speaker: String = "" if game.save_failed else game.note_speaker
	var spec: Dictionary = Data.STAFF.get(speaker, game.field_points().get(speaker, {})) if speaker in staff_art else {}
	var portrait := not spec.is_empty()
	var food: bool = not game.save_failed and not portrait and game.food_frame() >= 0
	var detail := portrait or food or not reward.is_empty()
	var icon_space := 62.0 if portrait or food else 0.0
	var size := 16 if detail else 15
	var text_width := maxf(font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x,
		font.get_string_size(reward, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
	var width := clampf(ceilf(text_width) + icon_space + 30, 146, 560)
	var lines := paragraph(message, width - icon_space - 30, size)
	var title_height := 20.0 if portrait else 0.0
	var body_height := ceilf(lines.get_size().y)
	var reward_height := 20.0 if not reward.is_empty() else 0.0
	var height := maxf(65.0 if portrait or food else 35.0, body_height + title_height + reward_height + 16.0)
	var notice := Rect2(roundf(scene_bounds.get_center().x - width / 2.0), scene_bounds.end.y - 72.0 - height, width, height)
	if notice.grow(36).has_point(map_point(game.player)):
		notice.position.y = scene_bounds.position.y + 143.0
	hud_plate(notice, true)
	var text_pos := notice.position + Vector2(15 + icon_space, 8)
	if portrait:
		staff_sprite(speaker, notice.position + Vector2(35, notice.size.y - 8), 51.0)
		write(spec.name, text_pos, 14, GOLD, true)
	elif food:
		draw_food_reaction(Rect2(notice.position + Vector2(7, 5), Vector2(51, 55)))
	lines.draw(get_canvas_item(), text_pos + Vector2(0, title_height), RED if game.save_failed else TEXT)
	if not reward.is_empty():
		write(reward, text_pos + Vector2(0, title_height + body_height + 1), 13, GOLD)

func draw_food_reaction(rect: Rect2) -> bool:
	var frame: int = game.food_frame()
	if frame < 0:
		return false
	panel(rect, INSET)
	sprite(FOOD_REACTIONS, frame, rect.get_center() + Vector2(0, rect.size.y / 2.0 - 4.0), rect.size.y / 72.0)
	return true

static func hero_walk_frame(facing: Vector2, gait: float, moving: bool) -> int:
	var row: int = HERO_WALK_ROWS.get(Vector2i(facing.round()), 3)
	var step := (1 + int(gait / HERO_WALK_FRAME_DISTANCE)) % 4 if moving else 0
	return row * 4 + step

func draw_party(hero: Vector2, gait: float, moving: bool, camera: Rect2, people: Array[Dictionary] = []) -> void:
	var hero_frame := hero_walk_frame(game.facing, gait, moving)
	var indoor: bool = not game.room_id.is_empty()
	var scale := actor_scale(camera, indoor)
	var ambient := FieldArt.light(game.location, game.room_id)
	var on_coast: bool = game.location == "coast" and not indoor
	if on_coast:
		coast_environment.draw(self, camera, scene_bounds)
		coast_bridge.draw_wakes(camera, scene_bounds, game.clock)
	var actors: Array = people + game.followers.values() + [{"point": hero, "kind": "hero"}]
	actors.sort_custom(MapLayout.draw_before)
	var show_tree_groups: bool = game.location in ["forest", "village", "desert", "relay"] and not indoor and game.state != game.State.CROSSING
	if show_tree_groups and game.state == game.State.EXPLORE:
		# FieldArt draws from the rounded screen-space foot. Project that
		# same point and current opaque body pixels back to tree world space.
		var pixel_to_world := camera.size / scene_bounds.size
		var world_origin := camera.position + (project_point(hero, camera).round() - scene_bounds.position) * pixel_to_world
		canopy.apply(game.clock, hero_frame, hero, world_origin, pixel_to_world * scale, actors)
	var relay_gate_crossing: bool = game.location in [Inner.RELAY, Inner.PRESS, Inner.ARCHIVE] and not indoor and game.state in [game.State.EXPLORE, game.State.CROSSING]
	if relay_gate_crossing:
		var relay_silhouettes: Array = actors.filter(func(e): return e.kind == "hero" or e.has("relay_gate_tree"))
		if relay_silhouettes.size() > 1:
			var pixel_to_world := camera.size / scene_bounds.size
			var world_origin := camera.position + (project_point(hero, camera).round() - scene_bounds.position) * pixel_to_world
			# Preserve the same tree's visual history when a scrolling road swaps
			# local coordinates. Actor sampling still uses the rendered world pose.
			var tracking_hero := hero
			if game.location == Inner.PRESS:
				tracking_hero += Vector2(World.GATES.to_inner_press.edge) - Vector2(World.GATES.to_inner_relay_west.edge)
			elif game.location == Inner.ARCHIVE:
				tracking_hero += Vector2(World.GATES.to_inner_archive.edge) - Vector2(World.GATES.to_inner_relay.edge)
			relay_gate_canopy.apply(game.clock, hero_frame, tracking_hero, world_origin, pixel_to_world * scale, relay_silhouettes)
		else:
			relay_gate_canopy.clear()
	else:
		relay_gate_canopy.clear()
	var drawn_tree_groups := {}
	for actor in actors:
		var foot := project_point(actor.point, camera)
		match actor.kind:
			"hero":
				var sailing: bool = game.location == "sea" and not indoor
				if sailing:
					var hull: Texture2D = preload("res://assets/generated/tideward/expedition21/support4.png")
					var hull_size:=Vector2(44.0,44.0*hull.get_height()/hull.get_width())*scale
					draw_texture_rect(hull,Rect2(foot-Vector2(hull_size.x*0.5,hull_size.y*0.65),hull_size),false)
					foot.y-=6.0*scale
				var supported: bool = on_coast and game.state == game.State.EXPLORE and coast_bridge.draw_foot_contact(hero, foot, scale, hero_frame, camera)
				if not supported and not sailing:
					contact(foot, 18.0, scale)
				FieldArt.draw(self, field_hero_art, hero_frame, foot, scale, ambient)
				if supported:
					coast_bridge.draw_front_pier(hero, foot, hero_frame, camera)
			"staff":
				field_staff(actor.id, foot, scale, actor.light, actor.focused, actor.patrol)
			"scenery":
				if actor.has("relay_gate_tree"):
					draw_placement(relay_gate_canopy.placement(actor, {}), camera)
				elif show_tree_groups:
					var art: Dictionary = canopy.placement(actor, drawn_tree_groups)
					if not art.is_empty():
						draw_placement(art, camera)
				else:
					draw_placement(actor, camera)
			"pet":
				contact(foot, 14.0, scale, 0.42)
				var idle := fposmod(game.clock + actor.phase, 3.0)
				var step := 2 + int(actor.distance / PET_WALK_FRAME_DISTANCE + actor.phase) % 2
				var pet_frame := step if actor.moving else int(idle >= 1.2 and idle < 1.4)
				var hop: float = sin(PI * idle / 0.46) * actor.rest * 3.0 if not actor.moving and idle < 0.46 else 0.0
				var index: int = game.member_index(actor.get("member_key", actor.id))
				var evolved: bool = index >= 0 and game.party[index].get("awakened", false)
				field_pet(actor.id, pet_frame, foot - Vector2(0, hop * scale), scale, actor.mirror, ambient, evolved)
			"wild":
				var ink := ambient
				if OfficeA03.applies(game.location, game.room_id):
					ink *= office_a03.entity_tint(actor.point)
				ink.a *= actor.opacity
				var step := 2 + floori(actor.distance / PET_WALK_FRAME_DISTANCE) % 2
				var idle := int(fposmod(game.wildlife.time - actor.born, 2.6) < 0.24)
				contact(foot, 15.0, scale, 0.42 * actor.opacity)
				field_pet(actor.id, step if actor.moving else idle, foot, scale, actor.mirror, ink)

func draw_location_card(location: String, quest: Dictionary = {}) -> void:
	const INSET_X := 13.0
	const HEADER_HEIGHT := 34.0
	const LOCATION_SIZE := 19
	const TITLE_SIZE := 14
	const GOAL_SIZE := 14
	var origin := scene_bounds.position + Vector2(22, 20)
	var location_width := bold.get_string_size(location, HORIZONTAL_ALIGNMENT_LEFT, -1, LOCATION_SIZE).x
	var card := Rect2(origin, Vector2(ceilf(location_width) + INSET_X * 2, HEADER_HEIGHT))
	var quest_pos := origin + Vector2(INSET_X, HEADER_HEIGHT + 7)
	var goal_pos := quest_pos + Vector2(0, ceilf(bold.get_height(TITLE_SIZE)) + 2)
	var goal: TextParagraph
	if not quest.is_empty():
		var title_width := bold.get_string_size(quest.title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x
		card.size.x = maxf(252, maxf(card.size.x, ceilf(title_width) + INSET_X * 2))
		goal = paragraph(quest.goal, card.size.x - INSET_X * 2, GOAL_SIZE)
		card.end.y = goal_pos.y + ceilf(goal.get_size().y) + 10

	hud_plate(card, goal != null)
	if goal != null:
		var header := Rect2(origin + Vector2(2, 2), Vector2(card.size.x - 4, HEADER_HEIGHT - 2))
		panel(header, frame_ink, frame_trim)
	var location_y := roundf((HEADER_HEIGHT - bold.get_height(LOCATION_SIZE)) / 2)
	write(location, origin + Vector2(INSET_X, location_y), LOCATION_SIZE, BRIGHT, true)
	if goal != null:
		write(quest.title, quest_pos, TITLE_SIZE, GOLD, true)
		goal.draw(get_canvas_item(), goal_pos, MUTED)

func draw_field_hud(location: String, interactive := true) -> void:
	var tracked := visible_field_objective()
	draw_location_card(location, tracked)
	draw_minimap(minimap_bounds(map_point(game.player)))
	var bottom := scene_bounds.end.y - 19.0
	var left := scene_bounds.position.x + 22.0
	var follower_list := draw_follower_list(Vector2(left, bottom), interactive)
	draw_field_controls(interactive)
	if not interactive:
		return
	if game.state == game.State.CROSSING:
		buttons.clear()
		return
	draw_notice()
	var nearby: String = game.interaction()
	if not nearby.is_empty() and game.state != game.State.ENCOUNTER:
		draw_interaction(nearby, follower_list)
	game.village_fx.draw_notice(self, tracked)

func draw_field_controls(interactive: bool) -> void:
	var dock: Rect2 = pet_panels.dock()
	var pause := Rect2(dock.position.x - 97, dock.end.y - 38, 88, 38)
	hud_button(pause, "暂停", "back", game.pad.key("B", "Esc"), false, interactive)
	if interactive:
		pet_panels.draw_icon()
		if hovered(dock):
			map_label("打开背包", dock.get_center() - Vector2(16, 53), frame_trim)

func draw_follower_list(bottom_left: Vector2, interactive: bool = true) -> Rect2:
	const SLOT_WIDTH := 175.0
	const HEIGHT := 61.0
	const TRIM := 24.0
	var width := SLOT_WIDTH * Data.CARRY_LIMIT + 2.0 * TRIM
	var frame := Rect2(bottom_left - Vector2(0, HEIGHT), Vector2(width, HEIGHT))
	pet_panels.leather_rail(frame)
	var pets: Array[String] = game.following_order()
	var cell := Rect2(frame.position + Vector2(TRIM, 3), Vector2(SLOT_WIDTH, HEIGHT - 6))
	for slot in range(Data.CARRY_LIMIT):
		var hover := interactive and hovered(cell)
		if hover:
			draw_rect(cell.grow(-2), Color("fff1cf24"))
		if slot > 0:
			draw_rect(Rect2(cell.position + Vector2(0, 5), Vector2(1, cell.size.y - 10)), frame_trim.darkened(0.3))
		if slot < pets.size():
			var id := pets[slot]
			var member: Dictionary = game.party[game.member_index(id)]
			draw_follower_cell(cell, member, slot == 0)
			if interactive:
				register(cell, "inspect_follower", game.carried.find(id), false)
		else:
			centered("+", cell, 21, BRIGHT if hover else ART_MUTED, true)
			if hover:
				map_label("选择宠物", Vector2(cell.get_center().x, cell.position.y - 33), frame_trim)
			if interactive:
				register(cell, "choose_follower", slot, false)
		cell.position.x += cell.size.x
	return frame

func draw_follower_cell(rect: Rect2, member: Dictionary, leading: bool) -> void:
	var name: String = Data.member_name(member)
	var level := "Lv.%d" % member.level
	creature_portrait(member.id, Vector2(rect.position.x + 24, rect.end.y - 7), 0.52, Color.WHITE, member.get("awakened", false))
	if leading:
		draw_rect(Rect2(rect.position + Vector2(3, 6), Vector2(2, rect.size.y - 12)), frame_trim)
	write(name, rect.position + Vector2(48, 2), fitted_font_size(name, 82.0, 14, true), BRIGHT, true)
	right(level, Vector2(rect.end.x - 8, rect.position.y + 4), 12, ART_MUTED)
	write("体力 %d/%d" % [member.hp, Data.max_hp(member)], rect.position + Vector2(48, 22), 12, BRIGHT, true)
	right(health_label(member), Vector2(rect.end.x - 8, rect.position.y + 23), 11, health_ink(member, true))
	pet_hp_bar(member, Rect2(rect.position + Vector2(48, 43), Vector2(rect.size.x - 56, 5)), true)

func visible_field_objective() -> Dictionary:
	var quest: Dictionary = game.field_objective()
	if not game.room_id.is_empty() and quest.site not in game.field_points():
		return {}
	if game.location != "office":
		return quest
	var objective := "进工位找伙伴，再去试玩区找月之血姬。"
	if game.released:
		objective = "构建已通过提审。"
	elif game.qa_passed:
		objective = "月之血姬已签字。到评审室找杨梓亮。"
	elif game.party.size() >= 2:
		objective = "去试玩区入口找月之血姬验收。"
	return {"title": "办公室提审", "goal": objective}

func waypoint_visual_height(location: String) -> float:
	return WAYPOINT_HEIGHT + (20.0 if location in game.active_waypoints else 8.0)

func draw_interaction(id: String, follower_list: Rect2) -> void:
	var near_plot: int = game.field_points().get(id, {}).get("farm_slot", -1)
	if near_plot >= 0:
		draw_farm_interaction(near_plot, follower_list)
		return
	var label := interaction_label(id)
	var shortcut: String = game.pad.key("A", "E")
	var width := bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + key_width(shortcut) + 32.0
	var target: Vector2 = World.gate_sign_position(game.location, id) if id in World.GATES else (
		Monsters.ROSTER[id].pos if id in Monsters.ROSTER else game.field_points()[id].pos)
	var spot := map_point(target)
	var height := 88.0
	var reach := 42.0
	var half_width := 22.0
	if id in staff_art:
		var scale := actor_scale(field_camera, not game.room_id.is_empty())
		reach = FieldArt.PERSON_HEIGHT * scale + 4.0
		half_width = field_staff_art[id].cell.x * scale * 0.5 + 4.0
		height = maxf(height, reach + 38.0)
	elif id == World.WAYPOINT_SITE:
		reach = WAYPOINT_HEIGHT * field_zoom(field_camera)
		height = maxf(height, waypoint_visual_height(game.location) * field_zoom(field_camera) + 42.0)
		half_width = reach * WAYPOINT_ART.get_width() / (2.0 * WAYPOINT_ART.get_height())
	elif id == World.ECHO_SPRING_SITE:
		var spring: Rect2 = World.layout(game.location).elements[id].bounds
		reach = (target.y - spring.position.y) * field_zoom(field_camera)
		half_width = spring.size.x * field_zoom(field_camera) * 0.5
		height = maxf(height, reach + 40.0)
	if id == "to_village" and OfficeA03.applies(game.location, game.room_id):
		height = maxf(height, FieldArt.PERSON_HEIGHT * actor_scale(field_camera, false) + 53.0)
	var safely := scene_bounds.grow(-24.0)
	var pos := Vector2(clampf(spot.x - width / 2.0, safely.position.x, safely.end.x - width), spot.y - height)
	if pos.y < safely.position.y + 122.0:
		pos.y = spot.y + 12.0
	pos.y = minf(pos.y, safely.end.y - 80.0)
	var button_rect := Rect2(pos, Vector2(width, 35.0))
	if button_rect.intersects(follower_list):
		button_rect.position.x = follower_list.end.x + 8.0
	hud_button(button_rect, label, "interact", shortcut, true)
	var hit_area := Rect2(spot - Vector2(half_width, reach), Vector2(half_width * 2.0, reach + 5.0)).intersection(scene_bounds)
	if hit_area.has_area() and not hit_area.intersects(follower_list):
		register(hit_area, "interact", 0, false)

func draw_farm_interaction(slot: int, follower_list: Rect2) -> void:
	var prompt: Dictionary = game.farm_plot_prompt(slot)
	var bed := World.farm_bed(slot)
	var foot := map_point(bed.get_center())
	var label: String = prompt.label
	var shortcut: String = game.pad.key("A", "E") if prompt.enabled else ""
	var width := ceilf(bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) + 18.0
	if prompt.enabled:
		width += key_width(shortcut) + 9.0
	var seed_key: String = game.pad.key("R3", "Q")
	var seed_width := 50.0 + key_width(seed_key) if prompt.switch_seed else 0.0
	var total_width := width + seed_width
	var safe := scene_bounds.grow(-12.0)
	var position := Vector2(clampf(foot.x - total_width / 2.0, safe.position.x, safe.end.x - total_width),
		clampf(map_point(bed.position).y - 35.0, safe.position.y, safe.end.y - 70.0))
	if Rect2(position, Vector2(total_width, 30.0)).intersects(follower_list):
		position.x = minf(follower_list.end.x + 6.0, safe.end.x - total_width)
	var box := Rect2(position, Vector2(width, 30.0))
	hud_plate(box, prompt.enabled, prompt.enabled and hovered(box))
	button_text(box, label, shortcut, TEXT if prompt.enabled else ART_MUTED, prompt.enabled)
	if prompt.enabled:
		register(box, "farm_plot", slot, true)
		var hit_area := Rect2(map_point(bed.position), map_point(bed.end) - map_point(bed.position)).intersection(scene_bounds)
		if hit_area.has_area() and not hit_area.intersects(follower_list):
			register(hit_area, "farm_plot", slot, false)
	if prompt.switch_seed:
		var switch_rect := Rect2(box.end.x + 4.0, box.position.y, seed_width - 4.0, box.size.y)
		hud_button(switch_rect, "换种", "farm_cycle_seed", seed_key)

func interaction_label(id: String) -> String:
	if id == World.ECHO_SPRING_SITE:
		return "回声泉水 · 已取水" if game.location in game.echo_springs_used else "查看回声泉水"
	if id == World.WAYPOINT_SITE:
		return "使用传送点" if game.location in game.active_waypoints else "激活传送点"
	if id in Monsters.ROSTER:
		return "调查%s" % Monsters.ROSTER[id].clue
	if id in World.GATES:
		return "查看%s侧路标" % World.DIRECTION_NAMES[World.GATES[id].dir]
	if id in Inner.PORTALS:
		if Inner.contains(game.location):
			return "返回表世界"
		return "进入里世界" if game.portal_open(id) else "查看夹页镜"
	if game.location == "office":
		if id == "yang" and game.qa_passed and not game.released:
			return "提交评审"
		return {"rhode": "询问工单", "jiahao": "领取补给", "ruoyu": "找月之血姬验收", "yang": "与杨梓亮交谈"}[id]
	if id == "steward": return "与菈雅交谈"
	if id == "nest":
		return "进入鸡窝"
	if id == "cache" and id == World.QUEST[game.chapter].site:
		return "检查巡林回传箱"
	var spec: Dictionary = game.field_points()[id]
	if spec.has("idle") and id != World.QUEST[game.chapter].site:
		return "与%s交谈" % spec.name if spec.get("actor", false) else "查看" + spec.name
	return spec.role

func draw_minimap(rect: Rect2) -> void:
	var hovered_map := hovered(rect)
	hud_plate(rect, false, hovered_map)
	var artwork := Rect2(rect.position + Vector2(7, 7), Vector2(rect.size.x - 14, 85))
	panel(artwork, frame_ink.darkened(0.23), frame_trim.darkened(0.38))
	var location: String = game.location
	var room: String = game.room_id
	if OfficeA03.applies(location, room):
		office_a03.draw_plan(self, artwork.grow(-3), game.player)
		draw_minimap_footer(rect)
		return
	var outside := room.is_empty()
	var bounds := World.area_bounds(location, room)
	var inset := artwork.grow(-3)
	var zoom := minf(inset.size.x / bounds.size.x, inset.size.y / bounds.size.y)
	var size := (bounds.size * zoom).round()
	var viewport := Rect2((inset.get_center() - size / 2.0).round(), size)
	draw_texture_rect(minimap_texture(location, room, bounds), viewport, false)
	var target: String = game.field_objective().site
	var points: Dictionary = game.field_points()
	for id in points:
		if id == Rooms.EXIT or points[id].has("room"):
			minimap_dot(points[id].pos, bounds, viewport, Color("dfc5a7"))
		elif id in Inner.PORTALS:
			minimap_dot(points[id].pos, bounds, viewport, Color("abccff") if game.portal_open(id) else Color("9e998c"))
		elif id == World.WAYPOINT_SITE:
			minimap_dot(points[id].pos, bounds, viewport, World.WAYPOINT_COLOR if location in game.active_waypoints else Color("829e93"))
		elif id == World.ECHO_SPRING_SITE:
			minimap_dot(points[id].pos, bounds, viewport, Color("8e9282") if location in game.echo_springs_used else points[id].color)
	if outside:
		for id in World.LOCATIONS[location].gates:
			var gate: Dictionary = World.GATES[id]
			minimap_dot(World.approach(gate), bounds, viewport, Color("c5df9f") if game.can_cross(gate) else Color("9e998c"))
	if target in points:
		var quest_dot := minimap_point(points[target].pos, bounds, viewport)
		draw_rect(Rect2(quest_dot - Vector2(3, 3), Vector2(6, 6)), frame_ink.darkened(0.48))
		draw_rect(Rect2(quest_dot - Vector2(2, 2), Vector2(4, 4)), Color("ffcf66"))
	var player_dot := minimap_point(game.player, bounds, viewport)
	draw_rect(Rect2(player_dot - Vector2(3, 3), Vector2(6, 6)), BRIGHT)
	draw_rect(Rect2(player_dot - Vector2(2, 2), Vector2(4, 4)), Color("b5412b"))
	draw_minimap_footer(rect)

func draw_minimap_footer(rect: Rect2) -> void:
	map_panel.draw_hud_edge(rect)
	var footer := Rect2(rect.position + Vector2(7, 96), Vector2(rect.size.x - 14, 25))
	if OfficeA03.applies(game.location, game.room_id):
		centered("办公室平面", Rect2(footer.position, Vector2(77, 25)), 14, BRIGHT, true)
		centered("世界地图", Rect2(footer.position + Vector2(89, 0), Vector2(48, 25)), 11, BRIGHT)
		var shortcut: String = game.pad.key("RB", "M")
		var cap := key_width(shortcut)
		keycap(shortcut, Rect2(footer.end.x - cap - 1, footer.get_center().y - 10, cap, 20), BRIGHT)
	else:
		button_text(footer, "世界地图", game.pad.key("RB", "M"), BRIGHT, true)
	register(rect, "world_map", 0, false)

func minimap_point(point: Vector2, bounds: Rect2, viewport: Rect2) -> Vector2:
	var dot := viewport.position + (point - bounds.position) * (viewport.size / bounds.size)
	return dot.round().clamp(viewport.position + Vector2(4, 4), viewport.end - Vector2(4, 4))

func minimap_dot(point: Vector2, bounds: Rect2, viewport: Rect2, color: Color) -> void:
	var dot := minimap_point(point, bounds, viewport)
	draw_rect(Rect2(dot - Vector2(2, 2), Vector2(4, 4)), frame_ink.darkened(0.48))
	draw_rect(Rect2(dot - Vector2(1, 1), Vector2(2, 2)), color)

func minimap_texture(location: String, room: String, bounds: Rect2) -> Texture2D:
	var key := location if room.is_empty() else room
	if key in minimap_cache:
		return minimap_cache[key]
	var layout := World.layout(location, room)
	var cells := Vector2i((bounds.size / MINIMAP_CELL).ceil())
	var image := Image.create_empty(cells.x, cells.y, false, Image.FORMAT_RGBA8)
	var ground := scene_repaint.ground(key, layout.texture).get_image()
	var ground_cells := Vector2i((layout.texture_rect.size / MINIMAP_CELL).ceil())
	ground.resize(ground_cells.x, ground_cells.y, Image.INTERPOLATE_LANCZOS)
	var land := frame_ink.lerp(Color("68735d"), 0.50)
	var path := frame_trim.lerp(Color("f4dfb6"), 0.55)
	for y in range(cells.y):
		for x in range(cells.x):
			var point := bounds.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * (bounds.size / Vector2(cells))
			if layout.walkable(point, World.WAYPOINT_SITE):
				image.set_pixel(x, y, path)
			elif layout.texture_rect.has_point(point):
				var uv := (point - layout.texture_rect.position) / layout.texture_rect.size
				var pixel := ground.get_pixelv(Vector2i(uv * Vector2(ground_cells)))
				var tone := land.lerp(frame_trim, 0.34 * pixel.get_luminance())
				if room.is_empty() and pixel.b > pixel.r * 1.25 and pixel.g > pixel.r * 1.20:
					tone = Color("466b72").lerp(Color("759598"), pixel.get_luminance())
				image.set_pixel(x, y, tone)
	var texture := ImageTexture.create_from_image(image)
	minimap_cache[key] = texture
	return texture

func backdrop_region(art: Texture2D, rect: Rect2, source_y: float) -> Rect2:
	var art_size := art.get_size()
	var scale_factor := maxf(rect.size.x / art_size.x, rect.size.y / art_size.y)
	var size := rect.size / scale_factor
	return Rect2((art_size.x - size.x) / 2.0, clampf(source_y, 0, art_size.y - size.y), size.x, size.y)

func draw_backdrop(art: Texture2D, rect: Rect2, source_y: float) -> void:
	draw_texture_rect_region(art, rect, backdrop_region(art, rect, source_y))

func draw_battle_scene() -> void:
	var inner := Inner.contains(game.location)
	var art: Texture2D = World.layout(game.location).texture if inner else ARENA_ART[game.location]
	var arena_crop := backdrop_region(art, scene_bounds, 0.0)
	arena_crop.position.y = clampf(266.0 - arena_crop.size.y / 2.0, 0, art.get_height() - arena_crop.size.y)
	if inner:
		draw_map_preview(game.location, scene_bounds, arena_crop)
	else:
		draw_texture_rect_region(art, scene_bounds, arena_crop)
	var player: Dictionary = game.active_member()
	var opponent: Dictionary = game.enemy
	var foe := Data.creature(opponent.id)
	var enemy_y := 282.0 + (float(OPPONENT_FOOT_Y[game.location]) - 360.0) * 0.47
	var scale_factor := 2.95 if foe.get("tier", "") == "首领" else 2.65
	var enemy_foot := scene_bounds.position + (Vector2(562, enemy_y) - arena_crop.position) * (scene_bounds.size / arena_crop.size)
	var floor_spot := Vector2(192, 361) if Inner.contains(game.location) else Vector2(163, 381)
	var player_foot := scene_bounds.position + (floor_spot - arena_crop.position) * (scene_bounds.size / arena_crop.size)
	var command_height := 205.0 if Data.skill_count(player) >= 3 else 146.0
	player_foot.y = minf(player_foot.y, scene_bounds.end.y - command_height)
	if game.clock < game.encounter_reveal_until and not game.dialogue.reduced_motion:
		var arrival := smoothstep(0.0, 1.0, game.battle_ink_coverage())
		enemy_foot.x += 48.0 * arrival
		player_foot.x -= 36.0 * arrival
	if game.capture_sequence != null:
		draw_rect(scene_bounds, Color(Color("15252b"), game.capture_sequence.shade()))
		game.capture_sequence.draw_thrower(self, player_foot)
		draw_battler(player, player_foot, 0, 3.08)
		game.capture_sequence.draw(self, opponent, player_foot, enemy_foot, scale_factor)
		return
	draw_battler(opponent, enemy_foot, 1, scale_factor)
	draw_battler(player, player_foot, 0, 3.08)

func draw_battle_hud() -> void:
	var player: Dictionary = game.active_member()
	var opponent: Dictionary = game.enemy
	var foe := Data.creature(opponent.id)
	var opponent_label := "野生伙伴"
	if game.meme_battle():
		opponent_label = "%s梗怪" % foe.tier
		if game.meme_guard:
			opponent_label += " · 护盾"
	if game.inner_trial:
		opponent_label = "里世界 · 旧印版校验"
	elif game.chapter_battle:
		opponent_label = "剧情挑战"
	if game.trial_round > 0:
		opponent_label = "提审回归 %d / 2" % game.trial_round
	var top := scene_bounds.position.y + 22.0
	battle_health(player, Rect2(scene_bounds.position.x + 24.0, top, 220, 96), "出战 · 护盾" if game.partner_guard == player.id else "出战伙伴")
	battle_health(opponent, Rect2(scene_bounds.end.x - 244.0, top, 220, 96), opponent_label)
	if game.trial_round > 0:
		var tag := Rect2(scene_bounds.end.x - 185.0, top + 104.0, 161, 31)
		hud_plate(tag)
		centered("杨梓亮 · 评审", tag, 14, BRIGHT)
	if game.encounter_reveal_until == 0.0:
		draw_commands(player, opponent)
	battle_note()

func battle_note() -> void:
	var width := 511.0
	var rect := Rect2(scene_bounds.end.x - width - 24.0, scene_bounds.end.y - 111.0, width, 89)
	hud_plate(rect, true)
	var left := rect.position.x + 13.0
	if draw_food_reaction(Rect2(left, rect.position.y + 13, 56, 60)):
		left += 65.0
	var space := rect.end.x - left - 13.0
	var length := bold.get_string_size(game.battle_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var size := mini(17, maxi(13, floori(17 * space / maxf(1.0, length))))
	write(game.battle_line, Vector2(left, rect.position.y + 10), size, TEXT, true)
	draw_rect(Rect2(left, rect.position.y + 34, space, 1), frame_trim)
	text_block(game.battle_detail, Vector2(left, rect.position.y + 41), space, 14, MUTED)

func draw_battler(member: Dictionary, foot: Vector2, side: int, scale_factor: float) -> void:
	if member.hp <= 0:
		var age: float = game.clock - game.knockout_started if game.knockout_started >= 0.0 else INF
		var pose: int = game.Knockout.pose_at(member.id, age, game.dialogue.reduced_motion)
		game.Knockout.draw(self, member, pose, foot, side, scale_factor)
		draw_battle_damage(foot, side)
		return
	if side == 0 and member.id == "naiwa" and game.sidestep in [game.Sidestep.ARMED, game.Sidestep.DODGING]:
		draw_sidestep(foot, scale_factor, member.get("awakened", false))
		return
	var frame := int(game.clock * 3.0) % 2
	var tint := Color.WHITE
	var has_evolved_art: bool = member.get("awakened", false) and not Data.Evolution.uses_base_art(member.id)
	if game.anim_side == side:
		var duration: float = game.STRIKE if game.striking else game.WINDUP
		var progress := clampf(1.0 - game.timer / duration, 0.0, 1.0)
		var action: Dictionary = game.anim_action
		var sway := sin(progress * PI)
		if action.get("technique", false) and not (has_evolved_art and game.anim_move == 1):
			tint = Color.WHITE.lerp(MINT if action.kind == "heal" else GOLD, sway * 0.5)
		else:
			var row := Data.Evolution.animation_row(member.id, game.anim_move, action)
			frame = row + (2 if game.striking else 0) + mini(1, int(progress * 2))
			var direction := 1 if side == 0 else -1
			if action.get("animation", "") == "shark_cannon":
				if game.striking:
					foot.x -= (1.0 - progress) * 9.0 * direction
			else:
				var advance := (48.0 if game.anim_move == 0 else 13.0) if game.striking else -9.0
				if member.id in MONSTER_SPRITES:
					match action.get("kind", ""):
						"guard": advance = 0.0
						"element": advance *= 0.35
				foot.x += sway * advance * direction
				if game.striking:
					foot.y -= sway * 7.0
	if game.hit_side == side:
		foot.x += sin(game.timer * 44.0) * 6.0
		tint = Color("ffc4ab")
	sprite(creature_atlas(member.id, has_evolved_art), frame, foot, scale_factor, side == 0, tint)
	draw_battle_damage(foot, side)

func draw_battle_damage(foot: Vector2, side: int) -> void:
	if game.hit_side == side and game.hit_damage > 0:
		var damage_pos := foot + Vector2(-12, -145 - (1.0 - game.timer / game.STRIKE) * 24.0)
		pixel("-%d" % game.hit_damage, damage_pos + Vector2(2, 3), 18, BG)
		pixel("-%d" % game.hit_damage, damage_pos, 18, TEXT)

func draw_sidestep(foot: Vector2, scale_factor: float, evolved := false) -> void:
	var frame := 0 if game.anim_side == -1 else 1
	if game.sidestep == game.Sidestep.DODGING:
		var progress := clampf(1.0 - game.timer / game.STRIKE, 0.0, 1.0)
		var displacement := sin(progress * PI)
		frame = 2 if progress < 0.63 else 3
		foot += Vector2(-48, -14) * displacement
		var label := foot + Vector2(-28, -164)
		pixel("MISS", label + Vector2(2, 3), 16, BG)
		pixel("MISS", label, 16, GOLD)
	sprite(creature_atlas("naiwa", true) if evolved else NAIWA_SIDESTEP, frame + (12 if evolved else 0), foot, scale_factor, true)

func battle_health(member: Dictionary, rect: Rect2, caption: String) -> void:
	var spec := Data.creature(member.id)
	hud_plate(rect)
	var status := caption + (" · 已觉醒" if member.get("awakened", false) else "")
	write(status, rect.position + Vector2(10, 6), 13, ART_MUTED)
	var name := Data.member_name(member)
	var level := "%s  Lv.%d" % [spec.type, member.level]
	var level_width := font.get_string_size(level, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	write(name, rect.position + Vector2(10, 25), fitted_font_size(name, rect.size.x - 28 - level_width, 17, true), BRIGHT, true)
	right(level, rect.position + Vector2(rect.size.x - 10, 29), 14, BRIGHT)
	hp_bar(member, Rect2(rect.position + Vector2(10, 59), Vector2(rect.size.x - 20, 6)), true)
	rarity_tag(member.id, Rect2(rect.position + Vector2(10, 70), Vector2(49, 21)))
	write("%d星" % member.get("stars", 1), rect.position + Vector2(65, 71), 13, ART_MUTED)
	right("%d / %d" % [member.hp, Data.max_hp(member)], rect.end - Vector2(10, 28), 14, ART_MUTED)

func command(slot: int, label: String, detail: String, action: String, enabled: bool, highlight: bool = false, arg: int = 0) -> void:
	var row := -1 if slot >= 6 else floori(slot / 3.0)
	var rect := Rect2(scene_bounds.position.x + 24.0 + (slot % 3) * 188.0,
		scene_bounds.end.y - 138 + row * 59.0, 181.0, 52.0)
	var hover := enabled and hovered(rect)
	var strong := highlight and enabled
	hud_plate(rect, strong, hover)
	var left := rect.position.x + 10.0
	var name_color := TEXT if strong else (BRIGHT if enabled else ART_MUTED)
	var detail_color := GOLD if strong else ART_MUTED
	if not game.pad.active:
		keycap(str(slot + (2 if slot >= 6 else 1)), Rect2(left, rect.position.y + 13, 24, 24), detail_color)
		left += 31.0
	var space := rect.end.x - left - 7.0
	var length := bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var size := mini(16, maxi(12, floori(16 * space / maxf(1.0, length))))
	write(label, Vector2(left, rect.position.y + 4), size, name_color, true)
	write(detail, Vector2(left, rect.position.y + 26), 12, detail_color)
	if enabled:
		register(rect, action, arg, slot == 0)

func draw_commands(player: Dictionary, opponent: Dictionary) -> void:
	var ready: bool = game.can_act()
	var relation := Data.affinity(player.id, opponent.id)
	var effect := "克制" if relation > 1.0 else ("被抵抗" if relation < 1.0 else "属性")
	var count := Data.skill_count(player)
	for i in range(maxi(2, count)):
		var move: Dictionary = game.battle_skill(player, i, true)
		if i >= count:
			command(i, move.name, "Lv.%d 解锁" % Data.SKILL_LEVELS[Data.rarity(player.id)][0], "", false)
			continue
		var kind: String = move.get("kind", "")
		var label := "%s · %d 伤害" % [effect if kind == "element" else "物理", game.attack_damage(i)]
		var available: bool = game.skill_available(player, i, true)
		match kind:
			"guard": label = "下次承伤减半"
			"heal": label = "回复 %d · 限一次" % Data.heal_power(player) if available else ("本场已用" if game.tactics_for(player, true).heal else "体力已满")
			"focus": label = "下击 +%d · 限一次" % Data.focus_power(player) if available else "本场已用"
		if move.has("evolution"):
			if move.evolution == "brace":
				label = "架盾 · 回复 %d" % (3 + Data.Evolution.stage(player.level))
			elif move.evolution == "patch":
				label = "%d 伤害 · 回 %d" % [game.attack_damage(i), 4 + Data.Evolution.stage(player.level)]
			else:
				label = "%d 伤害 · 限一次" % game.attack_damage(i)
		command(i if i < 2 else i + 4, move.name, label, "attack", ready and available, false, i)
	var capture_blocker: String = game.recruit_blocker()
	var capture := "%d%% · 剩 %d 颗" % [game.catch_chance(), game.bag.ball] if capture_blocker.is_empty() else capture_blocker
	command(2, "投捕获球", capture, "recruit", ready and capture_blocker.is_empty(), true)
	command(3, "补给药剂", "恢复 16 · 剩 %d" % game.bag.supply, "supply", ready and game.can_use_item("supply", true))
	command(4, "换人", "选择随身伙伴", "carried", ready)
	command(5, "撤离", "回到地图" if game.can_flee() else "请打完挑战", "flee", ready and game.can_flee())
	var x := scene_bounds.end.x - 535.0
	var y := scene_bounds.end.y - 155.0
	var hint := "回合 %d" % (game.turn + 1) if ready else "回合结算中"
	if ready:
		hint = "对手起手 · " + str(game.battle_skill(opponent, game.next_enemy_skill(), false).name)
	var boosts: int = game.boosts.get(Data.member_key(player), 0)
	if boosts > 0:
		hint = "攻势提升 · 剩 %d 次攻击" % boosts
	if player.id == "naiwa" and game.sidestep == game.Sidestep.COUNTER:
		hint = "闪身反击 · 下一击加伤"
	var status := Rect2(x, y, 227, 33)
	hud_plate(status)
	centered(hint, status, 14, BRIGHT, true)
	hud_button(Rect2(x + 236, y, 125, 33), "背包", "bag", game.pad.key("X", "I"), false, ready)
	if player.id == "naiwa":
		var used: bool = game.sidestep != game.Sidestep.READY
		hud_button(Rect2(x + 369, y, 142, 33), "闪身步已用" if used else "闪身步", "sidestep", "" if game.pad.active or used else "7", false, game.can_sidestep())
