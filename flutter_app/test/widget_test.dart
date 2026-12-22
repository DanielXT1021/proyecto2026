import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vivero_ia/app/app.dart';
import 'package:vivero_ia/core/config/app_config.dart';

void main() {
  testWidgets('AgroVision shell renders brand and bottom navigation', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const AgroVisionApp());
    await tester.pumpAndSettle();

    expect(find.text(AppConfig.appName), findsWidgets);
    expect(find.text('Plantas'), findsOneWidget);
    expect(find.text('Cámara'), findsOneWidget);
    expect(find.text('Cuidados'), findsOneWidget);
    expect(find.text('Ajustes'), findsOneWidget);
  });
}
