---@diagnostic disable: inject-field, undefined-field
---@namespace zzz-nonstandard-beacons

---@type storage
storage = storage --[[@as storage]]

if not storage.previous_version or storage.previous_version == script.active_mods["zzz-nonstandard-beacons"] then return end
-- changes to storage structure, nothing major
storage.deathrattles = nil
