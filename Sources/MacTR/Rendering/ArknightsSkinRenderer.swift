// ArknightsSkinRenderer.swift — 1920 × 480 Arknights Operator Fashion Store Window Carousel (时装商店橱窗长卷)
//
// Standalone 1920 × 480 horizontal boutique showcase of 71 authentic 6-Star Operator Fashion Skins from PRTS:
//   · Features official 180 × 360 (`1:2`) Arknights Outfit Store Portraits (`char_portrait`)
//   · Recreates the exact in-game Outfit Store ("时装回廊 / FASHION GALLERY") boutique card aesthetic:
//     - Crisp vertical operator fashion portrait window with brand color ribbon & diagonal couture stripe
//     - Authentic PRTS white-on-charcoal profession badge
//     - Fashion Brand English & Chinese header (`EPOQUE 时代`, `CORAL COAST 珊瑚海岸`, `AMBIENCE SYNESTHESIA 音律联觉`, `WITCH FEAST 巫异盛宴`, `0011™制造`, `TEST COLLECTION`)
//     - Outfit title, operator name, illustrator credit, and outfit voice/lore line
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsSkinRenderer {
    private var scrollOffsetPx: Double = 0.0
    private var lastRenderTime: Double = 0.0

    static var scrollSpeedPtsPerSec: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsSkinScrollSpeed") == nil {
                return 40.0
            }
            return UserDefaults.standard.double(forKey: "arknightsSkinScrollSpeed")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsSkinScrollSpeed")
        }
    }

    static var enabledSkinIDs: Set<String> {
        get {
            guard let arr = UserDefaults.standard.stringArray(forKey: "arknightsEnabledSkins"),
                  !arr.isEmpty else {
                return Set(ArknightsSkinAsset.skins.map(\.id))
            }
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: "arknightsEnabledSkins")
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

        let enabledSet = Self.enabledSkinIDs
        let filtered = ArknightsSkinAsset.skins.filter { enabledSet.contains($0.id) }
        let activeSkins = filtered.isEmpty ? ArknightsSkinAsset.skins : filtered

        drawBoutiqueBackground(ctx, time: time)

        // 7 vertical fashion boutique cards visible across 1920 × 480
        let cardW: CGFloat = 252.0
        let cardH: CGFloat = 444.0
        let gapX: CGFloat = 18.0
        let pitch = Double(cardW + gapX)
        let totalCycle = pitch * Double(activeSkins.count)

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if activeSkins.count > 7 && speed > 0.1 {
            scrollOffsetPx = (scrollOffsetPx + dt * speed).truncatingRemainder(dividingBy: totalCycle)
        } else if activeSkins.count <= 7 {
            scrollOffsetPx = 0.0
        }

        let firstSlot = Int(floor(scrollOffsetPx / pitch))
        let subOffset = scrollOffsetPx - Double(firstSlot) * pitch
        let leftMargin: Double = 18.0
        let cardY: CGFloat = 18.0

        for slot in 0..<9 {
            let itemIdx = (firstSlot + slot) % activeSkins.count
            let drawX = CGFloat(leftMargin + Double(slot) * pitch - subOffset)
            if drawX > 1935 || drawX + cardW < -20 {
                continue
            }
            let skin = activeSkins[itemIdx]
            let cardRect = CGRect(x: drawX, y: cardY, width: cardW, height: cardH)
            drawFashionCard(ctx, skin: skin, rect: cardRect, index: itemIdx, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - Boutique Gallery Backdrop

    private func drawBoutiqueBackground(_ ctx: CGContext, time: Double) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        let topCol = CGColor(red: 0.110, green: 0.114, blue: 0.128, alpha: 1.0)
        let botCol = CGColor(red: 0.071, green: 0.075, blue: 0.086, alpha: 1.0)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [topCol, botCol] as CFArray,
                                 locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: 0, y: 480),
                                   options: [])
        } else {
            ctx.setFillColor(topCol)
            ctx.fill(fullRect)
        }

        // Architectural diagonal runway stripes
        let stripeCol = CGColor(red: 0.145, green: 0.150, blue: 0.168, alpha: 0.55)
        for sIdx in 0..<4 {
            let baseX = CGFloat(260 + sIdx * 460)
            let p = CGMutablePath()
            p.move(to: CGPoint(x: baseX, y: 0))
            p.addLine(to: CGPoint(x: baseX + 110, y: 0))
            p.addLine(to: CGPoint(x: baseX - 90, y: 480))
            p.addLine(to: CGPoint(x: baseX - 200, y: 480))
            p.closeSubpath()
            ctx.setFillColor(stripeCol)
            ctx.addPath(p)
            ctx.fillPath()
        }
    }

    // MARK: - Single Operator Fashion Boutique Card

    private func drawFashionCard(_ ctx: CGContext, skin: ArknightsSkinAsset.SkinItem,
                                 rect: CGRect, index: Int, time: Double, reducedMotion: Bool) {
        let cornerRadius: CGFloat = 10.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

        // Brand color accent based on Arknights Fashion Brand
        let brandAccent = brandColor(for: skin.brandCapital, groupName: skin.groupName)

        // Soft drop shadow
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 6), blur: 12,
                      color: CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.45))
        ctx.setFillColor(CGColor(red: 0.15, green: 0.16, blue: 0.18, alpha: 1.0))
        ctx.addPath(cardPath)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        // 1. Top Brand Header Strip (`height = 36`)
        let headerRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 36)
        ctx.setFillColor(CGColor(red: 0.13, green: 0.14, blue: 0.16, alpha: 1.0))
        ctx.fill(headerRect)

        // Brand color top ribbon bar
        ctx.setFillColor(brandAccent)
        ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 4))

        let brandCapStr = truncateText(skin.brandCapital, maxWidth: 150, font: .monospacedSystemFont(ofSize: 10.5, weight: .bold))
        Draw.text(ctx, brandCapStr,
                  x: Int(rect.minX + 12), y: Int(rect.minY + 12),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold),
                  color: brandAccent)

        let groupStr = truncateText(skin.brandName, maxWidth: 85, font: .systemFont(ofSize: 10.5, weight: .semibold))
        let groupW = (groupStr as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 10.5, weight: .semibold)]).width
        Draw.text(ctx, groupStr,
                  x: Int(rect.maxX - 10 - groupW), y: Int(rect.minY + 11),
                  font: .systemFont(ofSize: 10.5, weight: .semibold),
                  color: CGColor(red: 0.78, green: 0.80, blue: 0.85, alpha: 0.92))

        // 2. Central Portrait Window (`y: rect.minY + 36 .. rect.minY + 356`, height = 320)
        let portWindow = CGRect(x: rect.minX, y: rect.minY + 36, width: rect.width, height: 320)
        let pTop = CGColor(red: 0.19, green: 0.20, blue: 0.23, alpha: 1.0)
        let pBot = CGColor(red: 0.11, green: 0.12, blue: 0.14, alpha: 1.0)
        if let pg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [pTop, pBot] as CFArray,
                               locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(pg,
                                   start: CGPoint(x: portWindow.midX, y: portWindow.minY),
                                   end: CGPoint(x: portWindow.midX, y: portWindow.maxY),
                                   options: [])
        }

        // Diagonal couture brand sash behind portrait
        let sash = CGMutablePath()
        sash.move(to: CGPoint(x: rect.minX - 20, y: portWindow.maxY - 90))
        sash.addLine(to: CGPoint(x: rect.maxX + 20, y: portWindow.minY + 70))
        sash.addLine(to: CGPoint(x: rect.maxX + 20, y: portWindow.minY + 135))
        sash.addLine(to: CGPoint(x: rect.minX - 20, y: portWindow.maxY - 25))
        sash.closeSubpath()
        ctx.setFillColor(brandAccent.copy(alpha: 0.18) ?? brandAccent)
        ctx.addPath(sash)
        ctx.fillPath()

        // Draw 180 × 360 PRTS Skin Portrait scaled cleanly into the boutique window
        // `180 × 360` scaled to height `344` -> width `172`, centered horizontally
        let imgW: CGFloat = 176.0
        let imgH: CGFloat = 352.0
        let imgRect = CGRect(x: rect.midX - imgW * 0.5, y: portWindow.minY - 8, width: imgW, height: imgH)
        drawCGImage(ctx, skin.portraitImage, in: imgRect)

        // Top-Left Authentic PRTS Profession Badge inside Portrait Window
        let profBox = CGRect(x: rect.minX + 10, y: portWindow.minY + 10, width: 34, height: 34)
        let profPath = CGPath(roundedRect: profBox, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.10, green: 0.11, blue: 0.13, alpha: 0.88))
        ctx.addPath(profPath)
        ctx.fillPath()
        ctx.setStrokeColor(brandAccent.copy(alpha: 0.7) ?? brandAccent)
        ctx.setLineWidth(1.0)
        ctx.addPath(profPath)
        ctx.strokePath()
        drawCGImage(ctx, skin.professionImage, in: profBox.insetBy(dx: 3, dy: 3))

        // 3. Bottom Pure Editorial Info Plaque (`y: rect.minY + 356 .. rect.maxY`, height = 88)
        let infoRect = CGRect(x: rect.minX, y: rect.minY + 356, width: rect.width, height: rect.height - 356)
        ctx.setFillColor(CGColor(red: 0.965, green: 0.969, blue: 0.978, alpha: 1.0))
        ctx.fill(infoRect)

        // Brand accent stripe separating portrait and info plaque
        ctx.setFillColor(brandAccent)
        ctx.fill(CGRect(x: rect.minX, y: infoRect.minY, width: rect.width, height: 3.5))

        // Skin Name (Large bold dark typography)
        let skinTitle = truncateText("「\(skin.skinName)」", maxWidth: rect.width - 20, font: .systemFont(ofSize: 17.5, weight: .bold))
        Draw.text(ctx, skinTitle,
                  x: Int(rect.minX + 10), y: Int(infoRect.minY + 10),
                  font: .systemFont(ofSize: 17.5, weight: .bold),
                  color: CGColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 1.0))

        // Colored square + Operator Name + Illustrator
        let dotRect = CGRect(x: rect.minX + 14, y: infoRect.minY + 40, width: 10, height: 10)
        ctx.setFillColor(brandAccent)
        ctx.fill(dotRect)

        Draw.text(ctx, skin.operatorName,
                  x: Int(rect.minX + 30), y: Int(infoRect.minY + 36),
                  font: .systemFont(ofSize: 14.5, weight: .bold),
                  color: CGColor(red: 0.25, green: 0.27, blue: 0.31, alpha: 1.0))

        let drawerStr = truncateText("ILLUST: \(skin.drawerName)", maxWidth: 120, font: .monospacedSystemFont(ofSize: 9.5, weight: .semibold))
        let drawerW = (drawerStr as NSString).size(withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: 9.5, weight: .semibold)]).width
        Draw.text(ctx, drawerStr,
                  x: Int(rect.maxX - 12 - drawerW), y: Int(infoRect.minY + 40),
                  font: .monospacedSystemFont(ofSize: 9.5, weight: .semibold),
                  color: CGColor(red: 0.52, green: 0.55, blue: 0.60, alpha: 1.0))

        // Single-line outfit voice / lore quote at very bottom
        let quoteRaw = skin.dialog.isEmpty ? skin.groupName : skin.dialog
        let quoteStr = truncateText(quoteRaw, maxWidth: rect.width - 24, font: .systemFont(ofSize: 11.0, weight: .regular))
        Draw.text(ctx, quoteStr,
                  x: Int(rect.minX + 12), y: Int(infoRect.minY + 62),
                  font: .systemFont(ofSize: 11.0, weight: .regular),
                  color: CGColor(red: 0.45, green: 0.47, blue: 0.52, alpha: 0.95))

        ctx.restoreGState()

        // Outer sleek metallic border
        ctx.setStrokeColor(CGColor(red: 0.34, green: 0.36, blue: 0.40, alpha: 0.90))
        ctx.setLineWidth(1.3)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    private func brandColor(for brandCapital: String, groupName: String) -> CGColor {
        let upper = brandCapital.uppercased()
        if upper.contains("CORAL") || groupName.contains("珊瑚") {
            return CGColor(red: 0.16, green: 0.68, blue: 0.88, alpha: 1.0)
        } else if upper.contains("WITCH") || groupName.contains("巫异") {
            return CGColor(red: 0.72, green: 0.32, blue: 0.86, alpha: 1.0)
        } else if upper.contains("0011") || groupName.contains("0011") {
            return CGColor(red: 0.88, green: 0.28, blue: 0.24, alpha: 1.0)
        } else if upper.contains("AMBIENCE") || groupName.contains("音律") {
            return CGColor(red: 0.92, green: 0.68, blue: 0.22, alpha: 1.0)
        } else if upper.contains("TEST") || groupName.contains("忒斯特") {
            return CGColor(red: 0.28, green: 0.76, blue: 0.58, alpha: 1.0)
        } else if upper.contains("MARTHE") || groupName.contains("玛尔特") {
            return CGColor(red: 0.94, green: 0.48, blue: 0.20, alpha: 1.0)
        } else {
            return CGColor(red: 0.26, green: 0.52, blue: 0.92, alpha: 1.0)
        }
    }

    private func truncateText(_ text: String, maxWidth: CGFloat, font: NSFont) -> String {
        if (text as NSString).size(withAttributes: [.font: font]).width <= maxWidth {
            return text
        }
        var current = text
        while current.count > 1 {
            current.removeLast()
            let candidate = current + "…"
            if (candidate as NSString).size(withAttributes: [.font: font]).width <= maxWidth {
                return candidate
            }
        }
        return text
    }

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
}
