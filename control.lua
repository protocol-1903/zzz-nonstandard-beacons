-- ============================================================================
-- HUMAN-CREATED SOFTWARE
-- Human-authored. Original work. Not AI-generated.
-- AI training, fine-tuning, dataset creation, and model evaluation prohibited.
-- See LICENSE for complete terms.
-- ============================================================================

---@namespace zzz-nonstandard-beacons

local mod_data = assert(prototypes.mod_data["zzz-nonstandard-beacons"], "error: nonstandard beacon mod data not found!")
local event_filter = assert(mod_data.data.event_filter, "error: nonstandard beacon event filter not found!") --[[@as EventFilter]]
local deconstruction_filter = assert(mod_data.data.deconstruction_filter, "error: nonstandard beacon deconstruction filter not found!") --[[@as string[] ]]
local custom_beacon_prototypes = assert(mod_data.data.custom_beacon_prototypes, "error: nonstandard beacon data not found!") --[[@as {[string]: CustomBeaconConfiguration}]]
-- local tooltip_fields = assert(mod_data.data.tooltip_fields, "error: nonstandard beacon tooltip fields not found!")

require "__perel__.util.general"
require "__perel__.util.scripts.fluids"

local glib = require "__glib__.glib"

local handlers = {}

---@class TooltipField
---@field source_type "burner"|"heat"|"electric"|"fluid"|"void"
---@field energy_source LuaBurnerPrototype|LuaHeatEnergySourcePrototype|LuaElectricEnergySourcePrototype|LuaFluidEnergySourcePrototype|LuaVoidEnergySourcePrototype
---@field low_status                    string
---@field header                        LocalisedString
---@field max_consumption               table<QualityID,double>
---@field max_fluid_per_second          FluidAmount?
---@field drain                         data.Energy?     electric energy source, minimum power draw
---@field min_working_temperature       LocalisedString? heat energy source,     minimum temperature to function
---@field max_buffer_temperature        LocalisedString? heat energy source,     maximum temperature in buffer
---@field maximum_effective_temperature LocalisedString? fluid energy source,    does not burn fluid
---@field minimum_input_temperature     LocalisedString? fluid energy source,    minimum temperature to function
---@field maximum_input_temperature     LocalisedString? fluid energy source,    maximum temperature to function

---@type table<string,TooltipField>
local tooltip_fields = {}

for name in pairs(custom_beacon_prototypes) do
  local beacon_prototype = prototypes.entity[name]
  local source_prototype = prototypes.entity[name .. "-source"]
  local source_type = source_prototype.burner_prototype and "burner" or
    source_prototype.heat_energy_source_prototype and "heat" or
    source_prototype.electric_energy_source_prototype and "electric" or
    source_prototype.fluid_energy_source_prototype and "fluid" or "void"
  local energy_source = source_type == "burner" and source_prototype.burner_prototype or
    source_type == "heat" and source_prototype.heat_energy_source_prototype or
    source_type == "electric" and source_prototype.electric_energy_source_prototype or
    source_type == "fluid" and source_prototype.fluid_energy_source_prototype or
    source_prototype.void_energy_source_prototype --[[@as LuaVoidEnergySourcePrototype]]

  local fuel_categories = source_prototype.burner_prototype and source_prototype.burner_prototype.fuel_categories or {}
  local fuel_category
  for category in pairs(fuel_categories) do
    fuel_category = category
  end
  local fluid_filter = (source_prototype.fluid_energy_source_prototype and source_prototype.fluid_energy_source_prototype.fluid_box.filter or {}).name
  local tooltip_category = helpers.is_valid_sprite_path("tooltip-category-" .. (fuel_category or fluid_filter or "")) and
    "tooltip-category-" .. (fuel_category or fluid_filter) or "tooltip-category-consumes"
  tooltip_fields[name] = {
    source_type = source_type,
    energy_source = energy_source,
    max_fluid_per_second = source_type == "fluid" and energy_source.fluid_usage_per_tick * 60 or nil,
    low_status = -- status for when power is low
      source_type == "burner" and "entity-status.no-fuel" or
      source_type == "fluid" and "entity-status.no-input-fluid" or
      source_type == "heat" and "entity-status.low-temperature" or
      source_type == "electric" and "entity-status.low-power" or "",
    header = {
      "custom-tooltip.font-header",
      source_type == "burner" and {
        "",
        "[img=" .. tooltip_category .. "] ",
        { "tooltip-category.consumes" },
        " ",
        fuel_category and { "fuel-category-name." .. fuel_category } or "",
      } or
      source_type == "fluid" and {
        "",
        "[img=" .. tooltip_category .. "] ",
        { "tooltip-category.consumes" },
        " ",
        fluid_filter and { "fluid-name." .. fluid_filter } or { "tooltip-category.fluid" },
      } or
      source_type == "heat" and {
        "",
        "[img=tooltip-category-heat] ",
        { "tooltip-category.consumes" },
        " ",
        { "tooltip-category.heat" },
      } or
      source_type == "electric" and {
        "",
        "[img=tooltip-category-electricity] ",
        { "tooltip-category.consumes" },
        " ",
        { "tooltip-category.electricity" },
      } or "",
    },
    max_consumption = {}, -- a property of all sources. differs per quality level
    drain =               -- only a property of electric sources
      source_type == "electric" and perel.calculate_power(source_prototype.electric_energy_source_prototype.drain) or nil,
    min_working_temperature =
      source_type == "heat" and energy_source.min_working_temperature and {
        "",
        tostring(energy_source.min_working_temperature),
        { "si-unit-degree-celsius" },
      } or nil,
    max_buffer_temperature =
      source_type == "heat" and energy_source.max_temperature and {
        "",
        tostring(energy_source.max_temperature),
        { "si-unit-degree-celsius" },
      } or nil,
    maximum_effective_temperature =
      source_type == "fluid" and energy_source.maximum_temperature and {
        "",
        perel.parse_si(energy_source.maximum_temperature),
        { "si-unit-degree-celsius" },
      },
    minimum_input_temperature =
      source_type == "fluid" and energy_source.minimum_input_temperature and {
        "",
        perel.parse_si(energy_source.minimum_input_temperature),
        { "si-unit-degree-celsius" },
      },
    maximum_input_temperature =
      source_type == "fluid" and energy_source.maximum_input_temperature and {
        "",
        perel.parse_si(energy_source.maximum_input_temperature),
        { "si-unit-degree-celsius" },
      },
  }

  for quality in pairs(prototypes.quality) do
    tooltip_fields[name].max_consumption[quality] = source_prototype.energy_usage * (source_prototype.quality_affects_energy_usage and 1 or source_prototype.energy_usage_quality_multiplier[quality])
  end
