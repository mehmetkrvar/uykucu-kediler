# Stage 1 Design System & Remaining Screens Review

> **Viewport contract:** `project.godot` uses a `720x1280` logical viewport (`canvas_items/expand`) and all headless layout tests assert `720x1280`. Every pixel token below is in **`720x1280` logical px** (multiply by **`1.5x`** for the `1080x1920` design grid; vector `_draw()` and dynamic Nunito fonts render natively crisp at `1080x1920` without changing `project.godot`).

---

## 1. Inventory

| File | Lines | What it draws & how (key functions) | Animations (target, timing, easing) | Data read |
|---|---:|---|---|---|
| `scripts/autoload/palette.gd` (autoload `Palette`, no `class_name`) | 283 | No direct `_draw`; owns child `DaylightLayer` (`layer 90`) + snapshot `CrossFade` (`layer 95`). `color()`, `blanket_color()`, `light_tint()`, `phase()`, `apply_saved_settings()`. | `NightCheckTimer` polls every `60.0 s`. Delegates `3.0 s` tint tween + `0.8 s` cross-fade to `DaylightLayer`. | `DAY` (5 keys), `NIGHT` (6 keys), `BLANKETS` (6 colors), `*_TINT`, `SaveManager` (`settings.night_mode`, `settings.warm_night`), OS clock. |
| `scripts/ui/daylight_layer.gd` (`DaylightLayer`) | 136 | Full-rect `ColorRect` `tint_rect` with `CanvasItemMaterial` `BLEND_MODE_MUL`; transient `TextureRect` viewport snapshot in `capture_before_flip()`. | `fade_to()`: `tint_rect.color` over `3.0 s` (`TRANS_SINE`, `EASE_IN_OUT`). `capture_before_flip()`: `modulate:a 1->0` over `0.8 s` (`TRANS_SINE`, `EASE_IN_OUT`). Snaps/skips under `reduce_motion`. | `SaveManager` (`settings.reduce_motion`), `Viewport.get_texture()`. |
| `scripts/core/app_settings.gd` (`AppSettings`) | 576 | No `_draw`; mutates `Label`/`Button`/`RichTextLabel` subtrees in `apply_accessibility_to_tree()` / `_apply_node_recursive()`, caches `dyslexia_variation()` (`FontVariation` on `ThemeDB.fallback_font`). | None. | `SaveManager` `"settings.*"`, `Audio`, `Palette`, `TranslationServer`, `GameState`, `LocaleUtil`, `CatData`/`LevelData`/`BoardState`/`RuleChecker`. |
| `assets/fonts/` (`Nunito-SemiBold/Bold/ExtraBold.ttf`) | 3 files | Imported `FontFile`s (`antialiasing=1`, `hinting=3`, `subpixel_positioning=4`, `msdf=false`). **Completely unwired**; every screen falls back to `ThemeDB.fallback_font`. | None. | None. |
| `scripts/tools/build_theme.gd` + `ui/theme/main_theme.tres` | 237 + 183 | SceneTree builder generating `Theme`: `default_font_size=34`, `default_font` unset; flat `StyleBoxFlat` for `Button` (r=28, 2px border, shadow 8/(0,4)), `Label`, `Panel`/`PanelContainer` (r=32, shadow 10/(0,4)). `_build_theme()`, `_configure_button()`, `_make_rounded_box()`. | None. | `Palette.DAY` (`bg`, `text`, `grid`) only. |
| `scripts/ui/fish_icon.gd` (`FishIcon`) | 99 | `_draw()` -> static `draw_fish()`: 4-pt tail polygon, 20-seg body ellipse, circular belly highlight, gill `draw_arc`, dot eye. Aspect `1.6:1`. | None. | `Palette.blanket_color(4)` (butter) & `color("text")`, optional `tint`/`flip`. |
| `scripts/ui/safe_area_container.gd` (`SafeAreaContainer`) | 112 | Layout `MarginContainer` (`base_padding=24`). `apply_safe_area()`, `_set_margins()`. | None. | `DisplayServer.get_display_safe_area()`, `screen_get_size()`, desktop window rect, viewport rect. |
| `scripts/ui/touch_scroll.gd` (`TouchScroll`) | 415 | `ScrollContainer` subclass; uses unstyled default engine scrollbars. `_input()`, `_handle_screen_touch/drag()`, `fix_child_filters()`, `_is_point_occluded()`. | Momentum coasting in `_process(delta)`: `exp(-6.5 * dt)` decay, `MIN_COAST=18`, `MAX_COAST=2800`, `SMOOTH=0.45`; `set_process(false)` when idle. | Descendant `BaseButton`/`Slider` rects, higher sibling `MOUSE_FILTER_STOP` overlays. |
| `scripts/ui/confirm_popup.gd` (`ConfirmPopup`) | 550 | Dim `ColorRect` `backdrop`, `SafeAreaContainer`, centered `PanelContainer` `card` (r=32, w=280..600), `message_label`, 2 `>=96 px` buttons (`NoButton`, `YesButton`). `_ensure_ui()`, `_apply_palette()`, `_apply_button_palette()`. | `open()`: root `modulate:a 0->1` in `0.18 s` (`TRANS_SINE`, `EASE_OUT`); instant on `close()` and `reduce_motion`. | `Palette` (`bg`, `text`, `grid`, `positive`), `SaveManager` (`reduce_motion`), `Audio`, `tr()`. |
| `scripts/ui/out_of_hints_popup.gd` (`OutOfHintsPopup`) | 652 | Clone of `ConfirmPopup` + `title_label`, disabled `watch_button` (`soon`), `buy_button` (overlaid `FishIcon` + `buy_label`), `close_button`. `_ensure_ui()`, `_refresh_buy_visuals()`, `_apply_palette()`. | `open()`: root `modulate:a 0->1` in `0.18 s` (`TRANS_SINE`, `EASE_OUT`); instant on `close()` and `reduce_motion`. | `Palette`, `Rewards.HINT_PRICE` (60), `GameState` (`fish`, `fish_changed`, `spend_fish`, `add_hints`), `SaveManager`, `Audio`. |
| `scripts/ui/daily_screen.gd` (`DailyScreen`) | 1045 | Flat `ColorRect` bg, `TopBar` (Back + Fish pill), `InfoCard` (weekday, size/tier, `_Paws`, `_Line`, `_Moon` + streak, 7 `_DayCircle` week strip), `FreezeCard` (`_Snowflake` + `FreezeBuyButton`), bottom `PlayButton` or `SolvedBox` (`ShareButton`), floating `Toast`, `ConfirmPopup`. Inner `_Art` (`ellipse`, `snowflake`, `paw`), `_Dot`, `_Line`, `_Paws`, `_Moon`, `_Snowflake`, `_DayCircle`. | `_wire_press_scale()` on `play_button` & `share_button` only: `scale->0.96` (`0.08 s`), back to `1.0` (`0.14 s`, `TRANS_SINE/OUT`). `show_toast()`: fade in `0.15 s`, hold `1.2 s`, fade out `0.25 s`. `DayCheckTimer` every `30 s`. | `DailyPuzzle` (spec, weekday, streak, week_status, freeze, result, share, board), `Rewards.FREEZE_PRICE`, `GameState`, `Palette` (+ blankets `0/3/4`), `SaveManager`, `AppSettings`, `LocaleUtil`, `Audio`, `Router`. |
| `scripts/ui/quests_screen.gd` (`QuestsScreen`) | 487 | `TopBar` + header + 3 rebuilt `PanelContainer` quest cards (tier label, title, `_QuestBar` + count, `Claim` button `156x88`) + `BonusCard` (`+50`). `_rebuild_quest_cards()`, `_apply_palette()`, `_QuestBar._draw()`. | None. | `DailyQuests` (quests, tiers, bonus, claim), `Palette` (+ blankets `1/2/3/4`), `GameState.fish`, `AppSettings`, `LocaleUtil`, `Audio`, `Router`. |
| `scripts/ui/pajama_screen.gd` (`PajamaScreen`) | 472 | `TopBar` + title/progress + `TouchScroll` of 7 stage `Button` rows (`82 px`, overlaid `_StageBadge` 44px circle drawing number/`✓` with `ThemeDB.fallback_font`, name, size/tier, reward) + `GrandCard` + `PlayPajamaButton` (`108 px`). | `TouchScroll` coasting only. | `PajamaParty` (week, 7 specs, completed, board, `STAGE_FISH`), `Palette` (+ blankets `2/4`), `GameState`, `AppSettings`, `LocaleUtil`, `Audio`, `Router`. |
| `scripts/ui/zen_screen.gd` (`ZenScreen`) | 543 | `TopBar` (`Back` + text-only `solved_pill`) + `LockedCard` or `TouchScroll` of 4 section cards: 4x2 size grid (`56 px`), `T1..T9` stepper (`88x68`), 2-col 10 cat-kind toggles (`54 px`), 3-col 11 shape toggles (`54 px`), bottom `PlayZenButton` (`108 px`). | `TouchScroll` coasting only. | `ZenMode` (unlock, presets, kinds, config, solved), `ShapeLibrary.NAMES`, `Palette` (+ blankets `1/2/3`), `GameState`, `AppSettings`, `LocaleUtil`, `Audio`, `Router`. |
| `scripts/ui/settings_screen.gd` (`SettingsScreen`) | 950 | Standalone or `modal_mode` overlay; `TopBar` + `TouchScroll` of 6 section cards: Language (2 pills), Audio/Haptics (3 `HSlider`s + toggle), Theme/Sleep (3-way Night, Warm Night, Bedtime toggle + hour stepper), Accessibility (6 toggles), Controls (3-way Magnifier), Puzzle Assists (2 toggles), Reset button + version. | Modal `open()`: `modulate:a 0->1` in `0.16 s` (`TRANS_SINE`). `TouchScroll` coasting. | `AppSettings` (all 17 UI settings, `speak`, `set_accessible_label`), `Palette`, `Haptics.tick()`, `Audio`, `SaveManager`, `Router`. |

