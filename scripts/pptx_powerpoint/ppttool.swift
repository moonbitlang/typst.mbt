// Helpers of scripts/pptx_powerpoint.sh (macOS only), compiled once with
// swiftc. All lengths are in points, y from the page's top.
//
//   ppttool clip <out.pdf>
//       Write the pasteboard's PDF (what PowerPoint's `copy object slide`
//       puts there) to <out.pdf>. Fails when the pasteboard holds none.
//   ppttool clip-clear
//       Empty the pasteboard.
//   ppttool clip-save <file.plist> / clip-restore <file.plist>
//       Save the pasteboard's items, every type of each, and put them back.
//   ppttool pages <pdf>
//       Print the page count and each page's size.
//   ppttool bands <pdf> [<page> [<x0> <x1>]]
//       Print the vertical ink bands of each page (or of <page>, 1-based),
//       within <x0>..<x1> if given: "page N: y0-y1 y0-y1 ...".
//   ppttool compare <typst.pdf> <page> <powerpoint.pdf> <tol> <xtol> [<x0> <x1>]
//       Align the ink bands of Typst's page with those of PowerPoint's
//       slide (page 1 of its PDF) and report the offsets of their top and
//       bottom (against <tol>) and of their leftmost and rightmost ink
//       (against <xtol>). Prints one summary line, "pass ..." or
//       "differ ...", then a line per band, offsets over a tolerance
//       marked "!".
//   ppttool png <pdf> <page> <out.png> <width>
//       Rasterise a page to a PNG <width> pixels wide.
//   ppttool pair <out.png> <left.png> <right.png> [<left> <right>]...
//       Stack pairs of PNGs side by side, one pair per row.
//   ppttool fontmetrics <family or /path/to/font[#index]>...
//       CoreText's ascent, descent and leading at 1em, and the OS/2 and
//       hhea metrics, for comparing with what a viewer does.
import AppKit
import CoreText
import Foundation
import PDFKit

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(("ppttool: " + message + "\n").data(using: .utf8)!)
  exit(2)
}

// A page keeps only a weak reference to its document: keep them all.
var openDocs: [PDFDocument] = []

func openPDF(_ path: String) -> PDFDocument {
  guard let doc = PDFDocument(url: URL(fileURLWithPath: path)) else { fail("cannot read \(path)") }
  openDocs.append(doc)
  return doc
}

func page(_ doc: PDFDocument, _ index: Int) -> PDFPage {
  guard index >= 1, let p = doc.page(at: index - 1) else { fail("no page \(index)") }
  return p
}

/// Draws a page on white at `scale` pixels per point.
func render(_ page: PDFPage, scale k: CGFloat) -> NSBitmapImageRep {
  let box = page.bounds(for: .mediaBox)
  let w = Int((box.width * k).rounded()), h = Int((box.height * k).rounded())
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  let ctx = NSGraphicsContext(bitmapImageRep: rep)!
  NSGraphicsContext.current = ctx
  NSColor.white.setFill()
  NSRect(x: 0, y: 0, width: w, height: h).fill()
  ctx.cgContext.scaleBy(x: k, y: k)
  page.draw(with: .mediaBox, to: ctx.cgContext)
  NSGraphicsContext.restoreGraphicsState()
  return rep
}

struct Band {
  var top: Double
  var bottom: Double
  /// The leftmost and rightmost ink of the band's rows.
  var left: Double
  var right: Double
  var text: String { String(format: "%.1f-%.1f", top, bottom) }
}

