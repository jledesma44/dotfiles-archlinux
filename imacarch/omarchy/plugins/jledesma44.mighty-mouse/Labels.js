.pragma library

var ALPHABET = "asdfghjklqwertyuiopzxcvbnm"
var SUB_KEYS = "qweasdzxc"
var CELL_WIDTH = 90
var CELL_HEIGHT = 60
var MAX_CELLS = 676

function make(count) {
  var out = []
  var n = ALPHABET.length
  if (count <= 0) return out
  if (count <= n) {
    for (var i = 0; i < count; i++) out.push(ALPHABET[i])
    return out
  }
  var firsts = Math.min(n, Math.ceil(count / n))
  for (var a = 0; a < firsts && out.length < count; a++)
    for (var b = 0; b < n && out.length < count; b++)
      out.push(ALPHABET[a] + ALPHABET[b])
  return out
}

function rect(r) {
  if (!r || !isFinite(r.x) || !isFinite(r.y) || !isFinite(r.w) || !isFinite(r.h) || r.w < 1 || r.h < 1) return null
  return { x: r.x, y: r.y, w: r.w, h: r.h }
}

function parse(line) {
  var data
  try { data = JSON.parse(line) } catch (e) { return { error: "failed", window: null } }
  if (!data || typeof data !== "object") return { error: "failed", window: null }
  var win = rect(data.window)
  if (data.error) {
    var known = { "no focused window": "noWindow", "not accessible": "notAccessible", "no accessible window": "notAccessible" }
    return { error: known[data.error] || "failed", window: win }
  }
  var raw = Array.isArray(data.items) ? data.items.slice(0, 600) : []
  var items = []
  for (var i = 0; i < raw.length; i++) {
    var it = raw[i]
    if (!it || !isFinite(it.x) || !isFinite(it.y) || !isFinite(it.w) || !isFinite(it.h)) continue
    items.push({ index: i, x: it.x, y: it.y, w: it.w, h: it.h, name: typeof it.name === "string" ? it.name.slice(0, 80) : "" })
  }
  items.sort(function(a, b) {
    var rowA = Math.round((a.y + a.h / 2) / 12), rowB = Math.round((b.y + b.h / 2) / 12)
    return rowA !== rowB ? rowA - rowB : a.x - b.x
  })
  var labels = make(items.length)
  for (var j = 0; j < items.length; j++) items[j].label = labels[j]
  return { items: items, error: items.length ? "" : "noItems", window: win }
}

function grid(area) {
  var r = rect(area)
  if (!r) return []
  var cols = Math.max(1, Math.round(r.w / CELL_WIDTH))
  var rows = Math.max(1, Math.round(r.h / CELL_HEIGHT))
  while (cols * rows > MAX_CELLS) {
    if (cols >= rows) cols--
    else rows--
  }
  var labels = make(cols * rows)
  var cells = []
  for (var row = 0; row < rows; row++) {
    for (var col = 0; col < cols; col++) {
      var x0 = Math.round(r.x + r.w * col / cols), x1 = Math.round(r.x + r.w * (col + 1) / cols)
      var y0 = Math.round(r.y + r.h * row / rows), y1 = Math.round(r.y + r.h * (row + 1) / rows)
      cells.push({ x: x0, y: y0, w: x1 - x0, h: y1 - y0, label: labels[row * cols + col] })
    }
  }
  return cells
}

function subCells(cell) {
  var out = []
  for (var i = 0; i < 9; i++) {
    var col = i % 3, row = Math.floor(i / 3)
    var x0 = cell.x + cell.w * col / 3, y0 = cell.y + cell.h * row / 3
    out.push({ x: x0, y: y0, w: cell.w / 3, h: cell.h / 3, label: SUB_KEYS[i] })
  }
  return out
}

function center(r) {
  return { x: Math.round(r.x + r.w / 2), y: Math.round(r.y + r.h / 2) }
}

function parseAreas(line) {
  var data
  try { data = JSON.parse(line) } catch (e) { return { areas: [], selected: -1, error: "failed" } }
  if (!data || typeof data !== "object") return { areas: [], selected: -1, error: "failed" }
  var win = rect(data.window)
  var raw = Array.isArray(data.areas) ? data.areas.slice(0, 9) : []
  var areas = []
  for (var i = 0; i < raw.length; i++) {
    var r = rect(raw[i])
    if (!r) continue
    r.axis = raw[i].axis === "vertical" || raw[i].axis === "horizontal" ? raw[i].axis : "both"
    areas.push(r)
  }
  if (areas.length === 0 && win) {
    win.axis = "both"
    areas.push(win)
  }
  for (var j = 0; j < areas.length; j++) areas[j].label = String(j + 1)
  if (areas.length === 0) {
    var known = { "no focused window": "noWindow" }
    return { areas: [], selected: -1, error: known[data.error] || "failed" }
  }
  var p = data.pointer || {}
  var best = 0, bestSize = -1
  for (var k = 0; k < areas.length; k++) {
    var a = areas[k]
    if (isFinite(p.x) && isFinite(p.y) && p.x >= a.x && p.x < a.x + a.w && p.y >= a.y && p.y < a.y + a.h) {
      if (bestSize < 0 || a.w * a.h < bestSize) {
        best = k
        bestSize = a.w * a.h
      }
    }
  }
  var address = data.window && /^0x[0-9a-f]+$/.test(String(data.window.address)) ? String(data.window.address) : ""
  return { areas: areas, selected: best, error: "", address: address }
}

function search(items, query) {
  var q = String(query || "").toLowerCase().trim()
  if (!q) return []
  var words = q.split(/\s+/)
  var found = []
  for (var i = 0; i < items.length; i++) {
    var name = String(items[i].name || "").toLowerCase()
    if (!name) continue
    var ok = true
    for (var w = 0; w < words.length; w++) {
      if (name.indexOf(words[w]) < 0) { ok = false; break }
    }
    if (!ok) continue
    var at = name.indexOf(q)
    var score = name === q ? 0 : at === 0 ? 1 : at > 0 && /[^a-z0-9]/.test(name.charAt(at - 1)) ? 2 : at > 0 ? 3 : 4
    found.push({ item: items[i], score: score })
  }
  found.sort(function(a, b) {
    if (a.score !== b.score) return a.score - b.score
    if (Math.abs(a.item.y - b.item.y) > 4) return a.item.y - b.item.y
    return a.item.x - b.item.x
  })
  var out = []
  for (var k = 0; k < found.length && k < 200; k++) out.push(found[k].item)
  return out
}