---

## 2. Weak Points

1. **Duplicated styling boilerplate & visual drift**: Seven scripts independently re-implement `_make_box`, `_apply_button_palette`, `_make_label`, `TopBar`, and `FishCounter` (`daily`, `quests`, `pajama`, `zen`, `settings`, `confirm_popup`, `out_of_hints_popup`), bypassing `main_theme.tres`. Corner radii drift (`16/18/20/24/26/28/32`), button heights drift (`54–92 px` vs the `96 px` spec), and font sizes span 20 arbitrary steps (`17..56 px`) with zero weight hierarchy.
2. **Unwired typography & narrow palette**: `Nunito-SemiBold/Bold/ExtraBold.ttf` are unused, leaving sterile Godot fallback text everywhere. With only 5–6 `Palette` keys, screens fake surfaces via inconsistent `.lightened()`/`.darkened()` hacks: `bg.lightened(0.28)` in `Quests`/`Pajama`/`Zen` clips `#FFF6EC` to harsh pure `#FFFFFF`, `SettingsScreen` hardcodes `Color("#2C241E")` and barely-visible `bg.lightened(0.04)` cards, and muted text drops to `0.55` alpha (below WCAG AA).
3. **Flat, utilitarian look instead of warm storybook**:
   - Flat single-color `ColorRect` backgrounds and flat `StyleBoxFlat` boxes with uniform 2 px outlines lack paper warmth, vertical shading, top highlights, stitched borders, or tactile 3D button lips.
   - `ZenScreen` is a wall of 31 text-only buttons (no shape silhouettes, kind icons, or board preview); `PajamaScreen` draws plain numbered circles instead of the 7 themed pajama items or weekly pattern swatch; `QuestsScreen` has no category icons or bonus chest art; `SettingsScreen` uses rectangular `"On"/"Off"` buttons instead of sliding switches and unthemed default Godot grey `HSlider` grabbers; `DailyScreen._Moon` fakes a crescent with an opaque `grid_col` cutout circle that breaks over gradients; `ConfirmPopup`/`OutOfHintsPopup` lack mascot warmth and `OutOfHintsPopup` hides current fish balance; `FishIcon` lacks outline and fins.
