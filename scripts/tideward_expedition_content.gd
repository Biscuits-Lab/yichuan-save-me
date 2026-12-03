extends RefCounted

# Authored expedition locations, route geometry and quest dependencies.

const MAPS := {
	"plain": {
		"name": "风梳草原",
		"index": 0,
		"size": [
			1088,
			608
		],
		"land": "歪风塔／倒伏草圈／牧人旧渡",
		"view": "林缘的塔旗向北，草浪却向东倒。爬上倒塌的风塔，远处沙丘背后会反一下白光。",
		"entry": "plain0",
		"edges": [
			[
				"plain0",
				"plain1",
				[],
				""
			],
			[
				"plain0",
				"plain4",
				[],
				"pasture"
			],
			[
				"plain4",
				"plain3",
				[],
				""
			],
			[
				"plain1",
				"plain2",
				[],
				"X1"
			],
			[
				"plain1",
				"plain3",
				[],
				""
			],
			[
				"plain3",
				"plain2",
				[],
				""
			],
			[
				"plain2",
				"plain5",
				[],
				""
			],
			[
				"plain3",
				"plain5",
				[],
				"M24"
			]
		],
		"chapter": 2,
		"barriers": [
			[
				"pasture",
				[
					207,
					397
				],
				[
					187,
					430
				]
			],
			[
				"X1",
				[
					499,
					223
				],
				[
					477,
					262
				]
			],
			[
				"M24",
				[
					763,
					229
				],
				[
					751,
					277
				]
			]
		],
		"waypoint": [
			145,
			395
		]
	},
	"oasis": {
		"name": "伏泉绿洲",
		"index": 1,
		"size": [
			1088,
			608
		],
		"land": "干井圈／半淹水市／根下暗渠",
		"view": "水市卖的是空桶，摊贩却把鱼篓悬在屋梁。先听地下敲桶声，再会明白人们为什么向下取水。",
		"entry": "oasis0",
		"edges": [
			[
				"oasis0",
				"oasis1",
				[],
				""
			],
			[
				"oasis1",
				"oasis2",
				[],
				""
			],
			[
				"oasis1",
				"oasis3",
				[],
				""
			],
			[
				"oasis2",
				"oasis4",
				[],
				""
			],
			[
				"oasis3",
				"oasis4",
				[],
				""
			],
			[
				"oasis4",
				"oasis5",
				[],
				""
			],
			[
				"oasis0",
				"oasis2",
				[],
				"X2"
			]
		],
		"chapter": 3,
		"barriers": [
			[
				"X2",
				[
					683,
					466
				],
				[
					698,
					405
				]
			]
		],
		"waypoint": [
			196,
			558
		]
	},
	"sea": {
		"name": "三标外海",
		"index": 2,
		"size": [
			1088,
			608
		],
		"land": "失声浮标／碎礁门／双影航塔",
		"view": "两座远塔在海雾里叠成一座。驶离港口半屏后它们才分开，玩家由此第一次知道船偏了。",
		"entry": "sea0",
		"edges": [
			[
				"sea0",
				"sea1",
				[],
				""
			],
			[
				"sea1",
				"sea2",
				[],
				""
			],
			[
				"sea2",
				"sea3",
				[],
				""
			],
			[
				"sea2",
				"sea4",
				[],
				""
			],
			[
				"sea0",
				"sea5",
				[],
				"M42"
			],
			[
				"sea5",
				"sea2",
				[],
				""
			],
			[
				"sea1",
				"sea4",
				[],
				"M44"
			]
		],
		"chapter": 4,
		"barriers": [
			[
				"M42",
				[
					173,
					200
				],
				[
					132,
					153
				]
			],
			[
				"M44",
				[
					475,
					161
				],
				[
					484,
					99
				]
			]
		],
		"waypoint": [
			133,
			140
		]
	},
	"ship": {
		"name": "白鹭号游轮",
		"index": 3,
		"size": [
			1088,
			608
		],
		"land": "倾斜宴会厅／船员后梯／封存夜班舱",
		"view": "白天的观光席摆满姓名牌，夜班票夹只剩温度不同的两个压痕。祝弦坚持空位也得留着。",
		"entry": "ship0",
		"edges": [
			[
				"ship0",
				"ship1",
				[],
				""
			],
			[
				"ship1",
				"ship2",
				[],
				""
			],
			[
				"ship2",
				"ship3",
				[],
				""
			],
			[
				"ship3",
				"ship4",
				[],
				""
			],
			[
				"ship4",
				"ship5",
				[],
				""
			],
			[
				"ship5",
				"ship0",
				[],
				""
			],
			[
				"ship1",
				"ship3",
				[],
				"M52"
			]
		],
		"chapter": 5,
		"barriers": [
			[
				"M52",
				[
					705,
					317
				],
				[
					644,
					331
				]
			]
		],
		"waypoint": [
			251,
			430
		]
	},
	"seabed": {
		"name": "沉钟浅海",
		"index": 4,
		"size": [
			1088,
			608
		],
		"land": "三处气室／翻砂钟架／回声缆沟",
		"view": "潜钟落底后铃声还在头顶。沿缆走到第二气室，才发现一串泥脚印逆着旧潮图的箭头。",
		"entry": "seabed0",
		"edges": [
			[
				"seabed0",
				"seabed1",
				[],
				""
			],
			[
				"seabed1",
				"seabed2",
				[],
				""
			],
			[
				"seabed2",
				"seabed3",
				[],
				""
			],
			[
				"seabed3",
				"seabed4",
				[],
				""
			],
			[
				"seabed1",
				"seabed5",
				[],
				""
			],
			[
				"seabed5",
				"seabed3",
				[],
				""
			],
			[
				"seabed2",
				"seabed4",
				[],
				""
			]
		],
		"chapter": 5,
		"barriers": [],
		"waypoint": [
			151,
			567
		]
	},
	"under": {
		"name": "黑脉地底河",
		"index": 5,
		"size": [
			1088,
			608
		],
		"land": "矿笼底站／回流码头／双孔虹吸井",
		"view": "矿工的灯向下照，水面反光却在往高处爬。第二声铃到时，原来被当作塌方的岔洞露出了系船桩。",
		"entry": "under0",
		"edges": [
			[
				"under0",
				"under1",
				[],
				""
			],
			[
				"under1",
				"under2",
				[],
				""
			],
			[
				"under0",
				"under2",
				[],
				"M62"
			],
			[
				"under2",
				"under3",
				[],
				""
			],
			[
				"under2",
				"under4",
				[],
				""
			],
			[
				"under3",
				"under5",
				[],
				""
			],
			[
				"under4",
				"under5",
				[],
				"M73"
			]
		],
		"chapter": 6,
		"barriers": [
			[
				"M62",
				[
					421,
					303
				],
				[
					388,
					250
				]
			],
			[
				"M73",
				[
					727,
					362
				],
				[
					751,
					421
				]
			]
		],
		"waypoint": [
			93,
			209
		]
	},
	"volcano": {
		"name": "赤炉火山",
		"index": 6,
		"size": [
			1088,
			608
		],
		"land": "灰阶邮路／蒸汽桥／火口红母表",
		"view": "山腰的积雪就在对面。山脚邮袋积着两层灰，最新那层却在邮戳之前落下。",
		"entry": "volcano0",
		"edges": [
			[
				"volcano0",
				"volcano1",
				[],
				""
			],
			[
				"volcano1",
				"volcano2",
				[],
				""
			],
			[
				"volcano2",
				"volcano3",
				[],
				""
			],
			[
				"volcano3",
				"volcano4",
				[],
				""
			],
			[
				"volcano4",
				"volcano1",
				[],
				""
			],
			[
				"volcano3",
				"volcano5",
				[],
				""
			],
			[
				"volcano2",
				"volcano4",
				[],
				"X6"
			]
		],
		"chapter": 7,
		"barriers": [
			[
				"X6",
				[
					475,
					413
				],
				[
					537,
					401
				]
			]
		],
		"waypoint": [
			153,
			558
		]
	},
	"snow": {
		"name": "白脊雪原",
		"index": 7,
		"size": [
			1088,
			608
		],
		"land": "顺风石列／雪埋索屋／蓝母尺",
		"view": "雪面上有一组看似去往悬崖的足迹。转到石列背风面，第二组回程脚印才显出来。",
		"entry": "snow0",
		"edges": [
			[
				"snow0",
				"snow1",
				[],
				""
			],
			[
				"snow1",
				"snow2",
				[],
				""
			],
			[
				"snow2",
				"snow3",
				[],
				""
			],
			[
				"snow3",
				"snow4",
				[],
				""
			],
			[
				"snow4",
				"snow0",
				[],
				""
			],
			[
				"snow3",
				"snow5",
				[],
				""
			],
			[
				"snow1",
				"snow3",
				[],
				"M73"
			]
		],
		"chapter": 7,
		"barriers": [
			[
				"M73",
				[
					745,
					440
				],
				[
					721,
					381
				]
			]
		],
		"waypoint": [
			129,
			511
		]
	},
	"sky": {
		"name": "云泊城",
		"index": 8,
		"size": [
			1088,
			608
		],
		"land": "吊货街／云井广场／末班索站",
		"view": "远处看像一条浮云，靠近才听到住户向下敲饭盒。所谓天空之城，是几代索工住在云层上方的悬城。",
		"entry": "sky0",
		"edges": [
			[
				"sky0",
				"sky1",
				[],
				""
			],
			[
				"sky1",
				"sky2",
				[],
				""
			],
			[
				"sky2",
				"sky3",
				[],
				""
			],
			[
				"sky3",
				"sky4",
				[],
				""
			],
			[
				"sky4",
				"sky5",
				[],
				""
			],
			[
				"sky5",
				"sky0",
				[],
				""
			],
			[
				"sky1",
				"sky3",
				[],
				"X7"
			]
		],
		"chapter": 7,
		"barriers": [
			[
				"X7",
				[
					318,
					442
				],
				[
					329,
					503
				]
			]
		],
		"waypoint": [
			157,
			350
		]
	},
	"G": {
		"name": "守灯墓地",
		"index": 9,
		"size": [
			1088,
			608
		],
		"land": "墓园与回廊",
		"view": "西侧小屋与碑廊形成第一圈，照亮碑后的船纹才开东侧两道门。正南殿门只认两份证据，殿后门落到小屋外。",
		"entry": "G0",
		"edges": [
			[
				"G0",
				"G1",
				[],
				""
			],
			[
				"G1",
				"G2",
				[
					[
						317,
						228
					]
				],
				""
			],
			[
				"G2",
				"G3",
				[
					[
						555,
						181
					]
				],
				""
			],
			[
				"G1",
				"G3",
				[
					[
						436,
						362
					]
				],
				"Y1"
			],
			[
				"G3",
				"GP",
				[
					[
						768,
						192
					]
				],
				"Y1"
			],
			[
				"G3",
				"GN",
				[
					[
						822,
						345
					]
				],
				"Y1"
			],
			[
				"G3",
				"GH",
				[
					[
						682,
						455
					]
				],
				"proofs"
			],
			[
				"G1",
				"G4",
				[],
				"Y5"
			]
		],
		"chapter": 6,
		"barriers": [
			[
				"Y1",
				[
					848,
					158
				],
				[
					831,
					85
				]
			],
			[
				"Y1",
				[
					881,
					465
				],
				[
					882,
					408
				]
			],
			[
				"proofs",
				[
					780,
					472
				],
				[
					842,
					462
				]
			],
			[
				"Y5",
				[
					216,
					290
				],
				[
					209,
					353
				]
			],
			[
				"Y1",
				[
					329,
					390
				],
				[
					360,
					335
				]
			]
		],
		"waypoint": [
			108,
			546
		]
	},
	"P": {
		"name": "午夜南瓜地",
		"index": 10,
		"size": [
			1088,
			608
		],
		"land": "井渠与遮灯瓜棚",
		"view": "田口往北是井渠，往南是遮灯棚。两种做法都能让留种棚的瓜蒂显纹。拿印后开中间田门，能从篮轨回田口。",
		"entry": "P0",
		"edges": [
			[
				"P0",
				"P1",
				[
					[
						231,
						166
					]
				],
				""
			],
			[
				"P0",
				"P2",
				[
					[
						250,
						451
					]
				],
				""
			],
			[
				"P1",
				"P3",
				[
					[
						597,
						171
					]
				],
				""
			],
			[
				"P2",
				"P3",
				[
					[
						626,
						457
					]
				],
				""
			],
			[
				"P0",
				"P3",
				[],
				"Y2"
			],
			[
				"P3",
				"P4",
				[],
				"Y2"
			]
		],
		"chapter": 6,
		"barriers": [
			[
				"Y2",
				[
					896,
					417
				],
				[
					915,
					357
				]
			],
			[
				"Y2",
				[
					218,
					374
				],
				[
					252,
					321
				]
			]
		],
		"waypoint": [
			189,
			553
		]
	},
	"N": {
		"name": "奈何桥",
		"index": 11,
		"size": [
			1088,
			608
		],
		"land": "桥面与桥腹",
		"view": "上桥能摸到靠岸一侧的油手印，桥腹能核对靴钉和缆绳的朝向。两路都在渡簿亭交证，开横缆后可以直接渡回。",
		"entry": "N0",
		"edges": [
			[
				"N0",
				"N1",
				[
					[
						238,
						190
					]
				],
				""
			],
			[
				"N0",
				"N2",
				[
					[
						263,
						444
					]
				],
				""
			],
			[
				"N1",
				"N3",
				[
					[
						651,
						190
					]
				],
				""
			],
			[
				"N2",
				"N3",
				[
					[
						645,
						448
					]
				],
				""
			],
			[
				"N0",
				"N3",
				[],
				"Y3"
			],
			[
				"N3",
				"N4",
				[],
				"Y3"
			]
		],
		"chapter": 6,
		"barriers": [
			[
				"Y3",
				[
					705,
					549
				],
				[
					739,
					500
				]
			],
			[
				"Y3",
				[
					198,
					400
				],
				[
					259,
					384
				]
			]
		],
		"waypoint": [
			159,
			441
		]
	},
	"H": {
		"name": "阎罗殿",
		"index": 12,
		"size": [
			1088,
			608
		],
		"land": "双厢合议与后门",
		"view": "可先到北厢对物或先去南席请季秋开口。她当面吹灭栗婆借来的灯，用母女熟悉的收班手势解释墓前的异样。两处都完成才可盖印，殿后门单向通回守园小屋。",
		"entry": "H0",
		"edges": [
			[
				"H0",
				"H1",
				[
					[
						236,
						177
					]
				],
				""
			],
			[
				"H0",
				"H2",
				[
					[
						223,
						455
					]
				],
				""
			],
			[
				"H1",
				"H3",
				[
					[
						645,
						177
					]
				],
				""
			],
			[
				"H2",
				"H3",
				[
					[
						647,
						451
					]
				],
				""
			],
			[
				"H3",
				"H4",
				[],
				"Y4"
			]
		],
		"chapter": 6,
		"barriers": [
			[
				"Y4",
				[
					629,
					160
				],
				[
					558,
					151
				]
			]
		],
		"waypoint": [
			579,
			526
		]
	},
	"L": {
		"name": "雾岬灯塔",
		"index": 13,
		"size": [
			1088,
			608
		],
		"land": "海岬与三叶灯室",
		"view": "从西雾泊位乘艇到码头。礁脊可见海浪推一下，百叶便闪一组，守塔人玛拉却已放下手柄。玩家校准三片百叶，看清古堡，索桥开放。",
		"entry": "L0",
		"edges": [
			[
				"L0",
				"L1",
				[
					[
						215,
						385
					]
				],
				""
			],
			[
				"L1",
				"L2",
				[
					[
						467,
						175
					]
				],
				""
			],
			[
				"L2",
				"L3",
				[
					[
						732,
						156
					]
				],
				""
			],
			[
				"L1",
				"L3",
				[
					[
						563,
						395
					],
					[
						837,
						362
					]
				],
				"W1"
			]
		],
		"chapter": 5,
		"barriers": [
			[
				"W1",
				[
					887,
					380
				],
				[
					893,
					318
				]
			]
		],
		"waypoint": [
			97,
			506
		]
	},
	"K": {
		"name": "幽灵古堡",
		"index": 14,
		"size": [
			1088,
			608
		],
		"land": "回廊与配重井",
		"view": "长廊的高窗能看见两只手，配重井能看清脚下踏板。读懂松手与制动的先后，再抬吊桥。渠门通往失落之城上层。",
		"entry": "K0",
		"edges": [
			[
				"K0",
				"K1",
				[
					[
						204,
						158
					]
				],
				""
			],
			[
				"K1",
				"K2",
				[
					[
						350,
						393
					]
				],
				""
			],
			[
				"K2",
				"K3",
				[
					[
						674,
						436
					]
				],
				""
			],
			[
				"K3",
				"K5",
				[],
				"W2"
			],
			[
				"K1",
				"K4",
				[],
				"W2"
			],
			[
				"K0",
				"K3",
				[
					[
						346,
						294
					],
					[
						616,
						296
					]
				],
				"W2"
			]
		],
		"chapter": 5,
		"barriers": [
			[
				"W2",
				[
					939,
					191
				],
				[
					879,
					153
				]
			],
			[
				"W2",
				[
					450,
					183
				],
				[
					417,
					129
				]
			],
			[
				"W2",
				[
					475,
					340
				],
				[
					416,
					362
				]
			]
		],
		"waypoint": [
			369,
			562
		]
	},
	"C": {
		"name": "失落之城",
		"index": 15,
		"size": [
			1088,
			608
		],
		"land": "高水拱廊与退水广场",
		"view": "初访只走架高的拱廊，在东、西两座刻尺取数，再开钟楼堤门。回程由钟楼升降笼落到原本淹没的广场。定下港规后开返航艇。",
		"entry": "C0",
		"edges": [
			[
				"C0",
				"C1",
				[],
				""
			],
			[
				"C1",
				"C2",
				[
					[
						392,
						160
					]
				],
				""
			],
			[
				"C1",
				"C3",
				[
					[
						330,
						372
					]
				],
				""
			],
			[
				"C2",
				"C4",
				[
					[
						707,
						154
					]
				],
				""
			],
			[
				"C3",
				"C4",
				[
					[
						666,
						328
					]
				],
				""
			],
			[
				"C1",
				"C5",
				[
					[
						290,
						474
					],
					[
						511,
						482
					]
				],
				"W4"
			],
			[
				"C5",
				"C6",
				[],
				"W4"
			]
		],
		"chapter": 5,
		"barriers": [
			[
				"W4",
				[
					864,
					204
				],
				[
					916,
					229
				]
			],
			[
				"W4",
				[
					940,
					475
				],
				[
					979,
					425
				]
			]
		],
		"waypoint": [
			114,
			315
		]
	},
	"T": {
		"name": "潮汐钟楼",
		"index": 16,
		"size": [
			1088,
			608
		],
		"land": "分层剖面与试闸台",
		"view": "从一层登上摆轮和配重层。顶层先拉停卡在开港码上的旧凸轮，观察雾岬的三闪随之消失，再改用四秒缓冲试闸。开升降笼即可下到刚露出的市集。",
		"entry": "T0",
		"edges": [
			[
				"T0",
				"T1",
				[
					[
						236,
						440
					]
				],
				""
			],
			[
				"T1",
				"T2",
				[
					[
						440,
						345
					]
				],
				""
			],
			[
				"T2",
				"T3",
				[
					[
						647,
						230
					]
				],
				""
			],
			[
				"T3",
				"T5",
				[
					[
						885,
						150
					]
				],
				"W4"
			],
			[
				"T2",
				"T4",
				[
					[
						559,
						431
					]
				],
				"W4"
			]
		],
		"chapter": 5,
		"barriers": [
			[
				"W4",
				[
					852,
					203
				],
				[
					843,
					141
				]
			],
			[
				"W4",
				[
					564,
					234
				],
				[
					613,
					195
				]
			]
		],
		"waypoint": [
			169,
			568
		]
	}
}

