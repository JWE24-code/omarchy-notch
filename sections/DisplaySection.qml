import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "../ui"
import ".."
import "../NotchModel.js" as Model

// Display detail: every monitor (tap to target it, switch to turn it on/off),
// brightness for a non-local target, scale presets, and desktop text size.
// Same commands as Omarchy's monitor panel.
ColumnLayout {
  id: root
  property var host: null
  property var win: null
  property var strings: null
  function t(key) { return host && host.strings ? host.strings.t(key) : key }

  readonly property real unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property color fg: Commons.Color.bar.text
  readonly property color accent: Commons.Color.accent

  property var monitors: []
  property string target: win && win.screen ? win.screen.name : ""
  readonly property var targetMonitor: {
    for (var i = 0; i < monitors.length; i++) if (monitors[i].name === target) return monitors[i]
    return null
  }
  readonly property int enabledCount: monitors.filter(function(m) { return m.enabled }).length
  readonly property bool targetIsHere: !!win && !!win.screen && target === win.screen.name

  Process {
    id: probe
    command: ["hyprctl", "monitors", "all", "-j"]
    stdout: StdioCollector { onStreamFinished: root.monitors = Model.parseMonitors(this.text) }
  }
  Timer {
    interval: 5000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: if (!probe.running) probe.running = true
  }
  Timer { id: reprobe; interval: 900; onTriggered: if (!probe.running) probe.running = true }

  Process { id: action; onExited: reprobe.restart() }
  function run(cmd) {
    if (action.running) return
    action.command = cmd
    action.running = true
  }

  function focusExpr(name) { return 'hl.dsp.focus({ monitor = "' + name + '" })' }

  function setEnabled(m, on) {
    if (!on && enabledCount <= 1) return
    run(["hyprctl", "eval", 'hl.monitor({ output = "' + m.name + '", disabled = ' + (on ? "false" : "true") + ' })'])
  }
  // The scaling command acts on the focused monitor, so focus the target first.
  function setScale(scale) {
    if (!targetMonitor) return
    run(["bash", "-c", 'hyprctl dispatch "$1" >/dev/null && omarchy-hyprland-monitor-scaling "$2"', "_", focusExpr(target), scale])
  }
  function setTextSize(px) { run(["omarchy-display-text-size", String(px)]) }

  property int remoteBrightness: -1
  Process { id: brightnessSet }
  Timer {
    id: brightnessDebounce
    interval: 180
    onTriggered: {
      if (brightnessSet.running) { restart(); return }
      brightnessSet.command = ["omarchy-brightness-display", "--no-osd", "--monitor", root.target, Math.max(1, root.remoteBrightness) + "%"]
      brightnessSet.running = true
    }
  }
  onTargetChanged: remoteBrightness = -1

  spacing: unit * 0.35

  PlainLabel { Layout.fillWidth: true; text: root.t("display.displays"); caps: true }

  Repeater {
    model: root.monitors
    delegate: ListRow {
      required property var modelData
      Layout.fillWidth: true
      icon: /^(eDP|LVDS|DSI)/.test(modelData.name) ? "󰌢" : "󰍹"
      title: modelData.description
      subtitle: modelData.enabled
        ? root.t("display.mode").arg(modelData.name).arg(modelData.width + "×" + modelData.height).arg(modelData.scale)
        : root.t("display.off").arg(modelData.name)
      selected: modelData.name === root.target
      onClicked: root.target = modelData.name

      ToggleSwitch {
        checked: modelData.enabled
        busy: modelData.enabled && root.enabledCount <= 1
        onToggled: root.setEnabled(modelData, !modelData.enabled)
      }
    }
  }

  // Brightness for another monitor (this screen's slider is in the shade).
  PlainLabel {
    Layout.fillWidth: true
    Layout.topMargin: root.unit * 0.15
    visible: !root.targetIsHere && !!root.targetMonitor && root.targetMonitor.enabled
    text: root.t("display.brightnessOf").arg(root.target)
    caps: true
  }
  MatrixSlider {
    Layout.fillWidth: true
    visible: !root.targetIsHere && !!root.targetMonitor && root.targetMonitor.enabled
    icon: "󰃠"
    value: root.remoteBrightness
    onValueRequested: function(v) { root.remoteBrightness = Math.max(1, v); brightnessDebounce.restart() }
  }

  PlainLabel {
    Layout.fillWidth: true
    Layout.topMargin: root.unit * 0.15
    visible: !!root.targetMonitor && root.targetMonitor.enabled
    text: root.t("display.scaleOf").arg(root.target)
    caps: true
  }
  Segmented {
    Layout.fillWidth: true
    visible: !!root.targetMonitor && root.targetMonitor.enabled
    options: root.targetMonitor
      ? Model.availableScales(root.targetMonitor.width, root.targetMonitor.height).map(function(s) { return { value: s, label: s + "×" } })
      : []
    current: {
      if (!root.targetMonitor) return ""
      var presets = Model.availableScales(root.targetMonitor.width, root.targetMonitor.height)
      for (var i = 0; i < presets.length; i++)
        if (Model.cleanScale(presets[i], root.targetMonitor.width, root.targetMonitor.height) === root.targetMonitor.scale) return presets[i]
      return ""
    }
    onPicked: function(v) { root.setScale(v) }
  }

  PlainLabel {
    Layout.fillWidth: true
    Layout.topMargin: root.unit * 0.15
    text: root.t("display.textSize")
    caps: true
  }
  Segmented {
    Layout.fillWidth: true
    options: Model.TEXT_SIZES.map(function(px, i) { return { value: String(px), label: "Aa", size: 0.32 + i * 0.05 } })
    current: String(Model.nearestTextSize(Style.font.baseSize))
    onPicked: function(v) { root.setTextSize(v) }
  }
}