4. **Static feel & uneven touch feedback**: Six of the seven UI screens/popups have **no** button press-scale, modal pop-in spring, progress fill tween, or gentle idle glow on claimable buttons; `DailyScreen` wires press-scale to only 2 of its 4 buttons.
5. **Accessibility gaps**: `ConfirmPopup` and `OutOfHintsPopup` never call `AppSettings.apply_accessibility_to_tree(self)`. `AppSettings.dyslexia_variation()` wraps `ThemeDB.fallback_font` instead of Nunito, `fit_button_font` is skipped pre-layout when `size.x < 96`, screens override `focus` with `StyleBoxEmpty`, and `high_contrast_grid` does not boost UI borders or add non-color active indicators.
6. **Performance & allocation risks**:
   - `QuestsScreen._QuestBar._draw()` allocates 1–2 `StyleBoxFlat.new()` instances inside `_draw()` on every redraw.
   - `QuestsScreen._rebuild_quest_cards()` and `PajamaScreen._rebuild_stages()` `queue_free()` and rebuild their whole node trees on every tap/claim.
   - `ZenScreen._apply_palette()` allocates ~100 fresh `StyleBoxFlat` instances on every chip click (31 buttons x 3 styles + 6 cards).
   - `DaylightLayer.tint_rect` keeps a full-screen `BLEND_MODE_MUL` pass active at `Phase.NOON` when `color == Color.WHITE`.
   - `PajamaScreen` never connects `GameState.fish_changed`, leaving its fish counter stale if fish changes while open.

---

## 3. Redesign Proposal (Code-Drawn Only — Stage 1 Design System & Screens)

Create `res://scripts/ui/design/` with 5 pure-GDScript modules (`UiTokens`, `UiTheme`, `UiDraw`, `UiIcons`, `UiWidgets`) plus `build_theme.gd` / `main_theme.tres` updates. No image files, no addons, no `project.godot` edits.

### 3.1 Palette (Day, Night & Light Tints)
Preserve all existing `Palette` API (`DAY`, `NIGHT`, `BLANKETS`, `is_night()`, `color()`, `blanket_color()`, `phase()`, `light_tint()`, `theme_changed`, `phase_changed`) and keep the 6 original hex values exact (`test_daylight.gd` contrast >= 7.0 & `test_daily_screen.gd` `bg` match). Expand `DAY` and `NIGHT` with semantic tokens:

