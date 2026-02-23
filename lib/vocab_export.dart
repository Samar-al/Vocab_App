// lib/vocab_export.dart
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// Brand color (#0093AF)
final PdfColor _brand = PdfColor.fromInt(0xFF0093AF);

class _Fonts {
  final pw.Font latin;
  final pw.Font latinBold;
  final pw.Font arabic;
  final pw.Font arabicBold;
  _Fonts(this.latin, this.latinBold, this.arabic, this.arabicBold);
}

Future<_Fonts> _loadFonts() async {
  final latin      = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
  final latinBold  = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
  final arabic     = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf'));
  final arabicBold = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf'));
  return _Fonts(latin, latinBold, arabic, arabicBold);
}

pw.Widget _th(String text, pw.Font latinBold) => pw.Padding(
  padding: const pw.EdgeInsets.all(6),
  child: pw.Text(
    text,
    style: pw.TextStyle(font: latinBold, color: PdfColors.white, fontWeight: pw.FontWeight.bold),
  ),
);

pw.Widget _td(String text, pw.Font latin) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 8),
  child: pw.Text(text, style: pw.TextStyle(font: latin)),
);

// Arabic cell with RTL + Arabic fallback
pw.Widget _rtlTd(String text, {required pw.Font arabic, required pw.Font arabicBold}) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 8),
  child: pw.Directionality(
    textDirection: pw.TextDirection.rtl,
    child: pw.Text(
      text,
      style: pw.TextStyle(fontFallback: [arabic, arabicBold], fontWeight: pw.FontWeight.bold),
      textAlign: pw.TextAlign.right,
    ),
  ),
);

// ============ TABLE EXPORT ============
Future<void> exportToPdf(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) async {
  final f = await _loadFonts();

  final pdf = pw.Document(theme: pw.ThemeData.withFont(base: f.latin, bold: f.latinBold));

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      build: (context) {
        final rows = <pw.TableRow>[
          pw.TableRow(
            decoration: pw.BoxDecoration(color: _brand),
            children: [
              _th('#', f.latinBold),
              _th('French', f.latinBold),
              _th('Arabic (MSA)', f.latinBold),
              _th('Dialect', f.latinBold),
            ],
          ),
          ...List.generate(docs.length, (i) {
            final m = docs[i].data();
            final fr = (m['text'] ?? '').toString();
            final ar = (m['translation'] ?? '').toString();
            final dialect = (m['dialect']?['text'] ?? '').toString();

            return pw.TableRow(
              children: [
                _td((i + 1).toString(), f.latin),
                _td(fr, f.latin),
                _rtlTd(ar, arabic: f.arabic, arabicBold: f.arabicBold),
                _rtlTd(dialect, arabic: f.arabic, arabicBold: f.arabicBold),
              ],
            );
          }),
        ];

        return [
          pw.Center(
            child: pw.Text('My Vocabulary', style: pw.TextStyle(font: f.latinBold, fontSize: 22)),
          ),
          pw.SizedBox(height: 16),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
            columnWidths: {
              0: const pw.FixedColumnWidth(24),
              1: const pw.FlexColumnWidth(2),
              2: const pw.FlexColumnWidth(3),
              3: const pw.FlexColumnWidth(3),
            },
            children: rows,
          ),
        ];
      },
    ),
  );

  await Printing.layoutPdf(onLayout: (format) async => pdf.save());
}

// ============ FLASHCARDS (one per page) ============
Future<void> exportToPdfFlashcards(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) async {
  final f = await _loadFonts();

  final pdf = pw.Document(theme: pw.ThemeData.withFont(base: f.latin, bold: f.latinBold));

  for (final d in docs) {
    final m = d.data();
    final fr = (m['text'] ?? '').toString();
    final ar = (m['translation'] ?? '').toString();
    final dialect = (m['dialect']?['text'] ?? '').toString();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (ctx) => pw.Padding(
          padding: const pw.EdgeInsets.all(36),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 10),
                decoration: pw.BoxDecoration(color: _brand, borderRadius: pw.BorderRadius.circular(6)),
                child: pw.Text('Vocabulary Card', style: pw.TextStyle(font: f.latinBold, color: PdfColors.white)),
              ),
              pw.SizedBox(height: 16),
              pw.Text(fr, style: pw.TextStyle(font: f.latinBold, fontSize: 26)),
              pw.SizedBox(height: 24),
              pw.Directionality(
                textDirection: pw.TextDirection.rtl,
                child: pw.Text(
                  ar,
                  style: pw.TextStyle(fontFallback: [f.arabic, f.arabicBold], fontSize: 40, fontWeight: pw.FontWeight.bold),
                  textAlign: pw.TextAlign.right,
                ),
              ),
              if (dialect.trim().isNotEmpty) ...[
                pw.SizedBox(height: 16),
                pw.Text('Dialect', style: pw.TextStyle(font: f.latin, fontSize: 12, color: PdfColors.grey600)),
                pw.Directionality(
                  textDirection: pw.TextDirection.rtl,
                  child: pw.Text(
                    dialect,
                    style: pw.TextStyle(fontFallback: [f.arabic, f.arabicBold], fontSize: 32),
                    textAlign: pw.TextAlign.right,
                  ),
                ),
              ],
              pw.Spacer(),
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Text('fr → ar', style: pw.TextStyle(font: f.latin, color: PdfColors.grey600)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  await Printing.layoutPdf(onLayout: (format) async => pdf.save());
}