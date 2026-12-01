import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "../NotchModel.js" as Model

// One row in a detail list (network, device, output). Selected rows get the
// accent tonal fill, like Android's connected entries. Put trailing content
// (a pixel matrix, a spinner glyph) in `trailing`.
Rectangle {
  id: root
  property string icon: ""
  property string title: ""
  property string subtitle: ""
  property bool selected: false
  property bool busy: false
  default property alias trailing: trailingRow.data
  signal clicked()

  readonly property real unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property color fg: Commons.Color.bar.text
  readonly property color accent: Commons.Color.accent

  implicitHeight: Math.round(unit * 1.6)
  radius: height / 2
  color: selected ? Util.alpha(accent, 0.22) : (area.containsMouse ? Util.alpha(fg, 0.08) : "transparent")
  Behavior on color { ColorAnimation { duration: Style.duration(120) } }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }

  RowLayout {
    anchors.fill: parent
    anchors.leftMargin: root.unit * 0.55
    anchors.rightMargin: root.unit * 0.55
    spacing: root.unit * 0.45
    PlainLabel {
      text: root.busy ? "󰔟" : root.icon
      size: 0.58
      color: root.selected ? root.accent : root.fg
    }
    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: 0
      PlainLabel { Layout.fillWidth: true; text: root.title; font.weight: root.selected ? Font.Medium : Font.Normal }
      PlainLabel {
        Layout.fillWidth: true
        visible: text !== ""
        text: root.subtitle
        size: 0.4
        color: Util.alpha(root.fg, 0.6)
      }
    }
    RowLayout { id: trailingRow; spacing: root.unit * 0.3 }
  }
}
