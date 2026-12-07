# Cat House & Cat Album — Visual Review and Code-Only Redesign

Scope: `scripts/ui/cat_house_screen.gd`, `scripts/ui/cat_house_room_view.gd`, `scripts/ui/album_screen.gd`, and data modules `scripts/core/cat_house.gd`, `scripts/core/cat_house_catalog.gd`, `scripts/core/cat_album.gd`, `scripts/core/signature_cats.gd` (plus dependent `cat_catalog.gd` and `cat_view.gd`).
Viewport note: `project.godot` currently uses `720x1280` (`canvas_items`/`expand`, `gl_compatibility` mobile renderer), scaling `1.5x` onto `1080x1920` phones. All pixel values below reference the `720x1280` base (multiply fixed UI metrics by `1.5` if base viewport migrates to `1080x1920`; room art scales dynamically via `u = min(w, h * 1.45) / 100.0`).

---

## 1. Inventory

### UI & Rendering Files

- **`scripts/ui/cat_house_screen.gd`** (`CatHouseScreen extends Control`, **1,439 lines**, scene `scenes/cat_house.tscn`)
  - **Draws**: Pure code-built `Control` tree (`_build_ui()`, L248): `ColorRect` bg -> `SafeAreaContainer` -> `VBoxContainer` (`TopBar`, `RoomTabs`, `RoomFrame` clipping `CatHouseRoomView` + `BedroomLockOverlay`, `BottomPanel` with `ModeRow` / `FurniturePanel` / `CatsPanel`, `PhotoBar`), plus full-rect `ComfortOverlay`, `PhotoFlash` (`ColorRect`), and `ToastPill`. Styled via per-refresh `StyleBoxFlat` instances in `_apply_palette()` (L966) and `_apply_button_palette()` (L1091).
  - **Custom `_draw()` helpers**: `_Dot` (L1410, 2 concentric circles for claimable-bonus dot); `_Swatch` (L1424, 3 overlapping circles + hairline arcs for `primary/secondary/accent`). Embeds `FishIcon` (`scripts/ui/fish_icon.gd`, 99 lines) and `96x96` `CatView` thumbnails in `_rebuild_cats_picker()` (L833).
  - **Animations**: `_play_flash()` (L1300, white `flash_rect` alpha `0.72 -> 0.0`, `0.28 s`, `TRANS_QUAD`/`EASE_OUT`, skipped in `reduce_motion`); `_show_toast()` (L1310, holds `1.4 s`, fades `modulate:a` to `0.0` over `0.25 s`). No animations on room/mode/slot switch, buy/equip, cat add/remove, or Comfort modal open/close.
  - **Data read**: `CatHouse`, `CatHouseCatalog`, `CatAlbum`, `CatCatalog`, `Palette` (`color`, `blanket_color`, `is_night`), `GameState.fish`, `DailyPuzzle.today()`, `SaveManager` (`settings.reduce_motion`), `AppSettings.apply_accessibility_to_tree`, `LocaleUtil.format_number`.

