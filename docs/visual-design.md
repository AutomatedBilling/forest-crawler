# Forest Crawler — visual design

Notes for a modder who can write prototypes and has not drawn Factorio art. Nothing here was implemented, and no sprites were made.

Checked against the local install: Factorio base **2.1.25** at `C:\Program Files (x86)\Steam\steamapps\common\Factorio`. Prototypes live in `data/base/prototypes/entity/spidertron-animations.lua` and `entities.lua`. Pictures live in `data/base/graphics/entity/spidertron/`. Official docs and the Terms of Service were checked separately; sources are at the end.

v0.1 stays on stock art. The stretch goal is a copper walker with a saw and four legs that actually meet the body.

---

## How a sprite gets into the game

Factorio loads PNG files while it builds prototypes. A picture is not an entity. An entity points at a file and says how to slice it.

A path like `__base__/graphics/entity/spidertron/torso/spidertron-body.png` reads the player's installed game. The file is not copied into the mod. `__forest-crawler__/graphics/...` reads a file you ship. The wiki modding FAQ states that icons and entity textures have to be PNG, and that the path is case-sensitive.

The fields that surprise people:

- **Sprite sheet, not a folder of frames.** One PNG holds many frames in a grid. `width` and `height` are one frame. `line_length` is how many frames sit on a row. The game finds the next frame by stepping across the sheet.
- **`direction_count` is rotation. `frame_count` is time.** The spidertron cabin uses `direction_count = 64` and does not play a looping animation. A lab or a mining drill uses `frame_count` because the machine cycles while sitting still. Mixing those up slices the sheet into garbage, and the load fails when the file is smaller than the grid you declared.
- **`scale = 0.5` is the high-resolution convention, not "draw this at half size."** Since 2.0 the game treats graphics as high definition and no longer uses a paired `hr_version`. This install has no `hr-spidertron-*.png` files. A frame that should be 32 screen pixels wide is drawn 64 pixels wide in the PNG, then shown with `scale = 0.5`. One tile is 32 screen pixels, so one tile of art is 64 PNG pixels. `util.by_pixel(x, y)` moves the sprite by screen pixels (it divides by 32). A socket you paint 30 pixels from the center of a `scale = 0.5` frame lands 15 screen pixels from center.
- **`shift`** slides that frame so the entity's feet, or the spidertron's center, sit on the logic position. The cabin is drawn with `shift = util.by_pixel(0, -19)` because the picture includes the dome above the body origin.
- **`draw_as_shadow = true`** on its own layer. The shadow is a separate image. The engine draws it as a shadow rather than as a normal sprite. Only one of `draw_as_shadow`, `draw_as_glow`, and `draw_as_light` can be set.
- **Layers stack.** A color picture, a tint mask, and a shadow are three definitions. Masks use `apply_runtime_tint = true`, which multiplies those pixels by the entity's color (for a spidertron, the player color).
- **Icons are square and get an outline from the game.** Item icons are 64×64. Technology icons in the base game are 256×256 (`icon_size = 256` on the spidertron technology). The game builds an outline from the alpha, so a hand-drawn black border becomes a second outline. Mipmaps for zoomed-out icons are generated automatically. The base files also contain hand-authored mipmaps packed to the right of the real icon, which is why `spidertron.png` is **120×64** (64+32+16+8) and `graphics/technology/spidertron.png` is **480×256** (256+128+64+32). A first icon should be a plain square. Leave the mip strip out until you care.

Medium sprite quality downscales high-definition art at load. Draw at the 2× size and set `scale = 0.5`, the same as the chest and the spidertron in this install. Skip `hr_version`. Old 1.1 tutorials still show a normal file plus an `hr_` file; that pattern is what 2.0 removed.

---

## 1. How the spidertron is drawn

The thing on screen is not one sprite. It is a rotating cabin, a hip ring that does not rotate, eight leg entities the engine poses, lights, a map icon, and a corpse.

### Cabin and hip ring

`spidertron_torso_graphics_set(scale)` builds the torso. `create_spidertron()` calls it with the vehicle scale and stores the result on `graphics_set`.

The rotating part is `animation`. `spidertron-body.png` is **1056×1104**: frames of **132×138**, `line_length = 8`, `direction_count = 64` (eight rows). Those 64 frames are the dome turning, including the red lamps and the rocket hardware. A second layer, `spidertron-body-mask.png` (**1040×800**, frames **130×100**, same 64-frame grid), is the recolor region, with `apply_runtime_tint = true`. `spidertron-body-shadow.png` (**1536×752**, frames **192×94**) is the same 64 facings with `draw_as_shadow = true`.

