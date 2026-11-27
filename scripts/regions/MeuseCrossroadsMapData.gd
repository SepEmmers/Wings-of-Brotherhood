extends RefCounted

## Phase 5 Expanded Borderland Region: Meuse Toll-Bridge & Noble Crossroads (`meuse_crossroads`, 2400x1600).
## Located southeast of Old Heverlee on the King's Highroad toward Namur:
##   West Bank   (x =   0..1040): The Gilded Boar Inn, Crossroads Smithy, village cottages, horse hitch & market stall
##   Meuse River (x =1040..1300): Wide navigable reach crossed by the Twin-Towered Stone Toll-Bridge (y = 668..832)
##   East Bank   (x =1300..2400): Lord Van Dalen's Stone Manor, Hayloft Barn, fenced livestock pastures & Namur Milestone

const WORLD_SIZE := Vector2(2400.0, 1600.0)
const WEST_PORTAL_RECT := Rect2(0.0, 680.0, 74.0, 144.0)
const WEST_ARRIVAL_SPAWN := Vector2(128.0, 752.0)
const BRIDGE_RECT := Rect2(1028.0, 668.0, 284.0, 164.0)
const NAMUR_SIGN_POS := Vector2(2280.0, 752.0)

const MEUSE_WATER_RECTS: Array[Rect2] = [
	Rect2(1040.0, 0.0, 260.0, 668.0),
	Rect2(1040.0, 832.0, 260.0, 768.0),
]

const ROAD_SEGMENTS: Array[Rect2] = [
	Rect2(0.0, 704.0, 1044.0, 96.0),      # West King's Highroad
	Rect2(1036.0, 684.0, 268.0, 132.0),   # Stone Bridge Deck
	Rect2(1296.0, 704.0, 1104.0, 96.0),   # East Highroad to Namur
	Rect2(430.0, 560.0, 96.0, 150.0),     # Inn Courtyard Spur
	Rect2(436.0, 796.0, 88.0, 130.0),     # Forge Lane Spur
	Rect2(1816.0, 496.0, 96.0, 214.0),    # Manor Avenue North
	Rect2(1660.0, 796.0, 84.0, 118.0),    # Pasture Lane South
]


static func get_water_rects() -> Array[Rect2]:
	return MEUSE_WATER_RECTS.duplicate()


static func get_bridges() -> Array[Dictionary]:
	return [
		{"id": "meuse_toll_bridge", "rect": BRIDGE_RECT, "walk": Rect2(1032.0, 680.0, 276.0, 140.0)},
	]


static func get_buildings() -> Array[Dictionary]:
	return [
		{"id": "inn", "name": "The Gilded Boar Inn", "rect": Rect2(340.0, 408.0, 224.0, 152.0), "col": Rect2(348.0, 452.0, 208.0, 104.0), "tex": "city_leuven_tavern_6a.png"},
		{"id": "smithy", "name": "Crossroads Smithy & Wheelwright", "rect": Rect2(376.0, 924.0, 176.0, 136.0), "col": Rect2(384.0, 962.0, 160.0, 94.0), "tex": "city_louvain_mason_4a.png"},
		{"id": "cottage_n", "name": "West Village Cottage", "rect": Rect2(660.0, 424.0, 152.0, 128.0), "col": Rect2(668.0, 462.0, 136.0, 86.0), "tex": "city_leuven_cottage_4c.png"},
		{"id": "cottage_s", "name": "South Village Cottage", "rect": Rect2(664.0, 944.0, 152.0, 128.0), "col": Rect2(672.0, 982.0, 136.0, 86.0), "tex": "city_cottage_4c.png"},
		{"id": "toll_west", "name": "West Toll-Bridge Gatehouse", "rect": Rect2(968.0, 558.0, 72.0, 110.0), "col": Rect2(972.0, 576.0, 64.0, 88.0), "tex": "prop_louvain_wall_tower.png"},
		{"id": "toll_east", "name": "East Toll-Bridge Gatehouse", "rect": Rect2(1300.0, 558.0, 72.0, 110.0), "col": Rect2(1304.0, 576.0, 64.0, 88.0), "tex": "prop_louvain_wall_tower.png"},
		{"id": "manor", "name": "Lord Van Dalen's Stone Manor", "rect": Rect2(1716.0, 304.0, 280.0, 188.0), "col": Rect2(1728.0, 356.0, 256.0, 132.0), "tex": "city_leuven_manor_7a.png"},
		{"id": "barn", "name": "Manor Barn & Hayloft", "rect": Rect2(2044.0, 384.0, 168.0, 136.0), "col": Rect2(2052.0, 422.0, 152.0, 94.0), "tex": "bldg_feed_barn.png"},
	]


