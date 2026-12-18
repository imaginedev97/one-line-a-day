import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../game/memory_game.dart';
import '../models/entry.dart';
import 'trusted_clock.dart';
import 'vault_service.dart';

/// "Year in review": a small printable book of every memory that has opened.
/// Sealed memories stay out: the book never spoils a seal.
class YearBook {
  static const _ink = PdfColor.fromInt(0xFF1E1B16);
  static const _muted = PdfColor.fromInt(0xFF7A7264);
  static const _accent = PdfColor.fromInt(0xFFB7792F);
  static const _paper = PdfColor.fromInt(0xFFFBF6EC);

  /// Memories that are open now, oldest first.
  static List<Entry> openEntries() {
    final now = TrustedClock.instance.now;
    // Also anything already opened before, so the book works offline too.
    return VaultService.instance.entries
        .where((e) => e.isOpenAt(now) == true || e.firstOpenedAt != null)
        .toList();
  }

  /// Uses the phone's own font when available (covers accents and most
  /// scripts); falls back to the PDF's built-in font.
  static Future<pw.ThemeData> _theme() async {
    for (final pair in const [
      ['/system/fonts/Roboto-Regular.ttf', '/system/fonts/Roboto-Italic.ttf'],
      ['/system/fonts/NotoSerif-Regular.ttf', '/system/fonts/NotoSerif-Italic.ttf'],
    ]) {
      final reg = File(pair[0]), ita = File(pair[1]);
      if (await reg.exists()) {
        final r = pw.Font.ttf(ByteData.sublistView(await reg.readAsBytes()));
        final i = await ita.exists() ? pw.Font.ttf(ByteData.sublistView(await ita.readAsBytes())) : r;
        return pw.ThemeData.withFont(base: r, italic: i);
      }
    }
    return pw.ThemeData();
  }

  /// Builds the PDF and returns the file. Only call after a fingerprint check.
  static Future<File> build() async {
    final vault = VaultService.instance;
    final entries = openEntries();
    final doc = pw.Document(title: 'One Line a Day: Year in review', author: 'One Line a Day');
    final theme = await _theme();
    final fmt = DateFormat('EEEE d MMMM y');

    final years = <int, List<Entry>>{};
    for (final e in entries) {
      years.putIfAbsent(e.date.year, () => []).add(e);
    }

    final pageTheme = pw.PageTheme(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.fromLTRB(42, 46, 42, 46),
      theme: theme,
      buildBackground: (_) => pw.FullPage(ignoreMargins: true, child: pw.Container(color: _paper)),
    );

    // Cover
    doc.addPage(pw.Page(
      pageTheme: pageTheme,
      build: (_) => pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text('One Line a Day', style: pw.TextStyle(fontSize: 30, color: _ink)),
          pw.SizedBox(height: 10),
          pw.Text('Year in review', style: pw.TextStyle(fontSize: 16, color: _accent)),
          pw.SizedBox(height: 28),
          pw.Container(width: 60, height: 2, color: _accent),
          pw.SizedBox(height: 28),
          pw.Text(
            entries.isEmpty
                ? 'Nothing has opened yet. Your first memory is still sealed.'
                : '${entries.length} memories, ${years.keys.first}'
                    '${years.length > 1 ? ' to ${years.keys.last}' : ''}',
            style: pw.TextStyle(fontSize: 12, color: _muted),
            textAlign: pw.TextAlign.center,
          ),
          pw.SizedBox(height: 6),
          pw.Text('Personal media. Not social media.',
              style: pw.TextStyle(fontSize: 10, color: _muted, fontStyle: pw.FontStyle.italic)),
        ],
      ),
    ));

    for (final year in years.keys) {
      final items = <pw.Widget>[
        pw.Header(
          level: 0,
          decoration: const pw.BoxDecoration(),
          child: pw.Text('$year', style: pw.TextStyle(fontSize: 26, color: _accent)),
        ),
      ];
      for (final e in years[year]!) {
        pw.ImageProvider? photo;
        if (e.photoFile != null) {
          try {
            photo = pw.MemoryImage(await vault.readMedia(e.photoFile!));
          } catch (_) {}
        }
        items.add(pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 16),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(fmt.format(e.date).toUpperCase(),
                style: pw.TextStyle(fontSize: 8, color: _muted, letterSpacing: 1)),
            pw.SizedBox(height: 4),
            if (e.text.isNotEmpty)
              pw.Text(e.text,
                  style: pw.TextStyle(
                      fontSize: 13, color: _ink, fontStyle: pw.FontStyle.italic, lineSpacing: 2)),
            if (photo != null) ...[
              pw.SizedBox(height: 6),
              pw.ClipRRect(
                horizontalRadius: 6,
                verticalRadius: 6,
                child: pw.Image(photo, height: 110, fit: pw.BoxFit.cover),
              ),
            ],
            if (e.gameScore != null || e.writtenLate || e.audioFile != null || e.videoFile != null)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 4),
                child: pw.Text(
                  [
                    if (e.gameScore != null) 'Memory tiles: ${MemoryGame.describe(e.gameScore!)}',
                    if (e.audioFile != null) 'voice note',
                    if (e.videoFile != null) 'video',
                    if (e.writtenLate) 'written the next day',
                  ].join(' · '),
                  style: pw.TextStyle(fontSize: 8, color: _muted),
                ),
              ),
          ]),
        ));
      }
      doc.addPage(pw.MultiPage(
        pageTheme: pageTheme,
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('${ctx.pageNumber}', style: pw.TextStyle(fontSize: 8, color: _muted)),
        ),
        build: (_) => items,
      ));
    }

    final dir = await getTemporaryDirectory();
    final out = File('${dir.path}/one-line-a-day-year-in-review-${dayKey(DateTime.now())}.pdf');
    await out.writeAsBytes(await doc.save(), flush: true);
    return out;
  }
}
