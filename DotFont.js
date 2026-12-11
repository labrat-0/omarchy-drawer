.pragma library

// A small dot-matrix alphabet: capitals, digits and common punctuation, five
// rows tall and three columns wide (M, N and W are wider). Original work for
// this plugin, released with it under the MIT license.
// Each glyph is its rows from top to bottom; "X" is a lit dot.
var GLYPHS = {
  "A": [".X.", "X.X", "XXX", "X.X", "X.X"],
  "B": ["XX.", "X.X", "XX.", "X.X", "XX."],
  "C": [".XX", "X..", "X..", "X..", ".XX"],
  "D": ["XX.", "X.X", "X.X", "X.X", "XX."],
  "E": ["XXX", "X..", "XX.", "X..", "XXX"],
  "F": ["XXX", "X..", "XX.", "X..", "X.."],
  "G": [".XX", "X..", "X.X", "X.X", ".XX"],
  "H": ["X.X", "X.X", "XXX", "X.X", "X.X"],
  "I": ["XXX", ".X.", ".X.", ".X.", "XXX"],
  "J": ["..X", "..X", "..X", "X.X", ".X."],
  "K": ["X.X", "X.X", "XX.", "X.X", "X.X"],
  "L": ["X..", "X..", "X..", "X..", "XXX"],
  "M": ["X...X", "XX.XX", "X.X.X", "X...X", "X...X"],
  "N": ["X..X", "XX.X", "X.XX", "X..X", "X..X"],
  "O": [".X.", "X.X", "X.X", "X.X", ".X."],
  "P": ["XX.", "X.X", "XX.", "X..", "X.."],
  "Q": [".X.", "X.X", "X.X", "XX.", ".XX"],
  "R": ["XX.", "X.X", "XX.", "X.X", "X.X"],
  "S": [".XX", "X..", ".X.", "..X", "XX."],
  "T": ["XXX", ".X.", ".X.", ".X.", ".X."],
  "U": ["X.X", "X.X", "X.X", "X.X", "XXX"],
  "V": ["X.X", "X.X", "X.X", "X.X", ".X."],
  "W": ["X...X", "X...X", "X.X.X", "XX.XX", "X...X"],
  "X": ["X.X", "X.X", ".X.", "X.X", "X.X"],
  "Y": ["X.X", "X.X", ".X.", ".X.", ".X."],
  "Z": ["XXX", "..X", ".X.", "X..", "XXX"],
  "0": ["XXX", "X.X", "X.X", "X.X", "XXX"],
  "1": [".X.", "XX.", ".X.", ".X.", "XXX"],
  "2": ["XX.", "..X", ".X.", "X..", "XXX"],
  "3": ["XX.", "..X", ".X.", "..X", "XX."],
  "4": ["X.X", "X.X", "XXX", "..X", "..X"],
  "5": ["XXX", "X..", "XX.", "..X", "XX."],
  "6": [".XX", "X..", "XXX", "X.X", "XXX"],
  "7": ["XXX", "..X", ".X.", ".X.", ".X."],
  "8": ["XXX", "X.X", "XXX", "X.X", "XXX"],
  "9": ["XXX", "X.X", "XXX", "..X", "XX."],
  ".": [".", ".", ".", ".", "X"],
  ",": [".", ".", ".", "X", "X"],
  ":": [".", "X", ".", "X", "."],
  "-": ["...", "...", "XXX", "...", "..."],
  "_": ["...", "...", "...", "...", "XXX"],
  "+": ["...", ".X.", "XXX", ".X.", "..."],
  "/": ["..X", "..X", ".X.", "X..", "X.."],
  "'": ["X", "X", ".", ".", "."],
  "!": ["X", "X", "X", ".", "X"],
  "?": ["XX.", "..X", ".X.", "...", ".X."],
  "&": [".X.", "X.X", ".X.", "X.X", ".XX"],
  "(": [".X", "X.", "X.", "X.", ".X"],
  ")": ["X.", ".X", ".X", ".X", "X."],
  "#": ["X.X", "XXX", "X.X", "XXX", "X.X"],
  "·": [".", ".", "X", ".", "."]
}

var ROWS = 5
var WORD_GAP = 2

// Lay `text` out as lit cells: { cols, cells: [[col, row], ...] }, or null if
// it has a character the alphabet lacks (the caller then uses a normal font).
// With maxCols > 0, text that is too wide is cut and ends in "..".
function layout(text, maxCols) {
  var upper = String(text).toUpperCase()
  var items = []
  for (var i = 0; i < upper.length; i++) {
    var ch = upper.charAt(i)
    if (ch === " ") { items.push({ ch: ch, w: WORD_GAP, rows: null }); continue }
    var rows = GLYPHS[ch]
    if (!rows) return null
    items.push({ ch: ch, w: rows[0].length, rows: rows })
  }
  var width = function(list) {
    var w = 0
    for (var k = 0; k < list.length; k++) w += list[k].w + (k > 0 ? 1 : 0)
    return w
  }
  if (maxCols > 0 && width(items) > maxCols) {
    var dots = [{ ch: ".", w: 1, rows: GLYPHS["."] }, { ch: ".", w: 1, rows: GLYPHS["."] }]
    while (items.length > 0 && width(items.concat(dots)) > maxCols) items.pop()
    while (items.length > 0 && items[items.length - 1].ch === " ") items.pop()
    items = items.concat(dots)
  }
  var cells = []
  var x = 0
  for (var j = 0; j < items.length; j++) {
    var it = items[j]
    if (it.rows) {
      for (var r = 0; r < ROWS; r++)
        for (var c = 0; c < it.w; c++) if (it.rows[r].charAt(c) === "X") cells.push([x + c, r])
    }
    x += it.w + 1
  }
  return { cols: Math.max(0, x - 1), cells: cells }
}