| Key | Day | Night | Role |
|---|---|---|---|
| `bg` *(kept)* / `bg_bottom` | `#FFF6EC` / `#F5E5D1` | `#2B2440` / `#1E1830` | Screen gradient top -> warm bottom |
| `surface` / `surface_alt` | `#FFFBF5` / `#F6E9D7` | `#362E50` / `#2E2646` | Elevated card/popup face / recessed slot & track |
| `grid` *(kept)* | `#F3E3CC` | `#3A3155` | Board floor & neutral secondary button fill |
| `border` / `border_strong` | `#E2CCB0` / `#C4A484` | `#524675` / `#7C6DAE` | Soft outline / active or high-contrast outline |
| `highlight` / `shadow` | `#FFFFFF8C` / `#4A3B3229` | `#FFE9BE1F` / `#0B07186B` | Inner top bevel rim / warm sepia or indigo shadow |
| `text` *(kept)* / `text_muted` | `#4A3B32` / `#735F52` | `#F1E4D3` / `#C2B6CF` | Primary (>=7:1) / secondary ink (>=4.8:1 AA) |
| `positive` *(kept)* / `on_positive` | `#7BC47F` / `#233A25` | `#8BBF88` / `#19291B` | Primary CTA, solved, ON switch + crisp label ink |
| `accent` / `lamp` *(kept)* | `#F2A65A` / `#FFD98E` | `#EDB572` / `#FFD98E` | Honey reward/claim accent / bedside lamp glow |
| `warning` *(kept)* / `info` / `pajama` | `#E57373` / `#76B5D9` / `#B69AE6` | `#E0827E` / `#78A7C9` / `#A78ED6` | Destructive / freeze sky / pajama lavender |
| `backdrop` | `#3B2C227A` | `#100B1FB8` | Warm modal dim scrim |

- **Storybook backdrop shader (test-safe)**: Keep `_background: ColorRect` with `_background.color = Palette.color("bg")` (passes `test_daily_screen.gd`), and attach a cached `ShaderMaterial` (`UiDraw.backdrop_material(is_night)`) using a 12-line GL-Compatibility `canvas_item` shader: vertical mix `top_col -> bot_col` by `UV.y`, radial `glow_col` centered at `(0.5, 0.14)` (`alpha 0.09` day / `0.15` night), plus subtle `0.016`-amplitude hash grain (`fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453)`). Zero textures.
- **DaylightLayer optimization**: In `snap_to()` and on `fade_to()` finish, set `tint_rect.visible = not tint_rect.color.is_equal_approx(Color.WHITE)` to skip full-screen `BLEND_MODE_MUL` overdraw at Noon while preserving `tint_rect.color`.

### 3.2 Typography (Nunito Wiring & Type Scale)
Wire the 3 fonts into `build_theme.gd`, `main_theme.tres` (`default_font = Nunito-SemiBold.ttf`, `Button/fonts/font = Nunito-Bold.ttf`), and `UiTokens`:
- **Weights**: `&"body"` = `res://assets/fonts/Nunito-SemiBold.ttf`, `&"bold"` = `Nunito-Bold.ttf`, `&"display"` = `Nunito-ExtraBold.ttf`.
- **Scale** (`720x1280` logical px / `1080x1920` physical px):
  - `TYPE_HERO = 52` (`78`, ExtraBold) — MainMenu hero title.
  - `TYPE_TITLE = 42` (`63`, ExtraBold) — Screen headers, Daily `#N`.
  - `TYPE_H1 = 34` (`51`, ExtraBold) — Primary CTA, modal headings, Weekday.
  - `TYPE_H2 = 28` (`42`, Bold) — Section titles, secondary buttons, Fish/Streak counters.
  - `TYPE_BODY = 24` (`36`, SemiBold) — Quest names, toggle titles, modal body.
  - `TYPE_CAPTION = 20` (`30`, SemiBold) — Subtitles, meta, chips, weekday initials.
  - `TYPE_MICRO = 17` (`26`, Bold) — Tier tags, badges (hard floor `16 px`).
- Expose `UiTokens.font(weight: StringName) -> Font` so every custom `_draw()` stops using `ThemeDB.fallback_font`.

### 3.3 Spacing, Radii & Touch Targets
- **Spacing (`8 px` grid)**: `XS=4`, `SM=8`, `MD=16`, `LG=24`, `XL=32`. `SafeAreaContainer.DEFAULT_BASE_PADDING = 24`. Card padding `20x18` (modals `28x26`); section gap `16`.
- **Radii (`corner_detail=12`, `anti_aliasing=true`)**: `R_SM=14` (chips, tracks, steppers), `R_MD=20` (switches, nested cards), `R_LG=26` (buttons, list cards), `R_XL=32` (hero cards, popups), `R_PILL=999` (pills, toasts, progress bars).
- **Touch targets**: Primary CTA `>= 112 px`; Back / modal / standard actions `>= 96 px`; Pajama stage rows `>= 88 px`; dense grid chips (`Zen`, `Settings`) `>= 64 px` (raised from `54–58 px` while fitting `720x1280` via `TouchScroll`).