- **`scripts/ui/cat_house_room_view.gd`** (`CatHouseRoomView extends Control`, **870 lines**)
  - **Draws**: Single flat `_draw()` (L331) on root `Control`, plus child `_cats_layer` (up to 6 `CatView` nodes) and top `_overlay` (`_RoomOverlay`, L794-870).
    - `_draw_wall_and_floor()` (L381): solid wall rect, alternating stripes (`w/10`), Bedroom wainscot rect, baseboard rect, solid floor rect, 5 horizontal plank lines.
    - `_draw_window()` (L408): flat sky rect keyed on `Palette.Phase`, crescent moon + 6 static star circles (night) OR 2 static 3-circle clouds + single flat alpha-`0.14` trapezoid sunbeam (day), rect mullions & sill.
    - 10 slot painters: `_draw_curtains` (L459, rod + 2 5-pt polygons + 1 dot on style 3), `_draw_painting` (L494, 4 simple style motifs), `_draw_shelf` (L535, plank + 4 book rects + circle vase), `_draw_rug` (L559, 2-3 concentric ellipses), `_draw_sofa` (L579) / `_draw_bed` (L603, rounded rects via `_draw_rounded_rect` calling `StyleBoxFlat.new()` inside `_draw()`), `_draw_lamp` (L623, 2 flat night glow circles + pole/table + trapezoid shade), `_draw_plant` (L657, 4 stem lines with circle tips + trapezoid pot), `_draw_scratcher` (L683, base + lined post + perch + vertical line/circle pom-pom), `_draw_cat_bed` (L705, 2 concentric ellipses), `_draw_toy` (L718, circle yarn + 1 arc + 3-pt tail).
    - `_RoomOverlay._draw()` (L830): floating hearts (2 circles + triangle), Photo Mode solid alpha `draw_rect` washes (`warm`, `polaroid`, `bw`, `night`), and 4 white border rects + `ThemeDB.fallback_font` caption for Polaroid.
  - **Animations**:
    - `_on_wander_tick()` (L276): `WanderTimer` every `6.5 s` (paused in Photo Mode, night, or `reduce_motion`). 35% chance bonded pair emits 1 heart; 55% chance a non-bonded cat linearly slides `position` to a free `_spot_anchor(0..5)` over `0.55 s` (`TRANS_SINE`/`EASE_IN_OUT`) while frozen in `WAITING`; else toggles `WAITING <-> SLEEPING`.
    - `pet_cat()` (L124): toggles `WAITING` (+ `look_up()`) <-> `SLEEPING`, spawns 3 hearts drifting up `38-58 px` with `sin(t*5)*6` sway over `1.25 s` (`0.55 s` static under `reduce_motion`).
    - Inherited `CatView` animations: blink (`3-6 s` day / `5-9 s` night), curl (`0.4 s`), wake stretch (`0.35 s`), breathing (`3 s` loop), rising `z` (`1.6 s`), night yawn (`12-25 s`), golden aura shimmer.
  - **Data read**: `CatHouse`, `CatHouseCatalog`, `CatAlbum`, `CatCatalog`, `Palette` (`is_night`, `phase`, `theme_changed`, `phase_changed`), `SaveManager` (`reduce_motion`), `Audio`, `DailyQuests`.

- **`scripts/ui/album_screen.gd`** (`AlbumScreen extends Control`, **1,353 lines**, scene `scenes/album.tscn`)
  - **Draws**: Code-built tree (`_build_ui()`, L203): `ColorRect` bg -> `SafeAreaContainer` -> `TopBar` (`BackButton`, `ProgressPill`, `ShardPill`), `TitleLabel`, `_AlbumBar` (`16 px`), 5-button `FilterBar`, `TouchScroll` -> 3-col `CatGrid` (`180x214` min `Button` tiles holding `136x136` `CatView` or `_SecretMark`), plus `DetailOverlay` modal (`600 px` `DetailCard`, `212 px` interactive `CatView` button, `InfoCard`, `FactCard`/`SourceCard`, `GoldenButton`, `CloseButton`).
  - **Custom `_draw()` helpers**: `_AlbumBar` (L1230, calls `StyleBoxFlat.new()` inside `_draw()`), `_DotMark` (L1255), `_StarGlyph` (L1269), `_PawBadge` (L1292), `_SecretMark` (L1306), `_HeartsRow` (L1327).
  - **Animations**: `open_detail()` fades `detail_overlay.modulate:a` `0 -> 1` over `0.18 s` (`TRANS_SINE`; `close_detail()` is instant); live `CatView` portraits blink/curl/shimmer inside tiles and modal. No filter, tile-press, progress-bar, or craft animations.
  - **Data read**: `CatCatalog`, `CatAlbum`, `Rooms.room_name_key`, `Palette` (`color`, `blanket_color`, `is_night`, `NIGHT["lamp"]`), `SaveManager` (`reduce_motion`), `AppSettings`.

### Data Modules

