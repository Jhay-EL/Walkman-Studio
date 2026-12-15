import Foundation
import AppKit
import AVFoundation
import Accelerate

public struct SenseMeInfo: Sendable, Codable, Equatable {
    public let isAnalyzed: Bool
    public let bpm: Double
    public let rawBpm: Double
    public let valence: Double
    public let arousal: Double
    public let moodScores: [Int]
    public let channels: [String]
    public let highlightSec: Double

    public static let notAnalyzed = SenseMeInfo(
        isAnalyzed: false,
        bpm: 0,
        rawBpm: 0,
        valence: 0,
        arousal: 0,
        moodScores: Array(repeating: 0, count: 10),
        channels: [],
        highlightSec: 0
    )
}

public final class SenseMeEngine: @unchecked Sendable {
    public static let shared = SenseMeEngine()

    private static let base64Template = "U01GTUdCUE1TVEFFTU1MVwEAgAAAAAAEQif+d1NUQkZTVEFFTU1MVwEAgAAAAAAkECkRRT4+TTpEIx85LS6UKScpKSkoHjQyLDQ3W/8CRkA1Nw88U1RTQVNUQUVNTUxXAQCAAAAAAAgAAC00AAAtNFNUTU9TVEFFTU1MVwEAgAAAAACgAQAAOQEAATkBAAI5AQADOQEBADIBAQEyAQECMgEBAzIBAgBLAQIBSwECAksBAgNLAQMAOQEDATkBAwI5AQMDOQEEABIBBAESAQQCEgEEAxIBBQA8AQUBPAEFAjwBBQM8AQYAAAEGAQABBgIAAQYDAAEHAC0BBwEtAQcCLQEHAy0BCABCAQgBQgEIAkIBCANCAQkANAEJATQBCQI0AQkDNFNUSEZTVEFFTU1MVwEAgAAAAACgCAAUAAgBPAAIAjkACANBAAgEMwAIBSEACAZJAAgHLgAICEsACAlTAAgKTgAICx8ACAwiAAgNIwAIDiEACA8oAAgQKAAIEToACBIzAAgTMgAIFEAACBVBAAgWQQAIF1AACBg/AAgZHwAIGiUACBs+AAgcYAAIHSAACB5OAAgfHQAIIBwACCEdAAgiLgAIIy4ACCQqAAglLQAIJh8ACCccAFNUTU1TVEFFTU1MVwEAgAAAAAraAAAAdgACAAAAAAAAAAAAtP////////////////////9CJ/53BAQABACLAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAtAAACh7/////////////////////Qif+dwQEACkAhgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAApcAAAALAAArEQAopAGAAAAAACikAUCEAAE/////wAAAQQBAACqCQAAThAAAAMvAAAJAAAKKAARL4AAAQAAGLIAES+AABAAABiyABEvgAWCAAAYsgARL4AUgwAAGLIAES+AAAQAABiyABEQgACAAAAYsgARCQAEWAAAGLIAEQEgAP8AABiyABIBAAD/AAEOzAATCQAElgACBOYAEwEAAP8AAgTmABQBAAD/AAL7AAAhCQAElAAD8RsAIQEgAP8AA/EbACIBAAD/AATnNQAjCQAETAAF3U8AIwEAAP8ABd1PACQBAAD/AAbTaQAxL4AAgQAHyYQAMS+AAwIAB8mEADEJAASEAAfJhAAxASAA/wAHyYQAMRCABAAAB8mEADIBAAD/AAi/ngAzCQAEkAAJtbgAMwEAAP8ACbW4ADQBAAD/AAqr0gBBCQAEhAALoe0AQQEgAP8AC6HtAEIBAAD/AAyYBwBDCQAEWAANjiEAQwEAAP8ADY4hAEQBAAD/AA6EOwBRCQAEhAAPelYAUQEgAP8AD3pWAFIBAAD/ABBwcABTCQAEkAARZooAUwEAAP8AEWaKAFQBAAD/ABJcpABhCQAEhAATUr8AYQEgAP8AE1K/AGIBAAD/ABRI2QBjCQAEiAAVPvMAYwEAAP8AFT7zAGQBAAD/ABY1DQBxCQAEkAAXKycAcQEgAP8AFysnAHIBAAD/ABghQgBzCQAESAAZF1wAcwEAAP8AGRdcAHQBAAD/ABoNdgCBCQAEhAAbA5EAgQEgAP8AGwORAIIBAAD/ABv5qwCDCQAEWAAc78UAgwEAAP8AHO/FAIQBAAD/AB3l3wCRCQAEkAAe2/oAkQEgAP8AHtv6AJIBAAD/AB/SFACTAQAA/wAgyC4AlAEAAP8AIb5IAKEJAASEACK0YgChASAA/wAitGIAogEAAP8AI6p9AKMJAARYACSglwCjAQAA/wAkoJcApAEAAP8AJZaxALEJAASUACaMzACxASAA/wAmjMwAsgEAAP8AJ4LmALMJAASQACh5AACzAQAA/wAoeQAAtAEAAP8AKW8aAMEJAASEACplNQDBASAA/wAqZTUAwgEAAP8AK1tPAMMJAARYACxRaQDDAQAA/wAsUWkAxAEAAP8ALUeDANEJAASUAC49ngDRASAA/wAuPZ4A0gEAAP8ALzO4ANMJAASQADAp0gDTAQAA/wAwKdIA1AEAAP8AMR/sAOEJAASEADIWBgDhASAA/wAyFgYA4gEAAP8AMwwhAOMJAARYADQCOwDjAQAA/wA0AjsA5AEAAP8ANPhVAPEJAASUADXucADxASAA/wA17nAA8gEAAP8ANuSKAPMJAASQADfapADzAQAA/wA32qQA9AEAAP8AONC+AQEJAASEADnG2QEBASAA/wA5xtkBAgEAAP8AOrzzAQMJAARYADuzDQEDAQAA/wA7sw0BBAEAAP8APKknAREJAASUAD2fQQERASAA/wA9n0EBEgEAAP8APpVcARMJAASQAD+LdgETAQAA/wA/i3YBFAEAAP8AQIGQASEJAASEAEF3qwEhASAA/wBBd6sBIgEAAP8AQm3FASMJAARYAENj3wEjAQAA/wBDY98BJAEAAP8ARFn5ATEJAASQAEVQFAExASAA/wBFUBQBMgEAAP8ARkYuATMBAAD/AEc8SAE0AQAA/wBIMmIBQQkABJQASSh8AUEBIAD/AEkofAFCAQAA/wBKHpcBQwkABFgASxSxAUMBAAD/AEsUsQFEAQAA/wBMCssBUQkABJAATQDmAVEBIAD/AE0A5gFSAQAA/wBN9wABUwEAAP8ATu0aAVQBAAD/AE/jNAFhCQAEhABQ2U8BYQEgAP8AUNlPAWIBAAD/AFHPaQFjCQAEWABSxYMBYwEAAP8AUsWDAWQBAAD/AFO7nQFxCQAElABUsbcBcQEgAP8AVLG3AXEQgA+AAFSxtwFyAQAA/wBVp9IBcwkABJAAVp3sAXMBAAD/AFad7AF0AQAA/wBXlAYBgQkABIQAWIogAYEBIAD/AFiKIAGCAQAA/wBZgDsBgwkABFgAWnZVAYMBAAD/AFp2VQGEAQAA/wBbbG8BkQkABJQAXGKKAZEBIAD/AFxiigGSAQAA/wBdWKQBkwkABJAAXk6+AZMBAAD/AF5OvgGUAQAA/wBfRNgBoQkABIQAYDryAaEBIAD/AGA68gGiAQAA/wBhMQ0BowkABFgAYicnAaMBAAD/AGInJwGkAQAA/wBjHUIBsQkABJQAZBNbAbEBIAD/AGQTWwGyAQAA/wBlCXYBswkABJAAZf+QAbMBAAD/AGX/kAG0AQAA/wBm9aoBwQkABIQAZ+vFAcEBIAD/AGfrxQHCAQAA/wBo4d8BwwkABFgAadf5AcMBAAD/AGnX+QHEAQAA/wBqzhMB0QkABJQAa8QtAdEBIAD/AGvELQHSAQAA/wBsukgB0wkABIQAbbBiAdMBAAD/AG2wYgHUAQAA/wBupn0B4QkABJQAb5yWAeEBIAD/AG+clgHiAQAA/wBwkrEB4wkABFgAcYjLAeMBAAD/AHGIywHkAQAA/wByfuUB8QkABJAAc3UAAfEBIAD/AHN1AAHyAQAA/wB0axoB8wEAAP8AdWE0AfQBAAD/AHZXTgIBCQAEhAB3TWgCAQEgAP8Ad01oAgIBAAD/AHhDgwIDCQAEWAB5OZ0CAwEAAP8AeTmdAgQBAAD/AHovuAIRCQAEkAB7JdECEQEgAP8AeyXRAhIBAAD/AHwb7AITAQAA/wB9EgYCFAEAAP8AfgggAiEJAASEAH7+OwIhASAA/wB+/jsCIgEAAP8Af/RVAiMJAARYAIDqbwIjAQAA/wCA6m8CJAEAAP8AgeCJAjEJAASEAILWpAIxASAA/wCC1qQCMgEAAP8Ag8y+AjMJAASQAITC2AIzAQAA/wCEwtgCNAEAAP8AhbjzAkEJAASEAIavDAJBASAA/wCGrwwCQgEAAP8Ah6UnAkMJAARYAIibQQJDAQAA/wCIm0ECRAEAAP8AiZFbAlEJAASUAIqHdgJRASAA/wCKh3YCUgEAAP8Ai32QAlMJAASQAIxzqgJTAQAA/wCMc6oCVAEAAP8AjWnEAmEJAASEAI5f3wJhASAA/wCOX98CYgEAAP8Aj1X5AmMJAARYAJBMEwJjAQAA/wCQTBMCZAEAAP8AkUIuAnEJAASUAJI4RwJxASAA/wCSOEcCcgEAAP8Aky5iAnMJAASQAJQkfAJzAQAA/wCUJHwCdAEAAP8AlRqWAoEJAASEAJYQsQKBASAA/wCWELECggEAAP8AlwbLAoMJAARYAJf85QKDAQAA/wCX/OUChAEAAP8AmPL/ApEJAASUAJnpGgKRASAA/wCZ6RoCkgEAAP8Amt80ApMJAASQAJvVTgKTAQAA/wCb1U4ClAEAAP8AnMtpAqEJAASEAJ3BggKhASAA/wCdwYICogEAAP8AnredAqMBAAD/AJ+ttwKkAQAA/wCgo9ECsQEgAP8AoZnsArIBAAD/AKKQBgKyLwAAEQCikAYCsi9//4EAopAG"

