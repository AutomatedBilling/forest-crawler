# Forest Crawler — technical implementation (v0.1)

Checked against Factorio **base 2.1.25** at `C:\Program Files (x86)\Steam\steamapps\common\Factorio`. Prototype and runtime docs used here are the copies shipped in that install (`doc-html/prototype-api.json` and `doc-html/runtime-api.json`, both `application_version` 2.1.25). The spidertron wiki speed figure and the fuel-duration formula are from the public wiki; everything else is from this install unless a line says otherwise.

This note is the handoff for building v0.1. It does not add the mod. The saw shot in section 8 is documented only.

Factorio was not launched. Anything that depends on driving, audio, or the spidertron remote cursor is called out as unverified.

---

## File split

```
forest-crawler/
  info.json                  factorio_version "2.1", dependencies ["base >= 2.1"]
  data.lua                   fuel category, items, recipes, tech, vehicle, buzz sound
  data-updates.lua           append the wood fuel category
  control.lua                occupied-vehicle set, fuel cap, harvest, buzz throttle
  locale/en/forest-crawler.cfg
  changelog.txt
```

`info.json` author can stay `bill5125` to match the sibling mod. No `migrations/` folder for 0.1.0. Runtime state lives in `storage`, not `global`.

Load order that matters:

1. All mods' `data.lua` run in one shared Lua state (local `doc-html/auxiliary/data-lifecycle.html`). Base runs before this mod because of the dependency, so `data.raw["spider-vehicle"].spidertron` and the base helper functions already exist when `data.lua` runs.
2. All `data-updates.lua` run after every `data.lua`. That is when wood's category list is extended, so a mod that replaced the wood item in its own `data.lua` is already done.
3. `control.lua` is a separate state. Data-stage functions are gone. Harvest cannot call `create_spidertron` or read `data.raw`.

---

## 1. Clone strategy

### Can the mod call `create_spidertron`?

Yes, in this install, from `data.lua`. It is a **global** function, not a `local function`. It is defined in `data/base/prototypes/entity/entities.lua` (the `function create_spidertron(arguments)` block around line 10002) and invoked for the real spidertron at line 10265. Base's `data.lua` loads that file with `require("prototypes.entity.entities")` before any dependent mod's `data.lua`. The 2.1.25 data-lifecycle doc says the prototype stage is one shared Lua state across every mod's `data.lua`, then `data-updates.lua`, then `data-final-fixes.lua`, and that the state is discarded only after those three rounds.

The same file's helpers that the function calls are also globals: `make_spidertron_leg` (line 91), `spidertron_torso_graphics_set` and `create_spidertron_leg_graphics_set` in `data/base/prototypes/entity/spidertron-animations.lua`.

It is not a documented API. Wube can add `local` in a later patch, and another mod's `data.lua` can overwrite the global before ours runs. Schall Arachnid Platoon has already hit that class of break. Call it at the top of our `data.lua` and fail loudly if it is missing:

```lua
if type(create_spidertron) ~= "function" then
  error("forest-crawler: create_spidertron is not in scope; base layout changed")
end

create_spidertron{
  name = "forest-crawler",
  scale = 0.6,
  leg_scale = 1,             -- relative to scale; legs track the body
  leg_thickness = 1,
  leg_movement_speed = 0.4,  -- multiplies leg initial_movement_speed and movement_acceleration only
  factoriopedia_simulation = nil,
}
```

`nil` the simulation on purpose. `prototypes/factoriopedia-simulations.lua` hardcodes `create_entity{name = "spidertron"}`. Leaving the reference on our entity would open a page that spawns a real spidertron.

Immediately after the call, patch `data.raw["spider-vehicle"]["forest-crawler"]` and the leg prototypes. The function always creates eight legs and the late-game spidertron stats (3000 health, four rocket launchers, the armor grid, `energy_source = { type = "void" }`, `allow_remote_driving = true`). Those have to be overwritten in the same file. See sections 2, 6, and 7.

### Why this instead of deepcopy

`scale` is applied inside the function, then thrown away. A deepcopy of the finished spidertron has scale 1 baked into every box, mount, and sprite. `graphics_set` is `spidertron_torso_graphics_set(scale)`, which multiplies sprite `scale` and `shift` (body sheets are authored at `scale = 0.5 * spidertron_scale`). Leg graphics go through `create_spidertron_leg_graphics_set(leg_scale * leg_thickness, leg_index)`. Replicating that walk by hand is how a half-scaled torso gets full-size legs.

Calling the function with `scale = 0.6` and `leg_scale = 1` does that walk once. `leg_scale` in the argument table is relative: the function computes `leg_scale = scale * arguments.leg_scale`, so both body and legs come out at 0.6.

### Deepcopy fallback (only if the global disappears)

Deepcopy **after** base `data.lua` has built `data.raw["spider-vehicle"].spidertron`. Fix the leg prototypes in the same step. Sharing `spidertron-leg-1` would change the real spidertron the moment leg speed or resistances change.

```lua
local util = require("util")
local src = data.raw["spider-vehicle"].spidertron
local vehicle = util.table.deepcopy(src)
vehicle.name = "forest-crawler"
vehicle.minable.result = "forest-crawler"
vehicle.factoriopedia_simulation = nil
-- then scale, then clone the kept legs, then apply section 2 and 6
data:extend{ vehicle }
```

Fields the function multiplies by scale, which a deepcopy must multiply by 0.6 itself:

