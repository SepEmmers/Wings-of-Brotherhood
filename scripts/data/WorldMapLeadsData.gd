class_name WorldMapLeadsData
extends RefCounted

## Wave A4: Single Source of Truth for Diegetic Story Leads, Wax-Seal Map Pins,
## Dense RDR2-Style Medieval Walled-City Town Plans, and Organic Cartographic Data.
## Zero objective arrows or quest spoilers: leads appear only when discovered
## (or baseline local rumors), and unmarked secrets appear ONLY after discovery.

const WorldAtlas := preload("res://scripts/world3d/WorldAtlas3D.gd")
const StoryDirectorScript := preload("res://scripts/world3d/StoryDirector3D.gd")

const STORY_LEADS: Array[Dictionary] = [
	# --- CHAPTER 1: BRABANT FENS & HEVERLEE VALLEY ---
	{
		"id": "ch1_copper_boiler",
		"caper_id": "copper_boiler_heist",
		"category": "main",
		"chapter": 1,
		"region_id": "brabant_fens",
		"global": Vector2(1214.0, 826.0),
		"glyph": "I",
		"title": "Boudewijn's Copper Still",
		"short_title": "Weir Still",
		"default_visible": true,
		"note": "Confiscated Bruges distillery boiler moored beside the Inquisitor Weir-Bastion. Anna warned against lighting up the pier in broad daylight.",
		"done_note": "Boiler hauled straight off the bastion pier and bolted into the Brabant water-mill.",
	},
	{
		"id": "ch1_prize_bull",
		"caper_id": "prize_bull_heist",
		"category": "main",
		"chapter": 1,
		"region_id": "brabant_fens",
		"global": Vector2(1046.0, 824.0),
		"glyph": "B",
		"title": "Lord Van Dalen's Prize Bull",
		"short_title": "Prize Bull",
		"default_visible": true,
		"note": "Champion Flemish red bull fenced behind Van Dalen's northern pasture wall. Ten silver groats posted for its return if anyone walks off with it.",
		"done_note": "Van Dalen's champion bull now grazes happily behind the Brabant water-mill.",
	},
	{
		"id": "ch1_dymphna_stones",
		"category": "ash",
		"chapter": 1,
		"region_id": "brabant_fens",
		"global": Vector2(1242.0, 996.0),
		"glyph": "A",
		"title": "Saints & Ash-Marks",
		"short_title": "Ash-Lintel",
		"default_visible": false,
		"note": "Anna's forward scout stashed dry beeswax on St. Dymphna's Ridge beside strange pre-abbey carvings that parish sheep refuse to approach.",
		"done_note": "Pre-abbey tomb carving showing a hooded figure feeding dragon hearts into a pit. Smells of cold iron and burnt horn.",
	},
	{
		"id": "ch1_tithe_still",
		"caper_id": "tithe_wagon_heist",
		"category": "main",
		"chapter": 1,
		"region_id": "heverlee_valley",
		"global": Vector2(1368.5, 882.0),
		"glyph": "T",
		"title": "Heverlee Tithe-Cart",
		"short_title": "Tithe-Cart",
		"default_visible": true,
		"note": "Confiscated parish copperware and abbey tithe silver parked under watch at Heverlee's South Canal Lock.",
		"done_note": "Tithe-wagon stripped clean at the canal lock. Bailiff Vermeer is still counting empty crates.",
	},
	{
		"id": "ch1_windmill_rig",
		"category": "main",
		"chapter": 1,
		"region_id": "heverlee_valley",
		"global": Vector2(1422.0, 802.0),
		"glyph": "G",
		"title": "Windmill Ridge Crown-Gear",
		"short_title": "Crown-Gear",
		"default_visible": false,
		"note": "Spare cast-iron crown-gear stored beside Heverlee's Windmill Ridge. Strong enough to double the Brabant waterwheel's torque.",
		"done_note": "Cast-iron gear lifted from Windmill Ridge. Parish priests were warned to watch for a boy with a soot-colored hound.",
	},
	{
		"id": "chain_lazy_hendrik",
		"beat_id": "chain_lazy_hendrik_p1",
		"category": "syndicate",
		"chapter": 1,
		"region_id": "heverlee_valley",
		"global": Vector2(1242.0, 836.0),
		"glyph": "H",
		"title": "Lazy Hendrik the Brewer",
		"short_title": "Hendrik",
		"default_visible": false,
		"note": "Debt warrant out for abbey apprentice Hendrik van de Kuip, hiding near West Farmstead after drinking four casks of malted barley.",
		"done_note": "Recruited Lazy Hendrik to run the Brabant waterwheel still. Swears the wheel does all the lifting.",
	},
	{
		"id": "ch1_finale_weir",
		"lead_aliases": ["ch1_finale_weir_reckoning"],
		"category": "main",
		"chapter": 1,
		"region_id": "brabant_fens",
		"global": Vector2(1186.5, 823.5),
		"glyph": "★",
		"title": "The Weir-Bastion Reckoning",
		"short_title": "Ch.1 Finale",
		"default_visible": false,
		"note": "Legate Boudewijn's catchpoles are marshalling at the Weir-Bastion ramparts after the stolen still. Light the signal brazier or repel a tax raid.",
		"done_note": "Repelled the weir raid alongside a scorched Captain Anna. Ghent quay ledgers list Bruges Ropewalk hands shipped east.",
	},

	# --- CORRIDOR B: GHENT <-> BRABANT ---
	{
		"id": "corridor_b_bartel_wreck",
		"lead_aliases": ["ash_corridor_b_wreck"],
		"category": "ash",
		"chapter": 2,
		"region_id": "brabant_fens",
		"global": Vector2(1032.0, 748.0),
		"glyph": "A",
		"title": "Bartel's Crashed Ash-Cage",
		"short_title": "Ash-Cage",
		"default_visible": false,
		"reveal_if_secret": true,
		"note": "Overturned iron dragon-transport cage half-buried beside the Ghent-Brabant meadow brook, surrounded by frost-cold ash casks.",
		"done_note": "A coastal sea-wyrm bent the iron bars outward and escaped Master Bartel's Ghent-to-Namur convoy.",
	},

	# --- CHAPTER 2: GRAND CITY OF GHENT & PORT OF BRUGES ---
	{
		"id": "ch2_leie_toll",
		"category": "main",
		"chapter": 2,
		"region_id": "ghent_city",
		"global": Vector2(906.0, 618.0),
		"glyph": "L",
		"title": "The Leie Toll-Chain",
		"short_title": "Leie Chain",
		"default_visible": false,
		"note": "Legate Boudewijn stretched an iron toll-chain across the River Leie at Sint-Michielsbrug to choke off unlicensed Brabant spirit barges.",
		"done_note": "Leie toll-chain snapped and sunk. River traffic moves freely past Korenlei again.",
	},
	{
		"id": "chain_ghent_printer",
		"category": "syndicate",
		"chapter": 2,
		"region_id": "ghent_city",
		"global": Vector2(968.0, 588.0),
		"glyph": "W",
		"title": "Willemijn's Forged Broadsheet",
		"short_title": "Broadsheets",
		"default_visible": false,
		"note": "Woodcut-carver Willemijn is wanted by the Ghent Watch for printing 'Legate Swan' satire pamphlets in an alley off Vrijdagmarkt.",
		"done_note": "Willemijn's Legate Swan broadsheets are plastered over every tavern door from Ghent to Brabant.",
	},
	{
		"id": "ch2_bruges_charter",
		"category": "main",
		"chapter": 2,
		"region_id": "port_of_bruges",
		"global": Vector2(255.5, 366.0),
		"glyph": "C",
		"title": "Bruges Staple-Charter",
		"short_title": "Bruges Charter",
		"default_visible": false,
		"note": "Boudewijn sealed the Bruges Ropewalk under an ecclesiastical Staple-Charter. Check the Kraanrei wharf chest for transfer rolls.",
		"done_note": "Recovered Boudewijn's charter and Master Bartel's quarry transfer roll. Clara's name is underlined twice in red wax.",
	},
	{
		"id": "ch2_finale_gravensteen",
		"lead_aliases": ["ash_ghent_gravensteen"],
		"category": "ash",
		"chapter": 2,
		"region_id": "ghent_city",
		"global": Vector2(868.0, 558.0),
		"glyph": "★",
		"title": "Gravensteen Blood-Ledger",
		"short_title": "Ch.2 Finale",
		"default_visible": false,
		"note": "Master Bartel moved a blood-ledger into Gravensteen Keep. Beware the copper Acoustic Ward-Bell mounted over the castle barbican.",
		"done_note": "Witnessed the chained Ochre Gale-Wing bled into crimson siphon-jugs beneath Gravensteen. Bartel's barge sailed east for Namur.",
	},
]

