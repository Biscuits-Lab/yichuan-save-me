extends Control
## Live portraits and hero strips share the six-second time stop clock.
const SALVO_DURATION:=.4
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
	if kind>1 and execution.open(kind):
		mode=kind
	else:
		mode=1
		salvo.open()
	show()
	set_process(true)

func _process(_delta:float):
	var flight=salvo.game.flight
	var seconds:float=flight.elapsed-flight.FINALE_AT
	if not flight.active or not flight.finale or seconds>=execution.DURATION+SALVO_DURATION:
		clear()
		return
	if mode>1:
		if execution.update(seconds):return
		play(1)
	salvo.frame(clampf((seconds-execution.DURATION)/SALVO_DURATION,0.,1.))
