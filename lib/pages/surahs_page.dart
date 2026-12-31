import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:quran_fi/components/modal_sheet_player.dart';
import 'package:quran_fi/components/recently_played_card.dart';
import 'package:quran_fi/components/surah_icon.dart';
import 'package:quran_fi/components/surah_tile.dart';
import 'package:quran_fi/helper_functions.dart';
import 'package:quran_fi/models/surah.dart';
import 'package:quran_fi/page_manager.dart';
import 'package:quran_fi/pages/surah_page.dart';
import 'package:quran_fi/services/service_locator.dart';

class SurahsPage extends StatefulWidget {
  const SurahsPage({
    super.key,
    required this.surahIconKey,
    required this.surahs,
    required this.isFavoritesPage,
    required this.isListView,
  });

  final GlobalKey surahIconKey;
  final List<Surah> surahs;
  final bool isFavoritesPage;
  final bool isListView;

  @override
  State<SurahsPage> createState() => _SurahsPageState();
}

class _SurahsPageState extends State<SurahsPage> {
  final pageManager = getIt<PageManager>();

  // go to surah with index surahIndex
  void goToSurah(Surah surah) async {
    // update current surah index
    final pageManager = getIt<PageManager>();
    pageManager.playSurah(surah);

    // navigate to surah page
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const SurahPage(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            SlideTransition(
                position: animation.drive(
                    Tween(begin: const Offset(0, 1), end: Offset.zero)
                        .chain(CurveTween(curve: Curves.ease))),
                child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (!widget.isFavoritesPage)
          CustomScrollView(
            slivers: [
              // Recently Played
              recentlyPlayedBlock(),

              const SliverToBoxAdapter(
                child: SizedBox(
                  height: 25,
                ),
              ),

              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(
                    "Explore the Quran",
                    style: GoogleFonts.dmSerifDisplay(
                      fontSize: 25,
                      color: Theme.of(context).colorScheme.inversePrimary,
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 10)),
              // All Surahs
              widget.isListView ? allSurahsList() : allSurahsGrid(),
              const SliverToBoxAdapter(
                child: SizedBox(
                  height: 100,
                ),
              )
            ],
          )
        else
          widget.surahs.isEmpty
              ? const Center(
                  child: Text(
                  "No favorites yet\n\nMark Surahs as favorite to find them here",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20),
                ))
              : CustomScrollView(slivers: [
                  widget.isListView ? allSurahsList() : allSurahsGrid(),
                  const SliverToBoxAdapter(
                    child: SizedBox(
                      height: 100,
                    ),
                  )
                ]),

        // little AudioPlayer
        ValueListenableBuilder(
          valueListenable: pageManager.currentSongTitleNotifier,
          builder: (_, surah, __) {
            if (surah == "") {
              return const SizedBox(
                width: 0,
                height: 0,
              );
            } else {
              return const Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(18.0, 0, 18, 5),
                    child: LittleAudioPlayer(),
                  ));
            }
          },
        ),
      ],
    );
  }

  // Widget for GridView of all Surahs
  Widget allSurahsGrid() => SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: MediaQuery.sizeOf(context).width >= 1100
              ? 6
              : MediaQuery.sizeOf(context).width >= 700
                  ? 4
                  : 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 6,
          childAspectRatio: .92,
        ),

        //crossAxisCount: 3,
        itemCount: widget.surahs.length,
        itemBuilder: (context, index) {
          // get individual surah
          final Surah surah = widget.surahs[index];
          // return list tile UI
          return ValueListenableBuilder(
              valueListenable: pageManager.choosedSurahs,
              builder: (_, choosedSurahs, __) => ValueListenableBuilder(
                  valueListenable: pageManager.isChooseMode,
                  builder: (_, isChooseMode, __) {
                    bool isChosen = choosedSurahs.contains(surah);
                    return GestureDetector(
                      onLongPress: () {
                        pageManager.switchChooseMode();
                        pageManager.chooseSurah(surah);
                      },
                      // if page is in choose mode the user should trigger the method to choose surahs, else he should go to the surah page
                      onTap: () => isChooseMode
                          ? pageManager.chooseSurah(surah)
                          : goToSurah(surah),
                      child: SurahIcon(
                        key: index == 4 ? widget.surahIconKey : null,
                        surah: surah,
                        isChooseMode: isChooseMode,
                        isChosen: isChosen,
                      ),
                    );
                  }));
        },
      );