static func get_pastures() -> Array[Dictionary]:
	# Cow Pasture: Rect2(1500, 916, 356, 252) with open North Pasture Lane gate (1660..1744)
	# and open South-West gate gap (1510..1604) so cattle can be driven out either way.
	var cow_fences: Array[Rect2] = [
		Rect2(1500.0, 916.0, 160.0, 10.0),
		Rect2(1744.0, 916.0, 112.0, 10.0),
		Rect2(1500.0, 916.0, 10.0, 252.0),
		Rect2(1846.0, 916.0, 10.0, 252.0),
		Rect2(1604.0, 1158.0, 252.0, 10.0),
	]
	# Sheep & Hog Pasture: Rect2(1916, 904, 284, 248) with open North gate gap (2012..2092)
	var sheep_fences: Array[Rect2] = [
		Rect2(1916.0, 904.0, 96.0, 10.0),
		Rect2(2092.0, 904.0, 108.0, 10.0),
		Rect2(1916.0, 904.0, 10.0, 248.0),
		Rect2(2190.0, 904.0, 10.0, 248.0),
		Rect2(1916.0, 1142.0, 284.0, 10.0),
	]
	return [
		{"id": "cow_pasture", "name": "Van Dalen Dairy Pasture", "rect": Rect2(1500.0, 916.0, 356.0, 252.0), "fences": cow_fences, "trough_pos": Vector2(1804.0, 976.0)},
		{"id": "sheep_pasture", "name": "East Fold & Hog Pen", "rect": Rect2(1916.0, 904.0, 284.0, 248.0), "fences": sheep_fences, "trough_pos": Vector2(2148.0, 964.0)},
	]


static func get_lantern_positions() -> Array[Vector2]:
	return [
		Vector2(416.0, 566.0),   # Gilded Boar Inn porch W
		Vector2(506.0, 566.0),   # Gilded Boar Inn porch E
		Vector2(464.0, 914.0),   # Crossroads Smithy forge hearth
		Vector2(734.0, 568.0),   # Village merchant stall post
		Vector2(1018.0, 672.0),  # West Toll-Bridge tower & brazier
		Vector2(1170.0, 676.0),  # Mid-Bridge North parapet lantern
		Vector2(1170.0, 824.0),  # Mid-Bridge South parapet lantern
		Vector2(1322.0, 672.0),  # East Toll-Bridge tower & brazier
		Vector2(1856.0, 518.0),  # Lord Van Dalen Manor courtyard lantern
		Vector2(2260.0, 706.0),  # Namur Highroad milestone lantern
	]


static func get_tree_positions() -> Array[Vector2]:
	return [
		# North-West woodland edge
		Vector2(120.0, 220.0), Vector2(240.0, 340.0), Vector2(180.0, 520.0),
		Vector2(440.0, 220.0), Vector2(630.0, 240.0), Vector2(850.0, 250.0), Vector2(900.0, 440.0),
		# South-West woodland edge
		Vector2(130.0, 960.0), Vector2(240.0, 1140.0), Vector2(180.0, 1360.0),
		Vector2(440.0, 1240.0), Vector2(620.0, 1340.0), Vector2(880.0, 1160.0), Vector2(920.0, 1380.0),
		# North-East Manor estate treeline
		Vector2(1450.0, 240.0), Vector2(1540.0, 440.0), Vector2(1600.0, 220.0),
		Vector2(2080.0, 220.0), Vector2(2260.0, 310.0), Vector2(2280.0, 540.0),
		# South-East pasture woods
		Vector2(1410.0, 1060.0), Vector2(1460.0, 1360.0), Vector2(1840.0, 1360.0), Vector2(2260.0, 1260.0),
	]


