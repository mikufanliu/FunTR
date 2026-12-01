// ArknightsModuleRenderer.swift — Pure Arknights Operator Module Showcase Carousel (1920 × 480)
//
// A clean, standalone Arknights editorial gallery view (no AI telemetry or top header clutter):
//   · Smooth continuous or paged horizontal carousel of authentic PRTS Operator Module blocks
//   · Supports user-selected operator module subsets & scroll speed via Settings / UserDefaults
//   · Exact Hypergryph Mountain Contour light-gallery card aesthetic:
//     - Crisp 3D relic illustration (`equipImage`) over soft cool-grey upper card canvas
//     - Top-right frosted module badge (`CSR X`, `TAC Δ`, `DEC X`, `GUA Y`, etc.)
//     - Overlapping rounded-square operator avatar (`avatarImage`)
//     - Pure white bottom bar with black profession square, sub-branch glyph, module title & operator name
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsModuleRenderer {
    private var scrollOffsetPx: Double = 0.0
    private var lastRenderTime: Double = 0.0

    // User-configurable enabled module IDs (empty = all 16 enabled) and scroll speed multiplier
    static var enabledModuleIDs: Set<String> {
        get {
            guard let arr = UserDefaults.standard.stringArray(forKey: "arknightsEnabledModules"),
                  !arr.isEmpty else {
                return Set(ArknightsModuleAsset.modules.map(\.id))
            }
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: "arknightsEnabledModules")
        }
    }

    static var scrollSpeedPtsPerSec: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsModuleScrollSpeed") == nil {
                return 42.0
            }
            return UserDefaults.standard.double(forKey: "arknightsModuleScrollSpeed")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsModuleScrollSpeed")
        }
    }

    func draw(_ ctx: CGContext, time: Double, reducedMotion: Bool) {
        let dt: Double
        if lastRenderTime == 0 || time < lastRenderTime {
            dt = 0.0
        } else {
            dt = min(0.25, time - lastRenderTime)
        }
        lastRenderTime = time

        let enabledSet = Self.enabledModuleIDs
        let filtered = ArknightsModuleAsset.modules.filter { enabledSet.contains($0.id) }
        let activeModules = filtered.isEmpty ? ArknightsModuleAsset.modules : filtered

        // 1. Clean Arknights Light Editorial Gallery Background (#EAECEF -> #DDE0E5)
        drawGalleryBackground(ctx, time: time)

        // Card geometry: 4 full cards visible across 1920px with smooth infinite wrap-around
        let cardW: CGFloat = 444.0
        let cardH: CGFloat = 436.0
        let gapX: CGFloat = 26.0
        let pitch: Double = Double(cardW + gapX)
        let totalCycleWidth = pitch * Double(activeModules.count)

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if activeModules.count > 4 && speed > 0.1 {
            scrollOffsetPx = (scrollOffsetPx + dt * speed).truncatingRemainder(dividingBy: totalCycleWidth)
        } else if activeModules.count <= 4 {
            scrollOffsetPx = 0.0
        }

        let cardY: CGFloat = 22.0
        let leftMargin: Double = 28.0

        // Render visible cards across [0, 1920]
        let visibleSlots = min(6, activeModules.count + 2)
        let firstSlot = Int(floor(scrollOffsetPx / pitch))
        let subOffset = scrollOffsetPx - Double(firstSlot) * pitch

        for slot in 0..<visibleSlots {
            let itemIdx = (firstSlot + slot) % activeModules.count
            let drawX = CGFloat(leftMargin + Double(slot) * pitch - subOffset)
            if drawX > 1940 || drawX + cardW < -20 {
                continue
            }
            let item = activeModules[itemIdx]
            let cardRect = CGRect(x: drawX, y: cardY, width: cardW, height: cardH)
            drawModuleCard(ctx, item: item, rect: cardRect, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - 1. Clean Arknights Light Gallery Backdrop

    private func drawGalleryBackground(_ ctx: CGContext, time: Double) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        let topCol = CGColor(red: 0.922, green: 0.929, blue: 0.941, alpha: 1.0)
        let botCol = CGColor(red: 0.867, green: 0.878, blue: 0.898, alpha: 1.0)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [topCol, botCol] as CFArray,
                                 locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: 0, y: 480),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else {
            ctx.setFillColor(topCol)
            ctx.fill(fullRect)
        }

        // Subtle Mountain Contour diagonal architectural slashes in the background
        let slashCol1 = CGColor(red: 0.835, green: 0.847, blue: 0.867, alpha: 0.65)
        let slashCol2 = CGColor(red: 0.851, green: 0.863, blue: 0.882, alpha: 0.55)

        let p1 = CGMutablePath()
        p1.move(to: CGPoint(x: 1180, y: 0))
        p1.addLine(to: CGPoint(x: 1440, y: 0))
        p1.addLine(to: CGPoint(x: 1160, y: 480))
        p1.addLine(to: CGPoint(x: 900, y: 480))
        p1.closeSubpath()
        ctx.setFillColor(slashCol1)
        ctx.addPath(p1)
        ctx.fillPath()

        let p2 = CGMutablePath()
        p2.move(to: CGPoint(x: 1510, y: 0))
        p2.addLine(to: CGPoint(x: 1595, y: 0))
        p2.addLine(to: CGPoint(x: 1315, y: 480))
        p2.addLine(to: CGPoint(x: 1230, y: 480))
        p2.closeSubpath()
        ctx.setFillColor(slashCol2)
        ctx.addPath(p2)
        ctx.fillPath()
    }

    // MARK: - 2. Single Operator Module Card (Exact Arknights Module Showcase Layout)

    private func drawModuleCard(_ ctx: CGContext, item: ArknightsModuleAsset.ModuleItem,
                                rect: CGRect, time: Double, reducedMotion: Bool) {
        let cornerRadius: CGFloat = 10.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

        // Soft gallery drop shadow
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 5), blur: 12,
                      color: CGColor(red: 0.45, green: 0.48, blue: 0.53, alpha: 0.28))
        ctx.setFillColor(CGColor(red: 0.961, green: 0.965, blue: 0.973, alpha: 1.0))
        ctx.addPath(cardPath)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        // Upper canvas (cool off-white #F5F6F8, height = 348)
        let upperH: CGFloat = 348.0
        let upperRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: upperH)
        let upperTop = CGColor(red: 0.965, green: 0.969, blue: 0.976, alpha: 1.0)
        let upperBot = CGColor(red: 0.929, green: 0.937, blue: 0.949, alpha: 1.0)
        if let ug = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [upperTop, upperBot] as CFArray,
                               locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(ug,
                                   start: CGPoint(x: upperRect.midX, y: upperRect.minY),
                                   end: CGPoint(x: upperRect.midX, y: upperRect.maxY),
                                   options: [])
        }

        let accentCol = CGColor(red: item.accentRGB.r, green: item.accentRGB.g, blue: item.accentRGB.b, alpha: 1.0)
        let faintAccent = CGColor(red: item.accentRGB.r, green: item.accentRGB.g, blue: item.accentRGB.b, alpha: 0.08)

        // Subtle geometric watermark ring behind the relic art
        let ringRect = CGRect(x: rect.minX + 26, y: rect.minY + 22, width: 292, height: 292)
        ctx.setFillColor(faintAccent)
        ctx.fillEllipse(in: ringRect)

        // Gentle floating breath on the 3D module relic illustration (`equipImage`)
        let floatY: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 1.8 + Double(item.id.hashValue % 17)) * 3.0)
        let equipDrawRect = CGRect(x: rect.minX + 14, y: rect.minY - 6 + floatY, width: 356, height: 356)
        drawCGImage(ctx, item.equipImage, in: equipDrawRect)

        // Top-Right Frosted Grey Module Type Badge (`CSR X`, `TAC Δ`, `DEC X`, `GUA Y`)
        let badgeRect = CGRect(x: rect.maxX - 88, y: rect.minY + 16, width: 72, height: 70)
        let badgePath = CGPath(roundedRect: badgeRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.setFillColor(CGColor(red: 0.645, green: 0.659, blue: 0.678, alpha: 0.92))
        ctx.addPath(badgePath)
        ctx.fillPath()

        drawModuleTypeEmblem(ctx, center: CGPoint(x: badgeRect.midX, y: badgeRect.minY + 26), accentCol: accentCol)
        let codeLabel = "\(item.typeCode) \(item.typeStage)"
        Draw.centeredText(ctx, codeLabel, cx: Int(badgeRect.midX), y: Int(badgeRect.minY + 46),
                          font: .systemFont(ofSize: 14.5, weight: .bold),
                          color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.98))

        // Bottom Pure White Info Bar (`y: rect.minY + 348 .. rect.maxY`, height = 88)
        let bottomRect = CGRect(x: rect.minX, y: rect.minY + upperH, width: rect.width, height: rect.height - upperH)
        ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
        ctx.fill(bottomRect)

        // Hairline divider
        Draw.line(ctx,
                  from: CGPoint(x: bottomRect.minX, y: bottomRect.minY),
                  to: CGPoint(x: bottomRect.maxX, y: bottomRect.minY),
                  color: CGColor(red: 0.875, green: 0.886, blue: 0.902, alpha: 1.0),
                  width: 1.0)

        // Bottom-Left Dark Charcoal Profession Square + Sub-Branch Glyph
        let profRect = CGRect(x: rect.minX + 18, y: bottomRect.minY + 17, width: 54, height: 54)
        ctx.setFillColor(CGColor(red: 0.165, green: 0.173, blue: 0.188, alpha: 1.0))
        ctx.fill(profRect)
        drawProfessionIcon(ctx, profession: item.profession, in: profRect)

        // Vertical separator between profession icon and sub-branch glyph
        let sepX = profRect.maxX + 16
        Draw.line(ctx,
                  from: CGPoint(x: sepX, y: profRect.minY + 8),
                  to: CGPoint(x: sepX, y: profRect.maxY - 8),
                  color: CGColor(red: 0.72, green: 0.74, blue: 0.77, alpha: 1.0),
                  width: 2.0)

        drawSubBranchGlyph(ctx, center: CGPoint(x: sepX + 30, y: profRect.midY), typeCode: item.typeCode)

        // Bottom-Right Module Title & Colored Square + Operator Name
        let titleFont = NSFont.systemFont(ofSize: 20.0, weight: .bold)
        let opFont = NSFont.systemFont(ofSize: 16.5, weight: .semibold)
        let titleColor = CGColor(red: 0.165, green: 0.173, blue: 0.192, alpha: 1.0)
        let opColor = CGColor(red: 0.410, green: 0.425, blue: 0.450, alpha: 1.0)

        let titleWidth = (item.moduleName as NSString).size(withAttributes: [.font: titleFont]).width
        let titleX = Int(rect.maxX - 18 - titleWidth)
        let titleY = Int(bottomRect.minY + 16)
        Draw.text(ctx, item.moduleName, x: titleX, y: titleY, font: titleFont, color: titleColor)

        let opWidth = (item.operatorName as NSString).size(withAttributes: [.font: opFont]).width
        let opX = Int(rect.maxX - 18 - opWidth)
        let opY = Int(bottomRect.minY + 48)
        Draw.text(ctx, item.operatorName, x: opX, y: opY, font: opFont, color: opColor)

        // Colored square indicator next to operator name
        let dotRect = CGRect(x: CGFloat(opX) - 18.0, y: CGFloat(opY) + 4.0, width: 12.0, height: 12.0)
        let dotPath = CGPath(roundedRect: dotRect, cornerWidth: 2.5, cornerHeight: 2.5, transform: nil)
        ctx.setFillColor(accentCol)
        ctx.addPath(dotPath)
        ctx.fillPath()

        // Overlapping Rounded-Square Operator Avatar (`avatarImage`, bottom-right of upper canvas)
        let avSize: CGFloat = 124.0
        let avRect = CGRect(x: rect.maxX - avSize - 16, y: bottomRect.minY - avSize - 8, width: avSize, height: avSize)
        let avPath = CGPath(roundedRect: avRect, cornerWidth: 10, cornerHeight: 10, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 3), blur: 7,
                      color: CGColor(red: 0.20, green: 0.22, blue: 0.25, alpha: 0.32))
        ctx.setFillColor(CGColor(red: 0.52, green: 0.54, blue: 0.57, alpha: 1.0))
        ctx.addPath(avPath)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(avPath)
        ctx.clip()
        // Subtle metallic slate gradient behind operator portrait
        let avTop = CGColor(red: 0.58, green: 0.60, blue: 0.64, alpha: 1.0)
        let avBot = CGColor(red: 0.36, green: 0.38, blue: 0.42, alpha: 1.0)
        if let ag = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [avTop, avBot] as CFArray,
                               locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(ag,
                                   start: CGPoint(x: avRect.midX, y: avRect.minY),
                                   end: CGPoint(x: avRect.midX, y: avRect.maxY),
                                   options: [])
        }
        drawCGImage(ctx, item.avatarImage, in: avRect)
        ctx.restoreGState()

        ctx.setStrokeColor(CGColor(red: 0.92, green: 0.93, blue: 0.95, alpha: 0.95))
        ctx.setLineWidth(2.0)
        ctx.addPath(avPath)
        ctx.strokePath()

        ctx.restoreGState()

        // Outer subtle card border
        ctx.setStrokeColor(CGColor(red: 0.82, green: 0.84, blue: 0.87, alpha: 0.9))
        ctx.setLineWidth(1.2)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    // MARK: - Vector Arknights Profession & Module Icons

    private func drawModuleTypeEmblem(_ ctx: CGContext, center: CGPoint, accentCol: CGColor) {
        let white = CGColor(red: 1, green: 1, blue: 1, alpha: 0.95)
        Draw.line(ctx, from: CGPoint(x: center.x - 19, y: center.y), to: CGPoint(x: center.x + 19, y: center.y), color: white, width: 1.8)
        Draw.line(ctx, from: CGPoint(x: center.x, y: center.y - 14), to: CGPoint(x: center.x, y: center.y + 14), color: white, width: 1.8)

        let p = CGMutablePath()
        p.move(to: CGPoint(x: center.x, y: center.y - 12))
        p.addLine(to: CGPoint(x: center.x + 12, y: center.y))
        p.addLine(to: CGPoint(x: center.x, y: center.y + 12))
        p.addLine(to: CGPoint(x: center.x - 12, y: center.y))
        p.closeSubpath()
        ctx.setStrokeColor(white)
        ctx.setLineWidth(2.0)
        ctx.addPath(p)
        ctx.strokePath()

        ctx.setFillColor(accentCol)
        ctx.fillEllipse(in: CGRect(x: center.x - 4.5, y: center.y - 4.5, width: 9.0, height: 9.0))
    }

    private func drawProfessionIcon(_ ctx: CGContext, profession: String, in rect: CGRect) {
        let white = CGColor(red: 1, green: 1, blue: 1, alpha: 0.96)
        let cx = rect.midX
        let cy = rect.midY
        switch profession {
        case "PIONEER", "WARRIOR":
            Draw.line(ctx, from: CGPoint(x: cx - 15, y: cy + 15), to: CGPoint(x: cx + 15, y: cy - 15), color: white, width: 3.8)
            Draw.line(ctx, from: CGPoint(x: cx - 16, y: cy + 3), to: CGPoint(x: cx + 3, y: cy - 16), color: white, width: 2.8)
            Draw.line(ctx, from: CGPoint(x: cx - 3, y: cy + 16), to: CGPoint(x: cx + 16, y: cy - 3), color: white, width: 2.8)
        case "TANK":
            let shield = CGMutablePath()
            shield.move(to: CGPoint(x: cx, y: cy - 16))
            shield.addLine(to: CGPoint(x: cx + 14, y: cy - 10))
            shield.addLine(to: CGPoint(x: cx + 11, y: cy + 8))
            shield.addLine(to: CGPoint(x: cx, y: cy + 17))
            shield.addLine(to: CGPoint(x: cx - 11, y: cy + 8))
            shield.addLine(to: CGPoint(x: cx - 14, y: cy - 10))
            shield.closeSubpath()
            ctx.setStrokeColor(white)
            ctx.setLineWidth(3.0)
            ctx.addPath(shield)
            ctx.strokePath()
        case "SUPPORT", "CASTER":
            let hex = CGMutablePath()
            for i in 0..<6 {
                let a = Double(i) * .pi / 3.0
                let pt = CGPoint(x: cx + CGFloat(sin(a)) * 15.0, y: cy - CGFloat(cos(a)) * 15.0)
                if i == 0 {
                    hex.move(to: pt)
                } else {
                    hex.addLine(to: pt)
                }
            }
            hex.closeSubpath()
            ctx.setStrokeColor(white)
            ctx.setLineWidth(2.8)
            ctx.addPath(hex)
            ctx.strokePath()
            ctx.setFillColor(white)
            ctx.fillEllipse(in: CGRect(x: cx - 4, y: cy - 4, width: 8, height: 8))
        case "MEDIC":
            Draw.line(ctx, from: CGPoint(x: cx - 14, y: cy), to: CGPoint(x: cx + 14, y: cy), color: white, width: 5.0)
            Draw.line(ctx, from: CGPoint(x: cx, y: cy - 14), to: CGPoint(x: cx, y: cy + 14), color: white, width: 5.0)
        default:
            ctx.setStrokeColor(white)
            ctx.setLineWidth(2.8)
            ctx.stroke(rect.insetBy(dx: 12, dy: 12))
            Draw.line(ctx, from: CGPoint(x: cx - 16, y: cy), to: CGPoint(x: cx + 16, y: cy), color: white, width: 2.5)
        }
    }

    private func drawSubBranchGlyph(_ ctx: CGContext, center: CGPoint, typeCode: String) {
        let dark = CGColor(red: 0.18, green: 0.19, blue: 0.21, alpha: 0.95)
        Draw.line(ctx, from: CGPoint(x: center.x - 16, y: center.y), to: CGPoint(x: center.x + 16, y: center.y), color: dark, width: 2.0)
        Draw.line(ctx, from: CGPoint(x: center.x, y: center.y - 16), to: CGPoint(x: center.x, y: center.y + 16), color: dark, width: 2.0)

        let d = CGMutablePath()
        d.move(to: CGPoint(x: center.x, y: center.y - 10))
        d.addLine(to: CGPoint(x: center.x + 10, y: center.y))
        d.addLine(to: CGPoint(x: center.x, y: center.y + 10))
        d.addLine(to: CGPoint(x: center.x - 10, y: center.y))
        d.closeSubpath()
        ctx.setStrokeColor(dark)
        ctx.setLineWidth(2.2)
        ctx.addPath(d)
        ctx.strokePath()
    }

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
}
