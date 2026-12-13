#if DEBUG
import Foundation

/// A small RFC 4180 CSV reader for the tracker exports: commas, double-quoted
/// fields, `""` escapes, and line breaks inside quotes (the review text has
/// them). Google Sheets writes exactly this shape for File → Download → CSV.
///
/// Debug-only, like the rest of the tracker import (task 003).
enum CSV {
    static func rows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var iterator = text.unicodeScalars.makeIterator()
        var pending: Unicode.Scalar? = iterator.next()

        func endField() {
            row.append(field)
            field = ""
        }
        func endRow() {
            endField()
            rows.append(row)
            row = []
        }

        while let scalar = pending {
            pending = iterator.next()
            if inQuotes {
                if scalar == "\"" {
                    if pending == "\"" {
                        field.unicodeScalars.append("\"")
                        pending = iterator.next()
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.unicodeScalars.append(scalar)
                }
                continue
            }
            switch scalar {
            case "\"":
                inQuotes = true
            case ",":
                endField()
            case "\r":
                if pending == "\n" { pending = iterator.next() }
                endRow()
            case "\n":
                endRow()
            case "\u{FEFF}" where rows.isEmpty && row.isEmpty && field.isEmpty:
                break // byte-order mark
            default:
                field.unicodeScalars.append(scalar)
            }
        }
        if !field.isEmpty || !row.isEmpty { endRow() }
        return rows
    }
}

/// A CSV table found under a header row inside a sheet export. Sheet tabs
/// have titles, notes and dashboards above the real table, so the header is
/// found by its column names rather than assumed to be the first line.
struct CSVTable {
    let header: [String]
    let rows: [[String]]

    /// The first table whose header row has every one of `required` columns.
    /// Rows run until the first fully empty row.
    init?(_ allRows: [[String]], required: [String]) {
        let wanted = required.map(Self.key)
        guard let headerIndex = allRows.firstIndex(where: { row in
            let keys = Set(row.map(Self.key))
            return wanted.allSatisfy(keys.contains)
        }) else { return nil }
        header = allRows[headerIndex].map(Self.key)
        var body: [[String]] = []
        for row in allRows[(headerIndex + 1)...] {
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) { break }
            body.append(row)
        }
        rows = body
    }

    func column(_ name: String) -> Int? {
        header.firstIndex(of: Self.key(name))
    }

    /// The trimmed cell, or `nil` when it's empty or the column is missing.
    func value(_ row: [String], _ name: String) -> String? {
        guard let index = column(name), index < row.count else { return nil }
        let value = row[index].trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
#endif