// Widget for List View of all Surahs
  Widget allSurahsList() => SliverList.builder(
        //shrinkWrap: true,
        itemCount: widget.surahs.length,
        itemBuilder: (context, index) {
          // get individual surah
          final Surah surah = widget.surahs[index];
          // return list tile UI
          return GestureDetector(
            onLongPress: () {
              pageManager.switchChooseMode();
              pageManager.chooseSurah(surah);
            },
            child: ValueListenableBuilder(
                valueListenable: pageManager.isChooseMode,
                builder: (_, isChooseMode, __) {
                  return ValueListenableBuilder(
                      valueListenable: pageManager.choosedSurahs,
                      builder: (_, chosenSurahs, __) {
                        final isChosen = chosenSurahs.contains(surah);
                        return SurahTile(
                          surah: surah,
                          onSlide: (context) =>
                              addSurahToPlaylist(context, surah),
                          onTap: () => isChooseMode
                              ? pageManager.chooseSurah(surah)
                              : goToSurah(surah),
                          isChosen: isChosen,
                        );
                      });
                }),
          );
        },
      );

  // Recently played surahs, kept in sync with the playback history notifier.
  Widget recentlyPlayedList() => ValueListenableBuilder<List<Surah>>(
        valueListenable: pageManager.recentlyPlayedNotifier,
        builder: (context, recentlyPlayed, _) {
          if (recentlyPlayed.isEmpty) {
            return Center(
              child: Text(
                'Your recently played surahs will appear here.',
                style: TextStyle(color: Theme.of(context).hintColor),
              ),
            );
          }
          return ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: recentlyPlayed.length,
            itemBuilder: (context, index) {
              final surah = recentlyPlayed[index];
              return GestureDetector(
                onTap: () => goToSurah(surah),
                child: RecentlyPlayedCard(surah: surah),
              );
            },
          );
        },
      );

  // Branded welcome area for the SAKINA home screen.
  Widget recentlyPlayedBlock() => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF174F42), Color(0xFF286B56), Color(0xFF3B8068)],
                  ),
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF174F42).withValues(alpha: 0.16),
                      blurRadius: 22,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -8,
                      top: -18,
                      child: Icon(Icons.spa_rounded, size: 112, color: Colors.white.withValues(alpha: 0.08)),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.auto_awesome_rounded, size: 15, color: const Color(0xFFE2C995)),
                            const SizedBox(width: 7),
                            Text(
                              "YOUR MOMENT OF PEACE",
                              style: GoogleFonts.manrope(
                                color: const Color(0xFFE2C995),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.7,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          "Find your peace.",
                          style: GoogleFonts.dmSerifDisplay(
                            color: Colors.white,
                            fontSize: 29,
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          "Listen, reflect, and reconnect through the Quran.",
                          style: GoogleFonts.manrope(
                            color: Colors.white.withValues(alpha: 0.82),
                            fontSize: 12,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 17),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                          ),
                          child: Text(
                            "بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ",
                            textDirection: TextDirection.rtl,
                            style: GoogleFonts.amiri(color: Colors.white, fontSize: 17),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 25),
              Text(
                "Continue listening",
                style: GoogleFonts.dmSerifDisplay(fontSize: 22, color: Theme.of(context).colorScheme.inversePrimary),
              ),
              const SizedBox(height: 10),
              SizedBox(height: 120, child: recentlyPlayedList()),
              const SizedBox(height: 17),
              Text(
                "Explore the Quran",
                style: GoogleFonts.dmSerifDisplay(fontSize: 23, color: Theme.of(context).colorScheme.inversePrimary),
              ),
            ],
          ),
        ),
      );
}