- **`scripts/core/cat_house.gd`** (`CatHouse`, **576 lines**): Save key `"cat_house"`. Room unlocks, furniture buy/equip/unequip, max `6` hosted cats/room, daily `+1` friendship & `2`-day pair bonding (`pair_days`), Comfort Score + style harmony (`+10` at 4, `+25` at 7 same-style slots), daily bonus `[5, 10, 15, 20]` fish at `[30, 80, 150, 250]` + weekly hint at `250+`, up to `24` photo records.
- **`scripts/core/cat_house_catalog.gd`** (`CatHouseCatalog`, **206 lines**): 2 rooms (`living_room`, `bedroom`) x 10 `SLOTS` x 4 styles (`0..3`: Cozy Classic, Pastel Meadow, Nordic Wood, Starry Velvet) = **80 items**. Fields: `id, room_id, slot, style, price, comfort, starter, primary, secondary, accent`. No geometry/silhouette metadata.
- **`scripts/core/cat_album.gd`** (`CatAlbum`, **476 lines**): Save key `"album"`. Syncs `SignatureCats.won_rooms()` (`rare_01..rare_09`), unlocks (Big Bed, weekly chest, milestones), `unseen`, `golden_shards` (`SHARDS_PER_CRAFT = 3`), Golden Fur craft, Legendary unlock, Golden Guest levels (`n % 15 == 0`), friendship `1..5`.
- **`scripts/core/signature_cats.gd`** (`SignatureCats`, **350 lines**): 24 room signature cats (`_LOOKS`: `fur, pattern, pattern_color, eyes[2], accessory, ears, tail`). Rooms `0..8` carry full coats + accessories; rooms `9..23` carry coats only (`ACCESSORY_NONE`). Also paired with `scripts/core/cat_catalog.gd` (**393 lines**, 40 album cats: 27 Common, 9 Rare, 2 Legendary, 2 Secret, 7 personalities, Golden Fur override).

---

## 2. Weak Points

### Visual & UX Deficiencies
1. **80 furniture items collapse to 10 flat recolors**: 8 of 10 drawers (`sofa`, `bed`, `lamp`, `plant`, `shelf`, `scratcher`, `cat_bed`, `toy`) never read `item["style"]`. Paying 1,950 fish for Starry Velvet draws the exact same boxy rectangles as the free starter piece, only purple. Living Room and Bedroom reuse identical geometry for 8 of 10 slots.
2. **Flat vector diorama with no light, shadow, or surface craft**: Zero contact shadows under furniture or cats, no wall/floor ambient occlusion, no fabric folds or wood grain, no top-left specular bevels, and uniform `1.4 px` dark lines everywhere. Night lamp glow is two hard concentric circles; interior colors only switch binary day/night instead of responding to `Palette.Phase` morning/evening warmth.
3. **Hosted cats slide like chess pieces**: `_on_wander_tick()` glides a static front-facing loaf (`WAITING`) straight across walls/furniture in `0.55 s`. No walking gait or horizontal facing, no jump/climb arc onto sofa/bed/scratcher/windowsill, no toy batting or pom-pom swatting, no curling *inside* the cat bed rim, and zero reflection of the 7 `CatCatalog` personalities (`sleepy`, `curious`, `playful`, `shy`, `lazy`, `princess`, `greedy`).
4. **Weak petting & broken depth layering**: `pet_cat()` only flips `WAITING <-> SLEEPING` with 3 polygon hearts (no happy squint, purr tremble, or rub-stroke gesture). All cats live in `_cats_layer` *above* the entire room `_draw()`, so rear cats draw over foreground props and cats never Y-sort against each other.
5. **Broken Photo Mode filters & mis-cropped capture**: `bw` paints `Color(0.28, 0.28, 0.30, 0.36)` (muddy grey tint over color, not monochrome); all filters are flat alpha rects without vignette, grain, or grading. `snap_photo()` crops `ViewportTexture` using logical `room_frame.get_global_rect()` without `get_viewport().get_final_transform()`, capturing the wrong region when `expand` scales `720x1280` to `1080x1920` or `20:9` phones.
6. **Cramped phone chrome & inconsistent styling**:
   - `CatHouseScreen` crowds 4 buttons into `TopBar`, shrinks the hero room to ~31% height (`400 px`), and previews 80 shop items with 3 tiny dots (`_Swatch`).
   - `AlbumScreen` crowds 5 rarity tabs (clipping Turkish labels), displays 40 identical front-loaf tiles on plain boxes, and puts `DetailCard` in a non-scrollable `VBoxContainer` that overflows with `large_text = true` (+20%).
   - `cat_house_room_view.gd` hard-codes 15+ hex colors outside `Palette`; `cat_house_screen.gd` and `album_screen.gd` duplicate ~180 lines of `StyleBoxFlat` and glyph helpers.