/// The runs of rows holding ink (a pixel darker than mid grey), in points
/// from the top, within x0..x1 (points). Gaps under 0.5pt join. Vertical
/// rules (ink at most 1.5pt wide and at least 15pt tall, such as a table's
/// column borders) are left out, as they would join every row they cross.
/// So are glyphs that thin and tall (a `|` or a bracket of 20pt and more),
/// on both sides alike: their line's band is that of its other ink.
func bands(_ page: PDFPage, x0: Double? = nil, x1: Double? = nil) -> [Band] {
  let k = 8.0
  let rep = render(page, scale: CGFloat(k))
  let w = rep.pixelsWide, h = rep.pixelsHigh
  let lo = max(0, x0.map { Int($0 * k) } ?? 0)
  let hi = max(lo, min(w, x1.map { Int($0 * k) } ?? w))
  let data = rep.bitmapData!, stride = rep.bytesPerRow
  var dark = [Bool](repeating: false, count: w * h)
  for y in 0..<h {
    for x in lo..<hi {
      let o = y * stride + x * 4
      dark[y * w + x] = Int(data[o]) + Int(data[o + 1]) + Int(data[o + 2]) < 384
    }
  }
  // Clearing waits until every column is measured, so a column of a rule
  // still sees its neighbours when it measures the rule's width.
  let thin = Int(1.5 * k), tall = Int(15 * k)
  var rule: [Int] = []
  for x in lo..<hi {
    var y = 0
    while y < h {
      guard dark[y * w + x] else { y += 1; continue }
      var e = y
      while e + 1 < h && dark[(e + 1) * w + x] { e += 1 }
      if e - y + 1 >= tall {
        for yy in y...e {
          var l = x, r = x
          while l > lo && dark[yy * w + l - 1] && x - l < thin { l -= 1 }
          while r + 1 < hi && dark[yy * w + r + 1] && r - x < thin { r += 1 }
          if r - l + 1 <= thin { rule.append(yy * w + x) }
        }
      }
      y = e + 1
    }
  }
  for i in rule { dark[i] = false }
  // Each row's leftmost and rightmost ink, or nil.
  var rows = [(Int, Int)?](repeating: nil, count: h)
  for y in 0..<h {
    guard let l = (lo..<hi).first(where: { dark[y * w + $0] }) else { continue }
    rows[y] = (l, (lo..<hi).last(where: { dark[y * w + $0] })!)
  }
  var out: [(top: Int, bottom: Int, left: Int, right: Int)] = []
  for y in 0..<h {
    guard let (l, r) = rows[y] else { continue }
    if let last = out.last, Double(y - last.bottom) < 0.5 * k {
      out[out.count - 1].bottom = y
      out[out.count - 1].left = min(last.left, l)
      out[out.count - 1].right = max(last.right, r)
    } else {
      out.append((y, y, l, r))
    }
  }
  return out.map {
    Band(top: Double($0.top) / k, bottom: Double($0.bottom + 1) / k, left: Double($0.left) / k, right: Double($0.right + 1) / k)
  }
}

/// Aligns two band lists in order (Needleman-Wunsch): matching costs the
/// larger of the edges' offsets, leaving a band out costs `gap`. Returns
/// pairs of indices, nil on the side that has no band.
func align(_ a: [Band], _ b: [Band], gap: Double) -> [(Int?, Int?)] {
  let n = a.count, m = b.count
  func cost(_ i: Int, _ j: Int) -> Double {
    max(abs(a[i].top - b[j].top), abs(a[i].bottom - b[j].bottom))
  }
  var d = [[Double]](repeating: [Double](repeating: 0, count: m + 1), count: n + 1)
  for i in 0...n { d[i][0] = Double(i) * gap }
  for j in 0...m { d[0][j] = Double(j) * gap }
  if n > 0 && m > 0 {
    for i in 1...n {
      for j in 1...m {
        d[i][j] = min(d[i - 1][j - 1] + cost(i - 1, j - 1), d[i - 1][j] + gap, d[i][j - 1] + gap)
      }
    }
  }
  var out: [(Int?, Int?)] = []
  var i = n, j = m
  while i > 0 || j > 0 {
    if i > 0 && j > 0 && d[i][j] == d[i - 1][j - 1] + cost(i - 1, j - 1) {
      out.append((i - 1, j - 1)); i -= 1; j -= 1
    } else if i > 0 && d[i][j] == d[i - 1][j] + gap {
      out.append((i - 1, nil)); i -= 1
    } else {
      out.append((nil, j - 1)); j -= 1
    }
  }
  return out.reversed()
}