    public static let templateData: Data = {
        return Data(base64Encoded: base64Template) ?? Data()
    }()

    private init() {}

    // -----------------------------------------------------------------------
    // 1. Fast Header Inspection (Pure Swift)
    // -----------------------------------------------------------------------
    public func inspect(fileURL: URL) -> SenseMeInfo {
        let ext = fileURL.pathExtension.lowercased()
        if ext == "flac" {
            return inspectFLAC(fileURL: fileURL)
        } else if ext == "mp3" {
            return inspectMP3(fileURL: fileURL)
        } else if ext == "m4a" || ext == "m4b" || ext == "alac" || ext == "aac" || ext == "mp4" {
            return inspectM4A(fileURL: fileURL)
        }
        return .notAnalyzed
    }

    public func inspectFLAC(fileURL: URL) -> SenseMeInfo {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return .notAnalyzed }
        defer { try? handle.close() }

        guard let magic = try? handle.read(upToCount: 4), magic == Data([0x66, 0x4C, 0x61, 0x43]) else {
            return .notAnalyzed
        }

        var isLast = false
        while !isLast {
            guard let hdr = try? handle.read(upToCount: 4), hdr.count == 4 else { break }
            let b0 = hdr[0]
            isLast = (b0 & 0x80) != 0
            let bType = Int(b0 & 0x7F)
            let bLen = (Int(hdr[1]) << 16) | (Int(hdr[2]) << 8) | Int(hdr[3])

            if bType == 2 { // APPLICATION block
                guard let data = try? handle.read(upToCount: bLen), data.count == bLen else { break }
                if data.starts(with: [0x53, 0x4D, 0x46, 0x4D]) { // "SMFM"
                    if let parsed = parseSMFMPayload(data: data) {
                        return parsed
                    }
                }
            } else {
                // Skip block
                guard let curPos = try? handle.offset() else { break }
                try? handle.seek(toOffset: curPos + UInt64(bLen))
            }
        }

