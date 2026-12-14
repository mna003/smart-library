import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/widgets/glass_surface.dart';

void main() {
  testWidgets('glass surface keeps content legible in both themes', (tester) async {
    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(body: Center(child: GlassSurface(child: Text('Readable content')))),
      ));
      expect(find.text('Readable content'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
    }
  });

  testWidgets('glass surface uses opaque fallback when animations are disabled', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: const Scaffold(body: Center(child: GlassSurface(child: Text('Fallback')))),
      )),
    ));
    expect(find.text('Fallback'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