func compare(_ args: [String]) {
  guard args.count == 5 || args.count == 7 else {
    fail("compare <typst.pdf> <page> <powerpoint.pdf> <tol> <xtol> [<x0> <x1>]")
  }
  let typstPage = page(openPDF(args[0]), Int(args[1])!)
  let pptPage = page(openPDF(args[2]), 1)
  let tol = Double(args[3])!, xtol = Double(args[4])!
  let x0 = args.count == 7 ? Double(args[5])! : nil
  let x1 = args.count == 7 ? Double(args[6])! : nil
  let tb = typstPage.bounds(for: .mediaBox), pb = pptPage.bounds(for: .mediaBox)
  // PowerPoint's slide size is in EMU, so the sizes may differ by a hair.
  if abs(tb.width - pb.width) > 1 || abs(tb.height - pb.height) > 1 {
    print(String(format: "differ size %.1fx%.1f vs %.1fx%.1f", tb.width, tb.height, pb.width, pb.height))
    return
  }
  let a = bands(typstPage, x0: x0, x1: x1), b = bands(pptPage, x0: x0, x1: x1)
  // A band left out costs as much as a match 4pt off: a pair further off
  // than two of those (8pt) is reported as two unmatched bands.
  let pairs = align(a, b, gap: 4)
  var worst = 0.0, xworst = 0.0, unmatched = 0, over = 0, xover = 0
  var lines: [String] = []
  for (i, j) in pairs {
    switch (i, j) {
    case let (i?, j?):
      let dt = b[j].top - a[i].top, db = b[j].bottom - a[i].bottom
      let dl = b[j].left - a[i].left, dr = b[j].right - a[i].right
      let off = max(abs(dt), abs(db)), xoff = max(abs(dl), abs(dr))
      worst = max(worst, off)
      xworst = max(xworst, xoff)
      if off > tol { over += 1 }
      if xoff > xtol { xover += 1 }
      lines.append(
        String(
          format: "  %@ %-12@ %-12@ top %+5.1f bottom %+5.1f  %@ left %+6.1f right %+6.1f", off > tol ? "!" : " ",
          a[i].text, b[j].text, dt, db, xoff > xtol ? "!" : " ", dl, dr))
    case let (i?, nil):
      unmatched += 1
      lines.append(String(format: "  ! %-12@ %-12@ only in Typst", a[i].text, "-"))
    case let (nil, j?):
      unmatched += 1
      lines.append(String(format: "  ! %-12@ %-12@ only in PowerPoint", "-", b[j].text))
    default: break
    }
  }
  let status = over == 0 && unmatched == 0 && xover == 0 ? "pass" : "differ"
  var summary = String(format: "%@ bands %d/%d y %.1fpt x %.1fpt", status, a.count, b.count, worst, xworst)
  if over > 0 { summary += " y-over \(over)" }
  if xover > 0 { summary += " x-over \(xover)" }
  if unmatched > 0 { summary += " unmatched \(unmatched)" }
  print(summary)
  print("  typst        powerpoint")
  for l in lines { print(l) }
}

func clip(_ out: String) {
  let pb = NSPasteboard.general
  for t in [NSPasteboard.PasteboardType.pdf, NSPasteboard.PasteboardType("com.adobe.pdf")] {
    if let d = pb.data(forType: t) {
      do { try d.write(to: URL(fileURLWithPath: out)) } catch { fail("cannot write \(out): \(error)") }
      return
    }
  }
  fail("no PDF on the pasteboard (types: \((pb.types ?? []).map { $0.rawValue }.joined(separator: " ")))")
}

func clipSave(_ path: String) {
  let items = (NSPasteboard.general.pasteboardItems ?? []).map { item in
    var types: [String: Data] = [:]
    for t in item.types { if let d = item.data(forType: t) { types[t.rawValue] = d } }
    return types
  }
  do {
    let data = try PropertyListSerialization.data(fromPropertyList: items, format: .binary, options: 0)
    try data.write(to: URL(fileURLWithPath: path))
  } catch { fail("cannot save the pasteboard to \(path): \(error)") }
}

func clipRestore(_ path: String) {
  guard let data = FileManager.default.contents(atPath: path),
    let items = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Data]]
  else { fail("cannot read \(path)") }
  let pb = NSPasteboard.general
  pb.clearContents()
  let restored = items.map { types -> NSPasteboardItem in
    let item = NSPasteboardItem()
    for (t, d) in types { item.setData(d, forType: NSPasteboard.PasteboardType(t)) }
    return item
  }
  if !restored.isEmpty && !pb.writeObjects(restored) { fail("cannot restore the pasteboard") }
}

func writePNG(_ rep: NSBitmapImageRep, _ path: String) {
  do { try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path)) } catch {
    fail("cannot write \(path): \(error)")
  }
}

func png(_ args: [String]) {
  let p = page(openPDF(args[0]), Int(args[1])!)
  let width = Double(args[3])!
  writePNG(render(p, scale: CGFloat(width / p.bounds(for: .mediaBox).width)), args[2])
}

