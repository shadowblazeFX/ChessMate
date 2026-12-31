import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/account/account_repository.dart';
import 'package:lichess_mobile/src/model/analysis/analysis_controller.dart';
import 'package:lichess_mobile/src/model/auth/auth_controller.dart';
import 'package:lichess_mobile/src/model/board_editor/board_vision.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/common/id.dart';
import 'package:lichess_mobile/src/model/message/message_repository.dart';
import 'package:lichess_mobile/src/model/team/team_providers.dart';
import 'package:lichess_mobile/src/network/connectivity.dart';
import 'package:lichess_mobile/src/styles/lichess_icons.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/tab_navigation.dart';
import 'package:lichess_mobile/src/utils/l10n_context.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/view/account/account_menu.dart';
import 'package:lichess_mobile/src/view/account/profile_screen.dart';
import 'package:lichess_mobile/src/view/analysis/analysis_screen.dart';
import 'package:lichess_mobile/src/view/board_editor/board_editor_screen.dart';
import 'package:lichess_mobile/src/view/board_editor/board_from_image.dart';
import 'package:lichess_mobile/src/view/clock/clock_tool_screen.dart';
import 'package:lichess_mobile/src/view/drills/coach_mode_screen.dart';
import 'package:lichess_mobile/src/view/drills/drills_hub_screen.dart';
import 'package:lichess_mobile/src/view/drills/game_import_roadmap_screen.dart';
import 'package:lichess_mobile/src/view/drills/opening_roadmap_screen.dart';
import 'package:lichess_mobile/src/view/explorer/opening_explorer_screen.dart';
import 'package:lichess_mobile/src/view/message/contacts_screen.dart';
import 'package:lichess_mobile/src/view/more/all_in_one_tools_screen.dart';
import 'package:lichess_mobile/src/view/more/import_pgn_screen.dart';
import 'package:lichess_mobile/src/view/relation/friend_screen.dart';
import 'package:lichess_mobile/src/view/settings/review_analysis_settings_screen.dart';
import 'package:lichess_mobile/src/view/settings/settings_screen.dart';
import 'package:lichess_mobile/src/view/team/team_updates_screen.dart';
import 'package:lichess_mobile/src/view/user/player_screen.dart';
import 'package:lichess_mobile/src/view/watch/video_library_screen.dart';
import 'package:lichess_mobile/src/widgets/list.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:lichess_mobile/src/widgets/settings.dart';
import 'package:material_ui/material_ui.dart';