### 3.4 Buttons, Cards, Popups & Controls (States & Depth Tricks)
`UiTheme` caches every `StyleBoxFlat` by `(variant, is_night, high_contrast)` so taps allocate zero styleboxes. Also bake base `Button`, `HSlider`, `VScrollBar`/`HScrollBar`, and Theme Type Variations (`PrimaryButton`, `AccentButton`, `HeroCard`, `PillPanel`) into `build_theme.gd` / `main_theme.tres`.
- **3D "Pillow" Buttons (`UiTheme.apply_button(btn, variant)`)**:
  - **Normal**: `StyleBoxFlat`, `border_width_left/right/top = 2`, **`border_width_bottom = 6`** (tactile lip in `fill.darkened(0.18)` day / `0.26` night), `shadow_size = 10`, `shadow_offset = (0, 5)`.
  - **Hover**: `fill.lightened(0.04)`, `shadow_size = 12`, `shadow_offset = (0, 6)`.
  - **Pressed**: `border_width_bottom` collapses `6 -> 2`, `content_margin_top += 3` & `bottom -= 3` (text physically sinks), `fill.darkened(0.08)`, `shadow_size = 2`, `shadow_offset = (0, 1)`. Paired with `UiTheme.attach_press_feel(btn)`.
  - **Disabled**: `fill.lerp(surface_alt, 0.45)` at `0.62` alpha, flat `border_width_bottom = 2`, `shadow_size = 0`, label `text_disabled`, press-scale suppressed.
  - **Focus**: `3 px` outline (`accent` day / `lamp` night, `expand_margin = 3`)—replaces `StyleBoxEmpty`.
  - **Variants**: `PRIMARY` (`positive`/`on_positive`), `ACCENT` (`accent`/`text`), `SECONDARY` (`surface`/`text`), `CHIP_IDLE` / `CHIP_ACTIVE` (blanket tint + `border_strong` + tiny check dot), `DANGER_GHOST` (`surface` + `warning` border/text).
- **Storybook Cards & Shared `UiDraw` Primitives**:
  - `UiDraw.draw_soft_shadow(ci, rect, radius, col, offset)`: 3 concentric expanded rounded-rect polygons (`-2/-5/-9 px`, alphas `0.45/0.25/0.12` of `col.a`) for softer shadows than single-pass flat drops.
  - `UiDraw.draw_gradient_rounded_rect(ci, rect, radius, top_col, bot_col)`: builds rounded contour points, interpolates per-vertex `PackedColorArray` by `y`, draws via single `ci.draw_polygon(pts, colors)`—smooth gradient with zero shaders.
  - `UiDraw.draw_inner_rim(ci, rect, radius, highlight_col)`: `1.5 px` warm top bevel arc inset `1.5 px`.
  - `UiDraw.draw_stitched_border(ci, rect, radius, col, inset=7.0, dash=9.0, gap=6.0)`: batched `draw_multiline()` dashed quilt seam inside hero cards (`Daily InfoCard`, `Quests BonusCard`, `Pajama GrandCard`, modals).
  - `UiDraw.draw_progress_bar(ci, rect, ratio, track, fill, border, sheen)`: pure polygon rounded capsules + top sheen line (zero `StyleBoxFlat` allocations inside `_draw()`), clamping tiny `ratio > 0` cleanly inside the left cap.
- **Popups (`UiWidgets.ModalShell`)**: Radial-vignette warm `backdrop`, stitched `Card` (`R_XL`, `border_width_bottom = 4`, shadow `22/(0, 10)`), decorative sleeping-cat ears + tiny blush peeking over the card's top border (`mouse_filter = IGNORE`), spring entrance (`scale 0.90->1.0`, `0.24 s`, `TRANS_BACK/OUT` + `alpha 0->1`, `0.18 s`), synchronous `close()`.
- **Sliders, Switches & Scrollbars**:
  - `UiTheme.apply_slider(slider)`: generates one cached `28x28` code-drawn `ImageTexture` knob (`Image.create`, soft shadow + warm cream circle + brown ring + specular highlight) for `grabber`/`grabber_highlight` + `12 px` rounded track (`surface_alt`) & `positive` fill.
  - `CozySwitch extends Button`: draws a rounded sliding pill track + shadowed cream thumb on the right (tweens thumb `0->1` in `0.14 s` `TRANS_CUBIC/OUT`) while preserving `Button.text` (`"On"`/`"Off"` / `"Açık"`/`"Kapalı"`) for `test_day23_screens.gd`.
  - `UiTheme.apply_scroll(scroll)`: slim `6 px` pill grabber (`border_strong` 55% alpha, transparent track) + subtle `18 px` top/bottom vertical-gradient edge fades when content overflows.

