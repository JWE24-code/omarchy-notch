// node tests/run.js — checks NotchModel.js helpers.
const fs = require("fs")
const path = require("path")
const assert = require("assert")

const src = fs.readFileSync(path.join(__dirname, "..", "NotchModel.js"), "utf8").replace(/^\.pragma library\s*/, "")
const M = new Function(src + "; return { splitDuration, parseCpuTimes, cpuUsage, memUsage, splitTerse, sanitizeLabel, parseNetwork, workspaceIds, clampPercent, litCells, cellLit, sliderValue, isoWeek, monthGrid, isHumanDeviceName, parseKeyValues, parseProfiles, capitalize, cleanScale, availableScales, parseMonitors, nearestTextSize, hostedWidgets, captionFromTooltip }")()

let n = 0
function t(name, fn) { fn(); n++ }

t("duration", () => {
  assert.deepStrictEqual(M.splitDuration(3720), { hours: 1, minutes: 2 })
  assert.strictEqual(M.splitDuration(0), null)
  assert.strictEqual(M.splitDuration(-5), null)
  assert.strictEqual(M.splitDuration(1e9), null)
})

t("cpu", () => {
  const a = M.parseCpuTimes("cpu  100 0 100 800 0 0 0 0 0 0\ncpu0 1")
  const b = M.parseCpuTimes("cpu  150 0 150 900 0 0 0 0 0 0\n")
  assert.deepStrictEqual(a, { idle: 800, total: 1000 })
  assert.strictEqual(M.cpuUsage(a, b), 50)
  assert.strictEqual(M.cpuUsage(null, b), -1)
  assert.strictEqual(M.cpuUsage(a, a), -1)
  assert.strictEqual(M.parseCpuTimes("garbage"), null)
})

t("mem", () => {
  assert.strictEqual(M.memUsage("MemTotal:  1000 kB\nMemFree: 1 kB\nMemAvailable:   250 kB\n"), 75)
  assert.strictEqual(M.memUsage(""), -1)
})

t("nmcli parsing", () => {
  assert.deepStrictEqual(M.splitTerse("wifi:connected:My\\:Net"), ["wifi", "connected", "My:Net"])
  assert.deepStrictEqual(M.parseNetwork("wifi:connected:Home\nethernet:unavailable:\n"), { kind: "wifi", name: "Home" })
  assert.deepStrictEqual(M.parseNetwork("wifi:connected:Home\nethernet:connected:Wired 1\n"), { kind: "ethernet", name: "Wired 1" })
  assert.deepStrictEqual(M.parseNetwork("wifi:disconnected:\n"), { kind: "offline", name: "" })
})

t("untrusted labels stay bounded and markup is kept literal", () => {
  const evil = "<img src=\"https://example.invalid/t\">"
  const r = M.parseNetwork("wifi:connected:" + evil.replace(/:/g, "\\:"))
  // Rendered with Text.PlainText; the helper just bounds and strips controls.
  assert.ok(r.name.length <= 32)
  assert.ok(r.name.startsWith("<img"))
  assert.strictEqual(M.sanitizeLabel("a\u0007b\nc"), "abc")
})

t("workspaces", () => {
  const mon = { name: "eDP-1" }, other = { name: "HDMI-A-1" }
  const ws = [{ id: 3, monitor: mon }, { id: 1, monitor: mon }, { id: -98, monitor: mon }, { id: 2, monitor: other }]
  assert.deepStrictEqual(M.workspaceIds(ws, "eDP-1"), [1, 3])
})

t("pixel matrix", () => {
  assert.strictEqual(M.litCells(-1, 30), 0)
  assert.strictEqual(M.litCells(0, 30), 0)
  assert.strictEqual(M.litCells(1, 30), 1)
  assert.strictEqual(M.litCells(50, 30), 15)
  assert.strictEqual(M.litCells(150, 30), 30)
  // 10x3, 4 lit -> first column (all 3 rows) + bottom of second column
  const lit = []
  for (let i = 0; i < 30; i++) if (M.cellLit(i, 10, 3, 13.4)) lit.push(i)
  assert.deepStrictEqual(lit, [0, 10, 20, 21])
})

t("slider value", () => {
  assert.strictEqual(M.sliderValue(-5, 100, 30), 0)
  assert.strictEqual(M.sliderValue(0, 100, 30), 0)
  assert.strictEqual(M.sliderValue(50, 100, 30), 50)
  assert.strictEqual(M.sliderValue(200, 100, 30), 100)
  assert.strictEqual(M.sliderValue(10, 0, 30), 0)
  // snapped value lights exactly the cells under the pointer
  const v = M.sliderValue(37, 100, 30)
  assert.strictEqual(M.litCells(v, 30), Math.round(0.37 * 30))
})

t("calendar", () => {
  assert.strictEqual(M.isoWeek(new Date(2026, 11, 1)), 49)
  assert.strictEqual(M.isoWeek(new Date(2027, 0, 1)), 53)
  const g = M.monthGrid(2026, 11)
  assert.strictEqual(g.length, 6)
  assert.deepStrictEqual(g[0].days[0], { day: 30, month: 10, year: 2026, inMonth: false })
  assert.strictEqual(g[0].days[1].day, 1)
  assert.strictEqual(g[0].week, 49)
})

