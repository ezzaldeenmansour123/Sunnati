/// Marketing capture harness (2026-12-08): renders REAL SUNNATI screens
/// with the REAL production databases (assets/sunnati.db +
/// assets/narrators.db) and writes golden PNGs for the launch package.
/// Run: flutter test test/capture_screens_test.dart --update-goldens
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sunnati/core/theme.dart';
import 'package:sunnati/data/database.dart';
import 'package:sunnati/data/user_repository.dart';
import 'package:sunnati/ui/widgets/isnad_text.dart';
import 'package:sunnati/ui/hadith_reader_screen.dart';
import 'package:sunnati/ui/home_screen.dart';
import 'package:sunnati/ui/isnad_analysis_screen.dart';
import 'package:sunnati/ui/library_screen.dart';
import 'package:sunnati/ui/narrators_screen.dart';
import 'package:sunnati/ui/search_screen.dart';

import 'synthetic_db.dart';

Future<void> _loadFonts() async {
  final amiri = FontLoader('Amiri')
    ..addFont(
      Future<ByteData>.value(
        ByteData.sublistView(
          File('assets/fonts/Amiri-Regular.ttf').readAsBytesSync(),
        ),
      ),
    )
    ..addFont(
      Future<ByteData>.value(
        ByteData.sublistView(
          File('assets/fonts/Amiri-Bold.ttf').readAsBytesSync(),
        ),
      ),
    );
  await amiri.load();
  final iconsPath =
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
      'material_fonts/MaterialIcons-Regular.otf';
  if (File(iconsPath).existsSync()) {
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        Future<ByteData>.value(
          ByteData.sublistView(File(iconsPath).readAsBytesSync()),
        ),
      );
    await icons.load();
  }
  // Device fallback parity: CustomPaint text (isnad tree) uses the
  // platform fallback family; in tests that resolves to 'Roboto',
  // which would render Arabic as .notdef boxes. Load Noto Naskh
  // Arabic under that family name so captures match on-device
  // fallback rendering of the same real text.
  final fallback = FontLoader('Roboto')
    ..addFont(
      Future<ByteData>.value(
        ByteData.sublistView(
          File('/usr/share/fonts/truetype/noto/NotoNaskhArabic-Regular.ttf')
              .readAsBytesSync(),
        ),
      ),
    )
    ..addFont(
      Future<ByteData>.value(
        ByteData.sublistView(
          File('/usr/share/fonts/truetype/noto/NotoNaskhArabic-Bold.ttf')
              .readAsBytesSync(),
        ),
      ),
    );
  await fallback.load();
}

Future<Uint8List> _assetFromDisk(String assetPath) async {
  return File(assetPath).readAsBytes();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SunnatiDatabase db;
  late UserRepository userRepo;
  late Directory supportDir;

  setUpAll(() async {
    ensureSqliteLibrary();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _loadFonts();
    supportDir = Directory('build/capture_support');
    if (supportDir.existsSync()) {
      await supportDir.delete(recursive: true);
    }
    await supportDir.create(recursive: true);
    db = await SunnatiDatabase.open(
      supportDirOverride: supportDir,
      assetLoaderOverride: _assetFromDisk,
    );
    userRepo = await UserRepository.load();
  });

  tearDownAll(() async {
    await supportDir.delete(recursive: true);
  });

  Future<void> capture(
    WidgetTester tester,
    String name,
    Widget home, {
    Future<void> Function(WidgetTester tester)? interact,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          // Harness parity: material_ui's RichText does not inherit the
          // theme font the way on-device rendering does (Android font
          // fallback covers Arabic there); pin the app's intended
          // default style so captures show the real text legibly.
          child: DefaultTextStyle(
            style: const TextStyle(
              fontFamily: 'Amiri',
              color: Color(0xFF1A2E35),
            ),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
        theme: SunnatiTheme.light(),
        home: home,
      ),
    );
    await tester.pump(const Duration(milliseconds: 800));
    if (interact != null) await interact(tester);
    await tester.pump(const Duration(milliseconds: 800));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  testWidgets('capture home', (tester) async {
    await capture(
      tester,
      'home',
      HomeScreen(
        db: db,
        userRepo: userRepo,
        onThemeModeChanged: (_) {},
        onFontScaleChanged: (_) {},
      ),
    );
  });

  testWidgets('capture library', (tester) async {
    await capture(
      tester,
      'library',
      LibraryScreen(db: db, userRepo: userRepo),
    );
  });

  testWidgets('capture reader muslim 553', (tester) async {
    final hadith = db.hadithByNumber('muslim', 553);
    expect(hadith, isNotNull);
    await capture(
      tester,
      'reader',
      HadithReaderScreen(db: db, userRepo: userRepo, hadith: hadith!),
    );
  });

  testWidgets('capture reader scrolled', (tester) async {
    final hadith = db.hadithByNumber('muslim', 553);
    await capture(
      tester,
      'reader_scrolled',
      HadithReaderScreen(db: db, userRepo: userRepo, hadith: hadith!),
      interact: (tester) async {
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -640),
        );
        await tester.pump(const Duration(milliseconds: 1000));
      },
    );
  });

  testWidgets('capture reader tapped', (tester) async {
    final hadith = db.hadithByNumber('muslim', 553);
    await capture(
      tester,
      'reader_tapped',
      HadithReaderScreen(db: db, userRepo: userRepo, hadith: hadith!),
      interact: (tester) async {
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -640),
        );
        await tester.pump(const Duration(milliseconds: 800));
        final isnad = find.byType(InteractiveIsnadText);
        final rect = tester.getRect(isnad);
        // Tap عبد الرحمن بن مهدي (verified link) — first line,
        // left-of-center in the RTL paragraph.
        var shown = false;
        for (final (fx, fy) in [(0.2, 0.36), (0.3, 0.36), (0.12, 0.36), (0.2, 0.3)]) {
          await tester.tapAt(Offset(
            rect.left + rect.width * fx,
            rect.top + rect.height * fy,
          ));
          await tester.pump(const Duration(milliseconds: 600));
          if (find.textContaining('مصدر الحكم').evaluate().isNotEmpty) {
            shown = true;
            break;
          }
        }
        // ignore: avoid_print
        print('TAPPED_STATUS_SHOWN=$shown');
        await tester.pump(const Duration(milliseconds: 800));
      },
    );
  });

  testWidgets('capture search', (tester) async {
    await capture(
      tester,
      'search',
      SearchScreen(db: db),
      interact: (tester) async {
        final field = find.byType(TextField).first;
        await tester.tap(field);
        await tester.enterText(field, 'النيات');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.tap(find.text('بحث').last);
        await tester.pump(const Duration(milliseconds: 1500));
      },
    );
  });

  testWidgets('capture narrators', (tester) async {
    await capture(tester, 'narrators', NarratorsScreen(db: db));
  });

  testWidgets('capture narrator detail', (tester) async {
    await capture(
      tester,
      'narrator_detail',
      NarratorsScreen(db: db),
      interact: (tester) async {
        await tester.tap(find.textContaining('آدم بن أبي إياس').first);
        await tester.pump(const Duration(milliseconds: 1200));
      },
    );
  });

  testWidgets('capture isnad muslim 553', (tester) async {
    final links = db.chainForHadith(20000553);
    expect(links, isNotEmpty);
    await capture(
      tester,
      'isnad',
      IsnadAnalysisScreen(
        hadithId: 20000553,
        chainLinks: links,
        bookName: 'صحيح مسلم',
      ),
    );
  });
}