const SECRET_PINS: Array[Dictionary] = [
	{"id": "secret_sunken_bell", "region_id": "brabant_fens", "global": Vector2(1028.0, 876.0), "title": "The Sunken Bell of Reed-Hollow"},
	{"id": "secret_dymphna_echo", "region_id": "brabant_fens", "global": Vector2(1247.0, 1001.5), "title": "St. Dymphna's Echo Pocket"},
	{"id": "secret_willow_swing", "region_id": "brabant_fens", "global": Vector2(1086.0, 966.0), "title": "The Willow Rope-Swing"},
	{"id": "secret_fasting_cellar", "region_id": "heverlee_valley", "global": Vector2(1318.0, 706.0), "title": "Father Thomas's Fasting Cellar"},
	{"id": "secret_windmill_haystack", "region_id": "heverlee_valley", "global": Vector2(1404.0, 812.0), "title": "Windmill Daredevil Haystack"},
	{"id": "secret_wet_cellar", "region_id": "ghent_city", "global": Vector2(904.0, 606.5), "title": "The Wet Cellar (Midnight Ring)"},
	{"id": "secret_pigeon_king", "region_id": "ghent_city", "global": Vector2(942.0, 624.0), "title": "Graslei Pigeon-King Dovecote"},
	{"id": "secret_bad_poet_gargoyle", "region_id": "ghent_city", "global": Vector2(860.0, 550.0), "title": "Bad Poet's Gargoyle"},
	{"id": "secret_bruges_figurehead", "region_id": "port_of_bruges", "global": Vector2(244.5, 365.5), "title": "Low-Tide Mermaid Figurehead"},
	{"id": "corridor_a_toll_barrier", "region_id": "port_of_bruges", "global": Vector2(560.0, 515.0), "title": "Bruges-Ghent Toll-Barrier"},
	{"id": "corridor_c_bounty_post", "region_id": "heverlee_valley", "global": Vector2(1248.0, 872.0), "title": "Van Dalen's Bounty Post"},
]

