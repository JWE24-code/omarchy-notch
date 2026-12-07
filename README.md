# Notch Bar

A full-bar replacement for the Omarchy shell, styled after Android's quick
settings, with pixel matrices instead of percentages.

![Desktop with the notch pill](screenshots/desktop-notch.png)

![Desktop with the quick-settings menu open](screenshots/desktop-menu.png)

- **Hidden** by default: windows get the whole screen. Touch the top-center
  edge and the pill slides down.
- **Pill**: time and a battery pixel matrix (accent while charging, warning
  colour at ≤15%).
- **Shade** (hover the pill 1 s, or click it): clock and date, battery,
  brightness and volume matrix sliders (drag or scroll), a row of
  quick-settings icons, and
  workspaces with CPU/RAM matrices.

## Quick-settings icons

![The quick-settings menu up close](screenshots/shade-closeup.png)

A row of round icons (accent-filled when on). Tap to toggle; press-and-hold
or right-click to slide its detail down (a dot under the icon marks one).
Hovering an icon shows its name and state underneath.

| Icon | Tap | Detail |
|---|---|---|
| Internet | Wi-Fi on/off | networks (known first), signal matrix, connect/disconnect, password prompt |
| Bluetooth | radio on/off (`omarchy-bluetooth-power`) | connected/paired/nearby devices, battery matrix, connect/pair |
| Sound | mute | output picker, microphone slider, per-app sliders |
| Power mode | opens detail | battery facts, segmented profile picker (`omarchy-powerprofiles-set`) |
| Display | opens detail | monitors on/off, brightness for other monitors, scale presets, text size |
| Night light, Do not disturb, Stay awake | Omarchy's own services | — |
| Keyboard light | on/off (`brightnessctl`) | — |

Tap the clock for a month calendar with ISO weeks, and the battery for power.

## Your other bar widgets

Below the quick-settings icons, the shade has a plugin row with every other
widget from your bar layout in `~/.config/omarchy/shell.json`: Tailscale,
the tray, weather, Dropbox, and any third-party widget. They work as they do
on the normal bar, and a widget's popup card opens just below the notch.

- **Add one:** `omarchy bar put <widget-id>` (or add it to `bar.layout`).
- **Remove one:** take it off the layout, or keep it on the layout and hide it
  from the notch only:

  ```json
  "bar": { "notch": { "hidden": ["omarchy.weather"] } }
  ```

- Widgets the notch already draws itself (clock, network, Bluetooth, audio,
  display, power, workspaces) are left out, and an indicators widget shows only
  the indicators the notch has no tile for (screen recording, reminders, ...).
- Panel hotkeys such as `omarchy-shell shell toggle omarchy.tailscale` work too.

## Install

    omarchy plugin add https://github.com/JWE24-code/omarchy-notch.git --enable

Update later with `omarchy plugin update io.github.jwe24-code.notch-bar`.

## Remove

    omarchy plugin remove io.github.jwe24-code.notch-bar

Removing it puts your normal Omarchy bar back; your bar layout in
`~/.config/omarchy/shell.json` is never touched. If you added the Super-tap
binding below, delete it from `~/.config/hypr/bindings.lua` too.

## Dependencies

Nothing extra on a standard Omarchy install. It uses `nmcli`
(NetworkManager), `brightnessctl`, `hyprctl` and Omarchy's own `omarchy-*`
commands (battery, Bluetooth, audio, power profiles, monitors).

## Use

    omarchy plugin enable io.github.jwe24-code.notch-bar     # use the notch as the bar
    omarchy plugin disable io.github.jwe24-code.notch-bar    # back to the normal bar (layout untouched)
    omarchy-shell io.github.jwe24-code.notch-bar toggle      # pin the shade open/closed
    omarchy-shell io.github.jwe24-code.notch-bar section network   # open on a section (clock, power, audio, network, bluetooth, display)

Changes to the active bar's code need `omarchy restart shell`.

### Tap Super to show the notch (optional)

Add this to `~/.config/hypr/bindings.lua`. A lone tap of the left Super key
shows the pill for 3 s (hovering keeps it open); tap again to hide it. Super
shortcuts such as Super+Enter don't trigger it, because Hyprland skips a
release bind when another key was pressed during the hold.

```lua
for _, keys in ipairs({ "Super_L", "SUPER + Super_L" }) do
  o.bind(keys, "Show notch bar", "omarchy-shell -q io.github.jwe24-code.notch-bar tap", { release = true, non_consuming = true })
end
```

Other IPC calls: `peek` / `unpeek` (show / hide the pill), `open` / `close`
(pin the shade).

## Files

- `NotchBar.qml`: host contract, shared state/services, Bluetooth discovery, IPC
- `NotchWindow.qml`: the notch: autohide, pill, shade, tiles, drawer
- `PixelMatrix.qml`: the device-pixel-snapped dot matrix (also a slider)
- `ui/`: IconTile, Tile, ToggleSwitch, MatrixSlider, ListRow, Segmented, PlainLabel
- `sections/`: Clock, Power, Audio, Network, Bluetooth, Display drawers
- `NotchModel.js`: pure helpers; `node tests/run.js` tests them
- `i18n/`: en, nl

## License

MIT
