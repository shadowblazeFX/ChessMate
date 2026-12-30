import 'package:app_settings/app_settings.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/experimental/mutation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/l10n/l10n.dart';
import 'package:lichess_mobile/src/db/database.dart';
import 'package:lichess_mobile/src/model/account/account_repository.dart';
import 'package:lichess_mobile/src/model/auth/auth_controller.dart';
import 'package:lichess_mobile/src/model/common/preloaded_data.dart';
import 'package:lichess_mobile/src/model/settings/board_preferences.dart';
import 'package:lichess_mobile/src/model/settings/general_preferences.dart';
import 'package:lichess_mobile/src/model/user/user.dart';
import 'package:lichess_mobile/src/network/connectivity.dart';
import 'package:lichess_mobile/src/styles/lichess_icons.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/utils/l10n.dart';
import 'package:lichess_mobile/src/utils/l10n_context.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/view/drills/game_import_roadmap_screen.dart';
import 'package:lichess_mobile/src/view/home/home_tab_screen.dart';
import 'package:lichess_mobile/src/view/more/all_in_one_tools_screen.dart';
import 'package:lichess_mobile/src/view/more/import_pgn_screen.dart';
import 'package:lichess_mobile/src/view/settings/account_preferences_screen.dart';
import 'package:lichess_mobile/src/view/settings/app_log_settings_screen.dart';
import 'package:lichess_mobile/src/view/settings/board_choice_screen.dart';
import 'package:lichess_mobile/src/view/settings/board_settings_screen.dart';
import 'package:lichess_mobile/src/view/settings/broadcast_settings_screen.dart';
import 'package:lichess_mobile/src/view/settings/engine_settings_screen.dart';
import 'package:lichess_mobile/src/view/settings/http_log_screen.dart';
import 'package:lichess_mobile/src/view/settings/piece_set_screen.dart';
import 'package:lichess_mobile/src/view/settings/review_analysis_settings_screen.dart';
import 'package:lichess_mobile/src/view/settings/sound_settings_screen.dart';
import 'package:lichess_mobile/src/view/settings/theme_settings_screen.dart';
import 'package:lichess_mobile/src/widgets/adaptive_action_sheet.dart';
import 'package:lichess_mobile/src/widgets/adaptive_choice_picker.dart';
import 'package:lichess_mobile/src/widgets/feedback.dart';
import 'package:lichess_mobile/src/widgets/list.dart';
import 'package:lichess_mobile/src/widgets/misc.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:lichess_mobile/src/widgets/settings.dart';
import 'package:lichess_mobile/src/widgets/user.dart';
import 'package:material_symbols_icons/material_symbols_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static Route<dynamic> buildRoute() {
    return buildScreenRoute(screen: const SettingsScreen());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnline = ref.watch(isDeviceOnlineProvider);
    final generalPrefs = ref.watch(generalPreferencesProvider);
    final boardPrefs = ref.watch(boardPreferencesProvider);
    final packageInfo = ref.read(preloadedDataProvider).requireValue.packageInfo;
    final authUser = ref.watch(authControllerProvider);
    final account = ref.watch(accountProvider);
    final signOutState = ref.watch(signOutMutation);
    final dbSize = ref.watch(getDbSizeInBytesProvider);
    final chevron = Theme.of(context).platform == TargetPlatform.iOS
        ? const CupertinoListTileChevron()
        : null;

    return PlatformScaffold(
      appBar: PlatformAppBar(title: Text(context.l10n.settingsSettings), largeTitle: true),
      body: ListView(
        children: [
          // 1. Game Review, Engine & Coach
          ListSection(
            header: const Text('Game Review & Coach'),
            hasLeading: true,
            children: [
              ListTile(
                leading: const Icon(Icons.tune_rounded, color: Color(0xFF81B64C)),
                title: const Text('Review, Analysis & Coach Settings'),
                subtitle: const Text('Stockfish depth, MultiPV, strict Chess.com rules, arrows & display'),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(ReviewAnalysisSettingsScreen.buildRoute()),
              ),
              ListTile(
                leading: const Icon(Icons.memory_outlined),
                title: const Text('Stockfish NNUE Engine'),
                subtitle: const Text('Download or manage full neural network weights'),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(EngineSettingsScreen.buildRoute()),
              ),
              ListTile(
                leading: const Icon(Icons.record_voice_over_outlined),
                title: const Text('Voice Coach Studio'),
                subtitle: const Text('4 instant voice coaches (3M / 1F), speed, pitch & style'),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(VoiceCoachSettingsScreen.buildRoute()),
              ),
            ],
          ),

          // 2. Board & Appearance (clear direct Board Color + Piece Set!)
          ListSection(
            header: const Text('Board & Appearance'),
            hasLeading: true,
            children: [
              ListTile(
                leading: _MiniBoardSwatch(theme: boardPrefs.boardTheme),
                title: const Text('Board Color & Theme'),
                subtitle: Text('Current: ${boardPrefs.boardTheme.label} (26 styles)'),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(BoardChoiceScreen.buildRoute()),
              ),
              SettingsListTile(
                icon: const Icon(LichessIcons.chess_pawn),
                settingsLabel: Text(context.l10n.pieceSet),
                settingsValue: boardPrefs.pieceSet.label,
                onTap: () => Navigator.of(context).push(PieceSetScreen.buildRoute()),
              ),
              ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: Text(context.l10n.mobileTheme),
                subtitle: const Text('App background, brightness, contrast & shape colors'),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(ThemeSettingsScreen.buildRoute()),
              ),
              ListTile(
                leading: const Icon(Symbols.chess_pawn),
                title: Text(context.l10n.mobileBoardSettings, overflow: TextOverflow.ellipsis),
                subtitle: const Text('Coordinates, animations, castling & piece drag behavior'),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(BoardSettingsScreen.buildRoute()),
              ),
            ],
          ),

          // 3. Games & Imports
          ListSection(
            header: const Text('Games & Training'),
            hasLeading: true,
            children: [
              ListTile(
                leading: const Icon(Icons.upload_file_outlined),
                title: const Text('Import & Review PGN'),
                subtitle: const Text('Paste text or open a .pgn file (multi-game supported)'),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(ImportPgnScreen.buildRoute()),
              ),
              ListTile(
                leading: const Icon(Icons.cloud_download_outlined),
                title: const Text('Online Matches & Review'),
                subtitle: const Text('Import & review online or Chess.com games'),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(GameImportRoadmapScreen.buildRoute()),
              ),
              ListTile(
                leading: const Icon(Icons.auto_awesome_outlined),
                title: const Text('ChessMate Studio'),
                subtitle: const Text('Coach, Openings, Drills, Videos & Notebook'),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(AllInOneStudioScreen.buildRoute()),
              ),
            ],
          ),

          // 4. Audio & Feedback
          ListSection(
            header: const Text('Audio & Feedback'),
            hasLeading: true,
            children: [
              SettingsListTile(
                icon: const Icon(Icons.music_note_outlined),
                settingsLabel: Text(context.l10n.sound),
                settingsValue:
                    '${soundThemeL10n(context, generalPrefs.soundTheme)} (${volumeLabel(generalPrefs.masterVolume)})',
                onTap: () => Navigator.of(context).push(SoundSettingsScreen.buildRoute()),
              ),
            ],
          ),

          // 5. Account & App Preferences
          ListSection(
            header: const Text('General & Account'),
            hasLeading: true,
            children: [
              if (authUser != null)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  leading: switch (account) {
                    AsyncData(:final User value) => AccountAvatar(
                      initials: value.initials,
                      flair: value.flair,
                    ),
                    _ => const Icon(Icons.manage_accounts_outlined),
                  },
                  trailing: chevron,
                  title: Text(context.l10n.mobileAccountPreferences),
                  enabled: isOnline,
                  onTap: () => Navigator.of(context).push(AccountPreferencesScreen.buildRoute()),
                ),
              ListTile(
                leading: const Icon(Icons.app_registration),
                title: Text(context.l10n.mobileSettingsHomeWidgets),
                trailing: chevron,
                onTap: () {
                  Navigator.of(context, rootNavigator: true)
                      .push(HomeTabScreen.buildRoute(editModeEnabled: true));
                },
              ),
              ListTile(
                leading: const Icon(LichessIcons.radio_tower_lichess),
                title: Text(context.l10n.broadcastBroadcasts, overflow: TextOverflow.ellipsis),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(BroadcastSettingsScreen.buildRoute()),
              ),
              SettingsListTile(
                icon: const Icon(Icons.language_outlined),
                settingsLabel: Text(context.l10n.language),
                settingsValue: localeToLocalizedName(
                  generalPrefs.locale ?? Localizations.localeOf(context),
                ),
                onTap: () {
                  if (Theme.of(context).platform == TargetPlatform.android) {
                    showChoicePicker<Locale>(
                      context,
                      choices: localesSortedByLocalizedName(AppLocalizations.supportedLocales),
                      selectedItem: generalPrefs.locale ?? Localizations.localeOf(context),
                      labelBuilder: (t) => Text(localeToLocalizedName(t)),
                      onSelectedItemChanged: (Locale? locale) =>
                          ref.read(generalPreferencesProvider.notifier).setLocale(locale),
                    );
                  } else {
                    AppSettings.openAppSettings(type: AppSettingsType.appLocale);
                  }
                },
              ),
            ],
          ),

          // 6. Network & Diagnostics
          ListSection(
            header: const Text('Network & Storage'),
            hasLeading: true,
            footer: Padding(
              padding: const EdgeInsets.only(left: 16.0, right: 16.0, top: 8.0),
              child: SizedBox(
                width: double.infinity,
                child: Text(
                  context.l10n.preferencesFrequentDisconnectsAdvice,
                  style: TextTheme.of(context).bodySmall,
                ),
              ),
            ),
            children: [
              SettingsListTile(
                icon: const Icon(Icons.lan_outlined),
                settingsLabel: Text(context.l10n.preferencesNetwork),
                settingsValue: switch (generalPrefs.socketRouting) {
                  SocketRouting.direct => context.l10n.preferencesUseDirectRouting,
                  SocketRouting.cdn => context.l10n.preferencesUseCdnRouting,
                },
                onTap: () {
                  showChoicePicker<SocketRouting>(
                    context,
                    title: Text(context.l10n.preferencesNetwork),
                    choices: SocketRouting.values,
                    selectedItem: generalPrefs.socketRouting,
                    labelBuilder: (routing) => Text(switch (routing) {
                      SocketRouting.direct => context.l10n.preferencesUseDirectRouting,
                      SocketRouting.cdn => context.l10n.preferencesUseCdnRouting,
                    }),
                    onSelectedItemChanged: (routing) =>
                        ref.read(generalPreferencesProvider.notifier).setSocketRouting(routing),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.storage_outlined),
                title: Text(context.l10n.mobileLocalDatabaseSize),
                trailing: dbSize.hasValue ? Text(_getSizeString(dbSize.value)) : null,
              ),
              ListTile(
                leading: const Icon(Icons.http),
                title: Text(context.l10n.mobileHttpLogs),
                onTap: () => Navigator.push(context, HttpLogScreen.buildRoute()),
                trailing: chevron,
              ),
              ListTile(
                leading: const Icon(Icons.bug_report),
                title: Text(context.l10n.mobileAppLogs),
                trailing: chevron,
                onTap: () => Navigator.of(context).push(AppLogSettingsScreen.buildRoute()),
              ),
              ListTile(
                leading: const Icon(Icons.star_outline),
                title: Text(context.l10n.mobileRateThisApp),
                onTap: () async {
                  final isAndroid = Theme.of(context).platform == TargetPlatform.android;
                  final launched = await launchUrl(
                    isAndroid
                        ? Uri.parse('market://details?id=org.lichess.mobileV2')
                        : Uri.parse('https://apps.apple.com/us/app/lichess/id1662361230'),
                    mode: LaunchMode.externalApplication,
                  );
                  if (!launched && isAndroid) {
                    launchUrl(
                      Uri.parse(
                        'https://play.google.com/store/apps/details?id=org.lichess.mobileV2',
                      ),
                      mode: LaunchMode.externalApplication,
                    );
                  }
                },
                trailing: const OpenInNewIcon(),
              ),
            ],
          ),

          if (authUser != null)
            ListSection(
              hasLeading: true,
              children: [
                switch (signOutState) {
                  MutationPending() => const ListTile(
                    leading: Icon(Icons.logout_outlined),
                    enabled: false,
                    title: Center(child: ButtonLoadingIndicator()),
                  ),
                  _ => ListTile(
                    leading: const Icon(Icons.logout_outlined),
                    title: Text(context.l10n.logOut),
                    enabled: isOnline,
                    onTap: () => _showSignOutConfirmDialog(context, ref),
                  ),
                },
              ],
            ),

          Padding(
            padding: Styles.bodySectionPadding,
            child: Text('ChessMate v2.7.0 · Engine ${packageInfo.version}', style: TextTheme.of(context).bodySmall),
          ),
        ],
      ),
    );
  }

  Future<void> _showSignOutConfirmDialog(BuildContext context, WidgetRef ref) {
    if (Theme.of(context).platform == TargetPlatform.iOS) {
      return showCupertinoActionSheet(
        context: context,
        actions: [
          BottomSheetAction(
            makeLabel: (context) => Text(context.l10n.logOut),
            isDestructiveAction: true,
            onPressed: () async {
              await signOutMutation.run(ref, (tsx) async {
                await tsx.get(authControllerProvider.notifier).signOut();
              });
            },
          ),
        ],
      );
    }
    return showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(context.l10n.logOut),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.l10n.cancel),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await signOutMutation.run(ref, (tsx) async {
                  await tsx.get(authControllerProvider.notifier).signOut();
                });
              },
              child: Text(context.l10n.mobileOkButton),
            ),
          ],
        );
      },
    );
  }

  String _getSizeString(int? bytes) => '${_bytesToMB(bytes ?? 0).toStringAsFixed(2)}MB';
  double _bytesToMB(int bytes) => bytes * 0.000001;
}

class _MiniBoardSwatch extends StatelessWidget {
  const _MiniBoardSwatch({required this.theme});
  final BoardTheme theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: Container(color: theme.colors.lightSquare)),
                Expanded(child: Container(color: theme.colors.darkSquare)),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Expanded(child: Container(color: theme.colors.darkSquare)),
                Expanded(child: Container(color: theme.colors.lightSquare)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