# RDR2 / Braun & Hogenberg Style Dense Medieval Walled-City Town Plans:
# Cohesive hatched polygonal city quarters (`city_blocks`), organic asymmetrical curtain walls
# with gatehouses (`walls` / `gates`), closed river-connected canal loops (`water_splines`),
# stone bridges (`bridges`), and dark-ink hero architectural footprints (`buildings`).
const TOWN_BLUEPRINTS: Dictionary = {
	"port_of_bruges": {
		"walls": [
			[Vector2(34.0, -34.0), Vector2(46.0, -14.0), Vector2(44.0, 14.0), Vector2(28.0, 34.0), Vector2(-6.0, 36.0)],
		],
		"gates": [Vector2(44.0, 4.0)],
		"water_splines": [],
		"bridges": [
			{"pos": Vector2(-14.0, 4.0), "dir": Vector2(1.0, 0.0), "len": 8.0},
		],
		"streets": [
			[Vector2(-12.0, -28.0), Vector2(-8.0, 4.0), Vector2(-6.0, 30.0)],
			[Vector2(-8.0, 4.0), Vector2(14.0, 2.0), Vector2(44.0, 4.0)],
			[Vector2(10.0, -24.0), Vector2(12.0, 2.0), Vector2(16.0, 26.0)],
		],
		"city_blocks": [
			[Vector2(-6.0, -26.0), Vector2(8.0, -24.0), Vector2(8.0, -4.0), Vector2(-6.0, -5.0)],
			[Vector2(14.0, -24.0), Vector2(34.0, -22.0), Vector2(36.0, -4.0), Vector2(15.0, -3.0)],
			[Vector2(-4.0, 10.0), Vector2(10.0, 9.0), Vector2(12.0, 28.0), Vector2(-4.0, 27.0)],
			[Vector2(17.0, 10.0), Vector2(35.0, 9.0), Vector2(30.0, 27.0), Vector2(18.0, 27.0)],
		],
		"buildings": [
			{"pos": Vector2(-17.0, 4.0), "sz": Vector2(5.5, 16.0), "kind": "pier", "rot": 0.08},
			{"pos": Vector2(-1.0, -15.5), "sz": Vector2(11.0, 8.5), "kind": "hall", "rot": 0.0},
			{"pos": Vector2(22.5, -17.5), "sz": Vector2(18.0, 6.0), "kind": "hall", "rot": -0.04},
			{"pos": Vector2(24.0, 16.0), "sz": Vector2(8.5, 7.0), "kind": "house", "rot": 0.05},
		],
	},
	"ghent_city": {
		# Organic medieval Flemish curtain wall following the Scheldt/Leie river bends + 4 city gatehouses
		"walls": [
			[
				Vector2(-84.0, -30.0), Vector2(-78.0, -64.0), Vector2(-50.0, -86.0),
				Vector2(-10.0, -90.0), Vector2(32.0, -84.0), Vector2(74.0, -64.0),
				Vector2(96.0, -26.0), Vector2(102.0, 6.0), Vector2(88.0, 44.0),
				Vector2(62.0, 72.0), Vector2(16.0, 82.0), Vector2(-34.0, 78.0),
				Vector2(-70.0, 56.0), Vector2(-88.0, 16.0), Vector2(-84.0, -30.0),
			],
		],
		"gates": [Vector2(101.0, 4.0), Vector2(-86.0, 10.0), Vector2(-12.0, -88.0), Vector2(14.0, 80.0)],
		# Closed moat & Leie canal loop connecting cleanly into the main Scheldt/Leie spline at BOTH ends!
		"water_splines": [
			{"w": 2.2, "pts": [Vector2(14.0, -36.0), Vector2(-16.0, -68.0), Vector2(-52.0, -72.0), Vector2(-72.0, -48.0), Vector2(-56.0, -30.0), Vector2(-18.0, -26.0), Vector2(2.0, -14.0)]},
			{"w": 2.0, "pts": [Vector2(16.0, -44.0), Vector2(36.0, -22.0), Vector2(38.0, 22.0), Vector2(10.0, 52.0), Vector2(-18.0, 44.0)]},
		],
		"bridges": [
			{"pos": Vector2(-4.0, 2.0), "dir": Vector2(1.0, 0.0), "len": 11.0},
			{"pos": Vector2(37.0, -2.0), "dir": Vector2(1.0, 0.0), "len": 9.0},
			{"pos": Vector2(-34.0, -38.0), "dir": Vector2(0.85, 0.52), "len": 8.0},
		],
		"streets": [
			[Vector2(-86.0, 10.0), Vector2(-46.0, 14.0), Vector2(-16.0, 4.0), Vector2(14.0, 2.0), Vector2(52.0, -4.0), Vector2(101.0, 4.0)],
			[Vector2(-16.0, -76.0), Vector2(-15.0, -22.0), Vector2(-16.0, 18.0), Vector2(-20.0, 68.0)],
			[Vector2(16.0, -72.0), Vector2(15.0, -14.0), Vector2(15.0, 26.0), Vector2(14.0, 76.0)],
			[Vector2(-48.0, -30.0), Vector2(-46.0, 14.0), Vector2(-42.0, 58.0)],
			[Vector2(54.0, -56.0), Vector2(52.0, -4.0), Vector2(50.0, 54.0)],
			[Vector2(-62.0, 38.0), Vector2(-20.0, 44.0), Vector2(18.0, 44.0), Vector2(64.0, 34.0)],
			[Vector2(-38.0, -24.0), Vector2(12.0, -28.0), Vector2(64.0, -32.0)],
		],
		# Dense Braun & Hogenberg polygonal urban blocks aligned tightly to Ghent's streets & quays!
		"city_blocks": [
			# Korenlei & Patershol medieval quarters (west of River Leie)
			[Vector2(-42.0, -22.0), Vector2(-19.0, -20.0), Vector2(-20.0, 1.0), Vector2(-43.0, 8.0)],
			[Vector2(-74.0, -22.0), Vector2(-50.0, -24.0), Vector2(-49.0, 9.0), Vector2(-77.0, 5.0)],
			[Vector2(-42.0, 18.0), Vector2(-20.0, 10.0), Vector2(-21.0, 39.0), Vector2(-41.0, 35.0)],
			[Vector2(-76.0, 16.0), Vector2(-50.0, 18.0), Vector2(-47.0, 48.0), Vector2(-68.0, 42.0)],
			[Vector2(-40.0, 45.0), Vector2(-21.0, 47.0), Vector2(-22.0, 68.0), Vector2(-44.0, 62.0)],
			# Graslei & St. Bavo Three Towers urban core (between Leie & east canal)
			[Vector2(18.0, -24.0), Vector2(32.0, -24.0), Vector2(34.0, -3.0), Vector2(18.0, -2.0)],
			[Vector2(19.0, 7.0), Vector2(34.0, 6.0), Vector2(32.0, 38.0), Vector2(18.0, 39.0)],
			[Vector2(-12.0, -76.0), Vector2(12.0, -74.0), Vector2(11.0, -48.0), Vector2(-13.0, -52.0)],
			[Vector2(-12.0, 48.0), Vector2(12.0, 49.0), Vector2(10.0, 72.0), Vector2(-15.0, 70.0)],
			# Vrijdagmarkt Guild Bazaar & eastern merchants' quarter
			[Vector2(42.0, -54.0), Vector2(68.0, -48.0), Vector2(78.0, -30.0), Vector2(56.0, -32.0), Vector2(41.0, -34.0)],
			[Vector2(57.0, -26.0), Vector2(84.0, -22.0), Vector2(92.0, -2.0), Vector2(56.0, -6.0)],
			[Vector2(56.0, 4.0), Vector2(90.0, 8.0), Vector2(78.0, 32.0), Vector2(54.0, 32.0)],
			[Vector2(40.0, 8.0), Vector2(49.0, 6.0), Vector2(48.0, 32.0), Vector2(38.0, 32.0)],
			[Vector2(24.0, 46.0), Vector2(60.0, 42.0), Vector2(54.0, 64.0), Vector2(20.0, 68.0)],
		],
		"buildings": [
			# Gravensteen Castle Keep inside its moat
			{"pos": Vector2(-54.0, -53.0), "sz": Vector2(20.0, 19.0), "kind": "keep", "rot": 0.14},
			# Three Towers: St. Bavo Cathedral cruciform nave + Ghent Belfry
			{"pos": Vector2(2.0, -60.0), "sz": Vector2(13.0, 16.0), "kind": "shrine", "rot": 0.0},
			{"pos": Vector2(66.0, -14.0), "sz": Vector2(13.0, 11.0), "kind": "hall", "rot": 0.04},
			{"pos": Vector2(-42.0, 21.0), "sz": Vector2(11.0, 9.0), "kind": "tavern", "rot": 0.06},
		],
	},
	"brabant_fens": {
		"walls": [
			[Vector2(44.0, -95.0), Vector2(74.0, -95.0), Vector2(74.0, -73.0), Vector2(44.0, -73.0), Vector2(44.0, -95.0)],
		],
		"gates": [Vector2(44.0, -84.0)],
		# Closed millrace loop seamlessly rejoining the Dijle at BOTH ends!
		"water_splines": [
			{"w": 2.0, "pts": [Vector2(-6.0, 8.0), Vector2(-34.0, 10.0), Vector2(-60.0, 18.0), Vector2(-44.0, 42.0), Vector2(-24.0, 52.0)]},
		],
		"bridges": [
			{"pos": Vector2(-6.0, 12.0), "dir": Vector2(1.0, 0.0), "len": 10.0},
			{"pos": Vector2(-56.0, 22.0), "dir": Vector2(0.0, 1.0), "len": 8.0},
		],
		"streets": [
			[Vector2(-114.0, 18.0), Vector2(-58.0, 16.0), Vector2(18.0, 12.0), Vector2(64.0, 10.0), Vector2(118.0, 6.0)],
			[Vector2(28.0, -82.0), Vector2(24.0, -24.0), Vector2(22.0, 12.0), Vector2(36.0, 48.0), Vector2(100.0, 84.0)],
			[Vector2(-58.0, 16.0), Vector2(-68.0, 54.0), Vector2(-82.0, 86.0)],
			[Vector2(-58.0, 16.0), Vector2(-78.0, -32.0), Vector2(-92.0, -82.0)],
		],
		"city_blocks": [
			[Vector2(-78.0, -22.0), Vector2(-54.0, -20.0), Vector2(-52.0, 6.0), Vector2(-76.0, 8.0)],
			[Vector2(10.0, -20.0), Vector2(32.0, -18.0), Vector2(30.0, 2.0), Vector2(8.0, 4.0)],
			[Vector2(34.0, -4.0), Vector2(60.0, -2.0), Vector2(58.0, 24.0), Vector2(32.0, 24.0)],
			[Vector2(10.0, 18.0), Vector2(28.0, 18.0), Vector2(28.0, 34.0), Vector2(10.0, 32.0)],
		],
		"buildings": [
			{"pos": Vector2(-62.0, 14.0), "sz": Vector2(15.0, 11.0), "kind": "hall", "rot": 0.06},
			{"pos": Vector2(16.0, -12.0), "sz": Vector2(12.0, 9.5), "kind": "tavern", "rot": 0.02},
			{"pos": Vector2(44.0, 4.0), "sz": Vector2(13.0, 10.0), "kind": "hall", "rot": -0.03},
			{"pos": Vector2(58.0, -84.0), "sz": Vector2(17.0, 13.0), "kind": "keep", "rot": 0.0},
			{"pos": Vector2(-84.0, 88.0), "sz": Vector2(12.0, 8.0), "kind": "pier", "rot": -0.18},
			{"pos": Vector2(-94.0, -86.0), "sz": Vector2(18.0, 14.0), "kind": "pen", "rot": 0.05},
			{"pos": Vector2(102.0, 86.0), "sz": Vector2(11.0, 11.0), "kind": "shrine", "rot": 0.0},
		],
	},
	"heverlee_valley": {
		# Main River Dijle already flows right through Heverlee — zero detached vertical bar!
		"water_splines": [],
		"bridges": [
			{"pos": Vector2(12.0, -2.0), "dir": Vector2(1.0, 0.0), "len": 8.0},
		],
		"streets": [
			[Vector2(-104.0, 14.0), Vector2(-38.0, 4.0), Vector2(0.0, 0.0), Vector2(46.0, -8.0), Vector2(88.0, -18.0)],
			[Vector2(-14.0, -104.0), Vector2(-6.0, -34.0), Vector2(0.0, 0.0), Vector2(12.0, 42.0), Vector2(26.0, 74.0)],
		],
		"city_blocks": [
			[Vector2(-26.0, -16.0), Vector2(-6.0, -15.0), Vector2(-6.0, 18.0), Vector2(-24.0, 16.0)],
			[Vector2(18.0, -28.0), Vector2(38.0, -26.0), Vector2(36.0, -8.0), Vector2(18.0, -10.0)],
			[Vector2(-108.0, 8.0), Vector2(-80.0, 10.0), Vector2(-78.0, 30.0), Vector2(-106.0, 28.0)],
		],
		"buildings": [
			{"pos": Vector2(-15.5, -2.5), "sz": Vector2(12.0, 9.0), "kind": "tavern", "rot": 0.04},
			{"pos": Vector2(27.0, -18.5), "sz": Vector2(9.5, 8.0), "kind": "house", "rot": -0.06},
			{"pos": Vector2(82.0, -18.0), "sz": Vector2(11.0, 11.0), "kind": "mill", "rot": 0.2},
			{"pos": Vector2(-16.0, -110.0), "sz": Vector2(14.0, 19.0), "kind": "shrine", "rot": 0.0},
			{"pos": Vector2(28.5, 62.0), "sz": Vector2(11.5, 9.0), "kind": "keep", "rot": -0.1},
		],
	},
}


