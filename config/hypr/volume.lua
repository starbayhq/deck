-- Add only after checking that both shortcuts are free.
-- Volume should still work while a launcher has its own keyboard submap.
o.bind("SUPER + CTRL + UP", "Volume up", { audio = "raise" }, { repeating = true, submap_universal = true })
o.bind("SUPER + CTRL + DOWN", "Volume down", { audio = "lower" }, { repeating = true, submap_universal = true })
