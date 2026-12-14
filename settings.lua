data:extend({
    {
        type = "int-setting",
        name = "natural-air-scrubber-radius",
        setting_type = "runtime-global",
        default_value = 6,
        minimum_value = 2,
        maximum_value = 12,
        order = "a"
    },
    {
        type = "bool-setting",
        name = "natural-air-scrubber-debug",
        setting_type = "runtime-global",
        default_value = false,
        order = "b"
    },
    {
        type = "int-setting",
        name = "natural-air-scrubber-resync-seconds",
        setting_type = "runtime-global",
        default_value = 60,
        minimum_value = 0,
        maximum_value = 600,
        order = "c"
    }
})