### Bugs & Mobile Performance Risks
- **Double-tap petting bug**: `CatHouseRoomView._gui_input` (L143) accepts both `InputEventScreenTouch` AND `InputEventMouseButton` while `emulate_touch_from_mouse=true` — one tap can fire `pet_cat()` twice in one frame (toggling sleep back to awake and double-incrementing `DailyQuests`). Same dual-event pattern in modal backdrop handlers.
- **Per-draw allocations**: `CatHouseRoomView._draw_rounded_rect()` calls `StyleBoxFlat.new()` ~15 times per `_draw()`; `AlbumScreen._AlbumBar._draw()` calls `StyleBoxFlat.new()` twice per draw.
- **Node/Timer/60fps bloat**: `AlbumScreen._rebuild_grid()` instantiates up to **40 `CatView` nodes** (5 `Timer` children each = **200 `Timer` nodes**), blinking off-screen tiles and ticking `_process()` + `queue_redraw()` at **60 fps** on every off-screen `golden_aura` cat. `CatHouseScreen` frees and recreates entire shop/cat grids (and dozens of `StyleBoxFlat`s) on every single equip or `fish_changed` signal.

---

## 3. Redesign Proposal (Code-Drawn Only)

Preserve every public class name, node variable, signal, method, and catalog ID/price/comfort unless noted.

### A. Cat House Room Diorama (`CatHouseRoomView`)

**1. 5-Layer Render Split (zero static room redraws during animation)**

| Layer (child order) | Redraw cadence | What it draws (pure `_draw` / shader) | `reduce_motion` |
|---|---|---|---|
| 1. `_ArchitectureLayer` | On room/theme/phase/resize | Multi-stop vertex-colored wall gradient, wallpaper motif (Living herringbone; Bedroom clouds + beveled wainscot), perspective wood planks + wood-grain arcs, wall-floor AO band (`18 px`, alpha `0.16 -> 0.0`), window frame/sill + 3-stop phase sky | Identical |
| 2. `_WindowSkyFx` | Clipped to window; 20 fps or shader `TIME` | 3-layer drifting clouds (`4-7 px/s`), twinkling 4-pt stars, moon halo, soft evening glow | Static frame |
| 3. `_FurnitureBackLayer` | On equip/theme/phase/resize | Back/wall/mid furniture (`curtain`, `painting`, `shelf`, `rug`, `lamp`, `plant`, `sofa`/`bed` back, `scratcher` post, `cat_bed` rear) with 3-ring contact shadows (`0.14/0.08/0.03`) + top-left `+12%` highlight / bottom-right `-12%` shade | Identical |
| 4. `_StageLayer` | Only moving actors/props | Y-sorted hosted `CatView` nodes (`_cat_nodes`) interleaved with foreground occluders (`cat_bed` front cushion lip, `sofa`/`bed` front arm edge, interactive `toy` & swinging `scratcher` pom-pom nodes) | Static spots |
| 5. `_LightingFx` + `_RoomOverlay` | Shader / active particles only | Feathered diagonal sunbeam polygon (`alpha 0.20 -> 0.0`) + 8 dust motes; evening/night `BLEND_MODE_ADD` radial lamp pool (`4.2 s` breath `0.94..1.06`); floating hearts/sparkles; Photo Mode `ShaderMaterial` + Polaroid frame | Static sunbeam/lamp; short static hearts |

**2. All 80 Furniture Items Differentiated (`scripts/ui/house_furniture_art.gd`)**
Create `class_name HouseFurnitureArt extends RefCounted` with `static func draw_slot(ci: CanvasItem, rect: Rect2, room_id: String, slot: String, item: Dictionary, night: bool, phase: int, is_front_pass: bool = false)`. Draw every slot in both room diorama AND shop thumbnails with real style geometry:

| Slot | Style 0: Cozy Classic | Style 1: Pastel Meadow | Style 2: Nordic Wood | Style 3: Starry Velvet | Bedroom Difference |
|---|---|---|---|---|---|
| `sofa` | Rolled-arm tufted sofa, turned legs | Scalloped shell-back sofa, round cushions | Tapered mid-century sofa, bolsters | Curved Chesterfield, gold nailheads | Swaps to spindle / floral-arch / slatted oak / moon-arch velvet bed + duvet |
| `rug` | Braided oval + fringe ticks | Scalloped daisy-petal medallion | Rectangular diamond-weave + tassels | Fringed Persian rug + crescent motif | Slightly wider bedside placement |
| `lamp` | Pleated linen shade + pull chain | Tulip bell shade + curved stem | Matte dome arc lamp | Brass globe / stained glass + moon charm | Nightstand + table lamp base |
| `curtain` | Gathered drapes + brass finials | Sheer scalloped panels + ribbon bows | Pleated linen on birch rod | Draped velvet swags + gold rope ties | Longer cozy floor-skimming drop |
| `plant` | Terracotta pot + split monstera | Cat-ear ceramic pot + trailing ivy | Fluted stoneware + fiddle-leaf fig | Gilded urn + glowing moon-fern | Compact windowsill/corner pot |
| `cat_bed` | Woven wicker basket + quilt rim | Plush blossom/berry nest | Bentwood curved pod + felt pad | Tufted royal velvet pillow + gold piping | Soft bolster front lip (`is_front_pass`) |
| `scratcher` | Sisal post + boxy perch + pom-pom | Curved branch tree + leaf perches | 2-tier minimalist birch tower | Velvet castle perch + dangling star | Warm padded sleeping cubby |
| `shelf` | Oak plank + books + steaming mug | Scalloped white shelf + mini tea set | Floating birch + geometric vases | Gilded shelf + mini globe & crystal | Books + alarm clock / bedtime candle |
| `painting` | Rolling sunlit hill oil frame | Pressed-flower botanical frame | Minimalist mountain linocut | Starry night gold-leaf canvas | Oval/diptych cozy frame proportion |
| `toy` | Wound wool yarn ball + trail | Felted mouse + feather wand | Birch wooden ball-track + bell | Shimmering star-plush wand + orb | Positioned near rug foreground |

**3. Hosted Cats: Walking, Climbing, Playing, Personality & Petting**
Keep `_cat_nodes: Dictionary` (`cat_id -> CatView`) and drive all hosted cats from one `_process(delta)` state machine (`_cat_brains[cid]`) on `CatHouseRoomView` (paused when `paused_wandering` or `reduce_motion`):
- **States & timings**:
  - `WALK` (floor waypoints, `92 px/s`): flips `cv.facing` (`-1/+1`), steps `cv.walk_phase` (`0.22 s`/step), bobs `abs(sin(walk_phase * TAU)) * 4.5 px`, sways tail (`±14°`), updates `_StageLayer` Y-sort order.
  - `CROUCH_JUMP` (to/from sofa, bed, window): `0.16 s` crouch (`scale(1.12, 0.85)`, `TRANS_QUAD`) -> `0.36 s` parabolic arc (`peak = 52 px`, `scale(0.92, 1.12)`) -> `0.18 s` land squash (`scale(1.14, 0.86) -> 1.0`, `TRANS_BACK`) + 4 dust-puff circles (`0.28 s`).
  - `CLIMB_SCRATCHER`: walks to scratcher base, executes 2 rapid trunk hops (`0.22 s` each, `rotation ±6°`) up the sisal post onto perch.
  - `PLAY_TOY` / `PLAY_POMPOM`: `0.38 s` paw-swipe lunge + recoil; toy prop rolls `16 px` and springs back (`0.65 s`, `TRANS_ELASTIC`); scratcher pom-pom swings `±26°` with damped pendulum decay (`1.3 s`).
  - `KNEAD` -> `SLEEP`: `0.55 s` alternating front-paw knead before curling inside `cat_bed` / `sofa` (`CatView.State.SLEEPING`).