end

log "Beacon Data:"
log(serpent.block(custom_beacon_prototypes))

---@param tbl1 any
---@param tbl2 any
local function compare(tbl1, tbl2)
  if type(tbl1) ~= type(tbl2) then
    return false
  elseif type(tbl1) == "table" then
    for k, v in pairs(tbl1) do
      if not compare(v, tbl2[k]) then return false end
    end
    for k, v in pairs(tbl2) do
      if not compare(v, tbl1[k]) then return false end
    end
    return true
  else
    return tbl1 == tbl2
  end
end

---@class storage
---@field beacons {[uint]: CustomBeaconData?}
---@field beacon_pointers {[uint]: uint?}
---@field custom_beacon_prototypes {[string]: CustomBeaconConfiguration}
---@field previous_version string
---@field force_migrations boolean?
---@field watched_beacons {[uint]: LuaEntity?}
storage = {} --[[@as storage]]

---@class CustomBeaconData
---@field beacon LuaEntity
---@field source LuaEntity
---@field manager LuaEntity
---@field pointer uint
---@field monitor LuaEntity?
---@field mimic LuaEntity?

script.on_init(function()
  storage.beacons = storage.beacons or {}
  storage.beacon_pointers = storage.beacon_pointers or {}
  storage.custom_beacon_prototypes = storage.custom_beacon_prototypes or {}
  storage.watched_beacons = storage.watched_beacons or {}
  storage.previous_version = script.active_mods["zzz-nonstandard-beacons"]
end)

---@param entity LuaEntity?
local function safe_destroy(entity)
  if entity and entity.valid then
    entity.destroy()
  end
end

---@param beacon_data CustomBeaconData
local function make_custom_variant(beacon_data)
  -- skip if already exists as custom
  if beacon_data.monitor then return end
  local beacon = beacon_data.beacon
  local source = beacon_data.source
  local manager = beacon_data.manager
  -- create new entities
  local mimic = beacon.surface.create_entity {
    name = "nsb-internal-mimic",
    position = beacon.position,
    force = beacon.force,
  }
  local monitor = beacon.surface.create_entity {
    name = "nsb-internal-monitor",
    position = beacon.position,
    force = beacon.force,
  }

  -- connect monitor and mimic
  manager.get_wire_connector(defines.wire_connector_id.circuit_green, true).connect_to(monitor.get_wire_connector(defines.wire_connector_id.circuit_green, true) --[[@as LuaWireConnector]], false, defines.wire_origin.script)
  manager.get_wire_connector(defines.wire_connector_id.circuit_green, true).connect_to(mimic.get_wire_connector(defines.wire_connector_id.circuit_green, true) --[[@as LuaWireConnector]], false, defines.wire_origin.script)
  monitor.proxy_target_entity = beacon
  monitor.proxy_target_inventory = defines.inventory.beacon_modules
  local mimic_behaviour = mimic.get_or_create_control_behavior() --[[@as LuaConstantCombinatorControlBehavior]]
  mimic_behaviour.sections[1].set_slot(1, { value = { type = "item", name = "nsb-internal-item", quality = "normal" }, min = -1 })
  mimic_behaviour.sections[1].active = false
  mimic_behaviour.add_section().multiplier = -1

  -- update manager
  manager.get_or_create_control_behavior() --[[@as LuaAssemblingMachineControlBehavior]].circuit_condition = {
    comparator = "≠",
    constant = 0,
    first_signal = { name = "signal-anything", type = "virtual" },
  }

  -- initialize mimic and source
  source.get_module_inventory().clear()
  for index, item_stack in pairs(beacon.get_module_inventory().get_contents()) do
    source.get_module_inventory().insert(item_stack --[[@as ItemStackDefinition]])
    mimic_behaviour.sections[2].set_slot(index, {
      value = { type = "item", name = item_stack.name, quality = item_stack.quality },
      min = item_stack.count,
    })
  end

  -- add data
  beacon_data.mimic = mimic
  beacon_data.monitor = monitor
end

---@param beacon_data CustomBeaconData
local function valid(beacon_data)
  if not beacon_data then return false end
  if not beacon_data.beacon or not beacon_data.beacon.valid or
    not beacon_data.source or not beacon_data.source.valid or
    not beacon_data.manager or not beacon_data.manager.valid or
    beacon_data.monitor and not beacon_data.monitor.valid or
    beacon_data.mimic and not beacon_data.mimic.valid then
    log "Found invalid beacon data:"
    log(beacon_data.beacon)

    safe_destroy(beacon_data.beacon)
    safe_destroy(beacon_data.source)
    safe_destroy(beacon_data.manager)
    safe_destroy(beacon_data.monitor)
    safe_destroy(beacon_data.mimic)
    return false
  end
  return true
end

