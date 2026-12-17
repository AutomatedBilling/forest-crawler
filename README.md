# Forest Crawler

Early-game wood-clearing vehicle for Factorio 2.1. A smaller, slower, cheaper spidertron that runs on wood and harvests trees it walks into.

Design and implementation notes live in [FOREST_CRAWLER_PROJECT_PLAN.md](./FOREST_CRAWLER_PROJECT_PLAN.md).

Target game: Factorio **2.1** (base mod `2.1.25` on this machine). No Space Age dependency.

## Playtest commands

Open the console with the `` ` `` key. Commands that start with `/c` turn off achievements for that save. `/forest-crawler` does not.

Spawn a fueled forest crawler and get in. Stand in the open so the tile is empty. The fuel slot holds 100 wood; 20 is a short fill:

```
/c local p = game.player
local v = p.surface.create_entity{name="forest-crawler", position={p.position.x + 5, p.position.y}, force=p.force, raise_built=true}
v.get_fuel_inventory().insert{name="wood", count=20}
v.set_driver(p)
```

Unlock the crawler technology, its prerequisites, and insert crafting materials:

```
/c local p = game.player
local f = p.force
for _, name in ipairs({"automation-science-pack", "logistic-science-pack", "electronics", "forest-crawler"}) do
  f.technologies[name].researched = true
end
p.insert{name="iron-plate", count=200}
p.insert{name="copper-plate", count=200}
p.insert{name="electronic-circuit", count=40}
```

Read the current tuning, including live speed while you are driving:

```
/forest-crawler get
```

Set fuel use in megawatts. This applies immediately to every crawler while it is moving. `1.2` is the built-in rate. The command adds or refunds burner energy so the wood lasts as long as that rate implies:

```
/forest-crawler consumption 1.5
```

`/forest-crawler speed` and `/forest-crawler size` print the current values. Leg speed and body size are part of the prototype, so those two cannot be changed from the console. Fuel use can.
