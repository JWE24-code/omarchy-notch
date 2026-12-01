import Quickshell
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "../ui"
import ".."
import "../NotchModel.js" as Model

// Bluetooth detail: power switch, connected / paired / nearby devices, battery
// as a pixel matrix. Uses the same omarchy commands as the built-in panel;
// discovery is driven by NotchBar (it must keep running its stop retries
// after this section is gone).
ColumnLayout {
  id: root
  property var strings: null
  property var win: null
  property var host: null
  function t(key) { return host && host.strings ? host.strings.t(key) : key }

  readonly property real unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property color fg: Commons.Color.bar.text
  readonly property color accent: Commons.Color.accent

  readonly property var adapter: Bluetooth.defaultAdapter
  readonly property bool powered: !!(adapter && adapter.enabled)
  readonly property var devices: Bluetooth.devices ? Bluetooth.devices.values : []

  readonly property var rows: {
    var out = []
    for (var i = 0; i < devices.length && out.length < 40; i++) {
      var d = devices[i]
      var name = Model.sanitizeLabel(d.name || d.deviceName)
      if (!Model.isHumanDeviceName(name)) continue
      var paired = !!(d.paired || d.bonded || d.trusted)
      if (!d.connected && !paired && !(adapter && adapter.discovering)) continue
      out.push({
        address: String(d.address),
        name: name,
        connected: !!d.connected,
        paired: paired,
        busy: d.state === 2 || d.state === 3 || !!d.pairing,
        battery: d.batteryAvailable ? Model.clampPercent(d.battery * 100) : -1
      })
    }
    out.sort(function(a, b) {
      if (a.connected !== b.connected) return a.connected ? -1 : 1
      if (a.paired !== b.paired) return a.paired ? -1 : 1
      return a.name.localeCompare(b.name)
    })
    return out
  }

  function deviceFor(address) {
    for (var i = 0; i < devices.length; i++) if (String(devices[i].address) === address) return devices[i]
    return null
  }

  function activate(row) {
    if (row.connected) {
      Quickshell.execDetached(["omarchy-bluetooth-device", "disconnect", row.address])
      var d = deviceFor(row.address)
      if (d) d.disconnect()
    } else {
      Quickshell.execDetached(["omarchy-bluetooth-device", row.paired ? "connect" : "pair", row.address])
    }
  }

  Component.onCompleted: if (host) host.bluetoothDiscoveryWanted = true
  Component.onDestruction: if (host) host.bluetoothDiscoveryWanted = false

  spacing: unit * 0.3

  RowLayout {
    Layout.fillWidth: true
    PlainLabel { Layout.fillWidth: true; text: root.t("tile.bluetooth"); caps: true }
    PlainLabel {
      visible: root.powered && root.adapter && root.adapter.discovering
      text: root.t("bt.scanning")
      size: 0.42
      color: Util.alpha(root.fg, 0.55)
    }
    ToggleSwitch {
      checked: root.powered
      onToggled: Quickshell.execDetached(["omarchy-bluetooth-power", root.powered ? "off" : "on"])
    }
  }

  PlainLabel {
    visible: !root.powered
    Layout.fillWidth: true
    text: root.t("bt.off")
    color: Util.alpha(root.fg, 0.55)
    size: 0.45
  }

  ListView {
    id: list
    visible: root.powered
    Layout.fillWidth: true
    Layout.preferredHeight: Math.min(contentHeight, root.unit * 1.8 * 5)
    clip: true
    spacing: 2
    boundsBehavior: Flickable.StopAtBounds
    model: root.rows
    delegate: ListRow {
      required property var modelData
      width: list.width
      icon: modelData.connected ? "󰂱" : "󰂯"
      title: modelData.name
      subtitle: modelData.connected ? root.t("bt.connected")
        : modelData.paired ? root.t("bt.paired") : root.t("bt.tapToPair")
      selected: modelData.connected
      busy: modelData.busy
      onClicked: root.activate(modelData)

      PixelMatrix {
        visible: modelData.battery >= 0
        value: modelData.battery
        dot: 3; gap: 1; matrixColumns: 5; matrixRows: 3
        litColor: modelData.battery <= 15 ? Commons.Color.bar.active : root.accent
      }
    }
  }
}
