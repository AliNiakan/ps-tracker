import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ps_tracker/app.dart';
import 'package:ps_tracker/core/utils/validators.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  group('Auth & Input Validators', () {
    test('Validates email, password, username, and optional URLs', () {
      expect(Validators.email('bad'), isNotNull);
      expect(Validators.email('player@example.com'), isNull);

      expect(Validators.password('1234'), isNotNull);
      expect(Validators.password('StrongPass123'), isNull);

      expect(Validators.username('ab'), isNotNull);
      expect(Validators.username('bad user!'), isNotNull);
      expect(Validators.username('ps_hunter_01'), isNull);

      expect(Validators.optionalUrl(''), isNull);
      expect(Validators.optionalUrl('ftp://bad'), isNotNull);
      expect(Validators.optionalUrl('https://example.com/cover.png'), isNull);
    });
  });

  group('Navigation & Auth Flow', () {
    testWidgets('Unauthenticated user sees AuthScreen and can enter Local Mode',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(
          child: PsTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PS Tracker'), findsOneWidget);
      final localBtn = find.text('Continue in Local Device Mode');
      expect(localBtn, findsOneWidget);

      await tester.ensureVisible(localBtn);
      await tester.tap(localBtn);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(find.text('Library Games'), findsOneWidget);
      expect(find.text('Recently Played'), findsOneWidget);
    });
  });
}
