#!/usr/bin/env swift
// Renders TagOut's icon: red LOTO tag (SF Symbol) on dark rounded tile.
// Usage: swift scripts/make-icon.swift <output.iconset>
import AppKit

let outDir = CommandLine.arguments.dropFirst().first ?? "assets/TagOut.iconset"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func tile(_ size: Int) -> NSImage {
  let img = NSImage(size: NSSize(width: size, height: size))
  img.lockFocus()
  let rect = NSRect(x: 0, y: 0, width: size, height: size)
  // Dark tile, rounded.
  let bg = NSBezierPath(roundedRect: rect, xRadius: CGFloat(size) * 0.225, yRadius: CGFloat(size) * 0.225)
  NSColor(red: 0.13, green: 0.13, blue: 0.15, alpha: 1).setFill()
  bg.fill()
  // Red tag glyph centered.
  if let sym = NSImage(systemSymbolName: "tag.fill", accessibilityDescription: nil) {
    sym.isTemplate = false
    let s = CGFloat(size) * 0.56
    let r = NSRect(x: (CGFloat(size) - s) / 2, y: (CGFloat(size) - s) / 2, width: s, height: s)
    NSColor(red: 0.95, green: 0.27, blue: 0.23, alpha: 1).set()
    sym.draw(in: r)
  }
  img.unlockFocus()
  return img
}

for size in [16, 32, 128, 256, 512] {
  for scale in (size <= 32 ? [1, 2] : [1]) {
    let px = size * scale
    let img = tile(px)
    guard let tiff = img.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else { continue }
    let name = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
    try? png.write(to: URL(fileURLWithPath: outDir + "/" + name))
    print("wrote \(name)")
  }
}
