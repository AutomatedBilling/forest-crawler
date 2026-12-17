# Forest Crawler — Project Plan

Working title: **Forest Crawler**. Internal mod name: `forest-crawler`.

Early-game vehicle for chopping a path through Nauvis. The player fantasy is a cheap copper walker with a buzz saw: you unlock it around the time grenades show up, feed it wood, and it eats the forest in front of it.

This document is the handoff for implementation. v0.1 uses stock spidertron art. A separate visual pass comes after something is drivable.

---

## 1. Goals

### Player fantasy

The first forests are a chore. Grenades work, but they are a military detour and they waste the wood. The Forest Crawler is a purpose-built answer: slow, fragile, obviously mechanical, fueled by the trees it cuts.

### v0.1 (playable, stock art)

- New vehicle, copied from the base `spider-vehicle` prototype and then reduced.
- New intermediate item: **saw blade** (4 iron plate → 1 saw blade).
- Vehicle recipe: **100 copper plate, 20 electronic circuits, 4 saw blades**.
- Technology that unlocks both recipes, landing **before or beside grenades** (see recommendation below).
- Fueled **only by wood**. Harvested wood fills the fuel slot first, then the trunk.
- Walking near trees harvests them instantly and plays a buzz while that is happening.
- Smaller, slower, and much weaker than a spidertron.
- Fewer legs in data (proposed: **4**). The torso sheet will still show eight hip sockets until the art pass. That mismatch is accepted for v0.1.
- No new sprites required to boot the mod. Tint and scale only.

### Explicitly later (stretch)

- **Saw shot:** the only weapon. A line of destruction in the firing direction. Trees hit this way are destroyed, not harvested.
- Visual identity: a crawler, not a recolored spidertron. Fewer legs that actually attach to the body, a visible saw, copper/wood materials.
- Remote driving, equipment grid, logistics, passenger seats. Not part of the fantasy unless playtesting asks for them.

### Non-goals

- Replacing or nerfing the real spidertron.
- Clearing rocks, cliffs, or nests.
- A new tree type, or a dependency on Alien Biomes. Any entity of type `tree` should work, including modded trees, because that falls out of the harvest script.
- Space Age content. The mod must load with base alone.

---

## 2. What the base game actually gives us

Checked against the local install: Factorio base **2.1.25** at `C:\Program Files (x86)\Steam\steamapps\common\Factorio`.

The spidertron is built by `create_spidertron()` in `data/base/prototypes/entity/entities.lua`. One call creates the vehicle and eight legs:

| Property | Spidertron (2.1) | Forest Crawler proposal |
|---|---|---|
| Scale | 1 | ~0.6 |
| Health | 3000, heavy resistances | ~400, little or no resistance |
| Guns | 4 rocket launchers, chain fire | none in v0.1 |
| Inventory | 80 + 20 trash | ~30 trunk, no trash slots |
| Equipment grid | 10×6 armor grid | none |
| Energy | `type = "void"` (no fuel slot) | burner, wood only |
| Movement draw | 250 kW (irrelevant while void) | **1 MW** burner. 50–100 kW would cross hundreds of tiles on five wood |
| Map reveal | 3 chunks | 0 |
| Remote driving | on | off |
| Legs | 8, two walk groups | 4, two walk groups |
| Weight / item | placeable item is 1 ton | keep stack size 1; weight can stay or drop |

Important 2.1 facts the design has to respect:

