import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:chatconnect/models/user_profile.dart';
import 'package:chatconnect/screens/counselor/counselor_login_screen.dart';
import 'package:chatconnect/services/auth_service.dart';
import 'package:chatconnect/services/demo/demo_store.dart';
import 'package:chatconnect/services/mock_auth_service.dart';
import 'package:chatconnect/theme/app_theme.dart';

void main() {
  setUp(() => dotenv.loadFromString(isOptional: true));

  Future<void> pumpLogin(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthService>(
        create: (_) => MockAuthService(
          demoStore: DemoStore(),
          appRole: UserRole.counselor,
        ),
        child: MaterialApp(
          theme: AppTheme.light,
          home: const CounselorLoginScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final size in const [Size(1400, 900), Size(400, 800)]) {
    testWidgets('portal sign-in offers both roles at ${size.width}px', (
      tester,
    ) async {
      await pumpLogin(tester, size);
      expect(find.text('Guidance Counselor'), findsOneWidget);
      expect(find.text('Peer Facilitator'), findsOneWidget);
      expect(find.text('Staff email'), findsOneWidget);

      await tester.tap(find.text('Peer Facilitator'));
      await tester.pumpAndSettle();
      expect(find.text('Student email'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('peer sign-in is refused in the offline demo', (tester) async {
    await pumpLogin(tester, const Size(1400, 900));
    await tester.tap(find.text('Peer Facilitator'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'peer@wvsu.edu.ph');
    await tester.enterText(find.byType(TextField).last, 'secret');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
    await tester.pumpAndSettle();
    expect(find.textContaining('needs the online server'), findsOneWidget);
  });
}
