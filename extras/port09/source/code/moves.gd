extends RefCounted
# All timings are authored at 60 Hz. [clip, length, strike, power, cancel, reach, hit-stop, sound, reaction, wind, height]
const GROUND_DROP = ["GroundBreak",52,24,2.40,36,1.79,.115,"crush","Crush",16,.24]
const TABLE = {
	1:["Press",28,9,1.0,17,1.57,.046,"jab","Jab",5,1.28],
	2:["Shear",32,11,1.1,20,1.61,.056,"hook","Hook",7,1.30],
	3:["A3",44,12,.65,25,1.61,.057,"body","Crush",7,1.05],
	4:["Hammer",60,26,2.40,39,1.79,.115,"crush","Crush",18,1.04],
	5:["R",38,8,1.55,22,2.05,.084,"counter","Hook",4,1.35],
	6:["Rise",36,11,1.0,20,2.05,.076,"launch","AirLift",7,1.3],
	7:["Aerial",34,8,.6,23,2.05,.042,"air1","AirCombo",4,1.24],
	8:["Dive",42,14,1.60,28,2.05,.071,"dive","AirSpike",8,1.04],
	9:["Chase",30,14,.60,19,2.05,.056,"chase","AirCombo",8,1.14],
	10:["Reap",48,21,4.00,32,2.05,.057,"ko","Crush",12,1.08],
	11:["K1",30,10,.8,18,1.82,.044,"low","Sweep",6,.49],
	12:["K2",39,15,1.0,25,1.82,.069,"high","Whip",11,1.34],
	13:["K3",45,19,1.15,28,1.82,.094,"kick","Drive",15,1.01],
	14:["Finish",52,13,.55,37,1.82,.039,"high","Wheel",9,1.07],
	15:["Rush",39,15,.75,21,1.82,.063,"kick","Drive",11,1.05]
}
const LINKS = {
	1:{"P":2,"K":12,"F":6}, 2:{"P":3,"K":13,"F":6},
	11:{"K":12,"P":2,"F":6}, 12:{"K":13,"P":4,"F":6},15:{"P":2,"K":12,"F":6},
	6:{"F":9,"P":7,"K":8}, 9:{"P":7,"K":8},7:{"K":8}
}
# Physical face buttons always keep their type. Columns: light punch,
# heavy punch, light kick, heavy kick. Pick the next stance at handoff.
const CHAINS = {
	1:[2,4,12,14], 2:[3,4,13,14], 3:[1,4,12,14], 4:[1,4,11,14],
	5:[2,4,13,14], 10:[1,4,11,14], 11:[2,4,12,14], 12:[1,4,13,14],
	13:[2,4,11,14], 14:[1,4,11,14], 15:[2,4,12,14]
}
const BRIDGES = {
	"4:11":"SweepFromHammer","4:14":"WheelFromHammer","14:1":"JabFromWheel",
	"14:4":"HammerFromWheel","13:2":"HookFromThrust","3:12":"K2FromBurst",
	"1:12":"K2FromJab","15:12":"K2FromKnee","2:13":"K3FromHook",
	"11:2":"HookFromLow","15:2":"HookFromKnee","12:4":"HammerFromHigh"
}
static func clip(prev:int,move:int)->String:
	return BRIDGES.get("%d:%d"%[prev,move],TABLE[move][0])