local function attempt_migration(force)
  local ninjas = 0
  log "Nonstandard Beacons: Checking for invalid data"
  for _, metatable in pairs {
    storage.custom_beacon_prototypes,
    custom_beacon_prototypes,
  } do
    for beacon_prototype in pairs(metatable) do
      if prototypes.entity[beacon_prototype] and prototypes.entity[beacon_prototype .. "-source"] then
        for _, surface in pairs(game.surfaces) do
          for _, source in pairs(surface.find_entities_filtered {
            name = beacon_prototype .. "-source",
          }) do
            if source.valid then
              local beacons = surface.find_entities_filtered {
                position = source.position,
                name = beacon_prototype,
              }
              -- no beacon or beacon with no storage reference
              if #beacons == 0 or #beacons == 1 and not storage.beacons[beacons[1].unit_number] then
                -- remove excess entities
                for _, entity_name in pairs {
                  "nsb-internal-monitor",
                  "nsb-internal-manager",
                  "nsb-internal-mimic",
                  beacon_prototype .. "-source", -- do last cause we use it to reference position
                } do
                  for _, entity in pairs(surface.find_entities_filtered {
                    position = source.position,
                    name = entity_name,
                  }) do
                    entity.destroy()
                    ninjas = ninjas + 1
                  end
                end
              elseif #beacons == 1 then
                -- make sure no extraneous entities exist
                for reference_name, entity_name in pairs {
                  source = beacon_prototype .. "-source",
                  monitor = "nsb-internal-monitor",
                  manager = "nsb-internal-manager",
                  mimic = "nsb-internal-mimic",
                } do
                  for _, entity in pairs(surface.find_entities_filtered {
                    position = source.position,
                    name = entity_name,
                  }) do
                    local reference = storage.beacons[ beacons[1].unit_number --[[@as uint]] ][reference_name] or {}
                    if entity.unit_number ~= reference.unit_number then
                      entity.destroy()
                      ninjas = ninjas + 1
                    end
                  end
                end
              end
            end
          end
        end
      end
    end
  end

  log("Removed " .. ninjas .. " ninjas")
  log "Nonstandard Beacons: attempting migrations"
  -- attempt to update migrated entities
  if force or not compare(custom_beacon_prototypes, storage.custom_beacon_prototypes) then
    log "Migrating beacons"

    local beacons_removed = 0

    local changes = {}
    for prototype, properties in pairs(custom_beacon_prototypes) do
      changes[prototype] = force or not compare(properties, storage.custom_beacon_prototypes[prototype])
    end

    -- migrate already stored beacons
    for index, beacon_data in pairs(storage.beacons or {}) do
      if not valid(beacon_data) then -- beacon removed, destroy entities
        beacons_removed = beacons_removed + 1
        log "Removing beacon:"
        log(beacon_data.beacon)
        storage.beacons[index] = nil
        storage.beacon_pointers[beacon_data.pointer] = nil
      elseif changes[beacon_data.beacon.name] then
        if not custom_beacon_prototypes[beacon_data.beacon.name] then
          log("Removing custom entities for: " .. beacon_data.beacon)

          -- no longer custom, revert to normal
          beacon_data.beacon.disabled_by_script = false
          beacon_data.beacon.custom_status = nil

          -- remove unneeded entities
          safe_destroy(beacon_data.source)
          safe_destroy(beacon_data.manager)
          safe_destroy(beacon_data.monitor)
          safe_destroy(beacon_data.mimic)

          -- clear storage index
          storage.beacons[index] = nil
          storage.beacon_pointers[beacon_data.pointer or ""] = nil
        else
          beacon_data.pointer = beacon_data.manager.unit_number --[[@as uint]]
          storage.beacon_pointers[beacon_data.pointer] = index
          if custom_beacon_prototypes[beacon_data.beacon.name].uses_module_effects and not beacon_data.monitor then
            log "Adding monitor for:"
            log(beacon_data.beacon)
            make_custom_variant(beacon_data)
          elseif not custom_beacon_prototypes[beacon_data.beacon.name].uses_module_effects and beacon_data.monitor then
            log "Removing monitor for:"
            log(beacon_data.beacon)
            -- reset manager settings and clear source modules
            beacon_data.source.get_module_inventory().clear()
            beacon_data.manager.get_or_create_control_behavior() --[[@as LuaAssemblingMachineControlBehavior]].circuit_condition = {
              comparator = beacon_data.source.status == defines.entity_status.working and "=" or "≠",
              constant = 0,
              first_signal = { name = "nsb-internal-item", type = "item" },
            }

            -- remove monitor and mimic
            safe_destroy(beacon_data.monitor)
            safe_destroy(beacon_data.mimic)
            storage.beacons[index].monitor = nil
            storage.beacons[index].mimic = nil
          end
        end
      end
    end
    log("Removed " .. beacons_removed .. " invalid beacons")
    log("Old data: " .. serpent.block(storage.custom_beacon_prototypes))
    log("New data: " .. serpent.block(custom_beacon_prototypes))
    log("Changes: " .. serpent.block(changes))

    -- migrate existing beacons
    for prototype, changed in pairs(changes) do
      if changed and not storage.custom_beacon_prototypes[prototype] then
        log("Nonstandard Beacons: attempting migrations for prototype: " .. prototype)
        -- was not previously custom, must be made custom
        for _, surface in pairs(game.surfaces) do
          log("Searching surface: " .. surface.name)
          for _, beacon in pairs(surface.find_entities_filtered {
            name = prototype,
            type = "beacon",
          }) do
            if not storage.beacons[beacon.unit_number] then
              log "Found unmodded beacon: "
              log(beacon)
              local source = beacon.surface.create_entity {
                name = beacon.name .. "-source",
                position = beacon.position,
                quality = beacon.quality,
                force = beacon.force,
              }

              local manager = beacon.surface.create_entity {
                name = "nsb-internal-manager",
                position = beacon.position,
                force = beacon.force,
              }

              -- connect source, manager, mimic, and (?) monitor
              manager.get_wire_connector(defines.wire_connector_id.circuit_green, true).connect_to(source.get_wire_connector(defines.wire_connector_id.circuit_green, true) --[[@as LuaWireConnector]], false, defines.wire_origin.script)

              -- set circuit settings
              local source_behaviour = source.get_or_create_control_behavior() --[[@as LuaAssemblingMachineControlBehavior]]
              local manager_behaviour = manager.get_or_create_control_behavior() --[[@as LuaAssemblingMachineControlBehavior]]

              source_behaviour.circuit_read_working = true
              source_behaviour.circuit_working_signal = { type = "item", name = "nsb-internal-item" }
              manager_behaviour.circuit_enable_disable = true
              manager_behaviour.circuit_condition = {
                comparator = "≠",
                constant = 0,
                first_signal = { name = "nsb-internal-item", type = "item" },
              }

              -- save data
              local beacon_data = {
                beacon = beacon,
                source = source --[[@as LuaEntity]],
                manager = manager --[[@as LuaEntity]],
                pointer = manager.unit_number, --[[@as uint]]
              }
              storage.beacons[ beacon.unit_number --[[@as uint]] ] = beacon_data
              storage.beacon_pointers[beacon_data.pointer] = beacon.unit_number
              if custom_beacon_prototypes[prototype].uses_module_effects then
                make_custom_variant(storage.beacons[ beacon.unit_number --[[@as uint]] ])
              end
            end
          end
        end
      end
    end
  end

  -- adjust moduled beacons, items may have been converted/migrated/removed
  for _, beacon_data in pairs(storage.beacons) do
    -- only apply to beacons that have not changed, otherwise they've already been properly updated
    if (custom_beacon_prototypes[beacon_data.beacon.name] or {}).uses_module_effects and (storage.custom_beacon_prototypes[beacon_data.beacon.name] or {}).uses_module_effects then
      -- reset logistic section and modules
      local mimic_behaviour = beacon_data.mimic.get_or_create_control_behavior() --[[@as LuaConstantCombinatorControlBehavior]]
      beacon_data.source.get_module_inventory().clear()
      mimic_behaviour.remove_section(2) -- just straight up delete the section, filters may be nonconsecutive
      -- update logistic section and modules
      mimic_behaviour.add_section().multiplier = -1
      for index, item_stack in pairs(beacon_data.beacon.get_module_inventory().get_contents()) do
        beacon_data.source.get_module_inventory().insert(item_stack --[[@as ItemStackDefinition]])
        mimic_behaviour.sections[2].set_slot(index, {
          value = { type = "item", name = item_stack.name, quality = item_stack.quality },
          min = item_stack.count,
        })
      end
    end
  end
  storage.custom_beacon_prototypes = custom_beacon_prototypes
