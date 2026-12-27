import CoreGraphics

/// Draws the striped codes Apple can't, so a store card scans exactly like the plastic one.
nonisolated enum StripedCode {
    static func image(_ value: String, _ format: VaultBarcodeFormat) -> CGImage? {
        guard let modules = modules(value, format) else { return nil }
        let quiet = 11, scale = 6, height = 260
        let width = (modules.count + quiet * 2) * scale
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(gray: 0, alpha: 1)
        for (index, isBar) in modules.enumerated() where isBar {
            context.fill(CGRect(x: (index + quiet) * scale, y: 0, width: scale, height: height))
        }
        return context.makeImage()
    }

    /// One value for each thin stripe: `true` is black. `nil` when the text can't be this kind of code.
    static func modules(_ value: String, _ format: VaultBarcodeFormat) -> [Bool]? {
        switch format {
        case .ean13: ean13(value)
        case .ean8: ean8(value)
        case .code39: code39(value)
        case .itf: itf(value)
        default: nil
        }
    }

    // MARK: EAN & UPC

    private static let left = ["0001101", "0011001", "0010011", "0111101", "0100011", "0110001", "0101111", "0111011", "0110111", "0001011"]
    private static let parity = ["LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG", "LGGLLG", "LGGGLL", "LGLGLG", "LGLGGL", "LGGLGL"]
    private static func right(_ digit: Int) -> String { String(left[digit].map { $0 == "0" ? "1" : "0" }) }
    private static func bits(_ text: String) -> [Bool] { text.map { $0 == "1" } }

    private static func digits(_ value: String, count: Int) -> [Int]? {
        let all = value.compactMap { $0.isASCII ? $0.wholeNumberValue : nil }
        guard all.count == value.count, all.count == count else { return nil }
        // The last digit checks the others. Counting from the right, every second one is worth three.
        let sum = all.dropLast().reversed().enumerated().reduce(0) { $0 + $1.element * ($1.offset.isMultiple(of: 2) ? 3 : 1) }
        return (10 - sum % 10) % 10 == all.last ? all : nil
    }

    private static func ean13(_ value: String) -> [Bool]? {
        // A 12-digit UPC is the same code with a zero in front.
        guard let d = digits(value.count == 12 ? "0" + value : value, count: 13) else { return nil }
        let first = zip(d[1...6], parity[d[0]]).map { digit, side in side == "L" ? left[digit] : String(right(digit).reversed()) }
        return bits("101" + first.joined() + "01010" + d[7...12].map(right).joined() + "101")
    }

    private static func ean8(_ value: String) -> [Bool]? {
        guard let d = digits(value, count: 8) else { return nil }
        return bits("101" + d[0...3].map { left[$0] }.joined() + "01010" + d[4...7].map(right).joined() + "101")
    }

    // MARK: Code 39

    private static let letters = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%*")
    /// Nine stripes for each letter, black first. 1 is wide.
    private static let wide = [
        "000110100", "100100001", "001100001", "101100000", "000110001", "100110000", "001110000", "000100101", "100100100", "001100100",
        "100001001", "001001001", "101001000", "000011001", "100011000", "001011000", "000001101", "100001100", "001001100", "000011100",
        "100000011", "001000011", "101000010", "000010011", "100010010", "001010010", "000000111", "100000110", "001000110", "000010110",
        "110000001", "011000001", "111000000", "010010001", "110010000", "011010000", "010000101", "110000100", "011000100", "010101000",
        "010100010", "010001010", "000101010", "010010100",
    ]

    private static func code39(_ value: String) -> [Bool]? {
        guard !value.isEmpty, !value.contains("*") else { return nil }
        var result: [Bool] = []
        for letter in "*" + value + "*" {
            guard let index = letters.firstIndex(of: letter) else { return nil }
            if !result.isEmpty { result.append(false) }
            for (place, size) in wide[index].enumerated() { result += Array(repeating: place.isMultiple(of: 2), count: size == "1" ? 3 : 1) }
        }
        return result
    }

    // MARK: Interleaved 2 of 5

    private static let two5 = ["00110", "10001", "01001", "11000", "00101", "10100", "01100", "00011", "10010", "01010"]

    private static func itf(_ value: String) -> [Bool]? {
        let d = value.compactMap { $0.isASCII ? $0.wholeNumberValue : nil }
        guard d.count == value.count, !d.isEmpty, d.count.isMultiple(of: 2) else { return nil }
        var result = bits("1010")
        for pair in stride(from: 0, to: d.count, by: 2) {
            for (bar, space) in zip(two5[d[pair]], two5[d[pair + 1]]) {
                result += Array(repeating: true, count: bar == "1" ? 3 : 1) + Array(repeating: false, count: space == "1" ? 3 : 1)
            }
        }
        return result + bits("11101")
    }
}
