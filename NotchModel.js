.pragma library

// Pure helpers for the notch bar. No QML types here so tests/run.js can load
// this file under node.

var MAX_LABEL = 32

function clampPercent(value) {
  var n = Math.round(Number(value))
  if (!isFinite(n)) return 0
  return Math.max(0, Math.min(100, n))
}

// Seconds -> { hours, minutes }, or null when there is nothing meaningful.
function splitDuration(seconds) {
  var s = Math.floor(Number(seconds))
  if (!isFinite(s) || s <= 0 || s > 7 * 24 * 3600) return null
  return { hours: Math.floor(s / 3600), minutes: Math.floor((s % 3600) / 60) }
}

// /proc/stat first line -> { idle, total }, or null.
function parseCpuTimes(statText) {
  var line = String(statText || "").split("\n")[0]
  if (line.indexOf("cpu ") !== 0) return null
  var parts = line.trim().split(/\s+/).slice(1).map(Number)
  if (parts.length < 4 || parts.some(function(n) { return !isFinite(n) })) return null
  var total = parts.reduce(function(a, b) { return a + b }, 0)
  var idle = parts[3] + (parts.length > 4 ? parts[4] : 0)
  return { idle: idle, total: total }
}

// Usage percent between two parseCpuTimes samples, or -1.
function cpuUsage(prev, next) {
  if (!prev || !next) return -1
  var dt = next.total - prev.total
  var di = next.idle - prev.idle
  if (dt <= 0) return -1
  return clampPercent((1 - di / dt) * 100)
}

// /proc/meminfo -> used percent, or -1.
function memUsage(meminfoText) {
  var total = -1, available = -1
  var lines = String(meminfoText || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var m = /^(MemTotal|MemAvailable):\s+(\d+)/.exec(lines[i])
    if (!m) continue
    if (m[1] === "MemTotal") total = Number(m[2])
    else available = Number(m[2])
  }
  if (total <= 0 || available < 0) return -1
  return clampPercent((1 - available / total) * 100)
}

// Split one `nmcli -t` line on unescaped colons and unescape fields.
function splitTerse(line) {
  var fields = [], cur = ""
  for (var i = 0; i < line.length; i++) {
    var c = line[i]
    if (c === "\\" && i + 1 < line.length) { cur += line[++i]; continue }
    if (c === ":") { fields.push(cur); cur = ""; continue }
    cur += c
  }
  fields.push(cur)
  return fields
}

// Strip control characters and bound length; names come from the network
// and are untrusted.
function sanitizeLabel(text) {
  var s = String(text || "").replace(/[\u0000-\u001f\u007f]/g, "").trim()
  if (s.length > MAX_LABEL) s = s.slice(0, MAX_LABEL - 1) + "…"
  return s
}

// `nmcli -t -f TYPE,STATE,CONNECTION device` -> { kind, name } where kind is
// "wifi", "ethernet" or "offline". Wired wins over wireless.
function parseNetwork(text) {
  var lines = String(text || "").split("\n").slice(0, 64)
  var wifi = null, wired = null
  for (var i = 0; i < lines.length; i++) {
    if (!lines[i]) continue
    var f = splitTerse(lines[i])
    if (f.length < 3 || f[1] !== "connected") continue
    if (f[0] === "ethernet" && !wired) wired = sanitizeLabel(f[2])
    else if (f[0] === "wifi" && !wifi) wifi = sanitizeLabel(f[2])
  }
  if (wired !== null) return { kind: "ethernet", name: wired }
  if (wifi !== null) return { kind: "wifi", name: wifi }
  return { kind: "offline", name: "" }
}

// Hyprland workspaces -> sorted ids (normal workspaces only) on a monitor.
function workspaceIds(workspaces, monitorName) {
  var ids = []
  for (var i = 0; i < workspaces.length; i++) {
    var w = workspaces[i]
    if (!w || w.id <= 0) continue
    if (monitorName && w.monitor && w.monitor.name !== monitorName) continue
    ids.push(w.id)
  }
  ids.sort(function(a, b) { return a - b })
  return ids
}

// Pixel matrix: how many of `total` cells a 0–100 value lights. Any value
// above zero lights at least one cell; a negative (unknown) value lights none.
function litCells(value, total) {
  var v = Number(value)
  if (!isFinite(v) || v <= 0 || total <= 0) return 0
  return Math.max(1, Math.min(total, Math.round(Math.min(100, v) / 100 * total)))
}

// Cells fill column by column from the left, each column bottom to top, so
// the matrix reads like a level meter. `index` runs row-major (Grid order).
function cellLit(index, columns, rows, value) {
  var col = index % columns
  var row = Math.floor(index / columns)
  var order = col * rows + (rows - 1 - row)
  return order < litCells(value, columns * rows)
}