static func get_static_colliders() -> Array[Rect2]:
	var out: Array[Rect2] = [
		Rect2(-24.0, 0.0, 24.0, WEST_PORTAL_RECT.position.y),
		Rect2(-24.0, WEST_PORTAL_RECT.end.y, 24.0, WORLD_SIZE.y - WEST_PORTAL_RECT.end.y),
		Rect2(WORLD_SIZE.x, 0.0, 24.0, WORLD_SIZE.y),
		Rect2(0.0, -24.0, WORLD_SIZE.x, 24.0),
		Rect2(0.0, WORLD_SIZE.y, WORLD_SIZE.x, 24.0),
		Rect2(1036.0, 668.0, 268.0, 12.0),
		Rect2(1036.0, 820.0, 268.0, 12.0),
	]
	for wr: Rect2 in MEUSE_WATER_RECTS:
		out.append(wr)
	for b: Dictionary in get_buildings():
		out.append(Rect2(b["col"]))
	for p: Dictionary in get_pastures():
		var flist: Array = p["fences"]
		for fr in flist:
			if fr is Rect2:
				out.append(fr)
	for tp: Vector2 in get_tree_positions():
		out.append(Rect2(tp - Vector2(14.0, 8.0), Vector2(28.0, 18.0)))
	out.append(Rect2(NAMUR_SIGN_POS - Vector2(12.0, 10.0), Vector2(24.0, 18.0)))
	return out


