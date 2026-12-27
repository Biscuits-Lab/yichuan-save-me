extends Control
## Both openings follow gameplay frames, including scene pause and restarts.
var salvo=preload("res://code/st_salvo.gd").new()
var execution=preload("res://code/execution_panel.gd").new()
var mode:=0

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	process_mode=Node.PROCESS_MODE_PAUSABLE
	process_priority=91
	clear()

func setup(context):
	salvo.setup(context,self)
	execution.setup(context,self)

func clear():
	if mode==1:salvo.close()
	elif mode>1:execution.close()
	mode=0
	hide()
	set_process(false)

func play(kind:int):
	if kind<1 or kind>3:return
	clear()
	if kind==1:salvo.open()
	elif not execution.open(kind):
		kind=1
		salvo.open()
	mode=kind
	show()
	set_process(true)

func _process(_delta:float):
	var flight=salvo.game.flight
	if not flight.active or not flight.finale or flight.beat_in_section>=1.76:
		clear()
		return
	if mode>1:
		if execution.update():return
		play(1)
	salvo.frame(clampf((flight.beat_in_section-.86)/.90,0.,1.))