static func _resolve_tokens(txt: String) -> String:
	return txt.replace("{BOY}", GameState.player_name).replace("{DRAGON}", GameState.gold_dragon_name)


static func is_lead_complete(lead: Dictionary) -> bool:
	var lid := str(lead.get("id", ""))
	var bid := str(lead.get("beat_id", lid))
	var cid := str(lead.get("caper_id", ""))
	if GameState.is_story_beat_complete(lid) or GameState.is_story_beat_complete(bid):
		return true
	if not cid.is_empty() and GameState.is_caper_complete(cid):
		return true
	if bool(lead.get("reveal_if_secret", false)) and GameState.is_secret_discovered(lid):
		return true
	return false


static func is_lead_visible(lead: Dictionary) -> bool:
	var lid := str(lead.get("id", ""))
	if is_lead_complete(lead):
		return true
	if GameState.has_lead(lid):
		return true
	for alias in lead.get("lead_aliases", []):
		if GameState.has_lead(str(alias)):
			return true
	if bool(lead.get("default_visible", false)) and GameState.story_chapter >= int(lead.get("chapter", 1)):
		return true
	return false


static func get_visible_story_pins() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lead in STORY_LEADS:
		if not is_lead_visible(lead):
			continue
		var done := is_lead_complete(lead)
		var entry := lead.duplicate(true)
		entry["completed"] = done
		entry["display_note"] = _resolve_tokens(str(lead.get("done_note", lead.get("note", "")) if done else lead.get("note", "")))
		out.append(entry)

	var campaign: Dictionary = StoryDirectorScript.get_campaign_data()
	var discs: Dictionary = campaign.get("discoveries", {})
	for sec in SECRET_PINS:
		var sid := str(sec.get("id", ""))
		if not GameState.is_secret_discovered(sid):
			continue
		var ddef: Dictionary = discs.get(sid, {})
		var item_lbl := str(ddef.get("item_label", ""))
		var note := "Unmarked Flemish curiosity charted in ink."
		if not item_lbl.is_empty():
			note = "Recovered %s and charted this hidden landmark in ink." % item_lbl
		out.append({
			"id": sid,
			"category": "secret",
			"chapter": 0,
			"region_id": str(sec.get("region_id", "")),
			"global": sec.get("global", Vector2.ZERO),
			"glyph": "✦",
			"title": str(sec.get("title", sid)),
			"short_title": str(sec.get("title", sid)),
			"completed": true,
			"display_note": _resolve_tokens(note),
		})
	return out