The hip ring is `base_animation`, and it is a single frame. `spidertron-body-bottom.png` is **126×106**, `direction_count = 1`. Looking at that file: it is the underside, and **eight ball joints are painted on it**. `spidertron-body-bottom-mask.png` (**124×90**) tints that ring. `spidertron-body-bottom-shadow.png` (**144×96**) is its shadow. The cabin's `render_layer` is `under-elevated`. The hip ring's `base_render_layer` is `higher-object-above`, so the dome draws over the inner ends of the legs and the legs appear to come out of the sockets.

`torso_rotation_speed` turns the cabin on its own. The legs and the hip ring do not spin with it. That split is why a saw has to live on the rotating part if it should aim with the driver, and why the sockets stay put while the dome turns.

There is also one water-reflection picture, `spidertron-body-water-reflection.png` (**448×448**). It is optional for a first redraw. The world looks normal on land without it.

### Legs are separate entities, and they are not a walk cycle

`create_spidertron()` creates eight `spider-leg` entities, `spidertron-leg-1` through `spidertron-leg-8`, via `make_spidertron_leg`. Each leg is hidden, not selectable, and has its own graphics set from `create_spidertron_leg_graphics_set(scale, leg_index)`.

`spider_engine.legs` is the mount list. Each entry names a leg entity and gives:

- `mount_position` — where the hip sits on the body, in screen pixels, multiplied by scale. Leg 1 is `util.by_pixel(15 * scale, -22 * scale)`. The eight mounts are four mirrored pairs.
- `ground_position` — where the foot wants to stand, in tiles. Leg 1 is `{2.25 * leg_scale, -2.5 * leg_scale}`.
- `walking_group` — `1` or `2`, so the legs step in two sets.
- `leg_hit_the_ground_trigger` — a small smoke puff. That is data, not a picture.

The engine bends the leg from mount to foot. The art is a straight segment the game rotates and stretches. The comment in `spidertron-animations.lua` says the legs do not support rotations, and the helper then forces `line_length = 1` and `direction_count = 1` after picking one cell out of the sheet.

Each leg segment is three pictures:

- a cap at the hip or the foot (`top_end` / `bottom_end`)
- a stretchable middle
- a knee joint between the upper and lower segments

Upper and lower are separate sets (thigh and shin). `get_leg_graphics_properties` gives the lengths, in tiles, of the caps (`top_end_length`, `bottom_end_length`). If those lengths do not match the art, the segment squashes. That is the main reason a leg redraw is a poor first sprite.

The sheets pack **eight leg sculpts side by side**, one column per leg index, plus extra rows:

| Sheet | File size | Frame | What the grid is |
|---|---|---|---|
| Lower cap A | 320×294 | 40×98 | 8 columns × 3 rows: color, shadow, tint |
| Lower stretch | 400×768 | 50×384 | 8 × 2 rows: color, shadow. No tint row. `scale = 0.25` |
| Lower cap B | 272×276 | 34×92 | 8 × 3 |
| Upper cap A | 336×258 | 42×86 | 8 × 3 |
| Upper stretch | 480×512 | 60×256 | 8 × 2. `scale = 0.25` |
| Upper cap B | 304×174 | 38×58 | 8 × 3 |
| Knee | 176×84 | 22×28 | 8 × 3: joint, shadow, tint |

The helper sets `x` from the leg index and `y` from the row. Leg 1 uses column 1. Leg 8 uses column 8. Row 1 is the colored metal, row 2 is `draw_as_shadow`, row 3 is `apply_runtime_tint` on the caps and the knee. The stretchable middles have no tint row, so player color hits the armor at the joint and the ends, not the whole limb. The stretchable art uses `scale = 0.25` (4 PNG pixels per screen pixel) so it survives being stretched.

Water-reflection files for the legs are single frames shared by every leg (`direction_count = 1` on those definitions). They are small and separate from the 8-column sheets.

