// FrameRenderer.swift — Protocol for display set renderers
//
// Each display set implements this protocol.
// The frame loop calls render() to get a CGImage, then encodes it to JPEG.

import CoreGraphics
import CoreImage
import Foundation
import ImageIO

// MARK: - Protocol

protocol FrameRenderer {
    /// Render a full 1920x480 frame. Returns CGImage in device orientation.
    func render() -> CGImage?
}

// MARK: - JPEG Encoding

enum JPEGEncoder {

    // Active LCD hardware color calibration profile (configurable from Menu Bar & Settings)
    nonisolated(unsafe) static var colorProfile: LCDColorProfile = {
        let raw = UserDefaults.standard.string(forKey: "lcdColorProfile") ?? LCDColorProfile.macMatch.rawValue
        return LCDColorProfile(rawValue: raw) ?? .macMatch
    }()

    // Reusable context for 180° rotation — prevents CG raster data leak
    nonisolated(unsafe) private static var rotateCtx: CGContext?

    /// Encode CGImage to JPEG Data with 180° rotation and fast LUT color calibration.
    /// Caps wire JPEG size at 210KB (initial quality 0.68) so the Nuvoton LY MCU hardware JPEG decoder never drops or ignores frames!
    static func encode(
        _ image: CGImage, brightness: Int = 1, rotate: Bool = true, maxBytes: Int = 210_000
    ) -> Data? {
        let w = image.width
        let h = image.height

        if rotateCtx == nil || rotateCtx!.width != w || rotateCtx!.height != h {
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            rotateCtx = CGContext(
                data: nil, width: w, height: h,
                bitsPerComponent: 8, bytesPerRow: w * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        guard let ctx = rotateCtx else { return nil }

        ctx.saveGState()
        if !rotate {
            ctx.translateBy(x: CGFloat(w), y: CGFloat(h))
            ctx.scaleBy(x: -1, y: -1)
        }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.restoreGState()

        // Fast in-place 256-entry LUT calibration on the pixel buffer (< 0.4ms, zero CIFilter/GPU readback overhead!)
        applyFastLUT(ctx: ctx, profile: colorProfile, brightnessLevel: brightness)

        guard let finalImage = ctx.makeImage() else { return nil }

        // Start at 0.68 quality and cap at 210KB so complex comic/slot frames stay ~150-200KB (never silently dropped by LY firmware!)
        var quality = 0.68
        while quality > 0.25 {
            if let data = jpegData(from: finalImage, quality: quality) {
                if data.count <= maxBytes || quality <= 0.25 {
                    return data
                }
            }
            quality -= 0.06
        }
        return jpegData(from: finalImage, quality: 0.25)
    }

    private static func jpegData(from image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            data, "public.jpeg" as CFString, 1, nil)
        else { return nil }

        let options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality
        ]
        CGImageDestinationAddImage(dest, image, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    // Cached 256-byte per-channel LUTs so calibration takes < 0.3ms on CPU
    nonisolated(unsafe) private static var cachedKey: String = ""
    nonisolated(unsafe) private static var rLUT = [UInt8](repeating: 0, count: 256)
    nonisolated(unsafe) private static var gLUT = [UInt8](repeating: 0, count: 256)
    nonisolated(unsafe) private static var bLUT = [UInt8](repeating: 0, count: 256)

    private static func applyFastLUT(ctx: CGContext, profile: LCDColorProfile, brightnessLevel: Int) {
        let bFactor = Double(Brightness.factor(for: brightnessLevel))
        if profile == .rawSRGB && bFactor <= 1.001 { return }

        let key = "\(profile.rawValue):\(brightnessLevel)"
        if key != cachedKey {
            cachedKey = key
            let (gamma, contrast, rGain, gGain, bGain): (Double, Double, Double, Double, Double) = switch profile {
            case .rawSRGB:   (1.00, 1.00, 1.00, 1.00, 1.00)
            case .macMatch:  (1.08, 1.06, 1.03, 1.00, 0.96)
            case .warmRich:  (1.12, 1.10, 1.06, 1.01, 0.92)
            case .coolClear: (1.06, 1.07, 0.96, 1.00, 1.05)
            case .deepBlack: (1.18, 1.12, 1.02, 1.00, 0.97)
            }
            for i in 0..<256 {
                let norm = Double(i) / 255.0
                let gVal = pow(norm, gamma)
                let cVal = (gVal - 0.5) * contrast + 0.5
                let base = cVal * bFactor
                rLUT[i] = UInt8(max(0, min(255, Int((base * rGain) * 255.0 + 0.5))))
                gLUT[i] = UInt8(max(0, min(255, Int((base * gGain) * 255.0 + 0.5))))
                bLUT[i] = UInt8(max(0, min(255, Int((base * bGain) * 255.0 + 0.5))))
            }
        }

        guard let data = ctx.data else { return }
        let count = ctx.width * ctx.height
        let ptr = data.bindMemory(to: UInt8.self, capacity: count * 4)
        rLUT.withUnsafeBufferPointer { rBuf in
            gLUT.withUnsafeBufferPointer { gBuf in
                bLUT.withUnsafeBufferPointer { bBuf in
                    var idx = 0
                    let total = count * 4
                    while idx < total {
                        ptr[idx]     = rBuf[Int(ptr[idx])]
                        ptr[idx + 1] = gBuf[Int(ptr[idx + 1])]
                        ptr[idx + 2] = bBuf[Int(ptr[idx + 2])]
                        idx += 4
                    }
                }
            }
        }
    }
}
