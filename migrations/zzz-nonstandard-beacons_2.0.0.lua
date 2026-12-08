storage.deathrattles = nil
if storage.modded_beacons then
  storage.custom_beacon_prototypes = storage.modded_beacons
  for index, value in pairs(storage.custom_beacon_prototypes) do
    storage.custom_beacon_prototypes[index] = {uses_module_effects = value}
  end
  storage.modded_beacons = nil
end