| Field | At spidertron (scale 1) | Notes |
|---|---|---|
| `collision_box`, `sticker_box`, `selection_box` | `±1`, `±1.5`, `±1` | Both corners |
| `drawing_box_vertical_extension` | `3` | |
| `height` | `1.5` | `1.5 * scale * leg_scale` with `leg_scale` argument 1 |
| `alert_icon_shift` | `{0, -1.5}` | Tracks `height` |
| Each kept leg's `mount_position` and `ground_position` | Already evaluated vectors | `mount_position` was `util.by_pixel(pixels * scale, ...)`. Multiply the stored vector by 0.6 |
| Torso `graphics_set` scales and shifts | `spidertron_torso_graphics_set(1)` | Includes light `size` and light shifts |
| Leg `knee_height` (`2.5 * leg_scale`), `minimal_step_size`, `base_position_selection_distance` (`6 *`), `movement_based_position_selection_distance` (`4 *`), `target_position_randomisation_distance` | See `make_spidertron_leg` | |
| Leg `stretch_force_scalar` | `2.5 / (3.5 * leg_scale)` | Inverse in scale. Smaller body means a larger scalar |

`initial_movement_speed` and `movement_acceleration` are **not** multiplied by scale. They use `leg_movement_speed` only (`0.06 * speed` and `0.03 * speed`).

Leg clone: `util.table.deepcopy` each kept `data.raw["spider-leg"]["spidertron-leg-N"]`, set `name = "forest-crawler-leg-N"`, and point `spider_engine.legs[].leg` at that name. The graphics set is indexed by leg number (`create_spidertron_leg_graphics_set(..., number)`). Keep number N's graphics on mount N. Do not reuse leg 1's sprites for leg 4; the joint offset flips with the index (`get_spidertron_leg_joint_rotation_offsets`).

`minable.result` on a raw deepcopy stays `"spidertron"`. Mining the vehicle would give a spidertron item. The function path sets `result = arguments.name` and avoids that.

### What the legs actually are

`spider_engine.legs` is an array of `SpiderLegSpecification`: `leg` (a `spider-leg` entity name), `mount_position`, `ground_position`, `walking_group`, optional `leg_hit_the_ground_trigger`. The vehicle does not draw its own legs. Each entry spawns a separate `spider-leg` entity. `graphics_set` on the vehicle is the torso only (`SpiderVehicleGraphicsSet` / `spidertron_torso_graphics_set`). Dropping a leg from the array removes that leg entity. It does not remove the hip socket painted on the torso sheet (section 7).

After the call, delete the unused leg prototypes (`data.raw["spider-leg"][name] = nil`) so they are not left as hidden duplicates. They are already `hidden = true`.

---

## 2. Wood-only burner

Spidertron movement energy is `energy_source`, and that prototype's type is only `BurnerEnergySource` or `VoidEnergySource` (`SpiderVehiclePrototype.energy_source` in the 2.1.25 prototype docs). The stock entity is void:

```lua
energy_source = { type = "void" },
movement_energy_consumption = "250kW",
```

Void supplies unlimited energy, so the 250 kW figure does nothing until the type changes. The equipment grid does not power the legs. `equipment_grid` is an optional `VehiclePrototype` field (the stock grid is `spidertron-equipment-grid`, 10×6, category `armor`, in `data/base/prototypes/equipment-grid.lua`). Car and tank in the same `entities.lua` are burners with no grid and they move. A spider-vehicle with a burner and `equipment_grid = nil` should move the same way. **Not driven in this pass.**

Replace the energy source after `create_spidertron`:

```lua
vehicle.energy_source = {
  type = "burner",
  fuel_categories = { "forest-crawler-wood" },
  effectivity = 1,
  fuel_inventory_size = 1,
  burnt_inventory_size = 0,
  auto_refuel = false,
}
vehicle.movement_energy_consumption = "1MW"
vehicle.equipment_grid = nil
```

Field notes, from `BurnerEnergySource` in the 2.1.25 prototype docs and from the wood item:

| Field | v0.1 value | Why |
|---|---|---|
| `fuel_categories` | `{ "forest-crawler-wood" }` | Omitted, the burner defaults to `{ "chemical" }` and accepts coal, solid fuel, and rocket fuel. |
| `effectivity` | `1` | Fuel energy is multiplied by this. Leave it at 1 so the wood math stays literal. |
| `fuel_inventory_size` | `1` | One stack. Wood `stack_size` is 100, so the slot can still hold 100 until `control.lua` caps it (section 3). |
| `burnt_inventory_size` | `0` | Wood has no `burnt_result`. A burnt slot would sit empty. |
| `auto_refuel` | `false` | Default is `true`: "attempts to auto-refill fuel from the owner character, car, spider vehicle, cargo wagon, or artillery wagon." Left on, it can pull trunk wood back into the fuel slot and fight the cap of 20. The exact refill amount was not tested. |
| `movement_energy_consumption` | `"1MW"` | Starting point. Math in section 6. The plan's 50–100 kW band is too efficient for "a handful of wood crosses a clearing." |
| `equipment_grid` | `nil` | Removes the armor grid. Solar panels and personal roboports cannot be installed. Movement does not use the grid either way. |

### Wood's categories

`data/base/prototypes/item.lua` wood (line 48):

```lua
fuel_value = "2MJ",
fuel_categories = {"chemical"},
stack_size = 100,
```

`fuel_categories` is an array. An item may list several. A burner accepts the item when they share a category. In `data-updates.lua`, append a category and leave `chemical` in the array so boilers, stone furnaces, and burner drills still burn wood. Coal stays `{"chemical"}` only, so the crawler rejects it.

```lua
local wood = data.raw.item.wood
wood.fuel_categories = wood.fuel_categories or { "chemical" }
local found = false
for _, category in ipairs(wood.fuel_categories) do
  if category == "forest-crawler-wood" then found = true end
end
if not found then
  table.insert(wood.fuel_categories, "forest-crawler-wood")
end
```

Define the category in `data.lua` before any burner references it:

```lua
{
  type = "fuel-category",
  name = "forest-crawler-wood",
}
```

This install's wood item uses `fuel_categories`, not the older singular `fuel_category`. If `fuel_categories` is nil because another mod rebuilt the item, the snippet above restores `chemical` and then adds ours.

`data-updates.lua` is the right phase. `data-final-fixes.lua` would only be needed if some specific mod strips the category again after updates. Do not take that fight until one does.

---

## 3. Fuel buffer, then trunk

