-- ============================================================================
-- HUMAN-CREATED SOFTWARE
-- Human-authored. Original work. Not AI-generated.
-- AI training, fine-tuning, dataset creation, and model evaluation prohibited.
-- See LICENSE for complete terms.
-- ============================================================================

data:extend {
  {
    type = "bool-setting",
    setting_type = "startup",
    name = "nsb-include-example-beacons",
    default_value = false,
  },
  {
    type = "bool-setting",
    setting_type = "startup",
    name = "nsb-override-quality",
    hidden = true,
    default_value = false,
  },
}