const SITES := {
	"plain": {
		"plain0": {
			"name": "背风沟",
			"xy": [
				140,
				365
			],
			"detail": "林缘的塔旗向北，草浪却向东倒。爬上倒塌的风塔，远处沙丘背后会反一下白光。",
			"npc": ""
		},
		"plain1": {
			"name": "歪风塔",
			"xy": [
				355,
				160
			],
			"detail": "",
			"npc": ""
		},
		"plain2": {
			"name": "牧人旧渡",
			"xy": [
				666,
				380
			],
			"detail": "",
			"npc": ""
		},
		"plain3": {
			"name": "风屏地桩",
			"xy": [
				515,
				295
			],
			"detail": "",
			"npc": ""
		},
		"plain4": {
			"name": "旧风筝",
			"xy": [
				276,
				465
			],
			"detail": "",
			"npc": "满穗"
		},
		"plain5": {
			"name": "驮道口",
			"xy": [
				950,
				200
			],
			"detail": "",
			"npc": ""
		}
	},
	"oasis": {
		"oasis0": {
			"name": "水市南棚",
			"xy": [
				174,
				535
			],
			"detail": "水市卖的是空桶，摊贩却把鱼篓悬在屋梁。先听地下敲桶声，再会明白人们为什么向下取水。",
			"npc": ""
		},
		"oasis1": {
			"name": "试水井",
			"xy": [
				381,
				529
			],
			"detail": "",
			"npc": "满穗"
		},
		"oasis2": {
			"name": "营地浮标",
			"xy": [
				392,
				347
			],
			"detail": "",
			"npc": ""
		},
		"oasis3": {
			"name": "航标浮标",
			"xy": [
				751,
				450
			],
			"detail": "",
			"npc": ""
		},
		"oasis4": {
			"name": "旁通阀",
			"xy": [
				914,
				274
			],
			"detail": "",
			"npc": ""
		},
		"oasis5": {
			"name": "驮队东门",
			"xy": [
				827,
				91
			],
			"detail": "",
			"npc": ""
		}
	},
	"sea": {
		"sea0": {
			"name": "近岸系缆台",
			"xy": [
				141,
				109
			],
			"detail": "两座远塔在海雾里叠成一座。驶离港口半屏后它们才分开，玩家由此第一次知道船偏了。",
			"npc": ""
		},
		"sea1": {
			"name": "无声浮标",
			"xy": [
				283,
				207
			],
			"detail": "",
			"npc": ""
		},
		"sea2": {
			"name": "碎礁门",
			"xy": [
				468,
				310
			],
			"detail": "",
			"npc": ""
		},
		"sea3": {
			"name": "北泊甲板灯",
			"xy": [
				838,
				201
			],
			"detail": "",
			"npc": ""
		},
		"sea4": {
			"name": "南泊潜钟绳",
			"xy": [
				979,
				535
			],
			"detail": "",
			"npc": ""
		},
		"sea5": {
			"name": "西泊领航艇",
			"xy": [
				131,
				195
			],
			"detail": "",
			"npc": ""
		}
	},
	"ship": {
		"ship0": {
			"name": "登船舷梯",
			"xy": [
				250,
				462
			],
			"detail": "白天的观光席摆满姓名牌，夜班票夹只剩温度不同的两个压痕。祝弦坚持空位也得留着。",
			"npc": ""
		},
		"ship1": {
			"name": "餐梯配重",
			"xy": [
				500,
				334
			],
			"detail": "",
			"npc": ""
		},
		"ship2": {
			"name": "夜班票夹",
			"xy": [
				664,
				280
			],
			"detail": "",
			"npc": ""
		},
		"ship3": {
			"name": "货栈",
			"xy": [
				892,
				395
			],
			"detail": "",
			"npc": ""
		},
		"ship4": {
			"name": "轮机值房",
			"xy": [
				881,
				152
			],
			"detail": "",
			"npc": "祝弦"
		},
		"ship5": {
			"name": "船尾救生筏",
			"xy": [
				174,
				146
			],
			"detail": "",
			"npc": ""
		}
	},
	"seabed": {
		"seabed0": {
			"name": "潜钟索站",
			"xy": [
				120,
				559
			],
			"detail": "潜钟落底后铃声还在头顶。沿缆走到第二气室，才发现一串泥脚印逆着旧潮图的箭头。",
			"npc": ""
		},
		"seabed1": {
			"name": "换系浮绳",
			"xy": [
				359,
				462
			],
			"detail": "",
			"npc": ""
		},
		"seabed2": {
			"name": "沉钟",
			"xy": [
				533,
				401
			],
			"detail": "",
			"npc": ""
		},
		"seabed3": {
			"name": "缆沟",
			"xy": [
				685,
				298
			],
			"detail": "",
			"npc": ""
		},
		"seabed4": {
			"name": "贝壳壁刻",
			"xy": [
				849,
				85
			],
			"detail": "",
			"npc": ""
		},
		"seabed5": {
			"name": "沉船尾舱",
			"xy": [
				424,
				231
			],
			"detail": "",
			"npc": ""
		}
	},
	"under": {
		"under0": {
			"name": "检修笼站",
			"xy": [
				76,
				182
			],
			"detail": "矿工的灯向下照，水面反光却在往高处爬。第二声铃到时，原来被当作塌方的岔洞露出了系船桩。",
			"npc": ""
		},
		"under1": {
			"name": "木工道",
			"xy": [
				239,
				231
			],
			"detail": "",
			"npc": "祝弦"
		},
		"under2": {
			"name": "回流码头",
			"xy": [
				403,
				225
			],
			"detail": "",
			"npc": ""
		},
		"under3": {
			"name": "干水尺",
			"xy": [
				185,
				395
			],
			"detail": "",
			"npc": ""
		},
		"under4": {
			"name": "红坡井架",
			"xy": [
				772,
				116
			],
			"detail": "",
			"npc": ""
		},
		"under5": {
			"name": "白坡井架",
			"xy": [
				936,
				328
			],
			"detail": "",
			"npc": ""
		}
	},
	"volcano": {
		"volcano0": {
			"name": "火口山脚",
			"xy": [
				131,
				535
			],
			"detail": "山腰的积雪就在对面。山脚邮袋积着两层灰，最新那层却在邮戳之前落下。",
			"npc": ""
		},
		"volcano1": {
			"name": "听汽台",
			"xy": [
				403,
				499
			],
			"detail": "",
			"npc": ""
		},
		"volcano2": {
			"name": "红母表",
			"xy": [
				631,
				420
			],
			"detail": "",
			"npc": ""
		},
		"volcano3": {
			"name": "冰火垭口",
			"xy": [
				914,
				328
			],
			"detail": "",
			"npc": ""
		},
		"volcano4": {
			"name": "赤炉邮袋",
			"xy": [
				490,
				328
			],
			"detail": "",
			"npc": ""
		},
		"volcano5": {
			"name": "红索厢",
			"xy": [
				957,
				122
			],
			"detail": "",
			"npc": ""
		}
	},
	"snow": {
		"snow0": {
			"name": "背风坡",
			"xy": [
				98,
				505
			],
			"detail": "雪面上有一组看似去往悬崖的足迹。转到石列背风面，第二组回程脚印才显出来。",
			"npc": ""
		},
		"snow1": {
			"name": "避风脚印",
			"xy": [
				261,
				389
			],
			"detail": "",
			"npc": ""
		},
		"snow2": {
			"name": "蓝母尺",
			"xy": [
				522,
				298
			],
			"detail": "",
			"npc": ""
		},
		"snow3": {
			"name": "雪线垭口",
			"xy": [
				751,
				201
			],
			"detail": "",
			"npc": ""
		},
		"snow4": {
			"name": "冻绳桩",
			"xy": [
				609,
				468
			],
			"detail": "",
			"npc": ""
		},
		"snow5": {
			"name": "白索厢",
			"xy": [
				903,
				122
			],
			"detail": "",
			"npc": ""
		}
	},
	"sky": {
		"sky0": {
			"name": "索厢站台",
			"xy": [
				141,
				322
			],
			"detail": "远处看像一条浮云，靠近才听到住户向下敲饭盒。所谓天空之城，是几代索工住在云层上方的悬城。",
			"npc": ""
		},
		"sky1": {
			"name": "云桥风标",
			"xy": [
				457,
				243
			],
			"detail": "",
			"npc": ""
		},
		"sky2": {
			"name": "空席售票亭",
			"xy": [
				131,
				91
			],
			"detail": "",
			"npc": "停云"
		},
		"sky3": {
			"name": "末班铃楼",
			"xy": [
				870,
				146
			],
			"detail": "",
			"npc": ""
		},
		"sky4": {
			"name": "航邮台",
			"xy": [
				816,
				389
			],
			"detail": "",
			"npc": ""
		},
		"sky5": {
			"name": "回站索桥",
			"xy": [
				250,
				486
			],
			"detail": "",
			"npc": ""
		}
	},
	"G": {
		"G0": {
			"name": "馆侧入口",
			"xy": [
				76,
				547
			],
			"detail": "连接倒页档案馆。原路步行随时可离开。",
			"npc": ""
		},
		"G1": {
			"name": "守园小屋",
			"xy": [
				305,
				407
			],
			"detail": "栗婆交出旧灯，门外园镜可手存。殿后便门也落在这里。",
			"npc": "栗婆"
		},
		"G2": {
			"name": "背刻碑廊",
			"xy": [
				228,
				207
			],
			"detail": "把灯从碑正面移到碑背，两个模糊字拼成“随船”。",
			"npc": ""
		},
		"G3": {
			"name": "三岔灯井",
			"xy": [
				522,
				347
			],
			"detail": "井沿刻着瓜叶、桥拱两个方向。集齐瓜蒂印和拓片后，南侧殿门开启。",
			"npc": ""
		},
		"GP": {
			"name": "田门",
			"xy": [
				892,
				109
			],
			"detail": "通往午夜南瓜地田口 P0。",
			"npc": ""
		},
		"GN": {
			"name": "桥门",
			"xy": [
				957,
				438
			],
			"detail": "通往奈何桥桥头 N0。",
			"npc": ""
		},
		"GH": {
			"name": "殿门",
			"xy": [
				816,
				499
			],
			"detail": "两证齐备后通往阎罗殿偏门 H0。",
			"npc": ""
		},
		"G4": {
			"name": "空碑圃",
			"xy": [
				120,
				310
			],
			"detail": "交灯后做 Y8，挑一盏无主灯留在这里。",
			"npc": ""
		}
	},
	"P": {
		"P0": {
			"name": "田口",
			"xy": [
				163,
				572
			],
			"detail": "原路返回墓地田门 GP。",
			"npc": ""
		},
		"P1": {
			"name": "井渠",
			"xy": [
				326,
				407
			],
			"detail": "转井轮，让反光照到瓜蒂背面。",
			"npc": ""
		},
		"P2": {
			"name": "遮灯棚",
			"xy": [
				141,
				286
			],
			"detail": "开两扇遮板，使灯影叠出同一个家印。",
			"npc": ""
		},
		"P3": {
			"name": "留种棚",
			"xy": [
				696,
				310
			],
			"detail": "拓下瓜蒂印，顺手掀开中间田门。",
			"npc": "季秋"
		},
		"P4": {
			"name": "闲垄",
			"xy": [
				881,
				170
			],
			"detail": "Y6 把三只歪倒的瓜灯引回空垄。",
			"npc": ""
		}
	},
	"N": {
		"N0": {
			"name": "桥头",
			"xy": [
				131,
				456
			],
			"detail": "返回墓地桥门 GN。",
			"npc": ""
		},
		"N1": {
			"name": "旧桥面",
			"xy": [
				305,
				268
			],
			"detail": "沿扶栏看最后一掌灯油的擦向。",
			"npc": ""
		},
		"N2": {
			"name": "桥腹步道",
			"xy": [
				588,
				511
			],
			"detail": "绕到拱脚读靴钉头的位置，确认上岸方向。",
			"npc": ""
		},
		"N3": {
			"name": "渡簿亭",
			"xy": [
				816,
				109
			],
			"detail": "对准亭脚留印的位置，取得渡簿拓片，放下横缆。",
			"npc": ""
		},
		"N4": {
			"name": "低石阶",
			"xy": [
				772,
				559
			],
			"detail": "Y7 将扶绳降低一尺，牵领一位矮小旅客。",
			"npc": ""
		}
	},
	"H": {
		"H0": {
			"name": "偏门殿镜",
			"xy": [
				555,
				547
			],
			"detail": "由墓地殿门 GH 进入，门边殿镜首次触碰后激活。",
			"npc": ""
		},
		"H1": {
			"name": "北厢对物",
			"xy": [
				337,
				231
			],
			"detail": "把瓜蒂印压在拓片留白处，显出被记作灯的上岸人。",
			"npc": ""
		},
		"H2": {
			"name": "南席问话",
			"xy": [
				827,
				261
			],
			"detail": "拉出木椅，让季秋本人说明两种可接受的落款。",
			"npc": "季秋"
		},
		"H3": {
			"name": "落款案",
			"xy": [
				588,
				195
			],
			"detail": "对物与问话俱全后，选择落渡簿或落种谱。",
			"npc": "阎罗"
		},
		"H4": {
			"name": "后门",
			"xy": [
				598,
				116
			],
			"detail": "落款后新开，单向回到守园小屋 G1。",
			"npc": ""
		}
	},
	"L": {
		"L0": {
			"name": "雾岬码头",
			"xy": [
				65,
				505
			],
			"detail": "原船可回三标外海，首航由第五章海证开启。",
			"npc": ""
		},
		"L1": {
			"name": "圆厅镜台",
			"xy": [
				174,
				274
			],
			"detail": "找守塔人玛拉，镜台手存，窗外一直能看见原船。",
			"npc": "玛拉"
		},
		"L2": {
			"name": "灯顶百叶",
			"xy": [
				936,
				97
			],
			"detail": "分别挡住长、短闪，校准三扇百叶露出古堡。",
			"npc": ""
		},
		"L3": {
			"name": "岬角索桥",
			"xy": [
				936,
				353
			],
			"detail": "校光后经索桥抵达古堡落闸门 K0。",
			"npc": ""
		}
	},
	"K": {
		"K0": {
			"name": "落闸门",
			"xy": [
				337,
				565
			],
			"detail": "通往雾岬索桥 L3。",
			"npc": ""
		},
		"K1": {
			"name": "幽影长廊",
			"xy": [
				468,
				413
			],
			"detail": "从高窗看艾妲松左手、压右闸。",
			"npc": ""
		},
		"K2": {
			"name": "配重井",
			"xy": [
				479,
				249
			],
			"detail": "走井边步道，看脚印，把制动块移入第四拍。",
			"npc": "艾妲"
		},
		"K3": {
			"name": "吊桥绞盘",
			"xy": [
				772,
				261
			],
			"detail": "看过残影且稳住配重，吊桥才可降下。",
			"npc": ""
		},
		"K4": {
			"name": "乐师阁楼",
			"xy": [
				261,
				188
			],
			"detail": "W6 可按磨痕归位三件发声铜簧。",
			"npc": ""
		},
		"K5": {
			"name": "护城渠门",
			"xy": [
				925,
				146
			],
			"detail": "吊桥放下后进失落之城的城上码头 C0。",
			"npc": ""
		}
	},
	"C": {
		"C0": {
			"name": "城上码头",
			"xy": [
				87,
				298
			],
			"detail": "回古堡渠门 K5。",
			"npc": ""
		},
		"C1": {
			"name": "高水拱廊",
			"xy": [
				316,
				231
			],
			"detail": "在栏边先看一眼只能远望的市集广场。",
			"npc": ""
		},
		"C2": {
			"name": "东侧刻尺",
			"xy": [
				609,
				146
			],
			"detail": "在满潮线记下东渠水头。",
			"npc": ""
		},
		"C3": {
			"name": "西侧刻尺",
			"xy": [
				413,
				188
			],
			"detail": "依照系缆孔记下西渠水头。",
			"npc": ""
		},
		"C4": {
			"name": "钟楼堤门",
			"xy": [
				903,
				85
			],
			"detail": "两刻尺抄齐，到潮汐钟楼螺梯底 T0。",
			"npc": ""
		},
		"C5": {
			"name": "市集广场",
			"xy": [
				849,
				395
			],
			"detail": "钟楼试闸后来此决定开晨市或留静港，结案可乘艇单向回雾岬 L0。",
			"npc": "芬恩"
		},
		"C6": {
			"name": "贝壳庭",
			"xy": [
				990,
				474
			],
			"detail": "W7 在退潮或浮台上重排三块摊位地砖。",
			"npc": ""
		}
	},
	"T": {
		"T0": {
			"name": "一层螺梯",
			"xy": [
				141,
				553
			],
			"detail": "连接城内堤门 C4。",
			"npc": ""
		},
		"T1": {
			"name": "二层摆轮",
			"xy": [
				392,
				401
			],
			"detail": "从刻盘观察四秒制动窗口。",
			"npc": ""
		},
		"T2": {
			"name": "三层配重",
			"xy": [
				435,
				225
			],
			"detail": "用两支配重打开缓冲间隙。",
			"npc": ""
		},
		"T3": {
			"name": "顶层钟台",
			"xy": [
				631,
				103
			],
			"detail": "试放一轮水，两道刻尺都入安全区，广场露出。",
			"npc": ""
		},
		"T4": {
			"name": "检修篮",
			"xy": [
				653,
				310
			],
			"detail": "W8 把慢摆调到检修员能跨进吊篮的速度。",
			"npc": "芬恩"
		},
		"T5": {
			"name": "升降笼",
			"xy": [
				903,
				164
			],
			"detail": "W4 后与失落之城市集 C5 双向相连。",
			"npc": ""
		}
	},
	"village": {
		"foot": {
			"name": "桥脚潮尺",
			"xy": [
				429,
				373
			],
			"detail": "",
			"npc": ""
		},
		"sign": {
			"name": "第二块路牌",
			"xy": [
				592,
				261
			],
			"detail": "",
			"npc": ""
		},
		"chart": {
			"name": "菈雅的旧图桌",
			"xy": [
				360,
				277
			],
			"detail": "",
			"npc": ""
		}
	},
	"forest": {
		"ridge": {
			"name": "风脊山口",
			"xy": [
				485,
				227
			],
			"detail": "",
			"npc": ""
		}
	},
	"desert": {
		"spring": {
			"name": "水市南门",
			"xy": [
				321,
				303
			],
			"detail": "",
			"npc": ""
		}
	},
	"coast": {
		"boat": {
			"name": "公共短艇",
			"xy": [
				415,
				304
			],
			"detail": "",
			"npc": ""
		},
		"jetty": {
			"name": "第七码头",
			"xy": [
				481,
				263
			],
			"detail": "",
			"npc": ""
		}
	},
	"mine": {
		"lift": {
			"name": "检修笼",
			"xy": [
				467,
				311
			],
			"detail": "",
			"npc": ""
		},
		"index": {
			"name": "离线索引",
			"xy": [
				476,
				284
			],
			"detail": "",
			"npc": ""
		}
	},
	"inner_archive": {
		"annex": {
			"name": "《夜渡附册》",
			"xy": [
				353,
				306
			],
			"detail": "",
			"npc": ""
		},
		"ledger": {
			"name": "倒页返程簿",
			"xy": [
				492,
				273
			],
			"detail": "",
			"npc": ""
		}
	},
	"inner_relay": {
		"yesterday": {
			"name": "昨夜低水道",
			"xy": [
				266,
				295
			],
			"detail": "",
			"npc": ""
		},
		"today": {
			"name": "今晨高台",
			"xy": [
				515,
				294
			],
			"detail": "",
			"npc": ""
		},
		"hinge": {
			"name": "夹页潮铃",
			"xy": [
				431,
				263
			],
			"detail": "",
			"npc": ""
		}
	},
	"inner_press": {
		"plate": {
			"name": "逆潮印版",
			"xy": [
				448,
				284
			],
			"detail": "",
			"npc": ""
		}
	},
	"press": {
		"edition": {
			"name": "首印装订桌",
			"xy": [
				422,
				312
			],
			"detail": "",
			"npc": ""
		}
	},
	"archive": {
		"trace": {
			"name": "旧路压印",
			"xy": [
				328,
				288
			],
			"detail": "",
			"npc": ""
		},
		"pocket": {
			"name": "图版库",
			"xy": [
				385,
				312
			],
			"detail": "",
			"npc": ""
		}
	},
	"relay": {
		"bell": {
			"name": "两层站台",
			"xy": [
				447,
				290
			],
			"detail": "",
			"npc": ""
		}
	}
}

