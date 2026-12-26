import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

enum XlsxStyle { plain, bold, money, boldMoney, date, day }

/// One cell: a String, a num or a DateTime.
class XlsxCell {
  final Object? value;
  final XlsxStyle style;
  const XlsxCell(this.value, [this.style = XlsxStyle.plain]);
}

class XlsxSheet {
  final String name;

  /// In characters, as Excel counts it.
  final List<double> widths;
  final List<List<XlsxCell>> rows;

  /// The first row stays on the screen and gets the arrows of the filter.
  final bool hasHeader;

  const XlsxSheet({required this.name, required this.widths, required this.rows, this.hasHeader = true});
}

/// Writes a workbook that Excel, Google Sheets and LibreOffice open. A .xlsx is
/// a zip of XML files, so it needs no package.
abstract final class XlsxWriter {
  static Uint8List write(List<XlsxSheet> sheets) => _zip({
    '[Content_Types].xml': _head(
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
      '</Types>',
    ),
    '_rels/.rels': _head(
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>',
    ),
    'xl/workbook.xml': _head(
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
      '${[for (final (i, s) in sheets.indexed) '<sheet name="${_escape(s.name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
      '</sheets></workbook>',
    ),
    'xl/_rels/workbook.xml.rels': _head(
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '${[for (var i = 1; i <= sheets.length; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
      '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>',
    ),
    'xl/styles.xml': _head(_styles),
    for (final (i, s) in sheets.indexed) 'xl/worksheets/sheet${i + 1}.xml': _head(_sheet(s)),
  });

  static String _head(String xml) => '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n$xml';

  /// In the order of [XlsxStyle].
  static const String _styles =
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<numFmts count="2"><numFmt numFmtId="164" formatCode="#,##0.00"/><numFmt numFmtId="165" formatCode="dd.mm.yyyy hh:mm"/></numFmts>'
      '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
      '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
      '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="6">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
      '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="164" fontId="1" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
      '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="14" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>';

  static String _sheet(XlsxSheet sheet) {
    final columns = sheet.widths.length;
    final out = StringBuffer(
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetViews><sheetView workbookViewId="0">'
      '${sheet.hasHeader ? '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>' : ''}'
      '</sheetView></sheetViews><cols>',
    );
    for (final (i, width) in sheet.widths.indexed) {
      out.write('<col min="${i + 1}" max="${i + 1}" width="$width" customWidth="1"/>');
    }
    out.write('</cols><sheetData>');
    for (final (r, row) in sheet.rows.indexed) {
      out.write('<row r="${r + 1}">');
      for (final (c, cell) in row.indexed) {
        final at = '${String.fromCharCode(65 + c)}${r + 1}';
        final style = cell.style.index;
        switch (cell.value) {
          case null:
            break;
          case final num n:
            out.write('<c r="$at" s="$style"><v>$n</v></c>');
          case final DateTime d:
            out.write('<c r="$at" s="$style"><v>${_serial(d)}</v></c>');
          case final Object text:
            out.write('<c r="$at" s="$style" t="inlineStr"><is><t xml:space="preserve">${_escape('$text')}</t></is></c>');
        }
      }
      out.write('</row>');
    }
    out.write('</sheetData>');
    if (sheet.hasHeader && sheet.rows.length > 1) {
      out.write('<autoFilter ref="A1:${String.fromCharCode(64 + columns)}${sheet.rows.length}"/>');
    }
    out.write('</worksheet>');
    return out.toString();
  }

  /// Days since 30 December 1899, by the clock on the wall.
  static double _serial(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second)
          .difference(DateTime.utc(1899, 12, 30))
          .inSeconds /
      86400;

  /// Control characters are not allowed in XML at all.
  static String _escape(String text) => text
      .replaceAll(RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static Uint8List _zip(Map<String, String> files) {
    final out = BytesBuilder();
    final index = BytesBuilder();
    for (final MapEntry(key: name, value: text) in files.entries) {
      final raw = utf8.encode(text);
      final packed = ZLibCodec(raw: true).encode(raw);
      final path = utf8.encode(name);
      final start = out.length;
      // The version, the UTF-8 flag, deflate, 1 January 1980, the sizes.
      final about = ByteData(26)
        ..setUint16(0, 20, Endian.little)
        ..setUint16(2, 0x0800, Endian.little)
        ..setUint16(4, 8, Endian.little)
        ..setUint16(6, 0, Endian.little)
        ..setUint16(8, 0x21, Endian.little)
        ..setUint32(10, _crc(raw), Endian.little)
        ..setUint32(14, packed.length, Endian.little)
        ..setUint32(18, raw.length, Endian.little)
        ..setUint16(22, path.length, Endian.little);
      final aboutBytes = about.buffer.asUint8List();
      out
        ..add(const [0x50, 0x4B, 0x03, 0x04])
        ..add(aboutBytes)
        ..add(path)
        ..add(packed);
      index
        ..add(const [0x50, 0x4B, 0x01, 0x02, 20, 0])
        ..add(aboutBytes)
        ..add(Uint8List(10))
        ..add((ByteData(4)..setUint32(0, start, Endian.little)).buffer.asUint8List())
        ..add(path);
    }
    final start = out.length;
    final end = ByteData(18)
      ..setUint16(4, files.length, Endian.little)
      ..setUint16(6, files.length, Endian.little)
      ..setUint32(8, index.length, Endian.little)
      ..setUint32(12, start, Endian.little);
    out
      ..add(index.toBytes())
      ..add(const [0x50, 0x4B, 0x05, 0x06])
      ..add(end.buffer.asUint8List());
    return out.toBytes();
  }

  static final List<int> _table = [
    for (var n = 0; n < 256; n++)
      () {
        var c = n;
        for (var k = 0; k < 8; k++) {
          c = c.isOdd ? 0xEDB88320 ^ (c >> 1) : c >> 1;
        }
        return c;
      }(),
  ];

  static int _crc(List<int> bytes) {
    var c = 0xFFFFFFFF;
    for (final b in bytes) {
      c = _table[(c ^ b) & 0xFF] ^ (c >> 8);
    }
    return c ^ 0xFFFFFFFF;
  }
}
