import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/settings/board_preferences.dart';
import 'package:lichess_mobile/src/view/settings/board_choice_screen.dart';
import 'package:lichess_mobile/src/view/settings/piece_set_screen.dart';
import 'package:lichess_mobile/src/view/settings/theme_settings_screen.dart';
import 'package:material_ui/material_ui.dart';

const List<BoardTheme> kQuickBoardThemes = [
  BoardTheme.green,
  BoardTheme.brown,
  BoardTheme.blue,
  BoardTheme.grey,
  BoardTheme.olive,
  BoardTheme.purple,
  BoardTheme.wood,
  BoardTheme.maple,
  BoardTheme.blueMarble,
  BoardTheme.leather,
  BoardTheme.canvas,
  BoardTheme.ic,
];

Future<void> showBoardStyleQuickSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => const _BoardStyleQuickSheetBody(),
  );
}

class _BoardStyleQuickSheetBody extends ConsumerWidget {
  const _BoardStyleQuickSheetBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(boardPreferencesProvider);
    final activeTheme = prefs.boardTheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Board Color & Piece Style',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final t in kQuickBoardThemes)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () async {
                      await ref.read(boardPreferencesProvider.notifier).setBoardTheme(t);
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: activeTheme == t
                                  ? const Color(0xFF81B64C)
                                  : Colors.grey.withValues(alpha: 0.35),
                              width: activeTheme == t ? 2.8 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Expanded(child: Container(color: t.colors.lightSquare)),
                                    Expanded(child: Container(color: t.colors.darkSquare)),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Row(
                                  children: [
                                    Expanded(child: Container(color: t.colors.darkSquare)),
                                    Expanded(child: Container(color: t.colors.lightSquare)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          t.label,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: activeTheme == t ? FontWeight.w800 : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.grid_view_rounded),
              title: const Text('All 26 Board Colors & Themes'),
              trailing: Text(
                activeTheme.label,
                style: const TextStyle(fontSize: 12.5, color: Colors.grey),
              ),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(BoardChoiceScreen.buildRoute());
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.extension_outlined),
              title: const Text('Piece Set Style'),
              trailing: Text(
                prefs.pieceSet.label,
                style: const TextStyle(fontSize: 12.5, color: Colors.grey),
              ),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(PieceSetScreen.buildRoute());
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.dark_mode_outlined),
              title: const Text('Dim board in dark mode'),
              value: prefs.dimInDarkMode,
              onChanged: (_) {
                ref.read(boardPreferencesProvider.notifier).toggleDimInDarkMode();
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.palette_outlined),
              title: const Text('Full Theme, Brightness & Contrast'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(ThemeSettingsScreen.buildRoute());
              },
            ),
          ],
        ),
      ),
    );
  }
}
