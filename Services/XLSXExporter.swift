import Foundation

/// Trình xuất file Microsoft Excel `.xlsx` thật thuần Swift (không phụ thuộc thư viện ngoài).
/// Đóng gói chuẩn OpenXML (STORE + CRC-32 chính xác) hỗ trợ:
/// - Tiêu đề xanh `#1877F2` chữ trắng in đậm
/// - Tô màu trạng thái (Đã làm xong = xanh lá nhạt, Chưa làm = xám nhạt)
/// - Tự căn độ rộng cột & gắn AutoFilter sẵn
/// - Chuẩn UTF-8 tiếng Việt có dấu qua inlineStr
enum XLSXExporter {
    struct Cell {
        let value: String
        let styleIndex: Int
        init(_ value: String, style: Int = 0) {
            self.value = value
            self.styleIndex = style
        }
    }

    struct SheetSpec {
        let name: String
        let headers: [String]
        let rows: [[Cell]]
        let columnWidths: [Double]
    }

    // Style indices:
    // 0 = default body
    // 1 = header (white bold on #1877F2)
    // 2 = status done (green bold on #E6F5EA)
    // 3 = status pending (gray on #F0F2F5)
    // 4 = service badge (blue bold on #E7F3FF)

    static func buildWorkbook(sheetName: String, headers: [String], rows: [[Cell]], columnWidths: [Double]) -> Data {
        buildMultiSheetWorkbook(sheets: [
            SheetSpec(name: sheetName, headers: headers, rows: rows, columnWidths: columnWidths)
        ])
    }

    static func buildMultiSheetWorkbook(sheets: [SheetSpec]) -> Data {
        let safeSheets = sheets.isEmpty ? [SheetSpec(name: "Sheet1", headers: ["Trống"], rows: [], columnWidths: [20])] : sheets
        var files: [(path: String, data: Data)] = []

        // 1. [Content_Types].xml
        var overrides = ""
        for i in 1...safeSheets.count {
            overrides += "  <Override PartName=\"/xl/worksheets/sheet\(i).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>\n"
        }
        files.append(("[Content_Types].xml", Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
        \(overrides)  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
        </Types>
        """.utf8)))

        // 2. _rels/.rels
        files.append(("_rels/.rels", Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
        </Relationships>
        """.utf8)))

        // 3. xl/workbook.xml
        var sheetsXML = ""
        var relsXML = ""
        for (idx, sheet) in safeSheets.enumerated() {
            let num = idx + 1
            let cleanSheet = xmlEscape(String(sheet.name.prefix(31)))
            sheetsXML += "    <sheet name=\"\(cleanSheet)\" sheetId=\"\(num)\" r:id=\"rId\(num)\"/>\n"
            relsXML += "  <Relationship Id=\"rId\(num)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\(num).xml\"/>\n"
        }
        let stylesRelId = safeSheets.count + 1
        relsXML += "  <Relationship Id=\"rId\(stylesRelId)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>\n"

