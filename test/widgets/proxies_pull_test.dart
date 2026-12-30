import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/core_mocks.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

void main() {
  late ProviderContainer globalContainer;
  late ProviderSubscription<Profile?> currentProfileSubscription;
  late CoreMocks mocks;
  final groups = [
    for (final name in ['B', 'C'])
      Group(
        type: GroupType.Selector,
        name: name,
        all: [Proxy(name: 'node-$name', type: 'ss')],
      ),
  ];

  setUp(() {
    mocks = coreMocks();
    final profile = Profile.normal().copyWith(
      currentGroupName: 'B',
      unfoldSet: {'B', 'C'},
    );
    globalContainer = ProviderContainer(
      overrides: [
        initProvider.overrideWithBuild((_, _) => true),
        coreHandlerProvider.overrideWithValue(mocks.controller),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentGroupsStateProvider.overrideWithValue(
          GroupsState(value: groups),
        ),
      ],
    );
    globalState.container = globalContainer;
    globalContainer.read(groupsProvider.notifier).value = groups;
    currentProfileSubscription = globalContainer.listen(
      currentProfileProvider,
      (_, _) {},
    );
  });

  tearDown(() {
    currentProfileSubscription.close();
    globalContainer.dispose();
  });

  Future<void> mount(
    WidgetTester tester, {
    SupportPlatform platform = SupportPlatform.Android,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: globalContainer,
        child: TestApp(child: ProxiesView(platform: platform)),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
  }

  List<String> stubDelays() {
    final calls = <String>[];
    when(
      () => mocks.api.testDelay(
        any(),
        url: any(named: 'url'),
        timeout: any(named: 'timeout'),
        abort: any(named: 'abort'),
      ),
    ).thenAnswer((invocation) async {
      final name = invocation.positionalArguments.single as String;
      calls.add(name);
      return DelayResult(name: name, url: defaultTestUrl, value: 20);
    });
    return calls;
  }

  Future<void> pullDown(WidgetTester tester) async {
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(CustomScrollView).first),
    );
    for (var i = 0; i < 36; i++) {
      await finger.moveBy(const Offset(0, 8));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up();
    await tester.pump();
    await tester.pumpAndSettle();
  }

  testWidgets('pulling the proxies list down on Android tests every group', (
    tester,
  ) async {
    const size = Size(390, 800);
    setTestView(tester, size);
    globalContainer.read(viewSizeProvider.notifier).value = size;
    final calls = stubDelays();
    await mount(tester);
    expect(find.text('Pull down to test the delay'), findsNothing);
    await pullDown(tester);
    expect(calls.toSet(), {'node-B', 'node-C'});
  });

  testWidgets('pulling the proxies tabs down on Android tests every group', (
    tester,
  ) async {
    const size = Size(390, 800);
    setTestView(tester, size);
    globalContainer.read(viewSizeProvider.notifier).value = size;
    globalContainer
        .read(proxiesStyleSettingProvider.notifier)
        .update((state) => state.copyWith(type: ProxiesType.tab));
    final calls = stubDelays();
    await mount(tester);
    await pullDown(tester);
    expect(calls.toSet(), {'node-B', 'node-C'});
  });

  testWidgets('a short pull does not test anything', (tester) async {
    const size = Size(390, 800);
    setTestView(tester, size);
    globalContainer.read(viewSizeProvider.notifier).value = size;
    final calls = stubDelays();
    await mount(tester);
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(CustomScrollView).first),
    );
    await finger.moveBy(const Offset(0, 20));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('Pull down to test the delay'), findsOneWidget);
    await finger.up();
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
  });

  testWidgets('a desktop host does not pull to test', (tester) async {
    const size = Size(390, 800);
    setTestView(tester, size);
    globalContainer.read(viewSizeProvider.notifier).value = size;
    final calls = stubDelays();
    await mount(tester, platform: SupportPlatform.Linux);
    await pullDown(tester);
    expect(calls, isEmpty);
  });
}