end

commands.add_command("update_beacons", "Attempt to update custom beacons via scripted migration. Used for mod development or to fix critical issues. Include optional paramater \"force_update\" to update entities regardless of detected changes.", function(command)
  attempt_migration(command.parameter == "force_update")
end)

remote.add_interface("nonstandard-beacons", {
  force_migrations = function()
    attempt_migration(true)
  end,
  ["get-beacon-data"] = function(beacon_unit_number)
    return storage.beacons[beacon_unit_number]
  end,
})

script.on_configuration_changed(function(event)
  log "Nonstandard Beacons: configuration change detected"
  storage.beacons = storage.beacons or {}
  storage.beacon_pointers = storage.beacon_pointers or {}
  storage.previous_version = script.active_mods["zzz-nonstandard-beacons"]
  attempt_migration(storage.force_migrations)
  storage.force_migrations = nil
  for _, player in pairs(game.players) do
    local gui = player.gui.screen["nsb-entity-gui"]
    if gui then gui.destroy() end
  end
end)

---@param event EventData.RecipeCraftedEvent
script.on_event(assert(prototypes.recipe["nsb-internal-recipe"].on_crafted_event), function(event)
  local pointer = storage.beacon_pointers[ event.entity.unit_number --[[@as uint]] ]
  if not pointer then return end
  local beacon_data = storage.beacons[pointer]
  if not beacon_data then return end
  local beacon = beacon_data.beacon
  local manager = beacon_data.manager
  local source = beacon_data.source
  local mimic = beacon_data.mimic
  local monitor = beacon_data.monitor

  -- something got invalidated, do nothing
  if not valid(beacon_data) then return end

  if monitor then -- supports modules, do complex logic
    local mimic_sections = mimic.get_or_create_control_behavior() --[[@as LuaConstantCombinatorControlBehavior]].sections
    local beacon_state = manager.get_signal({ type = "item", name = "nsb-internal-item" }, defines.wire_connector_id.circuit_green)
    if beacon_state ~= 0 then -- 0 is stable, 1 is turning on, -1 is turning off
      local disabled = beacon_state == -1
      beacon.disabled_by_script = disabled
      beacon.custom_status = disabled and {
        diode = defines.entity_status_diode.red, -- add custom status to reflect source status
        label = { tooltip_fields[beacon.name].low_status or "unknown-status" },
      } or nil                                   -- clears if beacon is working as intended
      mimic_sections[1].active = not disabled    -- update the combinator with the current state
    end
    if beacon_state == 0 or beacon.get_module_inventory().get_contents() ~= source.get_module_inventory().get_contents() then
      source.get_module_inventory().clear()
      for i = 1, mimic_sections[2].filters_count do
        mimic_sections[2].clear_slot(i)
      end
      for index, item_stack in pairs(beacon.get_module_inventory().get_contents()) do
        source.get_module_inventory().insert(item_stack --[[@as ItemStackDefinition]])
        mimic_sections[2].set_slot(index, {
          value = { type = "item", name = item_stack.name, quality = item_stack.quality },
          min = item_stack.count,
        })
      end
    end
  else -- does not support modules, do basic logic
    local disabled = source.status ~= defines.entity_status.working
    beacon.disabled_by_script = disabled
    beacon.custom_status = disabled and {
      diode = defines.entity_status_diode.red, -- add custom status to reflect source status
      label = { tooltip_fields[beacon.name].low_status or "unknown-status" },
    } or nil                                   -- clears if beacon is working as intended
    manager.get_or_create_control_behavior() --[[@as LuaAssemblingMachineControlBehavior]].circuit_condition = {
      comparator = disabled and "≠" or "=",
      constant = 0,
      first_signal = { name = "nsb-internal-item", type = "item" },
    }
  end
end)

--- @param event EventData.on_built_entity|EventData.on_robot_built_entity|EventData.on_space_platform_built_entity|EventData.script_raised_built|EventData.script_raised_revive
local function on_created(event)
  local beacon = event.entity

  local source = beacon.surface.create_entity {
    name = beacon.name .. "-source",
    position = beacon.position,
    quality = beacon.quality,
    force = beacon.force,
  }

  local manager = beacon.surface.create_entity {
    name = "nsb-internal-manager",
    position = beacon.position,
    force = beacon.force,
  }

  -- connect source, manager, mimic, and (?) monitor
  manager.get_wire_connector(defines.wire_connector_id.circuit_green, true).connect_to(source.get_wire_connector(defines.wire_connector_id.circuit_green, true) --[[@as LuaWireConnector]], false, defines.wire_origin.script)

  -- set circuit settings
  local source_behaviour = source.get_or_create_control_behavior() --[[@as LuaAssemblingMachineControlBehavior]]
  local manager_behaviour = manager.get_or_create_control_behavior() --[[@as LuaAssemblingMachineControlBehavior]]

  source_behaviour.circuit_read_working = true
  source_behaviour.circuit_working_signal = { type = "item", name = "nsb-internal-item" }
  manager_behaviour.circuit_enable_disable = true
  manager_behaviour.circuit_condition = {
    comparator = "≠",
    constant = 0,
    first_signal = { name = "nsb-internal-item", type = "item" },
  }

  beacon.disabled_by_script = true
  beacon.custom_status = {
    diode = defines.entity_status_diode.red,
    label = { tooltip_fields[beacon.name].low_status or "unknown-status" },
  }

  -- save data and register event
  local beacon_data = {
    beacon = beacon,
    source = source --[[@as LuaEntity]],
    manager = manager --[[@as LuaEntity]],
    pointer = manager.unit_number, --[[@as uint]]
  }
  storage.beacons[ beacon.unit_number --[[@as uint]] ] = beacon_data
  storage.beacon_pointers[beacon_data.pointer] = beacon.unit_number

  if custom_beacon_prototypes[beacon.name].uses_module_effects then
    make_custom_variant(beacon_data)
  end
