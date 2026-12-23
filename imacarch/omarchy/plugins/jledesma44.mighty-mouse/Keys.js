.pragma library

var PUNCTUATION = {
  0x3b: "SEMICOLON", 0x3a: "SEMICOLON",
  0x2c: "COMMA", 0x3c: "COMMA",
  0x2e: "PERIOD", 0x3e: "PERIOD",
  0x2f: "SLASH", 0x3f: "SLASH",
  0x27: "APOSTROPHE", 0x22: "APOSTROPHE",
  0x5b: "BRACKETLEFT", 0x7b: "BRACKETLEFT",
  0x5d: "BRACKETRIGHT", 0x7d: "BRACKETRIGHT",
  0x2d: "MINUS", 0x5f: "MINUS",
  0x3d: "EQUAL", 0x2b: "EQUAL",
  0x60: "GRAVE", 0x7e: "GRAVE",
  0x5c: "BACKSLASH", 0x7c: "BACKSLASH",
  0x20: "SPACE"
}

var SHIFTED_DIGITS = { 0x21: "1", 0x40: "2", 0x23: "3", 0x24: "4", 0x25: "5", 0x5e: "6", 0x26: "7", 0x2a: "8", 0x28: "9", 0x29: "0" }

var SYMBOLS = {
  SEMICOLON: ";", COMMA: ",", PERIOD: ".", SLASH: "/", APOSTROPHE: "'", BRACKETLEFT: "[",
  BRACKETRIGHT: "]", MINUS: "-", EQUAL: "=", GRAVE: "`", BACKSLASH: "\\", SPACE: "Space"
}

var MOD_NAMES = { SUPER: "Super", CTRL: "Ctrl", ALT: "Alt", SHIFT: "Shift" }

var META = 0x10000000, CTRL = 0x04000000, ALT = 0x08000000, SHIFT = 0x02000000

function keyName(key) {
  if (key >= 0x41 && key <= 0x5a) return String.fromCharCode(key)
  if (key >= 0x30 && key <= 0x39) return String.fromCharCode(key)
  if (key >= 0x01000030 && key <= 0x0100003b) return "F" + (key - 0x01000030 + 1)
  if (PUNCTUATION[key] !== undefined) return PUNCTUATION[key]
  if (SHIFTED_DIGITS[key] !== undefined) return SHIFTED_DIGITS[key]
  return null
}

function combo(key, modifiers) {
  var name = keyName(key)
  if (name === null) return null
  var mods = []
  if (modifiers & META) mods.push("SUPER")
  if (modifiers & CTRL) mods.push("CTRL")
  if (modifiers & ALT) mods.push("ALT")
  if (mods.length === 0) return ""
  if (modifiers & SHIFT) mods.push("SHIFT")
  return mods.concat([name]).join(" + ")
}

function pretty(keybind) {
  return String(keybind || "").split(" + ").map(function(part) {
    return MOD_NAMES[part] || SYMBOLS[part] || part
  }).join(" + ")
}
