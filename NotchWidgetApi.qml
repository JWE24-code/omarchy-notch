import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The `bar` a hosted widget sees: Omarchy's own plugin bar api, with its
// colors and geometry bound to the notch. barSizeFor reports where the shade
// ends, so a widget's popup card opens below the notch instead of over it.
PluginBarApi {
  id: api

  property var host: null
  property var _barSizeFor: null

  foreground: Commons.Color.bar.text
  barForeground: Commons.Color.bar.text
  background: Commons.Color.bar.background
  urgent: Commons.Color.bar.active
  fontFamily: Style.font.family
  position: "top"
  vertical: false
  barSize: Style.bar.sizeHorizontal
  barHidden: host ? host.barHidden : false
  sessionLocked: host && host.shell ? !!host.shell.sessionLocked : false
  layoutConfig: host && host.barConfig && host.barConfig.layout ? host.barConfig.layout : ({})
  activePopout: !host || !host.activePopout ? null
    : (host.activePopoutOwner === pluginId ? host.activePopout : foreignPopoutMarker)

  function barSizeFor(screenName) {
    return _barSizeFor ? _barSizeFor(String(screenName || "")) : barSize
  }
}
