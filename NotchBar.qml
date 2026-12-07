import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import QtQuick
import qs.Commons
import qs.Commons as Commons
import "NotchModel.js" as Model

// Full-bar replacement: one notch per screen, hung from the top edge.
// Enable with `omarchy plugin enable io.github.jwe24-code.notch-bar`; your normal bar layout stays
// in shell.json, so `omarchy plugin disable io.github.jwe24-code.notch-bar` brings it back.
Item {
  id: root

  // ---- Host contract (shell.qml injects / reads these) ----
  property var barWidgetRegistry: null
  property var pluginRegistry: null
  property var barConfig: ({})
  property var shell: null
  property var manifest: null
  property bool barHidden: false
  readonly property string position: "top"
  readonly property bool vertical: false
  readonly property string fontFamily: Style.font.family
  // The pill autohides, so windows (and toasts) get the whole screen.
  readonly property int barSize: 0
  // Drawing unit for the notch itself.
  readonly property int unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property var screenBarSizes: {
    var sizes = ({})
    var screens = Quickshell.screens
    for (var i = 0; i < screens.length; i++) sizes[screens[i].name] = root.barSize
    return sizes
  }
  readonly property color background: Commons.Color.bar.background
  readonly property color foreground: Commons.Color.bar.text

  function barSizeFor(screenName) { return root.barSize }
  // Panel hotkeys and `omarchy-shell shell toggle <id>` reach a hosted widget
  // through these, as they reach one on the stock bar.
  function panelWidget(id) {
    var items = root.liveWidgets(String(id || "")).filter(function(item) {
      return typeof item.open === "function" && typeof item.close === "function" && item.opened !== undefined
    })
    for (var i = 0; i < items.length; i++) if (items[i].opened === true) return items[i]
    return items.length > 0 ? items[0] : null
  }
  function summonBarWidget(id) { var item = panelWidget(id); if (!item) return false; item.open(); return true }
  function hideBarWidget(id) { var item = panelWidget(id); if (!item) return false; item.close(); return true }
  function isBarWidgetOpen(id) { var item = panelWidget(id); return !!item && item.opened === true }
  function run(command) { Quickshell.execDetached(["bash", "-c", command]) }

  // ---- Shell services (same handles the built-in indicators use) ----
  readonly property var nightlightService: shell ? shell.firstPartyServiceFor("omarchy.nightlight") : null
  readonly property var idleService: shell ? shell.firstPartyServiceFor("omarchy.idle") : null
  readonly property var notificationService: shell ? shell.firstPartyServiceFor("omarchy.notifications") : null

  // ---- Bluetooth discovery ----
  // Started while the Bluetooth section is open; stopping is retried a few
  // times because Quickshell drops a write that matches the last reported
  // state, and a discovery left running makes A2DP audio stutter.
  property bool bluetoothDiscoveryWanted: false
  property int bluetoothStopTries: 0
  onBluetoothDiscoveryWantedChanged: bluetoothStopTries = 0
  Timer {
    interval: 1000
    repeat: true
    running: root.bluetoothDiscoveryWanted || root.bluetoothStopTries < 3
    onTriggered: {
      var adapter = Bluetooth.defaultAdapter
      if (!adapter) return
      if (root.bluetoothDiscoveryWanted) {
        if (adapter.enabled && !adapter.discovering) adapter.discovering = true
      } else {
        root.bluetoothStopTries += 1
        if (adapter.discovering) adapter.discovering = false
      }
    }
  }

  // ---- Keyboard backlight ----
  property string kbdDevice: ""
  property int kbdMax: 0
  property int kbdLevel: 0
  readonly property bool kbdOn: kbdLevel > 0
  Process {
    running: true
    command: ["bash", "-c", "d=$(ls /sys/class/leds | grep -m1 kbd_backlight) && echo \"$d\" && cat \"/sys/class/leds/$d/max_brightness\" \"/sys/class/leds/$d/brightness\""]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = this.text.trim().split("\n")
        if (lines.length < 3 || !/^[\w:.-]+$/.test(lines[0])) return
        root.kbdDevice = lines[0]
        root.kbdMax = Number(lines[1]) || 0
        root.kbdLevel = Number(lines[2]) || 0
      }
    }
  }
  function toggleKeyboardLight() {
    if (!kbdDevice) return
    kbdLevel = kbdOn ? 0 : kbdMax
    Quickshell.execDetached(["brightnessctl", "-c", "leds", "-d", kbdDevice, "-q", "set", String(kbdLevel)])
  }

  // ---- Hosted bar widgets ----
  // Every other widget on the bar layout in shell.json, shown in the shade's
  // plugin row: `omarchy bar put <id>` adds one, removing it from the layout
  // takes it away. `bar.notch.hidden` in shell.json lists ids to leave out.
  readonly property var builtInSkips: []
  property var hostedWidgets: []
  readonly property var widgetCatalog: barWidgetRegistry && barWidgetRegistry.widgets ? barWidgetRegistry.widgets : ({})

  function widgetComponent(id) {
    var entry = root.widgetCatalog[String(id || "")]
    return entry && entry.component ? entry.component : null
  }

  function refreshHostedWidgets() {
    var config = root.barConfig || {}
    var hidden = config.notch && Array.isArray(config.notch.hidden) ? config.notch.hidden : []
    var next = Model.hostedWidgets(config.layout, root.manifest ? root.manifest.id : "",
      root.builtInSkips.concat(hidden)).filter(function(w) { return !!root.widgetComponent(w.id) })
    // Rebuilding the list rebuilds every hosted widget, closing its popup, so
    // only replace it when it really changed.
    if (JSON.stringify(next) !== JSON.stringify(root.hostedWidgets)) root.hostedWidgets = next
  }
  onBarConfigChanged: Qt.callLater(refreshHostedWidgets)
  onManifestChanged: Qt.callLater(refreshHostedWidgets)
  onWidgetCatalogChanged: Qt.callLater(refreshHostedWidgets)
  Component.onCompleted: refreshHostedWidgets()

  // One api per hosted widget id, shared by its instances on every screen.
  property var widgetApis: ({})
  Component { id: widgetApiComponent; NotchWidgetApi { } }

  function widgetApiFor(moduleName) {
    var key = String(moduleName || "")
    if (!key) return null
    if (root.widgetApis[key]) return root.widgetApis[key]
    var api = widgetApiComponent.createObject(root, {
      pluginId: key,
      moduleName: key,
      host: root,
      // The shell's scoped facade for a widget a replacement bar hosts: it
      // may only open, close and configure that widget's own entry.
      shell: root.shell && typeof root.shell.pluginShellForBarEntry === "function"
        ? root.shell.pluginShellForBarEntry("notch", key) : null,
      _showTooltip: function(target, text) { root.tooltipTarget = target; root.tooltipText = text },
      _hideTooltip: function(target) { if (root.tooltipTarget === target) { root.tooltipTarget = null; root.tooltipText = "" } },
      _registerClickTarget: function(target) {},
      _unregisterClickTarget: function(target) {},
      _requestPopout: function(owner) { root.requestPopout(key, owner) },
      _releasePopout: function(owner) { root.releasePopout(owner) },
      _notePopoutCard: function(card) {},
      _popoutCardFor: function(owner) { return null },
      _switchPanelFrom: function(owner, direction) { return false },
      _targetBelongsToWindow: function(target, window) { return false },
      _moduleWidgets: function(requestedId) { return requestedId === key ? root.liveWidgets(key) : [] },
      _run: function(command) { root.run(command) },
      _barSizeFor: function(screenName) { return root.popoutFloorFor(screenName) }
    })
    if (!api) return null
    var next = Object.assign({}, root.widgetApis)
    next[key] = api
    root.widgetApis = next
    return api
  }

  // Live hosted items, for a widget that relays a call to its copies.
  property var widgetItems: []
  function addWidgetItem(id, item) { root.widgetItems = root.widgetItems.concat([{ id: id, item: item }]) }
  function removeWidgetItem(item) { root.widgetItems = root.widgetItems.filter(function(w) { return w.item !== item }) }
  function liveWidgets(id) {
    return root.widgetItems.filter(function(w) { return w.id === id && !!w.item }).map(function(w) { return w.item })
  }

  // One popup at a time, as on the stock bar: a widget opening its card
  // takes over from whichever was open.
  property var activePopout: null
  property string activePopoutOwner: ""
  function requestPopout(owner, item) { root.activePopout = item; root.activePopoutOwner = owner }
  function releasePopout(item) {
    if (root.activePopout !== item) return
    root.activePopout = null
    root.activePopoutOwner = ""
  }

  // Each notch reports where it ends on its screen; popups open below that.
  property var popoutFloors: ({})
  function setPopoutFloor(screenName, y) {
    var value = Math.ceil(y)
    if (root.popoutFloors[screenName] === value) return
    var next = Object.assign({}, root.popoutFloors)
    next[screenName] = value
    root.popoutFloors = next
  }
  function popoutFloorFor(screenName) {
    var y = root.popoutFloors[screenName]
    return y === undefined ? Style.bar.sizeHorizontal : y
  }

  // A hosted widget's tooltip, shown in the shade's caption line.
  property var tooltipTarget: null
  property string tooltipText: ""

  // ---- Shared state ----
  Commons.Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }
  readonly property var strings: catalog

  // How many notches are expanded right now; stats poll only while > 0.
  property int expandedCount: 0
  readonly property bool statsActive: expandedCount > 0

  property int cpuPercent: -1
  property int memPercent: -1
  property var cpuPrev: null
  property var network: ({ kind: "offline", name: "" })

  FileView { id: procStat; path: "/proc/stat"; printErrors: false }
  FileView { id: procMem; path: "/proc/meminfo"; printErrors: false }

  function sampleStats() {
    procStat.reload()
    procMem.reload()
    var times = Model.parseCpuTimes(procStat.text())
    var usage = Model.cpuUsage(root.cpuPrev, times)
    if (usage >= 0) root.cpuPercent = usage
    root.cpuPrev = times
    root.memPercent = Model.memUsage(procMem.text())
  }

  Timer {
    interval: 2000
    repeat: true
    running: root.statsActive
    triggeredOnStart: true
    onTriggered: root.sampleStats()
  }

  Process {
    id: networkProbe
    command: ["nmcli", "-t", "-f", "TYPE,STATE,CONNECTION", "device"]
    stdout: StdioCollector { onStreamFinished: root.network = Model.parseNetwork(this.text) }
  }

  Timer {
    interval: 10000
    repeat: true
    running: root.statsActive
    triggeredOnStart: true
    onTriggered: if (!networkProbe.running) networkProbe.running = true
  }

  // ---- Honour `omarchy toggle bar` (same flag the built-in bar watches) ----
  Process {
    id: barHiddenProbe
    running: true
    command: ["bash", "-c", "[[ -f $HOME/.local/state/omarchy/toggles/bar-off ]] && echo yes || echo no"]
    stdout: SplitParser { onRead: function(line) { root.barHidden = String(line).trim() === "yes" } }
  }
  FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/toggles"
    watchChanges: true
    printErrors: false
    onFileChanged: barHiddenProbe.running = true
  }
  ShellIpc {
    target: "omarchy.bar"
    function syncHidden(): void { barHiddenProbe.running = true }
  }

  // Keeps every notch expanded until toggled again; bind it to a key with
  // `omarchy-shell io.github.jwe24-code.notch-bar toggle`.
  property bool pinned: false
  property string requestedSection: ""
  // Shows the pill; set by a lone Super tap (bound in ~/.config/hypr/bindings.lua),
  // which auto-hides after peekTimer unless hovered. A second tap hides it.
  property bool peeking: false
  Timer { id: peekTimer; interval: 3000; onTriggered: root.peeking = false }
  ShellIpc {
    target: "io.github.jwe24-code.notch-bar"
    function toggle(): void { root.pinned = !root.pinned }
    function open(): void { root.pinned = true }
    function close(): void { root.pinned = false; root.requestedSection = "" }
    function peek(): void { root.peeking = true; peekTimer.stop() }
    function unpeek(): void { root.peeking = false; peekTimer.stop() }
    function tap(): void {
      root.peeking = !root.peeking
      if (root.peeking) peekTimer.restart(); else peekTimer.stop()
    }
    // Open the shade on a section: clock, power, audio, network, bluetooth.
    function section(name: string): void {
      root.pinned = true
      root.requestedSection = ""
      root.requestedSection = String(name || "")
    }
  }

  Variants {
    model: Quickshell.screens
    delegate: Component {
      NotchWindow {
        required property var modelData
        screen: modelData
        notchBar: root
      }
    }
  }
}