// Slider position on a matrix -> 0–100 value. Snaps to whole cells so the
// value always matches what is lit.
function sliderValue(x, width, totalCells) {
  if (!(width > 0) || !(totalCells > 0)) return 0
  var frac = Math.max(0, Math.min(1, Number(x) / width))
  return Math.round(Math.round(frac * totalCells) / totalCells * 100)
}

// ISO-8601 week number of a local date.
function isoWeek(d) {
  var date = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()))
  var day = date.getUTCDay() || 7
  date.setUTCDate(date.getUTCDate() + 4 - day)
  var yearStart = new Date(Date.UTC(date.getUTCFullYear(), 0, 1))
  return Math.ceil(((date - yearStart) / 86400000 + 1) / 7)
}

// Monday-first month grid: array of weeks, each { week, days: [{ day, month,
// year, inMonth }] x 7 }. month is 0-based. Always 6 rows so the height never
// jumps between months.
function monthGrid(year, month) {
  var first = new Date(year, month, 1)
  var offset = (first.getDay() + 6) % 7
  var start = new Date(year, month, 1 - offset)
  var weeks = []
  for (var w = 0; w < 6; w++) {
    var days = []
    for (var i = 0; i < 7; i++) {
      var d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + w * 7 + i)
      days.push({ day: d.getDate(), month: d.getMonth(), year: d.getFullYear(), inMonth: d.getMonth() === month })
    }
    var monday = new Date(start.getFullYear(), start.getMonth(), start.getDate() + w * 7)
    weeks.push({ week: isoWeek(monday), days: days })
  }
  return weeks
}

// Bluetooth devices that only advertise a MAC or UUID as their name are noise.
function isHumanDeviceName(name) {
  var s = String(name || "").trim()
  if (!s) return false
  if (/^([0-9a-f]{2}[:-]){5}[0-9a-f]{2}$/i.test(s)) return false
  if (/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(s)) return false
  return true
}

// "key<TAB>value" lines -> object (values bounded).
function parseKeyValues(text) {
  var out = {}
  var lines = String(text || "").split("\n").slice(0, 64)
  for (var i = 0; i < lines.length; i++) {
    var tab = lines[i].indexOf("\t")
    if (tab <= 0) continue
    out[lines[i].slice(0, tab).trim()] = sanitizeLabel(lines[i].slice(tab + 1))
  }
  return out
}

// `omarchy-powerprofiles-list --active-state` -> [{ name, active }]
function parseProfiles(text) {
  var out = []
  var kv = String(text || "").split("\n").slice(0, 16)
  for (var i = 0; i < kv.length; i++) {
    var parts = kv[i].split("\t")
    if (parts.length < 2 || !/^[a-z-]+$/.test(parts[0])) continue
    out.push({ name: parts[0], active: parts[1].trim() === "1" })
  }
  return out
}

function capitalize(s) {
  s = String(s || "")
  return s ? s.charAt(0).toUpperCase() + s.slice(1) : s
}

// One knob for the whole notch's size: every component measures in `unit`,
// a fraction of the theme's bar size.
var SCALE = 0.82
function unit(base) { return Math.round(Number(base || 26) * SCALE) }

// ---- Display ----
var SCALE_PRESETS = ["1", "1.25", "1.6", "2", "3", "4"]
var TEXT_SIZES = [9, 10, 11, 12, 14, 16, 20]

function normalizeScale(scale) {
  var n = parseFloat(String(scale || ""))
  return isFinite(n) ? String(Math.round(n * 100) / 100) : ""
}

function gcd(a, b) { while (b) { var r = a % b; a = b; b = r } return a }

// Hyprland only accepts scales that divide the mode evenly; this is the scale
// it will actually snap a request to (same rule as Omarchy's monitor panel).
function cleanScale(scale, width, height) {
  var s = Number(scale), w = Number(width), h = Number(height)
  if (!(s > 0) || !(w > 0) || !(h > 0)) return ""
  var divisor = gcd(Math.round(w * 120), Math.round(h * 120))
  var units = Math.min(Math.round(s * 120), divisor)
  while (divisor % units !== 0) units++
  return normalizeScale(units / 120)
}

// Presets that land on distinct clean scales for this mode.
function availableScales(width, height) {
  if (!(Number(width) > 0) || !(Number(height) > 0)) return SCALE_PRESETS.slice()
  var seen = {}, out = []
  for (var i = 0; i < SCALE_PRESETS.length; i++) {
    var eff = cleanScale(SCALE_PRESETS[i], width, height)
    if (!eff || seen[eff]) continue
    seen[eff] = true
    out.push(SCALE_PRESETS[i])
  }
  return out
}