### 3.5 Code-Drawn Icons (`FishIcon` & `UiIcons`)
- **`FishIcon.draw_fish()` upgrade** (exact public signature preserved): add `1.4 px` rounded `ink` outline (45% alpha), dorsal & pectoral fins (`body.darkened(0.14)`), curved forked tail, upper-back warm shade polygon, pearly belly crescent (`body.lightened(0.32)`), gill arc, dark eye + white catchlight dot.
- **`UiIcons.draw(ci, id, rect, primary, secondary, ink)`**: scalable anti-aliased vector glyphs:
  - Chrome: `&"back"`, `&"close"`, `&"settings"`, `&"share"`, `&"lock"`, `&"check"`, `&"plus"`, `&"minus"`, `&"bulb"`, `&"clock"`, `&"globe"`, `&"speaker"`, `&"eye"`, `&"loupe"`, `&"sparkle"`.
  - Motifs: `&"paw"` (shaded main pad + 4 toe beans + highlight dots), `&"moon_star"` (**true crescent polygon** from two intersecting arcs—removes opaque cutout hack), `&"snowflake"` (6-arm crystal + center hex), `&"chest"` (wood chest + gold clasp + ribbon), `&"pajama_0"`..`&"pajama_6"` (warm milk mug, plaid swatch, striped sock, sleep mask, pillow, starry slipper, moon crown), plus `UiIcons.draw_shape_silhouette(ci, shape_name, rect, fill, ink)` rendering `ShapeLibrary.mask()`.

### 3.6 Motion Tokens, Idle Life & Touch Feedback
Centralized in `UiTokens` and gated by `UiTokens.motion_enabled()` (`not AppSettings.is_reduce_motion()`):
- **Press feedback**: `DUR_PRESS_DOWN = 0.07 s` (`TRANS_QUAD/OUT`, `scale = 0.96`) -> `DUR_PRESS_UP = 0.16 s` (`TRANS_BACK/OUT`, `scale = 1.0`) wired to **every** button via `UiTheme.attach_press_feel(btn)`.
- **Micro & progress**: `DUR_MICRO = 0.14 s` (`TRANS_CUBIC/OUT`, switch thumb, chip pop `1.04->1.0`); `DUR_PROGRESS = 0.30 s` (`TRANS_CUBIC/OUT`, bar fill).
- **Entrances & toasts**: `DUR_MODAL_IN = 0.24 s` (`TRANS_BACK/OUT`); `DUR_CARD_STAGGER = 0.05 s` per card (`+14 px` rise + fade `0.22 s`); toast slide `+10 px` + fade `0.16 s` in / `1.2 s` hold / `0.24 s` out.
- **Idle life (tween/timer driven, zero idle `_process`, off under `reduce_motion`)**: `2.6 s` `TRANS_SINE/IN_OUT` halo pulse on claimable Quest/Bonus buttons and `DailyScreen`'s `today` ring; `3.4 s` star twinkle beside `DailyScreen`'s moon; `4.0 s` subtle glint across reward `FishIcon`.

### 3.7 Accessibility Integration (`AppSettings`)
- **Large Text (`+20%`)**: Call `AppSettings.apply_accessibility_to_tree(self)` in `ConfirmPopup.open()` and `OutOfHintsPopup.open()`. Defer `LocaleUtil.fit_button_font()` once after layout when `btn.size.x < 96` so narrow chips never clip in Turkish + Large Text. Expose `UiTokens.scaled_font_size(base)` for `_draw()` labels.
- **Dyslexia Font**: Point `AppSettings.dyslexia_variation().base_font` to `Nunito-SemiBold.ttf` (keeping `variation_embolden = 0.18`, `spacing_glyph = 2`, `spacing_space = 4`). Keep `apply_accessibility_to_tree` assigning that exact cached `dyslexia_variation()` to standard `Label`/`Button` nodes without custom bold overrides so `test_day23_core.gd:211-212` (`get_theme_font("font") == dys`) passes untouched; optionally map explicit `FONT_BOLD`/`FONT_DISPLAY` overrides through `dyslexia_variation_for(base)`.
- **High Contrast**: When `AppSettings.is_high_contrast_grid()` is true, `UiTheme` boosts borders to `3 px` `border_strong`, raises `text_muted` alpha to `0.90`, and adds explicit `✓` glyphs to active chips/toggles so selection never relies on color alone.
- **Reduce Motion & Screen Reader**: `UiTokens.motion_enabled()` collapses tweens to instant and raises `TouchScroll` friction (`18.0` vs `6.5`); every control gets `set_accessible_label()` and a visible focus stylebox.

