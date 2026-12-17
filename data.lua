local item_sounds = require("__base__.prototypes.item_sounds")

local COPPER = { r = 0.85, g = 0.45, b = 0.25, a = 1 }

local function bake_copper_tint(node, seen)
  if type(node) ~= "table" or seen[node] then
    return
  end
  seen[node] = true
  if node.apply_runtime_tint then
    node.apply_runtime_tint = false
    node.tint = COPPER
  end
  for _, child in pairs(node) do
    bake_copper_tint(child, seen)
  end
end

if type(create_spidertron) ~= "function" then
  error("forest-crawler: create_spidertron is not in scope; base layout changed")
end

-- Body is 40% larger than the 0.6 test. Legs are 25% shorter than that same test.
-- create_spidertron multiplies leg_scale by the body scale, so pass the ratio.
local BODY_SCALE = 0.84
local LEG_SCALE = 0.45
create_spidertron{
  name = "forest-crawler",
  scale = BODY_SCALE,
  leg_scale = LEG_SCALE / BODY_SCALE,
  leg_thickness = 1,
  leg_movement_speed = 0.32, -- 0.4 reduced by 20%
  factoriopedia_simulation = nil,
}

local vehicle = data.raw["spider-vehicle"]["forest-crawler"]
vehicle.energy_source = {
  type = "burner",
  fuel_categories = { "forest-crawler-wood" },
  effectivity = 1,
  fuel_inventory_size = 1,
  burnt_inventory_size = 0,
  auto_refuel = false,
}
vehicle.movement_energy_consumption = "1.2MW"
vehicle.equipment_grid = nil
vehicle.guns = {}
vehicle.automatic_weapon_cycling = false
vehicle.chain_shooting_cooldown_modifier = 1
vehicle.max_health = 400
vehicle.resistances = {}
vehicle.inventory_size = 30
vehicle.trash_inventory_size = 0
vehicle.chunk_exploration_radius = 0
vehicle.allow_remote_driving = false
vehicle.is_military_target = true
-- Stone-furnace burn replaces the spidertron voice. Leg footsteps stay.
vehicle.working_sound = {
  sound = {
    filename = "__base__/sound/furnace.ogg",
    volume = 0.5,
    audible_distance_modifier = 0.5,
  },
  match_volume_to_activity = true,
  fade_in_ticks = 8,
  fade_out_ticks = 30,
}
vehicle.icon = nil
vehicle.icons = {
  { icon = "__base__/graphics/icons/spidertron-tintable.png", icon_size = 64 },
  { icon = "__base__/graphics/icons/spidertron-tintable-mask.png", icon_size = 64, tint = COPPER },
}
bake_copper_tint(vehicle.graphics_set, {})

-- Every other hip around the body: 1, 3, 6, 8. Stock walking groups
-- alternate around the ring, so this set would all be group 1. Split it
-- onto the two diagonals or the prototype fails to load.
local keep_leg = {
  ["forest-crawler-leg-1"] = 1,
  ["forest-crawler-leg-8"] = 1,
  ["forest-crawler-leg-3"] = 2,
  ["forest-crawler-leg-6"] = 2,
}
local kept_legs = {}
for _, leg in ipairs(vehicle.spider_engine.legs) do
  local group = keep_leg[leg.leg]
  if group then
    leg.walking_group = group
    kept_legs[#kept_legs + 1] = leg
  end
end
vehicle.spider_engine.legs = kept_legs

for _, index in ipairs({ 1, 3, 6, 8 }) do
  local leg = data.raw["spider-leg"]["forest-crawler-leg-" .. index]
  leg.resistances = {}
  bake_copper_tint(leg.graphics_set, {})
end
for _, index in ipairs({ 2, 4, 5, 7 }) do
  data.raw["spider-leg"]["forest-crawler-leg-" .. index] = nil
end

data:extend{
  {
    type = "fuel-category",
    name = "forest-crawler-wood",
  },
  {
    type = "item",
    name = "saw-blade",
    icon = "__forest-crawler__/graphics/icons/saw-blade.png",
    icon_size = 64,
    subgroup = "intermediate-product",
    order = "a[basic-intermediates]-b[saw-blade]",
    inventory_move_sound = item_sounds.metal_small_inventory_move,
    pick_sound = item_sounds.metal_small_inventory_pickup,
    drop_sound = item_sounds.metal_small_inventory_move,
    stack_size = 100,
  },
  {
    type = "item-with-entity-data",
    name = "forest-crawler",
    icons = {
      { icon = "__base__/graphics/icons/spidertron-tintable.png", icon_size = 64 },
      { icon = "__base__/graphics/icons/spidertron-tintable-mask.png", icon_size = 64, tint = COPPER },
    },
    subgroup = "transport",
    order = "b[personal-transport]-c[spidertron]-b[forest-crawler]",
    inventory_move_sound = item_sounds.spidertron_inventory_move,
    pick_sound = item_sounds.spidertron_inventory_pickup,
    drop_sound = item_sounds.spidertron_inventory_move,
    place_result = "forest-crawler",
    weight = 1 * tons,
    stack_size = 1,
  },
  {
    type = "recipe",
    name = "saw-blade",
    enabled = false,
    subgroup = "ammo",
    order = "f[saw-blade]",
    energy_required = 1,
    ingredients = {
      { type = "item", name = "iron-plate", amount = 4 },
    },
    results = {
      { type = "item", name = "saw-blade", amount = 1 },
    },
  },
  {
    type = "recipe",
    name = "forest-crawler",
    enabled = false,
    energy_required = 5,
    ingredients = {
      { type = "item", name = "copper-plate", amount = 100 },
      { type = "item", name = "electronic-circuit", amount = 20 },
      { type = "item", name = "saw-blade", amount = 4 },
    },
    results = {
      { type = "item", name = "forest-crawler", amount = 1 },
    },
  },
  {
    type = "technology",
    name = "forest-crawler",
    icons = {
      { icon = "__base__/graphics/icons/spidertron-tintable.png", icon_size = 64 },
      { icon = "__base__/graphics/icons/spidertron-tintable-mask.png", icon_size = 64, tint = COPPER },
    },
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
  },
  {
    type = "sound",
    name = "forest-crawler-buzz",
    filename = "__base__/sound/car-engine-driving.ogg",
    category = "game-effect",
    volume = 0.67,
    speed = 1.4, -- car driving sound at its maximum rev
    aggregation = {
      max_count = 4,
      remove = true,
      count_already_playing = true,
    },
  },
}
