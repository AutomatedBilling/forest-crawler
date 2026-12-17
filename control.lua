local FUEL_CAP = 100 -- one wood stack; wood stacks to 100, not 200
local HARVEST_RADIUS = 4 -- diameter doubled from the 0.1.0 test (radius 2)
local BASE_CONSUMPTION_MW = 2
local BODY_SCALE = 0.84
local LEG_SCALE = 0.45
local LEG_MOVEMENT_SPEED = 0.32
local SPEED_THRESHOLD = 0.01
local BUZZ_GAP = 60
local COPPER = { r = 0.85, g = 0.45, b = 0.25, a = 1 }

local crawler_filter = { { filter = "name", name = "forest-crawler" } }

local function quality_name(quality)
  if type(quality) == "string" then
    return quality
  end
  if type(quality) == "table" and quality.name then
    return quality.name
  end
  return "normal"
end

local function give(vehicle, name, quality, count)
  local left = count
  quality = quality_name(quality)
  if name == "wood" then
    local fuel = vehicle.get_fuel_inventory()
    if fuel then
      local stack = fuel[1]
      local can_stack = true
      local have = 0
      if stack and stack.valid_for_read then
        if stack.name == "wood" and quality_name(stack.quality) == quality then
          have = stack.count
        else
          can_stack = false
        end
      end
      if can_stack and have < FUEL_CAP then
        local moved = fuel.insert{ name = "wood", count = math.min(left, FUEL_CAP - have), quality = quality }
        left = left - moved
      end
    end
  end
  if left > 0 then
    local trunk = vehicle.get_inventory(defines.inventory.spider_trunk)
    if trunk then
      left = left - trunk.insert{ name = name, count = left, quality = quality }
    end
  end
  if left > 0 then
    vehicle.surface.spill_item_stack{
      position = vehicle.position,
      stack = { name = name, count = left, quality = quality },
      allow_belts = true,
    }
  end
end

local function cap_fuel(vehicle)
  local fuel = vehicle.get_fuel_inventory()
  if not fuel then
    return
  end
  local stack = fuel[1]
  if not stack or not stack.valid_for_read then
    return
  end
  local quality = quality_name(stack.quality)
  if stack.name ~= "wood" then
    local name, count = stack.name, stack.count
    stack.clear()
    give(vehicle, name, quality, count)
    return
  end
  if stack.count > FUEL_CAP then
    local extra = stack.count - FUEL_CAP
    stack.count = FUEL_CAP
    give(vehicle, "wood", quality, extra)
  end
end

local function track(entity)
  if not entity or not entity.valid or entity.name ~= "forest-crawler" then
    return
  end
  storage.crawlers[entity.unit_number] = true
  entity.color = COPPER
  local fuel = entity.get_fuel_inventory()
  if fuel and fuel.supports_filters() and fuel.can_set_filter(1, "wood") then
    fuel.set_filter(1, "wood")
  end
end

local function untrack(entity)
  if not entity or not entity.valid then
    return
  end
  local unit_number = entity.unit_number
  if unit_number then
    storage.crawlers[unit_number] = nil
    storage.buzz_next[unit_number] = nil
  end
end

local function ensure_storage()
  storage.crawlers = storage.crawlers or {}
  storage.buzz_next = storage.buzz_next or {}
  if not storage.harvest_buffer or not storage.harvest_buffer.valid then
    storage.harvest_buffer = game.create_inventory(64)
  end
end

local function rebuild()
  ensure_storage()
  storage.crawlers = {}
  for _, surface in pairs(game.surfaces) do
    for _, entity in ipairs(surface.find_entities_filtered{ name = "forest-crawler" }) do
      track(entity)
    end
  end
end

local function harvest_buffer()
  if not storage.harvest_buffer or not storage.harvest_buffer.valid then
    storage.harvest_buffer = game.create_inventory(64)
  end
  return storage.harvest_buffer
end