### 3.8 Per-Screen Redesign & Public API Preservation
Preserve all `class_name`s, public vars, signals, and methods:
- **`DailyScreen`**: Stitched gradient `InfoCard` with warm Weekday header band; true-crescent `_Moon` + twinkling star; shaded `_Paws`; breathing `today` ring; sky-tinted `FreezeCard`; press-scale on all 4 buttons. Keep `Background.color == Palette.color("bg")`, `week_circles[i].ring_color`, `paws.filled`, `freeze_confirm`.
- **`QuestsScreen`**: Category vector badge per quest; `UiDraw.draw_progress_bar()` with `0.30 s` fill tween (zero `_draw()` allocations); pulsing honey `Claim` button + `FishIcon`; drawn chest on `BonusCard`; **update 3 cards in-place** instead of `queue_free()`. Keep `claim_buttons`, `bonus_button`, `date_override`.
- **`PajamaScreen`**: Connect `GameState.fish_changed`; vertical dotted sleepover path connecting 7 stage badges; `pajama_0..6` icons + green check seal when solved; live mini swatch of `PajamaParty.pattern_for_week()` in `GrandCard`; `88 px` rows **restyled in-place** on `select_stage()`. Keep `stage_buttons`, `selected_stage`, `select_stage()`, `week_override`.
- **`ZenScreen`**: Compact live **Board Preview** strip at top of scroll (`ShapeLibrary.mask` mini grid + kind pips + tier paws); silhouette icons on shape chips & kind emblems on kind chips; `64 px` chip height; `X / 3` pill on Kinds header; update only changed chips via cached `UiTheme` boxes. Keep `size_buttons`, `kind_buttons`, `shape_buttons`, `config`, and all selection methods.
- **`SettingsScreen`**: `CozySwitch` toggles (preserves `Button` & `text`); code-drawn `HSlider` knob + `12 px` track; section header icons; `DANGER_GHOST` style on `ResetDefaultsButton` (**keep immediate reset on click** because `test_day23_screens.gd:181` asserts immediate reset on `reset_button.pressed.emit()`—adding a confirm popup requires updating that test). Keep all public control refs, `modal_mode`, `open()/close()/is_open()`, `closed`.
- **`ConfirmPopup` & `OutOfHintsPopup`**: Use `ModalShell` (peeking cat ears, vignette scrim, spring open, synchronous `close()`, `AppSettings.apply_accessibility_to_tree(self)`). `OutOfHintsPopup` adds a current-fish pill + glowing bulb icon and soft `"Soon"` badge on `watch_button`. Keep `confirmed`/`cancelled`, `purchased`/`closed`, `>= 96 px` buttons, and bottom-half placement on `ConfirmPopup`.
- **`SafeAreaContainer` & `TouchScroll`**: Keep existing APIs intact; add `SafeAreaContainer.current_insets() -> Vector4i` for floating toasts, slim warm scrollbars + overflow edge fades on `TouchScroll`.

---

## 4. Shared Needs (Stage 1 Design System Modules)

| Helper | API surface | Consumers across stages 1–8 |
|---|---|---|
| **`UiTokens`** | Semantic day/night colors, Nunito font resolver, type scale, spacing/radius/motion constants, `motion_enabled()`, `scaled_font_size()` | All screens, overlays & board views |
| **`UiTheme`** | Cached `StyleBoxFlat` builders (`apply_button`, `apply_card`, `apply_pill`, `apply_slider`, `apply_scroll`), `attach_press_feel()`, `apply_screen_backdrop()` | `MainMenu`, `GameScreen`, `Album`, `CatHouse`, `Daily`, `Quests`, `Pajama`, `Zen`, `Settings`, popups |
| **`UiDraw`** | `draw_soft_shadow()`, `draw_gradient_rounded_rect()`, `draw_inner_rim()`, `draw_stitched_border()`, `draw_progress_bar()`, `backdrop_material()` | Cards, `SleepProgress`, `Quests`, `MainMenu` room bar, `Album` bar, `IntroCard`, `LevelCompleteOverlay`, `RoomOwnerCard` |
| **`UiIcons`** | Unified vector icon painter (`paw`, `moon_star`, `snowflake`, `chest`, `back`, `settings`, `lock`, `star`, `pajama_0..6`, `draw_shape_silhouette`) + upgraded `FishIcon` | `Daily`, `Quests`, `Pajama`, `Zen`, `Settings`, `MainMenu`, `GameScreen`, `Album`, `CatHouse`, `LevelCompleteOverlay`, `OutOfHintsPopup` |
| **`UiWidgets`** | `build_top_bar()`, `FishPill`, `CozySwitch` (`extends Button`), `CozyToast`, `ModalShell` (scrim + spring card + peeking ears) | `Daily`, `Quests`, `Pajama`, `Zen`, `Settings`, `ConfirmPopup`, `OutOfHintsPopup`, `MainMenu` (`LockToast`), `CatHouse` & `Album` modals |
| **`CatPainter`** *(Stage 4 bridge)* | Pure static cat head/ear/fur/blush helper decoupled from `CatView` so small UI motifs match board cats | `CatView`, `PamukView`, `SleepProgress`, `ModalShell` peek, `IntroCard`, `GoodNightScene`, store icon |