Deleting four leg entities removes four of those posed sprites. It does not edit `spidertron-body-bottom.png`. The empty ball joints stay, because they were never leg entities. They are pixels on the hip ring. The cabin sheet does not carry those eight sockets; frame 0 of `spidertron-body.png` is the dome, the lamps, and the weapon pods. The wreck is a third painting: `spidertron-remnants.png` (**448×448**, one frame, `scale = 0.5`) includes the dead machine and its legs, with a tint mask beside it. A four-leg vehicle that dies on the stock corpse leaves an eight-leg wreck.

### Lights, map, icon

Lights are not painted pixels only. The red bulbs are in the cabin frames. On top of that, `light` is a glow plus four oriented cones using `__core__/graphics/light-cone.png`. `light_positions` (`spidertron-light-positions.lua`) is eleven lists, one entry per cabin facing, for the small eye lights. `eye_light` is the light size and color. A new body that keeps this table will glow in spidertron-eye places.

The minimap uses two more files, both **128×128** with `scale = 0.5`: `spidertron-map.png` and `spidertron-map-selected.png`. That icon is not the item icon.

The item is `item-with-entity-data` and already has the player-color pair:

```lua
icon = "__base__/graphics/icons/spidertron.png",
icon_tintable = "__base__/graphics/icons/spidertron-tintable.png",
icon_tintable_mask = "__base__/graphics/icons/spidertron-tintable-mask.png",
```

`icon` is the full machine. `icon_tintable` is the base the game recolors. `icon_tintable_mask` is the region that picks up the vehicle color. All three files are 120×64 because of baked mipmaps; the icon itself is the left 64×64.

### Why a car is a simpler picture, and still a bad first sprite

The car is one entity. Its `animation` is `direction_count = 64` and `frame_count = 2` (a short bob), split across stripe files because a single sheet would be enormous (frames about 201×172). A mask layer uses `apply_runtime_tint`. A light layer uses `draw_as_glow`. There is no second entity per wheel and no hip ring.

That is easier to reason about than a spidertron: one rigid body, many facings. It is still on the order of a hundred frames once you count the mask and the lights. The wooden chest is the real first sprite. Its `picture` is one layer, **62×72**, plus a shadow **104×40**, both `scale = 0.5`, one facing:

```lua
filename = "__base__/graphics/entity/wooden-chest/wooden-chest.png",
width = 62,
height = 72,
shift = util.by_pixel(0.5, -2),
scale = 0.5
```

The spidertron is a bad first reskin. The cabin is 64 soft-rendered facings, the hips are a second picture that must agree with `mount_position`, the legs are stretched parts with per-leg columns and aligned tint rows, the lights are a per-facing table, and the wreck is yet another painting. The car is the step after a chest. The spidertron is later.

---

## 2. What v0.1 can do with no new files

Scale, a tint, and sound references. The vehicle will still be a spidertron.

**Scale.** `create_spidertron` multiplies collision, selection, leg mounts, leg length, and the torso `scale` by the same number. The plan's **0.6** shrinks the stock art with the hitbox. No new PNG. The hip sockets shrink with it; they do not disappear.

**Color.** The gray metal, red lamps, and rocket pods are in the color layer. Only the mask layers recolor. `apply_runtime_tint` follows the entity color, which a placed spidertron takes from the player. Pointing the item at `icon_tintable` and `icon_tintable_mask` does the same job in the inventory: the icon repaints to that vehicle's color. It is not a prototype field that means "always copper."

A copper paint with zero new files is a static `tint` on those existing mask layers, with `apply_runtime_tint` turned off so the builder's green does not win. The same split works on the icon: layer `__base__/graphics/icons/spidertron-tintable.png` under `__base__/graphics/icons/spidertron-tintable-mask.png` and tint the mask. Leave `icon_tintable` / `icon_tintable_mask` off if the crawler should stay copper after it is picked up; leaving them on keeps the spidertron player-color behavior. Expect copper trim on a gray spidertron. The dome, the eyes, and the gun barrels stay.

**Legs in data.** Four `spider-leg` entities, two `walking_group`s, four of the eight mounts. Gameplay can do this. The picture still shows eight sockets. Four empty hips read more clearly than six legs on eight sockets. Either way it reads as a broken spidertron until the hip ring changes.

**Sounds.** Reference them. Do not copy the ogg files. The vehicle already points at `spidertron-vox.ogg`, `spidertron-activate.ogg`, `spidertron-deactivate.ogg`, the door sounds, and `sounds.spidertron_leg` (five `spidertron-leg-*.ogg` variations). Those can stay for movement. A buzz that reads as a saw is a later file if nothing in base fits; that search belongs with the gameplay prototype, not with a new sprite.