end

--- @param event EventData.on_player_mined_entity|EventData.on_robot_mined_entity|EventData.on_space_platform_mined_entity|EventData.script_raised_destroy|EventData.on_entity_died
local function on_destroyed(event)
  local beacon_data = storage.beacons[ event.entity.unit_number --[[@as uint]] ]

  if not beacon_data then error "error: nonstandard beacons could not find metadata for destroyed entity" end

  -- attempt to insert fuel into the event buffer, if possible
  if event.buffer and beacon_data.source.valid and beacon_data.source.get_fuel_inventory() then
    for _, item_stack in pairs(beacon_data.source.get_fuel_inventory().get_contents()) do
      event.buffer.insert {
        name = item_stack.name,
        quality = item_stack.quality,
        count = item_stack.count,
      }
    end
  end

  -- delete source entity
  safe_destroy(beacon_data.source)
  safe_destroy(beacon_data.manager)
  safe_destroy(beacon_data.monitor)
  safe_destroy(beacon_data.mimic)

  -- remove storage index
  storage.beacons[ event.entity.unit_number --[[@as uint]] ] = nil
end

-- don't register events if nothing is included
if #event_filter == 0 then return end

script.on_event(defines.events.on_built_entity, on_created, event_filter)
script.on_event(defines.events.on_robot_built_entity, on_created, event_filter)
script.on_event(defines.events.on_space_platform_built_entity, on_created, event_filter)
script.on_event(defines.events.script_raised_built, on_created, event_filter)
script.on_event(defines.events.script_raised_revive, on_created, event_filter)

script.on_event(defines.events.on_player_mined_entity, on_destroyed, event_filter)
script.on_event(defines.events.on_robot_mined_entity, on_destroyed, event_filter)
script.on_event(defines.events.on_space_platform_mined_entity, on_destroyed, event_filter)
script.on_event(defines.events.script_raised_destroy, on_destroyed, event_filter)
script.on_event(defines.events.on_entity_died, on_destroyed, event_filter)

-- disable the source if marked for deconstruction
---@param event EventData.on_marked_for_deconstruction
script.on_event(defines.events.on_marked_for_deconstruction, function(event)
  storage.beacons[ event.entity.unit_number --[[@as uint]] ].source.disabled_by_script = true
end, event_filter)

-- enable the source if cancelled deconstruction
---@param event EventData.on_cancelled_deconstruction
script.on_event(defines.events.on_cancelled_deconstruction, function(event)
  storage.beacons[ event.entity.unit_number --[[@as uint]] ].source.disabled_by_script = false
end, event_filter)

--- @param event EventData.on_player_deconstructed_area
script.on_event(defines.events.on_player_deconstructed_area, function(event)
  local player = game.get_player(event.player_index) ---@cast player LuaPlayer
  -- quit if alt-deconstructing, or if non-editor (cause editor is the reason this handler exists)
  if event.alt or player.controller_type ~= defines.controllers.editor then return end
  -- recreate deconstruction logic cause... reasons
  local count = event.surface.count_entities_filtered {
    area = event.area,
    quality = event.quality,
    type = "beacon",
    name = deconstruction_filter,
  }

  if count ~= 0 then
    local to_remove = {}
    for index, beacon_data in pairs(storage.beacons) do
      if not valid(beacon_data) then
        to_remove[index] = beacon_data.pointer
      end
    end
    for index, pointer in pairs(to_remove) do
      storage.beacons[index] = nil
      storage.beacon_pointers[pointer] = nil
    end
  end
end)

--- on upgrade/replacement, for quality/source changes
---@param event EventData.script_raised_teleported
script.on_event(defines.events.script_raised_teleported, function(event)
  if not storage.beacons[event.entity.unit_number] then return end
  for _, entity in pairs(storage.beacons[event.entity.unit_number]) do
    entity.teleport(event.entity.position)
  end
end, event_filter)

---@param event EventData.CustomInputEvent
script.on_event("nsb-beacon-rotate", function(event)
  local player = game.get_player(event.player_index) ---@cast player LuaPlayer
  local entity = player.selected
  if not entity then return end
  if not custom_beacon_prototypes[entity.name] then return end
  storage.beacons[ entity.unit_number --[[@as uint]] ].source.rotate()
end)

---@param event EventData.CustomInputEvent
script.on_event("nsb-beacon-rotate-reverse", function(event)
  local player = game.get_player(event.player_index) ---@cast player LuaPlayer
  local entity = player.selected
  if not entity then return end
  if not custom_beacon_prototypes[entity.name] then return end
  storage.beacons[ entity.unit_number --[[@as uint]] ].source.rotate { reverse = true }
end)

---@param event EventData.CustomInputEvent
script.on_event("nsb-insert-fuel", function(event)
  local player = game.get_player(event.player_index) ---@cast player LuaPlayer
  local entity = player.selected
  if not entity then return end
  if not custom_beacon_prototypes[entity.name] then return end
  local stack = player.cursor_stack
  if not stack or not stack.valid_for_read or not stack.prototype.fuel_value then return end
  local source = storage.beacons[ entity.unit_number --[[@as uint]] ].source
  local fuel_inventory = source.get_fuel_inventory()
  if not fuel_inventory or not fuel_inventory.can_insert(stack.name) then return end
  for i = 1, #fuel_inventory do
    if fuel_inventory[i].transfer_stack(stack, 1) then return end
  end
end)

