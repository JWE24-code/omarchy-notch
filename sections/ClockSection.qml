import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "../ui"
import "../NotchModel.js" as Model

// Month calendar with ISO weeks, Android-style: today is a filled accent
// circle, month stepping with chevrons, tap the title to jump back to today.
ColumnLayout {
  id: root
  property var win: null
  property var host: null
  property var now: new Date()
  property var strings: null
  function t(key) { return strings ? strings.t(key) : key }

  readonly property real unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property color fg: Commons.Color.bar.text
  readonly property color accent: Commons.Color.accent
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)

  property int viewYear: now.getFullYear()
  property int viewMonth: now.getMonth()
  readonly property var weeks: Model.monthGrid(viewYear, viewMonth)
  readonly property bool onCurrentMonth: viewYear === now.getFullYear() && viewMonth === now.getMonth()

  function step(delta) {
    var d = new Date(viewYear, viewMonth + delta, 1)
    viewYear = d.getFullYear()
    viewMonth = d.getMonth()
  }

  spacing: unit * 0.3

  RowLayout {
    Layout.fillWidth: true
    PlainLabel {
      Layout.fillWidth: true
      text: new Date(root.viewYear, root.viewMonth, 1).toLocaleDateString(root.locale, "MMMM yyyy")
      size: 0.55
      font.weight: Font.Medium
      MouseArea {
        anchors.fill: parent
        enabled: !root.onCurrentMonth
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: { root.viewYear = root.now.getFullYear(); root.viewMonth = root.now.getMonth() }
      }
    }
    Repeater {
      model: [{ glyph: "󰅁", delta: -1 }, { glyph: "󰅂", delta: 1 }]
      delegate: Rectangle {
        required property var modelData
        width: root.unit * 1.3
        height: width
        radius: width / 2
        color: stepArea.containsMouse ? Util.alpha(root.fg, 0.1) : "transparent"
        PlainLabel { anchors.centerIn: parent; text: parent.modelData.glyph; size: 0.6 }
        MouseArea {
          id: stepArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.step(parent.modelData.delta)
        }
      }
    }
  }

  GridLayout {
    Layout.fillWidth: true
    columns: 8
    columnSpacing: 0
    rowSpacing: 0

    // Header: week column + Mon..Sun
    PlainLabel {
      Layout.fillWidth: true
      horizontalAlignment: Text.AlignHCenter
      text: root.t("calendar.weekShort")
      caps: true
      size: 0.34
    }
    Repeater {
      model: 7
      delegate: PlainLabel {
        required property int index
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        // 2024-01-01 was a Monday.
        text: new Date(2024, 0, 1 + index).toLocaleDateString(root.locale, "ddd").slice(0, 2)
        size: 0.42
        color: Util.alpha(root.fg, index >= 5 ? 0.45 : 0.65)
      }
    }

    Repeater {
      model: root.weeks.length * 8
      delegate: Item {
        required property int index
        readonly property var week: root.weeks[Math.floor(index / 8)]
        readonly property int col: index % 8
        readonly property var day: col > 0 ? week.days[col - 1] : null
        readonly property bool isToday: !!day && day.day === root.now.getDate() && day.month === root.now.getMonth() && day.year === root.now.getFullYear()
        Layout.fillWidth: true
        Layout.preferredHeight: root.unit * 1.25

        Rectangle {
          visible: parent.isToday
          anchors.centerIn: parent
          width: parent.height * 0.95
          height: width
          radius: width / 2
          color: root.accent
        }
        PlainLabel {
          anchors.centerIn: parent
          text: parent.col === 0 ? String(parent.week.week) : String(parent.day.day)
          size: parent.col === 0 ? 0.4 : 0.48
          font.bold: parent.isToday
          color: parent.isToday ? Commons.Color.bar.background
            : parent.col === 0 ? Util.alpha(root.fg, 0.4)
            : parent.day.inMonth ? (parent.col >= 6 ? Util.alpha(root.fg, 0.7) : root.fg)
            : Util.alpha(root.fg, 0.25)
        }
      }
    }
  }
}