### Inventories on a spider-vehicle

From `defines.inventory` in the 2.1.25 runtime API:

| Define | Role on this vehicle |
|---|---|
| `defines.inventory.fuel` | Burner fuel. Same inventory as `entity.get_fuel_inventory()` and `entity.burner.inventory`. Present because `fuel_inventory_size = 1`. |
| `defines.inventory.burnt_result` | Absent when `burnt_inventory_size` is 0. `get_burnt_result_inventory()` returns nil. |
| `defines.inventory.spider_trunk` | Main cargo. Size is `inventory_size` (30). |
| `defines.inventory.spider_trash` | Logistics trash. Prototype text: size 0 means no Logistics tab. Set `trash_inventory_size = 0`. |
| `defines.inventory.spider_ammo` | Created when `guns` is non-empty. v0.1 sets `guns = {}`, so there is no ammo inventory. |

`LuaEntity` extends `LuaControl`, so `vehicle.get_inventory(defines.inventory.spider_trunk)` is valid. Prefer `get_fuel_inventory()` for the fuel slot.

There is no prototype field for "max 20 wood in the fuel slot." `fuel_inventory_size` counts stacks, and wood stacks to 100. The cap is script.

### Cap and overflow

Run the cap for every tracked crawler on the scan tick, including parked ones, and also when the player enters the vehicle. Harvest inserts through the same function so a fresh tree cannot push the slot back to 100.

Constants: `FUEL_CAP = 20`. Only the item name `"wood"` may fill the fuel slot. Any other mining product (Alien Biomes sometimes adds one) goes to the trunk.

For each stack `{name, count, quality}`:

1. If `name == "wood"` and the fuel slot is empty, or it already holds wood of the **same quality** with `count < 20`, `fuel.insert` up to `20 - count`. `insert` returns how many actually landed.
2. `trunk.insert` the remainder. Trunk is 30 slots, wood stacks to 100, so this is 3000 wood before it fills.
3. If `left > 0`, spill. Never delete the remainder.

```lua
vehicle.surface.spill_item_stack{
  position = vehicle.position,
  stack = { name = name, count = left, quality = quality },
  allow_belts = true,
}
```

`LuaSurface.spill_item_stack` (2.1.25) takes `position` and `stack`. `use_start_position_on_failure` defaults to true, so a blocked tile still gets the items rather than dropping them. `allow_belts` defaults to true; leaving it true lets a belt catch overflow. The call returns the item-on-ground entities. Ignore the return. `enable_looted` defaults to false; leave it false so construction robots do not treat the spill as deconstruction loot.

A full trunk plus a blocked spill is the one path that can still lose items if `use_start_position_on_failure` is set false. Leave the default.

### Edge cases

**No driver.** `get_driver()` returns nil. Do not harvest. Still run the fuel cap if the vehicle is in the tracked set (the player may have loaded a stack of 100 and then exited). A vehicle with speed and no driver (shoved, or a remote we failed to disable) does not harvest. The spec is an occupied, moving crawler.

**Quality.** Base 2.1 always has a quality id on stacks. With only base, that id is `"normal"`. If the quality mod is enabled, extra tiers appear without a dependency from us. `LuaInventory.get_contents()` returns `{name, quality, count}`. Pass `quality` into `insert` and `spill_item_stack`. The fuel slot holds one stack, so one name and one quality. A second quality of wood does not merge; it goes to the trunk, then the ground. Do not write quality-specific prototypes. Recipes and the item pick up engine quality behavior on their own.

**Fuel currently burning.** `LuaBurner.currently_burning` and `remaining_burning_fuel` are separate from the fuel inventory. The game pulls one item out of the slot when a burn starts. Capping the slot at 20 does not cancel that burn, and it should not: do not assign `currently_burning = nil`. After a burn starts, the slot can show 20 while one more wood is on fire, so the vehicle is briefly committing 21. That is the right reading of "about 20 in the slot." When the slot is empty and a burn is in progress, harvest may fill the slot again.

**Player stuffed the slot.** Set `stack.count = 20` on the fuel `LuaItemStack` and move `count - 20` through the trunk/spill path, preserving `stack.quality`. Do this before inserting harvest products so the cap is applied to both sources in one pass.

**Filters.** `fuel_categories` is the gate that rejects coal. An inventory filter is optional extra. Call `fuel.supports_filters()` and, if true, `set_filter(1, "wood")`. If the inventory does not support filters, skip it. Do not depend on the filter.

---

## 4. Instant harvest while moving

### Which vehicles to scan

Keep an explicit set of unit numbers. Do not call `game.get_vehicles()` every few ticks; that walks every car, tank, and spider on the map.

- `on_built_entity`, `on_robot_built_entity`, `script_raised_built`: if `entity.name == "forest-crawler"`, remember `entity.unit_number`. `on_built_entity` provides `entity` and `player_index`.
- `on_player_driving_changed_state`: provides `player_index` and optional `entity` (the vehicle). Add or drop the crawler based on whether `get_driver()` is non-nil after the event.
- `on_player_mined_entity`, `on_robot_mined_entity`, `on_entity_died`, `script_raised_destroy`: drop the unit number.
- `on_init` and `on_configuration_changed`: rebuild the set with `find_entities_filtered{name = "forest-crawler"}` on each surface, then keep those whose `get_driver()` is non-nil. Events do not replay for entities that already existed.
- `on_load`: register the nth-tick handler again. Do not touch `game` or write `storage` here.

`script.on_nth_tick(15, handler)` is every 15 ticks (4 Hz). Tick 0 fires registered handlers; that first call should no-op if the set is empty. Passing nil as the handler unregisters it.

### Finding trees

```lua
vehicle.surface.find_entities_filtered{
  position = vehicle.position,
  radius = 2,
  type = "tree",
  limit = 16,
}
```

2.1.25 `find_entities_filtered`: with `position` and `radius`, the match is **distance to the entity center**, not collision overlap. `type = "tree"` is what makes Alien Biomes and dead trees fall out with no dependency. An empty filter would return every entity in the circle, including the crawler and its legs.

