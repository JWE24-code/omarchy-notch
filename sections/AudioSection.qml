import Quickshell
import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "../ui"
import "../NotchModel.js" as Model

// Sound detail: output device picker, microphone slider, per-app volume
// sliders, all pixel matrices. Nodes are tracked so `.audio` is bound; rows
// hold ids and look the node up again before acting.
ColumnLayout {
  id: root
  property var strings: null
  property var win: null
  property var host: null
  function t(key) { return host && host.strings ? host.strings.t(key) : key }

  readonly property real unit: Model.unit(Style.bar.sizeHorizontal)
  readonly property color fg: Commons.Color.bar.text
  readonly property color accent: Commons.Color.accent

  readonly property var nodes: Pipewire.nodes ? Pipewire.nodes.values : []
  readonly property var sinks: nodes.filter(function(n) { return n.isSink && !n.isStream })
  readonly property var streams: nodes.filter(function(n) { return n.isSink && n.isStream })
  readonly property var source: Pipewire.defaultAudioSource
  readonly property var sink: Pipewire.defaultAudioSink

  PwObjectTracker { objects: root.sinks.concat(root.streams).concat(root.source ? [root.source] : []) }

  function nodeFor(id) {
    for (var i = 0; i < nodes.length; i++) if (nodes[i].id === id) return nodes[i]
    return null
  }
  function nodeLabel(n) {
    return Model.sanitizeLabel(n.description || n.nickname || n.name)
  }
  function streamLabel(n) {
    var p = n.properties || {}
    return Model.sanitizeLabel(p["application.name"] || n.description || n.name)
  }

  readonly property var sinkRows: sinks.map(function(n) { return { id: n.id, name: root.nodeLabel(n) } })
  readonly property var streamRows: streams.filter(function(n) { return !!n.audio }).map(function(n) {
    return { id: n.id, name: root.streamLabel(n) }
  })

  function selectSink(id) {
    var n = nodeFor(id)
    if (!n) return
    Pipewire.preferredDefaultAudioSink = n
    Quickshell.execDetached(["omarchy-audio-output-set-default", String(n.id), String(n.name)])
  }

  spacing: unit * 0.3

  PlainLabel { Layout.fillWidth: true; text: root.t("audio.output"); caps: true }

  Repeater {
    model: root.sinkRows
    delegate: ListRow {
      required property var modelData
      Layout.fillWidth: true
      icon: /bluez|blue/i.test(modelData.name) ? "󰂰" : /hdmi|displayport/i.test(modelData.name) ? "󰡁" : "󰓃"
      title: modelData.name
      selected: !!root.sink && root.sink.id === modelData.id
      onClicked: root.selectSink(modelData.id)
    }
  }

  PlainLabel {
    Layout.fillWidth: true
    Layout.topMargin: root.unit * 0.2
    visible: !!(root.source && root.source.audio)
    text: root.t("audio.microphone")
    caps: true
  }
  MatrixSlider {
    Layout.fillWidth: true
    visible: !!(root.source && root.source.audio)
    icon: root.source && root.source.audio && root.source.audio.muted ? "󰍭" : "󰍬"
    dimmed: !!(root.source && root.source.audio && root.source.audio.muted)
    value: root.source && root.source.audio ? Math.min(100, root.source.audio.volume * 100) : -1
    onIconTapped: if (root.source && root.source.audio) root.source.audio.muted = !root.source.audio.muted
    onValueRequested: function(v) {
      if (!root.source || !root.source.audio) return
      root.source.audio.muted = false
      root.source.audio.volume = v / 100
    }
  }

  PlainLabel {
    Layout.fillWidth: true
    Layout.topMargin: root.unit * 0.2
    visible: root.streamRows.length > 0
    text: root.t("audio.apps")
    caps: true
  }
  Repeater {
    model: root.streamRows
    delegate: MatrixSlider {
      required property var modelData
      readonly property var node: root.nodeFor(modelData.id)
      readonly property bool ready: !!(node && node.audio)
      Layout.fillWidth: true
      label: modelData.name
      icon: ready && node.audio.muted ? "󰝟" : "󰕾"
      dimmed: ready && node.audio.muted
      value: ready ? Math.min(100, node.audio.volume * 100) : -1
      onIconTapped: if (ready) node.audio.muted = !node.audio.muted
      onValueRequested: function(v) { if (ready) { node.audio.muted = false; node.audio.volume = v / 100 } }
    }
  }
}
