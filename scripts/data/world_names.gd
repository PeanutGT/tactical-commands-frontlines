class_name WorldNames
extends RefCounted
## World names in Chinese and English (docs/world_story.md, 命名對照) and the
## line that ties each map to the story (地圖與故事連結), for the results
## screen and anywhere else that names the world.

## Chinese name to its English name, as docs/world_story.md fixes them.
const TERMS: Dictionary[String, String] = {
	"寰闌": "The Verge",
	"瀾洲": "The Riverlands",
	"天瀾河": "The Skyriver",
	"玄北原": "Northreach",
	"南熾群島": "The Emberisles",
	"西沙海": "The Sandsea",
	"天樞聯盟": "Polaris League",
	"赤原聯邦": "Redplain Federation",
	"鐵衡軍團": "Iron Standard Legion",
	"玄北諸部": "Northern Clans",
	"南熾海商盟": "Ember Mercantile League",
	"西沙商旅會": "Sandsea Caravan Guild",
	"共主會議": "Sovereign Council",
	"指揮院": "High Command Hall",
	"斷河之變": "The Riverbreak",
}
## Map name (a prefix, so 河城（大） finds 河城) to its place in the story.
const MAP_STORY: Dictionary[String, String] = {
	"河城": "斷河之變中第一個被炸毀橋梁的中央城市",
	"高台": "舊指揮院的觀測高地，三方都想拿下",
	"河谷": "大壩下游的長谷地，戰線在此被拉成橫向",
}
## Where every map so far lies.
const REGION: String = "瀾洲"


## "瀾洲 The Riverlands"; a name not in the table stays as it is.
static func term(zh: String) -> String:
	return zh + " " + TERMS[zh] if TERMS.has(zh) else zh


## "瀾洲 The Riverlands｜河谷：大壩下游的長谷地，戰線在此被拉成橫向" (no story for
## an unknown map, no name for an unnamed one).
static func map_line(map_name: String) -> String:
	var out: String = term(REGION)
	if map_name == "":
		return out
	out += "｜" + map_name
	for key: String in MAP_STORY:
		if map_name.begins_with(key):
			return out + "：" + MAP_STORY[key]
	return out
