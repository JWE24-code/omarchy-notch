import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../NotchModel.js" as Model

// Text that never interprets markup (names come from networks/devices).
// `caps` gives the small letter-spaced header style.
Text {
  property real size: caps ? 0.4 : 0.5
  property bool caps: false
  textFormat: Text.PlainText
  color: caps ? Util.alpha(Commons.Color.bar.text, 0.5) : Commons.Color.bar.text
  font.family: Style.font.family
  font.pixelSize: Math.max(8, Math.round(Model.unit(Style.bar.sizeHorizontal) * size))
  font.capitalization: caps ? Font.AllUppercase : Font.MixedCase
  font.letterSpacing: caps ? 1.4 : 0
  font.weight: caps ? Font.DemiBold : Font.Normal
  elide: Text.ElideRight
  verticalAlignment: Text.AlignVCenter
}