---

## 5. Tests

| Test file | Covers | Must-pass invariants during redesign |
|---|---|---|
| `tests/test_daylight.gd` | `Palette`, `DaylightLayer` | `DAY`/`NIGHT` contrast `>= 7.0` (tinted `>= 85%` of base); text on all 6 `blanket_color`s `>= 4.5`; `*_TINT` subtle (`min channel >= 0.8`); `DaylightLayer` at `layer 90` with `BLEND_MODE_MUL` `tint_rect`; `fade_to` takes `~3.0 s` (snaps on `reduce_motion`); `capture_before_flip` safe headless; `theme_changed`/`phase_changed` emit once per change. |
| `tests/test_ui.gd` | `ConfirmPopup`, `SleepProgress`, `LevelCompleteOverlay` | `ConfirmPopup` starts hidden; `open()`/`close()` synchronous visibility; `yes_button`/`no_button` `>= 96 px` high and `global_position.y >= card_mid_y` (bottom half of card); `confirmed`/`cancelled`; backdrop tap, outside-card tap & Android back cancel; inside-card tap does not cancel. |
| `tests/test_hint_flow.gd` | `OutOfHintsPopup` | `is_open()`, `watch_button.disabled == true`, all 3 buttons `custom_minimum_size.y >= 96.0`, `buy_button.disabled` when `fish < 60`, spending `60` fish closes popup & emits `purchased`, `close_button` closes cleanly. |
| `tests/test_daily_screen.gd` | `DailyScreen`, `ConfirmPopup`, `FishIcon`, `Palette` | `Background` `ColorRect.color` equals `Palette.DAY["bg"]` / `NIGHT["bg"]`; `week_circles[i].state` & `ring_color == NIGHT["lamp"]`; `paws.filled`; `play_button.size.y >= 112`, `back`/`share`/`freeze_buy` `>= 96`; all controls inside `720x1280` with `freeze_card` above `play_button`; `freeze_confirm` flow; `toast_pill` + `toast_label == "Copied!"`; EN/TR & midnight refresh. |
| `tests/test_day22_screens.gd` | `QuestsScreen`, `PajamaScreen`, `ZenScreen` | `QuestsScreen.claim_buttons` (3 keys) & `bonus_button` pay +15/+25/+40/+50; `PajamaScreen.stage_buttons.size() == 7`, `select_stage(i)` updates `selected_stage`; `ZenScreen` `locked_card` vs unlocked `play_button`, `select_size`/`step_tier`/`toggle_kind`/`select_shape` update `config`. |
| `tests/test_day23_core.gd` | `AppSettings`, `LocaleUtil` | All defaults & clamping; `font_scale() == 1.20` when `large_text`; `apply_accessibility_to_tree` idempotent (20->24, 30->36, reverts cleanly); `dyslexia_variation()` has `spacing_glyph >= 2`, `spacing_space >= 4`, `variation_embolden > 0`, and `ctrl.get_theme_font("font") == dys`; TR/EN `describe_cell` & `strings.csv` audit. |
| `tests/test_day23_screens.gd` | `SettingsScreen` | Standalone & `modal_mode` `open()`/`close()`/`is_open()`; live TR<->EN, sliders, Night 3-way, Bedtime stepper, 6 accessibility & 2 assist toggles; `reset_button.pressed.emit()` resets defaults immediately (see §3.8); `haptics_toggle.text == "Açık"` in TR; Android back closes modal; zero overlap at `720x1280` including `large_text = true`. |
| `tests/test_day24_core.gd` & `test_day24_screens.gd` | `AppSettings`, `SettingsScreen` Controls | `magnifier_mode` defaults to `2` (Off), clamps `0..2`; `Toggle_smart_drag`/`chain_draw`/`last_cat_auto` absent from Settings; `magnifier_buttons[0..2]` live-sync to `GameScreen`. |
| `tests/test_touch_scroll.gd` | `TouchScroll` | All 5 scrollable screens (`Album`, `Settings`, `CatHouse`, `Zen`, `Pajama`) use `TouchScroll` (`follow_focus = false`, `MOUSE_FILTER_PASS` descendants); vertical drag cancels button/slider clicks, scrolls cleanly, coasts on flick (with `reduce_motion = false`), stops on hide, blocked by `MOUSE_FILTER_STOP` modals; horizontal drag moves `HSlider` without scrolling. |
| `tests/test_result_card.gd` & `test_smoke.gd` | `FishIcon`, `ConfirmPopup` | `FishIcon.draw_fish` renders cleanly in flying-fish layer (day/night, `720x1280` & `360x640`); `ConfirmPopup` restart confirmation works end-to-end in `GameScreen`. |
