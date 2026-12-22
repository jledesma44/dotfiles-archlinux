.pragma library

var ALPHABET = "asdfghjklqwertyuiopzxcvbnm"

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

function parse(line) {
  var data
  try { data = JSON.parse(line) } catch (e) { return { error: "failed" } }
  if (!data || typeof data !== "object") return { error: "failed" }
  if (data.error) {
    var known = { "no focused window": "noWindow", "not accessible": "notAccessible", "no accessible window": "notAccessible" }
    return { error: known[data.error] || "failed" }
  }
  var raw = Array.isArray(data.items) ? data.items.slice(0, 600) : []
  var items = []
  for (var i = 0; i < raw.length; i++) {
    var it = raw[i]
    if (!it || !isFinite(it.x) || !isFinite(it.y) || !isFinite(it.w) || !isFinite(it.h)) continue
    items.push({ index: i, x: it.x, y: it.y, w: it.w, h: it.h })
  }
  items.sort(function(a, b) {
    var rowA = Math.round((a.y + a.h / 2) / 12), rowB = Math.round((b.y + b.h / 2) / 12)
    return rowA !== rowB ? rowA - rowB : a.x - b.x
  })
  var labels = make(items.length)
  for (var j = 0; j < items.length; j++) items[j].label = labels[j]
  return { items: items, error: items.length ? "" : "noItems" }
}
