import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "ui"
import "NotchModel.js" as Model

// One notch per screen.
//
//   hidden  --hover top strip-->  pill (time, battery)  --hover 1 s / click-->  shade
//
// The shade is an Android-style quick-settings sheet: header, brightness and
// volume pixel-matrix sliders, a 2-column tile grid, and a drawer that slides
// down with the detail of whichever tile's chevron was tapped.
PanelWindow {
  id: win

  property var notchBar: null
  readonly property var strings: notchBar ? notchBar.strings : null
  function t(key) { return strings ? strings.t(key) : key }

  // ---- Geometry ----
  readonly property int unit: notchBar ? notchBar.unit : 26
  readonly property int expandedWidth: Math.round(unit * 19)
  readonly property int pad: Math.round(unit * 0.65)
  readonly property int cornerRadius: Math.round(unit * 0.55)
  readonly property int expandedHeight: Math.ceil(shade.implicitHeight) + pad * 2
  readonly property int pillWidth: collapsedRow.implicitWidth + pad * 2

  // The surface keeps one size so the notch never resizes it; only the notch
  // (and, while hidden, a thin strip at the top) takes input.
  anchors { top: true; left: true; right: true }
  implicitHeight: screen ? screen.height : 900
  color: "transparent"
  surfaceFormat.opaque: false
  exclusionMode: ExclusionMode.Ignore
  exclusiveZone: 0
  WlrLayershell.namespace: "omarchy-bar"
  WlrLayershell.layer: WlrLayer.Top

  // Keyboard only while a text field needs it (Wi-Fi password). Exclusive for
  // a moment to take focus, then OnDemand, like Omarchy's KeyboardPanel.
  property bool keyboardWanted: false
  property bool keyboardPrimed: false
  onKeyboardWantedChanged: { keyboardPrimed = false; if (keyboardWanted) primeTimer.restart() }
  Timer { id: primeTimer; interval: 75; onTriggered: win.keyboardPrimed = true }
  WlrLayershell.keyboardFocus: keyboardWanted ? (keyboardPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive) : WlrKeyboardFocus.None

  readonly property var monitor: Hyprland.monitorFor(screen)
  readonly property bool underFullscreen: !!(monitor && monitor.activeWorkspace && monitor.activeWorkspace.hasFullscreen)
  readonly property bool barHidden: notchBar ? notchBar.barHidden : false

  mask: underFullscreen || barHidden ? noInput : (shown ? notchInput : stripInput)
  Region { id: notchInput; item: notch }
  Region { id: stripInput; item: hotStrip }
  Region { id: noInput }

  // ---- State machine ----
  property bool revealed: false        // pill visible
  property bool hoverExpanded: false
  readonly property bool expanded: hoverExpanded || (notchBar ? notchBar.pinned : false)
  readonly property bool shown: revealed || expanded
  property string section: ""          // open drawer: clock|power|audio|network|bluetooth
  property bool sliding: false
  property var hoveredTile: null
  readonly property var openTile: {
    if (section === "") return null
    var kids = tileRow.children
    for (var i = 0; i < kids.length; i++) if (kids[i].detailOpen) return kids[i]
    return null
  }

  onExpandedChanged: {
    if (notchBar) notchBar.expandedCount += expanded ? 1 : -1
    if (expanded) {
      if (!brightnessProbe.running) brightnessProbe.running = true
    } else {
      section = ""
      keyboardWanted = false
      if (!notchHover.hovered) hideTimer.restart()
    }
  }
  Component.onDestruction: if (expanded && notchBar) notchBar.expandedCount -= 1

  // A hosted widget's popup card keeps the shade open, so the card hangs
  // from the widget that opened it.
  readonly property bool popoutOpen: !!notchBar && !!notchBar.activePopout
  readonly property bool holdOpen: sliding || keyboardWanted || popoutOpen
  // A card opened from the keyboard (its IPC or a keybinding) unfolds the shade.
  onPopoutOpenChanged: if (popoutOpen && !expanded) { revealed = true; hoverExpanded = true }
  // Where this notch ends, so popups open below it.
  readonly property real popoutFloor: shown ? notch.y + notch.height : 0
  onPopoutFloorChanged: if (notchBar && screen) notchBar.setPopoutFloor(screen.name, popoutFloor)

  // A hosted widget's tooltip, when the widget is in this notch.
  readonly property var widgetCaption: {
    var bar = win.notchBar
    if (!bar || !bar.tooltipText || !win.ownsItem(bar.tooltipTarget)) return null
    return Model.captionFromTooltip(bar.tooltipText)
  }
  function ownsItem(item) {
    for (var it = item; it; it = it.parent) if (it === pluginArea) return true
    return false
  }
  Timer { id: expandTimer; interval: 1000; onTriggered: win.hoverExpanded = true }
  Timer {
    id: collapseTimer
    interval: win.section !== "" ? 700 : 300
    onTriggered: if (!win.holdOpen && !notchHover.hovered) win.hoverExpanded = false
  }
  Timer {
    id: hideTimer
    interval: 450
    onTriggered: if (!win.expanded && !notchHover.hovered && !stripHover.hovered) win.revealed = false
  }
  onHoldOpenChanged: if (!holdOpen && !notchHover.hovered && hoverExpanded) collapseTimer.restart()

  readonly property bool peeking: notchBar ? notchBar.peeking : false
  onPeekingChanged: {
    if (peeking) { hideTimer.stop(); revealed = true }
    else hideTimer.restart()
  }

  function openSection(name) { section = section === name ? "" : name }
  Connections {
    target: win.notchBar
    function onRequestedSectionChanged() { win.section = win.notchBar.requestedSection }
  }

  // ---- Data ----
  SystemClock { id: clock; precision: SystemClock.Seconds }
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)

  readonly property var battery: UPower.displayDevice
  readonly property bool hasBattery: !!(battery && battery.isPresent && battery.isLaptopBattery)
  readonly property int batteryPercent: hasBattery ? Model.clampPercent(battery.percentage * 100) : -1
  readonly property bool charging: hasBattery && (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.PendingCharge)
  readonly property bool batteryLow: hasBattery && !charging && batteryPercent <= 15
  readonly property color batteryColor: batteryLow ? urgent : (charging ? accent : fg)
  readonly property string batteryState: {
    if (!hasBattery) return ""
    switch (battery.state) {
      case UPowerDeviceState.Charging: return t("battery.charging")
      case UPowerDeviceState.FullyCharged: return t("battery.full")
      case UPowerDeviceState.Discharging: return t("battery.onBattery")
      default: return t("battery.pluggedIn")
    }
  }
  readonly property string batteryEta: {
    if (!hasBattery) return ""
    var d = Model.splitDuration(charging ? battery.timeToFull : (battery.state === UPowerDeviceState.Discharging ? battery.timeToEmpty : 0))
    if (!d) return ""
    var span = d.hours > 0 ? t("duration.hm").arg(d.hours).arg(d.minutes) : t("duration.m").arg(d.minutes)
    return (charging ? t("battery.untilFull") : t("battery.left")).arg(span)
  }
  readonly property string powerProfileName: PowerProfiles.profile === PowerProfile.PowerSaver ? "power-saver"
    : PowerProfiles.profile === PowerProfile.Performance ? "performance" : "balanced"
  readonly property string powerProfile: powerProfileName === "power-saver" ? t("profile.saver")
    : powerProfileName === "performance" ? t("profile.performance") : t("profile.balanced")

  readonly property var sink: Pipewire.defaultAudioSink
  PwObjectTracker { objects: win.sink ? [win.sink] : [] }
  readonly property bool sinkReady: !!(sink && sink.audio)
  readonly property int volume: sinkReady ? Model.clampPercent(sink.audio.volume * 100) : -1
  readonly property bool muted: sinkReady && sink.audio.muted

  readonly property var workspaceIds: Model.workspaceIds(Hyprland.workspaces.values, screen ? screen.name : "")
  readonly property int activeWorkspace: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1

  readonly property var btAdapter: Bluetooth.defaultAdapter
  readonly property bool btOn: !!(btAdapter && btAdapter.enabled)
  readonly property string btConnectedName: {
    var list = Bluetooth.devices ? Bluetooth.devices.values : []
    for (var i = 0; i < list.length; i++) if (list[i].connected) return Model.sanitizeLabel(list[i].name || list[i].deviceName)
    return ""
  }

  readonly property var net: notchBar ? notchBar.network : ({ kind: "offline", name: "" })

  // Brightness of this screen: read when the shade opens, set debounced, and
  // not re-read right after a set (the read races the hardware).
  property int brightness: -1
  property int brightnessTarget: -1
  property double brightnessSetAt: 0
  Process {
    id: brightnessProbe
    command: ["omarchy-monitor-state"]
    stdout: StdioCollector {
      onStreamFinished: {
        if (Date.now() - win.brightnessSetAt < 3000) return
        var first = this.text.split("\n")[0].trim()
        win.brightness = /^\d+$/.test(first) ? Model.clampPercent(first) : -1
      }
    }
  }
  Process { id: brightnessSet }
  Timer {
    id: brightnessDebounce
    interval: 180
    onTriggered: {
      if (brightnessSet.running) { restart(); return }
      brightnessSet.command = ["omarchy-brightness-display", "--no-osd", "--monitor", win.screen ? win.screen.name : "", Math.max(1, win.brightnessTarget) + "%"]
      brightnessSet.running = true
    }
  }
  function setBrightness(v) {
    brightness = Math.max(1, v)
    brightnessTarget = brightness
    brightnessSetAt = Date.now()
    brightnessDebounce.restart()
  }

  // ---- Visuals ----
  readonly property color fg: Commons.Color.bar.text
  readonly property color dim: Util.alpha(fg, 0.6)
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: Commons.Color.bar.active
  readonly property color borderColor: Commons.Color.popups.border
  readonly property int borderWidth: 1

  // Invisible strip along the top that brings the pill back.
  Item {
    id: hotStrip
    anchors.top: parent.top
    anchors.horizontalCenter: parent.horizontalCenter
    width: Math.max(win.pillWidth, win.unit * 8)
    height: 3
    HoverHandler {
      id: stripHover
      onHoveredChanged: if (hovered) { hideTimer.stop(); win.revealed = true }
    }
  }

  Rectangle {
    id: notch
    anchors.horizontalCenter: parent.horizontalCenter
    // Slides up past the edge when hidden; the top border always sits off
    // screen so only the sides and bottom are traced.
    y: win.shown ? -win.borderWidth : -height - win.borderWidth * 2
    visible: !win.underFullscreen && !win.barHidden
    clip: true

    width: win.expanded ? win.expandedWidth : win.pillWidth
    height: (win.expanded ? win.expandedHeight : win.unit) + win.borderWidth
    color: Commons.Color.bar.background
    border.width: win.borderWidth
    border.color: win.borderColor
    topLeftRadius: 0
    topRightRadius: 0
    bottomLeftRadius: win.expanded ? win.unit * 1.1 : win.cornerRadius
    bottomRightRadius: bottomLeftRadius

    Behavior on y { NumberAnimation { duration: Style.duration(win.shown ? 180 : 130); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
    Behavior on width { NumberAnimation { duration: Style.duration(win.expanded ? 220 : 150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
    Behavior on height { NumberAnimation { duration: Style.duration(220); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
    Behavior on bottomLeftRadius { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }

    HoverHandler {
      id: notchHover
      onHoveredChanged: {
        if (hovered) {
          hideTimer.stop()
          collapseTimer.stop()
          win.revealed = true
          if (!win.expanded) expandTimer.restart()
        } else {
          expandTimer.stop()
          if (win.hoverExpanded) collapseTimer.restart()
          else hideTimer.restart()
        }
      }
    }
    TapHandler {
      enabled: !win.expanded
      onTapped: { expandTimer.stop(); win.hoverExpanded = true }
    }

    // ---- Pill: time, battery ----
    RowLayout {
      id: collapsedRow
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.top: parent.top
      anchors.topMargin: win.borderWidth
      height: win.unit
      spacing: Style.spacing.lg
      opacity: win.expanded ? 0 : 1
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      PlainLabel { text: clock.date.toLocaleTimeString(win.locale, "HH:mm"); font.bold: true }
      PixelMatrix {
        visible: win.hasBattery
        value: win.batteryPercent
        litColor: win.batteryColor
        dot: 2; gap: 1; matrixColumns: 12; matrixRows: 3
      }
    }

    // ---- Shade ----
    ColumnLayout {
      id: shade
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.margins: win.pad
      anchors.topMargin: win.pad * 0.7 + win.borderWidth
      spacing: win.unit * 0.4
      visible: opacity > 0
      opacity: win.expanded ? 1 : 0
      scale: win.expanded ? 1 : 0.97
      transformOrigin: Item.Top
      Behavior on opacity { NumberAnimation { duration: Style.duration(win.expanded ? 180 : 100); easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

      // Header: clock (-> calendar), battery (-> power)
      RowLayout {
        Layout.fillWidth: true
        spacing: win.unit * 0.6
        Item {
          Layout.fillWidth: true
          implicitHeight: clockRow.implicitHeight
          RowLayout {
            id: clockRow
            spacing: win.unit * 0.5
            PlainLabel {
              text: clock.date.toLocaleTimeString(win.locale, "HH:mm")
              size: 1.9
              font.weight: Font.Light
              color: win.section === "clock" ? win.accent : win.fg
            }
            ColumnLayout {
              spacing: 0
              PlainLabel { text: clock.date.toLocaleDateString(win.locale, "dddd d MMMM"); caps: true; size: 0.42; color: win.fg }
              PlainLabel { text: win.t("date.week").arg(Model.isoWeek(clock.date)); color: win.dim; size: 0.42 }
            }
          }
          MouseArea {
            anchors.fill: clockRow
            cursorShape: Qt.PointingHandCursor
            onClicked: win.openSection("clock")
          }
        }
        Rectangle {
          visible: win.hasBattery
          implicitWidth: batteryCol.implicitWidth + win.unit * 0.8
          implicitHeight: batteryCol.implicitHeight + win.unit * 0.5
          radius: win.unit * 0.6
          color: win.section === "power" ? Util.alpha(win.accent, 0.18) : (battArea.containsMouse ? Util.alpha(win.fg, 0.08) : "transparent")
          ColumnLayout {
            id: batteryCol
            anchors.centerIn: parent
            spacing: win.unit * 0.15
            PixelMatrix {
              Layout.alignment: Qt.AlignRight
              value: win.batteryPercent
              litColor: win.batteryColor
              dot: 3; gap: 1; matrixColumns: 16; matrixRows: 3
            }
            PlainLabel {
              Layout.alignment: Qt.AlignRight
              text: win.batteryEta !== "" ? win.batteryEta : win.batteryState
              size: 0.38
              color: win.dim
            }
          }
          MouseArea {
            id: battArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: win.openSection("power")
          }
        }
      }

      // Brightness + volume
      MatrixSlider {
        Layout.fillWidth: true
        visible: win.brightness >= 0
        icon: "󰃠"
        value: win.brightness
        onDraggingChanged: win.sliding = dragging
        onValueRequested: function(v) { win.setBrightness(v) }
      }
      MatrixSlider {
        Layout.fillWidth: true
        visible: win.sinkReady
        icon: win.muted ? "󰝟" : (win.volume >= 50 ? "󰕾" : "󰖀")
        dimmed: win.muted
        value: Math.min(100, win.volume)
        onDraggingChanged: win.sliding = dragging
        onIconTapped: if (win.sinkReady) win.sink.audio.muted = !win.sink.audio.muted
        onValueRequested: function(v) {
          if (!win.sinkReady) return
          win.sink.audio.muted = false
          win.sink.audio.volume = v / 100
        }
      }

      // Quick-settings icons
      RowLayout {
        id: tileRow
        Layout.fillWidth: true
        spacing: 0

        IconTile {
          Layout.fillWidth: true
          onHoveredChanged: win.hoveredTile = hovered ? this : (win.hoveredTile === this ? null : win.hoveredTile)
          icon: win.net.kind === "ethernet" ? "󰈀" : Networking.wifiEnabled ? "󰖩" : "󰖪"
          title: win.t("tile.internet")
          subtitle: win.net.kind !== "offline" ? win.net.name : (Networking.wifiEnabled ? win.t("tile.notConnected") : win.t("tile.off"))
          active: win.net.kind !== "offline" || Networking.wifiEnabled
          detailOpen: win.section === "network"
          onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
          onDetailRequested: win.openSection("network")
        }
        IconTile {
          Layout.fillWidth: true
          onHoveredChanged: win.hoveredTile = hovered ? this : (win.hoveredTile === this ? null : win.hoveredTile)
          icon: win.btConnectedName ? "󰂱" : win.btOn ? "󰂯" : "󰂲"
          title: win.t("tile.bluetooth")
          subtitle: win.btConnectedName || (win.btOn ? win.t("tile.on") : win.t("tile.off"))
          active: win.btOn
          detailOpen: win.section === "bluetooth"
          onToggled: Quickshell.execDetached(["omarchy-bluetooth-power", win.btOn ? "off" : "on"])
          onDetailRequested: win.openSection("bluetooth")
        }
        IconTile {
          Layout.fillWidth: true
          onHoveredChanged: win.hoveredTile = hovered ? this : (win.hoveredTile === this ? null : win.hoveredTile)
          icon: win.muted ? "󰝟" : "󰕾"
          title: win.t("tile.sound")
          subtitle: win.sinkReady ? Model.sanitizeLabel(win.sink.description || win.sink.name) : ""
          active: win.sinkReady && !win.muted
          detailOpen: win.section === "audio"
          onToggled: if (win.sinkReady) win.sink.audio.muted = !win.sink.audio.muted
          onDetailRequested: win.openSection("audio")
        }
        IconTile {
          Layout.fillWidth: true
          onHoveredChanged: win.hoveredTile = hovered ? this : (win.hoveredTile === this ? null : win.hoveredTile)
          icon: win.powerProfileName === "power-saver" ? "󰌪" : win.powerProfileName === "performance" ? "󰓅" : "󰾅"
          title: win.t("tile.power")
          subtitle: win.powerProfile
          active: win.powerProfileName !== "balanced"
          toggleable: false
          detailOpen: win.section === "power"
          onDetailRequested: win.openSection("power")
        }
        IconTile {
          Layout.fillWidth: true
          onHoveredChanged: win.hoveredTile = hovered ? this : (win.hoveredTile === this ? null : win.hoveredTile)
          icon: "󰍹"
          title: win.t("tile.display")
          subtitle: win.monitor ? win.t("tile.displaySub").arg(win.screen.name).arg(Model.normalizeScale(win.monitor.scale || (win.monitor.lastIpcObject ? win.monitor.lastIpcObject.scale : 1))) : ""
          active: false
          toggleable: false
          detailOpen: win.section === "display"
          onDetailRequested: win.openSection("display")
        }
        IconTile {
          Layout.fillWidth: true
          onHoveredChanged: win.hoveredTile = hovered ? this : (win.hoveredTile === this ? null : win.hoveredTile)
          readonly property var svc: win.notchBar ? win.notchBar.nightlightService : null
          visible: !!svc
          icon: "󰖔"
          title: win.t("tile.nightLight")
          subtitle: active ? win.t("tile.on") : win.t("tile.off")
          active: !!svc && svc.enabled
          hasDetail: false
          onToggled: if (svc) svc.setNightlight(!svc.enabled)
        }
        IconTile {
          Layout.fillWidth: true
          onHoveredChanged: win.hoveredTile = hovered ? this : (win.hoveredTile === this ? null : win.hoveredTile)
          readonly property var svc: win.notchBar ? win.notchBar.notificationService : null
          visible: !!svc
          icon: "󰂛"
          title: win.t("tile.dnd")
          subtitle: active ? win.t("tile.on") : win.t("tile.off")
          active: !!svc && svc.doNotDisturb
          hasDetail: false
          onToggled: if (svc) svc.setDoNotDisturb(!svc.doNotDisturb)
        }
        IconTile {
          Layout.fillWidth: true
          onHoveredChanged: win.hoveredTile = hovered ? this : (win.hoveredTile === this ? null : win.hoveredTile)
          readonly property var svc: win.notchBar ? win.notchBar.idleService : null
          visible: !!svc
          icon: "󰅶"
          title: win.t("tile.stayAwake")
          subtitle: active ? win.t("tile.on") : win.t("tile.off")
          active: !!svc && svc.stayAwake
          hasDetail: false
          onToggled: if (svc) svc.setIdleEnabled(svc.stayAwake)
        }
        IconTile {
          Layout.fillWidth: true
          onHoveredChanged: win.hoveredTile = hovered ? this : (win.hoveredTile === this ? null : win.hoveredTile)
          visible: !!win.notchBar && win.notchBar.kbdDevice !== ""
          icon: "󰌌"
          title: win.t("tile.keyboardLight")
          subtitle: active ? win.t("tile.on") : win.t("tile.off")
          active: !!win.notchBar && win.notchBar.kbdOn
          hasDetail: false
          onToggled: win.notchBar.toggleKeyboardLight()
        }
      }

      // Caption: what the hovered icon is (or the open detail's tile).
      RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: -win.unit * 0.15
        spacing: win.unit * 0.3
        readonly property var tile: win.hoveredTile || win.widgetCaption || win.openTile
        opacity: tile ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }
        Item { Layout.fillWidth: true }
        PlainLabel {
          Layout.maximumWidth: win.expandedWidth * 0.6
          text: parent.tile ? parent.tile.title : " "
          caps: true
          color: parent.tile && parent.tile.active ? win.accent : win.fg
        }
        PlainLabel {
          Layout.maximumWidth: win.expandedWidth * 0.55
          visible: !!parent.tile && parent.tile.subtitle !== ""
          text: parent.tile ? parent.tile.subtitle : ""
          size: 0.42
          color: win.dim
        }
        Item { Layout.fillWidth: true }
      }

      // Plugins: every other widget on the bar layout, hosted as on the bar.
      Rectangle {
        id: pluginArea
        Layout.fillWidth: true
        visible: !!win.notchBar && win.notchBar.hostedWidgets.length > 0
        implicitHeight: pluginFlow.implicitHeight + win.unit * 0.3
        radius: win.unit * 0.9
        color: Util.alpha(win.fg, 0.05)

        Flow {
          id: pluginFlow
          x: win.unit * 0.3
          y: win.unit * 0.15
          width: parent.width - win.unit * 0.6
          Repeater {
            model: win.notchBar ? win.notchBar.hostedWidgets : []
            delegate: WidgetHost {
              required property var modelData
              notchBar: win.notchBar
              widgetId: modelData.id
              widgetSettings: modelData.settings
              gap: win.unit * 0.15
            }
          }
        }
      }

      // Drawer: slides down with the chosen tile's detail.
      Item {
        id: drawer
        Layout.fillWidth: true
        readonly property bool open: win.section !== "" && drawerLoader.status === Loader.Ready
        Layout.preferredHeight: open ? drawerLoader.implicitHeight + win.unit * 0.8 : 0
        clip: true
        Behavior on Layout.preferredHeight { NumberAnimation { duration: Style.duration(220); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

        Rectangle {
          anchors.fill: parent
          radius: win.unit * 0.9
          color: Util.alpha(win.fg, 0.05)
        }
        Loader {
          id: drawerLoader
          x: win.unit * 0.4
          y: win.unit * 0.4
          width: parent.width - win.unit * 0.8
          opacity: drawer.open ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
          onLoaded: if ("now" in item) item.now = Qt.binding(function() { return clock.date })
        }
        // Sections get their handles as initial properties, so their first
        // bindings already see the translations.
        readonly property var sources: ({
          clock: "sections/ClockSection.qml", power: "sections/PowerSection.qml",
          audio: "sections/AudioSection.qml", network: "sections/NetworkSection.qml",
          bluetooth: "sections/BluetoothSection.qml", display: "sections/DisplaySection.qml"
        })
        Connections {
          target: win
          function onSectionChanged() {
            var url = drawer.sources[win.section]
            if (!url) { drawerLoader.source = ""; return }
            drawerLoader.setSource(url, { host: win.notchBar, win: win, strings: win.strings })
          }
        }
      }

      // Footer: workspaces, CPU, RAM
      RowLayout {
        Layout.fillWidth: true
        spacing: win.unit * 0.3
        Repeater {
          model: win.workspaceIds
          delegate: Rectangle {
            required property int modelData
            readonly property bool active: modelData === win.activeWorkspace
            implicitWidth: active ? win.unit * 1.5 : win.unit * 0.85
            implicitHeight: win.unit * 0.85
            radius: height / 2
            color: active ? win.accent : (wsArea.containsMouse ? Util.alpha(win.fg, 0.18) : Util.alpha(win.fg, 0.08))
            Behavior on implicitWidth { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
            PlainLabel {
              anchors.centerIn: parent
              text: String(parent.modelData)
              size: 0.38
              font.weight: parent.active ? Font.DemiBold : Font.Normal
              color: parent.active ? Commons.Color.bar.background : win.fg
            }
            MouseArea {
              id: wsArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              // Lua-config Hyprland: same dispatch Omarchy's workspace widget uses.
              onClicked: Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ workspace = \"" + parent.modelData + "\" })"])
            }
          }
        }
        Item { Layout.fillWidth: true }
        PlainLabel { text: "󰻠"; color: win.dim }
        PixelMatrix {
          value: win.notchBar ? win.notchBar.cpuPercent : -1
          dot: 2; gap: 1; matrixColumns: 10; matrixRows: 3
        }
        Item { implicitWidth: win.unit * 0.3 }
        PlainLabel { text: "󰍛"; color: win.dim }
        PixelMatrix {
          value: win.notchBar ? win.notchBar.memPercent : -1
          dot: 2; gap: 1; matrixColumns: 10; matrixRows: 3
        }
      }
    }
  }
}