// `hyprctl monitors all -j` -> plain, validated rows.
function parseMonitors(text) {
  var list
  try { list = JSON.parse(String(text || "[]")) } catch (e) { return [] }
  if (!Array.isArray(list)) return []
  var out = []
  for (var i = 0; i < list.length && out.length < 16; i++) {
    var m = list[i] || {}
    var name = String(m.name || "")
    if (!/^[A-Za-z0-9_.-]{1,32}$/.test(name)) continue
    out.push({
      name: name,
      description: sanitizeLabel(m.description || name),
      width: Number(m.width) || 0,
      height: Number(m.height) || 0,
      scale: normalizeScale(m.scale),
      enabled: !m.disabled,
      focused: !!m.focused
    })
  }
  return out
}

function nearestTextSize(px) {
  var best = TEXT_SIZES[0]
  for (var i = 0; i < TEXT_SIZES.length; i++)
    if (Math.abs(TEXT_SIZES[i] - px) < Math.abs(best - px)) best = TEXT_SIZES[i]
  return best
}

// ---- Hosted bar widgets ----
// Bar-layout widgets the notch already draws itself, so it doesn't host them twice.
var COVERED_WIDGETS = ["omarchy.clock", "omarchy.network", "omarchy.bluetooth", "omarchy.audio",
  "omarchy.monitor", "omarchy.power", "omarchy.workspaces", "omarchy.spacer"]
// Status indicators the notch has its own tiles for; an indicators widget it
// hosts shows only the rest (screen recording, dictation, reminders, ...).
var COVERED_INDICATORS = ["NightLight", "Dnd", "StayAwake", "KeyboardLight"]
// What an indicators widget shows when its entry lists none: the stock one,
// and the set `omarchy plugin clone omarchy.indicators` starts a clone with.
var STOCK_INDICATORS = ["PasswordlessSudo", "PasswordlessLogin", "ScreenRecording", "RemoteSession", "Reminder", "NightLight", "Dnd", "StayAwake"]
var CLONED_INDICATORS = ["Dictation", "ScreenRecording", "Reminder", "NightLight", "Dnd", "StayAwake", "KeyboardLight"]

function isIndicatorsWidget(id) {
  return id === "omarchy.indicators" || /\.indicators$/.test(id)
}

// An indicators widget's settings with the notch's own indicators taken out;
// null when nothing would be left to show.
function withoutCoveredIndicators(id, settings) {
  var listed = Array.isArray(settings.items) && settings.items.length > 0 ? settings.items
    : (Array.isArray(settings.indicators) && settings.indicators.length > 0 ? settings.indicators
    : (id === "omarchy.indicators" ? STOCK_INDICATORS : CLONED_INDICATORS))
  var items = listed.filter(function(item) {
    var name = typeof item === "string" ? item : (item && typeof item === "object" ? String(item.id || "") : "")
    return name !== "" && COVERED_INDICATORS.indexOf(name) === -1
  })
  if (items.length === 0) return null
  var next = {}
  for (var key in settings) if (key !== "indicators") next[key] = settings[key]
  next.items = items
  return next
}
var LAYOUT_SECTIONS = ["left", "centerBegin", "center", "centerEnd", "right", "tray"]

// The widgets from shell.json's bar layout the notch should host, in bar
// order: [{ id, settings }]. Skips the ones it covers, any in `skip`, itself,
// duplicates, and custom command/QML modules (they have no registry entry).
function hostedWidgets(layout, selfId, skip) {
  var out = []
  if (!layout || typeof layout !== "object") return out
  var skipped = {}
  var i
  for (i = 0; i < COVERED_WIDGETS.length; i++) skipped[COVERED_WIDGETS[i]] = true
  var extra = Array.isArray(skip) ? skip : []
  for (i = 0; i < extra.length; i++) skipped[String(extra[i])] = true
  if (selfId) skipped[String(selfId)] = true
  for (var s = 0; s < LAYOUT_SECTIONS.length; s++) {
    var list = layout[LAYOUT_SECTIONS[s]]
    if (!Array.isArray(list)) continue
    for (var j = 0; j < list.length; j++) {
      var entry = list[j]
      var id = typeof entry === "string" ? entry
        : (entry && typeof entry === "object" && entry.id !== undefined && entry.id !== null ? String(entry.id) : "")
      if (!id || skipped[id]) continue
      var settings = {}
      if (entry && typeof entry === "object")
        for (var key in entry) if (key !== "id") settings[key] = entry[key]
      if (settings.exec || settings.source || settings.type) continue
      if (isIndicatorsWidget(id)) {
        settings = withoutCoveredIndicators(id, settings)
        if (!settings) continue
      }
      skipped[id] = true
      out.push({ id: id, settings: settings })
    }
  }
  return out
}

// A widget tooltip as the shade's caption: first line as the title, the
// rest joined as the subtitle.
function captionFromTooltip(text) {
  var lines = String(text === undefined || text === null ? "" : text).split("\n")
    .map(function(l) { return l.trim() }).filter(function(l) { return l !== "" })
  if (lines.length === 0) return null
  return { title: lines[0], subtitle: lines.slice(1).join(" · "), active: false }
}
