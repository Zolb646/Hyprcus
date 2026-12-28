# Theme package v1

Create a directory such as `community/ember` containing `theme.json`. IDs match `[a-z][a-z0-9-]{0,47}`. Use a unique ID. A minimal example:

```json
{
  "version": 1,
  "name": "Ember",
  "description": "Low light, left rail and a bookend dock",
  "author": "Example",
  "edge": "left",
  "dock": "right",
  "pins": ["apps", "terminal", "files"],
  "quick": ["volume", "media", "brightness", "appearance"],
  "modules": [["apps", "workspaces"], ["media"], ["clock", "settings"]],
  "palette": ["#171411", "#332925", "#f9efd1", "#ffb46d", "#ec8070"],
  "components": {"waybar": {"enabled": false}}
}
```

Run `hytheme discover community` then `hytheme import community/ember` and `hytheme validate ember`. Import resolves inheritance against local presets, copies assets and freezes the result. A child replaces whole fields including lists and component maps. Parent depth is limited to 12 and cycles fail. Export produces a portable directory. There is no hosted registry or automatic code download.

## Fields

See [the schema and defaults](../src/schema.json) for exact ranges. Unknown fields are rejected.

- Metadata includes name, description, author and integer version 1. Asset fields wallpaper and screenshot accept plain relative filenames with lowercase png, jpg, jpeg or webp extension, at most 24 MiB and at most 32 million pixels each. No asset symlinks, nested paths or commands. The manifest must be smaller than 128 KiB. Strip private metadata before sharing.
- Palette order is background, elevated surface, text, accent, gradient end. Use five #RRGGBB strings. Components maps an adapter ID to enabled and/or a replacement palette. Font, icons and cursor use locally installed family names.
- Windows use active, inactive, rounding, border, angle, gap, outer, blur, shadow and layout (master or dwindle). Speed controls animation duration in compositor units, zero disables motion. Curve is a four-number cubic Bézier. Motion accepts slide, slidevert, fade and slidefade.
- Shell geometry uses edge, height, margin, radius and alpha. Modules contains three ordered groups for start, center and end. Available unique items are apps, workspaces, title, clock, island, sound, light, battery, settings, monitor, media and alerts. Include a way to open settings. The island opens the player. Workspace_count is spelled `workspace_count` and ranges from 1 to 10. Indicator selects numbers, dots or lines.
- Dock accepts off, left, right or bottom. Dock_mode accepts hide (slides out when the pointer touches the edge), float (always shown, over windows) or reserve (always shown, windows keep clear of it). Dock_size is the icon size from 28 to 64 pixels. Dock_zoom is how large the icon under the pointer grows, from 100 (no growth) to 200 percent. Dock_dots marks open apps and dock_bounce moves an icon while its app starts; both take on or off. Pins orders apps, terminal, files, media, settings and appearance. Apps a person keeps in the dock and the order they drag icons into are theirs, not the theme's. Quick orders volume, brightness, media, appearance, next and apps. Desktop selects clock, stats, media or none. Launcher uses list or grid. Panel and lock choose left, center or right. Notification uses a corner, osd an upper or lower edge. Hover uses fill or outline. Transition uses fade or slide. Pattern selects any built-in wallpaper design.
- To customize at the command line use repeated `--set KEY=JSON` flags. Plain text is accepted for string fields. For example `hytheme edit retro --set 'pins=["files","apps"]' --set edge=bottom --save-as pocket`. Save under a new ID to keep the old preset.

## Island and wallpaper settings

| Key | Accepted values | Default |
| --- | --- | --- |
| shell | classic, notch | classic |
| island | top, left, right, bottom, off | top |
| island_size | 75–125 (integer percent) | 100 |
| island_motion | spring, smooth, off | spring |
| island_content | all, media, levels | all |
| color_mode | original, automatic, custom | original |
| reveal | sketch, circle | sketch |

With reveal set to sketch, a new wallpaper is drawn over the old one: its outlines first, then its colors spreading out from them. Pictures without clear outlines, and speed 0, do without the drawing. Circle opens the new wallpaper from the middle.

These fields are optional for v1 packages. The native shell owns one island per session. Keep this surface separate from a theme's persistent bar and avoid adding a second media button. The idle state is hidden. With shell set to notch, the notch replaces the bar, popups and island, so margin, height, modules, quick, indicator and the island fields have no effect. Edge still chooses the side of the screen the notch grows from: top, bottom, left or right. Themes without edge use the top.

The notch reads four more optional fields:

| Field | Values | Default |
| --- | --- | --- |
| surface | glass, clear, black | glass |
| island_open | click, hover | click |
| island_clock | time, date | time |
| island_announce | on, off | off |
| tabs | ordered list of controls, media, today, apps, themes, walls, notifications | all of them |

Glass and clear show the blurred wallpaper through the island. With blur at 0 the island stays black. On the left and right edges the whole edge becomes one rail with the pages in its middle.
