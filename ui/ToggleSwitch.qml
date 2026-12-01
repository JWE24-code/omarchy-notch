import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../NotchModel.js" as Model

// Material 3 style switch: pill track, thumb that grows when on.
Item {
  id: root
  property bool checked: false
  property bool busy: false
  signal toggled()

  readonly property real unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property color accent: Commons.Color.accent
  readonly property color fg: Commons.Color.bar.text
  readonly property color bg: Commons.Color.bar.background

  implicitWidth: Math.round(unit * 1.9)
  implicitHeight: Math.round(unit * 1.15)
  opacity: busy ? 0.6 : 1

  Rectangle {
    anchors.fill: parent
    radius: height / 2
    color: root.checked ? root.accent : Util.alpha(root.fg, 0.08)
    border.width: root.checked ? 0 : 2
    border.color: Util.alpha(root.fg, 0.45)
    Behavior on color { ColorAnimation { duration: Style.duration(150) } }

    Rectangle {
      id: thumb
      readonly property real targetSize: root.checked ? parent.height - 8 : parent.height * 0.5
      width: targetSize
      height: width
      radius: width / 2
      anchors.verticalCenter: parent.verticalCenter
      x: root.checked ? parent.width - targetSize - 4 : (parent.height - targetSize) / 2
      color: root.checked ? root.bg : Util.alpha(root.fg, 0.6)
      Behavior on x { NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
      Behavior on width { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
    }
  }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: if (!root.busy) root.toggled()
  }
}