        files.append(("xl/workbook.xml", Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <sheets>
        \(sheetsXML)  </sheets>
        </workbook>
        """.utf8)))

        // 4. xl/_rels/workbook.xml.rels
        files.append(("xl/_rels/workbook.xml.rels", Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        \(relsXML)</Relationships>
        """.utf8)))

        // 5. xl/styles.xml
        files.append(("xl/styles.xml", Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <fonts count="4">
            <font><sz val="11"/><color rgb="FF1C1E21"/><name val="Calibri"/></font>
            <font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
            <font><b/><sz val="11"/><color rgb="FF1E7E34"/><name val="Calibri"/></font>
            <font><b/><sz val="11"/><color rgb="FF1877F2"/><name val="Calibri"/></font>
          </fonts>
          <fills count="6">
            <fill><patternFill patternType="none"/></fill>
            <fill><patternFill patternType="gray125"/></fill>
            <fill><patternFill patternType="solid"><fgColor rgb="FF1877F2"/></patternFill></fill>
            <fill><patternFill patternType="solid"><fgColor rgb="FFE6F5EA"/></patternFill></fill>
            <fill><patternFill patternType="solid"><fgColor rgb="FFF0F2F5"/></patternFill></fill>
            <fill><patternFill patternType="solid"><fgColor rgb="FFE7F3FF"/></patternFill></fill>
          </fills>
          <borders count="2">
            <border><left/><right/><top/><bottom/><diagonal/></border>
            <border>
              <left style="thin"><color rgb="FFE4E6EB"/></left>
              <right style="thin"><color rgb="FFE4E6EB"/></right>
              <top style="thin"><color rgb="FFE4E6EB"/></top>
              <bottom style="thin"><color rgb="FFE4E6EB"/></bottom>
              <diagonal/>
            </border>
          </borders>
          <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
          <cellXfs count="5">
            <xf numFmtId="0" fontId="0" fillId="0" borderId="1" applyBorder="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>
            <xf numFmtId="0" fontId="1" fillId="2" borderId="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>
            <xf numFmtId="0" fontId="2" fillId="3" borderId="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
            <xf numFmtId="0" fontId="0" fillId="4" borderId="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
            <xf numFmtId="0" fontId="3" fillId="5" borderId="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
          </cellXfs>
        </styleSheet>
        """.utf8)))

        // 6. xl/worksheets/sheetN.xml
        for (sIdx, sheet) in safeSheets.enumerated() {
            let lastCol = columnLetter(max(1, sheet.headers.count))
            let lastRow = max(1, sheet.rows.count + 1)

            var colsXML = "<cols>"
            for idx in 0..<sheet.headers.count {
                let width = idx < sheet.columnWidths.count ? sheet.columnWidths[idx] : 18
                colsXML += "<col min=\"\(idx + 1)\" max=\"\(idx + 1)\" width=\"\(width)\" customWidth=\"1\"/>"
            }
            colsXML += "</cols>"

            var sheetDataXML = "<sheetData>"
            sheetDataXML += "<row r=\"1\" ht=\"24\" customHeight=\"1\">"
            for (cIdx, h) in sheet.headers.enumerated() {
                let ref = "\(columnLetter(cIdx + 1))1"
                sheetDataXML += "<c r=\"\(ref)\" t=\"inlineStr\" s=\"1\"><is><t>\(xmlEscape(h))</t></is></c>"
            }
            sheetDataXML += "</row>"

            for (rIdx, row) in sheet.rows.enumerated() {
                let excelRow = rIdx + 2
                sheetDataXML += "<row r=\"\(excelRow)\" ht=\"20\" customHeight=\"1\">"
                for (cIdx, cell) in row.enumerated() {
                    let ref = "\(columnLetter(cIdx + 1))\(excelRow)"
                    sheetDataXML += "<c r=\"\(ref)\" t=\"inlineStr\" s=\"\(cell.styleIndex)\"><is><t>\(xmlEscape(cell.value))</t></is></c>"
                }
                sheetDataXML += "</row>"
            }
            sheetDataXML += "</sheetData>"

            let sheetXML = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
              <dimension ref="A1:\(lastCol)\(lastRow)"/>
              \(colsXML)
              \(sheetDataXML)
              <autoFilter ref="A1:\(lastCol)\(lastRow)"/>
            </worksheet>
            """
            files.append(("xl/worksheets/sheet\(sIdx + 1).xml", Data(sheetXML.utf8)))
        }

        return buildZipStore(files: files)
    }

    private static func columnLetter(_ index: Int) -> String {
        var n = index
        var result = ""
        while n > 0 {
            n -= 1
            let char = Character(UnicodeScalar(65 + (n % 26))!)
            result = String(char) + result
            n /= 26
        }
        return result
    }

    private static func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
         .replacingOccurrences(of: "<", with: "&lt;")
         .replacingOccurrences(of: ">", with: "&gt;")
         .replacingOccurrences(of: "\"", with: "&quot;")
         .replacingOccurrences(of: "'", with: "&apos;")
    }

    // Minimal IEEE ZIP archive (STORE method = 0, exact CRC-32)
    private static func buildZipStore(files: [(path: String, data: Data)]) -> Data {
        var archive = Data()
        var centralDir = Data()
        var offset: UInt32 = 0

        for file in files {
            let nameData = Data(file.path.utf8)
            let crc = crc32(file.data)
            let size = UInt32(file.data.count)

            // Local file header
            archive.appendLE32(0x04034B50)
            archive.appendLE16(20)     // version needed
            archive.appendLE16(0)      // flags
            archive.appendLE16(0)      // method: STORE
            archive.appendLE16(0)      // mod time
            archive.appendLE16(0x5421) // mod date
            archive.appendLE32(crc)
            archive.appendLE32(size)
            archive.appendLE32(size)
            archive.appendLE16(UInt16(nameData.count))
            archive.appendLE16(0)
            archive.append(nameData)
            archive.append(file.data)

            // Central directory header
            centralDir.appendLE32(0x02014B50)
            centralDir.appendLE16(20)
            centralDir.appendLE16(20)
            centralDir.appendLE16(0)
            centralDir.appendLE16(0)
            centralDir.appendLE16(0)
            centralDir.appendLE16(0x5421)
            centralDir.appendLE32(crc)
            centralDir.appendLE32(size)
            centralDir.appendLE32(size)
            centralDir.appendLE16(UInt16(nameData.count))
            centralDir.appendLE16(0)
            centralDir.appendLE16(0)
            centralDir.appendLE16(0)
            centralDir.appendLE16(0)
            centralDir.appendLE32(0)
            centralDir.appendLE32(offset)
            centralDir.append(nameData)

            offset = UInt32(archive.count)
        }

        let cdOffset = UInt32(archive.count)
        let cdSize = UInt32(centralDir.count)
        archive.append(centralDir)

        // End of central directory
        archive.appendLE32(0x06054B50)
        archive.appendLE16(0)
        archive.appendLE16(0)
        archive.appendLE16(UInt16(files.count))
        archive.appendLE16(UInt16(files.count))
        archive.appendLE32(cdSize)
        archive.appendLE32(cdOffset)
        archive.appendLE16(0)

        return archive
    }

    private static let crcTable: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for b in data {
            let idx = Int((crc ^ UInt32(b)) & 0xFF)
            crc = crcTable[idx] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }
}

private extension Data {
    mutating func appendLE16(_ v: UInt16) {
        var le = v.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
    mutating func appendLE32(_ v: UInt32) {
        var le = v.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}