func pair(_ args: [String]) {
  var images: [(NSImage, NSImage)] = []
  var i = 1
  while i + 1 < args.count {
    guard let l = NSImage(contentsOfFile: args[i]), let r = NSImage(contentsOfFile: args[i + 1]) else {
      fail("cannot read \(args[i]) or \(args[i + 1])")
    }
    images.append((l, r))
    i += 2
  }
  guard let first = images.first?.0 else { fail("pair <out.png> <left.png> <right.png>...") }
  let w: CGFloat = 640, h = (w * first.size.height / first.size.width).rounded(), gap: CGFloat = 12
  let W = 2 * w + 3 * gap, H = CGFloat(images.count) * (h + gap) + gap
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  NSColor(white: 0.55, alpha: 1).setFill()
  NSRect(x: 0, y: 0, width: W, height: H).fill()
  for (k, p) in images.enumerated() {
    let y = H - CGFloat(k + 1) * (h + gap)
    p.0.draw(in: NSRect(x: gap, y: y, width: w, height: h))
    p.1.draw(in: NSRect(x: 2 * gap + w, y: y, width: w, height: h))
  }
  NSGraphicsContext.restoreGraphicsState()
  writePNG(rep, args[0])
}

func fontmetrics(_ names: [String]) {
  for name in names {
    var f = CTFontCreateWithName(name as CFString, 1000, nil)
    if name.hasPrefix("/") {
      let parts = name.split(separator: "#")
      guard
        let descs = CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: String(parts[0])) as CFURL)
          as? [CTFontDescriptor], !descs.isEmpty
      else { fail("no font in \(parts[0])") }
      f = CTFontCreateWithFontDescriptor(descs[parts.count > 1 ? Int(parts[1])! : 0], 1000, nil)
    }
    var line = String(
      format: "%@ (%@): ct asc %.3f desc %.3f lead %.3f", name, CTFontCopyPostScriptName(f) as String,
      CTFontGetAscent(f) / 1000, CTFontGetDescent(f) / 1000, CTFontGetLeading(f) / 1000)
    let upm = Double(CTFontGetUnitsPerEm(f))
    if let os2 = CTFontCopyTable(f, CTFontTableTag(kCTFontTableOS2), []) as Data? {
      func i16(_ o: Int) -> Double { Double(Int16(bitPattern: UInt16(os2[o]) << 8 | UInt16(os2[o + 1]))) }
      func u16(_ o: Int) -> Double { Double(UInt16(os2[o]) << 8 | UInt16(os2[o + 1])) }
      line += String(
        format: " | typo %.3f %.3f %.3f win %.3f %.3f fsSel %d", i16(68) / upm, i16(70) / upm, i16(72) / upm,
        u16(74) / upm, u16(76) / upm, Int(u16(62)))
    }
    if let hhea = CTFontCopyTable(f, CTFontTableTag(kCTFontTableHhea), []) as Data? {
      func i16(_ o: Int) -> Double { Double(Int16(bitPattern: UInt16(hhea[o]) << 8 | UInt16(hhea[o + 1]))) }
      line += String(format: " | hhea %.3f %.3f %.3f", i16(4) / upm, i16(6) / upm, i16(8) / upm)
    }
    print(line)
  }
}

let argv = Array(CommandLine.arguments.dropFirst())
guard let command = argv.first else { fail("usage: ppttool clip|clip-clear|clip-save|clip-restore|pages|bands|compare|png|pair|fontmetrics ...") }
let rest = Array(argv.dropFirst())
switch command {
case "clip":
  guard rest.count == 1 else { fail("clip <out.pdf>") }
  clip(rest[0])
case "clip-clear": NSPasteboard.general.clearContents()
case "clip-save":
  guard rest.count == 1 else { fail("clip-save <file.plist>") }
  clipSave(rest[0])
case "clip-restore":
  guard rest.count == 1 else { fail("clip-restore <file.plist>") }
  clipRestore(rest[0])
case "pages":
  let doc = openPDF(rest[0])
  for i in 0..<doc.pageCount {
    let b = doc.page(at: i)!.bounds(for: .mediaBox)
    print(String(format: "page %d: %.2f x %.2f", i + 1, b.width, b.height))
  }
case "bands":
  let doc = openPDF(rest[0])
  let only = rest.count > 1 ? Int(rest[1])! : nil
  let x0 = rest.count > 3 ? Double(rest[2])! : nil, x1 = rest.count > 3 ? Double(rest[3])! : nil
  for i in 1...max(doc.pageCount, 1) where only == nil || only == i {
    print("page \(i): " + bands(page(doc, i), x0: x0, x1: x1).map { $0.text }.joined(separator: " "))
  }
case "compare": compare(rest)
case "png":
  guard rest.count == 4 else { fail("png <pdf> <page> <out.png> <width>") }
  png(rest)
case "pair": pair(rest)
case "fontmetrics": fontmetrics(rest)
default: fail("unknown command \(command)")
}