- **Personality weighting** (from `CatCatalog.get_cat(cid)["personality"]`): `sleepy`/`lazy` nap 65% on sofa/cat_bed; `playful` favors toy/scratcher; `curious` favors window/plant; `princess` prefers sofa/bed center; `shy` prefers cat_bed/corners; `greedy` calls `look_up()` when items are bought/equipped. Bonded pairs stay adjacent on spots `0` & `1`, lean `4°` inward when sleeping, sync breathing, and emit a heart every `9-12 s`.
- **Petting (Tap + Rub)**: fix double-fire via `InputUtil.is_primary_tap_down(event)` (handles `ScreenTouch` only when emulated). Tapping or rubbing over a cat plays a `0.24 s` squash-bounce (`scale(1.12, 0.89) -> 1.0`, `TRANS_BACK`), `1.2 s` happy `^_^` eyes (`cv.happy_squint = 1.0`) + cheek blush, `0.4 s` purr micro-tremble (`±1 px`), 4 layered hearts + sparkles, and `Haptics.soft()`. Preserves `pet_cat(cat_id)` toggle & `cat_petted` signal.

**4. Real Photo Mode Shader & Accurate Capture**
- Replace `_RoomOverlay`'s flat wash rects with `shaders/photo_grade.gdshader` (`canvas_item`, `gl_compatibility`, `uniform sampler2D screen_tex : hint_screen_texture`, `uniform int mode`, `uniform vec2 lamp_uv`, `uniform float grain_amt`):
  - `0 (normal)` pass-through; `1 (warm)` golden lift + `0.20` warm vignette; `2 (polaroid)` warm highlights + muted teal shadows + procedural hash grain + textured cream Polaroid frame with inner bevel & corner tape + styled caption; `3 (bw)` true `dot(rgb, vec3(0.299, 0.587, 0.114))` luminance + S-curve + vignette; `4 (night)` moonlit indigo grade + radial warm bloom at `lamp_uv`.
- **Capture fix**: in `snap_photo()`, map `room_frame.get_global_rect()` through `get_viewport().get_final_transform()` (or snapshot via `SubViewport`) so PNG crop matches `room_frame` on every aspect ratio (`1080x1920`, `20:9`, desktop). Add corner viewfinder ticks, `0.12 s` shutter flash, and a tilted Polaroid print-slide toast (`0.35 s`, `TRANS_BACK`).

### B. Cat House Screen Chrome (`CatHouseScreen`)
- **Proportions & TopBar**: raise `ROOM_VIEW_MIN_HEIGHT` to `480.0` (~46% height) inside a warm double-rimmed storybook frame. Switch `TopBar` controls to compact drawn vector icons (`<` back, heart+score comfort pill with pulsing bonus pip, fish pill, camera glyph) so labels never collide in Turkish or `large_text`.
- **Visual Shop Cards & In-Place Updates**: replace 3-dot `_Swatch` with `_FurniturePreview` calling `HouseFurnitureArt.draw_slot()` in a `68x54` vignette; show a subtle style-harmony pill (`3/4`) in `FurniturePanel`. Stop `queue_free()`ing grids on every tap — patch existing card styles/labels in place. Buying/equipping triggers a `0.28 s` furniture bounce (`0.84 -> 1.06 -> 1.0`, `TRANS_BACK`) + sparkle burst inside `room_view`. Comfort modal opens with backdrop fade + card pop (`0.22 s`, `TRANS_BACK`).