class MoreTabScreen extends ConsumerWidget {
  const MoreTabScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) {
          ref.read(currentBottomTabProvider.notifier).state = BottomTab.home;
        }
      },
      child: PlatformScaffold(
        appBar: PlatformAppBar(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: cs.primary,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(LichessIcons.chess_knight, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 9),
              const Text(
                'ChessMate Hub',
                style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.3),
              ),
            ],
          ),
          centerTitle: false,
          actions: const [AccountMenuButton()],
        ),
        body: const _Body(),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnline = ref.watch(isDeviceOnlineProvider);
    final authUser = ref.watch(authControllerProvider);
    final cs = Theme.of(context).colorScheme;
    final chevron = Theme.of(context).platform == TargetPlatform.iOS
        ? const CupertinoListTileChevron()
        : null;

    return ListTileTheme.merge(
      iconColor: cs.primary,
      child: ListView(
        controller: moreScrollController,
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          // 1. Coaching & Game Review
          ListSection(
            header: const SettingsSectionTitle('Coaching & Review'),
            hasLeading: true,
            children: [
              ListTile(
                leading: const Icon(Icons.auto_graph_rounded),
                trailing: chevron,
                title: const Text('Game Review'),
                subtitle: const Text('Review online or imported games with Stockfish'),
                onTap: () => Navigator.of(context).pushHidingTabBar(
                  GameImportRoadmapScreen.buildRoute(),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.record_voice_over_rounded),
                trailing: chevron,
                title: const Text('Coach Mode'),
                subtitle: const Text('4 instant voice coaches (3 Male / 1 Female)'),
                onTap: () => Navigator.of(context).pushHidingTabBar(
                  CoachModeScreen.buildRoute(),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.biotech_outlined),
                trailing: chevron,
                title: Text(context.l10n.analysis),
                subtitle: const Text('Interactive board & live engine lines'),
                onTap: () => Navigator.of(context).pushHidingTabBar(
                  AnalysisScreen.buildRoute(
                    const AnalysisOptions.standalone(variant: Variant.standard),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.upload_file_outlined),
                trailing: chevron,
                title: Text(context.l10n.importPgn),
                subtitle: const Text('Paste PGN or open a saved game file'),
                onTap: () => Navigator.of(context).push(ImportPgnScreen.buildRoute()),
              ),
            ],
          ),

          // 2. Openings & Training
          ListSection(
            header: const SettingsSectionTitle('Openings & Training'),
            hasLeading: true,
            children: [
              ListTile(
                leading: const Icon(Icons.route_outlined),
                trailing: chevron,
                title: const Text('Opening Tree & Chapters'),
                subtitle: const Text('GM drills → variations → complete chapter tree'),
                onTap: () => Navigator.of(context).pushHidingTabBar(
                  OpeningRoadmapScreen.buildRoute(),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.explore_outlined),
                trailing: chevron,
                title: const Text('Opening Database (Online)'),
                subtitle: const Text('Live master & player stats'),
                enabled: isOnline,
                onTap: () {
                  Navigator.of(context).pushHidingTabBar(
                    OpeningExplorerScreen.buildRoute(
                      const AnalysisOptions.pgn(
                        id: StringId('standalone_opening_explorer'),
                        orientation: Side.white,
                        pgn: '',
                        isComputerAnalysisAllowed: false,
                        variant: Variant.standard,
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.track_changes_outlined),
                trailing: chevron,
                title: const Text('Drills Hub'),
                subtitle: const Text('Openings, middlegame tactics & checkmates'),
                onTap: () => Navigator.of(context).pushHidingTabBar(
                  DrillsHubScreen.buildRoute(),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.video_library_outlined),
                trailing: chevron,
                title: const Text('Video Library'),
                subtitle: const Text('32+ structured in-app chess lessons'),
                onTap: () => Navigator.of(context).pushHidingTabBar(
                  VideoLibraryScreen.buildRoute(),
                ),
              ),
            ],
          ),

          // 3. Tools & Utilities
          ListSection(
            header: const SettingsSectionTitle('Tools & Utilities'),
            hasLeading: true,
            children: [
              ListTile(
                leading: const Icon(Icons.auto_awesome_outlined),
                trailing: chevron,
                title: const Text('All-in-One Studio'),
                subtitle: const Text('Quick launcher for notes, plans & study tools'),
                onTap: () => Navigator.of(context).pushHidingTabBar(
                  AllInOneStudioScreen.buildRoute(),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                trailing: chevron,
                title: Text(context.l10n.boardEditor),
                onTap: () => Navigator.of(context).pushHidingTabBar(
                  BoardEditorScreen.buildRoute((
                    initialVariant: Variant.standard,
                    initialFen: null,
                    initialOrientation: null,
                  )),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.document_scanner_outlined),
                trailing: chevron,
                title: const Text('Scan a board'),
                onTap: () async {
                  final readerSubscription = ref.listenManual(boardReaderProvider, (_, _) {});
                  try {
                    final board = await showBoardFromImageSheet(context, readerSubscription.read());
                    if (board == null || !context.mounted) return;
                    Navigator.of(context).pushHidingTabBar(
                      BoardEditorScreen.buildRoute((
                        initialVariant: Variant.standard,
                        initialFen: '${board.placement} w KQkq - 0 1',
                        initialOrientation: board.orientation,
                      )),
                    );
                  } finally {
                    readerSubscription.close();
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.alarm_outlined),
                trailing: chevron,
                title: Text(context.l10n.clock),
                onTap: () => Navigator.of(context).pushHidingTabBar(ClockToolScreen.buildRoute()),
              ),
            ],
          ),

          // 4. Community
          ListSection(
            header: SettingsSectionTitle(context.l10n.community),
            hasLeading: true,
            children: [
              ListTile(
                leading: const Icon(Icons.groups_3_outlined),
                title: Text(context.l10n.players),
                enabled: isOnline,
                trailing: chevron,
                onTap: () => Navigator.of(context).push(PlayerScreen.buildRoute()),
              ),
              if (authUser != null)
                ListTile(
                  leading: const Icon(Icons.people_outline),
                  title: Text(context.l10n.friends),
                  enabled: isOnline,
                  trailing: chevron,
                  onTap: () => Navigator.of(context).push(FriendScreen.buildRoute()),
                ),
            ],
          ),

          // 5. Account, Settings & About
          const _AccountSection(),
          ListSection(
            header: const SettingsSectionTitle('App'),
            hasLeading: true,
            children: [
              ListTile(
                leading: const Icon(Icons.tune_rounded),
                title: const Text('Review, Coach & Board Settings'),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(ReviewAnalysisSettingsScreen.buildRoute()),
              ),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('About ChessMate'),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(AboutScreen.buildRoute()),
              ),
            ],
          ),
          Padding(
            padding: Styles.bodySectionPadding,
            child: Text(
              'ChessMate v2.11.0 · Live online play powered by lichess.org',
              style: TextTheme.of(context).bodySmall?.copyWith(color: cs.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountSection extends ConsumerWidget {
  const _AccountSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnline = ref.watch(isDeviceOnlineProvider);
    final account = ref.watch(accountProvider);
    final authUser = ref.watch(authControllerProvider);
    final kidMode = account.value?.kid ?? false;
    final unreadMessages = ref.watch(unreadMessagesProvider).value?.unread ?? 0;
    final unreadTeamUpdates = ref.watch(unreadTeamUpdatesCountProvider).value ?? 0;
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final chevron = isIOS ? const CupertinoListTileChevron() : null;

    final user = authUser?.user;

    return ListSection(
      header: SettingsSectionTitle(user?.name ?? 'Account & Settings'),
      hasLeading: true,
      children: [
        if (user != null) ...[
          ListTile(
            leading: const Icon(Icons.person_outlined),
            title: Text(context.l10n.profile),
            trailing: chevron,
            enabled: isOnline,
            onTap: () => Navigator.of(context).push(ProfileScreen.buildRoute()),
          ),
          if (!kidMode) ...[
            ListTile(
              leading: Badge.count(
                isLabelVisible: unreadMessages > 0,
                count: unreadMessages,
                child: const Icon(Icons.mail_outline),
              ),
              title: Text(context.l10n.inbox),
              trailing: chevron,
              enabled: isOnline,
              onTap: () => Navigator.of(context).push(ContactsScreen.buildRoute()),
            ),
            ListTile(
              leading: Badge.count(
                isLabelVisible: unreadTeamUpdates > 0,
                count: unreadTeamUpdates,
                child: const Icon(Icons.groups_outlined),
              ),
              title: Text(context.l10n.teamTeamUpdates),
              trailing: chevron,
              enabled: isOnline,
              onTap: () => Navigator.of(context).push(TeamUpdatesScreen.buildRoute()),
            ),
          ],
        ],
        ListTile(
          leading: const Icon(Icons.settings_outlined),
          title: Text(context.l10n.settingsSettings),
          trailing: chevron,
          onTap: () => Navigator.of(context).push(SettingsScreen.buildRoute()),
        ),
      ],
    );
  }
}
