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
      await tester.pumpWidget(
        const ProviderScope(
          child: PsTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PS Tracker'), findsOneWidget);
      expect(find.text('Continue in Local Device Mode'), findsOneWidget);

      await tester.tap(find.text('Continue in Local Device Mode'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(find.text('Currently Playing'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    });
  });
}
