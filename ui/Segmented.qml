import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "../NotchModel.js" as Model

// Material 3 segmented buttons. options: [{ value, label, size? }] where size
// is an optional per-segment font size multiplier (text-size picker).
Rectangle {
  id: root
  property var options: []
  property string current: ""
  signal picked(string value)

  readonly property real unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property color fg: Commons.Color.bar.text
  readonly property color accent: Commons.Color.accent

  implicitHeight: Math.round(unit * 1.45)
  radius: height / 2
  color: "transparent"
  border.width: 1
  border.color: Util.alpha(fg, 0.3)
  clip: true

  RowLayout {
    anchors.fill: parent
    anchors.margins: 1
    spacing: 0
    Repeater {
      model: root.options
      delegate: Rectangle {
        required property var modelData
        required property int index
        readonly property bool selected: String(modelData.value) === root.current
        Layout.fillWidth: true
        Layout.fillHeight: true
        topLeftRadius: index === 0 ? height / 2 : 0
        bottomLeftRadius: topLeftRadius
        topRightRadius: index === root.options.length - 1 ? height / 2 : 0
        bottomRightRadius: topRightRadius
        color: selected ? Util.alpha(root.accent, 0.3) : (segArea.containsMouse ? Util.alpha(root.fg, 0.08) : "transparent")
        Behavior on color { ColorAnimation { duration: Style.duration(120) } }
        Rectangle { visible: index > 0; width: 1; height: parent.height; color: Util.alpha(root.fg, 0.3) }
        PlainLabel {
          anchors.centerIn: parent
          text: modelData.label
          size: modelData.size || 0.44
          font.weight: parent.selected ? Font.DemiBold : Font.Normal
          color: parent.selected ? root.fg : Util.alpha(root.fg, 0.8)
        }
        MouseArea {
          id: segArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: if (!parent.selected) root.picked(String(parent.modelData.value))
        }
      }
    }
  }
}