**What still looks like a spidertron.** The dome, the eight hips or the four empty ones, the leg shape, the red lamps, the rocket pods on the cabin (they are painted, so emptying `guns` does not remove them), the minimap silhouette, and the eight-leg wreck. Scale and copper trim will not change that read. The plan is right to accept it for v0.1 and to mention the empty sockets in the changelog so nobody files them as a bug.

---

## 3. Tiers of ambition

Rough time is for someone learning the tool, working in evenings, and checking the result in game at normal zoom. It is not artist-week estimates.

| Tier | What you change | New files | Time at the start | What the player sees |
|---|---|---|---|---|
| A | Scale about 0.6. Static copper tint on the existing masks and the item icon. Four legs in data. | None | Part of v0.1. An evening of prototype edits. | A small spidertron with copper trim, four walking legs, and four empty hips. |
| B | Icons only: saw blade, vehicle, technology. | 2 or 3 PNGs | A weekend, after Aseprite is less mysterious. | The tech tree and inventory are yours. The machine in the world is still tier A. |
| C | A saw attached to the cabin. Stock body and legs stay. | One saw sprite, or a 64-frame sheet | A few days if one sprite is rotated in script. One to two weeks if the saw is a real graphics layer. | A spidertron with a blade on the front. Hips and legs unchanged. |
| D | Edit the hip ring so four sockets are gone. | A copied, edited PNG (and its mask, or the tint looks wrong) | An afternoon of painting, then license bookkeeping. | A four-leg spidertron. Guns, dome, legs, icon, map, and wreck still give it away. |
| E | A new body: four sockets, a saw, copper painted in. Stock leg sprites kept by `__base__` reference. | Body, shadow, icons, map. Legs stay referenced. | A few weeks for a first pass that reads at normal zoom. | A crawler. The legs are still spidertron legs until a much later redraw. |

Tier E with original legs is a different project. Add the stretchable segments, the 8-column layout, the shadow and tint rows, and the joint lengths. That is several more weeks and it is the wrong place to learn.

### Conventions that eat a first attempt

- Sheets, not loose frames. `line_length = 8` and `direction_count = 64` means a grid of 64 frames, eight per row. Check the file size: spidertron's cabin is `132 * 8` by `138 * 8`.
- `scale = 0.5` on these sheets means the PNG is the high-resolution image. Doubling the pixels and setting scale 0.5 keeps the entity the same size. Setting scale 1 on a high-resolution sheet draws it twice as big.
- Shadows are their own layer with `draw_as_shadow = true`. A shadow baked into the color PNG will not sit on the ground the way the game's shadows do.
- Leg columns are variants, one per leg index. They are not the 64 turn facings. The engine turns the single cell it was given.
- Icons: 64 for items, 256 for technologies. The base files are wider than that because mipmaps are packed on the right. Generate mipmaps by omitting them; the game fills them in. Custom mipmaps are a later polish.
- Draw for normal zoom. The chest is readable because the planks are broad. Fine engraved lines on a crawler vanish at the zoom people actually play at. The saw has to be a big shape.
- Factorio's machines are a high three-quarter view, the same camera as the chest and the spidertron. A side view or a top-down blueprint will look pasted on. Wube's entities are soft rendered shapes. Bold pixel art can sit next to them if the silhouette is clear; it will not match the spidertron's shading, and it does not need to.
- Test by placing the prototype. Slicing errors (wrong `width`, forgotten row) show up immediately as a scrambled machine.

### Tier C, specifically

A layer added to the cabin `animation` has to supply the same 64 facings. One saw PNG dropped into that layer will not spin. The leg code can rotate one sprite because legs are a special system. The cabin cannot.

Two ways to attach a saw:

- Paint it into the cabin frames (or a second 64-frame layer). It turns with the torso, and it can have a shadow frame. That is most of the work of a new body, spent on a picture that still has eight hips.
- Draw one saw and rotate it at runtime with the torso orientation (`rendering.draw_sprite`, or the equivalent in the version you are on). One image, and it aims. It will not share the cabin's shadow, and the draw order takes fiddling. Good as a test of "is a front-mounted saw readable." Weak as the final art.