### C. Cat Album & Collector Cards (`AlbumScreen`)
- **Header & Filters**: subtle warm paper-grain backdrop; `_AlbumBar` tweens fill over `0.35 s` (`TRANS_CUBIC`) with milestone ticks at 10/20/30/40; wrap `FilterBar` in horizontal `TouchScroll` (or icon + compact count pills) so Turkish rarity labels never truncate.
- **Collector Card Tiles**: each `Button` tile (`tiles[cid]`, keeping descendant `"Name"` `Label` and `MOUSE_FILTER_PASS`) gets a room-tinted inner vignette (`RoomTheme.floor_colors(room_index)` or starry midnight for Legendary/Secret), soft ground cushion, and distinct rarity trim: stitched cream border (Common), sky corner ribbon (Rare), GPU `shaders/foil_shimmer.gdshader` diagonal gold sheen (Legendary & Golden Fur — zero GDScript `_process`), plum velvet + corner stars (Secret). Locked non-secrets draw a full ear/tail/accessory sepia silhouette; locked Secrets show a midnight-velvet medallion with glowing `?` crest.
- **Grid Performance Fix**: add `idle_timers_enabled = false` on grid `CatView` tiles and drive blinking only on currently visible tiles from a single `AlbumScreen` timer (`scroll_vertical`-culled), eliminating 200 `Timer` nodes and 60 fps off-screen `golden_aura` redraws.
- **Detail Modal (`DetailCard`)**: wrap inner card content in `TouchScroll` if viewport is tight / `large_text = true`. Render the portrait on a miniature sleeping-spot vignette (`room_index` / `spot_key`) with soft halo; tap toggles sleep with hearts + `0.22 s` purr squash (`TRANS_BACK`). Open with `0.22 s` backdrop fade + card spring (`scale 0.92 -> 1.0`, `y +20 -> 0`); close with `0.15 s` fade. Golden Fur / Legendary unlock triggers a `0.45 s` golden ring + 8 star burst before updating look.

---

## 4. Shared Needs (Stage 1 Design System)

1. **`UiStyle` & Extended `Palette` (`scripts/ui/style/`)**:
   - Cached `StyleBoxFlat` builders (`paper_card`, `inset_panel`, `button_primary`, `button_secondary`, `pill_chip`, `rarity_frame`) keyed by `(variant, is_night)` — removes ~180 duplicated lines across screens and stops `StyleBoxFlat.new()` inside `_draw()`.
   - Semantic tokens: `paper`, `paper_inset`, `border_warm`, `shadow_warm`, `gold`, `coral_badge`, plus `Palette.phase_tint_color(col, phase)` so rooms and vignettes harmonize across Morning/Noon/Evening/Night.
2. **`DrawPrimitives` (`scripts/ui/draw_primitives.gd`)**:
   - `draw_contact_shadow` (3-ring feathered ellipse), `draw_soft_shadow_rect`, `draw_gradient_rect` / `draw_radial_glow` (vertex-colored `draw_polygon`), `draw_rounded_poly` (zero `StyleBoxFlat` allocation), and shared icons (`draw_heart`, `draw_star4`, `draw_paw`, `draw_camera`, `draw_back_chevron`, `draw_lock`, `draw_home`, `draw_sparkle`).
3. **`UiMotion` & `InputUtil`**:
   - `UiMotion.attach_press_bounce(btn)` (`0.95` press -> `0.16 s` `TRANS_BACK`), `UiMotion.open_modal` / `close_modal`, `UiMotion.pop_node` — all honoring `AppSettings.is_reduce_motion()`.
   - `InputUtil.is_primary_tap_down(event)` / `is_primary_tap_up(event)` — prevents `ScreenTouch` + emulated `MouseButton` double-fires everywhere.
4. **Upgraded `CatView` / `CatPainter` Hooks**:
   - Add `facing: int = 0`, `walk_phase: float = 0.0`, `happy_squint: float = 0.0`, `paw_swipe: float = 0.0`, `tail_sway: float = 0.0`, and `idle_timers_enabled: bool = true`. Upgrade fur rendering with soft gradient shading, belly/cheek volume, and clipped coat patterns shared by Board, Album, SignatureCard, and Cat House.
5. **Reusable `gl_compatibility` Shaders (`shaders/`)**:
   - `photo_grade.gdshader` (Photo Mode filters + night lamp bloom), `foil_shimmer.gdshader` (GPU Legendary/Golden sheen), `paper_grain.gdshader` (subtle storybook background warmth).

---

## 5. Tests to Keep Passing

All changes must preserve these headless suites (`godot --headless --path . --script res://tests/<file>`):

