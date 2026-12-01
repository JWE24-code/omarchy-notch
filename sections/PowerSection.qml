import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "../ui"
import ".."
import "../NotchModel.js" as Model

// Power detail: big battery matrix, battery facts, and an Android-style
// segmented power-profile picker. Same omarchy commands as the built-in panel.
ColumnLayout {
  id: root
  property var strings: null
  property var win: null
  property var host: null
  function t(key) { return host && host.strings ? host.strings.t(key) : key }

  readonly property real unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property color fg: Commons.Color.bar.text
  readonly property color accent: Commons.Color.accent

  readonly property var battery: UPower.displayDevice
  readonly property bool hasBattery: !!(battery && battery.isPresent && battery.isLaptopBattery)
  readonly property int percent: hasBattery ? Model.clampPercent(battery.percentage * 100) : -1
  readonly property bool charging: hasBattery && battery.state === UPowerDeviceState.Charging

  property var facts: ({})
  property var profiles: []

  Process {
    id: statusProbe
    command: ["omarchy-battery-status", "--shell"]
    stdout: StdioCollector { onStreamFinished: root.facts = Model.parseKeyValues(this.text) }
  }
  Process {
    id: profileProbe
    command: ["omarchy-powerprofiles-list", "--active-state"]
    stdout: StdioCollector { onStreamFinished: root.profiles = Model.parseProfiles(this.text) }
  }
  Timer {
    interval: 5000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: {
      if (root.hasBattery && !statusProbe.running) statusProbe.running = true
      if (!profileProbe.running) profileProbe.running = true
    }
  }
  Process { id: profileSet; onExited: profileProbe.running = true }

  function setProfile(name) {
    var list = root.profiles.map(function(p) { return { name: p.name, active: p.name === name } })
    root.profiles = list   // optimistic
    profileSet.command = ["omarchy-powerprofiles-set", UPower.onBattery ? "battery" : "ac", name]
    profileSet.running = true
  }

  function profileGlyph(name) {
    return name === "power-saver" ? "󰌪" : name === "performance" ? "󰓅" : "󰾅"
  }
  function profileLabel(name) {
    return name === "power-saver" ? t("profile.saver") : name === "performance" ? t("profile.performance") : t("profile.balanced")
  }

  spacing: unit * 0.35

  RowLayout {
    Layout.fillWidth: true
    visible: root.hasBattery
    spacing: root.unit * 0.5
    PixelMatrix {
      value: root.percent
      dot: 3; gap: 1; matrixColumns: 24; matrixRows: 4
      litColor: root.percent <= 15 && !root.charging ? Commons.Color.bar.active : root.accent
    }
    ColumnLayout {
      Layout.fillWidth: true
      spacing: 0
      PlainLabel { Layout.fillWidth: true; text: root.facts.state ? Model.capitalize(root.facts.state) : ""; font.weight: Font.Medium }
      PlainLabel { Layout.fillWidth: true; text: root.facts.time || ""; size: 0.42; color: Util.alpha(root.fg, 0.6) }
    }
  }

  GridLayout {
    Layout.fillWidth: true
    visible: root.hasBattery
    columns: 4
    columnSpacing: root.unit * 0.3
    rowSpacing: 0
    Repeater {
      model: [
        { key: "rate", label: "power.rate" },
        { key: "size", label: "power.size" },
        { key: "cycles", label: "power.cycles" },
        { key: "threshold", label: "power.limit" }
      ]
      delegate: ColumnLayout {
        required property var modelData
        Layout.fillWidth: true
        spacing: 0
        PlainLabel { Layout.fillWidth: true; text: root.t(modelData.label); caps: true; size: 0.34 }
        PlainLabel { Layout.fillWidth: true; text: root.facts[modelData.key] || "–"; size: 0.46 }
      }
    }
  }

  PlainLabel {
    Layout.fillWidth: true
    Layout.topMargin: root.unit * 0.2
    text: root.t("power.mode")
    caps: true
  }

  // Segmented buttons
  Rectangle {
    Layout.fillWidth: true
    implicitHeight: root.unit * 1.45
    radius: height / 2
    color: "transparent"
    border.width: 1
    border.color: Util.alpha(root.fg, 0.3)
    clip: true
    RowLayout {
      anchors.fill: parent
      anchors.margins: 1
      spacing: 0
      Repeater {
        model: root.profiles
        delegate: Rectangle {
          required property var modelData
          required property int index
          Layout.fillWidth: true
          Layout.fillHeight: true
          topLeftRadius: index === 0 ? height / 2 : 0
          bottomLeftRadius: topLeftRadius
          topRightRadius: index === root.profiles.length - 1 ? height / 2 : 0
          bottomRightRadius: topRightRadius
          color: modelData.active ? Util.alpha(root.accent, 0.3) : (segArea.containsMouse ? Util.alpha(root.fg, 0.08) : "transparent")
          Behavior on color { ColorAnimation { duration: Style.duration(120) } }
          Rectangle {
            visible: index > 0
            width: 1; height: parent.height
            color: Util.alpha(root.fg, 0.3)
          }
          RowLayout {
            anchors.centerIn: parent
            spacing: root.unit * 0.25
            PlainLabel { text: modelData.active ? "󰄬" : root.profileGlyph(modelData.name); size: 0.5 }
            PlainLabel { text: root.profileLabel(modelData.name); size: 0.44; font.weight: modelData.active ? Font.Medium : Font.Normal }
          }
          MouseArea {
            id: segArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (!modelData.active) root.setProfile(modelData.name)
          }
        }
      }
    }
  }
}
