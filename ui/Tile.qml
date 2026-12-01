import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "../NotchModel.js" as Model

// Android quick-settings tile: tap the body to toggle, tap the chevron to
// open its detail. Filled with the accent when active, tonal when not.
Rectangle {
  id: root
  property string icon: ""
  property string title: ""
  property string subtitle: ""
  property bool active: false
  property bool hasDetail: true
  property bool detailOpen: false
  property bool toggleable: true
  signal toggled()
  signal detailRequested()

  readonly property real unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property color fg: Commons.Color.bar.text
  readonly property color accent: Commons.Color.accent
  readonly property color onAccent: Commons.Color.bar.background
  readonly property color ink: active ? onAccent : fg

  implicitHeight: Math.round(unit * 2.15)
  radius: height / 2
  color: active ? accent : (bodyArea.containsMouse ? Util.alpha(fg, 0.11) : Util.alpha(fg, 0.055))
  border.width: detailOpen ? 1 : 0
  border.color: active ? Util.alpha(onAccent, 0.5) : accent
  Behavior on color { ColorAnimation { duration: Style.duration(150) } }

  MouseArea {
    id: bodyArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.toggleable ? root.toggled() : root.detailRequested()
  }

  RowLayout {
    anchors.fill: parent
    anchors.leftMargin: root.unit * 0.75
    anchors.rightMargin: root.hasDetail ? 0 : root.unit * 0.6
    spacing: root.unit * 0.45

    PlainLabel {
      text: root.icon
      size: 0.72
      color: root.ink
    }
    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: 0
      PlainLabel {
        Layout.fillWidth: true
        text: root.title
        font.weight: Font.Medium
        color: root.ink
      }
      PlainLabel {
        Layout.fillWidth: true
        visible: text !== ""
        text: root.subtitle
        size: 0.4
        color: Util.alpha(root.ink, 0.65)
      }
    }
    Item {
      visible: root.hasDetail
      Layout.fillHeight: true
      Layout.preferredWidth: root.unit * 1.3
      PlainLabel {
        anchors.centerIn: parent
        text: root.detailOpen ? "󰅃" : "󰅀"
        color: Util.alpha(root.ink, 0.6)
        size: 0.5
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.detailRequested()
      }
    }
  }
}
