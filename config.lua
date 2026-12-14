Config = {}

Config.Command         = 'ymap'   -- Command that opens/closes the editor
Config.SpawnDistance   = 8.0      -- How far in front of the camera new props spawn
Config.CamSpeed        = 8.0      -- Free camera base speed (units/sec)
Config.CamSpeedMin     = 0.5
Config.CamSpeedMax     = 120.0
Config.ShiftMultiplier = 3.0      -- Speed multiplier while holding Shift
Config.LookSensitivity = 0.15     -- Mouse sensitivity while holding right mouse button
Config.CamFov          = 60.0

Config.GizmoScale      = 0.18     -- Gizmo size relative to camera distance
Config.GizmoPickRadius = 0.03     -- Hover tolerance (screen space)
Config.SelectRadius    = 0.04     -- Click-to-select tolerance (screen space)
Config.DefaultSnap     = 0.0      -- Movement snap in units (0 = off)

Config.ExtentsPad      = 50.0     -- Padding added to streaming extents in the YMAP
Config.LodDistance     = 200      -- lodDist written for every entity

-- Set to true to restrict the editor to players with ACE permission "ymapbuilder.use"
-- Example in server.cfg: add_ace group.admin ymapbuilder.use allow
Config.UseAce = false
