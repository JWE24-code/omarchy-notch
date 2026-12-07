import QtQuick
import qs.Commons

// One widget from the user's bar layout, hosted in the notch's plugin row.
// Loaded from the shell's widget catalogue and handed the same properties
// the stock bar gives it; its `bar` is a NotchWidgetApi.
Item {
  id: host

  required property var notchBar
  required property string widgetId
  property var widgetSettings: ({})
  property real gap: 0

  readonly property var component: notchBar ? notchBar.widgetComponent(widgetId) : null
  readonly property Item widget: loader.item
  // Effective visibility: false while the shade is folded away, and for a
  // widget that hides itself (as Dropbox does when it isn't running).
  readonly property bool shown: !!widget && widget.visible && widget.implicitWidth > 0

  implicitWidth: shown ? widget.implicitWidth + gap : 0
  implicitHeight: Style.bar.sizeHorizontal

  Loader {
    id: loader
    x: host.gap / 2
    active: !!host.component
    sourceComponent: host.component
    width: item ? item.implicitWidth : 0
    height: host.implicitHeight
    onLoaded: {
      host.inject()
      Qt.callLater(host.inject)
      if (host.notchBar) host.notchBar.addWidgetItem(host.widgetId, item)
    }
  }

  onWidgetSettingsChanged: inject()
  Component.onDestruction: if (notchBar && loader.item) notchBar.removeWidgetItem(loader.item)

  function inject() {
    var target = loader.item
    if (!target || !notchBar) return
    if ("fixedEdge" in target) target.fixedEdge = "center"
    if ("inTraySection" in target) target.inTraySection = false
    if ("bar" in target) target.bar = notchBar.widgetApiFor(widgetId)
    if ("moduleName" in target) target.moduleName = widgetId
    if ("settings" in target) target.settings = widgetSettings
  }
}
