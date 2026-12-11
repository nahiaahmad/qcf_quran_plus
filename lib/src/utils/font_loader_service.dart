import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';

import 'qcf_recite.dart';

/// Defines how fonts are stored and loaded
enum FontStorageMode {
  /// Stores extracted fonts permanently on disk (best performance)
  permanentDisk,

  /// Keeps fonts only in RAM (no storage usage, slower startup)
  memoryOnly,
}

class QcfFontLoader {
  /// Prevent duplicate loading for same page
  static final Map<int, Future<void>> _loadingTasks = {};

  /// Tracks already loaded fonts in engine
  static final Set<int> _loadedPages = {};

  /// Current storage mode
  static FontStorageMode _currentMode = FontStorageMode.permanentDisk;

  /// Total Quran pages
  static const int totalPages = 604;

  /// Pages loaded on startup for fast UX

  /// ================= INITIALIZATION =================
  /// Initializes fonts with fast startup strategy:
  /// - Loads only first pages immediately
  /// - Loads remaining fonts in background
  /// ================= INITIALIZATION =================
  static Future<void> setupFontsAtStartup({
    required Function(double progress) onProgress,
    FontStorageMode mode = FontStorageMode.permanentDisk,
  }) async {
    _currentMode = mode;

    Directory? fontDir;
    if (_currentMode == FontStorageMode.permanentDisk) {
      fontDir = await _getFontDirectory();
    }

    int existingFontsCount = 0;
    if (fontDir != null) {
      for (int i = 1; i <= totalPages; i++) {
        final fontName = _getFontName(i);
        final file = File('${fontDir.path}/$fontName.ttf');
        if (file.existsSync() && file.lengthSync() > 1000) {
          existingFontsCount++;
        }
      }
    }

    if (existingFontsCount == totalPages) {
      const int batchSize = 50;

      for (int i = 1; i <= totalPages; i += batchSize) {
        int end = (i + batchSize - 1 < totalPages)
            ? i + batchSize - 1
            : totalPages;

        List<Future<void>> batchTasks = [];
        for (int j = i; j <= end; j++) {
          batchTasks.add(ensureFontLoaded(j));
        }

        await Future.wait(batchTasks);
        onProgress(end / totalPages);
      }
    } else {
      for (int i = 1; i <= totalPages; i++) {
        await ensureFontLoaded(i);
        onProgress(i / totalPages);
      }
    }
  }

  /// ================= STORAGE =================
  /// Returns directory where fonts are stored
  static Future<Directory> _getFontDirectory() async {
    final dir = await getApplicationDocumentsDirectory();
    final fontDir = Directory('${dir.path}/qcf_fonts');

    if (!fontDir.existsSync()) {
      fontDir.createSync(recursive: true);
    }
    return fontDir;
  }

  /// ================= BACKGROUND PROCESS =================
  /// Extracts remaining fonts gradually without blocking UI
  // static Future<void> _processRemainingFonts(
  //     int start,
  //     int end,
  //     Directory? fontDir,
  //     ) async {
  //   for (int i = start; i <= end; i++) {
  //     try {
  //       await _prepareFontFileIfNeeded(i, fontDir);
  //     } catch (_) {}
  //
  //     /// Yield to UI thread to avoid frame drops
  //     await Future(() {});
  //   }
  // }

  /// The CPAL entry of the QCF4 tajwīd page fonts that draws King Fahd's
  /// frames and rings round the final vowel / tanwīn before a pause sign
  /// (3,072 of them on 573 pages). Shown with the tajwīd colours; hidden on
  /// the plain page, as in the reference the owner chose (2026-12-02).
  static const int framesPaletteEntry = 14;

  /// The font family of page [pageNumber] for the plain page (frames hidden).
  static String plainFamily(int pageNumber) =>
      'QCF4_plain_${pageNumber.toString().padLeft(3, '0')}';

