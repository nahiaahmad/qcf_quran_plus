import 'package:flutter/material.dart';
import 'package:qcf_quran_plus/src/widgets/quran_line.dart';
import 'package:qcf_quran_plus/src/widgets/surah_header_widget.dart';

import '../models/highlight_verse.dart';
import '../utils/dk_quran.dart';
import '../utils/ip_quran.dart';
import '../utils/qcf_page.dart';
import '../utils/qcf_layout.dart';
import '../utils/qcf_recite.dart';
import '../utils/font_loader_service.dart';
import '../models/quran_page.dart';
import '../services/get_page.dart';
import 'bsmallah_widget.dart';

/// A widget that displays the entire Quran using a swipeable PageView.
class QuranPageView extends StatelessWidget {
  final PageController pageController;
  final Function(int)? onPageChanged;

  // A standard list of highlights passed directly without a ValueNotifier
  final List<HighlightVerse> highlights;

  final Widget? topBar;
  final Widget? bottomBar;
  final void Function(
    int surahNumber,
    int verseNumber,
    LongPressStartDetails details,
  )?
  onLongPress;
  final int quranPagesCount;
  final Widget Function(BuildContext context, int surahNumber)?
  surahHeaderBuilder;
  final Widget Function(BuildContext context, int surahNumber)?
  basmallahBuilder;
  final bool isDarkMode;
  final TextStyle? ayahStyle;
  final Color? pageBackgroundColor;
  final bool isTajweed;

  /// Optional [ColorFilter] applied to the end-of-verse ayah-number glyph.
  ///
  /// When non-null, this filter overrides the default light/dark behavior
  /// for the number glyph only. Pass [ColorFilter.mode] for a flat color,
  /// or [ColorFilter.matrix] for a hue rotation that preserves the
  /// glyph's internal shading.
  final ColorFilter? ayahNumberFilter;

  /// Draw the Mushaf in DigitalKhatt instead of the QCF page fonts.
  final bool useDigitalKhatt;

  /// Draw the Mushaf in the Indo-Pak script ([IpQuran]); wins over
  /// [useDigitalKhatt].
  final bool useIndoPak;

  /// DigitalKhatt only: ink of uncoloured text, and of the end-of-verse sign.
  final Color? inkColor;
  final Color? markerColor;

  /// QCF true size: the page colour (see [QuranLine.paperColor]).
  final Color? paperColor;

  /// QCF true size: each word's look while reciting (see [QuranLine.wordLook]).
  final QcfWordLookFn? wordLook;
  final Listenable? wordLookListenable;

  /// QCF true size: a long press on a word drawn wrong (see
  /// [QuranLine.onWrongWordLongPress]).
  final QcfWrongWordLongPressFn? onWrongWordLongPress;

  // Pre-loaded list of Quran pages
  final List<QuranPage> pages;

  QuranPageView({
    super.key,
    required this.pageController,
    this.onPageChanged,
    required this.highlights,
    this.onLongPress,
    this.quranPagesCount =
        604, // Default to the standard 604 pages of the Madani Mushaf
    this.topBar,
    this.bottomBar,
    this.surahHeaderBuilder,
    this.basmallahBuilder,
    this.ayahStyle,
    this.pageBackgroundColor,
    this.isTajweed = true,
    required this.isDarkMode,
    this.ayahNumberFilter,
    this.useDigitalKhatt = false,
    this.useIndoPak = false,
    this.inkColor,
    this.markerColor,
    this.paperColor,
    this.wordLook,
    this.wordLookListenable,
    this.onWrongWordLongPress,
  }) : pages = _loadQuranData(quranPagesCount);

  /// Static helper method to load the Quran pages only once upon widget initialization.
  static List<QuranPage> _loadQuranData(int count) {
    final processor = GetPage();
    processor.getQuran(count);
    return processor.staticPages;
  }

