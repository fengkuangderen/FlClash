import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'setting.dart';
import 'tab.dart';

class ProxiesView extends ConsumerStatefulWidget {
  const ProxiesView({super.key, this.picker = false, this.platform});

  /// Leaves the bar only its search and delay test, for picking a proxy from a
  /// sheet.
  final bool picker;

  /// The host's platform when null; Android pulls the page down to test.
  final SupportPlatform? platform;

  @override
  ConsumerState<ProxiesView> createState() => _ProxiesViewState();
}

class _ProxiesViewState extends ConsumerState<ProxiesView> {
  final GlobalKey<ProxiesTabViewState> _proxiesTabKey = GlobalKey();

  // The same instance on every build, so the bar changing with the current
  // group or its delay test leaves the page alone.
  late final _tabView = ProxiesTabView(key: _proxiesTabKey);
  bool _isTab = false;

  List<PopupMenuItem> _buildMenuItems(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return [
      if (_isTab)
        PopupMenuItem(
          glyph: AppGlyphs.locate,
          label: appLocalizations.scrollToSelected,
          onPressed: () => _proxiesTabKey.currentState?.scrollToGroupSelected(),
        ),
      PopupMenuItem(
        glyph: AppGlyphs.sliders,
        label: appLocalizations.settings,
        onPressed: () {
          showSheet<void>(
            context: context,
            builder: (_) => const ProxiesSetting(),
          );
        },
      ),
    ];
  }

  IconButtonData? _delayAction() {
    if (!_isTab) {
      return null;
    }
    final isDelayTesting = ref.watch(currentGroupDelayTestingProvider);
    return IconButtonData(
      glyph: AppGlyphs.bolt,
      onPressed: () {
        _proxiesTabKey.currentState?.delayTestCurrentGroup();
      },
      tooltip: context.appLocalizations.delayTest,
      isLoading: isDelayTesting,
    );
  }

  IconButtonData _modeAction() {
    final mode = ref.watch(
      patchClashConfigProvider.select((state) => state.mode),
    );
    final appLocalizations = context.appLocalizations;
    return IconButtonData(
      glyph: mode == Mode.global ? AppGlyphs.proxies : AppGlyphs.rules,
      tooltip:
          '${appLocalizations.outboundMode}: '
          '${mode == Mode.global ? appLocalizations.global : appLocalizations.rule}',
      onPressed: () => ref
          .read(setupActionProvider.notifier)
          .changeMode(mode == Mode.global ? Mode.rule : Mode.global),
    );
  }

  IconButtonData _delayAllAction() {
    final isTestingAll = ref.watch(
      delayTestingGroupsProvider.select((state) => state.isNotEmpty),
    );
    return IconButtonData(
      glyph: AppGlyphs.bolt,
      tooltip: context.appLocalizations.delayTestAll,
      isLoading: isTestingAll,
      onPressed: isTestingAll
          ? null
          : () => ref.read(proxiesActionProvider.notifier).delayTestAllGroups(),
    );
  }

  IconButtonData _foldAllAction() {
    final allUnfolded = ref.watch(
      proxiesListStateProvider.select(
        (state) =>
            state.groups.isNotEmpty &&
            state.groups.every(
              (group) => state.currentUnfoldSet.contains(group.name),
            ),
      ),
    );
    final appLocalizations = context.appLocalizations;
    return IconButtonData(
      glyph: allUnfolded ? AppGlyphs.foldAll : AppGlyphs.unfoldAll,
      tooltip: allUnfolded
          ? appLocalizations.foldAllGroups
          : appLocalizations.unfoldAllGroups,
      onPressed: () => ref
          .read(proxiesActionProvider.notifier)
          .setShownGroupsUnfolded(!allUnfolded),
    );
  }

  void _onSearch(String value) {
    ref.read(queryProvider(QueryTag.proxies).notifier).value = value;
  }

  Widget _pullToTest(Widget body) {
    final platform = widget.platform ?? SupportPlatform.currentPlatform;
    if (widget.picker || platform != SupportPlatform.Android) {
      return body;
    }
    final appLocalizations = context.appLocalizations;
    return PullAction(
      labels: (
        pull: appLocalizations.pullToTestDelay,
        release: appLocalizations.releaseToTestDelay,
        running: null,
        done: null,
      ),
      onPull: () async {
        await ref.read(proxiesActionProvider.notifier).delayTestAllGroups();
        return true;
      },
      child: body,
    );
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      proxiesStyleSettingProvider.select(
        (state) => state.type == ProxiesType.tab,
      ),
      (prev, next) {
        if (prev != next) {
          setState(() {
            _isTab = next;
          });
        }
      },
      fireImmediately: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = ref.watch(proxiesStyleSettingProvider);
    final isLoading = ref.watch(loadingProvider(LoadingTag.proxies));
    final isInit = ref.watch(initProvider);
    final isUnlisted =
        !isInit &&
        ref.watch(
          currentGroupsStateProvider.select((state) => state.value.isEmpty),
        );
    final picker = widget.picker;
    final delay = _delayAction();
    return Scaffold(
      isLoading: isLoading || !isInit,
      resizeToAvoidBottomInset: false,
      primaryAction: picker ? delay : null,
      searchActions: [?delay],
      iconActions: [
        if (!picker) _modeAction(),
        if (!picker) _delayAllAction(),
        if (!_isTab && !picker) _foldAllAction(),
      ],
      menuItems: picker ? const [] : _buildMenuItems(context),
      title: context.appLocalizations.proxies,
      searchState: AppBarSearchState(onSearch: _onSearch),
      body: _pullToTest(
        switch (style.type) {
          _ when isUnlisted => const SizedBox.shrink(),
          ProxiesType.tab => _tabView,
          ProxiesType.list => const ProxiesListView(),
        },
      ),
    );
  }
}