  /// A copy of the font [src] whose CPAL entries in [alpha] (entry → alpha,
  /// in every palette) take that alpha. Only the copy in memory changes.
  static Uint8List withPaletteAlpha(Uint8List src, Map<int, int> alpha) {
    final out = Uint8List.fromList(src);
    final bd = ByteData.sublistView(out);
    final numTables = bd.getUint16(4);
    for (var i = 0; i < numTables; i++) {
      final rec = 12 + 16 * i;
      if (String.fromCharCodes(out.sublist(rec, rec + 4)) != 'CPAL') continue;
      final cpal = bd.getUint32(rec + 8);
      final entries = bd.getUint16(cpal + 2);
      final palettes = bd.getUint16(cpal + 4);
      final records = cpal + bd.getUint32(cpal + 8);
      for (var p = 0; p < palettes; p++) {
        final first = bd.getUint16(cpal + 12 + 2 * p);
        alpha.forEach((entry, a) {
          if (entry < entries) out[records + (first + entry) * 4 + 3] = a;
        });
      }
    }
    return out;
  }

  /// A copy of the font [src] whose CPAL colours are replaced, entry by
  /// entry, by [map] (given the entry and its own colour; null keeps it), in
  /// every palette. Only the copy in memory changes; the font file never.
  static Uint8List withPaletteColors(
      Uint8List src, Color? Function(int entry, Color native) map) {
    final out = Uint8List.fromList(src);
    final bd = ByteData.sublistView(out);
    final numTables = bd.getUint16(4);
    for (var i = 0; i < numTables; i++) {
      final rec = 12 + 16 * i;
      if (String.fromCharCodes(out.sublist(rec, rec + 4)) != 'CPAL') continue;
      final cpal = bd.getUint32(rec + 8);
      final entries = bd.getUint16(cpal + 2);
      final palettes = bd.getUint16(cpal + 4);
      final records = cpal + bd.getUint32(cpal + 8);
      for (var p = 0; p < palettes; p++) {
        final first = bd.getUint16(cpal + 12 + 2 * p);
        for (var e = 0; e < entries; e++) {
          final at = records + (first + e) * 4; // B, G, R, A
          final native =
              Color.fromARGB(out[at + 3], out[at + 2], out[at + 1], out[at]);
          final c = map(e, native);
          if (c == null) continue;
          out[at] = (c.b * 255).round();
          out[at + 1] = (c.g * 255).round();
          out[at + 2] = (c.r * 255).round();
          out[at + 3] = (c.a * 255).round();
        }
      }
    }
    return out;
  }

  // ================= RECITATION =================
  // Owner 2026-12-02 (mockup v3): while the reader recites, every word shows
  // how it was read, in the page font's own layers: pending words faint,
  // read words emerald (gold ghunna, blue madd on the plain page; King
  // Fahd's tajwīd colours kept on the tajwīd page, only their black turns
  // emerald), slips red. Each look is an in-memory palette copy of the page
  // font, registered only for the pages being recited.

  static final Map<String, Future<void>> _reciteTasks = {};
  static final Set<String> _reciteLoaded = {};

  static String _reciteKey(int page, bool dark) => '$page|${dark ? 'd' : 'l'}';

  /// The font family of page [page] for a recited word in [state].
  static String reciteFamily(
          int page, QcfReciteState state, bool tajweed, bool dark) =>
      'QCF4_rec_${state.name}_${tajweed ? 'tj' : 'pl'}_${dark ? 'd' : 'l'}_'
      '${page.toString().padLeft(3, '0')}';

  /// Whether the recitation looks of [page] are registered.
  static bool reciteFontsLoaded(int page, bool dark) =>
      _reciteLoaded.contains(_reciteKey(page, dark));

  /// Registers the recitation looks of [page] (once; safe to call often).
  static Future<void> ensureReciteFonts(int page, {required bool dark}) {
    final key = _reciteKey(page, dark);
    if (_reciteLoaded.contains(key)) return Future.value();
    return _reciteTasks.putIfAbsent(key, () async {
      try {
        final bytes = await _fontBytes(page);
        for (final state in QcfReciteState.values) {
          if (state == QcfReciteState.current) continue; // the page's own ink
          for (final tj in const [false, true]) {
            final loader = FontLoader(reciteFamily(page, state, tj, dark));
            loader.addFont(Future.value(ByteData.view(withPaletteColors(
                    bytes, (e, native) => QcfRecitePalette.colour(
                        state, tj, dark, e, native))
                .buffer)));
            await loader.load();
          }
        }
        _reciteLoaded.add(key);
      } finally {
        _reciteTasks.remove(key);
      }
    });
  }