static func get_pin_by_id(pin_id: String) -> Dictionary:
	for p in get_visible_story_pins():
		if str(p.get("id", "")) == pin_id:
			return p
	return {}


static func get_category_label(cat: String, completed: bool = false) -> String:
	var suffix := " • STAMPED" if completed else ""
	match cat:
		"main": return "MAIN LEAD" + suffix
		"ash": return "BARTEL ASH-TRAIL" + suffix
		"syndicate": return "SYNDICATE CHAIN" + suffix
		"secret": return "DISCOVERED SECRET"
		_: return "CHART NOTE"


static func get_category_colors(cat: String, completed: bool = false) -> Dictionary:
	if completed and cat != "secret":
		return {
			"wax": Color(0.38, 0.43, 0.34, 0.94),
			"rim": Color(0.76, 0.74, 0.56, 0.95),
			"tag": Color(0.68, 0.78, 0.60),
		}
	match cat:
		"main":
			return {
				"wax": Color(0.64, 0.14, 0.12, 0.98),
				"rim": Color(0.92, 0.76, 0.36, 0.98),
				"tag": Color(0.94, 0.56, 0.42),
			}
		"ash":
			return {
				"wax": Color(0.18, 0.35, 0.52, 0.98),
				"rim": Color(0.68, 0.84, 0.96, 0.98),
				"tag": Color(0.54, 0.80, 0.98),
			}
		"syndicate":
			return {
				"wax": Color(0.18, 0.44, 0.28, 0.98),
				"rim": Color(0.74, 0.88, 0.62, 0.98),
				"tag": Color(0.58, 0.88, 0.64),
			}
		"secret":
			return {
				"wax": Color(0.72, 0.54, 0.18, 0.96),
				"rim": Color(0.98, 0.90, 0.60, 0.98),
				"tag": Color(0.96, 0.84, 0.46),
			}
		_:
			return {
				"wax": Color(0.42, 0.32, 0.22, 0.95),
				"rim": Color(0.84, 0.74, 0.54, 0.95),
				"tag": Color(0.88, 0.80, 0.64),
			}