Radius 2 at scale 0.6: the collision box is `±0.6` tiles (`±1 * scale`). Nauvis tree collision boxes are about `±0.4` to `±0.6`. Centers closer than ~1.2 tiles already overlap. Radius 2 is "the body plus about a tile," and it will also catch a tree whose center is slightly outside the collision. That matches the spec. Do not use a chunk-sized radius.

`limit = 16` caps a single scan. At ~5 tiles/s (section 6) the crawler moves about 1.25 tiles per 15-tick scan, so a tree remains inside radius 2 for more than one scan. If a scan is truncated, the leftovers are still in range next time. A limit of 1 or 2 can skip trees at the trailing edge. 16 is the starting cap.

Skip the scan when `get_driver()` is nil or `math.abs(vehicle.speed) < 0.01`. `LuaEntity.speed` for a spider-vehicle is tiles per tick, readable, not writable. 0.01 tiles/tick is 0.6 tiles/s, about 2 km/h on the wiki's 1 tile = 1 meter display. Stock spidertron speed wobbles as the legs step, so a threshold of 0 is wrong: a "stopped" spider still reports a little motion. 0.01 is a guess until the first drive. If a slow creep still mows, raise it toward 0.02.

`get_spider_legs()` returns the leg entities. They are not `type == "tree"`. Do not mine them.

### Yield

Use `LuaEntity.mine` into a script inventory, then run section 3's insert. Do not call `LuaControl.mine_entity`. That is the character mining action (time, reach, and character bonuses). Do not add `force.mining_drill_productivity_bonus` or any extra count.

```lua
if not storage.harvest_buffer or not storage.harvest_buffer.valid then
  storage.harvest_buffer = game.create_inventory(64)
end
local buffer = storage.harvest_buffer
buffer.clear()
local mined = tree.mine{ inventory = buffer, force = false }
if mined then
  for _, item in ipairs(buffer.get_contents()) do
    give_to_crawler(vehicle, item.name, item.quality, item.count)
  end
  buffer.clear()
end
```

Create the buffer in `on_init` / `on_configuration_changed` when it is missing or invalid. `on_load` cannot call `game.create_inventory`. Storing it in `storage` keeps it across saves. `force = false` means a too-small buffer refuses the mine and leaves the tree standing. 64 slots is enough for a tree that returns a handful of products; if `mine` returns false, skip that tree this scan rather than forcing a ground spill from the engine.

Why `mine` and not a hardcoded 4 wood:

- `LuaEntityPrototype.mineable_properties.products` is the runtime form of `minable`. The data-stage form is either `result` + `count` or `results`. `mine` resolves both, including probability and `amount_min` / `amount_max`.
- Base trees in `data/base/prototypes/entity/trees.lua`: the generated `tree-01` … family drops `result = "wood", count = 4`, `max_health = 50`. `dry-tree` drops 4 wood at health 20. `dead-tree-desert`, `dead-grey-trunk`, `dead-dry-hairy-tree`, and `dry-hairy-tree` drop 2 wood at health 20. All of them are `type = "tree"`.
- Stumps are `type = "corpse"` (`tree-01-stump` and the `remains_when_mined` field). They are not in the search. `mine` is what leaves `remains_when_mined`; hand chopping leaves those stumps. **Stump creation was not confirmed in a running game**, but it is the mining path the prototype describes.
- `destroy` removes the entity and grants nothing. That is the saw-shot behavior (section 8), not the harvest.
- `die` fires `on_entity_died`, spawns `corpse`, and drops `loot`. Trees put their wood on `minable`, not on `loot`, so `die` yields no wood.

`mine` with `raise_destroyed` left at its default (true) raises `script_raised_destroy`. Other mods see the tree go away. Fine for v0.1.

If the first playtest shows extra wood from mining-productivity research, `mine` is applying a bonus the docs do not mention. Switch that tree to: read `tree.prototype.mineable_properties.products`, insert those base amounts (still no productivity multiplier), then `tree.destroy{raise_destroy = true}`. Check this only if yields look high. The drill flag `uses_force_mining_productivity_bonus` is on mining-drill prototypes, not on trees.

Trees with `required_fluid` cannot be hand-mined when `fluid_amount > 0`. `mine` will fail. Skip them. Base Nauvis trees do not require fluid.

### Performance

Cost is per occupied crawler per scan, not per tree on the map: one filtered search, radius 2, at most 16 trees, four times a second. A megabase forest that the player is not driving through costs nothing. Do not search the whole surface, do not omit `type`, and do not scan parked crawlers for trees (the speed check returns immediately; skipping the search entirely when under the threshold is the point of the check).

---

## 5. Buzz

`play_sound` does not loop and does not return a handle. `LuaSurface.play_sound`, `game.play_sound`, and `LuaPlayer.play_sound` all return nothing in 2.1.25. There is no stop call. `PlaySoundSpecification` is `path`, optional `position`, `volume_modifier` (0–1), and optional `override_sound_type`. `path` is a `SoundPath`: the name of a `sound` prototype, or a built-in form such as `"utility/..."`. A raw filename is not a path. Register a prototype.

Nothing in base is a buzz saw. Closest mechanical clips, all under `__base__/sound/`:

| File | What it is |
|---|---|
| `__base__/sound/electric-mining-drill.ogg` | The electric drill `working_sound` (`mining-drill.lua`). A continuous mechanical loop clip. Best v0.1 stand-in. |
| `__base__/sound/burner-mining-drill-1.ogg` | Burner drill, shorter, more of a bite. |
| `__base__/sound/burner-mining-drill-2.ogg` | Second burner-drill variation. |

`programmable-speaker/saw-01.ogg` through `saw-36.ogg` are the speaker instrument's sawtooth **notes** (`circuit-network.lua` instrument list), not a saw blade. `buzzer-1.ogg`, `buzzer-2.ogg`, and `buzzer-3.ogg` are alarm buzzers. Do not use them.