local function on_tick()
  if not storage.crawlers then
    return
  end
  local ids = {}
  for unit_number in pairs(storage.crawlers) do
    ids[#ids + 1] = unit_number
  end
  table.sort(ids)
  for _, unit_number in ipairs(ids) do
    local vehicle = game.get_entity_by_unit_number(unit_number)
    if not vehicle or not vehicle.valid or vehicle.name ~= "forest-crawler" then
      storage.crawlers[unit_number] = nil
      storage.buzz_next[unit_number] = nil
    else
      cap_fuel(vehicle)
      if vehicle.get_driver() and math.abs(vehicle.speed) >= SPEED_THRESHOLD then
        local trees = vehicle.surface.find_entities_filtered{
          position = vehicle.position,
          radius = HARVEST_RADIUS,
          type = "tree",
          limit = 64,
        }
        local mined_any = false
        local buffer = harvest_buffer()
        for _, tree in ipairs(trees) do
          if tree.valid then
            buffer.clear()
            if tree.mine{ inventory = buffer, force = false } then
              mined_any = true
              for _, item in ipairs(buffer.get_contents()) do
                give(vehicle, item.name, item.quality, item.count)
              end
              buffer.clear()
            end
          end
        end
        if mined_any then
          local next_tick = storage.buzz_next[unit_number] or 0
          if game.tick >= next_tick then
            vehicle.surface.play_sound{
              path = "forest-crawler-buzz",
              position = vehicle.position,
              volume_modifier = 1,
            }
            storage.buzz_next[unit_number] = game.tick + BUZZ_GAP
          end
        end
      end
    end
  end
end

local function apply_consumption(vehicle)
  local mw = storage.consumption_mw
  if not mw or math.abs(mw - BASE_CONSUMPTION_MW) < 1e-6 then
    return
  end
  if math.abs(vehicle.speed) < 1e-6 then
    return
  end
  local burner = vehicle.burner
  if not burner or not burner.valid or not burner.currently_burning then
    return
  end
  local delta = (mw - BASE_CONSUMPTION_MW) * 1000000 / 60
  local remaining = burner.remaining_burning_fuel - delta
  if remaining < 0 then
    remaining = 0
  else
    local cap = 2000000
    local item = prototypes.item[burner.currently_burning.name]
    if item and item.fuel_value and item.fuel_value > 0 then
      cap = item.fuel_value
    end
    if remaining > cap then
      remaining = cap
    end
  end
  burner.remaining_burning_fuel = remaining
end

local function on_consumption_tick()
  if not storage.crawlers or not storage.consumption_mw then
    return
  end
  if math.abs(storage.consumption_mw - BASE_CONSUMPTION_MW) < 1e-6 then
    return
  end
  local ids = {}
  for unit_number in pairs(storage.crawlers) do
    ids[#ids + 1] = unit_number
  end
  table.sort(ids)
  for _, unit_number in ipairs(ids) do
    local vehicle = game.get_entity_by_unit_number(unit_number)
    if vehicle and vehicle.valid and vehicle.name == "forest-crawler" then
      apply_consumption(vehicle)
    end
  end
end

local function register_ticks()
  script.on_nth_tick(15, on_tick)
  script.on_nth_tick(1, on_consumption_tick)
end

register_ticks()

script.on_init(function()
  storage.crawlers = {}
  storage.buzz_next = {}
  storage.harvest_buffer = game.create_inventory(64)
  rebuild()
end)

script.on_load(register_ticks)

script.on_configuration_changed(function()
  rebuild()
end)

local function on_built(event)
  ensure_storage()
  track(event.entity)
end

local function on_removed(event)
  if storage.crawlers then
    untrack(event.entity)
  end
end

script.on_event(defines.events.on_built_entity, on_built, crawler_filter)
script.on_event(defines.events.on_robot_built_entity, on_built, crawler_filter)
script.on_event(defines.events.script_raised_built, on_built, crawler_filter)
script.on_event(defines.events.on_player_mined_entity, on_removed, crawler_filter)
script.on_event(defines.events.on_robot_mined_entity, on_removed, crawler_filter)
script.on_event(defines.events.on_entity_died, on_removed, crawler_filter)
script.on_event(defines.events.script_raised_destroy, on_removed, crawler_filter)

script.on_event(defines.events.on_player_driving_changed_state, function(event)
  ensure_storage()
  local entity = event.entity
  if entity and entity.valid and entity.name == "forest-crawler" then
    track(entity)
    cap_fuel(entity)
  end
  local player = game.get_player(event.player_index)
  if player and player.vehicle and player.vehicle.valid and player.vehicle.name == "forest-crawler" then
    track(player.vehicle)
    cap_fuel(player.vehicle)
  end
end)

local function reply(player_index, message)
  local player = player_index and game.get_player(player_index)
  if player then
    player.print(message)
  else
    game.print(message)
  end
end

local function driving_crawler(player_index)
  local player = player_index and game.get_player(player_index)
  if player and player.vehicle and player.vehicle.valid and player.vehicle.name == "forest-crawler" then
    return player.vehicle
  end
end

local function live_speed_text(player_index)
  local vehicle = driving_crawler(player_index)
  if not vehicle then
    return "you are not driving one"
  end
  local tiles_per_second = math.abs(vehicle.speed) * 60
  return string.format("%.2f tiles/s (%.1f km/h)", tiles_per_second, tiles_per_second * 3.6)
end

local function print_status(player_index)
  local mw = storage.consumption_mw or BASE_CONSUMPTION_MW
  reply(player_index, string.format(
    "Forest crawler: fuel %.3g MW (built-in %.3g MW). Leg speed factor %.2f, live speed %s. Body scale %.2f, leg scale %.2f.",
    mw, BASE_CONSUMPTION_MW, LEG_MOVEMENT_SPEED, live_speed_text(player_index), BODY_SCALE, LEG_SCALE))
end

commands.add_command("forest-crawler", "Read forest crawler speed, size, and fuel use, or set fuel use in MW.", function(event)
  local param = event.parameter or ""
  local command, rest = param:match("^(%S+)%s*(.*)$")
  command = command and command:lower() or "get"
  if command == "get" or command == "status" then
    print_status(event.player_index)
    return
  end
  if command == "speed" then
    if rest ~= "" then
      reply(event.player_index, "Leg speed stays at factor " .. LEG_MOVEMENT_SPEED .. " until the mod is reloaded. Live speed: " .. live_speed_text(event.player_index) .. ".")
    else
      reply(event.player_index, "Leg speed factor " .. LEG_MOVEMENT_SPEED .. ". Live speed: " .. live_speed_text(event.player_index) .. ".")
    end
    return
  end
  if command == "size" then
    reply(event.player_index, string.format(
      "Body scale %.2f, leg scale %.2f, measured against a spidertron at 1. Size stays until the mod is reloaded.",
      BODY_SCALE, LEG_SCALE))
    return
  end
  if command == "consumption" or command == "fuel" then
    if rest == "" then
      local mw = storage.consumption_mw or BASE_CONSUMPTION_MW
      reply(event.player_index, string.format("Fuel use is %.3g MW. The built-in rate is %.3g MW.", mw, BASE_CONSUMPTION_MW))
      return
    end
    local mw = tonumber(rest)
    if not mw or mw <= 0 then
      reply(event.player_index, "Usage: /forest-crawler consumption 1.5")
      return
    end
    if math.abs(mw - BASE_CONSUMPTION_MW) < 1e-6 then
      storage.consumption_mw = nil
    else
      storage.consumption_mw = mw
    end
    reply(event.player_index, string.format("Fuel use set to %.3g MW for every forest crawler. It applies while the vehicle is moving.", mw))
    return
  end
  reply(event.player_index, "Usage: /forest-crawler get | speed | size | consumption <MW>")
end)
