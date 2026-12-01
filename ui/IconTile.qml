import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../NotchModel.js" as Model

// Icon-only quick-settings toggle (Android's compact row). Tap toggles;
// press-and-hold or right-click opens the detail. Tiles that only have a
// detail open it on tap. A small dot marks tiles with a detail.
Item {
  id: root
  property string icon: ""
  property string title: ""
  property string subtitle: ""
  property bool active: false
  property bool hasDetail: true
  property bool detailOpen: false
  property bool toggleable: true
  // Needs attention (e.g. waiting for a password, or an error).
  property bool urgent: false
  readonly property bool hovered: area.containsMouse
  signal toggled()
  signal detailRequested()

  readonly property real unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property color fg: Commons.Color.bar.text
  readonly property color accent: Commons.Color.accent
  readonly property color onAccent: Commons.Color.bar.background

  implicitWidth: Math.round(unit * 1.75)
  implicitHeight: implicitWidth + Math.round(unit * 0.35)

  Rectangle {
    id: face
    width: root.implicitWidth
    height: width
    radius: width / 2
    anchors.horizontalCenter: parent.horizontalCenter
    color: root.urgent ? Util.alpha(Commons.Color.bar.active, 0.25) : root.active ? root.accent : (area.containsMouse ? Util.alpha(root.fg, 0.12) : Util.alpha(root.fg, 0.06))
    border.width: root.detailOpen || root.urgent ? 1 : 0
    border.color: root.urgent ? Commons.Color.bar.active : root.active ? Util.alpha(root.onAccent, 0.6) : root.accent
    scale: area.pressed ? 0.94 : 1
    Behavior on color { ColorAnimation { duration: Style.duration(150) } }
    Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }

    PlainLabel {
      anchors.centerIn: parent
      text: root.icon
      size: 0.62
      color: root.urgent ? Commons.Color.bar.active : root.active ? root.onAccent : root.fg
    }
  }

  // Detail marker: a dot, filled while the detail is open.
  Rectangle {
    visible: root.hasDetail
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    width: 3
    height: 3
    radius: 1.5
    color: root.detailOpen ? root.accent : Util.alpha(root.fg, 0.3)
  }

  MouseArea {
    id: area
    anchors.fill: face
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    pressAndHoldInterval: 450
    property bool held: false
    onPressed: held = false
    onPressAndHold: { held = true; if (root.hasDetail) root.detailRequested() }
    onClicked: function(mouse) {
      if (held) return
      if (mouse.button === Qt.RightButton) { if (root.hasDetail) root.detailRequested(); return }
      if (root.toggleable) root.toggled()
      else root.detailRequested()
    }
  }
}