t("panel parsers", () => {
  assert.strictEqual(M.isHumanDeviceName("AA:BB:CC:DD:EE:FF"), false)
  assert.strictEqual(M.isHumanDeviceName("0000110b-0000-1000-8000-00805f9b34fb"), false)
  assert.strictEqual(M.isHumanDeviceName("WH-1000XM4"), true)
  assert.deepStrictEqual(M.parseKeyValues("state\tcharging\nrate\t17.1W\nbad line\n"), { state: "charging", rate: "17.1W" })
  assert.deepStrictEqual(M.parseProfiles("power-saver\t0\nbalanced\t0\nperformance\t1\n"),
    [{ name: "power-saver", active: false }, { name: "balanced", active: false }, { name: "performance", active: true }])
  assert.strictEqual(M.capitalize("charging"), "Charging")
})

t("display helpers", () => {
  assert.strictEqual(M.cleanScale(1.6, 2304, 1440), "1.6")
  assert.strictEqual(M.cleanScale(1.25, 2304, 1440), "1.33")  // matches Omarchy's Model.js
  assert.strictEqual(M.cleanScale(1.25, 1920, 1080), "1.25")
  assert.deepStrictEqual(M.availableScales(2304, 1440), ["1", "1.25", "1.6", "2", "3", "4"])
  const mons = M.parseMonitors(JSON.stringify([
    { name: "eDP-1", description: "Color LCD", width: 2304, height: 1440, scale: 1.6, disabled: false, focused: true },
    { name: "bad name;rm", width: 1, height: 1 }
  ]))
  assert.strictEqual(mons.length, 1)
  assert.deepStrictEqual(mons[0], { name: "eDP-1", description: "Color LCD", width: 2304, height: 1440, scale: "1.6", enabled: true, focused: true })
  assert.deepStrictEqual(M.parseMonitors("not json"), [])
  assert.strictEqual(M.nearestTextSize(13), 12)
  assert.strictEqual(M.nearestTextSize(18), 16)
})

t("hosted widgets", () => {
  const layout = {
    left: [{ id: "omarchy.menu" }],
    center: [{ id: "omarchy.clock", format: "HH:mm" }],
    right: ["omarchy.tailscale", { id: "omarchy.network" }, { id: "alice.counter", step: 2 }, { id: "omarchy.tailscale" }],
    centerEnd: [{ id: "my.custom", exec: "date" }, { id: "self.notch" }],
    tray: [{ id: "superwhisper.panel" }],
    bogus: [{ id: "ignored.section" }]
  }
  assert.deepStrictEqual(M.hostedWidgets(layout, "self.notch", ["alice.skipme"]).map(w => w.id),
    ["omarchy.menu", "omarchy.tailscale", "alice.counter", "superwhisper.panel"])
  assert.deepStrictEqual(M.hostedWidgets(layout, "", []).find(w => w.id === "alice.counter").settings, { step: 2 })
  assert.deepStrictEqual(M.hostedWidgets(layout, "", ["alice.counter"]).map(w => w.id).includes("alice.counter"), false)
  assert.deepStrictEqual(M.hostedWidgets(null), [])
  // Indicators widgets lose the ones the notch has tiles for.
  const ind = M.hostedWidgets({ left: [{ id: "omarchy.indicators" }, { id: "me.indicators", alwaysShow: true }] })
  assert.deepStrictEqual(ind[0].settings.items, ["PasswordlessSudo", "PasswordlessLogin", "ScreenRecording", "RemoteSession", "Reminder"])
  assert.deepStrictEqual(ind[1].settings, { alwaysShow: true, items: ["Dictation", "ScreenRecording", "Reminder"] })
  assert.deepStrictEqual(M.hostedWidgets({ left: [{ id: "me.indicators", indicators: ["Dnd", { id: "Reminder" }] }] })[0].settings, { items: [{ id: "Reminder" }] })
  assert.deepStrictEqual(M.hostedWidgets({ left: [{ id: "me.indicators", items: ["Dnd", "NightLight"] }] }), [])
  assert.deepStrictEqual(M.hostedWidgets({ right: "nope" }), [])
})

t("tooltip caption", () => {
  assert.deepStrictEqual(M.captionFromTooltip("Tailscale\nConnected\n\n100.1.2.3"), { title: "Tailscale", subtitle: "Connected · 100.1.2.3", active: false })
  assert.strictEqual(M.captionFromTooltip(""), null)
  assert.strictEqual(M.captionFromTooltip(null), null)
})

t("every Text in the QML is plain text", () => {
  const dir = path.join(__dirname, "..")
  const files = fs.readdirSync(dir, { recursive: true }).filter(f => f.endsWith(".qml") && !f.startsWith("tests"))
  for (const f of files) {
    const qml = fs.readFileSync(path.join(dir, f), "utf8")
    const texts = (qml.match(/(^|[\s:])Text\s*\{/g) || []).length
    const plain = (qml.match(/textFormat:\s*Text\.PlainText/g) || []).length
    assert.strictEqual(plain, texts, f + ": " + texts + " Text blocks but " + plain + " PlainText")
  }
})

console.log("ok - " + n + " tests")
