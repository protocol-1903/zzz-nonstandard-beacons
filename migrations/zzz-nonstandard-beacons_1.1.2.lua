---@diagnostic disable: call-non-callable, param-type-mismatch
---@namespace zzz-nonstandard-beacons

---@type storage
storage = storage --[[@as storage]]

if not storage.previous_version or storage.previous_version == script.active_mods["zzz-nonstandard-beacons"] then return end

for index, metadata in pairs(storage) do
  if index ~= "deathrattles" then
    if metadata.beacon.valid and metadata.source.valid and metadata.manager.valid then
      ---@cast metadata.manager LuaEntity
      ---@cast metadata.source LuaEntity
      ---@cast metadata.beacon LuaEntity

      local manager = metadata.beacon.surface.create_entity {
        name = "nsb-internal-manager",
        position = metadata.beacon.position,
        force = metadata.beacon.force,
      }

      metadata.manager.destroy()

      -- connect source and manager
      manager.get_wire_connector(defines.wire_connector_id.circuit_green, true).connect_to(metadata.source.get_wire_connector(defines.wire_connector_id.circuit_green, true), false, defines.wire_origin.script)

      -- set circuit settings
      local source_behaviour = metadata.source.get_or_create_control_behavior()
      local manager_behaviour = manager.get_or_create_control_behavior()

      source_behaviour.circuit_read_working = true
      source_behaviour.circuit_working_signal = { type = "item", name = "nsb-internal-item" }
      manager_behaviour.circuit_enable_disable = true
      local to_be_enabled = metadata.source.status == defines.entity_status.working
      manager.get_or_create_control_behavior().circuit_condition = {
        comparator = to_be_enabled and "=" or "≠",
        constant = 0,
        first_signal = {
          name = "nsb-internal-item",
          type = "item",
        },
      }

      -- change the beacon state
      if to_be_enabled then
        metadata.beacon.disabled_by_script = false
        metadata.beacon.custom_status = {
          diode = defines.entity_status_diode.green,
          label = { "entity-status.working" },
        }
      else
        metadata.beacon.disabled_by_script = true
        metadata.beacon.custom_status = {
          diode = defines.entity_status_diode.red,
          label = { metadata.source.prototype.localised_description },
        } --[[@as CustomEntityStatus]]
      end

      storage[index].manager = manager
    else
      if metadata.beacon.valid then metadata.beacon.destroy() end
      if metadata.source.valid then metadata.source.destroy() end
      if metadata.manager.valid then metadata.manager.destroy() end
      ---@diagnostic disable-next-line: inject-field
      storage.beacons[index] = nil
    end
  end
end
