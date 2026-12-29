# 3D 地形與河水的畫法

畫法只屬於畫面層；模擬只看 `GameMap` 的格子。有自己規則的四種新地形列在下面，其他地面花樣都只是裝飾。

## 新地形的規則（`scripts/sim/map/terrain.gd`）

| 地形 | 步兵速度 | 車輛速度 | 其他 | 地圖顏色 |
|---|---|---|---|---|
| 沼澤 | 50% | 30% | 不能挖壕溝或放物件 | (0,130,110) |
| 高作物田 | 90% | 90% | 裡面的步兵要到平常一半的距離才會被單位看到；車輛照樣看得到；不擋視線、不算掩護 | (200,220,80) |
| 泥地 | 80% | 45% | | (100,50,0) |
| 沙地 | 85% | 65% | | (240,190,160) |

- 平地是 100%。補給每公尺成本：沼澤 2.5、泥地 1.6、沙地 1.3、作物田 1.1（平地 1）。
- 總部、據點和無人機的固定視野不受作物田影響，跟壕溝一樣。
- 金黃、有立起來的麥稈的才是高作物田；淡黃殘株、犁田、綠色菜田是裝飾。
- `tools/paint_ground.py` 把新地形畫到河谷和河灣的 `terrain.png`，只動平地，避開道路、房屋、據點、出兵區、橋和淺灘。順序：地圖產生器 → `paint_ground.py` → `shape_ways.py` → `mend_roads.py` → Godot 匯入 → `save_roads.gd` → `place_houses.py` → `lay_hedges.py` → Godot 匯入。前三個和 `place_houses.py` 每張地圖只跑一次。
- 合議城整張由 `tools/real_map/make_heyi.py` 重做，步驟寫在檔頭；要改就改它再照步驟跑一次，不要手改圖檔。獨特模型在 `tools/blender/make_landmarks.py`，`map.json` 的 `buildings` 可加 `turn`（0 南、1 東、2 北、3 西）固定朝向，`props` 是水上的純裝飾（壞水閘、斷橋），不影響通行；加 `"land": true` 就放在地面（花園、鐵軌、路燈），省略 `length` 就照模型原尺寸。 對戰區內的路全在 `tools/real_map/heyi_roads.json`（主幹道 main、街道 street、土路 track，單位是格）。
- 市區地面：`map.json` 的 `files.paving` 指一張每格一像素的圖（紅＝磚、灰＝水泥、黑＝沒有），只影響外觀。shader 的 `paving_map`（R 磚、G 水泥）讀它；路邊改畫石緣和人行道，不鋪礫石，鋪面上不長草也沒有田。材質是 `art/ground/brick.png`、`slabs.png`。
- 連續街屋：`map.json` 的 `lots` 每筆是 [x, y, 寬, 高, 轉向（以 90 度為 1，可用小數）, 模型]，後兩項可省略。緊貼的房屋靠它分開；沒寫到的房屋照舊由相鄰格合併。

## 畫法

- `GroundMasks`：把每格的水、路、樹林、院落、田地做成兩張小圖。shader 和 `HeightField` 用同一條平滑曲線（3×3 格的 B-spline）去讀，所以路和河岸是曲線，而且畫出來的水線剛好在地面低於水面的地方。一格寬的小島一定露出來，一格寬的水道一定有水。
- `HeightField`：一般格子一個面；懸崖和河邊的格子切成 4×4，懸崖變成彎曲的岩壁，河床往下凹。單位站的高度也用它。
- `WaterFlow`：把河當成水壓問題解一次，得到每格的水流；會繞過小島，池塘和死水不流。出口是地圖上最靠下的那個開口。
- `Water3D`、`Bridges3D`、`GroundDetail3D`：水面；沿道路方向的筆直橋面與斷橋；蘆葦、草叢、石頭（純裝飾，不是掩體，拉遠不畫）。
- 田地分塊跟 `tools/dress_hegu.py` 排樹籬用的格線一致，樹籬會落在田邊。
- 材質由 `tools/make_ground_textures.py` 產生到 `art/ground/`，光影固定從左下來，跟場景的 Sun 一致。
- 看圖和量時間：`tools/shot_terrain.gd`（可指定旋轉與俯角、`--break` 炸橋、`--time`）。

## Shader 參數

### 水面 water_3d.gdshader

- `ripples`：水波法線圖，RG 是大波、BA 是細波
- `current`：每格的水流方向×速度，載入時由 WaterFlow 算出
- `flow_speed`：水流速度，每秒流過幾格
- `flow_cycle`：水紋循環秒數，太長會拉扯變形，太短會看出重複
- `ripple_scale`：大波、細波每格重複幾次，越大波越小
- `ripple_strength`：波面起伏強度
- `shallow_color`：淺水顏色
- `deep_color`：深水顏色
- `clear_depth`：多深（格）以後看不到河床，越大越清澈
- `cover_range`：岸邊與河心的不透明度
- `sky_color`：水面反射的天空色
- `mirror`：最少反射多少天空
- `sun_dir`：指向太陽的方向，要跟場景的 Sun 一致
- `sun_color`：波光顏色
- `glitter`：波光強度
- `foam_color`：泡沫顏色
- `foam_depth`：岸邊泡沫延伸到多深（格）

### 地面 terrain_3d.gdshader