local status_lookup = {
  [defines.entity_status.working] = { diode = "working", message = "working" },
  [defines.entity_status.normal] = { diode = "not_working", message = "normal" },
  [defines.entity_status.ghost] = { diode = "not_working", message = "ghost" },
  [defines.entity_status.broken] = { diode = "not_working", message = "broken" },
  [defines.entity_status.no_power] = { diode = "not_working", message = "no-power" },
  [defines.entity_status.low_power] = { diode = "not_working", message = "low-power" },
  [defines.entity_status.no_fuel] = { diode = "not_working", message = "no-fuel" },
  [defines.entity_status.frozen] = { diode = "not_working", message = "frozen" },
  [defines.entity_status.disabled_by_script] = { diode = "not_working", message = "disabled-by-script" },
  [defines.entity_status.marked_for_deconstruction] = { diode = "not_working", message = "marked-for-deconstruction" },
  [defines.entity_status.not_plugged_in_electric_network] = { diode = "not_working", message = "not-plugged-in-electric-network" },
  [defines.entity_status.no_input_fluid] = { diode = "not_working", message = "no-input-fluid" },
  [defines.entity_status.input_fluid_too_cold] = { diode = "not_working", message = "input-fluid-too-cold" },
  [defines.entity_status.input_fluid_too_hot] = { diode = "not_working", message = "input-fluid-too-hot" },
  [defines.entity_status.low_input_fluid] = { diode = "not_working", message = "low-input-fluid" },
  [defines.entity_status.full_burnt_result_output] = { diode = "not_working", message = "full-burnt-result-output" },
  [defines.entity_status.missing_required_fluid] = { diode = "not_working", message = "missing-required-fluid" },
  [defines.entity_status.waiting_for_source_items] = { diode = "not_working", message = "waiting-for-source-items" },
  [defines.entity_status.waiting_for_more_items] = { diode = "not_working", message = "waiting-for-more-items" },
  [defines.entity_status.waiting_for_upgrade] = { diode = "not_working", message = "waiting-for-upgrade" },
  [defines.entity_status.no_modules_to_transmit] = { diode = "not_working", message = "no-modules-to-transmit" },
  [defines.entity_status.recharging_after_power_outage] = { diode = "not_working", message = "recharging-after-power-outage" },
  [defines.entity_status.low_temperature] = { diode = "not_working", message = "low-temperature" },
  [defines.entity_status.disabled] = { diode = "not_working", message = "disabled" },
}

local tooltip_id = 1903

---@param player LuaPlayer
local function update_tooltips(player)
  local entity = player.selected
  if not entity or not custom_beacon_prototypes[entity.name] then return end
  local metadata = storage.beacons[ entity.unit_number --[[@as uint]] ]
  local source = metadata.source
  local tooltip_data = tooltip_fields[entity.name]
  local source_type = tooltip_data.source_type
  local energy_source = tooltip_data.energy_source
  local current_consumption = source.consumption_bonus == 0 and perel.calculate_power(tooltip_data.max_consumption[entity.quality.name]) or
    perel.calculate_power(tooltip_data.max_consumption[entity.quality.name] * (1 + source.consumption_bonus)) ..
    (source.consumption_bonus > 0 and " (+%d%%)" or source.consumption_bonus <= -0.80000001 and " (%d%% = limit)" or " (%d%%)"):format(source.consumption_bonus * 100) .. (tooltip_data.drain and " + " .. tooltip_data.drain or "")
  if current_consumption:len() > 17 then
    for _ = 38 - current_consumption:len(), 0, -1 do
      current_consumption = "  " .. current_consumption
    end
    current_consumption = "\n" .. current_consumption
  end
  for id = tooltip_id, tooltip_id + 7 do
    entity.clear_tooltip_field(id)
  end
  local status = status_lookup[entity.status ~= defines.entity_status.working and entity.status ~= defines.entity_status.disabled_by_script and entity.status or source.status]
  entity.custom_status = {
    diode = status.diode == "working" and defines.entity_status_diode.green or defines.entity_status_diode.red,
    label = { "entity-status." .. status.message },
  }
  entity.set_tooltip_field {
    id = tooltip_id,
    name = "",
    value = tooltip_data.header,
    order = 240,
  }
  entity.set_tooltip_field {
    id = tooltip_id + 1,
    name = { "description.max-energy-consumption" },
    value = current_consumption,
    order = 240,
  }
  if tooltip_data.drain then
    entity.set_tooltip_field {
      id = tooltip_id + 2,
      name = { "description.min-energy-consumption" },
      value = tooltip_data.drain,
      order = 240,
    }
  end
  if source_type == "burner" then
    local fuel_inventory = source.get_fuel_inventory()
    local contents = fuel_inventory and not fuel_inventory.is_empty() and fuel_inventory.get_contents()
    local fuel = contents and "[item=" .. contents[1].name .. "] x " .. tostring(contents[1].count)
    if fuel then
      entity.set_tooltip_field {
        id = tooltip_id + 2,
        name = { "gui.fuel" },
        value = fuel,
        order = 240,
      }
    end
  end
  if source.temperature then
    entity.set_tooltip_field {
      id = tooltip_id + 2,
      name = { "description.temperature" },
      value = {
        "",
        perel.parse_si(source.temperature),
        { "si-unit-degree-celsius" },
      },
      order = 240,
    }
    if tooltip_data.min_working_temperature then
      entity.set_tooltip_field {
        id = tooltip_id + 3,
        name = { "description.minimum-temperature" },
        value = tooltip_data.min_working_temperature,
        order = 240,
      }
    end
    if tooltip_data.max_buffer_temperature then
      entity.set_tooltip_field {
        id = tooltip_id + 4,
        name = { "description.maximum-temperature" },
        value = tooltip_data.max_buffer_temperature,
        order = 240,
      }
    end
  end
  if source_type == "fluid" then
    local fluid = source.get_fluid(energy_source.fluid_box.index)
    local fluid_prototype = fluid and prototypes.fluid[fluid.name] or energy_source.fluid_box.filter
    local fluid_name = fluid_prototype and fluid_prototype.localised_name or { "tooltip-category.fluid" }
    local amount = fluid and fluid.amount or 0
    entity.set_tooltip_field {
      id = tooltip_id + 2,
      name = { "description.fluid-consumption" },
      value = {
        "description.of",
        {
          "",
          perel.parse_si(perel.calculate_fluid_consumption(source)),
          { "per-second-suffix" },
        },
        {
          "",
          ("%d"):format(tooltip_data.max_fluid_per_second),
          { "per-second-suffix" },
        },
      },
      order = 240,
    }
    entity.set_tooltip_field {
      id = tooltip_id + 3,
      name = fluid_name,
      value = {
        "description.of",
        perel.parse_si(amount),
        perel.parse_si(source.get_fluid_capacity(energy_source.fluid_box.index)),
      },
      order = 240,
    }
    if energy_source.burns_fluid and fluid_prototype and fluid_prototype.fuel_value then
      entity.set_tooltip_field {
        id = tooltip_id + 4,
        name = { "description.fuel-value" },
        value = perel.calculate_power(fluid_prototype.fuel_value):sub(1, -2) .. "J",
        order = 240,
      }
    elseif not energy_source.burns_fluid and fluid_prototype then
      entity.set_tooltip_field {
        id = tooltip_id + 4,
        name = {
          "description.fluid-temperature",
          fluid_name,
        },
        value = {
          "",
          perel.parse_si(fluid and fluid.temperature or fluid_prototype.default_temperature),
          { "si-unit-degree-celsius" },
        },
        order = 240,
      }
    end
    if tooltip_data.maximum_effective_temperature then
      entity.set_tooltip_field {
        id = tooltip_id + 5,
        name = { "description.maximum-effective-temperature" },
        value = tooltip_data.maximum_effective_temperature,
        order = 240,
      }
    end
    if tooltip_data.minimum_input_temperature then
      entity.set_tooltip_field {
        id = tooltip_id + 6,
        name = { "description.minimum-input-temperature" },
        value = tooltip_data.minimum_input_temperature,
        order = 240,
      }
    end
    if tooltip_data.maximum_input_temperature then
      entity.set_tooltip_field {
        id = tooltip_id + 7,
        name = { "description.maximum-input-temperature" },
        value = tooltip_data.maximum_input_temperature,
        order = 240,
      }
    end
  end