  // ================= DARK TAJWĪD PAGE =================
  // Owner 2026-12-11: on a dark page every tajwīd rule keeps the colour of
  // the key (see [QcfNightPalette]): an in-memory palette copy of the page
  // font, made only once a reader uses the dark page with tajwīd colours.

  static final Map<int, Future<void>> _nightTasks = {};
  static final Set<int> _nightLoaded = {};

  /// Set once a dark tajwīd page is asked for: from then on a page's night
  /// copy is registered together with its font, before the page is shown.
  static bool nightWanted = false;

  /// Counts the night copies that came after their page was already shown,
  /// so a line drawn without one draws itself again.
  static final ValueNotifier<int> lateNightFonts = ValueNotifier<int>(0);

  /// The font family of page [page] for the dark page with tajwīd colours.
  static String nightFamily(int page) =>
      'QCF4_night_${page.toString().padLeft(3, '0')}';

  /// Whether the dark tajwīd copy of [page] is registered.
  static bool nightFontLoaded(int page) => _nightLoaded.contains(page);

  /// Registers the dark tajwīd copy of [page] (once; safe to call often).
  static Future<void> ensureNightFont(int page) {
    nightWanted = true;
    if (_nightLoaded.contains(page)) return Future.value();
    return _nightTasks.putIfAbsent(page, () async {
      try {
        // The page's own font first: it brings the night copy along, unless
        // it was registered before anyone asked for one.
        await ensureFontLoaded(page);
        if (!_nightLoaded.contains(page)) {
          await _registerNight(page, await _fontBytes(page));
        }
        lateNightFonts.value++;
      } finally {
        _nightTasks.remove(page);
      }
    });
  }

  /// A dark tajwīd line of [page] is being drawn: fetch its copy if missing.
  static void wantNightFont(int page) {
    if (_nightLoaded.contains(page) || _nightTasks.containsKey(page)) return;
    unawaited(ensureNightFont(page).catchError((Object e) {
      debugPrint('QCF night font $page: $e');
    }));
  }

  static Future<void> _registerNight(int page, Uint8List bytes) async {
    if (_nightLoaded.contains(page)) return;
    final loader = FontLoader(nightFamily(page));
    loader.addFont(Future.value(ByteData.view(
        withPaletteColors(bytes, QcfNightPalette.colour).buffer)));
    await loader.load();
    _nightLoaded.add(page);
  }

  /// The page font's bytes (from disk when kept there, else the bundle).
  static Future<Uint8List> _fontBytes(int pageNumber) async {
    final fontName = _getFontName(pageNumber);
    if (_currentMode == FontStorageMode.permanentDisk) {
      final file = File('${(await _getFontDirectory()).path}/$fontName.ttf');
      if (await file.exists() && await file.length() > 1000) {
        return file.readAsBytes();
      }
    }
    final zipBytes = await _loadZip(fontName);
    return Isolate.run(() => _extractFont(zipBytes));
  }

  /// ================= PUBLIC METHODS =================
  /// Ensures font is loaded once (safe for multiple calls)
  static Future<void> ensureFontLoaded(int pageNumber) {
    if (_loadedPages.contains(pageNumber)) return Future.value();

    if (_loadingTasks.containsKey(pageNumber)) {
      return _loadingTasks[pageNumber]!;
    }

    final task = _loadFontInternal(pageNumber);

    _loadingTasks[pageNumber] = task;

    task
        .then((_) {
          _loadedPages.add(pageNumber);
        })
        .whenComplete(() {
          _loadingTasks.remove(pageNumber);
        });

    return task;
  }

  /// Checks if font is already loaded
  static bool isFontLoaded(int pageNumber) {
    return _loadedPages.contains(pageNumber);
  }