Clip length was not measured (no playback in this pass). The drill file is a working sound, so the engine loops it while a drill runs; `play_sound` plays the file once and stops.

```lua
{
  type = "sound",
  name = "forest-crawler-buzz",
  filename = "__base__/sound/electric-mining-drill.ogg",
  category = "game-effect",
  volume = 0.55,
  aggregation = {
    max_count = 4,
    remove = true,
    count_already_playing = true,
  },
}
```

`aggregation.remove = true` drops new instances past `max_count` instead of stacking them quieter. `count_already_playing = true` counts sounds that are already going. `max_count = 4` is a backstop so two crawlers can both be heard and a bug that plays once per tree cannot pile up. The real throttle is per vehicle:

```lua
-- when this scan mined at least one tree:
local next_tick = storage.buzz_next[unit_number] or 0
if game.tick >= next_tick then
  vehicle.surface.play_sound{
    path = "forest-crawler-buzz",
    position = vehicle.position,
    volume_modifier = 0.8,
  }
  storage.buzz_next[unit_number] = game.tick + 60
end
```

One shot starts the burst. Further trees in the same scan do not call `play_sound`. The next scan, 15 ticks later, does not either, until 60 ticks have passed. When a scan mines nothing, do not refresh the timer, so the clip ends and stays ended while parked. 60 ticks is a starting gap; if the ogg is longer, raise it until playtest stops hearing a second copy on top of the first. If it is shorter, lower it so the buzz does not chop into silence mid-forest.

`surface.play_sound` plays for every player on that surface for whom the position is charted. Call it once per vehicle, not once per player. The driver has the tile charted.

If the drill recording does not read as a saw, swap `filename` to a short custom file in the mod (`__forest-crawler__/sound/buzz.ogg`) and keep the same prototype name and the same runtime call. That is the v0.1 fallback. Do not vendor a base ogg into the mod just to rename it.

The torso `working_sound` copied from spidertron is `__base__/sound/spidertron/spidertron-vox.ogg` with `match_speed_to_activity = true`. That is the spidertron's own motion sound. Leave it for v0.1. It is not the buzz, and it already follows movement, so it goes quiet when parked.

---

## 6. Stat knobs and wood math

`create_spidertron` arguments and the fields to assign afterwards:

| Knob | Stock spidertron | v0.1 start | What it actually changes |
|---|---|---|---|
| `scale` | 1 | **0.6** | Collision, selection, sticker, drawing-box extension, height, alert shift, mount and ground positions, torso graphics, leg geometry. Collision becomes `{{-0.6,-0.6},{0.6,0.6}}`. Height becomes `0.9` (`1.5 * 0.6`). |
| `leg_scale` argument | 1 | **1** | Relative to `scale`. Leave at 1 so legs match the body. |
| `leg_thickness` | 1 | **1** | Multiplies leg sprite scale only. |
| `leg_movement_speed` | 1 | **0.4** | `initial_movement_speed` (0.06 × this) and `movement_acceleration` (0.03 × this) on each leg. There is no max-speed field. |
| `movement_energy_consumption` | `"250kW"` (void, so unused) | **`"1MW"`** | Power drawn while moving, once a burner exists. |
| `max_health` | 3000 | **400** | Body only. |
| `resistances` | fire/physical/impact/explosion/acid/laser/electric, mostly 60–80% | **`{}`** | Also clear resistances on the kept leg prototypes. Legs are created with the same table plus explosion immunity, and `max_health = 100`. |
| `inventory_size` | 80 | **30** | `spider_trunk`. |
| `trash_inventory_size` | 20 | **0** | No logistics tab. |
| `chunk_exploration_radius` | 3 | **0** | VehiclePrototype default is already 0. The function sets 3, so set it back. |
| `allow_remote_driving` | true | **false** | VehiclePrototype default is false. The function sets true. |
| `guns` | four `spidertron-rocket-launcher-*` items | **`{}`** | Also `automatic_weapon_cycling = false`. |
| `chain_shooting_cooldown_modifier` | 0.5 | **1** | Required field (`optional = false`). Applied only when `automatic_weapon_cycling` is true and the next gun has ammo. With cycling off it does nothing. |
| `equipment_grid` | `"spidertron-equipment-grid"` | **nil** | |
| `is_military_target` | true | **true** | Leave it. Biters will shoot the vehicle. |
| `weight`, `braking_force`, `friction_force` | 1, 1, 1 | **leave 1** | Required and must be positive. They are collision/vehicle physics, not the leg speed knob. Item `weight` stays `1 * tons`, `stack_size` 1. |
| `energy_per_hit_point` | 1 | **1** | Collision damage = kinetic energy / this number. Leave it. |

Leg prototypes also copy heavy resistances. After the call, for each kept leg set `resistances = {}`. Legs are `selectable_in_game = false`. Whether splash still hurts them was not tested. The body at 400 with empty resistances is what should die to a few medium biters; spidertron's 3000 health and 60% physical / 15 flat reduction is the comparison.

### Speed

The wiki lists stock spidertron top speed as about **46 km/h**, and notes that it wobbles because of the gait. The fuel wiki states that the in-game speed display treats 1 tile as 1 meter, so 46 km/h is about **12.8 tiles/s** (0.21 tiles/tick). There is no prototype field that stores this. A 2021 forum thread (Xorimuth, on `leg_movement_speed`) says the two leg fields are what change speed and that the result is not an exact maximum. 0.4× is the plan's "slower than a spidertron, a car still feels faster," **not** a measured 5 tiles/s. Use 5 tiles/s only as a planning estimate: `0.4 * 12.8 ≈ 5`.

`torso_rotation_speed` (0.005 on the stock entity) turns the torso, which aims guns. v0.1 has no guns. Leave it.

Exoskeletons will not speed this vehicle up, because there is no grid.

### Wood consumption

Wiki burn time, same units the prototype uses:

