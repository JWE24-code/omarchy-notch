import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "../NotchModel.js" as Model
import ".."

// Android-style full-width slider pill whose track is a pixel matrix. Press
// or drag across the matrix; scroll nudges by 5. `icon` taps emit iconTapped.
Rectangle {
  id: root
  property string icon: ""
  // Optional name shown between the icon and the matrix (per-app sliders).
  property string label: ""
  property real value: -1
  property bool dimmed: false
  property color litColor: Commons.Color.accent
  property int matrixRows: 3
  signal valueRequested(int value)
  signal iconTapped()
  readonly property bool dragging: matrix.dragging

  readonly property real unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property color fg: Commons.Color.bar.text

  implicitHeight: Math.round(unit * 1.45)
  radius: height / 2
  color: Util.alpha(fg, 0.055)

  RowLayout {
    anchors.fill: parent
    anchors.leftMargin: root.unit * 0.55
    anchors.rightMargin: root.unit * 0.7
    spacing: root.unit * 0.5

    PlainLabel {
      text: root.icon
      size: 0.62
      color: root.dimmed ? Util.alpha(root.fg, 0.5) : root.fg
      MouseArea {
        anchors.fill: parent
        anchors.margins: -4
        cursorShape: Qt.PointingHandCursor
        onClicked: root.iconTapped()
      }
    }
    PlainLabel {
      visible: root.label !== ""
      Layout.preferredWidth: root.width * 0.3
      text: root.label
      size: 0.42
    }
    Item {
      id: track
      Layout.fillWidth: true
      Layout.fillHeight: true
      PixelMatrix {
        id: matrix
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        dot: 3
        gap: 1
        matrixRows: root.matrixRows
        // As many columns as fit the track.
        matrixColumns: Math.max(4, Math.floor((track.width + gapSize) / (dotSize + gapSize)))
        value: root.value
        interactive: true
        litColor: root.dimmed ? Util.alpha(root.fg, 0.45) : root.litColor
        onValueRequested: function(v) { root.valueRequested(v) }
      }
    }
  }

  WheelHandler {
    onWheel: function(event) {
      if (root.value < 0) return
      var next = Math.max(0, Math.min(100, Math.round(root.value) + (event.angleDelta.y > 0 ? 5 : -5)))
      root.valueRequested(next)
    }
  }
}