        return .notAnalyzed
    }

    /// Iterates ID3v2.3 and ID3v2.4 frames safely (handling extended headers and synchsafe sizes).
    private func iterateID3Frames(in fileURL: URL, body: (_ frameID: String, _ frameData: Data) -> Bool) {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return }
        defer { try? handle.close() }

        guard let id3Hdr = try? handle.read(upToCount: 10), id3Hdr.count == 10,
              id3Hdr.starts(with: [0x49, 0x44, 0x33]) else {
            return
        }

        let version = id3Hdr[3]
        let flags = id3Hdr[5]
        let tagSize = (Int(id3Hdr[6] & 0x7F) << 21) |
                      (Int(id3Hdr[7] & 0x7F) << 14) |
                      (Int(id3Hdr[8] & 0x7F) << 7)  |
                      Int(id3Hdr[9] & 0x7F)

        guard tagSize > 0, let tagData = try? handle.read(upToCount: tagSize), tagData.count == tagSize else {
            return
        }

        var offset = 0
        // Skip ID3 extended header if present
        if (flags & 0x40) != 0 && offset + 4 <= tagData.count {
            if version == 4 {
                let extSize = (Int(tagData[offset] & 0x7F) << 21) |
                              (Int(tagData[offset + 1] & 0x7F) << 14) |
                              (Int(tagData[offset + 2] & 0x7F) << 7) |
                              Int(tagData[offset + 3] & 0x7F)
                offset += max(4, extSize)
            } else if version == 3 {
                let extSize = (Int(tagData[offset]) << 24) |
                              (Int(tagData[offset + 1]) << 16) |
                              (Int(tagData[offset + 2]) << 8) |
                              Int(tagData[offset + 3])
                offset += max(4, extSize + 4)
            }
        }

        guard version == 3 || version == 4 else { return }

        while offset + 10 <= tagData.count {
            let frameID = tagData.subdata(in: offset..<offset + 4)
            if frameID[0] == 0 { break }
            guard let frameIDStr = String(data: frameID, encoding: .ascii), !frameIDStr.isEmpty else { break }

            let b4 = tagData[offset + 4]
            let b5 = tagData[offset + 5]
            let b6 = tagData[offset + 6]
            let b7 = tagData[offset + 7]

            let frameLen: Int
            if version == 4 && (b4 & 0x80) == 0 && (b5 & 0x80) == 0 && (b6 & 0x80) == 0 && (b7 & 0x80) == 0 {
                frameLen = (Int(b4) << 21) | (Int(b5) << 14) | (Int(b6) << 7) | Int(b7)
            } else {
                frameLen = (Int(b4) << 24) | (Int(b5) << 16) | (Int(b6) << 8) | Int(b7)
            }

            offset += 10
            guard frameLen >= 0, offset + frameLen <= tagData.count else { break }
            let frameData = tagData.subdata(in: offset..<offset + frameLen)
            offset += frameLen

            if body(frameIDStr, frameData) {
                return
            }
        }
    }

    public func inspectMP3(fileURL: URL) -> SenseMeInfo {
        var result: SenseMeInfo = .notAnalyzed
        iterateID3Frames(in: fileURL) { frameIDStr, frameData in
            if frameIDStr == "GEOB" || frameIDStr == "PRIV" {
                // 1. Check for SMFM prefix followed by GBPM chunk
                if let smfmRange = frameData.range(of: Data([0x53, 0x4D, 0x46, 0x4D, 0x47, 0x42, 0x50, 0x4D])) {
                    let payload = frameData.subdata(in: smfmRange.lowerBound..<frameData.count)
                    if let parsed = parseSMFMPayload(data: payload) {
                        result = parsed
                        return true
                    }
                }
                // 2. Check for Sony Music Center direct GBPM chunk (starts with GBPMSTAE)
                if let gbpmRange = frameData.range(of: Data([0x47, 0x42, 0x50, 0x4D, 0x53, 0x54, 0x41, 0x45])) {
                    let payload = frameData.subdata(in: gbpmRange.lowerBound..<frameData.count)
                    if let parsed = parseSMFMPayload(data: payload) {
                        result = parsed
                        return true
                    }
                }
                // 3. Fallback check for any SMFM marker
                if let smfmRange = frameData.range(of: Data([0x53, 0x4D, 0x46, 0x4D])) {
                    let payload = frameData.subdata(in: smfmRange.lowerBound..<frameData.count)
                    if let parsed = parseSMFMPayload(data: payload) {
                        result = parsed
                        return true
                    }
                }
            }
            return false
        }
        return result
    }

    public func inspectM4A(fileURL: URL) -> SenseMeInfo {
        guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe) else { return .notAnalyzed }
        if let smfmRange = data.range(of: Data([0x53, 0x4D, 0x46, 0x4D, 0x47, 0x42, 0x50, 0x4D])) {
            let sub = data.subdata(in: smfmRange.lowerBound..<min(smfmRange.lowerBound + 12000, data.count))
            if let parsed = parseSMFMPayload(data: sub) {
                return parsed
            }
        }
        if let gbpmRange = data.range(of: Data([0x47, 0x42, 0x50, 0x4D, 0x53, 0x54, 0x41, 0x45])) {
            let sub = data.subdata(in: gbpmRange.lowerBound..<min(gbpmRange.lowerBound + 12000, data.count))
            if let parsed = parseSMFMPayload(data: sub) {
                return parsed
            }
        }
        if let smfmRange = data.range(of: Data([0x53, 0x4D, 0x46, 0x4D])) {
            let sub = data.subdata(in: smfmRange.lowerBound..<min(smfmRange.lowerBound + 12000, data.count))
            if let parsed = parseSMFMPayload(data: sub) {
                return parsed
            }
        }
        return .notAnalyzed
    }

    public func extractPayload(fileURL: URL) -> Data? {
        let ext = fileURL.pathExtension.lowercased()
        if ext == "flac" {
            guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
            defer { try? handle.close() }

            guard let magic = try? handle.read(upToCount: 4), magic == Data([0x66, 0x4C, 0x61, 0x43]) else {
                return nil
            }

            var isLast = false
            while !isLast {
                guard let hdr = try? handle.read(upToCount: 4), hdr.count == 4 else { break }
                let b0 = hdr[0]
                isLast = (b0 & 0x80) != 0
                let bType = Int(b0 & 0x7F)
                let bLen = (Int(hdr[1]) << 16) | (Int(hdr[2]) << 8) | Int(hdr[3])

                if bType == 2 { // APPLICATION block
                    guard let data = try? handle.read(upToCount: bLen), data.count == bLen else { break }
                    if data.starts(with: [0x53, 0x4D, 0x46, 0x4D]) { // "SMFM"
                        return data
                    }
                } else {
                    guard let curPos = try? handle.offset() else { break }
                    try? handle.seek(toOffset: curPos + UInt64(bLen))
                }
            }
        } else if ext == "mp3" {
            var extracted: Data? = nil
            iterateID3Frames(in: fileURL) { frameIDStr, frameData in
                if frameIDStr == "GEOB" || frameIDStr == "PRIV" {
                    if let smfmRange = frameData.range(of: Data([0x53, 0x4D, 0x46, 0x4D])) {
                        extracted = frameData.subdata(in: smfmRange.lowerBound..<frameData.count)
                        return true
                    }
                }
                return false
            }
            return extracted
        } else if ext == "m4a" || ext == "m4b" || ext == "alac" || ext == "aac" || ext == "mp4" {
            guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe) else { return nil }
            if let smfmRange = data.range(of: Data([0x53, 0x4D, 0x46, 0x4D, 0x47, 0x42, 0x50, 0x4D])) {
                return data.subdata(in: smfmRange.lowerBound..<min(smfmRange.lowerBound + 12000, data.count))
            } else if let smfmRange = data.range(of: Data([0x53, 0x4D, 0x46, 0x4D])) {
                return data.subdata(in: smfmRange.lowerBound..<min(smfmRange.lowerBound + 12000, data.count))
            }
        }
        return nil
    }

    // -----------------------------------------------------------------------
    // 2. Binary Payload Parser (Pure Swift)
    // -----------------------------------------------------------------------
    public func parseSMFMPayload(data: Data) -> SenseMeInfo? {
        guard data.count >= 24 else { return nil }
        var payload = data
        if payload.starts(with: [0x53, 0x4D, 0x46, 0x4D]) {
            payload = payload.subdata(in: 4..<payload.count)
        }

        var chunks: [String: Data] = [:]
        var offset = 0
        while offset + 20 <= payload.count {
            let header = payload.subdata(in: offset..<offset+20)
            guard let tag = String(data: header.subdata(in: 0..<4), encoding: .ascii) else { break }
            let len = (Int(header[16]) << 24) | (Int(header[17]) << 16) | (Int(header[18]) << 8) | Int(header[19])
            offset += 20
            guard offset + len <= payload.count else { break }
            chunks[tag] = payload.subdata(in: offset..<offset+len)
            offset += len
        }

        guard let gbpmData = chunks["GBPM"], gbpmData.count >= 4,
              let stmoData = chunks["STMO"], stmoData.count >= 160 else {
            return nil
        }

        // GBPM: Big-Endian Float
        let rawBpmBits = UInt32(bigEndian: gbpmData.withUnsafeBytes { $0.load(as: UInt32.self) })
        let rawBpm = Double(Float(bitPattern: rawBpmBits))
        let bpm = rawBpm < 58.0 ? (rawBpm * 2.0).rounded(toPlaces: 1) : rawBpm.rounded(toPlaces: 1)

        // STSA: Highlight
        var highlightSec: Double = 0.0
        if let stsaData = chunks["STSA"], stsaData.count >= 8 {
            let msBits = UInt32(bigEndian: stsaData.withUnsafeBytes { $0.load(as: UInt32.self) })
            highlightSec = Double(msBits) / 1000.0
        }

        // STMO: 10 moods x 4 quartiles (average across quartiles)
        var moodScores: [Int] = []
        for m in 0..<10 {
            var qSum = 0
            for q in 0..<4 {
                let entryOffset = m * 16 + q * 4 + 3
                if entryOffset < stmoData.count {
                    qSum += Int(stmoData[entryOffset])
                } else {
                    qSum += 50
                }
            }
            moodScores.append(Int((Double(qSum) / 4.0).rounded()))
        }

        // Derived Valence & Arousal (consistent with STMO 10-slot encoding)
        let (valence, arousal) = Self.deriveValenceArousal(from: moodScores)
        let uniqueChannels = Self.classifyChannels(
            bpm: bpm,
            moodScores: moodScores,
            valence: valence,
            arousal: arousal
        )

        return SenseMeInfo(
            isAnalyzed: true,
            bpm: bpm,
            rawBpm: rawBpm,
            valence: valence,
            arousal: arousal,
            moodScores: moodScores,
            channels: uniqueChannels,
            highlightSec: highlightSec
        )
    }

    /// Derives normalized Valence and Arousal coordinates in [-1.0, +1.0] from the 10-slot Sony STMO vector.
    public static func deriveValenceArousal(from moodScores: [Int]) -> (valence: Double, arousal: Double) {
        guard moodScores.count >= 8 else { return (0.0, 0.0) }
        // Arousal: high-energy slots (Energetic[0], Dance[6], Extreme[7]) vs low-energy slots (Relax[1], Mellow[3])
        let posArousal = Double(moodScores[0] + moodScores[6] + moodScores[7]) / 300.0
        let negArousal = Double(moodScores[1] + moodScores[3]) / 200.0
        let arousal = max(-1.0, min(1.0, (posArousal - negArousal) * 2.0)).rounded(toPlaces: 2)

        // Valence: bright/positive slots (Upbeat[2], Relax[1], Lounge[5]) vs moody/intense slots (Emotional[4], Extreme[7])
        let posValence = (Double(moodScores[2]) * 1.5 + Double(moodScores[1]) * 0.75 + Double(moodScores[5]) * 0.75) / 300.0
        let negValence = (Double(moodScores[4]) * 1.5 + Double(moodScores[7]) * 0.5) / 200.0
        let valence = max(-1.0, min(1.0, (posValence - negValence) * 1.8)).rounded(toPlaces: 2)

        return (valence, arousal)
    }

    /// Single source of truth for Sony Walkman 14-Channel classification.
    /// Used identically by both SMFM payload parsing and on-board acoustic analysis.
    public static func classifyChannels(
        bpm: Double,
        moodScores: [Int],
        valence: Double,
        arousal: Double
    ) -> [String] {
        guard moodScores.count >= 9 else { return ["Shuffle All Songs"] }
        let effectiveBpm = bpm < 62.0 ? (bpm * 2.0) : (bpm > 180.0 ? bpm * 0.5 : bpm)
        let s0 = moodScores[0], s1 = moodScores[1], s2 = moodScores[2], s3 = moodScores[3]
        let s4 = moodScores[4], s5 = moodScores[5], s6 = moodScores[6], s7 = moodScores[7]
        let s8 = moodScores[8]

        var channels: [String] = []

        // A) 8 Mood & Style Channels (disciplined thresholds to prevent over-assignment)
        var moodCandidates: [(name: String, score: Int)] = []
        if s0 >= 62 || (arousal >= 0.35 && valence >= 0.10 && effectiveBpm >= 115) {
            moodCandidates.append(("Energetic", s0))
        }
        if s1 >= 62 || (arousal <= -0.20 && valence >= -0.25 && effectiveBpm <= 102) {
            moodCandidates.append(("Relax", s1))
        }
        if s2 >= 62 || (valence >= 0.25 && arousal >= -0.05 && arousal <= 0.65) {
            moodCandidates.append(("Upbeat", s2))
        }
        if s3 >= 62 || (arousal >= -0.65 && arousal <= 0.0 && valence >= -0.30 && valence <= 0.35 && effectiveBpm <= 110) {
            moodCandidates.append(("Mellow", s3))
        }
        if s4 >= 58 || (valence <= -0.15 && arousal >= -0.55 && arousal <= 0.35) {
            moodCandidates.append(("Emotional", s4))
        }
        if s7 >= 65 || arousal >= 0.65 || effectiveBpm >= 148 {
            moodCandidates.append(("Extreme", s7))
        }
        if s6 >= 58 || (effectiveBpm >= 108 && effectiveBpm <= 138 && arousal >= 0.22) {
            moodCandidates.append(("Dance", s6))
        }
        if s5 >= 58 || (effectiveBpm >= 82 && effectiveBpm <= 116 && arousal >= -0.35 && arousal <= 0.20) {
            moodCandidates.append(("Lounge", s5))
        }

        // Keep at most top 3 mood channels by STMO score so tracks stay distinctly categorized
        if moodCandidates.count > 3 {
            moodCandidates = Array(moodCandidates.sorted { $0.score > $1.score }.prefix(3))
        }

        // Fallback: if 0 mood channels qualified, assign single top STMO score from slots 0..7
        if moodCandidates.isEmpty {
            let moodNames8 = ["Energetic", "Relax", "Upbeat", "Mellow", "Emotional", "Lounge", "Dance", "Extreme"]
            var bestIdx = 0
            var bestScore = moodScores[0]
            for i in 1..<8 {
                if moodScores[i] > bestScore {
                    bestScore = moodScores[i]
                    bestIdx = i
                }
            }
            moodCandidates.append((moodNames8[bestIdx], bestScore))
        }

        channels.append(contentsOf: moodCandidates.map { $0.name })

        // B) 5 Time-of-Day Channels with coherent circadian bounding guards
        var timeCandidates: [String] = []
        // Morning (05:00 - 10:00): fresh, positive valence, moderate energy & tempo
        if (s2 >= 60 || s8 >= 62 || s1 >= 60 || valence >= 0.20) && (arousal >= -0.20 && arousal <= 0.35) && (effectiveBpm >= 85 && effectiveBpm <= 128) {
            timeCandidates.append("Morning")
        }
        // Daytime (10:00 - 17:00): active, vibrant, higher energy & tempo
        if (s0 >= 60 || s2 >= 60 || s6 >= 60 || valence >= 0.12) && (arousal >= 0.10) && (effectiveBpm >= 100) {
            timeCandidates.append("Daytime")
        }
        // Evening (17:00 - 21:00): smooth, unwinding, moderate-low energy
        if (s3 >= 60 || s1 >= 60 || s5 >= 58) && (arousal >= -0.45 && arousal <= 0.15) && (effectiveBpm >= 75 && effectiveBpm <= 116) {
            timeCandidates.append("Evening")
        }
        // Night (21:00 - 00:00): atmospheric, moody/lounge, lower valence & energy
        if (s5 >= 58 || s4 >= 58 || s3 >= 60) && (arousal <= 0.10 && valence <= 0.20) && (effectiveBpm <= 112) {
            timeCandidates.append("Night")
        }
        // Midnight (00:00 - 05:00): deep, calm, slow tempo
        if (s1 >= 60 || s3 >= 60) && (arousal <= -0.10) && (effectiveBpm <= 92) {
            timeCandidates.append("Midnight")
        }

        // Circadian Fallback: guarantee at least 1 Time-of-Day channel
        if timeCandidates.isEmpty {
            if arousal >= 0.20 || effectiveBpm >= 122 {
                timeCandidates.append("Daytime")
            } else if arousal <= -0.20 || effectiveBpm <= 85 {
                timeCandidates.append("Midnight")
            } else if valence >= 0.15 {
                timeCandidates.append("Morning")
            } else if arousal <= 0.05 {
                timeCandidates.append("Night")
            } else {
                timeCandidates.append("Evening")
            }
        }

        channels.append(contentsOf: timeCandidates)

        // C) Global Device Channel (14th channel: includes all 12-Tone analyzed tracks)
        channels.append("Shuffle All Songs")

        var uniqueChannels: [String] = []
        for c in channels {
            if !uniqueChannels.contains(c) { uniqueChannels.append(c) }
        }
        return uniqueChannels
    }

    // -----------------------------------------------------------------------
    // 3. Binary Payload Builder (Pure Swift)
    // -----------------------------------------------------------------------
    public func buildSMFMPayload(
        bpm: Double,
        moodScores: [Int],
        highlightMs: Int,
        template: Data = SenseMeEngine.templateData
    ) -> Data {
        guard moodScores.count == 10, template.count >= 3270 else {
            return Data()
        }

        var payload = Data()
        payload.append(contentsOf: [0x53, 0x4D, 0x46, 0x4D]) // "SMFM"

        func makeHeader(tag: String, length: Int) -> Data {
            var h = Data(tag.utf8)
            h.append(contentsOf: [0x53, 0x54, 0x41, 0x45]) // STAE
            h.append(contentsOf: [0x4D, 0x4D, 0x4C, 0x57]) // MMLW
            h.append(contentsOf: [0x01, 0x00, 0x80, 0x00]) // Flags
            let uLen = UInt32(length)
            h.append(contentsOf: [
                UInt8((uLen >> 24) & 0xFF), UInt8((uLen >> 16) & 0xFF), UInt8((uLen >> 8) & 0xFF), UInt8(uLen & 0xFF)
            ])
            return h
        }

        // 1. GBPM (4 bytes)
        let bpmFloat = Float(bpm)
        var bpmBits = bpmFloat.bitPattern.bigEndian
        let gbpmData = Data(bytes: &bpmBits, count: 4)
        payload.append(makeHeader(tag: "GBPM", length: 4))
        payload.append(gbpmData)

        // 2. STBF (36 bytes from template)
        let stbfStart = 4 + 20 + 4 + 20
        let stbfData = template.subdata(in: stbfStart..<stbfStart + 36)
        payload.append(makeHeader(tag: "STBF", length: 36))
        payload.append(stbfData)

        // 3. STSA (8 bytes: [Start_ms, End_ms] UInt32 big-endian, 15s Sabi chorus window)
        var startMsVal = UInt32(max(0, highlightMs)).bigEndian
        var endMsVal = UInt32(max(0, highlightMs) + 15_000).bigEndian
        var stsaData = Data()
        stsaData.append(Data(bytes: &startMsVal, count: 4))
        stsaData.append(Data(bytes: &endMsVal, count: 4))
        payload.append(makeHeader(tag: "STSA", length: 8))
        payload.append(stsaData)

        // 4. STMO (160 bytes: 10 moods x 4 quartiles)
        var stmoData = Data()
        for m in 0..<10 {
            let score = UInt8(max(0, min(100, moodScores[m])))
            for q in 0..<4 {
                stmoData.append(contentsOf: [0x01, UInt8(m), UInt8(q), score])
            }
        }
        payload.append(makeHeader(tag: "STMO", length: 160))
        payload.append(stmoData)

        // 5. STHF (160 bytes from template)
        let sthfStart = 4 + 20 + 4 + 20 + 36 + 20 + 8 + 20 + 160 + 20
        let sthfData = template.subdata(in: sthfStart..<sthfStart + 160)
        payload.append(makeHeader(tag: "STHF", length: 160))
        payload.append(sthfData)

        // 6. STMM (2778 bytes from template with updated BPM)
        let stmmStart = 4 + 20 + 4 + 20 + 36 + 20 + 8 + 20 + 160 + 20 + 160 + 20
        var stmmData = template.subdata(in: stmmStart..<stmmStart + 2778)
        stmmData.replaceSubrange(32..<36, with: gbpmData)
        stmmData.replaceSubrange(90..<94, with: gbpmData)
        payload.append(makeHeader(tag: "STMM", length: 2778))
        payload.append(stmmData)

        return payload
    }

    // -----------------------------------------------------------------------
    // 4. Non-Destructive Injection (Pure Swift)
    // -----------------------------------------------------------------------
    public func injectFLAC(fileURL: URL, payload: Data) throws {
        let origAttr = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        let origCreation = origAttr?[.creationDate] as? Date
        let origMod = origAttr?[.modificationDate] as? Date

        let fileData = try Data(contentsOf: fileURL)
        guard fileData.count >= 4 && fileData.starts(with: [0x66, 0x4C, 0x61, 0x43]) else {
            throw NSError(domain: "SenseMeEngine", code: 1, userInfo: [NSLocalizedDescriptionKey: "Not a valid FLAC file"])
        }

        var offset = 4
        var isLast = false
        var blocks: [(type: Int, data: Data)] = []

        while !isLast && offset + 4 <= fileData.count {
            let b0 = fileData[offset]
            isLast = (b0 & 0x80) != 0
            let bType = Int(b0 & 0x7F)
            let bLen = (Int(fileData[offset+1]) << 16) | (Int(fileData[offset+2]) << 8) | Int(fileData[offset+3])
            offset += 4
            guard offset + bLen <= fileData.count else { break }
            let bData = fileData.subdata(in: offset..<offset+bLen)
            offset += bLen
            blocks.append((bType, bData))
        }

        let audioFrames = fileData.subdata(in: offset..<fileData.count)

        // Filter out existing SMFM application block
        var newBlocks: [(type: Int, data: Data)] = []
        var inserted = false

        for (bType, bData) in blocks {
            if bType == 2 && bData.starts(with: [0x53, 0x4D, 0x46, 0x4D]) {
                continue
            }
            if bType == 1 && !inserted { // PADDING
                newBlocks.append((2, payload))
                inserted = true
            }
            newBlocks.append((bType, bData))
        }

        if !inserted {
            newBlocks.append((2, payload))
        }

        var outData = Data([0x66, 0x4C, 0x61, 0x43])
        for i in 0..<newBlocks.count {
            let isFinal = (i == newBlocks.count - 1)
            let bType = newBlocks[i].type
            let bData = newBlocks[i].data
            let b0 = (isFinal ? 0x80 : 0x00) | UInt8(bType & 0x7F)
            let bLen = bData.count
            outData.append(contentsOf: [
                b0, UInt8((bLen >> 16) & 0xFF), UInt8((bLen >> 8) & 0xFF), UInt8(bLen & 0xFF)
            ])
            outData.append(bData)
        }
        outData.append(audioFrames)

        do {
            try outData.write(to: fileURL, options: .atomic)
        } catch {
            try outData.write(to: fileURL, options: [])
        }

        AudioTagger.restoreTimestamps(fileURL: fileURL, creationDate: origCreation, modificationDate: origMod)
    }

    public func injectMP3(fileURL: URL, payload: Data) throws {
        let origAttr = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        let origCreation = origAttr?[.creationDate] as? Date
        let origMod = origAttr?[.modificationDate] as? Date

        let fileData = try Data(contentsOf: fileURL)
        guard fileData.count >= 10 else {
            throw NSError(domain: "SenseMeEngine", code: 1, userInfo: [NSLocalizedDescriptionKey: "File too small to be valid MP3"])
        }

        var audioOffset = 0
        var existingFrames: [Data] = []

        if fileData.starts(with: [0x49, 0x44, 0x33]) { // "ID3"
            let version = fileData[3]
            let flags = fileData[5]
            let tagSize = (Int(fileData[6] & 0x7F) << 21) |
                          (Int(fileData[7] & 0x7F) << 14) |
                          (Int(fileData[8] & 0x7F) << 7)  |
                          Int(fileData[9] & 0x7F)
            audioOffset = 10 + tagSize

            var offset = 10
            let tagLimit = min(audioOffset, fileData.count)

            // Skip extended header if present
            if (flags & 0x40) != 0 && offset + 4 <= tagLimit {
                if version == 4 {
                    let extSize = (Int(fileData[offset]) << 21) | (Int(fileData[offset+1]) << 14) | (Int(fileData[offset+2]) << 7) | Int(fileData[offset+3])
                    offset += max(4, extSize)
                } else if version == 3 {
                    let extSize = (Int(fileData[offset]) << 24) | (Int(fileData[offset+1]) << 16) | (Int(fileData[offset+2]) << 8) | Int(fileData[offset+3])
                    offset += max(4, extSize + 4)
                }
            }

            if version == 3 || version == 4 {
                while offset + 10 <= tagLimit {
                    let idData = fileData.subdata(in: offset..<offset+4)
                    guard idData[0] != 0, let frameID = String(data: idData, encoding: .ascii),
                          frameID.allSatisfy({ $0.isLetter || $0.isNumber }) else {
                        break
                    }
                    let fSize: Int
                    if version == 4 {
                        fSize = (Int(fileData[offset+4]) << 21) | (Int(fileData[offset+5]) << 14) | (Int(fileData[offset+6]) << 7) | Int(fileData[offset+7])
                    } else {
                        fSize = (Int(fileData[offset+4]) << 24) | (Int(fileData[offset+5]) << 16) | (Int(fileData[offset+6]) << 8) | Int(fileData[offset+7])
                    }
                    offset += 10
                    guard offset + fSize <= tagLimit else { break }
                    let frameContent = fileData.subdata(in: offset..<offset+fSize)
                    offset += fSize

                    // Skip existing SMFM GEOB or PRIV frames
                    if frameID == "GEOB" || frameID == "PRIV" {
                        if frameContent.range(of: Data([0x53, 0x4D, 0x46, 0x4D])) != nil ||
                           frameContent.range(of: Data([0x47, 0x42, 0x50, 0x4D])) != nil {
                            continue
                        }
                    }

                    // Keep existing frame as standard ID3v2.3
                    var rawFrame = Data()
                    rawFrame.append(idData)
                    let uSize = UInt32(fSize)
                    rawFrame.append(contentsOf: [
                        UInt8((uSize >> 24) & 0xFF), UInt8((uSize >> 16) & 0xFF), UInt8((uSize >> 8) & 0xFF), UInt8(uSize & 0xFF)
                    ])
                    rawFrame.append(contentsOf: [0x00, 0x00])
                    rawFrame.append(frameContent)
                    existingFrames.append(rawFrame)
                }
            }
        }

        let audioStream = fileData.subdata(in: min(audioOffset, fileData.count)..<fileData.count)

        // 1. Build GEOB frame (desc="SMFM")
        var geobContent = Data()
        geobContent.append(0x00) // 0 = ISO-8859-1
        geobContent.append(contentsOf: [UInt8]("application/octet-stream\0".utf8)) // MIME
        geobContent.append(0x00) // Filename: empty null-terminated
        geobContent.append(contentsOf: [UInt8]("SMFM\0".utf8)) // Description
        geobContent.append(payload)

        var geobFrame = Data()
        geobFrame.append("GEOB".data(using: .ascii)!)
        let geobSize = UInt32(geobContent.count)
        geobFrame.append(contentsOf: [
            UInt8((geobSize >> 24) & 0xFF), UInt8((geobSize >> 16) & 0xFF), UInt8((geobSize >> 8) & 0xFF), UInt8(geobSize & 0xFF)
        ])
        geobFrame.append(contentsOf: [0x00, 0x00])
        geobFrame.append(geobContent)

        // 2. Build PRIV frame (owner="SMFM")
        var privContent = Data()
        privContent.append(contentsOf: [UInt8]("SMFM\0".utf8)) // Owner
        privContent.append(payload)

        var privFrame = Data()
        privFrame.append("PRIV".data(using: .ascii)!)
        let privSize = UInt32(privContent.count)
        privFrame.append(contentsOf: [
            UInt8((privSize >> 24) & 0xFF), UInt8((privSize >> 16) & 0xFF), UInt8((privSize >> 8) & 0xFF), UInt8(privSize & 0xFF)
        ])
        privFrame.append(contentsOf: [0x00, 0x00])
        privFrame.append(privContent)

        // 3. Assemble all frames
        var allFrames = Data()
        for f in existingFrames {
            allFrames.append(f)
        }
        allFrames.append(geobFrame)
        allFrames.append(privFrame)

        // 4. Construct ID3v2.3 header
        var header = Data([0x49, 0x44, 0x33, 0x03, 0x00, 0x00])
        let synchsafe = AudioTagger.synchsafeBytes(allFrames.count)
        header.append(contentsOf: synchsafe)

        // 5. Combine and write safely
        var output = Data()
        output.append(header)
        output.append(allFrames)
        output.append(audioStream)

        do {
            try output.write(to: fileURL, options: .atomic)
        } catch {
            try output.write(to: fileURL, options: [])
        }

        AudioTagger.restoreTimestamps(fileURL: fileURL, creationDate: origCreation, modificationDate: origMod)
    }

    // -----------------------------------------------------------------------
    // 5. High-Level DSP Analysis & Injection Execution
    // -----------------------------------------------------------------------
    public func analyzeAndInject(fileURL: URL, forceReanalyze: Bool = false) async throws -> SenseMeInfo {
        // High-Speed On-Board Acoustic Analyzer (Pure Swift / AVFoundation + Accelerate)
        return try await analyzeTrackOnBoardAsync(fileURL: fileURL, injectSMFM: true, forceReanalyze: forceReanalyze)
    }

    public func analyzeAndInjectPureSwift(fileURL: URL, forceReanalyze: Bool = false) throws -> SenseMeInfo {
        return try analyzeTrackOnBoard(fileURL: fileURL, injectSMFM: true, forceReanalyze: forceReanalyze)
    }

    /// Async entry point that uses native `AVURLAsset.load` without blocking the cooperative thread pool.
    public func analyzeTrackOnBoardAsync(
        fileURL: URL,
        metadata: AudioFileMetadata? = nil,
        injectSMFM: Bool = true,
        forceReanalyze: Bool = false
    ) async throws -> SenseMeInfo {
        let didStartAccess = fileURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccess {
                fileURL.stopAccessingSecurityScopedResource()
            }
        }

        if !forceReanalyze {
            let existing = inspect(fileURL: fileURL)
            if existing.isAnalyzed && existing.bpm > 0 {
                return existing
            }
        }

        let meta = metadata ?? AudioTagger.shared.readMetadata(fileURL: fileURL)
        let asset = AVURLAsset(url: fileURL)

        var durationSec: Double = 0.0
        if let dur = try? await asset.load(.duration) {
            let sec = CMTimeGetSeconds(dur)
            if sec.isFinite && sec > 0 {
                durationSec = sec
            }
        }
        let audioTrack = (try? await asset.loadTracks(withMediaType: .audio))?.first
        let duration = (durationSec.isFinite && durationSec > 5.0) ? durationSec : (meta?.durationSeconds ?? 180.0)

        return try computeAndInjectSenseMe(
            fileURL: fileURL,
            asset: asset,
            audioTrack: audioTrack,
            duration: duration,
            meta: meta,
            injectSMFM: injectSMFM
        )
    }

    // -----------------------------------------------------------------------
    // Native High-Speed On-Board Acoustic Analyzer (Pure Swift / AVFoundation + vDSP)
    // Extracts real PCM audio samples with autocorrelation BPM, spectral
    // brightness/flatness/bass ratio, and Sony Walkman 12 Tone classification.
    // -----------------------------------------------------------------------
    public func analyzeTrackOnBoard(
        fileURL: URL,
        metadata: AudioFileMetadata? = nil,
        injectSMFM: Bool = true,
        forceReanalyze: Bool = false
    ) throws -> SenseMeInfo {
        let didStartAccess = fileURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccess {
                fileURL.stopAccessingSecurityScopedResource()
            }
        }

        // 1. If file already contains a valid Sony SMFM payload, parse it directly (unless forcing reanalysis)
        if !forceReanalyze {
            let existing = inspect(fileURL: fileURL)
            if existing.isAnalyzed && existing.bpm > 0 {
                return existing
            }
        }

        // 2. Read metadata if not supplied
        let meta = metadata ?? AudioTagger.shared.readMetadata(fileURL: fileURL)
        let asset = AVURLAsset(url: fileURL)

        var durationSec: Double = 0.0
        var audioTrack: AVAssetTrack? = nil
        let sem = DispatchSemaphore(value: 0)
        Task.detached(priority: .utility) {
            if let dur = try? await asset.load(.duration) {
                let sec = CMTimeGetSeconds(dur)
                if sec.isFinite && sec > 0 {
                    durationSec = sec
                }
            }
            if let tracks = try? await asset.loadTracks(withMediaType: .audio) {
                audioTrack = tracks.first
            }
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 2.0)

        let duration = (durationSec.isFinite && durationSec > 5.0) ? durationSec : (meta?.durationSeconds ?? 180.0)

        return try computeAndInjectSenseMe(
            fileURL: fileURL,
            asset: asset,
            audioTrack: audioTrack,
            duration: duration,
            meta: meta,
            injectSMFM: injectSMFM
        )
    }

    private struct AcousticFeatures {
        var rmsEnergy: Double = 0.12
        var peakAmplitude: Double = 0.50
        var dynamicVariance: Double = 0.35
        var zeroCrossingRate: Double = 0.14
        var brightness: Double = 0.22       // Normalized spectral centroid [0, 1]
        var flatness: Double = 0.04         // Spectral flatness (Wiener entropy) [0, 1]
        var bassRatio: Double = 0.22        // Fraction of spectral energy <= 150 Hz [0, 1]
        var onsetDensity: Double = 1.4      // Normalized percussive onset density
        var pulseClarity: Double = 0.35     // Autocorrelation peak ratio [0, 1]
        var detectedBpm: Double = 0.0       // Autocorrelation BPM (0 if inconclusive)
        var highlightSec: Double = 0.0      // Acoustic energy peak time in seconds
    }

    private func extractAcousticFeatures(asset: AVURLAsset, audioTrack: AVAssetTrack, duration: Double) -> AcousticFeatures? {
        guard let reader = try? AVAssetReader(asset: asset) else { return nil }

        let sampleRate: Double = 11025.0
        // Analyze up to 24 seconds spanning the chorus/body of the track (15% .. 75%)
        let startSec = duration > 32.0 ? max(8.0, duration * 0.20) : 0.0
        let maxWindow = min(24.0, max(4.0, duration - startSec))
        reader.timeRange = CMTimeRange(
            start: CMTime(seconds: startSec, preferredTimescale: 44100),
            duration: CMTime(seconds: maxWindow, preferredTimescale: 44100)
        )

        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVNumberOfChannelsKey: 1,
            AVSampleRateKey: sampleRate
        ]

        let trackOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: outputSettings)
        guard reader.canAdd(trackOutput) else { return nil }
        reader.add(trackOutput)
        guard reader.startReading() else { return nil }

        var samples: [Float] = []
        samples.reserveCapacity(Int(maxWindow * sampleRate) + 4096)

        while let sampleBuffer = trackOutput.copyNextSampleBuffer() {
            guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
            let byteLength = CMBlockBufferGetDataLength(blockBuffer)
            let floatCount = byteLength / MemoryLayout<Float>.size
            guard floatCount > 0 else { continue }
            var chunk = [Float](repeating: 0, count: floatCount)
            CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: byteLength, destination: &chunk)
            samples.append(contentsOf: chunk)
        }

        let n = samples.count
        guard n >= 4096 else { return nil }

        var features = AcousticFeatures()

        // 1. Global RMS, Peak, Zero Crossing Rate
        var globalRms: Float = 0
        vDSP_rmsqv(samples, 1, &globalRms, vDSP_Length(n))
        var peakVal: Float = 0
        vDSP_maxmgv(samples, 1, &peakVal, vDSP_Length(n))

        var zeroCrossings = 0
        var prev = samples[0]
        for i in 1..<n {
            let cur = samples[i]
            if (cur >= 0 && prev < 0) || (cur < 0 && prev >= 0) {
                zeroCrossings += 1
            }
            prev = cur
        }
        features.rmsEnergy = Double(globalRms)
        features.peakAmplitude = Double(peakVal)
        features.zeroCrossingRate = Double(zeroCrossings) / Double(n)

        // 2. Frame-based RMS & FFT Spectral Features (frameSize = 512, hopSize = 256)
        let frameSize = 512
        let hopSize = 256
        let halfN = frameSize / 2
        let log2n = vDSP_Length(9) // 2^9 = 512
        let frameRate = sampleRate / Double(hopSize) // ~43.066 Hz
        let frameCount = (n - frameSize) / hopSize + 1
        guard frameCount > 16 else { return features }

        var frameRms = [Double](repeating: 0, count: frameCount)
        var onsetEnv = [Double](repeating: 0, count: frameCount)

        // Prepare Hann window and FFT setup
        var hannWindow = [Float](repeating: 0, count: frameSize)
        vDSP_hann_window(&hannWindow, vDSP_Length(frameSize), Int32(vDSP_HANN_NORM))

        let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
        defer { if let setup = fftSetup { vDSP_destroy_fftsetup(setup) } }

        var windowed = [Float](repeating: 0, count: frameSize)
        var realBuf = [Float](repeating: 0, count: halfN)
        var imagBuf = [Float](repeating: 0, count: halfN)
        var magSq = [Float](repeating: 0, count: halfN)
        var prevMag = [Float](repeating: 0, count: halfN)

        var centroidSum: Double = 0
        var flatnessSum: Double = 0
        var bassRatioSum: Double = 0
        var spectralFrames = 0
        var totalFluxSum: Double = 0
        var totalMagSum: Double = 0

        let nyquist = sampleRate / 2.0
        let binHz = nyquist / Double(halfN)
        let bassMaxBin = max(1, Int(150.0 / binHz))

        for f in 0..<frameCount {
            let startIdx = f * hopSize
            // Frame RMS
            var rms: Float = 0
            samples.withUnsafeBufferPointer { buf in
                vDSP_rmsqv(buf.baseAddress! + startIdx, 1, &rms, vDSP_Length(frameSize))
            }
            frameRms[f] = Double(rms)

            // FFT for spectral flux (every frame) and spectral shape (every 2nd frame)
            if let setup = fftSetup {
                samples.withUnsafeBufferPointer { buf in
                    vDSP_vmul(buf.baseAddress! + startIdx, 1, hannWindow, 1, &windowed, 1, vDSP_Length(frameSize))
                }
                realBuf.withUnsafeMutableBufferPointer { rPtr in
                    imagBuf.withUnsafeMutableBufferPointer { iPtr in
                        var split = DSPSplitComplex(realp: rPtr.baseAddress!, imagp: iPtr.baseAddress!)
                        windowed.withUnsafeBufferPointer { wPtr in
                            wPtr.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { cPtr in
                                vDSP_ctoz(cPtr, 2, &split, 1, vDSP_Length(halfN))
                            }
                        }
                        vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                        vDSP_zvmags(&split, 1, &magSq, 1, vDSP_Length(halfN))
                    }
                }

                // Spectral flux for onset envelope (half-wave rectified magnitude difference)
                var flux: Double = 0
                var frameMagTotal: Double = 0
                for b in 1..<halfN {
                    let m = sqrt(max(0.0, Double(magSq[b])))
                    let diff = m - Double(prevMag[b])
                    if diff > 0 { flux += diff }
                    frameMagTotal += m
                    prevMag[b] = Float(m)
                }
                onsetEnv[f] = flux
                totalFluxSum += flux
                totalMagSum += frameMagTotal

                // Spectral centroid, flatness, and bass ratio every 2nd frame
                if f % 2 == 0 {
                    var weightedFreqSum: Double = 0
                    var magSum: Double = 0
                    var logMagSum: Double = 0
                    var totalPower: Double = 0
                    var bassPower: Double = 0

                    for b in 1..<halfN {
                        let p = max(0.0, Double(magSq[b]))
                        let m = sqrt(p)
                        weightedFreqSum += (Double(b) * binHz) * m
                        magSum += m
                        logMagSum += log(m + 1e-9)
                        totalPower += p
                        if b <= bassMaxBin {
                            bassPower += p
                        }
                    }

                    if magSum > 1e-6 && totalPower > 1e-9 {
                        let centroidHz = weightedFreqSum / magSum
                        centroidSum += min(1.0, centroidHz / nyquist)
                        let geoMean = exp(logMagSum / Double(halfN - 1))
                        let arithMean = (magSum / Double(halfN - 1)) + 1e-9
                        flatnessSum += min(1.0, geoMean / arithMean)
                        bassRatioSum += min(1.0, bassPower / totalPower)
                        spectralFrames += 1
                    }
                }
            } else {
                // Fallback energy onset if FFT setup failed
                if f > 0 {
                    onsetEnv[f] = max(0.0, frameRms[f] - frameRms[f - 1])
                }
            }
        }

        // Dynamic variance: std(RMS) / (mean(RMS) + eps)
        let meanRms = frameRms.reduce(0.0, +) / Double(frameCount)
        let varRms = frameRms.reduce(0.0) { $0 + ($1 - meanRms) * ($1 - meanRms) } / Double(frameCount)
        features.dynamicVariance = min(1.5, sqrt(varRms) / (meanRms + 1e-6))

        if spectralFrames > 0 {
            features.brightness = centroidSum / Double(spectralFrames)
            features.flatness = flatnessSum / Double(spectralFrames)
            features.bassRatio = bassRatioSum / Double(spectralFrames)
        }

        if totalMagSum > 1e-6 {
            // Scale-invariant onset density centered around ~1.5
            features.onsetDensity = 6.0 * (totalFluxSum / (totalMagSum + 1e-6))
        }

        // 3. Autocorrelation Tempo (BPM) & Bounded Pulse Clarity
        let maxOnset = onsetEnv.max() ?? 0.0
        if maxOnset > 1e-6 {
            let normOnset = onsetEnv.map { $0 / maxOnset }
            let meanOnset = normOnset.reduce(0.0, +) / Double(normOnset.count)
            let centered = normOnset.map { $0 - meanOnset }

            let lagMin = max(1, Int((60.0 * frameRate / 200.0).rounded()))
            let lagMax = min(centered.count / 2, Int((60.0 * frameRate / 55.0).rounded()))

            var r0: Double = 0
            for i in 0..<centered.count {
                r0 += centered[i] * centered[i]
            }

            if r0 > 1e-6 && lagMax > lagMin {
                var bestWeighted: Double = -Double.infinity
                var bestLag = lagMin
                var maxRawCorr: Double = 0.0

                for lag in lagMin...lagMax {
                    var sum: Double = 0
                    let limit = centered.count - lag
                    for i in 0..<limit {
                        sum += centered[i] * centered[i + lag]
                    }
                    if sum > maxRawCorr {
                        maxRawCorr = sum
                    }
                    let candBpm = 60.0 * frameRate / Double(lag)
                    let logDist = log2(candBpm / 115.0) / 0.55
                    let prior = exp(-0.5 * logDist * logDist)
                    let weighted = sum * prior
                    if weighted > bestWeighted {
                        bestWeighted = weighted
                        bestLag = lag
                    }
                }

                let clarity = max(0.0, min(1.0, maxRawCorr / (r0 + 1e-6)))
                features.pulseClarity = clarity
                if clarity >= 0.08 {
                    features.detectedBpm = 60.0 * frameRate / Double(bestLag)
                }
            }
        }

        // 4. Acoustic Highlight (Sabi / Chorus) Peak Detection via ~6s moving-average RMS window
        let smoothFrames = max(1, min(frameCount / 3, Int(6.0 * frameRate)))
        var runningSum = 0.0
        var bestWindowAvg = -1.0
        var bestStartFrame = 0
        for f in 0..<frameCount {
            runningSum += frameRms[f]
            if f >= smoothFrames {
                runningSum -= frameRms[f - smoothFrames]
            }
            if f >= smoothFrames - 1 {
                let avg = runningSum / Double(smoothFrames)
                if avg > bestWindowAvg {
                    bestWindowAvg = avg
                    bestStartFrame = f - smoothFrames + 1
                }
            }
        }
        let peakTimeInWindow = Double(bestStartFrame) / frameRate
        let candidateHighlight = startSec + peakTimeInWindow
        if duration > 25.0 {
            features.highlightSec = max(10.0, min(candidateHighlight, duration - 15.0)).rounded(toPlaces: 1)
        } else {
            features.highlightSec = 0.0
        }

        return features
    }

    private func computeAndInjectSenseMe(
        fileURL: URL,
        asset: AVURLAsset,
        audioTrack: AVAssetTrack?,
        duration: Double,
        meta: AudioFileMetadata?,
        injectSMFM: Bool
    ) throws -> SenseMeInfo {
        let features: AcousticFeatures
        if let track = audioTrack, let extracted = extractAcousticFeatures(asset: asset, audioTrack: track, duration: duration) {
            features = extracted
        } else {
            features = AcousticFeatures()
        }

        let g = (meta?.genre ?? "").lowercased()

        // 4. Determine Tempo (BPM) from autocorrelation, falling back to genre/acoustic estimate only if inconclusive
        var bpm: Double
        if features.detectedBpm >= 55.0 && features.detectedBpm <= 200.0 {
            bpm = features.detectedBpm
        } else if g.contains("fast") || g.contains("dance") || g.contains("house") || g.contains("edm") || g.contains("techno") {
            bpm = 126.0
        } else if g.contains("slow") || g.contains("ballad") || g.contains("ambient") || g.contains("chill") {
            bpm = 78.0
        } else if g.contains("hip-hop") || g.contains("rap") || g.contains("r&b") {
            bpm = 92.0
        } else if g.contains("rock") || g.contains("metal") || g.contains("punk") {
            bpm = 135.0
        } else if g.contains("reggae") || g.contains("latin") {
            bpm = 100.0
        } else if g.contains("jazz") || g.contains("lounge") || g.contains("soul") {
            bpm = 95.0
        } else if g.contains("classical") || g.contains("acoustic") || g.contains("folk") {
            bpm = 88.0
        } else {
            bpm = max(68.0, min(168.0, 90.0 + (features.rmsEnergy * 150.0) + (features.zeroCrossingRate * 80.0)))
        }

        bpm = (bpm * 10.0).rounded() / 10.0
        let rawBpm = bpm
        let effectiveBpm = bpm < 62.0 ? (bpm * 2.0) : (bpm > 180.0 ? bpm * 0.5 : bpm)

        // 5. Unbiased, Zero-Centered Valence & Arousal Coordinates (-1.0 to +1.0)
        let normBpm = max(-1.0, min(1.0, (effectiveBpm - 110.0) / 50.0))
        let normRms = max(-1.0, min(1.0, (features.rmsEnergy - 0.12) / 0.10))
        let normOnset = max(-1.0, min(1.0, (features.onsetDensity - 1.5) / 1.5))
        let normBright = max(-1.0, min(1.0, (features.brightness - 0.22) / 0.14))
        let normFlatness = max(-1.0, min(1.0, (features.flatness - 0.05) / 0.05))
        let normPulse = max(-1.0, min(1.0, (features.pulseClarity - 0.35) * 2.5))
        let clampedDynVar = max(0.0, min(1.0, features.dynamicVariance))

        var genreValenceBonus = 0.0
        if g.contains("happy") || g.contains("pop") || g.contains("dance") || g.contains("funk") || g.contains("disco") || g.contains("upbeat") {
            genreValenceBonus = 0.40
        } else if g.contains("sad") || g.contains("emotional") || g.contains("ballad") || g.contains("dark") || g.contains("blues") || g.contains("melanchol") || g.contains("doom") || g.contains("goth") {
            genreValenceBonus = -0.45
        } else if g.contains("acoustic") || g.contains("folk") || g.contains("indie") {
            genreValenceBonus = 0.10
        }

        let arousal = max(-1.0, min(1.0,
            0.35 * normBpm +
            0.35 * normRms +
            0.20 * normOnset +
            0.10 * tanh(15.0 * features.flatness)
        )).rounded(toPlaces: 2)

        let valence = max(-1.0, min(1.0,
            0.35 * genreValenceBonus +
            0.35 * normBright +
            0.20 * normPulse +
            0.10 * normBpm -
            0.15 * max(0.0, normFlatness)
        )).rounded(toPlaces: 2)

        let highlightSec = features.highlightSec > 0
            ? features.highlightSec
            : max(15.0, min(duration * 0.35, 95.0)).rounded(toPlaces: 1)
        let highlightMs = Int(highlightSec * 1000)

        // 6. 10-Slot Sony STMO Mood Vector (0..9)
        let s0 = Int(max(0, min(100, 50.0 + 35.0 * arousal + 15.0 * normBpm))) // Energetic
        let s1 = Int(max(0, min(100, 50.0 - 35.0 * arousal - 15.0 * normBpm + 10.0 * valence))) // Relax
        let s2 = Int(max(0, min(100, 50.0 + 40.0 * valence + 10.0 * normBright))) // Upbeat
        let s3 = Int(max(0, min(100, 50.0 - 25.0 * arousal + 15.0 * (1.0 - clampedDynVar)))) // Mellow
        let s4 = Int(max(0, min(100, 35.0 + 35.0 * clampedDynVar - 30.0 * valence))) // Emotional
        let s5 = Int(max(0, min(100, 48.0 + 22.0 * (1.0 - abs(normBpm)) - 18.0 * abs(arousal)))) // Lounge
        var s6 = Int(max(0, min(100,
            35.0 * min(features.pulseClarity / 0.65, 1.0) +
            30.0 * min(features.bassRatio / 0.35, 1.0) +
            15.0 * ((normRms + 1.0) / 2.0) +
            20.0 * max(0.0, 1.0 - abs(effectiveBpm - 122.0) / 35.0)
        ))) // Dance
        var s7 = Int(max(0, min(100, 30.0 + 40.0 * arousal + 30.0 * min(5.0 * features.flatness, 1.0)))) // Extreme
        var s8 = Int(max(0, min(100,
            35.0 +
            25.0 * (1.0 - min(5.0 * features.flatness, 1.0)) +
            25.0 * clampedDynVar -
            30.0 * min(features.bassRatio / 0.30, 1.0) -
            15.0 * max(0.0, normRms)
        ))) // Acoustic
        var s9 = Int(max(0, min(100,
            20.0 +
            30.0 * min(features.pulseClarity / 0.60, 1.0) +
            30.0 * min(features.bassRatio / 0.35, 1.0) +
            20.0 * (1.0 - clampedDynVar)
        ))) // Electronic

        if g.contains("acoustic") || g.contains("folk") || g.contains("unplugged") { s8 = max(s8, 85) }
        if g.contains("electronic") || g.contains("synth") || g.contains("techno") || g.contains("edm") { s9 = max(s9, 85) }
        if g.contains("metal") || g.contains("hardcore") || g.contains("punk") { s7 = max(s7, 85) }
        if g.contains("dance") || g.contains("club") || g.contains("house") { s6 = max(s6, 85) }

        let moodScores = [s0, s1, s2, s3, s4, s5, s6, s7, s8, s9]

        // 7. Use the exact same channel classifier as parseSMFMPayload
        let uniqueChannels = Self.classifyChannels(
            bpm: bpm,
            moodScores: moodScores,
            valence: valence,
            arousal: arousal
        )

        // 8. Inject SMFM Payload if requested and format is FLAC or MP3
        let ext = fileURL.pathExtension.lowercased()
        if injectSMFM && (ext == "flac" || ext == "mp3") {
            let payload = buildSMFMPayload(bpm: bpm, moodScores: moodScores, highlightMs: highlightMs)
            if !payload.isEmpty {
                if ext == "flac" {
                    try injectFLAC(fileURL: fileURL, payload: payload)
                } else if ext == "mp3" {
                    try injectMP3(fileURL: fileURL, payload: payload)
                }
            }
        }

        return SenseMeInfo(
            isAnalyzed: true,
            bpm: bpm,
            rawBpm: rawBpm,
            valence: valence,
            arousal: arousal,
            moodScores: moodScores,
            channels: uniqueChannels,
            highlightSec: highlightSec
        )
    }
}

fileprivate extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let divisor = pow(10.0, Double(places))
        return (self * divisor).rounded() / divisor
    }
}