`seconds = (wood_count * 2 MJ * effectivity) / consumption_in_MW`

With `effectivity = 1`:

| Draw | 1 wood (2 MJ) | 5 wood | Distance at the 5 tiles/s estimate |
|---|---|---|---|
| 100 kW (0.1 MW), the plan's upper guess | 20 s | 100 s | ~500 tiles |
| 250 kW, stock spidertron figure | 8 s | 40 s | ~200 tiles |
| **1 MW, v0.1 start** | **2 s** | **10 s** | **~50 tiles** |
| 1.25 MW | 1.6 s | 8 s | ~40 tiles |

50 tiles is one modest Nauvis gap, which is the "handful of wood crosses a clearing" target. Inside a forest the crawler is paid back: a live tree drops 4 wood (8 MJ, 8 seconds at 1 MW, ~40 tiles of range) and the next trunk is a few tiles away, so a dense stand is net positive. A clearing spends the buffer. At 100 kW that handful is hundreds of tiles and the forest stops mattering as fuel.

The 2.1.25 docs leave `movement_energy_consumption`'s description empty. A 2021 forum description of the field is "if the spider is moving, it consumes this much." This note treats 1 MW as a **constant draw while `speed` is above the harvest threshold**. If the game instead scales the draw by speed fraction, creeping costs less and the same 1 MW feels richer. Tune the string after one drive. Do not also change `effectivity`.

`LuaEntity.consumption_modifier` and `effectivity_modifier` default to 1. Leave them alone.

---

## 7. Four legs and six legs

Stock `walking_group` values from `create_spidertron`. Groups alternate: every leg in group 1 steps together, then group 2. Groups must be 1 and 2 with no gap. A set that is entirely group 2 will fail to load.

| Leg | `walking_group` | Mount (pixels at scale 1, before `by_pixel`) | Role |
|---|---|---|---|
| 1 | 1 | (15, -22) | front-right corner |
| 2 | 2 | (23, -10) | right, upper side |
| 3 | 1 | (25, 4) | right, lower side |
| 4 | 2 | (15, 17) | rear-right corner |
| 5 | 2 | (-15, -22) | front-left corner |
| 6 | 1 | (-23, -10) | left, upper side |
| 7 | 2 | (-25, 4) | left, lower side |
| 8 | 1 | (-15, 17) | rear-left corner |

**v0.1 default is four legs: 1, 4, 5, 8.** That is the four corners. Group 1 keeps legs 1 and 8 (one diagonal). Group 2 keeps legs 4 and 5 (the other diagonal). The gait still alternates. Drop prototypes `forest-crawler-leg-2`, `3`, `6`, and `7`.

**Six legs, if that option wins: drop 2 and 6.** Remaining groups are balanced at three:

- Group 1: legs 1, 3, 8
- Group 2: legs 4, 5, 7

Dropping 3 and 7 is the other balanced pair (group 1: 1, 6, 8; group 2: 2, 4, 5). Do not keep "the first four" (legs 1–4): those mounts are all on the right side of the body. Do not keep a 3-and-1 split; the single-leg group will hitch.

The torso sheets still draw eight sockets. They are pixels on `__base__/graphics/entity/spidertron/torso/spidertron-body.png` and `spidertron-body-bottom.png`, inside `graphics_set`, not leg entities. Removing leg prototypes does not hide them. That is an accepted v0.1 visual bug. No new art in this milestone.

---

## 8. Stretch weapon (not v0.1)

Do not add a gun, an ammo category, or a projectile in the first build. Four stock rocket launchers must not remain "for now."

When it is built, it is one gun. Firing spends a saw blade (or a magazine crafted from blades). Trees on a short line in the aim direction are **destroyed with no products**. Driving still harvests.

### Why a damage number does not fell the line

Base live trees have `max_health = 50`. Dead trees have 20. Mod trees can be anything. A hit below health does not remove the tree; trees have gray/damaged stages (`tree_stage_index` / `tree_gray_stage_index` on `LuaEntity`), so a weak hit turns them gray and leaves them standing. A hit large enough for every modded tree is large enough to matter if it also strikes the player or a biter. One projectile stops on the first collision unless it is set not to collide. `die` drops `loot` and raises `on_entity_died`; tree wood is not loot, but the stump corpse still spawns. `destroy` is the call that removes the tree with no products and no remains.

### Three mechanisms

| Approach | What it does | Why it is or isn't the line-clear |
|---|---|---|
| Projectile whose action is damage | One collision, a health subtraction | Fails the "every tree, no leftovers" rule. Variable health, gray stages, stops on the first target. |
| Beam | Damage along a segment, visible | Same health problem. A base beam does not filter to `type == "tree"`. |
| Script trigger | `on_script_trigger_effect` with `effect_id`, `source_entity`, `source_position`, `target_position`, `surface_index` | The handler selects the trees and calls `destroy`. No products. This is the one to build. |

Sketch, high level only:

- `ammo-category` named `forest-crawler-saw`. The gun's `attack_parameters.ammo_category` and the ammo's category are this, so rockets cannot be loaded.
- One `gun` item, `hidden = true`, `attack_parameters.type = "projectile"`, `range` around 14, `cooldown` around 60. Pattern is the stock `spidertron-rocket-launcher-1` in `item.lua` (projectile, `ammo_category`, cooldown, range), with our category and a much shorter range.
- Ammo `ammo_type.action`: an instant delivery whose `target_effects` include `{ type = "script", effect_id = "forest-crawler-saw" }`. `target_type = "direction"` so the shot follows aim rather than a locked entity.
- The projectile itself should not collide with trees. If it stops on the first trunk, `target_position` is that trunk and the line is one tree long. Prefer a projectile with no useful collision and let the script walk the segment.
- Handler: from `source_position` toward `target_position`, step about half a tile, `find_entities_filtered` with a small radius and `type = "tree"`, dedupe by `unit_number`, `entity.destroy{ raise_destroy = false }`. No `mine`, no `spill`, no products. Cap the segment at the gun range so a missing `target_position` cannot delete the map.
- Torso aim is `torso_orientation` (prototype: torso orientation affects shooting direction). If both positions are present on the event, the vector between them is the aim ray and the script does not need to recompute it.