const PORTALS := [
	{
		"a": "forest.ridge",
		"b": "plain.plain0",
		"gate": "M21",
		"one": false
	},
	{
		"a": "plain.plain5",
		"b": "oasis.oasis5",
		"gate": "M24",
		"one": false
	},
	{
		"a": "desert.spring",
		"b": "oasis.oasis0",
		"gate": "M24",
		"one": false
	},
	{
		"a": "coast.boat",
		"b": "sea.sea0",
		"gate": "M41",
		"one": false
	},
	{
		"a": "sea.sea3",
		"b": "ship.ship0",
		"gate": "M51",
		"one": false
	},
	{
		"a": "sea.sea4",
		"b": "seabed.seabed0",
		"gate": "M51",
		"one": false
	},
	{
		"a": "mine.lift",
		"b": "under.under0",
		"gate": "M61",
		"one": false
	},
	{
		"a": "under.under4",
		"b": "volcano.volcano0",
		"gate": "M71",
		"one": false
	},
	{
		"a": "under.under5",
		"b": "snow.snow0",
		"gate": "M71",
		"one": false
	},
	{
		"a": "volcano.volcano3",
		"b": "snow.snow3",
		"gate": "M72",
		"one": false
	},
	{
		"a": "volcano.volcano5",
		"b": "sky.sky0",
		"gate": "red",
		"one": false
	},
	{
		"a": "snow.snow5",
		"b": "sky.sky5",
		"gate": "white",
		"one": false
	},
	{
		"a": "inner_archive.annex",
		"b": "G.G0",
		"gate": "M64",
		"one": false
	},
	{
		"a": "G.GP",
		"b": "P.P0",
		"gate": "Y1",
		"one": false
	},
	{
		"a": "G.GN",
		"b": "N.N0",
		"gate": "Y1",
		"one": false
	},
	{
		"a": "G.GH",
		"b": "H.H0",
		"gate": "proofs",
		"one": false
	},
	{
		"a": "H.H4",
		"b": "G.G1",
		"gate": "Y4",
		"one": true
	},
	{
		"a": "sea.sea5",
		"b": "L.L0",
		"gate": "M54",
		"one": false
	},
	{
		"a": "L.L3",
		"b": "K.K0",
		"gate": "W1",
		"one": false
	},
	{
		"a": "K.K5",
		"b": "C.C0",
		"gate": "W2",
		"one": false
	},
	{
		"a": "C.C4",
		"b": "T.T0",
		"gate": "W3",
		"one": false
	},
	{
		"a": "T.T5",
		"b": "C.C5",
		"gate": "W4",
		"one": false
	},
	{
		"a": "C.C5",
		"b": "L.L0",
		"gate": "W5",
		"one": true
	}
]