- **Spidertron does not burn fuel.** `energy_source` is `void`, and the equipment grid does not power the legs. Swap in a burner and clear the grid. `movement_energy_consumption` only matters after that.
- **Clone by calling `create_spidertron`**, which is a global in base's `data.lua`, then patch the new prototypes. A deepcopy has scale 1 baked into every box, mount, and sprite. The function is undocumented, so `data.lua` should error if it is missing. Full notes: [docs/technical-implementation.md](docs/technical-implementation.md).
- **Wood already lists fuel categories as an array** (`fuel_categories = {"chemical"}`, fuel value 2 MJ). Adding a dedicated category onto wood, and pointing the crawler’s burner at only that category, keeps coal out of the fuel slot without breaking boilers.
- **Circuits** in the recipe are the item `electronic-circuit`.
- **Grenades** unlock from `military-2`. Prerequisites: `military`, `steel-processing`, `logistic-science-pack`. Cost: 20 packs of red + green science, 15 seconds each.
- The spidertron **item is tintable** (`icon_tintable` + mask), but that tint follows the player's color. A copper v0.1 paint is a static `tint` on the existing mask layers, with runtime tint turned off. See the art strategy.
- Legs are separate entities (`spidertron-leg-1` … `8`) with their own graphics set. Dropping to four legs is data. The body sprite still draws eight sockets.

Author is `bill5125`, matching `latitudinal-biomes`. Factorio target is 2.1.

---

## 3. Recommended unlock

Put a new technology, `forest-crawler`, **next to grenades but not behind steel**.

- Prerequisites: `electronics`, `logistic-science-pack`.
- Science: red + green. Suggested cost: 30 packs, 15 seconds. Close to `military-2`, cheaper than a vehicle people will rebuild after biters trash it.
- Effects: unlock `saw-blade` and `forest-crawler` recipes.
- Do **not** require `steel-processing` or `military`. The recipe is copper, iron, and circuits. Gating it on steel would make grenades the earlier forest tool for no reason.

`electronics` itself is red-science-only, so the real gate is green science (the same era as grenades). A player who rushes military-2 and a player who rushes the crawler finish in the same neighborhood.

Saw blades are not crafted from the start. Both recipes start `enabled = false`.

Crafting time: saw blade ~0.5 s, vehicle ~5 s. The vehicle is hand-craftable (no assembler tier gate).

---

## 4. Vehicle behavior (v0.1)

### Driving and fuel

- Burner, one fuel slot, `fuel_categories = { "forest-crawler-wood" }`, `effectivity = 1`, `burnt_inventory_size = 0`, `auto_refuel = false`. Auto-refuel would pull trunk wood back into the slot and fight the cap.
- `movement_energy_consumption = "1MW"`. One wood is 2 MJ, so one log lasts about 2 seconds. Five wood is about 50 tiles at the guessed speed. A live tree drops 4 wood, so a dense stand refills the tank and a clearing spends it. The earlier 50–100 kW guess would make fuel almost free.
- In `data-updates.lua`, append `forest-crawler-wood` to wood’s `fuel_categories`. Leave `chemical` in place.
- Script cap of **20 wood** in the fuel slot, same quality only. Overflow goes to the trunk, then `spill_item_stack`. Never delete it. Run the cap even when parked.
- No equipment grid.

### Harvest

- Track crawlers by `unit_number`. Every 15 ticks, if the vehicle has a driver and `abs(speed) >= 0.01`, search radius 2 for `type == "tree"` (at most 16).
- Fell them with `LuaEntity.mine` into a script inventory, then the same fuel-then-trunk insert. That matches hand-chop yield, including dead trees and Alien Biomes trees, and leaves stumps the way chopping does. `destroy` is the later saw-shot, not the harvest.
- Do not grant a productivity bonus. If the first playtest drops extra wood, switch to reading `mineable_properties.products` and then `destroy`.
- Parked crawlers are not searched. Non-wood products go straight to the trunk.
- Buzz: a `sound` prototype pointing at `__base__/sound/electric-mining-drill.ogg`. Play it at most once per vehicle per 60 ticks, and only on a scan that mined something. Nothing in base is a saw. A custom ogg can replace the filename later without changing the runtime call. The spidertron motion voice stays as the driving sound.

### Combat posture

- Not a weapon platform in v0.1. Empty `guns`, no chain shooting.
- `is_military_target = true` so biters will kill a crawler that drives into them. Low health makes that lesson immediate.
- No spidertron remote support (`allow_remote_driving = false`). The remote staying a late-game toy is part of keeping this vehicle early.