`automatic_weapon_cycling` stays false. `chain_shooting_cooldown_modifier` stays unused. One gun, no chain fire.

v0.1 `saw-blade` is `type = "item"` because it is a crafting intermediate (4 iron plates). An item of type `item` cannot be placed in an ammo slot. The stretch milestone should add a separate ammo item in category `forest-crawler-saw`, crafted from saw blades. Changing `saw-blade`'s type later requires a migration. Adding the gun also creates `defines.inventory.spider_ammo`; the player loads that slot, not the trunk.

---

## 9. Tech and recipe

Names confirmed in this install:

| Thing | Name | Where |
|---|---|---|
| Circuit item | `electronic-circuit` | `item.lua` line 207. Stack 200. |
| Electronics tech | `electronics` | `technology.lua` line 54. Unlocks the `electronic-circuit` recipe. It is a trigger tech (`research_trigger` craft 10 `copper-plate`), not a science-pack tech. |
| Green science tech | `logistic-science-pack` | Line 1960. Prerequisite `automation-science-pack`. Cost 75 red science, 5 seconds each. |
| Grenade tech | `military-2` | Line 2055. Prerequisites **`military`, `steel-processing`, `logistic-science-pack`**. Unlocks `piercing-rounds-magazine` and `grenade`. Cost **20** of `automation-science-pack` and **20** of `logistic-science-pack`, `time = 15`. |
| Spidertron tech | `spidertron` | Line 5364. Late. Irrelevant to this unlock except as a reminder not to hang our tech off it. |

Our tech does not list `military`, `steel-processing`, or `military-2`. Prerequisites are `electronics` and `logistic-science-pack`. The real gate is green science, which is the same era as grenades, without the steel and military detour.

```lua
{
  type = "technology",
  name = "forest-crawler",
  icon = "__base__/graphics/icons/spidertron-tintable.png",
  icon_size = 64,
  effects = {
    { type = "unlock-recipe", recipe = "saw-blade" },
    { type = "unlock-recipe", recipe = "forest-crawler" },
  },
  prerequisites = { "electronics", "logistic-science-pack" },
  unit = {
    count = 30,
    time = 15,
    ingredients = {
      { "automation-science-pack", 1 },
      { "logistic-science-pack", 1 },
    },
  },
}
```

The ingredient pair form is what `military-2` uses in this install. Icon art is a placeholder; the visual note owns the real icon. A layered icon can tint the spidertron mask without a new file:

```lua
icons = {
  { icon = "__base__/graphics/icons/spidertron-tintable.png" },
  { icon = "__base__/graphics/icons/spidertron-tintable-mask.png", tint = { r = 0.85, g = 0.45, b = 0.25, a = 1 } },
}
```

Recipes, both `enabled = false`, default category `crafting` (hand and assembler 1, no tier gate):

| Recipe | Time | Ingredients | Result |
|---|---|---|---|
| `saw-blade` | 0.5 | 4 `iron-plate` | 1 `saw-blade` |
| `forest-crawler` | 5 | 100 `copper-plate`, 20 `electronic-circuit`, 4 `saw-blade` | 1 `forest-crawler` |

Ingredient shape matches `recipe.lua` in this install: `{ type = "item", name = "...", amount = n }` and `results = {{ type = "item", name = "...", amount = 1 }}`. Crafting the vehicle consumes 16 iron plate via the blades, plus 100 copper and 20 circuits.

Item types:

- `saw-blade`: `type = "item"`, `stack_size` 50 or 100, icon layered from a base iron-stick or iron-gear icon with a tint. Subgroup `intermediate-product`.
- `forest-crawler`: `type = "item-with-entity-data"`, `place_result = "forest-crawler"`, `stack_size = 1`, `weight = 1 * tons`. Same subgroup/order family as the spidertron item (`transport`, order near `b[personal-transport]-c[spidertron]`). Use a later order suffix so it sorts beside the spidertron, not on top of it.

### Locale keys

`locale/en/forest-crawler.cfg`. Internal name `forest-crawler` with a hyphen. Suggested strings:

```
[item-name]
saw-blade=Saw blade
forest-crawler=Forest crawler

[item-description]
saw-blade=An iron blade for the forest crawler's legs and, later, its saw.
forest-crawler=A small walker that burns wood and harvests trees it walks into.

[entity-name]
forest-crawler=Forest crawler

[entity-description]
forest-crawler=Burns wood. Harvests trees while it is moving.

[technology-name]
forest-crawler=Forest crawler

[technology-description]
forest-crawler=A wood-burning walker that cuts a path through the forest.

[fuel-category-name]
forest-crawler-wood=Forest crawler
```

Legs can keep `localised_name = {"entity-name.spidertron-leg"}` as `make_spidertron_leg` sets it. They are `hidden = true`, so they do not need their own keys. Recipe names match the item names and can omit `[recipe-name]`.

---

## 10. Pitfalls

**Remote driving.** The function sets `allow_remote_driving = true`. Set it false. The spidertron remote selects with mode `"controllable"` (`item.lua` spidertron-remote). In the 2.1.25 prototype docs that flag's description is empty, so it is unverified whether the cursor still lights up our vehicle. The playtest item is: the remote does not drive it. There is no second prototype flag documented for this.

**Void plus a grid.** Leaving `type = "void"` makes movement free, and the 1 MW figure is ignored. Leaving `equipment_grid = "spidertron-equipment-grid"` lets the player install solar, shields, roboports, and exoskeletons. Clear both. The grid is not a second engine; void is the free engine.

**Guns left in place.** `create_spidertron` sets four rocket-launcher gun items and `automatic_weapon_cycling = true`. An early rocket spider is a different mod. Assign `guns = {}` and `automatic_weapon_cycling = false` in the same patch.