const QUESTS := {
	"M11": {
		"title": "翻过信封",
		"action": "跟到水痕边，认出收件人海德与第七码头。",
		"out": "阿渡留信，桥牌标记为待勘。",
		"ch": 1,
		"group": "地图上的桥还在",
		"steps": [],
		"pre": "",
		"battles": {}
	},
	"M12": {
		"title": "先听菈雅讲完",
		"action": "见罗德，先听收桥铃再择搭档，目标开局 10–12 分钟作出初选。",
		"out": "取得 Lv3 伙伴、勘记笔与村镜提示。",
		"ch": 1,
		"group": "地图上的桥还在",
		"steps": [],
		"pre": "",
		"battles": {}
	},
	"M13": {
		"title": "往哪头绕",
		"action": "对比桥脚刻度与阅览室旧图，经教学战后标出林道。",
		"out": "旧桥旁新增潮高绕行牌。",
		"ch": 1,
		"group": "地图上的桥还在",
		"steps": [
			"village.foot",
			"archive_hall.delivery_ledger"
		],
		"pre": "",
		"battles": {
			"1": "milk_hen"
		}
	},
	"M14": {
		"title": "村口的第二块牌",
		"action": "阿渡自己辨一次错误路牌，毅川应对绕路遭遇，教他认风向。",
		"out": "开放林道，远景露出草原歪塔。",
		"ch": 1,
		"group": "地图上的桥还在",
		"steps": [
			"village.apprentice",
			"village.sign"
		],
		"pre": "",
		"battles": {
			"1": "moss"
		}
	},
	"M21": {
		"title": "回传箱的误响",
		"action": "先分辨粮车绳和警报绳，再处理牛来守箱。",
		"out": "修复回传箱，打开草原入口与既有林站分岔。",
		"ch": 2,
		"group": "草浪里的旧渡",
		"steps": [
			"forest.trail_sign",
			"forest.cache"
		],
		"pre": "",
		"battles": {
			"1": "niulai"
		}
	},
	"M22": {
		"title": "登上歪风塔",
		"action": "走风脊或背风沟登塔，将两片方向不同的草浪对齐。",
		"out": "看见荒井反光，在无精确坐标下圈出三个可能位置。",
		"ch": 2,
		"group": "草浪里的旧渡",
		"steps": [
			"plain.plain0",
			"plain.plain1"
		],
		"pre": "",
		"battles": {}
	},
	"M23": {
		"title": "压下两扇风屏",
		"action": "决定先开牧路还是渡路。沿草浪走到真正的地桩并护送架旗人。",
		"out": "放下渡板，打通林棚与高地回路。",
		"ch": 2,
		"group": "草浪里的旧渡",
		"steps": [
			"plain.plain3",
			"plain.plain2"
		],
		"pre": "",
		"battles": {
			"1": "shiba"
		}
	},
	"M24": {
		"title": "给沙地留个出口",
		"action": "向殊核对风标，玩家从刚开的近路带向导返回，经过一场路口遭遇。",
		"out": "开启草原驮道和沙海旧泵道，可领第二只不同的初始伙伴。",
		"ch": 2,
		"group": "草浪里的旧渡",
		"steps": [
			"plain.plain2",
			"plain.plain5"
		],
		"pre": "",
		"battles": {
			"1": "ember"
		}
	},
	"M31": {
		"title": "跟着空桶走",
		"action": "经沙海泵道或草原驮道抵达水市，转到棚底循桶声找暗渠。",
		"out": "满穗出借试水杆，两个入口都可返回。",
		"ch": 3,
		"group": "一座向下取水的市集",
		"steps": [
			"oasis.oasis0",
			"oasis.oasis1"
		],
		"pre": "",
		"battles": {
			"1": "milk_mouse"
		}
	},
	"M32": {
		"title": "第一槽给谁",
		"action": "预看两支浮标，决定先送营地饮水或先送航标冷却。",
		"out": "写入首桶去向，另一侧挂起待水牌。",
		"ch": 3,
		"group": "一座向下取水的市集",
		"steps": [
			"oasis.oasis2",
			"oasis.oasis3",
			"oasis.oasis1"
		],
		"pre": "",
		"battles": {}
	},
	"M33": {
		"title": "从根底接回慢槽",
		"action": "走井壁与低渠，分两场守住工人和旁通阀。",
		"out": "两端持续供水，既有沙海海湾渡口开放。",
		"ch": 3,
		"group": "一座向下取水的市集",
		"steps": [
			"oasis.oasis4",
			"oasis.oasis3"
		],
		"pre": "",
		"battles": {
			"0": "gauge_froglit",
			"1": "ember"
		}
	},
	"M34": {
		"title": "让两个证人签字",
		"action": "沿回路取回桶布或校时条，在泵外处理遭遇后将第二端写入手册。",
		"out": "发同种 1★后备凭条，可领第三种初始伙伴，解锁觉醒指导。",
		"ch": 3,
		"group": "一座向下取水的市集",
		"steps": [
			"oasis.oasis2",
			"desert.pump"
		],
		"pre": "",
		"battles": {
			"1": "naidan"
		}
	},
	"M41": {
		"title": "从哪一侧看潮尺",
		"action": "在港阶读干湿痕，用上章留的桶布或校时条确认正确时段。",
		"out": "找到值夜的海德，借到公共短艇。",
		"ch": 4,
		"group": "第七码头的末班灯",
		"steps": [
			"coast.jetty",
			"coast.beacon"
		],
		"pre": "",
		"battles": {
			"1": "tide"
		}
	},
	"M42": {
		"title": "把两座塔分开",
		"action": "掌舵走内湾或绕外礁，靠两塔错位定位无声浮标。",
		"out": "恢复近岸导航，开系缆回港线。",
		"ch": 4,
		"group": "第七码头的末班灯",
		"steps": [
			"sea.sea0",
			"sea.sea1"
		],
		"pre": "",
		"battles": {}
	},
	"M43": {
		"title": "把岸灯压低",
		"action": "应对奶蛙的涨潮预告，从干台下去验证光斑是否落到湿阶。",
		"out": "航标点亮，保留既有矿洞入口条件。",
		"ch": 4,
		"group": "第七码头的末班灯",
		"steps": [
			"coast.beacon",
			"coast.jetty"
		],
		"pre": "",
		"battles": {
			"0": "naiwa"
		}
	},
	"M44": {
		"title": "第七码头亲收",
		"action": "护送末班工人过栈，让阿渡亲手递信。六位签名人的名单末尾还空着一行。",
		"out": "海德签收，开放外海深段。原信可复读，解锁回程调查。",
		"ch": 4,
		"group": "第七码头的末班灯",
		"steps": [
			"sea.sea0",
			"coast.jetty"
		],
		"pre": "",
		"battles": {
			"0": "skate_cat"
		}
	},
	"M51": {
		"title": "旗影和潜钟绳",
		"action": "到碎礁门同时看见北泊位甲板灯、南泊位潜钟绳，在航图上自选首查方向。",
		"out": "登记选线，船与潜具都从公用站免费领取。",
		"ch": 5,
		"group": "海上少记的一班人",
		"steps": [
			"sea.sea2"
		],
		"pre": "",
		"battles": {}
	},
	"M52": {
		"title": "北泊位或南泊位",
		"action": "甲板首查配平餐梯、读夜票。潜线首查换系安全绳、对齐钟声。两条路线的货栈或缆沟各有一场固定遭遇。",
		"out": "提交任一有效见证即完成本节点。另一地点转为可自由补访的远征 X4。",
		"ch": 5,
		"group": "海上少记的一班人",
		"steps": [
			"$sea1",
			"$sea2",
			"$sea3"
		],
		"pre": "",
		"battles": {
			"2": "buoy_otter"
		}
	},
	"M53": {
		"title": "同一个被划掉的工号",
		"action": "在锚地按票号或钟号还原一段换班航线，在旧浮台应对一次遭遇。",
		"out": "共同指向矿井校时机，证词来源仍随选择保留。",
		"ch": 5,
		"group": "海上少记的一班人",
		"steps": [
			"sea.sea2",
			"sea.sea1"
		],
		"pre": "",
		"battles": {
			"1": "belly_seal"
		}
	},
	"M54": {
		"title": "把人交还给夜班簿",
		"action": "守住接驳笼，送回存根。首走甲板由祝弦当面作证，首走海床由菈妮播放回铃。",
		"out": "发矿井检修通行，开海图补查，两个版本给同额章奖。",
		"ch": 5,
		"group": "海上少记的一班人",
		"steps": [
			"sea.sea0",
			"mine.lift"
		],
		"pre": "",
		"battles": {
			"0": "tiderig_hare"
		}
	},
	"M61": {
		"title": "不载人的检修笼",
		"action": "在扩建的矿井试送空笼，看旧轨和系船桩区别，再护送工人下第一层。",
		"out": "可升降的矿笼接到新地底河，值班室可叫回。",
		"ch": 6,
		"group": "矿底的一条反向河",
		"steps": [
			"mine.index",
			"mine.lift"
		],
		"pre": "",
		"battles": {
			"0": "redclay_scout"
		}
	},
	"M62": {
		"title": "木屑往上游漂",
		"action": "自选木工道或试筏到回流码头。利用水位差把一段干码头变成渡口。",
		"out": "开通上下游回路，认出第二处来水。",
		"ch": 6,
		"group": "矿底的一条反向河",
		"steps": [
			"under.under1",
			"under.under2"
		],
		"pre": "",
		"battles": {
			"1": "brick_bell_mole"
		}
	},
	"M63": {
		"title": "构建机拒收的回程",
		"action": "护索引一战，对战 GPT公主一战。将矿票与桶刻或校时条叠在同一张图。",
		"out": "取出两张矛盾校样，查出火口与雪线各有一座母表。",
		"ch": 6,
		"group": "矿底的一条反向河",
		"steps": [
			"under.under3",
			"mine.build"
		],
		"pre": "",
		"battles": {
			"0": "rivet_automaton",
			"1": "gpt_princess"
		}
	},
	"M64": {
		"title": "表界报告",
		"action": "取证返村途中完成护送，向菈雅交表界报告，到档案馆镜边试返。",
		"out": "表界首次跨镜开放。发同种 2★后备凭条，山脚两条检修道可进。",
		"ch": 6,
		"group": "矿底的一条反向河",
		"steps": [
			"village.sign",
			"village.steward"
		],
		"pre": "",
		"battles": {
			"0": "trailbell_fox"
		}
	},
	"M71": {
		"title": "选一条上山道",
		"action": "在地底检修口看红灰与白霜的两组迹象，选择从火口或背风坡先上。",
		"out": "登记首站，双向保留原入口。",
		"ch": 7,
		"group": "火口和雪线之间",
		"steps": [
			"under.under2"
		],
		"pre": "",
		"battles": {}
	},
	"M72": {
		"title": "在首站校尺",
		"action": "火先用蒸汽预告调红表，雪先找背风脚印调蓝尺。两版本各有一场山道战。",
		"out": "取得第一张拓片，发现云城缆索，开放已校站方向的索厢。",
		"ch": 7,
		"group": "火口和雪线之间",
		"steps": [
			"$peak1",
			"$peak2"
		],
		"pre": "",
		"battles": {
			"1": "fire_fan_inspector"
		}
	},
	"M73": {
		"title": "用第一张去读另一张",
		"action": "过共用垭口到另一张整图。火先用灰拓校雪尺，雪先用冰线辨错喷口。协助测站与运回刻度各一战。",
		"out": "集齐两站证据并开山脚环线，先后影响证词讲述人。",
		"ch": 7,
		"group": "火口和雪线之间",
		"steps": [
			"$other1",
			"$other2"
		],
		"pre": "",
		"battles": {
			"0": "snowmail_pup",
			"1": "wind_fan_finch"
		}
	},
	"M74": {
		"title": "第二声潮铃",
		"action": "沿自选捷径护送拓片，标出压力与融水间的迟差，在村口预告下一次夜归窗口。",
		"out": "开放里界深处错页，保留先行路线与两站签记。",
		"ch": 7,
		"group": "火口和雪线之间",
		"steps": [
			"under.under3",
			"village.sign"
		],
		"pre": "",
		"battles": {
			"0": "gauge_froglit"
		}
	},
	"M81": {
		"title": "名字为什么空着",
		"action": "从馆镜入内，读倒页账簿，对照两种版本的返程栏。",
		"out": "找到旧巡线站断开的那一页。",
		"ch": 8,
		"group": "让阿渡独自读一次图",
		"steps": [
			"inner_archive.ledger",
			"inner_archive.rejected_routes"
		],
		"pre": "",
		"battles": {
			"1": "nightledger_mage"
		}
	},
	"M82": {
		"title": "走进错潮夹页",
		"action": "在站内裂隙从昨夜的低水道到今晨的高台，校旁路阀、接旧塔，处理错页遭遇。",
		"out": "录下回程铃，裂隙仍可回访，保留里界正规镜路。",
		"ch": 8,
		"group": "让阿渡独自读一次图",
		"steps": [
			"inner_relay.yesterday",
			"inner_relay.inner_valve",
			"inner_relay.today",
			"inner_relay.inner_tower",
			"inner_relay.hinge"
		],
		"pre": "",
		"battles": {
			"4": "trailbell_fox"
		}
	},
	"M83": {
		"title": "逆潮印版试行",
		"action": "在逆潮印版应对校验，叠路线、潮时、返程。回表界选袖珍本或村口挂图首印。",
		"out": "海证、首桶和峰站顺序写入批注，首印读者出现。",
		"ch": 8,
		"group": "让阿渡独自读一次图",
		"steps": [
			"inner_press.plate",
			"press.edition"
		],
		"pre": "",
		"battles": {
			"0": "rivet_automaton"
		}
	},
	"M84": {
		"title": "把路让给阿渡",
		"action": "跟在阿渡身后过桥牌、岸灯和夜归分岔。末班遭遇后由他自己回村署名。",
		"out": "片尾后自由探索，人物支线、另一条海路和八项远征均可补做。",
		"ch": 8,
		"group": "让阿渡独自读一次图",
		"steps": [
			"village.sign",
			"coast.jetty",
			"village.apprentice"
		],
		"pre": "",
		"battles": {
			"1": "tide"
		}
	},
	"A1": {
		"title": "借一盏矮灯",
		"action": "回传箱修好后，在草原捡回旧送信结。让阿渡从孩童的身高试挂灯。",
		"out": "村口留下低灯挂钩。",
		"ch": 2,
		"group": "阿渡与火防",
		"steps": [
			"plain.plain4",
			"village.apprentice"
		],
		"pre": "",
		"battles": {}
	},
	"A2": {
		"title": "让光落在鞋尖",
		"action": "航标转向后，从外海浮标和岸阶各看一次，把让行的一拍画进手册。",
		"out": "阿渡亲手给火防的灯罩划下刻线。",
		"ch": 4,
		"group": "阿渡与火防",
		"steps": [
			"sea.sea1",
			"coast.jetty"
		],
		"pre": "A1",
		"battles": {}
	},
	"A3": {
		"title": "今天他来带路",
		"action": "有首印样张后，陪阿渡带一名没来过海湾的住户试走，从后面观察他怎样解释路牌。",
		"out": "片尾后火防会把灯移到阿渡选的高度。",
		"ch": 8,
		"group": "阿渡与火防",
		"steps": [
			"coast.jetty",
			"village.fire_keeper"
		],
		"pre": "A2",
		"battles": {}
	},
	"B1": {
		"title": "找一只慢钟",
		"action": "在巡线值班室用草原带回的旗扣校慢钟，保留原读数并加签注。",
		"out": "桌钟旁出现误差纸。",
		"ch": 2,
		"group": "向殊与狮子猿",
		"steps": [
			"relay.bell",
			"relay.telegraph"
		],
		"pre": "",
		"battles": {}
	},
	"B2": {
		"title": "两层站台的铃",
		"action": "从矿井值班室走到地底旧码头，先听后敲，让狮子猿只签他听到的那一声。",
		"out": "班簿留下两种笔迹。",
		"ch": 6,
		"group": "向殊与狮子猿",
		"steps": [
			"mine.lift",
			"under.under2"
		],
		"pre": "B1",
		"battles": {}
	},
	"B3": {
		"title": "两边都接听",
		"action": "旧转发塔恢复后在表里各做一次试呼，选对夜班应答词。",
		"out": "往返值班室，能听到另一侧值守人回应。",
		"ch": 8,
		"group": "向殊与狮子猿",
		"steps": [
			"inner_relay.hinge",
			"relay.bell"
		],
		"pre": "B2",
		"battles": {}
	},
	"C1": {
		"title": "刻在背面的水线",
		"action": "在海湾干阶和低阶分别看潮尺，记录同一水位在两侧的差异。",
		"out": "码头新增一个齐脚踝的低刻度。",
		"ch": 4,
		"group": "菈妮与海德",
		"steps": [
			"oasis.oasis1",
			"oasis.oasis2"
		],
		"pre": "",
		"battles": {}
	},
	"C2": {
		"title": "摸得到的图例",
		"action": "到潜钟泊位经公共气室窗读反字。若尚未深潜，可在泊位的连通观察窗外取证。",
		"out": "港边挂牌增加凸点，海底窗可复看。",
		"ch": 5,
		"group": "菈妮与海德",
		"steps": [
			"oasis.oasis3",
			"coast.jetty"
		],
		"pre": "C1",
		"battles": {}
	},
	"C3": {
		"title": "签一段安全余量",
		"action": "山脚拿到首张测站拓片后，用菈妮潮尺比对预计与实到的延迟，再交给海德排版。",
		"out": "夜班牌多出一段为慢行者保留的时间。",
		"ch": 7,
		"group": "菈妮与海德",
		"steps": [
			"under.under3",
			"village.chart"
		],
		"pre": "C2",
		"battles": {}
	},
	"D1": {
		"title": "抄本旁留一笔",
		"action": "翻档案阅览室交付簿，找岑遥签注并配回原稿。",
		"out": "继承档案签注，桌上可重读。",
		"ch": 2,
		"group": "岑遥与槐生",
		"steps": [
			"archive.trace",
			"archive.rogier"
		],
		"pre": "",
		"battles": {}
	},
	"D2": {
		"title": "离线的收据",
		"action": "在表界巡线站开西阀、接东塔，在向殊处封存离线记录。",
		"out": "取得第二份签注，写入原零号版记录。",
		"ch": 6,
		"group": "岑遥与槐生",
		"steps": [
			"mine.index",
			"archive.trace"
		],
		"pre": "D1",
		"battles": {}
	},
	"D3": {
		"title": "给图版库一份",
		"action": "两份签注齐备后找表界制版所槐生取初版校样并试印，给图版库留存。",
		"out": "零号试印页可翻阅，和主线首印分别结算。",
		"ch": 8,
		"group": "岑遥与槐生",
		"steps": [
			"press.edition",
			"archive.pocket"
		],
		"pre": "D2",
		"battles": {}
	},
	"E1": {
		"title": "记在墙上的鱼鳞",
		"action": "试水后到水市二层读旧水痕，再让两端受水人各在桶绳打一个结。",
		"out": "水账第一页会反映玩家选的首桶去向。",
		"ch": 3,
		"group": "满穗与燃烬者",
		"steps": [
			"coast.jetty",
			"coast.tide_watcher"
		],
		"pre": "",
		"battles": {}
	},
	"E2": {
		"title": "木屑比表针快",
		"action": "地底回水闸接通后放木屑试漂，让燃烬者按到达次序抄两次钟，而后交换各自的表。",
		"out": "矿井值班室并排挂着机器记录与人工水账。",
		"ch": 6,
		"group": "满穗与燃烬者",
		"steps": [
			"under.under1",
			"under.under2"
		],
		"pre": "E1",
		"battles": {}
	},
	"E3": {
		"title": "背风面上的日期",
		"action": "两座母表核验后用雪原路旗对照灰拓，把两个钟的误差合进一张发车告示。",
		"out": "山脚班表引用满穗的名字，工人按新的时间搭车。",
		"ch": 7,
		"group": "满穗与燃烬者",
		"steps": [
			"snow.snow1",
			"snow.snow2"
		],
		"pre": "E2",
		"battles": {}
	},
	"F1": {
		"title": "靠港的空座",
		"action": "签收后找泊位值班的祝弦，在港亭用饭盒排出最后一批夜班人的座次。",
		"out": "候船牌留下一个公共空座。",
		"ch": 4,
		"group": "祝弦与停云",
		"steps": [
			"sea.sea3",
			"ship.ship2"
		],
		"pre": "",
		"battles": {}
	},
	"F2": {
		"title": "从工梯上船",
		"action": "在白鹭号配平餐梯，替推餐的船员找一条能上甲板的路。选潜线也可回北泊位只进公共层。",
		"out": "夜餐推车出现在甲板，祝弦在票夹留下工梯图。",
		"ch": 5,
		"group": "祝弦与停云",
		"steps": [
			"ship.ship1",
			"ship.ship4"
		],
		"pre": "F1",
		"battles": {}
	},
	"F3": {
		"title": "从山站回来的信",
		"action": "从山脚公用索袋把工号寄给停云，回来读索工回信。去过云城可当面给她。",
		"out": "首印后的公开船期标记预留座，与选定的海证呼应。",
		"ch": 8,
		"group": "祝弦与停云",
		"steps": [
			"sky.sky4",
			"ship.ship4"
		],
		"pre": "F2",
		"battles": {}
	},
	"X1": {
		"title": "草浪藏着的旧渡",
		"action": "绕圈找地桩，用牧绳拉出横梯，再让牧工从另一面过桥。",
		"out": "牧栅回路和一页风向拓图。",
		"ch": 2,
		"group": "远征 · 风梳草原",
		"steps": [
			"plain.plain1",
			"plain.plain3",
			"plain.plain2"
		],
		"pre": "",
		"battles": {}
	},
	"X2": {
		"title": "没有水面的深井",
		"action": "逐段敲出相连管线，沿干井下探，从根须背面放闸，回水市验流。",
		"out": "井道回路和水市旧管图。",
		"ch": 3,
		"group": "远征 · 伏泉绿洲",
		"steps": [
			"oasis.oasis1",
			"oasis.oasis4"
		],
		"pre": "",
		"battles": {}
	},
	"X3": {
		"title": "给无人浮标起名字",
		"action": "用舟尾对双塔定向，绕礁找到倒扣浮标，连起安全回港的浮索。",
		"out": "手绘隐藏航线，港图添一个玩家选定的旧地名。",
		"ch": 4,
		"group": "远征 · 三标外海",
		"steps": [
			"sea.sea2",
			"sea.sea1"
		],
		"pre": "",
		"battles": {}
	},
	"X4": {
		"title": "另一份回程证词",
		"action": "先登船则深入海床校三铃，先深潜则登船查夜票。取得尚缺的那份证词，回港让两名证人互证。",
		"out": "夜班簿保留双来源，同一主线奖励只发一次。",
		"ch": 5,
		"group": "远征 · 白鹭号／沉钟浅海",
		"steps": [
			"$alt1",
			"$alt2",
			"$alt3"
		],
		"pre": "M54",
		"battles": {}
	},
	"X5": {
		"title": "黑暗里也有船班",
		"action": "让水道先升后落，追磨痕找到两层站台，重新系好回程筏并回村交铭牌。",
		"out": "地底旧码头回路和首班刻字。",
		"ch": 6,
		"group": "远征 · 黑脉地底河",
		"steps": [
			"under.under3",
			"under.under2"
		],
		"pre": "",
		"battles": {}
	},
	"X6": {
		"title": "一只邮袋跨两季",
		"action": "两站校正后从背风面找副铃，与邮袋拼回完整邮戳，沿垭口递给末班邮工。",
		"out": "双色山邮印和垭口回访对白。",
		"ch": 7,
		"group": "远征 · 赤炉火山／白脊雪原",
		"steps": [
			"$peak2",
			"$other2"
		],
		"pre": "M73",
		"battles": {}
	},
	"X7": {
		"title": "最后一班云缆",
		"action": "找索厢上云城，配平吊货街的饭篮，走桥下广场核对山灯，为末班索工留返程座。",
		"out": "可回访云城及已开的山站，首印多一条公共索线。",
		"ch": 7,
		"group": "远征 · 云泊城",
		"steps": [
			"sky.sky1",
			"sky.sky2",
			"sky.sky3"
		],
		"pre": "M72",
		"battles": {}
	},
	"X8": {
		"title": "昨天的第八声",
		"action": "从旧塔的昨夜低水与今晨高台分别登塔，比对塔背两份底稿，找到撤班提示，把漏记的一声添进旁注。",
		"out": "错页试听与站内一扇回廊门，主线片尾后仍能取得。",
		"ch": 8,
		"group": "远征 · 错潮夹页／断讯巡线站",
		"steps": [
			"inner_relay.yesterday",
			"inner_relay.hinge"
		],
		"pre": "M82",
		"battles": {}
	},
	"Y1": {
		"title": "一盏从里面吹灭的灯",
		"action": "小屋接灯，从碑背照出“随船”，在灯井认出瓜叶与桥拱两道纹。",
		"out": "开田门、桥门和小屋回路。",
		"ch": 0,
		"group": "夜渡附册",
		"steps": [
			"G.G1",
			"G.G2",
			"G.G3"
		],
		"pre": "M64",
		"battles": {}
	},
	"Y2": {
		"title": "瓜蒂背面的家印",
		"action": "走井渠引光或进瓜棚遮灯，到留种棚拓下季秋家印。",
		"out": "取得瓜蒂印，开篮轨田门。",
		"ch": 0,
		"group": "夜渡附册",
		"steps": [
			"P.P1|P.P2",
			"P.P3"
		],
		"pre": "Y1",
		"battles": {}
	},
	"Y3": {
		"title": "末班渡簿的反面",
		"action": "走桥面验油痕或沿桥腹读靴印，回渡簿亭拓下朝岸的一步。",
		"out": "取得渡簿拓片，开横缆。",
		"ch": 0,
		"group": "夜渡附册",
		"steps": [
			"N.N1|N.N2",
			"N.N3"
		],
		"pre": "Y1",
		"battles": {}
	},
	"Y4": {
		"title": "给证人添一把椅子",
		"action": "回灯井合证入殿。在北厢验物、南席听季秋授权，再亲手盖印。",
		"out": "二选一落款，开放殿后便门。",
		"ch": 0,
		"group": "夜渡附册",
		"steps": [
			"G.G3",
			"H.H1",
			"H.H2",
			"H.H3"
		],
		"pre": "proofs",
		"battles": {}
	},
	"Y5": {
		"title": "把灯交给醒着的人",
		"action": "从后门或原路回小屋，把灯挂在檐钩，陪栗婆移走等人的椅子。",
		"out": "12 金币与夜渡手绘页，片尾可继续回访。",
		"ch": 0,
		"group": "夜渡附册",
		"steps": [
			"G.G1"
		],
		"pre": "Y4",
		"battles": {}
	},
	"Y6": {
		"title": "空垄也要一盏灯",
		"action": "把三盏倒灯转回空垄，引出夜行授粉的蛾，在篱边观察最后一排结果。",
		"out": "闲垄常亮，新增瓜棚回访动作。",
		"ch": 0,
		"group": "夜渡附册",
		"steps": [
			"P.P4",
			"P.P2",
			"P.P4"
		],
		"pre": "Y2",
		"battles": {}
	},
	"Y7": {
		"title": "矮一尺的扶绳",
		"action": "在桥侧重新打两只低绳结，按旅客身高试绳，再陪他走到渡亭。",
		"out": "矮旅客此后能独立过桥。",
		"ch": 0,
		"group": "夜渡附册",
		"steps": [
			"N.N4",
			"N.N4",
			"N.N3"
		],
		"pre": "Y3",
		"battles": {}
	},
	"Y8": {
		"title": "给无主灯空一格",
		"action": "在空碑圃挑出一只未刻字的灯龛，抄下纹饰并留灯。",
		"out": "墓园新增一处玩家点亮的灯位。",
		"ch": 0,
		"group": "夜渡附册",
		"steps": [
			"G.G4"
		],
		"pre": "Y5",
		"battles": {}
	},
	"W1": {
		"title": "向雾里发回三次闪光",
		"action": "在外海认反光，到圆厅找玛拉，转三扇百叶，使索桥彼端露形。",
		"out": "开岬角索桥与灯塔侧梯。",
		"ch": 0,
		"group": "雾港潮刻",
		"steps": [
			"L.L1",
			"L.L2",
			"L.L3"
		],
		"pre": "M54",
		"battles": {}
	},
	"W2": {
		"title": "她为何松开绞盘",
		"action": "从两处观察艾妲动作，在配重井重做第四拍，落下吊桥。",
		"out": "开护城渠门与绞盘侧廊。",
		"ch": 0,
		"group": "雾港潮刻",
		"steps": [
			"K.K1",
			"K.K2",
			"K.K3"
		],
		"pre": "W1",
		"battles": {}
	},
	"W3": {
		"title": "淹没广场的两道水痕",
		"action": "从高廊看见水下市集，自选先后量完东、西两道刻尺。",
		"out": "两尺入册，开钟楼堤门。",
		"ch": 0,
		"group": "雾港潮刻",
		"steps": [
			"C.C1",
			"C.C2|C.C3",
			"$尺"
		],
		"pre": "W2",
		"battles": {}
	},
	"W4": {
		"title": "留给船的四秒",
		"action": "设四秒缓冲，拉停旧凸轮，亲眼看见雾岬的错误闪光消失，再试放水。",
		"out": "市集暂时退水，开放升降笼与回城高梯。",
		"ch": 0,
		"group": "雾港潮刻",
		"steps": [
			"T.T1",
			"T.T2",
			"T.T3"
		],
		"pre": "W3",
		"battles": {}
	},
	"W5": {
		"title": "第一块港牌",
		"action": "坐笼落到广场，选定晨市或静港，和芬恩挂港牌，让玛拉报港名。",
		"out": "12 金币与雾港潮刻图，开单向返航艇。",
		"ch": 0,
		"group": "雾港潮刻",
		"steps": [
			"C.C5",
			"L.L1"
		],
		"pre": "W4",
		"battles": {}
	},
	"W6": {
		"title": "阁楼还差一个音",
		"action": "按铜簧磨痕在乐师阁楼复原一拍和弦，回廊远端可以听见。",
		"out": "古堡回访增加排练旋律。",
		"ch": 0,
		"group": "雾港潮刻",
		"steps": [
			"K.K4",
			"K.K1"
		],
		"pre": "W2",
		"battles": {}
	},
	"W7": {
		"title": "被水盖住的摊号",
		"action": "在贝壳庭以叫卖声配对三块旧摊砖。两种港规都能抵达。",
		"out": "三家旧摊的名字回到广场。",
		"ch": 0,
		"group": "雾港潮刻",
		"steps": [
			"C.C6",
			"C.C5"
		],
		"pre": "W4",
		"battles": {}
	},
	"W8": {
		"title": "让检修篮停一拍",
		"action": "在检修篮卡住前拉回慢摆，跟芬恩测试一次往返。",
		"out": "检修员回访可乘篮巡钟。",
		"ch": 0,
		"group": "雾港潮刻",
		"steps": [
			"T.T4",
			"T.T2",
			"T.T4"
		],
		"pre": "W4",
		"battles": {}
	}
}

const CHAPTERS := [
	"地图上的桥还在",
	"草浪里的旧渡",
	"一座向下取水的市集",
	"第七码头的末班灯",
	"海上少记的一班人",
	"矿底的一条反向河",
	"火口和雪线之间",
	"让阿渡独自读一次图"
]

const ENDINGS := {
	"east": [
		[
			"落款渡簿",
			"渡簿添上“末班灯手季秋”，奈何桥亭换上署名木牌。栗婆次日坐到桥边，给等船的人照一段路。"
		],
		[
			"落款种谱",
			"渡簿记“灯已交班”，季秋将本名签进家里的种谱。午夜瓜棚出现新苗，栗婆在墓前给孩子们分种子。"
		]
	],
	"west": [
		[
			"开晨市",
			"每天第一轮低潮将市阶留干。摊棚出现在石阶上，水高时架板抬起，常设高廊依旧能走。"
		],
		[
			"留静港",
			"把内港保为静水，接起绳桩和常浮码头。小艇能停在旧拱廊下，玩家踩浮板回到同一座广场。"
		]
	]
}