- `soil_map`：每格的沼澤、高作物田、泥地、沙地（在共用檔）
- `ground`：13 種地面材質（RGB 顏色、A 高度）
- `tile_cells`：材質每幾格重複一次
- `field_turns`：每個田區的田埂方向
- `field_patch`：一個田區的邊長（格）
- `field_size`：一塊田的大小（格）
- `field_strength`：田地顏色跟草地差多少
- `low_shade`：最低地的亮度
- `high_shade`：最高地的亮度，讓高低看得出來
- `brightness`：地面整體亮度
- `saturation`：地面彩度，調低讓迷彩單位更明顯
- `level_h`：一級高度的世界高度
- `rock_slope`：多陡開始露出岩石、多陡全是岩石
- `noise_broad`、`noise_grain`：大色塊、細顆粒兩張 FastNoiseLite 貼圖（`art/ground/noise_*.tres`，載入時算一次，每個像素各讀一次）
- `broad_cells`、`grain_cells`：兩張貼圖各幾格重複一次
- `broad_strength`、`grain_strength`：兩層最多讓地面變亮或變暗多少，0 = 關掉
- `broad_warmth`：色塊亮處偏暖、暗處偏冷的程度
- `wheat_ppc`：每格幾個螢幕像素時麥田完全變平色（x）、幾個時紋理全出現（y）

### 共用 surface.gdshaderinc（前兩個都引用它）

- `map_size`：地圖大小（格）
- `cover_map`：每格的水、樹林
- `road_map`：離最近的主要道路、小路多遠，以及小路是不是村鎮街道（`road_lines.gd`，每格 4×4 點）
- `crop_map`：離高作物田的邊多深（`crop_fields.gd`，每格 4×4 點），讓麥田是直邊、收在樹籬內
- `use_map`：每格的院落、可作田地、淺灘、出兵區
- `decals`：地圖標示貼圖（據點圈、路線）
- `has_decals`：是否有標示貼圖
- `supply`：補給範圍
- `supply_overlay`：補給範圍顯示強度（L 鍵）
- `supplied_tint`：有補給的顏色
- `cut_off_tint`：斷補給的顏色
- `play_area`：可遊玩範圍
- `outside_dim`：範圍外變暗多少

### 蘆葦與草叢 ground_detail.gdshader

- `map_size`：地圖大小（格）
- `play_area`：可遊玩範圍
- `outside_dim`：範圍外變暗多少
- `wind`：風吹彎的幅度（格）
- `wind_pace`：風的快慢

### 散落物 scenery.gdshader

石頭、木頭、乾草、木箱、油桶、廢車（`Scenery3D.Family.CLUTTER`）是真的掩體，所以只改顏色，不刪也不移。沙包、圍欄和工事不受影響。

- `mute`：顏色往地面色靠多少（拉近 0.35、拉遠 0.72，由 `Scenery3D` 依縮放設定）
- `ground_tone`：要靠過去的地面色
- `presence`：畫出多少，拉遠時漸漸消失

## 道路與河流的寬度

畫面寬度集中在 `road_lines.gd` 開頭的三個常數，以真實寬度乘上車輛的放大倍率 4.4 訂出（1 格 = 20 m）：

| 種類 | 格子 | 畫出的寬度 | 材質 |
| --- | --- | --- | --- |
| 主要道路 | 2 格 | 1.8 格（36 m），可會車 | 深色柏油、輪跡、磨損中線、碎石路肩 |
| 村鎮街道 | 1 格 | 1.0 格（20 m） | 淺色石板、碎石邊 |
| 小路 | 1 格 | 0.9 格（18 m），一輛重戰車寬 | 兩道泥土車轍，中間長草 |
| 主要道路的橋 | 2 格以上 | 至少 2.15 格 | 橋面加護欄 |

- 路畫成平滑的線，不跟著格子轉角；規則仍看格子，所以畫面和格子最多差約半格到一格。
- `tools/shape_ways.py` 把太寬的主要道路收成 2 格，並把河面在空曠的河岸加寬；橋、渡口、據點、總部、房屋旁和路旁不動。每張地圖只跑一次。
- 河水：岸邊淺、有沙洲，離岸約 1 到 2.6 格往中央變成深色河槽（`water_3d.gdshader` 的 `channel_from`、`channel_color`、`shoals`）。

- 路的線（`road_lines.gd`）：過寬的地方取中線；三格內的短突出拿掉；繞一小圈的厚路口收成一點；從不同方向到據點或總部的路直接穿過去；到地圖邊的路畫出邊界；街道石板至少連續 14 點才換材質。
- `tools/mend_roads.py`：手工列出要補的路和要拿掉的短路，也補掉泥地、沙地、沼澤的破洞和尖角。
- `tools/place_houses.py`：院子跟著房屋一起轉；車子只停在路上且順著路、相隔至少 90 m；泥地、麥田、據點裡沒有殘骸；空地上單獨的矮牆和殘骸改成石頭、倒木、乾草。河谷兩岸最空的地方補石頭，讓掩體比例維持 35% 以上。

![道路與河流前後](screenshots/roads_river.jpg)
![細修前後](screenshots/map_cleanup.jpg)

## Relief

`tools/shape_relief.py` turns the short steep ramps of a map into hills (`relief.png`, named in map.json "files"), for the 3D view only; the rules keep reading height.png. Run it again after any change of heights, houses or points.

Contour maps: `tools/dump_heights.gd`, then `tools/draw_contours.py`; before and after in `docs/relief/`.