static func get_scheduled_citizens() -> Array[Dictionary]:
	return [
		{
			"id": "innkeeper_hendrick", "name": "Innkeeper Hendrick", "role": "tavern",
			"faction": "merchant", "tex": "npc_hendrick", "spd": 42.0, "courage": 0.45, "hp": 3,
			"pos": Vector2(454.0, 580.0), "work_pos": Vector2(454.0, 580.0),
			"tavern_pos": Vector2(454.0, 580.0), "home_pos": Vector2(454.0, 568.0),
			"shelter_pos": Vector2(454.0, 566.0),
			"barks": {
				"dawn": ["Fresh ale on the tap—oatcakes still smoking!"],
				"day": ["Best roast pork between Louvain and Namur!"],
				"dusk": ["Step under the Boar's lantern, traveler!"],
				"night": ["Last pitcher before I bar the shutters."],
				"rain": ["Get in out of the squall—dry benches inside!"],
			},
		},
		{
			"id": "smith_godefroid", "name": "Smith Godefroid", "role": "smith",
			"faction": "merchant", "tex": "npc_city_cooper", "spd": 44.0, "courage": 0.58, "hp": 3,
			"pos": Vector2(464.0, 904.0), "work_pos": Vector2(464.0, 904.0),
			"tavern_pos": Vector2(490.0, 608.0), "home_pos": Vector2(430.0, 910.0),
			"shelter_pos": Vector2(452.0, 912.0),
			"barks": {
				"dawn": ["Bellows hot before the first wagon rolls in."],
				"day": ["Half the axles on the Highroad crack right at this ford."],
				"dusk": ["Iron's banked—Hendrick, pour a dark one!"],
				"night": ["Coals damped down till cockcrow."],
				"rain": ["Rain hisses sweet on a hot iron tire."],
			},
		},
		{
			"id": "minstrel_lieven", "name": "Minstrel Lieven", "role": "townsfolk",
			"faction": "civilian", "tex": "npc_louvain_student", "spd": 46.0, "courage": 0.26, "hp": 2,
			"pos": Vector2(880.0, 680.0), "work_pos": Vector2(880.0, 680.0),
			"tavern_pos": Vector2(420.0, 616.0), "home_pos": Vector2(420.0, 616.0),
			"shelter_pos": Vector2(420.0, 588.0),
			"barks": {
				"dawn": ["A silver groat for a ballad of the Meuse!"],
				"day": ["Toll-men take your coin, I only ask a copper!"],
				"dusk": ["Strike up the lute—the Boar's hearth is warm!"],
				"night": ["One more verse before the strings go slack."],
				"rain": ["Wet gut-strings snap—back to the tavern porch!"],
			},
		},
		{
			"id": "merchant_willem", "name": "Merchant Willem", "role": "merchant",
			"faction": "merchant", "tex": "npc_city_burgher", "spd": 44.0, "courage": 0.36, "hp": 2,
			"pos": Vector2(734.0, 580.0), "work_pos": Vector2(734.0, 580.0),
			"tavern_pos": Vector2(520.0, 608.0), "home_pos": Vector2(734.0, 560.0),
			"shelter_pos": Vector2(734.0, 562.0),
			"barks": {
				"dawn": ["Salt, wool, and lantern tallow—fresh from Louvain!"],
				"day": ["Van Dalen raises the bridge toll every saint's day."],
				"dusk": ["Ledger's balanced—time for Hendrick's spiced ale."],
				"night": ["Lock the strongbox twice on the Namur road."],
				"rain": ["Canvas over the wool bales, quick!"],
			},
		},
		{
			"id": "shepherdess_mieke", "name": "Shepherdess Mieke", "role": "shepherd",
			"faction": "civilian", "tex": "npc_villager_herdsman", "spd": 48.0, "courage": 0.34, "hp": 2,
			"pos": Vector2(1680.0, 886.0), "work_pos": Vector2(1680.0, 886.0),
			"tavern_pos": Vector2(545.0, 616.0), "home_pos": Vector2(2080.0, 540.0),
			"shelter_pos": Vector2(2080.0, 536.0),
			"barks": {
				"dawn": ["Count the dairy cows—the spotted one loves the ditch."],
				"day": ["Stay inside the rails, you wool-headed lot!"],
				"dusk": ["Herd's penned; crossing the bridge for warm stew."],
				"night": ["Hayloft's dry and quiet till dawn."],
				"rain": ["Sheep hate thunder worse than wolves!"],
			},
		},
		{
			"id": "bailiff_vandalen", "name": "Bailiff Van Dalen", "role": "noble",
			"faction": "watch", "tex": "npc_quartermaster", "spd": 44.0, "courage": 0.55, "hp": 3,
			"pos": Vector2(1856.0, 514.0), "work_pos": Vector2(1856.0, 514.0),
			"tavern_pos": Vector2(1340.0, 740.0), "home_pos": Vector2(1856.0, 502.0),
			"shelter_pos": Vector2(1856.0, 502.0),
			"barks": {
				"dawn": ["Every wheel that crosses my bridge pays the Lord's silver."],
				"day": ["Keep those muddy boots off the manor terrace."],
				"dusk": ["Boudewijn! Let me see the evening toll tally."],
				"night": ["Double the lantern watch by the silver plate."],
				"rain": ["Foul weather ruins good velvet."],
			},
		},
		{
			"id": "toll_captain_boudewijn", "name": "Toll-Captain Boudewijn", "role": "guard",
			"faction": "watch", "tex": "npc_city_guard", "spd": 48.0, "courage": 0.92, "hp": 4,
			"pos": Vector2(1020.0, 720.0), "work_pos": Vector2(1020.0, 720.0),
			"home_pos": Vector2(1018.0, 676.0), "shelter_pos": Vector2(1012.0, 672.0),
			"patrol_pts": [Vector2(1020.0, 720.0), Vector2(1320.0, 720.0), Vector2(1320.0, 780.0), Vector2(1020.0, 780.0)],
			"barks": {
				"dawn": ["Bridge beam's up—wagons single file!"],
				"day": ["Keep moving across the Meuse—no loitering on the arches."],
				"dusk": ["Light the bridge braziers before river mist rolls in."],
				"night": ["Who goes across Van Dalen's stone after dark?"],
				"rain": ["Slick flagstones—mind your footing!"],
			},
		},
		{
			"id": "bridge_watch_1", "name": "Watchman Pieter", "role": "guard",
			"faction": "watch", "tex": "npc_city_guard", "spd": 46.0, "courage": 0.85, "hp": 3,
			"pos": Vector2(600.0, 740.0), "work_pos": Vector2(600.0, 740.0),
			"home_pos": Vector2(980.0, 680.0), "shelter_pos": Vector2(980.0, 676.0),
			"patrol_pts": [Vector2(340.0, 740.0), Vector2(860.0, 740.0), Vector2(860.0, 774.0), Vector2(340.0, 774.0)],
			"barks": {
				"dawn": ["West crossroads clear from Heverlee."],
				"day": ["Eyes on the tavern yard—horse thieves love a busy inn."],
				"dusk": ["Lanterns lit along the King's Highroad."],
				"night": ["All quiet by the Boar and the smithy."],
				"rain": ["Hoods up—the road's turning to mire."],
			},
		},
		{
			"id": "bridge_watch_2", "name": "Watchman Arnout", "role": "guard",
			"faction": "watch", "tex": "npc_watchman", "spd": 46.0, "courage": 0.85, "hp": 3,
			"pos": Vector2(1560.0, 740.0), "work_pos": Vector2(1560.0, 740.0),
			"home_pos": Vector2(1340.0, 680.0), "shelter_pos": Vector2(1340.0, 676.0),
			"patrol_pts": [Vector2(1400.0, 742.0), Vector2(1860.0, 742.0), Vector2(1860.0, 560.0), Vector2(1860.0, 742.0)],
			"barks": {
				"dawn": ["Namur couriers rode past before sunrise."],
				"day": ["Manor avenue's open to honest folk only."],
				"dusk": ["Watch the pasture gates—cattle rustlers use dusk."],
				"night": ["Lantern bright on the estate road."],
				"rain": ["Rain's steady off the Meuse."],
			},
		},
		{
			"id": "estate_guard_1", "name": "Estate Guard Koen", "role": "guard",
			"faction": "watch", "tex": "npc_watchman", "spd": 46.0, "courage": 0.88, "hp": 3,
			"pos": Vector2(1740.0, 560.0), "work_pos": Vector2(1740.0, 560.0),
			"home_pos": Vector2(1820.0, 520.0), "shelter_pos": Vector2(1820.0, 506.0),
			"patrol_pts": [Vector2(1710.0, 540.0), Vector2(2020.0, 540.0), Vector2(1900.0, 860.0), Vector2(1680.0, 860.0)],
			"barks": {
				"dawn": ["Manor silver counted, horses fed."],
				"day": ["Lord Van Dalen's pastures are private ground."],
				"dusk": ["Checking the barn latch and dairy rails."],
				"night": ["No prowlers near the manor steps on my watch."],
				"rain": ["Even cattle thieves stay dry in this."],
			},
		},
		{
			"id": "patron_dirk", "name": "Drover Dirk", "role": "townsfolk",
			"faction": "civilian", "tex": "npc_louvain_weaver", "spd": 44.0, "courage": 0.28, "hp": 2,
			"pos": Vector2(692.0, 616.0), "work_pos": Vector2(692.0, 616.0),
			"tavern_pos": Vector2(458.0, 622.0), "home_pos": Vector2(736.0, 926.0),
			"shelter_pos": Vector2(458.0, 588.0),
			"barks": {
				"dawn": ["Hear tell riders from Namur spotted dragon-fire in the clouds!"],
				"day": ["Willem's wool prices jump higher than the Meuse in April."],
				"dusk": ["To the Gilded Boar—another round, Hendrick!"],
				"night": ["Hold the lantern steady, the mud's ankle-deep."],
				"rain": ["Dash for the inn eaves!"],
			},
		},
		{
			"id": "patron_katrien", "name": "Katrien of the Ford", "role": "townsfolk",
			"faction": "civilian", "tex": "npc_city_apothecary", "spd": 44.0, "courage": 0.28, "hp": 2,
			"pos": Vector2(772.0, 618.0), "work_pos": Vector2(772.0, 618.0),
			"tavern_pos": Vector2(492.0, 626.0), "home_pos": Vector2(734.0, 562.0),
			"shelter_pos": Vector2(734.0, 562.0),
			"barks": {
				"dawn": ["Fresh river herbs before the midday heat."],
				"day": ["Did you see Van Dalen's silver gleaming on the terrace?"],
				"dusk": ["Lieven's playing the Namur reel—sing along!"],
				"night": ["Home before the bridge fog settles."],
				"rain": ["My basket's soaked through!"],
			},
		},
	]
