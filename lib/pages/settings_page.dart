import 'package:feedback/feedback.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_donation_buttons/donationButtons/ko-fiButton.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:provider/provider.dart';
import 'package:quran_fi/helper_functions.dart';
import 'package:quran_fi/models/recitator.dart';
import 'package:quran_fi/page_manager.dart';
import 'package:quran_fi/services/service_locator.dart';
import 'package:quran_fi/services/shared_prefs.dart';
import 'package:quran_fi/themes/theme_provider.dart';
import 'package:share_plus/share_plus.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final pageManager = getIt<PageManager>();
  late final List<Recitator> recitations;
  Recitator? defaultRecitator;
  int defaultRecitatorId = 7;

  @override
  void initState() {
    super.initState();
    recitations = pageManager.recitators;
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final savedId = await SharedPrefs.getDefaultRecitator();
    if (!mounted) return;
    final selected = recitations.where((r) => r.id == (savedId ?? defaultRecitatorId));
    setState(() {
      if (selected.isNotEmpty) {
        defaultRecitator = selected.first;
        defaultRecitatorId = selected.first.id;
      } else if (recitations.isNotEmpty) {
        defaultRecitator = recitations.first;
        defaultRecitatorId = recitations.first.id;
      }
    });
  }

  Future<void> changeReciter(Recitator? newRecitator) async {
    if (newRecitator == null) return;
    setState(() {
      defaultRecitator = newRecitator;
      defaultRecitatorId = newRecitator.id;
    });
    await SharedPrefs.setDefaultRecitator(newRecitator.id);
    await pageManager.setDefaultRecitator(newRecitator.id);
    if (mounted) Navigator.pop(context);
  }

  void openRecitatorsSetting() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Choose a reciter', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: recitations.length,
                  itemBuilder: (_, index) {
                    final reciter = recitations[index];
                    return RadioListTile<int>(
                      value: reciter.id,
                      groupValue: defaultRecitatorId,
                      title: Text(reciter.name),
                      activeColor: Theme.of(context).colorScheme.primary,
                      onChanged: (_) => changeReciter(reciter),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _goToPlayStore() async {
    final review = InAppReview.instance;
    if (await review.isAvailable()) await review.openStoreListing();
  }

  Future<void> _shareHandler() async {
    final result = await Share.share(
      'Discover SAKINA — a calm space to listen to the Holy Quran.',
    );
    if (result.status == ShareResultStatus.success && mounted) {
      showSnackBar(context, 'Thank you for sharing SAKINA');
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF174F42), Color(0xFF34765E)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: const Icon(Icons.spa_rounded, color: Color(0xFFE5D2A7), size: 29),
                ),
                const SizedBox(width: 15),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Make SAKINA yours', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700)),
                      SizedBox(height: 5),
                      Text('A quieter, more personal listening experience.', style: TextStyle(color: Colors.white70, height: 1.4, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _sectionTitle(context, 'PREFERENCES'),
          _settingsCard(context, [
            _settingRow(
              context,
              icon: Icons.dark_mode_outlined,
              title: 'Dark appearance',
              subtitle: 'Use a softer theme in low light',
              trailing: CupertinoSwitch(
                value: themeProvider.isDarkMode,
                onChanged: (_) => themeProvider.toggleTheme(),
              ),
            ),
            _settingDivider(context),
            _settingRow(
              context,
              icon: Icons.mic_none_rounded,
              title: 'Default reciter',
              subtitle: defaultRecitator?.name ?? 'Loading reciters…',
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: openRecitatorsSetting,
            ),
          ]),
          const SizedBox(height: 23),
          _sectionTitle(context, 'SUPPORT SAKINA'),
          _settingsCard(context, [
            _settingRow(
              context,
              icon: Icons.star_outline_rounded,
              title: 'Rate the app',
              subtitle: 'Share your feedback with us',
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _goToPlayStore,
            ),
            _settingDivider(context),
            _settingRow(
              context,
              icon: Icons.share_outlined,
              title: 'Share SAKINA',
              subtitle: 'Invite someone to listen',
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _shareHandler,
            ),
            _settingDivider(context),
            _settingRow(
              context,
              icon: Icons.bug_report_outlined,
              title: 'Report a problem',
              subtitle: 'Help us improve your experience',
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => BetterFeedback.of(context).show(submitFeedback),
            ),
          ]),
          const SizedBox(height: 24),
          Center(
            child: Column(
              children: [
                const Text('SAKINA', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 3, fontSize: 12)),
                const SizedBox(height: 5),
                Text('FIND YOUR PEACE  ·  VERSION 1.0', style: TextStyle(color: colors.onSurface.withValues(alpha: .45), fontSize: 9, letterSpacing: 1.1)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: KofiButton(
              kofiName: 'alaksoftware',
              kofiColor: KofiColor.Red,
              onDonation: () {},
            ),
          ),
        ],
      ),
    );
  }
}

Widget _sectionTitle(BuildContext context, String title) => Padding(
  padding: const EdgeInsets.only(left: 5, bottom: 10),
  child: Text(
    title,
    style: TextStyle(
      color: Theme.of(context).colorScheme.primary,
      fontSize: 10,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.7,
    ),
  ),
);

Widget _settingsCard(BuildContext context, List<Widget> children) => Container(
  decoration: BoxDecoration(
    color: Theme.of(context).cardTheme.color,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .35)),
  ),
  child: Column(children: children),
);

Widget _settingDivider(BuildContext context) => Divider(
  height: 1,
  indent: 62,
  endIndent: 16,
  color: Theme.of(context).dividerColor.withValues(alpha: .3),
);

Widget _settingRow(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String subtitle,
  required Widget trailing,
  VoidCallback? onTap,
}) => InkWell(
  onTap: onTap,
  borderRadius: BorderRadius.circular(18),
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.secondary,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 4),
              Text(subtitle, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        trailing,
      ],
    ),
  ),
);