**`icon_tint` versus world color.** The torso mask layers (`spidertron-body-mask.png`, `spidertron-body-bottom-mask.png`) use `apply_runtime_tint = true`. That tint is `LuaEntity.color`, not the item icon tint. The 2.1.25 docs say car color is overridden by the driver; they do **not** say that about spider-vehicle. Set `entity.color` to the copper tint in the build handlers so the placed machine matches the icon. The icon itself should be a static layered tint (section 9), because a freshly crafted item has no entity color yet. If the vehicle GUI still exposes a color picker, the player can change it later. Unverified.

**Remnants.** `corpse = "spidertron-remnants"` and `dying_explosion = "spidertron-explosion"` are the right *references* (defined in `remnants.lua` and `explosions.lua`). The wreck sprites are the full spidertron. Keep the reference so the death effect exists, and say so in the changelog. Do not copy the remnant PNGs into this mod to recolor them in v0.1.

**Migration.** 0.1.0 needs no migrations folder. Later, renaming the entity or changing `saw-blade` from `item` to `ammo` needs `migrations/`. `on_configuration_changed` must rebuild the occupied-vehicle set either way, because unit numbers and `storage` shape can go stale when prototypes change.

**Multiplayer.** `control.lua` runs in the lockstep simulation. Harvest, inserts, and `spill_item_stack` belong in the nth-tick handler so every peer does the same work. Do not branch on a local player, `rendering` local ids, or `on_load` world edits. `on_load` may only re-register the handler and restore metatables. `play_sound` from that handler is replicated; calling it once per vehicle is enough. `LuaEntity.mine` and `spill_item_stack` are engine calls and stay deterministic. Prefer the array from `get_contents()` over iterating a hash to decide item order.

**Quality.** No `quality` dependency and no `(?)` optional dependency. Always copy the `quality` field on stacks. Base-only games only have `"normal"`. A quality-boosted vehicle, if the engine applies one, can have more than 400 health; that is engine behavior, not something v0.1 special-cases.

**Assets.** Reference `__base__/graphics/...` and `__base__/sound/...`. The mod zip must not contain Wube's PNGs or OGGs. The game loads those paths from the base mod.

**Factoriopedia.** Leave `factoriopedia_simulation` nil (section 1).

**Shared leg prototypes.** A deepcopy that forgets to rename `spider_engine.legs[].leg` makes every forest crawler spawn real `spidertron-leg-*` entities. Speed and resistance edits then hit the spidertron.

**`minable.result`.** Must be `"forest-crawler"`. The function sets this from `arguments.name`. A naive deepcopy does not.

---

## 11. v0.1 implementation order

1. `info.json` (`factorio_version` 2.1, `base >= 2.1`), `changelog.txt`, and `locale/en/forest-crawler.cfg` with the keys in section 9.
2. `data.lua`: fuel category `forest-crawler-wood`, item `saw-blade`, item-with-entity-data `forest-crawler`, both recipes `enabled = false`, technology with prerequisites `electronics` and `logistic-science-pack`.
3. Same file: `create_spidertron` with `scale = 0.6`, `leg_scale = 1`, `leg_movement_speed = 0.4`, `factoriopedia_simulation = nil`. Error if the function is missing.
4. Patch the vehicle: burner from section 2 at `"1MW"`, `equipment_grid = nil`, `guns = {}`, `automatic_weapon_cycling = false`, health 400, `resistances = {}`, `inventory_size = 30`, `trash_inventory_size = 0`, `chunk_exploration_radius = 0`, `allow_remote_driving = false`. Keep legs 1, 4, 5, 8 and delete the other four leg prototypes. Clear leg resistances. Register sound `forest-crawler-buzz`.
5. `data-updates.lua`: append `forest-crawler-wood` to wood's `fuel_categories` and leave `chemical` in place.
6. `control.lua`: rebuild the occupied set on init and configuration change, maintain it from build / drive / destroy events, `on_nth_tick(15)`.
7. On that tick, cap fuel at 20 wood (same quality), spill trunk overflow with `spill_item_stack`. Then, only with a driver and `abs(speed) >= 0.01`, `mine` trees in radius 2 into a script inventory and insert through the same fuel-then-trunk path. Play `forest-crawler-buzz` at most once per vehicle per 60 ticks while a scan actually mined something.
8. Boot a freeplay map and run the plan's playtest list: tech sits beside grenades without steel, coal cannot fuel it, moving harvests live and dead trees, stopping stops the chop and the buzz, a full trunk spills, biters kill it, no rockets, the spidertron remote does not drive it.
9. Tune `movement_energy_consumption` and `leg_movement_speed` from that drive. Change those two fields only; leave `effectivity` at 1.
10. Stop. The saw gun, six-leg alternative, custom buzz ogg, and new sprites are later milestones.

---

## Not verified in-game

- A burner spider-vehicle with no equipment grid actually walks, and stalls when the fuel slot and `currently_burning` are both empty.
- `auto_refuel = false` is required. The default-true description says it refills from the spider vehicle; the amount it moves was not observed.
- `movement_energy_consumption` is a flat draw while moving, rather than scaled by speed. The prototype description is empty. The 1 MW distance column uses an estimated 5 tiles/s.
- `leg_movement_speed = 0.4` produces a speed near 0.4× the wiki's ~46 km/h. The wiki figure was not re-measured on 2.1.25.
- `LuaEntity.mine` on a tree leaves `remains_when_mined` and does not apply mining productivity.
- The harvest speed threshold 0.01 tiles/tick separates "parked" from "walking" given gait wobble.
- `electric-mining-drill.ogg` is long enough that a 60-tick retrigger does not stack, and it is acceptable as a saw.
- With `allow_remote_driving = false`, the spidertron remote's `"controllable"` cursor ignores the vehicle. The flag's prototype description is blank.
- Setting `LuaEntity.color` tints the torso mask, and the driver does not override it. The override sentence in the docs names cars.