Tier D is the smallest pixel edit that removes empty hips: the bottom file is one 126×106 frame. The mask has to lose the same joints or copper blobs float on empty air. The cabin, the icon, the map, and the wreck still show the spidertron. Shipping that edit means forking a Wube PNG. Section 7 is why the recommended path skips that fork.

---

## 4. Tools and what to practice

**Aseprite** is the usual tool in this community for icons and sheets. It is built for frames, layers, and exporting a grid. **GIMP** is enough for a single icon and for painting on one frame (a hip ring, a shadow blob). It is clumsier once you have 64 frames. **Blender** is how you get 64 facings that agree with each other: model a box and a saw, render the turntable, assemble the sheet. Wube's spidertron is that kind of picture. Blender is a second skill. Use it when you are ready for the body sheet, not for the first icon. A 2015 forum tutorial, "Tutorial: Sprite-Sheet with Cinema4D," shows the old 3D-to-sheet idea and assumes 1.1-era export. Do not follow its file layout.

Practice in this order:

1. **Read a prototype tutorial, then tint something.** [Tutorial: Modding tutorial](https://wiki.factorio.com/Tutorial:Modding_tutorial) indexes the wiki set. [Gangsir's tutorial](https://wiki.factorio.com/Tutorial:Modding_tutorial/Gangsir), updated for 2.0, copies heavy armor and tints the icon. That is tier A as a learning exercise. [Tutorial: Modding FAQ](https://wiki.factorio.com/Tutorial:Modding_FAQ) covers the PNG path mistakes.
2. **Draw one icon.** The saw blade, 64×64, transparent background, no baked outline, no mipmap strip. Put it on the item. Look at it in the inventory and in the crafting list, where it is small.
3. **Draw one simple entity.** A chest-sized prop: one picture near 64×72 and one shadow, `scale = 0.5`, `shift` until it sits in the selection box. Place it. That teaches scale, shift, and `draw_as_shadow` without a sheet.
4. **Only then** a rotating body. Spidertron is one of the hardest entities in the base game to reskin. Starting there is why people bounce off Factorio art.

The field reference, now on the prototype docs rather than the old wiki pages:

- [Sprite](https://lua-api.factorio.com/latest/types/Sprite.html) and [SpriteParameters](https://lua-api.factorio.com/latest/types/SpriteParameters.html) (`scale`, `shift`, `draw_as_shadow`)
- [Animation](https://lua-api.factorio.com/latest/types/Animation.html) and [RotatedAnimation](https://lua-api.factorio.com/latest/types/RotatedAnimation.html) (`frame_count`, `line_length`, `direction_count`)
- [IconData](https://lua-api.factorio.com/latest/types/IconData.html) (64 versus 256, tint, generated mipmaps)
- [TechnologyPrototype](https://lua-api.factorio.com/latest/prototypes/TechnologyPrototype.html) (base game uses 256px technology icons)

The wiki page `Prototype/Sprite` only redirects there. Forum posts from 1.1 that show `hr_version` are describing a field 2.0 removed. The removal is in the [2.0.0 version history](https://wiki.factorio.com/Version_history/2.0.0): "Removed hr_version from all graphics definitions. The graphics are now always considered to be in high definition."

---

## 5. Recommendation

**v0.1:** tier A. Four legs in data, scale about 0.6, copper tint on the stock masks, stock sounds by path. It is visually a small spidertron with four empty hips and guns painted on a vehicle that cannot shoot. That is acceptable for a prototype whose job is to find out whether driving through trees is fun. It is not a public look. Say so in the changelog.

**First art after that,** once the loop is worth keeping: a **new body with four sockets**, stock leg sprites left on `__base__` paths, and icons so the tech tree matches the machine.

That is the smallest change that stops the "spidertron" read without an 8-leg resheet.

- Draw a new hip ring, one frame, **four** sockets. Draw a new cabin, 64 facings, with the saw included in those frames and the rocket pods gone. Paint the copper. Skip a tint mask until you actually want player colors.
- Point four leg entities at the existing leg graphics (the same filenames `create_spidertron_leg_graphics_set` already uses). Move `mount_position` onto the sockets you drew. Keep two walking groups. The leg pictures are generic mechanical limbs. On a new silhouette they read as "this machine's legs," especially after you clear `apply_runtime_tint` on the leg masks and put a fixed steel or copper tint there. If you leave runtime tint on, the body stays copper and the legs turn the player's green.
- Four sockets, not six. Six is a reasonable gameplay argument on the stock body, and it still looks like a spidertron missing two hips. On a new body, four is less alignment work and further from the original. Add six only if you are willing to paint six sockets.
- Do not spend the first art week editing Wube's hip ring (tier D). You would still have the dome and the guns, and you would be maintaining a forked PNG. Draw the body.
- Do the saw-blade icon before the body sheet. It is the practice piece, and the new intermediate item needs a face even in v0.1 if you can spare the weekend. v0.1 does not wait on it.

A full original leg set is the stretch after this body has been in the game and you still see "spidertron legs" more than you see the saw.

**Scale trap on the new body.** v0.1's 0.6 multiplies the stock graphics because those graphics were drawn at spidertron size. For a new sheet, pick the on-screen size you want, draw at twice that (64 PNG pixels per tile), and set `scale = 0.5`. Do not also multiply the new art by 0.6 unless you drew it at full spidertron size on purpose. Collision can stay small either way. Shrinking the sprite twice is the easy mistake.

**Frame order.** Match the spidertron cabin's sheet: 64 frames, `line_length = 8`, frames walking around the circle. Put your frame 0 next to frame 0 of `spidertron-body.png` and your eighth frame next to its eighth before you draw the whole turntable. A first draft can use fewer facings (16) and will step like an old unit when it turns. The saw makes that stepping obvious. 64 is the real target. The car, the tank, and the spidertron all use 64.

---

## 6. Asset checklist for that milestone

Draw these. Sizes assume `scale = 0.5` and a body a bit under two tiles wide, saw included inside the frame. A 96×96 frame is a sane start (about 1.5 tiles). A saw that sticks out means a wider frame and a `shift` back onto the entity center. Spidertron's 132×138 cabin frame is the upper end; you do not need the dome's extra pixels.

| File | Approx. size | Notes |
|---|---|---|
| `graphics/icons/saw-blade.png` | 64×64 | Plain square. First thing to draw. |
| `graphics/icons/forest-crawler.png` | 64×64 | Item icon. Bold saw, copper body, four legs. |
| `graphics/technology/forest-crawler.png` | 256×256 | Same design with more room. `icon_size = 256`. Draw this larger; do not scale the 64 up and hope. |
| `graphics/entity/forest-crawler/body-bottom.png` | ~128×112, one frame | Four sockets at the `mount_position`s you will use. Remember the 2× pixel rule. |
| `graphics/entity/forest-crawler/body-bottom-shadow.png` | a bit wider than the ring | `draw_as_shadow = true`. A soft oval is enough. |
| `graphics/entity/forest-crawler/body.png` | 96×96 frames → **768×768** sheet | 64 frames, 8 per row. Saw baked in. No gun pods. |
| `graphics/entity/forest-crawler/body-shadow.png` | same grid, can be a simpler shape | `draw_as_shadow = true`. One blob per facing beats reusing the spidertron shadow, which has the old stance. |
| `graphics/entity/forest-crawler/map.png` | 128×128 | Minimap. `scale = 0.5`. |
| `graphics/entity/forest-crawler/map-selected.png` | 128×128 | Brighter or outlined twin. |

Leave these as `__base__` or `__core__` references. Do not copy them into the repo:

- Every leg PNG the stock graphics set already names (caps, stretchable middles, knee, and the leg water reflections). Four legs simply sample four columns.
- `__core__/graphics/light-cone.png` if you keep a headlight.
- Movement sounds: `spidertron-vox`, activate, deactivate, door, and the five leg variations.
- The stock wreck, for this milestone only, if you do not want to draw a corpse yet. It will still be an eight-leg spidertron wreck. Say that next to the empty-hip note.

Skip on this pass:

- A body tint mask. Copper is painted. Add a mask later only if player color should return.
- A body water reflection.
- A new remnant. One unrotated corpse, on the order of 256–448 square, is the follow-up.
- `spidertron-light-positions.lua`'s eleven per-facing lists. Use one or two cones, or none. Reusing the eye table puts lights on a face that no longer exists.
- Edited copies of `spidertron-body-bottom.png`.

---

## 7. Risks

**License.** Two different operations:

- Referencing `__base__` and `__core__` at runtime is normal. The mod does not contain Wube's files. Do this for every stock leg, sound, and light you keep.
- Copying a Wube PNG into the mod and shipping an edit is allowed on the mod portal, and it is narrower than people assume. The [Terms of Service](https://www.factorio.com/terms-of-service) (page states last update 10 October 2024) say: "Any adaptations or works derived from the Factorio assets are permitted to be included and distributed as part of your mod. However Wube Software Ltd. still retains all rights and license to these assets and the work derived from them, and reserves the right to request removal of these assets from your mod." The same page says distribution of the original art assets is not permitted except as necessary to make mods under those terms, and that publishing a modification of their art grants Wube a broad license to that modification. Commercial use needs their consent.

So a forked hip ring can go in a portal mod. Wube still owns it, can tell you to take it out, and your MIT/CC license on the *code* must not be written as if it covers those pixels. Art you draw yourself is not a modification of their files. The safe path for this mod: reference anything you do not change; draw the body, the saw, and the icons; do not vendor stock PNGs "just in case." Space Age assets are a separate question. This mod should not touch them.

**Frame count.** A 64-facing cabin plus a 64-facing shadow is 128 pictures before you add a mask or a separate saw layer. That is the whole milestone. Redrawing legs multiplies it again (two segments × three pieces × color/shadow/tint × eight columns). Keep the legs referenced so the explosion stays in one sheet.

**Lights and shadows that no longer match.** Stock eye positions and the stock cabin shadow assume the dome and the eight-leg stance. On a new body they are the tell that the art is mixed. Replace the shadow. Drop the eye table.

**Tint mask alignment.** If you do add a mask later, it has to cover the same pixels as the color layer, frame by frame, including the shift (the stock cabin mask is 130×100 against a 132×138 color frame, with a different `shift`). A mask from the old spidertron on a new drawing tints empty space and misses the saw.

**Remnants.** `corpse = "spidertron-remnants"` is free and wrong for the new body. Accept it for one version or draw one frame.

**Empty hips if the art slips.** Any milestone that still uses `spidertron-body-bottom.png` has eight sockets. Tier A and tier C both have this. Only a new bottom frame, or an edited one, removes them.

**Multiplayer.** Art is prototype data. Every client loads the same sprites from the mod and from their own game install. There is no per-player art cost and no extra picture to sync. A runtime tint or `entity.color` is ordinary entity state. Keep the copper decision in the prototype so a client is not responsible for painting the machine.

**Double scale.** Noted above. New art at `scale = 0.5`, vehicle collision at whatever playtest wants, and the 0.6 graphics multiplier only if the sheet was drawn at full spidertron size.

---

## Sources

Local 2.1.25:

- `data/base/prototypes/entity/spidertron-animations.lua` — `spidertron_torso_graphics_set`, `create_spidertron_leg_graphics_set`, the leg-sheet helper and its rotation comment
- `data/base/prototypes/entity/entities.lua` — `make_spidertron_leg`, `create_spidertron` (`spider_engine` mounts, minimap, sounds), the car animation, the wooden chest picture
- `data/base/prototypes/entity/remnants.lua` — `spidertron-remnants`
- `data/base/prototypes/item.lua` — `icon_tintable` and `icon_tintable_mask` on the spidertron item
- `data/base/prototypes/technology.lua` — spidertron technology `icon_size = 256`
- `data/base/prototypes/entity/spidertron-light-positions.lua` — eleven per-facing light lists
- PNG sizes measured from `data/base/graphics/entity/spidertron/`, `graphics/icons/`, and `graphics/technology/`. No `hr-` siblings are present.

Docs and license:

- [Terms of Service](https://www.factorio.com/terms-of-service), mod portal and intellectual-property sections. Last update printed on the page: 10 October 2024.
- [Version history/2.0.0](https://wiki.factorio.com/Version_history/2.0.0) — `hr_version` removed; graphics are high definition. Bilka's preview of that changelog is [on the forums](https://forums.factorio.com/viewtopic.php?t=115737).
- [IconData](https://lua-api.factorio.com/latest/types/IconData.html), [Sprite](https://lua-api.factorio.com/latest/types/Sprite.html), [TechnologyPrototype](https://lua-api.factorio.com/latest/prototypes/TechnologyPrototype.html)
- [Tutorial: Modding tutorial](https://wiki.factorio.com/Tutorial:Modding_tutorial), [Gangsir's 2.0 tutorial](https://wiki.factorio.com/Tutorial:Modding_tutorial/Gangsir), [Modding FAQ](https://wiki.factorio.com/Tutorial:Modding_FAQ)