### Starting stats

Pass `scale = 0.6`, `leg_scale = 1`, `leg_movement_speed = 0.4` into `create_spidertron`, then patch the vehicle. `leg_movement_speed` is the speed knob. There is no max-speed field. 0.4× is a guess against the wiki’s ~46 km/h spidertron, not a measurement.

- Health **400**, `resistances = {}` on the body and on the kept legs.
- Trunk **30**. `trash_inventory_size = 0`. `chunk_exploration_radius = 0`. `guns = {}` and `automatic_weapon_cycling = false`.
- Legs **1, 4, 5, and 8** (the four corners). That keeps walking groups 1 and 2 on opposite diagonals. Delete the other four leg prototypes. Do not keep legs 1–4; those mounts are all on the right side.
- `allow_remote_driving = false`. `is_military_target = true`. `factoriopedia_simulation = nil`, or the in-game page spawns a real spidertron.
- `minable.result` must be `forest-crawler`. The function sets this from the name. A deepcopy would still mine into a spidertron item.

Tune only `movement_energy_consumption` and `leg_movement_speed` after the first drive. Leave `effectivity` at 1. Whether 1 MW is a flat draw while moving was not confirmed in a running game.

---

## 5. Stretch weapon (not v0.1)

One gun. Firing spends a saw blade as ammo (or a magazine of blades). The attack is a short line in the aim direction. Every tree in that line is **destroyed with no items**. That is the “I need a road and I do not care about the wood” button, distinct from driving, which harvests.

Build it later as one gun whose ammo fires a script trigger. The handler picks trees along the aim line and calls `destroy`, which drops nothing. A damage projectile or a beam will not: live trees have 50 health and a gray damaged stage, modded trees vary, and a hit that is “enough” is also dangerous to the player. `die` spawns the stump corpse and does not pay out `minable` wood.

Four stock rocket launchers must not be left on the prototype “for now.” An early rocket spider is a different mod.

---

## 6. Art strategy

Full notes: [docs/visual-design.md](docs/visual-design.md), from the [visual investigation](da2ecd39-4262-4782-bb61-3cf432cf5eaf).

**v0.1 is a small spidertron.** Scale about 0.6, four leg entities, and a static copper tint on the stock mask layers. Turn `apply_runtime_tint` off for those layers so the player's color does not replace the copper. No new PNGs are required to load. The dome, red lamps, and rocket pods are painted into the cabin frames, so emptying `guns` does not remove the guns from the picture.

**Empty hips are pixels, not missing entities.** The eight ball joints are painted on `spidertron-body-bottom.png`, a single frame that does not rotate with the cabin. Deleting four leg entities leaves four empty sockets. The wreck (`spidertron-remnants`) is a separate painting and still shows eight legs. Call both out in the changelog so they are not filed as bugs. Four empty hips read more clearly than six legs on eight sockets, which matches the four-leg decision.

**First art milestone, after the harvest loop is worth keeping:** a new body with four sockets and a saw baked into the cabin frames, plus a saw-blade icon, a vehicle icon, and a 256px technology icon. Keep the stock leg sprites by `__base__` reference and move `mount_position` onto the sockets you draw. That is what stops the spidertron read without redrawing the leg sheets. Draw the saw-blade icon first; it is the practice piece, and v0.1 does not wait on it.

Do not spend that pass editing Wube's hip ring. A forked PNG can ship in a mod, but Wube still owns it and can demand it be removed. Reference anything unchanged. Draw the body, the saw, and the icons. Spidertron is a bad first sprite (64 cabin facings, a separate hip ring, stretchable legs). The practice order is: tint something, draw one 64px icon, draw one chest-sized prop, then a rotating body.

