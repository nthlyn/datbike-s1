import Foundation

/// Viết số và chữ tắt ra thành chữ. Giọng Quỳnh Như gặp chữ số thì đọc bậy.
enum Spelling {
    static func spelled(_ text: String) -> String {
        text.split(separator: " ").reduce(into: [String]()) { words, piece in
            words.append(word(String(piece), after: words.last))
        }.joined(separator: " ")
    }

    private static let shortForms = [
        "KCN": "khu công nghiệp", "KDC": "khu dân cư", "KĐT": "khu đô thị", "TP": "thành phố", "TP.": "thành phố",
    ]
    private static let letters: [Character: String] = [
        "A": "a", "B": "bê", "C": "xê", "D": "đê", "Đ": "đê", "E": "e", "G": "gờ", "H": "hát", "K": "ca", "L": "lờ",
        "M": "mờ", "N": "nờ", "P": "pê", "Q": "quy", "R": "rờ", "S": "sờ", "T": "tê", "V": "vê", "X": "ích",
    ]

    private static func word(_ piece: String, after previous: String?) -> String {
        if let full = shortForms[piece] { return full }
        // Dấu câu dính sau chữ thì để nguyên.
        let core = piece.prefix { $0.isLetter || $0.isNumber || "/.,-".contains($0) }.trimmedEnd(of: ".,-/")
        let tail = String(piece.dropFirst(core.count))
        guard core.contains(where: \.isNumber) || core.count == 1 else { return piece }
        if let date = date(core, after: previous) { return date + tail }
        // "4,2" là số lẻ.
        let halves = core.split(separator: ",")
        if halves.count == 2, let whole = Int(halves[0]), halves[1].allSatisfy(\.isASCIIDigit) {
            return "\(number(whole)) phẩy \(number(digits: halves[1]))\(tail)"
        }
        if core.count == 1, let letter = core.first, !letter.isNumber {
            return (letter.isUppercase ? letters[letter] ?? core : core) + tail
        }
        // "N1A", "10B", "123/45": tách thành từng cụm số và từng chữ cái.
        var parts: [String] = [], run = ""
        func close() {
            if !run.isEmpty { parts.append(number(digits: run[...])) }
            run = ""
        }
        for character in core {
            if character.isASCIIDigit { run.append(character); continue }
            close()
            if character == "/" {
                parts.append("trên")
            } else if character.isLetter {
                parts.append(letters[Character(character.uppercased())] ?? String(character))
            }
        }
        close()
        // Tháng 4 đọc là tháng tư.
        if core == "4", previous?.lowercased() == "tháng" { return "tư" + tail }
        return parts.joined(separator: " ") + tail
    }

    /// "30/4" là ngày lễ đặt tên đường, trừ khi là số hẻm, số nhà.
    private static func date(_ text: String, after previous: String?) -> String? {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false).compactMap { Int($0) }
        guard text.contains("/"), text.allSatisfy({ $0.isASCIIDigit || $0 == "/" }), parts.count == 2,
              (1...31).contains(parts[0]), (1...12).contains(parts[1]),
              !["hẻm", "ngõ", "kiệt", "ngách", "số"].contains(previous?.lowercased() ?? "")
        else { return nil }
        return "\(number(parts[0])) tháng \(parts[1] == 4 ? "tư" : number(parts[1]))"
    }

    /// Số 0 đứng đầu như "01" thì đọc từng số.
    private static func number(digits: Substring) -> String {
        if digits.count > 1, digits.first == "0" || digits.count > 6 {
            return digits.compactMap(\.wholeNumberValue).map { units[$0] }.joined(separator: " ")
        }
        return number(Int(digits) ?? 0)
    }

    private static let units = ["không", "một", "hai", "ba", "bốn", "năm", "sáu", "bảy", "tám", "chín"]

    static func number(_ value: Int) -> String {
        switch value {
        case ..<10: return units[max(value, 0)]
        case ..<20: return "mười" + (value == 10 ? "" : value == 15 ? " lăm" : " \(units[value - 10])")
        case ..<100:
            let last = switch value % 10 {
            case 0: ""
            case 1: " mốt"
            case 4: " tư"
            case 5: " lăm"
            default: " \(units[value % 10])"
            }
            return "\(units[value / 10]) mươi\(last)"
        case ..<1000:
            let rest = value % 100
            return "\(units[value / 100]) trăm" + (rest == 0 ? "" : rest < 10 ? " lẻ \(units[rest])" : " \(number(rest))")
        default:
            let rest = value % 1000
            let after = rest == 0 ? "" : rest < 100 ? " không trăm \(rest < 10 ? "lẻ " : "")\(number(rest))" : " \(number(rest))"
            return "\(number(value / 1000)) nghìn\(after)"
        }
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}

private extension Substring {
    func trimmedEnd(of marks: String) -> String {
        var text = self
        while let last = text.last, marks.contains(last) { text.removeLast() }
        return String(text)
    }
}
