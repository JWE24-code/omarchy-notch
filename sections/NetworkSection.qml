import Quickshell
import Quickshell.Networking
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "../ui"
import ".."
import "../NotchModel.js" as Model

// Wi-Fi detail: on/off switch, scan list (known first) with signal as a pixel
// matrix, connect / disconnect, inline password prompt for new secured
// networks. Follows the built-in network panel's rules: scanner only while
// open, rows hold plain values and look the live object up again per action.
ColumnLayout {
  id: root
  property var strings: null
  property var host: null           // NotchBar
  property var win: null            // NotchWindow (keyboard focus)
  function t(key) { return host && host.strings ? host.strings.t(key) : key }

  readonly property real unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property color fg: Commons.Color.bar.text
  readonly property color accent: Commons.Color.accent

  readonly property var devices: Networking.devices ? Networking.devices.values : []
  readonly property var wifiDevice: {
    var fallback = null
    for (var i = 0; i < devices.length; i++) {
      if (devices[i].type !== DeviceType.Wifi) continue
      if (devices[i].connected) return devices[i]
      if (!fallback) fallback = devices[i]
    }
    return fallback
  }
  readonly property var networks: wifiDevice && wifiDevice.networks ? wifiDevice.networks.values : []

  // Plain snapshots only (live WifiNetwork objects in a model can crash
  // Quickshell when NetworkManager churns).
  readonly property var rows: {
    var out = []
    for (var i = 0; i < networks.length && out.length < 40; i++) {
      var n = networks[i]
      var name = Model.sanitizeLabel(n.name)
      if (!name) continue
      out.push({
        name: name,
        ssid: String(n.name),
        signal: Model.clampPercent(Number(n.signalStrength || 0) * 100),
        connected: !!n.connected,
        known: !!n.known,
        busy: !!n.stateChanging,
        secured: n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe,
        enterprise: n.security === WifiSecurityType.Wpa2Eap || n.security === WifiSecurityType.WpaEap
      })
    }
    out.sort(function(a, b) {
      if (a.connected !== b.connected) return a.connected ? -1 : 1
      if (a.known !== b.known) return a.known ? -1 : 1
      return b.signal - a.signal
    })
    return out
  }

  function networkFor(ssid) {
    for (var i = 0; i < networks.length; i++) if (String(networks[i].name) === ssid) return networks[i]
    return null
  }

  property string promptSsid: ""
  property string pendingSsid: ""
  property string errorText: ""

  function activate(row) {
    var n = networkFor(row.ssid)
    if (!n) return
    errorText = ""
    if (row.connected) { n.disconnect(); return }
    if (row.enterprise && !row.known) {
      errorText = t("wifi.enterprise")
      return
    }
    if (row.secured && !row.known) { openPrompt(row.ssid); return }
    pendingSsid = row.ssid
    n.connect()
  }

  function openPrompt(ssid) {
    promptSsid = ssid
    passwordField.text = ""
    if (win) win.keyboardWanted = true
    Qt.callLater(function() { passwordField.forceActiveFocus() })
  }
  function closePrompt() {
    promptSsid = ""
    passwordField.text = ""
    if (win) win.keyboardWanted = false
  }
  function submitPassword() {
    var n = networkFor(promptSsid)
    var secret = passwordField.text
    if (!n || secret.length < 8) { errorText = t("wifi.shortPassword"); return }
    pendingSsid = promptSsid
    n.connectWithPsk(secret)
    closePrompt()
  }

  // Watch the network we're connecting to for failure.
  Connections {
    target: root.pendingSsid ? root.networkFor(root.pendingSsid) : null
    ignoreUnknownSignals: true
    function onConnectionFailed(reason) {
      var ssid = root.pendingSsid
      root.pendingSsid = ""
      if (reason === ConnectionFailReason.NoSecrets || reason === ConnectionFailReason.WifiAuthTimeout) {
        root.errorText = root.t("wifi.wrongPassword")
        root.openPrompt(ssid)
      } else {
        root.errorText = root.t("wifi.failed")
      }
    }
    function onConnectedChanged() {
      var n = root.networkFor(root.pendingSsid)
      if (n && n.connected) root.pendingSsid = ""
    }
  }

  // Scanner only while this section exists.
  property var scanningDevice: null
  function syncScanner() {
    if (scanningDevice && scanningDevice !== wifiDevice) scanningDevice.scannerEnabled = false
    scanningDevice = Networking.wifiEnabled ? wifiDevice : null
    if (scanningDevice) scanningDevice.scannerEnabled = true
  }
  onWifiDeviceChanged: syncScanner()
  Connections {
    target: Networking
    function onWifiEnabledChanged() { root.syncScanner() }
  }
  Component.onCompleted: syncScanner()
  Component.onDestruction: {
    if (scanningDevice) scanningDevice.scannerEnabled = false
    if (win) win.keyboardWanted = false
  }

  spacing: unit * 0.3

  RowLayout {
    Layout.fillWidth: true
    PlainLabel { Layout.fillWidth: true; text: root.t("tile.wifi"); caps: true }
    ToggleSwitch {
      checked: Networking.wifiEnabled
      onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
    }
  }

  PlainLabel {
    Layout.fillWidth: true
    visible: root.errorText !== ""
    text: root.errorText
    color: Commons.Color.bar.active
    size: 0.45
    wrapMode: Text.Wrap
  }

  // Password prompt
  Rectangle {
    Layout.fillWidth: true
    visible: root.promptSsid !== ""
    implicitHeight: promptCol.implicitHeight + root.unit * 0.8
    radius: root.unit * 0.7
    color: Util.alpha(root.accent, 0.12)
    ColumnLayout {
      id: promptCol
      anchors.fill: parent
      anchors.margins: root.unit * 0.4
      spacing: root.unit * 0.3
      PlainLabel { Layout.fillWidth: true; text: root.t("wifi.passwordFor").arg(Model.sanitizeLabel(root.promptSsid)); size: 0.45 }
      RowLayout {
        Layout.fillWidth: true
        TextField {
          id: passwordField
          Layout.fillWidth: true
          echoMode: TextInput.Password
          placeholderText: root.t("wifi.password")
          font.family: Style.font.family
          font.pixelSize: Math.round(root.unit * 0.5)
          color: root.fg
          placeholderTextColor: Util.alpha(root.fg, 0.4)
          background: Rectangle {
            radius: height / 2
            color: Util.alpha(root.fg, 0.08)
            border.width: passwordField.activeFocus ? 2 : 0
            border.color: root.accent
          }
          leftPadding: root.unit * 0.5
          onAccepted: root.submitPassword()
          Keys.onEscapePressed: root.closePrompt()
        }
        Rectangle {
          implicitWidth: connectLabel.implicitWidth + root.unit
          implicitHeight: root.unit * 1.2
          radius: height / 2
          color: root.accent
          PlainLabel { id: connectLabel; anchors.centerIn: parent; text: root.t("wifi.connect"); color: Commons.Color.bar.background; font.bold: true; size: 0.45 }
          MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.submitPassword() }
        }
      }
    }
  }

  PlainLabel {
    visible: !Networking.wifiEnabled
    Layout.fillWidth: true
    text: root.t("wifi.off")
    color: Util.alpha(root.fg, 0.55)
    size: 0.45
  }

  ListView {
    id: list
    visible: Networking.wifiEnabled
    Layout.fillWidth: true
    Layout.preferredHeight: Math.min(contentHeight, root.unit * 1.8 * 5)
    clip: true
    spacing: 2
    boundsBehavior: Flickable.StopAtBounds
    model: root.rows
    delegate: ListRow {
      required property var modelData
      width: list.width
      icon: "󰖩"
      title: modelData.name
      subtitle: modelData.connected ? root.t("wifi.connected")
        : modelData.known ? root.t("wifi.saved")
        : modelData.secured ? root.t("wifi.secured") : root.t("wifi.open")
      selected: modelData.connected
      busy: modelData.busy || root.pendingSsid === modelData.ssid
      onClicked: root.activate(modelData)

      PlainLabel { visible: modelData.secured; text: "󰌾"; size: 0.45; color: Util.alpha(root.fg, 0.55) }
      PixelMatrix {
        value: modelData.signal
        dot: 3; gap: 1; matrixColumns: 4; matrixRows: 3
        litColor: modelData.connected ? root.accent : root.fg
      }
    }
  }
}