  /// ================= SMART PRELOADING =================
  /// Preloads nearby pages for smooth scrolling
  static Future<void> preloadPages(int currentPage, {int radius = 5}) async {
    List<int> pages = [];

    for (int i = 0; i <= radius; i++) {
      if (i == 0) {
        pages.add(currentPage);
      } else {
        int next = currentPage + i;
        int prev = currentPage - i;

        if (next <= totalPages) pages.add(next);
        if (prev >= 1) pages.add(prev);
      }
    }

    for (int page in pages) {
      if (_loadedPages.contains(page) || _loadingTasks.containsKey(page)) {
        continue;
      }

      await ensureFontLoaded(page);

      /// Small delay for smoother scrolling
      await Future.delayed(const Duration(milliseconds: 16));
    }
  }

  /// ================= CORE LOADING =================
  /// Loads font from disk or extracts it if missing

  static Future<void> _loadFontInternal(int pageNumber) async {
    final fontName = _getFontName(pageNumber);
    Uint8List? fontBytes;

    if (_currentMode == FontStorageMode.permanentDisk) {
      final fontDir = await _getFontDirectory();
      final fontPath = '${fontDir.path}/$fontName.ttf';
      final file = File(fontPath);

      if (await file.exists() && await file.length() > 1000) {
        fontBytes = await file.readAsBytes();
      } else {
        final zipBytes = await _loadZip(fontName);

        fontBytes = await Isolate.run(() {
          final extracted = _extractFont(zipBytes);
          file.parent.createSync(recursive: true);
          file.writeAsBytesSync(extracted, flush: true);
          return extracted;
        });
      }
    } else {
      /// Memory-only mode: extract directly
      final zipBytes = await _loadZip(fontName);
      fontBytes = await Isolate.run(() => _extractFont(zipBytes));
    }

    /// Register font dynamically in Flutter engine
    final loader = FontLoader(fontName);
    loader.addFont(Future.value(ByteData.view(fontBytes!.buffer)));
    await loader.load();

    // The plain page (tajwīd colours off) draws from the same font with one
    // palette entry made transparent in memory: entry 14, King Fahd's frames
    // round the vowel that changes when the reciter stops (see
    // [framesPaletteEntry]). The bundled font file is never changed.
    final plain = FontLoader(plainFamily(pageNumber));
    plain.addFont(Future.value(
        ByteData.view(withPaletteAlpha(fontBytes, {framesPaletteEntry: 0}).buffer)));
    await plain.load();
    if (nightWanted) await _registerNight(pageNumber, fontBytes);
  }

  /// ================= HELPERS =================
  /// Ensures font file exists on disk (background preparation)
  // static Future<void> _prepareFontFileIfNeeded(
  //     int page, Directory? dir) async {
  //   if (_currentMode != FontStorageMode.permanentDisk) return;
  //
  //   final fontName = _getFontName(page);
  //   final path = '${dir!.path}/$fontName.ttf';
  //   final file = File(path);
  //
  //   if (file.existsSync() && file.lengthSync() > 1000) return;
  //
  //   final zipBytes = await _loadZip(fontName);
  //
  //   final extracted = await Isolate.run(() => _extractFont(zipBytes));
  //   await file.writeAsBytes(extracted, flush: true);
  // }

  /// Loads zipped font from assets
  static Future<Uint8List> _loadZip(String fontName) async {
    final data = await rootBundle.load(
      'packages/qcf_quran_plus/assets/fonts/qcf_tajweed/$fontName.zip',
    );
    return data.buffer.asUint8List();
  }

  /// Generates font name based on page number
  static String _getFontName(int page) {
    return 'QCF4_tajweed_${page.toString().padLeft(3, '0')}';
  }

  /// Extracts TTF font from ZIP archive
  static Uint8List _extractFont(Uint8List zipBytes) {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    for (final file in archive) {
      if (file.name.endsWith('.ttf')) {
        return Uint8List.fromList(file.content as List<int>);
      }
    }
    throw Exception("Font not found in archive");
  }
}