  @override
  Widget build(BuildContext context) {
    // Force Right-to-Left (RTL) text direction for Arabic
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: pageBackgroundColor ?? Colors.transparent,
        child: PageView.builder(
          allowImplicitScrolling:
              false, // Pre-render adjacent pages for smoother scrolling
          controller: pageController,
          itemCount: pages.length,
          onPageChanged: (index) {
            final int page =
                index + 1; // Convert 0-indexed to 1-indexed page numbers
            onPageChanged?.call(page);
          },
          itemBuilder: (context, index) {
            final int pageNum = index + 1;

            return Column(
              children: [
                // Display top bar if provided (e.g., for Surah name, Juz info)
                ?topBar,

                // The main Quran page content
                Expanded(
                  child: QuranSinglePageWidget(
                    key: ValueKey(
                      'page_content_$pageNum',
                    ), // Helps Flutter optimize rendering
                    isTajweed: isTajweed,
                    page: pages[index],
                    pageIndex: pageNum,
                    highlights:
                        highlights, // Pass the static list of highlights
                    onLongPress: onLongPress,
                    pageController: pageController,
                    surahHeaderBuilder: surahHeaderBuilder,
                    basmallahBuilder: basmallahBuilder,
                    ayahStyle: ayahStyle,
                    isDark: isDarkMode,
                    ayahNumberFilter: ayahNumberFilter,
                    useDigitalKhatt: useDigitalKhatt,
                    useIndoPak: useIndoPak,
                    inkColor: inkColor,
                    markerColor: markerColor,
                    paperColor: paperColor,
                    wordLook: wordLook,
                    wordLookListenable: wordLookListenable,
                    onWrongWordLongPress: onWrongWordLongPress,
                  ),
                ),

                // Display bottom bar if provided (e.g., for page numbers)
                ?bottomBar,
              ],
            );
          },
        ),
      ),
    );
  }
}

// ====================== QuranSinglePageWidget ======================

/// A widget responsible for rendering the layout of a single Quran page.
class QuranSinglePageWidget extends StatelessWidget {
  final QuranPage page;
  final int pageIndex;
  final List<HighlightVerse> highlights;
  final void Function(int, int, LongPressStartDetails)? onLongPress;
  final PageController pageController;
  final Widget Function(BuildContext context, int surahNumber)?
  surahHeaderBuilder;
  final Widget Function(BuildContext context, int surahNumber)?
  basmallahBuilder;
  final TextStyle? ayahStyle;
  final bool isTajweed;
  final bool isDark;

  /// See [QuranPageView.ayahNumberFilter].
  final ColorFilter? ayahNumberFilter;

  /// See [QuranPageView.useDigitalKhatt], [QuranPageView.inkColor] and
  /// [QuranPageView.markerColor].
  final bool useDigitalKhatt;
  final Color? inkColor;
  final Color? markerColor;

  /// See [QuranPageView.useIndoPak].
  final bool useIndoPak;

  /// QCF true size: the page colour (see [QuranLine.paperColor]).
  final Color? paperColor;

  /// QCF true size: each word's look while reciting (see [QuranLine.wordLook]).
  final QcfWordLookFn? wordLook;
  final Listenable? wordLookListenable;

  /// QCF true size: a long press on a word drawn wrong (see
  /// [QuranLine.onWrongWordLongPress]).
  final QcfWrongWordLongPressFn? onWrongWordLongPress;

  const QuranSinglePageWidget({
    super.key,
    required this.page,
    required this.pageIndex,
    required this.highlights,
    this.onLongPress,
    required this.pageController,
    this.surahHeaderBuilder,
    this.basmallahBuilder,
    this.ayahStyle,
    required this.isDark,
    this.isTajweed = true,
    this.ayahNumberFilter,
    this.useDigitalKhatt = false,
    this.useIndoPak = false,
    this.inkColor,
    this.markerColor,
    this.paperColor,
    this.wordLook,
    this.wordLookListenable,
    this.onWrongWordLongPress,
  });

  /// The page draws the print's own lines ([QuranPage.lines], with the
  /// surah banners where the print has them): DigitalKhatt and Indo-Pak.
  /// The QCF page fonts draw their own lines ([QcfLayout]).
  bool get _printLines => useDigitalKhatt || useIndoPak;

