import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/glyph_finders.dart';
import '../helpers/test_app.dart';

void main() {
  ProviderContainer mountHome(
    WidgetTester tester, {
    required Size size,
    TabAnimation tabAnimation = TabAnimation.slide,
  }) {
    setTestView(tester, size);
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              NavigationItem(
                glyph: AppGlyphs.dashboard,
                label: PageLabel.dashboard,
                builder: (_) => const Center(child: Text('page:dashboard')),
              ),
              NavigationItem(
                glyph: AppGlyphs.proxies,
                label: PageLabel.proxies,
                builder: (_) => const Center(child: Text('page:proxies')),
              ),
              NavigationItem(
                glyph: AppGlyphs.tools,
                label: PageLabel.tools,
                builder: (_) => const Center(child: Text('page:tools')),
              ),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;
    container
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(tabAnimation: tabAnimation));
    return container;
  }

  Future<void> pumpHome(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pump();
  }

  int selectedIndex(WidgetTester tester) => tester
      .widget<FloatingNavigationBar>(find.byType(FloatingNavigationBar))
      .selectedIndex;

  testWidgets('swiping a mobile home page moves to the neighbouring tab', (
    tester,
  ) async {
    final container = mountHome(tester, size: const Size(500, 800));
    await pumpHome(tester, container);
    expect(find.text('page:dashboard').hitTestable(), findsOneWidget);

    await tester.fling(
      find.text('page:dashboard'),
      const Offset(-300, 0),
      1500,
    );
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.proxies);
    expect(selectedIndex(tester), 1);
    expect(find.text('page:proxies').hitTestable(), findsOneWidget);

    await tester.fling(find.text('page:proxies'), const Offset(300, 0), 1500);
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(selectedIndex(tester), 0);
    expect(find.text('page:dashboard').hitTestable(), findsOneWidget);

    await tester.tap(find.byGlyph(AppGlyphs.tools));
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.tools);
    expect(selectedIndex(tester), 2);
    expect(find.text('page:tools').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short swipe settles back on the current tab', (tester) async {
    final container = mountHome(tester, size: const Size(500, 800));
    await pumpHome(tester, container);

    await tester.drag(find.text('page:dashboard'), const Offset(-150, 0));
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(selectedIndex(tester), 0);
    expect(find.text('page:dashboard').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('swiping back from the first tab stays on it', (tester) async {
    final container = mountHome(tester, size: const Size(500, 800));
    await pumpHome(tester, container);

    await tester.fling(
      find.text('page:dashboard'),
      const Offset(300, 0),
      1500,
    );
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(find.text('page:dashboard').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the bottom bar follows a drag before the finger lifts', (
    tester,
  ) async {
    final container = mountHome(tester, size: const Size(500, 800));
    await pumpHome(tester, container);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('page:dashboard')),
    );
    await gesture.moveBy(const Offset(-120, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-200, 0));
    await tester.pump();

    expect(container.read(currentPageLabelProvider), PageLabel.proxies);
    expect(selectedIndex(tester), 1);

    await gesture.up();
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.proxies);
    expect(selectedIndex(tester), 1);
    expect(find.text('page:proxies').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a desktop drag does not switch tabs', (
    tester,
  ) async {
    final container = mountHome(tester, size: const Size(1200, 800));
    await pumpHome(tester, container);
    expect(find.byType(NavigationSidebar), findsOneWidget);

    await tester.fling(
      find.text('page:dashboard'),
      const Offset(-400, 0),
      1500,
    );
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(find.text('page:dashboard').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a swipe follows the fade tab animation in place', (
    tester,
  ) async {
    final container = mountHome(
      tester,
      size: const Size(500, 800),
      tabAnimation: TabAnimation.fade,
    );
    await pumpHome(tester, container);
    final start = tester.getTopLeft(find.text('page:dashboard')).dx;

    await tester.fling(
      find.text('page:dashboard'),
      const Offset(-300, 0),
      1500,
    );
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.proxies);
    expect(tester.getTopLeft(find.text('page:proxies')).dx, start);
    expect(find.text('page:proxies').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid swipes settle on a visible tab', (tester) async {
    final container = mountHome(tester, size: const Size(500, 800));
    await pumpHome(tester, container);

    await tester.fling(
      find.text('page:dashboard'),
      const Offset(-300, 0),
      1500,
    );
    await tester.pump(const Duration(milliseconds: 40));
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1500);
    await tester.pump(const Duration(milliseconds: 40));
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
    await tester.pumpAndSettle();

    final label = container.read(currentPageLabelProvider);
    final index = [
      PageLabel.dashboard,
      PageLabel.proxies,
      PageLabel.tools,
    ].indexOf(label);
    expect(index, isNonNegative);
    expect(selectedIndex(tester), index);
    expect(find.text('page:${label.name}').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a drag takes over a programmatic switch to a far tab', (
    tester,
  ) async {
    final container = mountHome(tester, size: const Size(500, 800));
    await pumpHome(tester, container);

    await tester.tap(find.byGlyph(AppGlyphs.tools));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.drag(find.byType(PageView), const Offset(200, 0));
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(selectedIndex(tester), 0);
    expect(find.text('page:dashboard').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