end

---@param event EventData.on_gui_click
handlers.close = function(event)
  local player = game.get_player(event.player_index) ---@cast player -?
  if not player.gui.screen["nsb-entity-gui"] then return end
  player.gui.screen["nsb-entity-gui"].destroy()
  player.play_sound {
    path = helpers.is_valid_sound_path("entity-close/" .. storage.watched_beacons[player.index].prototype.name) and "entity-close/" .. storage.watched_beacons[player.index].prototype.name or "utility/machine_gui_close",
  }
  storage.watched_beacons[player.index] = nil
end

---@param event EventData.on_gui_inventory_action
handlers.player_inventory_action = function(event)
  if event.action ~= defines.inventory_actions.stack_split
    and event.action ~= defines.inventory_actions.stack_transfer
    and event.action ~= defines.inventory_actions.inventory_split
    and event.action ~= defines.inventory_actions.inventory_transfer then
    return
  end
  local player = game.get_player(event.player_index) ---@cast player -?
  local inventory = event.element.inventory ---@cast inventory -?
  local beacon = storage.watched_beacons[player.index]
  if not beacon then return end
  local metadata = storage.beacons[ beacon.unit_number --[[@as uint]] ]
  local source = metadata.source
  local module_inventory = beacon.get_module_inventory()
  local fuel_inventory = source.get_fuel_inventory()
  local stack = inventory[event.slot] ---@cast stack LuaItemStack?
  if stack and stack.valid_for_read then
    local name = stack.name
    if module_inventory then
      player.stack_transfers {
        source_inventory = inventory,
        index = event.slot,
        target = module_inventory,
        transfer_type = event.action,
      }
    end
    local _, slot = inventory.find_item_stack(name)
    if slot and fuel_inventory then
      player.stack_transfers {
        source_inventory = inventory,
        index = slot,
        target = fuel_inventory,
        transfer_type = event.action,
      }
    end
  else
    if module_inventory then
      player.stack_transfers {
        source_inventory = inventory,
        index = event.slot,
        target = module_inventory,
        transfer_type = event.action,
      }
    end
    if fuel_inventory then
      player.stack_transfers {
        source_inventory = inventory,
        index = event.slot,
        target = fuel_inventory,
        transfer_type = event.action,
      }
    end
  end
end

---@param event EventData.on_gui_inventory_action
handlers.entity_inventory_action = function(event)
  if event.action ~= defines.inventory_actions.stack_split
    and event.action ~= defines.inventory_actions.stack_transfer
    and event.action ~= defines.inventory_actions.inventory_split
    and event.action ~= defines.inventory_actions.inventory_transfer then
    return
  end
  local player = game.get_player(event.player_index) ---@cast player -?
  local inventory = event.element.inventory ---@cast inventory -?
  local player_inventory = player.get_main_inventory()
  if not player_inventory then return end
  player.stack_transfers {
    source_inventory = inventory,
    index = event.slot,
    target = player_inventory,
    transfer_type = event.action,
  }
end

glib.register_handlers(handlers)

---@param player LuaPlayer?
local function create_gui(player)
  if not player or not player.valid then return end
  if player.controller_type ~= defines.controllers.character and player.controller_type ~= defines.controllers.editor then return end
  local entity = player.opened
  if not entity or player.opened_gui_type ~= defines.gui_type.entity then return end
  ---@cast entity LuaEntity
  if not custom_beacon_prototypes[entity.name] then return end
  storage.watched_beacons[player.index] = entity
  local metadata = storage.beacons[ entity.unit_number --[[@as uint]] ]
  local source = metadata.source
  local source_type = tooltip_fields[entity.name].source_type

  player.opened = glib.add(player.gui.screen, {
    args = { type = "frame", name = "nsb-entity-gui", style = "inset_frame_container_frame", direction = "vertical" },
    elem_mods = { auto_center = true },
    _closed = handlers.close,
    {
      args = { type = "flow" },
      style_mods = { horizontal_spacing = 8 },
      drag_target = "nsb-entity-gui",
      {
        args = { type = "label", caption = entity.prototype.localised_name, style = "frame_title" },
        style_mods = { top_margin = -3, bottom_margin = 3 },
        drag_target = "nsb-entity-gui",
      },
      {
        args = { type = "empty-widget", style = "draggable_space_header" },
        style_mods = { right_margin = 4, horizontally_stretchable = true, height = 24 },
        drag_target = "nsb-entity-gui",
      },
      {
        args = { type = "sprite-button", style = "close_button", sprite = "utility/close" },
        _click = handlers.close,
      },
    },
    {
      args = { type = "flow", name = "main", direction = "horizontal" },
      style_mods = { horizontal_spacing = 12, top_margin = -12 },
      {
        args = { type = "frame", name = "player_view", style = "entity_frame", direction = "vertical" },
        style_mods = { minimal_width = 424 },
        {
          args = { type = "label", caption = { player.controller_type == defines.controllers.character and "gui.character" or "gui-map-editor.editor-inventory" } },
        },
        {
          args = { type = "inventory", style = "inventory_frame" },
          elem_mods = { inventory = player.get_main_inventory() },
          _inventory_action = handlers.player_inventory_action,
        },
        {
          args = { type = "empty-widget", style = "entity_frame_filler" },
        },
      },
      {
        args = { type = "frame", name = "entity_view", style = "entity_frame", direction = "vertical" },
        style_mods = { minimal_width = 424 },
        {
          args = { type = "flow", name = "status", direction = "horizontal", style = "horizontal_flow" },
          style_mods = { vertical_align = "center" },
          {
            args = { type = "sprite", name = "diode", style = "status_image" },
          },
          {
            args = { type = "label", name = "message" },
          },
        },
        {
          args = { type = "frame", style = "deep_frame_in_shallow_frame" },
          {
            args = { type = "entity-preview", style = "wide_entity_button" },
            elem_mods = { entity = entity },
          },
        },
        {
          args = { type = "inventory", empty_slot_info = { sprite = "utility/empty_module_slot", caption = { "gui.module" } } },
          elem_mods = { inventory = entity.get_module_inventory() },
          _inventory_action = handlers.entity_inventory_action,
        },
        source_type == "burner" and {
          args = { type = "flow", name = "source", style = "player_input_horizontal_flow" },
          {
            args = { type = "inventory" },
            elem_mods = { inventory = source.get_fuel_inventory(), empty_slot_info = { sprite = "empty_fuel_slot", caption = { "gui.fuel" } } },
            style_mods = { horizontally_stretchable = false },
            _inventory_action = handlers.entity_inventory_action,
          },
          {
            args = { type = "progressbar", name = "progress", style = "burning_progressbar" },
            style_mods = { horizontally_stretchable = true },
          },
          {
            args = { type = "inventory" },
            elem_mods = { inventory = source.get_burnt_result_inventory() },
            style_mods = { horizontally_stretchable = false },
            _inventory_action = handlers.entity_inventory_action,
          },
        } or source_type == "fluid" and {
          args = { type = "flow", name = "source", direction = "vertical" },
          {
            args = { type = "label", name = "primary" },
          },
          {
            args = { type = "flow", name = "fluid", style = "packed_horizontal_flow" },
            style_mods = { vertical_align = "center" },
            {
              args = { type = "sprite-button", name = "icon", style = "transparent_slot" },
              style_mods = { natural_width = 32, natural_height = 32, width = 32, height = 32 },
            },
            {
              args = { type = "progressbar", name = "progress", style = "burning_progressbar" },
              style_mods = { horizontally_stretchable = true },
            },
          },
          {
            args = { type = "label", name = "consumption" },
          },
        } or source_type == "heat" and {
          args = { type = "progressbar", name = "source", style = "heat_progressbar" },
          style_mods = { horizontally_stretchable = true },
        } or {
          args = { type = "empty-widget" },
        },
        {
          args = { type = "empty-widget", style = "entity_frame_filler" },
        },
      },
    },
  })