New art is drawn at the 2× size Factorio 2.0 expects (`scale = 0.5`). Do not also multiply those new sheets by the v0.1 scale of 0.6. That 0.6 factor is only for shrinking the stock spidertron graphics.

---

## 7. Mod shape

```
forest-crawler/
  info.json                 factorio_version 2.1, depends on base >= 2.1
  data.lua                  fuel category, items, recipes, tech, create_spidertron + patch, buzz sound
  data-updates.lua          append the wood fuel category
  control.lua               occupied-vehicle set, fuel cap, harvest, buzz throttle
  locale/en/forest-crawler.cfg
  changelog.txt
```

Prototypes to add:

- `fuel-category` `forest-crawler-wood`
- `item` `saw-blade`
- `item-with-entity-data` `forest-crawler`
- `recipe` `saw-blade`, `recipe` `forest-crawler`
- `technology` `forest-crawler`
- `spider-vehicle` `forest-crawler`
- `spider-leg` `forest-crawler-leg-1`, `4`, `5`, and `8` (the function creates all eight; delete 2, 3, 6, and 7)

Copy remnants, corpse, and sounds from spidertron by reference (`__base__` paths). Do not vendor Wube’s PNGs into this repo.

Runtime state lives in `storage`, not `global`. Harvest, inserts, and spills run in `on_nth_tick` so every peer does the same work. Do not branch on a local player.

Quality: do not take a dependency on Space Age. If the quality mod is present, normal recipe/item definitions should ride along without custom quality code.

---

## 8. Playtest checklist (first time it boots)

1. New freeplay map. Tech is invisible before electronics and green science, visible beside military-2, and does not require steel.
2. Craft cost matches 16 iron (blades) + 100 copper + 20 circuits.
3. Coal, solid fuel, and rocket fuel cannot enter the fuel slot. Wood can.
4. Drive into a mixed forest: live trees and dead trees become wood. Fuel sits near the cap; overflow is in the trunk.
5. Stop inside trees: chopping stops, buzz stops.
6. Fill the trunk, cut another tree: wood hits the ground.
7. A few medium biters destroy it. No rockets fire. Spidertron remote does not drive it.
8. It is obviously slower and smaller than a spawned-in spidertron.
9. Save/load keeps fuel and trunk.
10. Loads with base only, and still harvests trees if Alien Biomes is enabled.

---

## 9. Locked decisions

| Topic | Decision |
|---|---|
| Factorio | 2.1, base only |
| Author | `bill5125` |
| v0.1 weapon | off. Saw shot is the milestone after the harvester feels good |
| Legs | 4 in data, stock 8-socket body art until the art pass |
| Tech | red + green science, beside grenades, no steel requirement |
| Harvest | only while moving; all `tree` entities; yield kept; spill when full |
| Fuel buffer | 20 wood, then trunk, then spill. `auto_refuel` off |
| Movement draw | 1 MW, `effectivity` 1. Tune after the first drive |
| Grid / remote / guns | all off. `chain_shooting_cooldown_modifier` stays 1 |
| Legs kept | 1, 4, 5, 8. Delete the side legs |
| Clone | call `create_spidertron` at scale 0.6, then patch |
| v0.1 art | scale + static copper tint |

---

## 10. Handoff

Both investigations are in, and their decisions are folded above.

- **Technical:** [docs/technical-implementation.md](docs/technical-implementation.md), from [technical research](c690892c-9f26-4134-bd09-53dd96a8e7b6). That file is the build spec, including the implementation order and the list of things not yet driven in game.
- **Visual:** [docs/visual-design.md](docs/visual-design.md), from [visual research](da2ecd39-4262-4782-bb61-3cf432cf5eaf). v0.1 stays stock art. The first drawn body is a new four-socket hull.

v0.1 can be implemented from section 11 of the technical note. It does not wait on new sprites. The first playtest has to confirm that a burner spider with no grid actually walks, that 1 MW feels like the wood math, and that `leg_movement_speed = 0.4` is slower than a car.