- **`tests/test_cat_house.gd`**: `CatHouseCatalog` (2 rooms, 10 `SLOTS`, 80 items, starter price `0`, buyable `150..2500`, positive comfort, 47 EN/TR keys); `CatHouse` (starter comfort `20`, buy/equip/reload, Bedroom unlock via fish `250` / `BEDROOM_UNLOCK_LEVEL` / comfort `>= 30`, max 6 cats/room, cross-room move, daily friendship +1 & 2-day pair bond, harmony `+10`/`+25`, daily bonus fish + weekly hint, photo persistence).
- **`tests/test_cat_house_screen.gd`**:
  - `CatHouseRoomView`: `cat_view_count()`, `pet_cat(cid)` returning `true` + emitting `cat_petted(cid)`, `refresh_room(rid)`, `FILTERS` (all 5 `StringName`s), `filter_mode`, clean drawing day/night with all 10 slots & hosted cats.
  - `CatHouseScreen`: vars `active_room`, `option_buttons`, `bedroom_lock_overlay`, `buy_bedroom_button`, `cat_picker_buttons`, `room_view`, `claim_bonus_button`, `photo_mode`, `top_bar`, `photo_bar`, `last_photo_path`; methods `set_room`, `set_slot`, `set_mode`, `open_comfort_modal`, `close_comfort_modal`, `is_comfort_modal_open`, `set_photo_mode`, `set_photo_filter`, `snap_photo`.
  - `MainMenu`: `house_button`, `house_dot`, `_refresh_house()`.
- **`tests/test_album.gd`**: `CatCatalog` (40 cats: 27/9/2/2, sequential `1..40`, 7 personalities, valid normal/golden `look()`, `rare_id_for_room(0..8)` & empty for `9`, full EN/TR localization); `CatAlbum` (unlock idempotency, `SignatureCats` sync, Big Bed / weekly chest, Golden Guest & shards, Golden Fur craft, Legendary unlock, friendship `1..5`, milestones).
- **`tests/test_album_screen.gd`**:
  - `CatView`: `custom_look`, `silhouette`, `golden_aura`, `show_badge`, `state`.
  - `SignatureCard`: `open_cat(id)`, `is_open()`, `cat_id`, `name_label`, `rarity_label`, `close()`, `closed` signal.
  - `AlbumScreen`: `FILTER_ALL`, `visible_tile_count()`, `set_filter()`, `open_detail()`, `close_detail()`, `is_detail_open()`, `refresh()`; vars `tiles` (`Button` with descendant `"Name"` `Label` showing `"???"` for locked secrets), `progress_label`, `shard_label`, `title_label`, `detail_name_label`, `detail_info_card`, `detail_fact_card`, `detail_source_card`, `detail_cat_view`, `detail_portrait_button` (toggles `WAITING <-> SLEEPING`), `detail_golden_button`, `detail_golden_tag`, `detail_secret_mark`.
  - `MainMenu`: `album_button`, `album_dot`, `_refresh_album()`; `GameScreen`: Big Bed + Golden Guest wiring.
- **`tests/test_signature.gd`**: `SignatureCats.look(0..23)` returns fresh copy with all 7 keys; rooms `0..8` exact traits; **rooms `9..23` must keep `accessory == ACCESSORY_NONE`** (L133 asserts this); `CatView` clears `_draw_sig_look` at end of `_draw()` and renders all 24 rooms x 5 kinds x 3 states x day/night x `40/120 px`.
- **`tests/test_touch_scroll.gd`**: `AlbumScreen.scroll_container` and `CatHouseScreen` `_slot_scroll` / `_opt_scroll` / `_cats_scroll` (read via `.get(...)`) must stay `TouchScroll` with `follow_focus = false`, tile/slot buttons must keep `MOUSE_FILTER_PASS`, and `detail_overlay` / `comfort_overlay` must block scrolling underneath.
- **`tests/test_day24_fixes.gd` & `tests/test_day27_balance.gd`**: preserve `CatHouseCatalog.BEDROOM_UNLOCK_LEVEL > FeatureUnlocks.CAT_HOUSE` and keep all 80 catalog prices/comfort values unchanged (`>= 70` buyable items totaling `45,000-58,000` fish).
