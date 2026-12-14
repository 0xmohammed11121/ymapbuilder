# ymapbuilder

An in-game YMAP editor for **RedM** with a full NUI panel and a 3D axis gizmo.
Spawn props, move them with colored arrows, group them into YMaps, and export each YMap to a `.ymap.xml` file.

## Installation

1. Copy the `ymapbuilder` folder into your server's `resources` directory.
2. Add `ensure ymapbuilder` to `server.cfg`.
3. Restart the server, join, and type `/ymap`.

## Workflow

1. **Spawn Prop** - type a model name (e.g. `p_chair01x`) and press *Spawn*. It appears in front of the free camera and becomes selected.
2. **Create YMap** - type a name and press *Create YMap*. It becomes the active YMap (change it with the dropdown).
3. **Add Prop to YMap** - press *Add selected prop to active YMap* to assign the selected prop.
4. Move the prop with the gizmo (or type exact X / Y / Z / Heading in the Transform box).
5. **Export** - press *Export active YMap*. The file is saved to `ymapbuilder/<name>.ymap.xml`.

## Gizmo

| Arrow | Axis | Moves the prop |
|---|---|---|
| Red | X | right / left |
| Blue | Y | forward / back |
| Green | Z | up / down |

Hover an arrow (it turns yellow), hold the left mouse button and drag.
Set **Snap** in the Transform box to move in fixed steps (0 = off).
Left-click near any prop's center to select it.

## Controls

| Input | Action |
|---|---|
| Right mouse (hold) + move | Look around |
| W A S D | Move camera |
| Q / E | Camera down / up |
| Shift | Fast camera |
| Mouse wheel | Camera speed |
| Left mouse drag on arrow | Move prop on that axis |
| Esc | Close editor (props stay in the world) |

## Config

See `config.lua` for command name, camera speed, gizmo size, snap default, YMAP extents and optional ACE permission.

```
add_ace group.admin ymapbuilder.use allow
```

## Notes and limitations

- The export is an **XML representation of a YMAP**. RedM streams a compiled binary `.ymap` from a `stream` folder, so convert the XML with a tool that supports RDR2.
- Rotation is heading-only (Z axis).
- Props live only while the resource runs. Export before restarting. Save/load of projects is not implemented yet.
- If rotation looks mirrored after conversion, negate `qz` in `server.lua`.