  @override
  Widget build(BuildContext context) {
    final deviceSize = MediaQuery.of(context).size;
    final orientation = MediaQuery.of(context).orientation;

    // RepaintBoundary isolates the page rendering to prevent unnecessary repaints of the whole screen
    return RepaintBoundary(
      child: SizedBox(
        height: deviceSize.height,
        // The first two pages (Al-Fatihah and early Al-Baqarah) have a unique, centered layout
        child: (pageIndex == 1 || pageIndex == 2)
            ? _buildFirstTwoPages(context, deviceSize, isDark)
            : _buildStandardPage(context, deviceSize, orientation, isDark),
      ),
    );
  }

  /// Builds the layout specifically for Page 1 (Al-Fatihah) and Page 2 (Al-Baqarah).
  Widget _buildFirstTwoPages(
    BuildContext context,
    Size deviceSize,
    bool isDark,
  ) {
    if (useIndoPak) {
      return _buildFirstTwoPagesIp(context, deviceSize, isDark);
    }
    if (!useDigitalKhatt) {
      return _buildFirstTwoPagesQcf(context, deviceSize, isDark);
    }
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Display Surah Header if verses exist on this page
              if (page.ayahs.isNotEmpty)
                surahHeaderBuilder?.call(context, page.ayahs[0].surahNumber) ??
                    SurahHeaderWidget(suraNumber: page.ayahs[0].surahNumber),

              // Display Basmallah on page 2 (Al-Baqarah)
              if (page.pageNumber == 2 && page.ayahs.isNotEmpty)
                basmallahBuilder?.call(context, page.ayahs[0].surahNumber) ??
                    BasmallahWidget(
                      page.ayahs[0].surahNumber,
                      useDigitalKhatt: useDigitalKhatt,
                      isTajweed: isTajweed,
                      inkColor: inkColor,
                    ),

              // Render the actual lines of the Quran text
              ...page.lines.map(
                (line) => _buildQuranLine(
                  line,
                  deviceSize,
                  BoxFit.scaleDown,
                  isDark,
                  dkFontSize: useDigitalKhatt
                      ? DkQuran.pageFontSize(
                          page,
                          lineWidth: deviceSize.width - 16,
                          lineHeight: 0,
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Builds the standard layout for pages 3 through 604.
  Widget _buildStandardPage(
    BuildContext context,
    Size deviceSize,
    Orientation orientation,
    bool isDark,
  ) {
    // QCF draws the page fonts' own lines; DigitalKhatt and Indo-Pak the
    // print lines.
    final lines = _printLines ? page.lines : QcfLayout.linesFor(page);
    // The lines that open a surah: the first line of the page whose first
    // ayah is that surah's ayah 1. Decided from the page itself, once, so a
    // line built again (sideways the page scrolls, and the list rebuilds a
    // line that left the screen) keeps its banner and basmala. A set filled
    // while building lost them on the second build (ShiaNur b32, 2026-12-22).
    final surahOpeners = <int>{};
    final seenSurahs = <String>{};
    for (var i = 0; i < lines.length; i++) {
      final ayahs = lines[i].ayahs;
      if (ayahs.isNotEmpty &&
          ayahs[0].ayahNumber == 1 &&
          seenSurahs.add(ayahs[0].surahNameAr)) {
        surahOpeners.add(i);
      }
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        return ListView.builder(
          // Disable scrolling in portrait mode (fits perfectly), enable in landscape
          physics: orientation == Orientation.portrait
              ? const NeverScrollableScrollPhysics()
              : const BouncingScrollPhysics(),
          // Portrait: the 15 lines fill the box exactly and never scroll, so
          // nothing is clipped at its edge. A letter whose tail hangs below
          // the last line (the ع of «فاقع», page 10) is drawn whole; the
          // reader decides how far the page may draw past its box.
          clipBehavior: orientation == Orientation.portrait
              ? Clip.none
              : Clip.hardEdge,
          itemCount: lines.length,
          itemBuilder: (context, lineIndex) {
            final line = lines[lineIndex];
            // Does this line open a new surah? (See [surahOpeners].)
            final bool isFirstAyahInSurah = surahOpeners.contains(lineIndex);

            // Calculate available height based on screen orientation
            double availableHeight = (orientation == Orientation.portrait
                ? constraints.maxHeight
                : deviceSize.width);

            // The print's grid: every page is 15 equal line slots. A text
            // line, a surah banner and a basmala each take exactly one slot,
            // so every line sits at the same height on every page (facing
            // pages line up) and every page ends where a full page ends.
            // Pages 3–604 always add up to 15 slots (test/print_layout_test).
            // The page box is the whole height: the reader places it between
            // its top bar and its player.
            final double lineHeight = availableHeight / 15;

            // A basmala held to one slot.
            Widget slot(Widget child) => SizedBox(
                  height: lineHeight > 0 ? lineHeight : 40,
                  child: child,
                );

            // A banner takes one slot but, as in the print, spans the text
            // width (95% of the page, at the banner picture's own 3421:403
            // shape, plus 2 + 2 padding); centred on its slot, it may reach a
            // little into the space of its neighbours (at most 0.2 slot).
            final double slotH = lineHeight > 0 ? lineHeight : 40;
            // QCF: the banner spans the text width (4 inside each side).
            double bannerH = (useDigitalKhatt && !useIndoPak
                        ? constraints.maxWidth * 0.95
                        : constraints.maxWidth - 2 * QcfPage.sideInset) *
                    403 /
                    3421 +
                4;
            if (bannerH > slotH * 1.4) bannerH = slotH * 1.4;
            Widget bannerSlot(Widget child) => SizedBox(
                  height: slotH,
                  child: OverflowBox(
                    minHeight: bannerH,
                    maxHeight: bannerH,
                    child: child,
                  ),
                );

            // DigitalKhatt: one font size for the whole page.
            final double? dkFontSize = useDigitalKhatt && !useIndoPak
                ? DkQuran.pageFontSize(
                    page,
                    lineWidth: deviceSize.width - 32,
                    lineHeight: lineHeight > 0 ? lineHeight : 40,
                  )
                : null;
            // QCF: one true font size for the whole page (never stretched),
            // the lines reaching almost to the edge (owner 2026-12-02: «barely
            // a tiny space left»): 4 inside the page box. Indo-Pak keeps the
            // QCF page's width.
            final double lineWidth = useDigitalKhatt && !useIndoPak
                ? deviceSize.width - 32
                : deviceSize.width - 2 * QcfPage.sideInset;
            final double? qcfFontSize = _printLines
                ? null
                : QcfPage.pageFontSize(page, lineWidth);
            // Indo-Pak: one letter size for the whole page, so its longest
            // justified line fits.
            final double? ipFontSize = useIndoPak
                ? IpQuran.pageFontSize(
                    page,
                    lineWidth: lineWidth,
                    lineHeight: lineHeight > 0 ? lineHeight : 40,
                  )
                : null;

            return Column(
              children: [
                // Insert Header and Basmallah if this line starts a new Surah
                // (the header stays on the previous page for the surahs the
                // print opens with their basmala alone).
                if (isFirstAyahInSurah && line.ayahs.isNotEmpty) ...[
                  // (DigitalKhatt's print layout only; the QCF page fonts
                  // open every surah on its own page.)
                  if (!_printLines ||
                      !surahsWithBannerOnPreviousPage
                          .contains(line.ayahs[0].surahNumber))
                    bannerSlot(
                      surahHeaderBuilder?.call(
                            context,
                            line.ayahs[0].surahNumber,
                          ) ??
                          SurahHeaderWidget(
                              suraNumber: line.ayahs[0].surahNumber),
                    ),

                  // Add Basmallah unless it's Surah 9 (At-Tawbah)
                  if (line.ayahs[0].surahNumber != 9)
                    slot(
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: basmallahBuilder?.call(
                              context,
                              line.ayahs[0].surahNumber,
                            ) ??
                            BasmallahWidget(
                              line.ayahs[0].surahNumber,
                              useDigitalKhatt: useDigitalKhatt,
                              useIndoPak: useIndoPak,
                              isTajweed: isTajweed,
                              inkColor: inkColor,
                              fontSize: useIndoPak ? ipFontSize : dkFontSize,
                              stretched: true,
                            ),
                      ),
                    ),
                ],

                // The actual line of Quranic text
                SizedBox(
                  width: lineWidth, // Apply padding
                  height: lineHeight > 0
                      ? lineHeight
                      : 40, // Fallback height if calculations fail
                  child: _buildQuranLine(
                    line,
                    deviceSize,
                    // If the line contains the end of an Ayah and is marked as centered, scale it down. Otherwise, stretch it to fill the line width (Justified text).
                    line.ayahs.isNotEmpty && line.ayahs.last.centered
                        ? BoxFit.scaleDown
                        : BoxFit.fill,
                    isDark,
                    dkFontSize: dkFontSize,
                    qcfFontSize: qcfFontSize,
                    ipFontSize: ipFontSize,
                  ),
                ),

                // The next surah's banner under the last line, as in the print.
                if (_printLines &&
                    lineIndex == lines.length - 1 &&
                    page.trailingBannerSurah != null)
                  bannerSlot(
                    surahHeaderBuilder?.call(
                            context, page.trailingBannerSurah!) ??
                        SurahHeaderWidget(
                            suraNumber: page.trailingBannerSurah!),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  /// QCF pages 1-2 (owner 2026-12-02: «al-Baqara needs the same treatment …
  /// banner for al-Fātiḥa and al-Baqara need to be aligned»): the same
  /// 15-slot grid, letter size (page 3's), word gaps and banner width as
  /// every other page; the lines stay centred as printed.
  Widget _buildFirstTwoPagesQcf(
    BuildContext context,
    Size deviceSize,
    bool isDark,
  ) {
    final lineWidth = deviceSize.width - 2 * QcfPage.sideInset;
    final reference = (GetPage()..getQuran(604)).staticPages[2];
    return FutureBuilder<void>(
      future: QcfFontLoader.ensureFontLoaded(3),
      builder: (context, _) {
        final fs = QcfPage.pageFontSize(reference, lineWidth);
        // Sideways, pages 1-2 take the grid of every other sideways page
        // (a slot is a fifteenth of the screen's width, the banner spans the
        // page box) and scroll like them. Fifteen slots squeezed into the
        // short sideways height drew the lines on top of each other
        // (ShiaNur b32, 2026-12-22).
        final sideways =
            MediaQuery.orientationOf(context) == Orientation.landscape;
        return LayoutBuilder(builder: (context, constraints) {
          final h = sideways
              ? deviceSize.width
              : constraints.maxHeight.isFinite
                  ? constraints.maxHeight
                  : deviceSize.height;
          final slotH = h / 15;
          double bannerH = (sideways
                      ? constraints.maxWidth - 2 * QcfPage.sideInset
                      : lineWidth) *
                  403 /
                  3421 +
              4;
          if (bannerH > slotH * 1.4) bannerH = slotH * 1.4;
          final surah = page.ayahs.isNotEmpty ? page.ayahs[0].surahNumber : 1;
          final column = Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (page.ayahs.isNotEmpty)
                  SizedBox(
                    height: slotH,
                    child: OverflowBox(
                      minHeight: bannerH,
                      maxHeight: bannerH,
                      child: surahHeaderBuilder?.call(context, surah) ??
                          SurahHeaderWidget(suraNumber: surah),
                    ),
                  ),
                if (page.pageNumber == 2 && page.ayahs.isNotEmpty)
                  SizedBox(
                    height: slotH,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: basmallahBuilder?.call(context, surah) ??
                          BasmallahWidget(
                            surah,
                            useDigitalKhatt: false,
                            isTajweed: isTajweed,
                            inkColor: inkColor,
                          ),
                    ),
                  ),
                for (final line in QcfLayout.linesFor(page))
                  SizedBox(
                    width: lineWidth,
                    height: slotH,
                    child: _buildQuranLine(
                      line,
                      deviceSize,
                      BoxFit.scaleDown,
                      isDark,
                      qcfFontSize: fs,
                    ),
                  ),
              ],
          );
          if (!sideways) return Center(child: column);
          // As the other pages' list: the reader's padding is its room above
          // the first line and below the last.
          return ListView(
            physics: const BouncingScrollPhysics(),
            clipBehavior: Clip.hardEdge,
            children: [column],
          );
        });
      },
    );
  }

  /// Indo-Pak pages 1-2: the grid of the QCF pages 1-2 (15 slots, the
  /// banner at the text width, sideways scrolling like every other page),
  /// the print's lines, and page 3's letter size unless a line needs less.
  Widget _buildFirstTwoPagesIp(
    BuildContext context,
    Size deviceSize,
    bool isDark,
  ) {
    final lineWidth = deviceSize.width - 2 * QcfPage.sideInset;
    final pages3 = (GetPage()..getQuran(604)).staticPages;
    final sideways =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return LayoutBuilder(builder: (context, constraints) {
      final h = sideways
          ? deviceSize.width
          : constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : deviceSize.height;
      final slotH = h / 15;
      var fs = IpQuran.pageFontSize(pages3[2],
          lineWidth: lineWidth, lineHeight: slotH);
      for (final line in page.lines) {
        final fit = IpQuran.lineFitSize(line, lineWidth);
        if (fit != null && fit < fs) fs = fit;
      }
      double bannerH = (sideways
                  ? constraints.maxWidth - 2 * QcfPage.sideInset
                  : lineWidth) *
              403 /
              3421 +
          4;
      if (bannerH > slotH * 1.4) bannerH = slotH * 1.4;
      final surah = page.ayahs.isNotEmpty ? page.ayahs[0].surahNumber : 1;
      final column = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (page.ayahs.isNotEmpty)
            SizedBox(
              height: slotH,
              child: OverflowBox(
                minHeight: bannerH,
                maxHeight: bannerH,
                child: surahHeaderBuilder?.call(context, surah) ??
                    SurahHeaderWidget(suraNumber: surah),
              ),
            ),
          if (page.pageNumber == 2 && page.ayahs.isNotEmpty)
            SizedBox(
              height: slotH,
              child: basmallahBuilder?.call(context, surah) ??
                  BasmallahWidget(
                    surah,
                    useIndoPak: true,
                    inkColor: inkColor,
                    fontSize: fs,
                  ),
            ),
          for (final line in page.lines)
            SizedBox(
              width: lineWidth,
              height: slotH,
              child: _buildQuranLine(
                line,
                deviceSize,
                BoxFit.scaleDown,
                isDark,
                ipFontSize: fs,
              ),
            ),
        ],
      );
      if (!sideways) return Center(child: column);
      return ListView(
        physics: const BouncingScrollPhysics(),
        clipBehavior: Clip.hardEdge,
        children: [column],
      );
    });
  }

  /// Renders a single line of Quran text and handles highlights and interactions.
  Widget _buildQuranLine(
    Line line,
    Size deviceSize,
    BoxFit boxFit,
    bool isDark, {
    double? dkFontSize,
    double? qcfFontSize,
    double? ipFontSize,
  }) {
    return RepaintBoundary(
      child: QuranLine(
        line,
        highlights, // Passes the normal list of highlighted verses directly
        boxFit: boxFit,
        onLongPress: onLongPress,
        ayahStyle: ayahStyle,
        isTajweed: isTajweed,
        isDark: isDark,
        ayahNumberFilter: ayahNumberFilter,
        useDigitalKhatt: useDigitalKhatt,
        useIndoPak: useIndoPak,
        ipFontSize: ipFontSize,
        inkColor: inkColor,
        markerColor: markerColor,
                    paperColor: paperColor,
                    wordLook: wordLook,
                    wordLookListenable: wordLookListenable,
                    onWrongWordLongPress: onWrongWordLongPress,
        dkFontSize: dkFontSize,
        qcfFontSize: qcfFontSize,
      ),
    );
  }
}
