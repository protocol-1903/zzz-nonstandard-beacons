---@diagnostic disable: inject-field, undefined-field
---@namespace zzz-nonstandard-beacons

---@type storage
storage = storage --[[@as storage]]

if not storage.previous_version or storage.previous_version == script.active_mods["zzz-nonstandard-beacons"] then return end

storage.deathrattles = nil
storage.custom_beacon_prototypes = storage.modded_beacons or {}
for index, value in pairs(storage.custom_beacon_prototypes) do
  storage.custom_beacon_prototypes[index] = { uses_module_effects = value --[[@as boolean]] }
end
storage.modded_beacons = nil
