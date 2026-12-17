local wood = data.raw.item.wood
if wood then
  wood.fuel_categories = wood.fuel_categories or { "chemical" }
  local found = false
  for _, category in ipairs(wood.fuel_categories) do
    if category == "forest-crawler-wood" then
      found = true
    end
  end
  if not found then
    table.insert(wood.fuel_categories, "forest-crawler-wood")
  end
end
