import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/utils/app_theme.dart';
import 'package:smart_library/widgets/liquid_navigation_bar.dart';

const _destinations = [
  LiquidNavigationDestination(
    label: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
  ),
  LiquidNavigationDestination(
    label: 'Explore',
    icon: Icons.explore_outlined,
    selectedIcon: Icons.explore_rounded,
  ),
  LiquidNavigationDestination(
    label: 'My Books',
    icon: Icons.book_outlined,
    selectedIcon: Icons.book_rounded,
  ),
  LiquidNavigationDestination(
    label: 'Profile',
    icon: Icons.person_outline_rounded,
    selectedIcon: Icons.person_rounded,
  ),
];

void main() {
  testWidgets(
    'tabs expose selected state and navigate to the requested index',
    (tester) async {
      await tester.pumpWidget(const _NavigationHarness());
      expect(find.text('Home'), findsOneWidget);
      expect(_isSelected(tester, 'Home'), isTrue);
      expect(_isSelected(tester, 'Explore'), isFalse);
      await tester.tap(find.byKey(const ValueKey('liquid-tab-explore')));
      await tester.pumpAndSettle();
      expect(_isSelected(tester, 'Explore'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rapid tab taps retarget the active spring without queuing', (
    tester,
  ) async {
    await tester.pumpWidget(const _NavigationHarness());
    for (final tab in ['explore', 'profile', 'my-books', 'home', 'profile']) {
      await tester.tap(find.byKey(ValueKey('liquid-tab-$tab')));
      await tester.pump(const Duration(milliseconds: 45));
    }
    await tester.pumpAndSettle();
    expect(_isSelected(tester, 'Profile'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion moves immediately and removes backdrop blur', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const _NavigationHarnessBody(),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('liquid-tab-my-books')));
    await tester.pump();
    expect(_isSelected(tester, 'My Books'), isTrue);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('keyboard hides navigation and safe-area padding is preserved', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.viewPadding = const FakeViewPadding(bottom: 24);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            padding: const EdgeInsets.only(bottom: 24),
            viewPadding: const EdgeInsets.only(bottom: 24),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: const SizedBox.expand(),
          bottomNavigationBar: LiquidNavigationBar(
            destinations: _destinations,
            selectedIndex: 0,
            onDestinationSelected: _noOp,
          ),
        ),
      ),
    );
    final nav = find.byKey(const ValueKey('liquid-nav-capsule'));
    expect(tester.getRect(nav).bottom, lessThanOrEqualTo(820));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(viewInsets: EdgeInsets.only(bottom: 280)),
          child: Scaffold(
            body: SizedBox.expand(),
            bottomNavigationBar: LiquidNavigationBar(
              destinations: _destinations,
              selectedIndex: 0,
              onDestinationSelected: _noOp,
            ),
          ),
        ),
      ),
    );
    expect(find.byType(LiquidNavigationBar), findsOneWidget);
    expect(tester.getSize(find.byType(LiquidNavigationBar)).height, 0);
    tester.view.resetViewPadding();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('navigation fits narrow, wide, landscape and scaled layouts', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    for (final size in [
      const Size(320, 720),
      const Size(360, 800),
      const Size(600, 900),
      const Size(800, 1000),
      const Size(800, 400),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: const _NavigationHarnessBody(),
        ),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('liquid-nav-capsule'))).width,
        lessThanOrEqualTo(size.width - 24),
      );
      expect(tester.takeException(), isNull, reason: 'viewport $size');
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('student and administrator themes retain readable glass labels', (
    tester,
  ) async {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(
        MaterialApp(theme: theme, home: const _NavigationHarnessBody()),
      );
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Explore'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('persistent tab stack builds lazily and retains local state', (
    tester,
  ) async {
    final index = ValueNotifier<int>(0);
    addTearDown(index.dispose);
    var firstBuilds = 0;
    var secondBuilds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<int>(
          valueListenable: index,
          builder: (context, selected, _) => Scaffold(
            body: PersistentTabStack(
              index: selected,
              children: [
                _CounterTab(onInit: () => firstBuilds++),
                _CounterTab(onInit: () => secondBuilds++),
              ],
            ),
            floatingActionButton: FloatingActionButton(
              onPressed: () => index.value = (selected + 1) % 2,
              child: const Icon(Icons.swap_horiz),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(firstBuilds, 1);
    expect(secondBuilds, 0);
    await tester.tap(find.text('Increment'));
    await tester.pump();
    expect(find.text('Count 1'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.swap_horiz));
    await tester.pumpAndSettle();
    expect(secondBuilds, 1);
    await tester.tap(find.byIcon(Icons.swap_horiz));
    await tester.pumpAndSettle();
    expect(find.text('Count 1'), findsOneWidget);
    expect(firstBuilds, 1);
  });

  testWidgets(
    'scroll position survives switching away from and back to a tab',
    (tester) async {
      final index = ValueNotifier<int>(0);
      final scroll = ScrollController();
      addTearDown(index.dispose);
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<int>(
            valueListenable: index,
            builder: (context, selected, _) => Scaffold(
              body: PersistentTabStack(
                index: selected,
                children: [
                  ListView.builder(
                    key: const ValueKey('persistent-scroll-tab'),
                    controller: scroll,
                    itemCount: 80,
                    itemBuilder: (context, i) =>
                        SizedBox(height: 64, child: Text('Scroll row $i')),
                  ),
                  const Center(child: Text('Other tab')),
                ],
              ),
              floatingActionButton: FloatingActionButton(
                onPressed: () => index.value = (selected + 1) % 2,
                child: const Icon(Icons.swap_horiz),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('persistent-scroll-tab')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      final savedOffset = scroll.offset;
      expect(savedOffset, greaterThan(0));
      await tester.tap(find.byIcon(Icons.swap_horiz));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.swap_horiz));
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(savedOffset, .1));
    },
  );
}

bool _isSelected(WidgetTester tester, String label) => tester
    .widget<Semantics>(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == label,
      ),
    )
    .properties
    .selected!;

void _noOp(int index) {}

class _NavigationHarness extends StatefulWidget {
  const _NavigationHarness();
  @override
  State<_NavigationHarness> createState() => _NavigationHarnessState();
}

class _NavigationHarnessState extends State<_NavigationHarness> {
  int index = 0;
  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: AppTheme.lightTheme,
    home: Scaffold(
      body: Center(child: Text('Destination $index')),
      bottomNavigationBar: LiquidNavigationBar(
        destinations: _destinations,
        selectedIndex: index,
        onDestinationSelected: (value) => setState(() => index = value),
      ),
    ),
  );
}

class _NavigationHarnessBody extends StatefulWidget {
  const _NavigationHarnessBody();
  @override
  State<_NavigationHarnessBody> createState() => _NavigationHarnessBodyState();
}

class _NavigationHarnessBodyState extends State<_NavigationHarnessBody> {
  int index = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Text('Destination $index'),
    bottomNavigationBar: LiquidNavigationBar(
      destinations: _destinations,
      selectedIndex: index,
      onDestinationSelected: (value) => setState(() => index = value),
    ),
  );
}

class _CounterTab extends StatefulWidget {
  const _CounterTab({required this.onInit});
  final VoidCallback onInit;
  @override
  State<_CounterTab> createState() => _CounterTabState();
}

class _CounterTabState extends State<_CounterTab> {
  int count = 0;
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Count $count'),
          TextButton(
            onPressed: () => setState(() => count++),
            child: const Text('Increment'),
          ),
        ],
      ),
    );
  }
}
