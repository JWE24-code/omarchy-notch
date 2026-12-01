import QtQuick
import QtQuick.Window
import qs.Commons
import qs.Commons as Commons
import "NotchModel.js" as Model

// A small dot-matrix level meter in place of a percentage. Cells fill column
// by column, left to right, bottom to top. value < 0 means unknown: all cells
// stay unlit.
//
// Crisp at fractional scales (e.g. 1.6): dot and gap sizes are rounded to
// whole device pixels (gap at least 2), cells are square and unantialiased,
// and the grid is nudged so its origin lands on a device pixel. Otherwise a
// 3px dot is 4.8 device pixels and neighbouring cells smear together.
Item {
  id: root

  property real value: -1
  property color litColor: Commons.Color.bar.text
  property color unlitColor: Util.alpha(litColor, 0.18)
  property int dot: 3
  property int gap: 1
  property int matrixColumns: 10
  property int matrixRows: 3

  // When true the matrix is a slider: press or drag along it to set a value.
  property bool interactive: false
  readonly property bool dragging: sliderArea.pressed
  signal valueRequested(int value)

  readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
  readonly property real dotSize: Math.max(1, Math.round(dot * dpr)) / dpr
  readonly property real gapSize: Math.max(2, Math.round(gap * dpr)) / dpr

  implicitWidth: matrixColumns * dotSize + (matrixColumns - 1) * gapSize
  implicitHeight: matrixRows * dotSize + (matrixRows - 1) * gapSize

  // Offset that puts the grid's origin on a device pixel. Ancestors (a
  // centered row, an animating card) move us without telling us, so recheck
  // on our own geometry changes and on a slow tick while shown.
  property real snapX: 0
  property real snapY: 0
  function realign() {
    if (!visible) return
    var p = root.mapToItem(null, 0, 0)
    root.snapX = Math.round(p.x * dpr) / dpr - p.x
    root.snapY = Math.round(p.y * dpr) / dpr - p.y
  }
  onXChanged: realign()
  onYChanged: realign()
  onVisibleChanged: realign()
  onDprChanged: realign()
  Timer {
    interval: 500
    repeat: true
    running: root.visible
    triggeredOnStart: true
    onTriggered: root.realign()
  }

  Grid {
    x: root.snapX
    y: root.snapY
    columns: root.matrixColumns
    rows: root.matrixRows
    spacing: root.gapSize

    Repeater {
      model: root.matrixColumns * root.matrixRows
      delegate: Rectangle {
        required property int index
        width: root.dotSize
        height: root.dotSize
        antialiasing: false
        color: Model.cellLit(index, root.matrixColumns, root.matrixRows, root.value) ? root.litColor : root.unlitColor
        Behavior on color { ColorAnimation { duration: Style.duration(120) } }
      }
    }
  }

  MouseArea {
    id: sliderArea
    enabled: root.interactive
    // A little taller than the dots so it is easy to grab.
    anchors.fill: parent
    anchors.topMargin: -6
    anchors.bottomMargin: -6
    anchors.leftMargin: -2
    anchors.rightMargin: -2
    preventStealing: true
    cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
    function request(mx) {
      root.valueRequested(Model.sliderValue(mx - 2, root.width, root.matrixColumns * root.matrixRows))
    }
    onPressed: function(mouse) { request(mouse.x) }
    onPositionChanged: function(mouse) { if (pressed) request(mouse.x) }
  }
}