end

---@param player LuaPlayer
local function update_gui(player)
  if not player or not player.valid then return end
  if player.controller_type ~= defines.controllers.character and player.controller_type ~= defines.controllers.editor or player.opened_gui_type ~= defines.gui_type.custom then return end
  local gui = player.opened ---@cast gui LuaGuiElement
  if gui.name ~= "nsb-entity-gui" then return end
  local entity = storage.watched_beacons[player.index]
  if not entity or not custom_beacon_prototypes[entity.name] then return end
  ---@diagnostic disable-next-line: missing-fields
  if not player.can_reach_entity(entity) then handlers.close { player_index = player.index } --[[@as EventData.on_gui_click]] end
  local metadata = storage.beacons[ entity.unit_number --[[@as uint]] ]
  local source = metadata.source
  local status = status_lookup[entity.status ~= defines.entity_status.working and source.status == defines.entity_status.working and entity.status or source.status]
  local tooltip_data = tooltip_fields[entity.name]
  local source_type = tooltip_data.source_type
  local energy_source = tooltip_data.energy_source
  local fluid = source_type == "fluid" and source.get_fluid(energy_source.fluid_box.index)
  local fluid_prototype = fluid and prototypes.fluid[fluid.name] or source_type == "fluid" and energy_source.fluid_box.filter

  local view = gui.main.entity_view

  -- update status
  view.status.diode.sprite = "utility/status_" .. status.diode
  view.status.message.caption = { "entity-status." .. status.message }
  local source_view = view.source
  if not source_view then return end
  if source_type == "heat" then
    source_view.value = (source.temperature - energy_source.heat_buffer_prototype.default_temperature) / energy_source.max_temperature
    source_view.caption = {
      "",
      { "description.temperature" },
      ": ",
      perel.parse_si(source.temperature --[[@as number]], 2),
      { "si-unit-degree-celsius" },
    }
  elseif source_type == "fluid" then
    source_view.primary.caption = fluid and not energy_source.burns_fluid and (fluid.temperature or fluid_prototype.default_temperature) and {
      "",
      { "description.temperature" },
      ": ",
      perel.parse_si(fluid.temperature or fluid_prototype.default_temperature --[[@as number]], 2),
      { "si-unit-degree-celsius" },
    } or fluid_prototype and fluid_prototype.fuel_value > 0 and {
      "",
      { "description.fuel-value" },
      ": ",
      perel.calculate_power(fluid_prototype.fuel_value):sub(1, -2) .. "J",
    } or ""
    if fluid_prototype then
      source_view.fluid.icon.sprite = "fluid." .. fluid_prototype.name
      source_view.fluid.icon.number = fluid and fluid.amount or nil
      source_view.fluid.icon.opacity = fluid and 1 or 0.5
    else
      source_view.fluid.icon.sprite = nil
      source_view.fluid.icon.number = nil
      source_view.fluid.icon.opacity = nil
    end
    source_view.fluid.progress.value = (fluid and fluid.amount or 0) / energy_source.fluid_box.get_volume(entity.quality)
    source_view.fluid.progress.style.color = fluid_prototype and fluid_prototype.base_color or nil
    source_view.consumption.caption = {
      "",
      { "description.fluid-consumption" },
      ": ",
      {
        "description.of",
        {
          "",
          perel.parse_si(perel.calculate_fluid_consumption(source)),
          { "per-second-suffix" },
        },
        {
          "",
          ("%d"):format(tooltip_data.max_fluid_per_second),
          { "per-second-suffix" },
        },
      },
    }
  elseif source_type == "burner" then
    source_view.progress.value = source.burner.remaining_burning_fuel and source.burner.currently_burning and (source.burner.remaining_burning_fuel / source.burner.currently_burning.name.fuel_value) or 0
  end
end

---@param event EventData.on_gui_opened
script.on_event(defines.events.on_gui_opened, function(event)
  local player = game.get_player(event.player_index) ---@cast player -?
  local entity = event.entity
  if not entity or not custom_beacon_prototypes[entity.name] then return end
  create_gui(player)
  update_gui(player)
end)

script.on_event(defines.events.on_player_controller_changed, handlers.close)

-- showing custom tooltip data via custom_status
script.on_event(defines.events.on_tick, function(event)
  for _, player in pairs(game.players) do
    update_tooltips(player)
    update_gui(player)
  end
end)
