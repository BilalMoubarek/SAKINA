import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

const forest = Color(0xFF17483B);
const leaf = Color(0xFF2E6B55);
const gold = Color(0xFFC8A66A);
const paper = Color(0xFFF7F6F0);
const api = 'https://api.quran.com/api/v4';
const supabaseUrl = 'https://fmzqtxtkptylgrtbhtrb.supabase.co';
const supabasePublicKey = 'sb_publishable_tTc3xbYFoby-DzkanhQK_Q_q5FELXmP';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SakinaApp());
}

class SakinaApp extends StatefulWidget {
  const SakinaApp({super.key});
  @override
  State<SakinaApp> createState() => _SakinaAppState();
}

class _SakinaAppState extends State<SakinaApp> {
  bool dark = false;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'SAKINA',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: leaf, brightness: dark ? Brightness.dark : Brightness.light),
      scaffoldBackgroundColor: dark ? const Color(0xFF111C18) : paper,
      appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, elevation: 0),
    ),
    home: HomePage(dark: dark, onDark: (v) => setState(() => dark = v)),
  );
}

class Surah {
  final int id, verses;
  final String name, arabic, place;
  const Surah(this.id, this.name, this.arabic, this.verses, this.place);
  factory Surah.fromJson(Map<String, dynamic> j) => Surah(
    j['id'] as int, j['name_simple'] as String? ?? '', j['name_arabic'] as String? ?? '',
    j['verses_count'] as int? ?? 0, j['revelation_place'] as String? ?? 'makkah');
}

class HomePage extends StatefulWidget {
  final bool dark;
  final ValueChanged<bool> onDark;
  const HomePage({super.key, required this.dark, required this.onDark});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final audio = AudioPlayer();
  final search = TextEditingController();
  final List<(int,String)> reciters = [(7,'مشاري العفاسي'),(3,'عبدالرحمن السديس'),(6,'محمود خليل الحصري'),(4,'أبو بكر الشاطري'),(92,'ياسر الدوسري'),(2,'عبدالباسط عبدالصمد'),(9,'محمد صديق المنشاوي')];
  List<Surah> surahs = [];
  Set<int> saved = {};
  int tab = 0, reciterId = 7;
  String reciter = 'مشاري العفاسي', query = '';
  Surah? current;
  bool loading = true, playing = false, recitersLoading = false;
  Duration position = Duration.zero, duration = Duration.zero;
  String? error;
  int? lastId;
  Map<String, dynamic>? prayerTimes;
  bool prayerLoading = true, adhkarLoading = true;
  List<Map<String,dynamic>> adhkar = [];
  String tagline = 'رفيقك مع القرآن', welcomeMessage = 'اجعل للقرآن نصيباً من يومك';
  String prayerCity = 'Casablanca', prayerCountry = 'Morocco';
  final Map<int,int> dhikrRemaining = {};

  @override
  void initState() {
    super.initState();
    load();
    loadReciters();
    loadPrayerTimes();
    loadAdhkar();
    loadPublicSettings();
    audio.playerStateStream.listen((s) { if (mounted) setState(() => playing = s.playing); });
    audio.positionStream.listen((v) { if (mounted) setState(() => position = v); });
    audio.durationStream.listen((v) { if (mounted) setState(() => duration = v ?? Duration.zero); });
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      saved = (prefs.getStringList('sakina_saved') ?? []).map(int.parse).toSet();
      lastId = prefs.getInt('sakina_last');
      final cached = prefs.getString('sakina_chapters_cache');
      if (cached != null) {
        final rows = jsonDecode(cached) as List;
        if (mounted) setState(() { surahs = rows.map((e) => Surah.fromJson(e as Map<String,dynamic>)).toList(); loading = false; });
      }
      final r = await http.get(Uri.parse('$api/chapters'), headers: {'Accept':'application/json'}).timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      final data = jsonDecode(r.body) as Map<String,dynamic>;
      final rows = (data['chapters'] as List).cast<Map<String,dynamic>>();
      await prefs.setString('sakina_chapters_cache', jsonEncode(rows));
      if (!mounted) return;
      setState(() { surahs = rows.map((e) => Surah.fromJson(e)).toList(); loading = false; error = null; });
    } catch (_) {
      if (mounted) setState(() { loading = false; if (surahs.isEmpty) error = 'تعذر تحميل السور. تحقق من اتصال الإنترنت.'; });
    }
  }

  Future<void> loadReciters() async {
    if (mounted) setState(() => recitersLoading = true);
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('sakina_reciters_cache');
    if (cached != null) {
      try {
        final rows = (jsonDecode(cached) as List).cast<Map<String,dynamic>>();
        final saved = rows.map((e) => (e['id'] as int, e['name'].toString())).toList();
        if (saved.isNotEmpty && mounted) setState(() { reciters..clear()..addAll(saved); if (!saved.any((r) => r.$1 == reciterId)) { reciterId=saved.first.$1; reciter=saved.first.$2; } });
      } catch (_) {}
    }
    try {
      final response = await http.get(Uri.parse('$api/resources/recitations'), headers: {'Accept':'application/json'}).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
      final body = jsonDecode(response.body) as Map<String,dynamic>;
      final rows = (body['recitations'] as List? ?? []).cast<Map<String,dynamic>>();
      final loaded = rows.map((e) => (e['id'] as int, (e['reciter_name'] ?? e['name'] ?? 'قارئ').toString())).toList();
      if (loaded.isNotEmpty) await prefs.setString('sakina_reciters_cache',jsonEncode(loaded.map((r)=>{'id':r.$1,'name':r.$2}).toList()));
      if (loaded.isNotEmpty && mounted) {
        final savedId = prefs.getInt('sakina_reciter_id');
        setState(() { reciters..clear()..addAll(loaded); if (savedId != null && loaded.any((r) => r.$1 == savedId)) { reciterId = savedId; reciter = loaded.firstWhere((r) => r.$1 == savedId).$2; } else if (!loaded.any((r) => r.$1 == reciterId)) { reciterId = loaded.first.$1; reciter = loaded.first.$2; } });
      }
    } catch (_) { /* Keep the verified offline fallback list. */ }
    if (mounted) setState(() => recitersLoading = false);
  }

  Future<void> loadPublicSettings() async {
    final prefs=await SharedPreferences.getInstance();
    final oldLocation='$prayerCity|$prayerCountry';
    try {
      final uri=Uri.parse('$supabaseUrl/rest/v1/sakina_settings?select=key,value&is_public=eq.true&key=in.(tagline,welcome_message,prayer_city,prayer_country)');
      final response=await http.get(uri,headers:{'apikey':supabasePublicKey,'Accept':'application/json'}).timeout(const Duration(seconds:10));
      if(response.statusCode!=200) throw Exception();
      final rows=(jsonDecode(response.body) as List).cast<Map<String,dynamic>>();
      if(mounted)setState((){for(final row in rows){final value=row['value']?.toString()??'';switch(row['key']){case 'tagline':if(value.isNotEmpty)tagline=value;break;case 'welcome_message':if(value.isNotEmpty)welcomeMessage=value;break;case 'prayer_city':if(value.isNotEmpty)prayerCity=value;break;case 'prayer_country':if(value.isNotEmpty)prayerCountry=value;break;}}});
      await prefs.setString('sakina_public_settings_cache',jsonEncode(rows));
      if(oldLocation!='$prayerCity|$prayerCountry') await loadPrayerTimes();
    } catch (_) {
      final cached=prefs.getString('sakina_public_settings_cache');
      if(cached!=null){try{final rows=(jsonDecode(cached) as List).cast<Map<String,dynamic>>();if(mounted)setState((){for(final row in rows){final value=row['value']?.toString()??'';switch(row['key']){case 'tagline':tagline=value;break;case 'welcome_message':welcomeMessage=value;break;case 'prayer_city':prayerCity=value;break;case 'prayer_country':prayerCountry=value;break;}}});}catch(_){}}
    }
  }

  Future<void> loadPrayerTimes() async {
    try {
      final uri = Uri.https('api.aladhan.com','/v1/timingsByCity',{'city':prayerCity,'country':prayerCountry,'method':'2'});
      final response = await http.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) throw Exception();
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (mounted) setState(() {
        prayerTimes = json['data']['timings'] as Map<String, dynamic>;
        prayerLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => prayerLoading = false);
    }
  }

  Future<void> loadAdhkar() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('sakina_adhkar_cache');
    if (cached != null) { try { final rows=(jsonDecode(cached) as List).cast<Map<String,dynamic>>(); if(mounted)setState((){adhkar=rows;adhkarLoading=false;}); } catch (_) {} }
    try {
      final uri=Uri.parse('$supabaseUrl/rest/v1/sakina_adhkar?select=title,content,category,repeat_count,reference&is_active=eq.true&order=sort_order.asc');
      final response=await http.get(uri,headers:{'apikey':supabasePublicKey,'Accept':'application/json'}).timeout(const Duration(seconds:10));
      if(response.statusCode!=200) throw Exception('HTTP ${response.statusCode}');
      final rows=(jsonDecode(response.body) as List).cast<Map<String,dynamic>>();
      await prefs.setString('sakina_adhkar_cache',jsonEncode(rows));
      if(mounted)setState((){adhkar=rows;adhkarLoading=false;});
    } catch (_) { if(mounted)setState(()=>adhkarLoading=false); }
  }

  List<Surah> get filtered {
    final base = tab == 1 ? surahs.where((s) => saved.contains(s.id)).toList() : surahs;
    final q = query.trim().toLowerCase();
    return q.isEmpty ? base : base.where((s) => s.name.toLowerCase().contains(q) || s.arabic.contains(q) || '${s.id}' == q).toList();
  }

  Future<void> toggleSaved(Surah s) async {
    setState(() { if (!saved.add(s.id)) saved.remove(s.id); });
    final p = await SharedPreferences.getInstance();
    await p.setStringList('sakina_saved', saved.map((e) => '$e').toList());
  }

  Future<void> play(Surah s) async {
    setState(() { current = s; position = Duration.zero; duration = Duration.zero; });
    final p = await SharedPreferences.getInstance();
    await p.setInt('sakina_last', s.id);
    lastId = s.id;
    try {
      final response = await http.get(Uri.parse('$api/chapter_recitations/$reciterId/${s.id}')).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
      final audioFile = (jsonDecode(response.body) as Map<String,dynamic>)['audio_file'] as Map<String,dynamic>?;
      final url = audioFile?['audio_url'] as String?;
      if (url == null || url.isEmpty) throw Exception('No audio URL for this reciter and surah');
      await audio.setAudioSource(AudioSource.uri(Uri.parse(url)), preload: true).timeout(const Duration(seconds: 20));
      await audio.play();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تشغيل التلاوة. جرّب قارئاً آخر.')));
    }
  }

  Future<void> chooseReciter() async {
    final selected = await showModalBottomSheet<(int,String)>(context: context, showDragHandle: true, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(padding: const EdgeInsets.all(18), child: Row(children: [const Expanded(child: Text('اختر القارئ', style: TextStyle(fontSize:18,fontWeight:FontWeight.w800))), if (recitersLoading) const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2))])),
      ListView(shrinkWrap:true, children: [for (final r in reciters) RadioListTile<int>(value:r.$1,groupValue:reciterId,title:Text(r.$2),onChanged:(_){Navigator.pop(ctx,r);})])
    ])));
    if (selected == null || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('sakina_reciter_id', selected.$1);
    setState(() { reciterId=selected.$1; reciter=selected.$2; });
    if (current != null) await play(current!);
  }

  Future<void> playAdjacent(int step) async {
    if (current == null || surahs.isEmpty) return;
    final index = surahs.indexWhere((s) => s.id == current!.id);
    final next = (index + step).clamp(0, surahs.length - 1);
    if (next != index) await play(surahs[next]);
  }

  @override
  void dispose() { search.dispose(); audio.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Column(children: [
      header(),
      Expanded(child: tab == 2 ? settingsPage() : tab == 3 ? adhkarPage() : tab == 4 ? prayerPage() : library()),
      if (current != null) miniPlayer(),
      navigation(),
    ])),
  );

  Widget header() => Padding(
    padding: const EdgeInsets.fromLTRB(21, 16, 21, 10),
    child: Row(children: [
      Container(width: 43,height: 43,decoration: BoxDecoration(color: forest,borderRadius: BorderRadius.circular(15)),child: const Icon(Icons.spa_rounded,color: Colors.white)),
      const SizedBox(width: 12),
      Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
        const Text('SAKINA',style: TextStyle(fontWeight: FontWeight.w900,fontSize: 18,letterSpacing: 2.5)),
        Text('سَكِينَة · $tagline',style: const TextStyle(fontSize: 11,color: gold,fontWeight: FontWeight.w700)),
      ]),
      const Spacer(),
      IconButton(onPressed: () => setState(() => tab = 2),icon: const Icon(Icons.tune_rounded)),
    ]),
  );

  Widget library() => CustomScrollView(slivers: [
    if (tab == 0) SliverToBoxAdapter(child: hero()),
    SliverToBoxAdapter(child: Padding(
      padding: const EdgeInsets.fromLTRB(19,17,19,12),
      child: TextField(controller: search,onChanged: (v) => setState(() => query = v),
        decoration: InputDecoration(hintText: 'ابحث عن سورة أو رقمها...',prefixIcon: const Icon(Icons.search_rounded),filled: true,
          fillColor: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(.55),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(17),borderSide: BorderSide.none))),
    )),
    SliverToBoxAdapter(child: Padding(
      padding: const EdgeInsets.fromLTRB(22,4,22,12),
      child: Row(children: [Text(tab == 1 ? 'السور المحفوظة' : 'سور القرآن الكريم',style: const TextStyle(fontSize:18,fontWeight:FontWeight.w800)),
        const Spacer(),Text('${filtered.length} سورة',style: TextStyle(color:Theme.of(context).hintColor,fontSize:12))]),
    )),
    if (loading) const SliverFillRemaining(child: Center(child:CircularProgressIndicator()))
    else if (error != null) SliverFillRemaining(child: Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Icon(Icons.wifi_off_rounded,size:42),const SizedBox(height:12),Text(error!),
      const SizedBox(height:12),FilledButton(onPressed:(){setState(()=>loading=true);load();},child:const Text('إعادة المحاولة'))
    ])))
    else if (filtered.isEmpty) const SliverFillRemaining(child:Center(child:Text('لا توجد نتائج هنا بعد')))
    else SliverPadding(padding:const EdgeInsets.fromLTRB(17,0,17,20),sliver:SliverList.separated(
      itemCount:filtered.length,separatorBuilder:(_,__)=>const SizedBox(height:8),
      itemBuilder:(context,i)=>surahTile(filtered[i]))),
  ]);

  Widget hero() {
    final matches = surahs.where((s)=>s.id==lastId);
    final Surah? last = matches.isEmpty ? null : matches.first;
    return Padding(padding:const EdgeInsets.fromLTRB(19,10,19,3),child:Container(
      width:double.infinity,padding:const EdgeInsets.all(23),
      decoration:BoxDecoration(gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFF153D33),Color(0xFF2E6B55),Color(0xFF477E62)]),borderRadius:BorderRadius.circular(26)),
      child:Stack(children:[
        Positioned(left:-8,top:-24,child:Icon(Icons.auto_awesome,size:125,color:Colors.white.withOpacity(.07))),
        Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('السَّلَامُ عَلَيْكَ',style:TextStyle(color:Color(0xFFE8D4AD),fontWeight:FontWeight.w700)),
          const SizedBox(height:8),const Text('لحظاتٌ من السكينة',style:TextStyle(color:Colors.white,fontSize:24,fontWeight:FontWeight.w800)),
          const SizedBox(height:5),Text(welcomeMessage,style:TextStyle(color:Colors.white.withOpacity(.8))),
          const SizedBox(height:16),
          OutlinedButton.icon(onPressed:()=>play(last ?? (surahs.isNotEmpty ? surahs.first : const Surah(1,'Al-Fatihah','الفاتحة',7,'makkah'))),
            icon:const Icon(Icons.play_arrow_rounded),label:Text(last == null ? 'ابدأ الاستماع' : 'متابعة سورة ${last.arabic}'),
            style:OutlinedButton.styleFrom(foregroundColor:Colors.white,side:BorderSide(color:Colors.white.withOpacity(.45)))),
        ]),
      ]),
    ));
  }

  Widget surahTile(Surah s) => Material(
    color:Theme.of(context).colorScheme.surfaceContainerLow,borderRadius:BorderRadius.circular(17),
    child:InkWell(borderRadius:BorderRadius.circular(17),onTap:()=>play(s),child:Padding(
      padding:const EdgeInsets.symmetric(horizontal:13,vertical:11),
      child:Row(children:[
        Container(width:41,height:41,decoration:BoxDecoration(color:const Color(0xFFE6EEE7),borderRadius:BorderRadius.circular(13)),
          child:Center(child:Text('${s.id}',style:const TextStyle(color:forest,fontWeight:FontWeight.w800)))),
        const SizedBox(width:12),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(s.name,style:const TextStyle(fontWeight:FontWeight.w800)),
          const SizedBox(height:3),Text('${s.verses} آية · ${s.place=='makkah'?'مكية':'مدنية'}',style:TextStyle(fontSize:11,color:Theme.of(context).hintColor)),
        ])),
        Text(s.arabic,textDirection:TextDirection.rtl,style:const TextStyle(fontSize:19,color:forest,fontWeight:FontWeight.w700)),
        IconButton(onPressed:()=>toggleSaved(s),icon:Icon(saved.contains(s.id)?Icons.bookmark_rounded:Icons.bookmark_border_rounded,color:saved.contains(s.id)?gold:Theme.of(context).hintColor)),
      ]),
    )),
  );

  Widget miniPlayer() => Container(margin:const EdgeInsets.fromLTRB(13,3,13,7),padding:const EdgeInsets.symmetric(horizontal:12,vertical:9),
    decoration:BoxDecoration(color:forest,borderRadius:BorderRadius.circular(17)),child:Column(mainAxisSize:MainAxisSize.min,children:[
      Row(children:[
        const Icon(Icons.graphic_eq_rounded,color:Color(0xFFE8D4AD),size:25),const SizedBox(width:10),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(current!.arabic,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w800)),Text(reciter,style:TextStyle(color:Colors.white.withOpacity(.7),fontSize:11))])),
        IconButton(tooltip:'السورة السابقة',onPressed:()=>playAdjacent(-1),icon:const Icon(Icons.skip_previous_rounded,color:Colors.white)),
        IconButton(tooltip:playing?'إيقاف مؤقت':'تشغيل',onPressed:()=>playing?audio.pause():audio.play(),icon:Icon(playing?Icons.pause_circle_filled:Icons.play_circle_fill,color:Colors.white,size:34)),
        IconButton(tooltip:'السورة التالية',onPressed:()=>playAdjacent(1),icon:const Icon(Icons.skip_next_rounded,color:Colors.white)),
      ]),
      Row(children:[Text(_clock(position),style:const TextStyle(color:Colors.white70,fontSize:10)),Expanded(child:SliderTheme(data:SliderTheme.of(context).copyWith(trackHeight:2,thumbShape:const RoundSliderThumbShape(enabledThumbRadius:5)),child:Slider(min:0,max:duration.inMilliseconds>0?duration.inMilliseconds.toDouble():1,value:position.inMilliseconds.clamp(0,duration.inMilliseconds>0?duration.inMilliseconds:1).toDouble(),onChanged:duration==Duration.zero?null:(v)=>audio.seek(Duration(milliseconds:v.round())),activeColor:const Color(0xFFE8D4AD),inactiveColor:Colors.white24))),Text(_clock(duration),style:const TextStyle(color:Colors.white70,fontSize:10))])
    ]));

  String _clock(Duration d) { final m=d.inMinutes.toString().padLeft(2,'0'); final s=(d.inSeconds%60).toString().padLeft(2,'0'); return '$m:$s'; }

  Widget navigation() => Container(padding:const EdgeInsets.fromLTRB(17,7,17,11),decoration:BoxDecoration(border:Border(top:BorderSide(color:Theme.of(context).dividerColor.withOpacity(.15)))),
    child:Row(children:[
      navItem(Icons.menu_book_rounded,'القرآن',0),navItem(Icons.bookmarks_rounded,'المحفوظات',1),navItem(Icons.auto_awesome_rounded,'الأذكار',3),navItem(Icons.mosque_rounded,'الصلاة',4),navItem(Icons.settings_rounded,'الإعدادات',2),
    ]));

  Widget navItem(IconData icon,String label,int value) {
    final active=tab==value;
    return Expanded(child:InkWell(onTap:()=>setState((){tab=value;query='';search.clear();}),child:Padding(
      padding:const EdgeInsets.symmetric(vertical:5),child:Column(mainAxisSize:MainAxisSize.min,children:[
        Icon(icon,color:active?leaf:Theme.of(context).hintColor),const SizedBox(height:3),
        Text(label,style:TextStyle(fontSize:11,fontWeight:active?FontWeight.w800:FontWeight.w500,color:active?leaf:Theme.of(context).hintColor)),
      ]))));
  }

  Widget adhkarPage() => ListView(padding:const EdgeInsets.all(20),children:[
    Row(children:[const Expanded(child:Text('الأذكار',style:TextStyle(fontSize:25,fontWeight:FontWeight.w900))),IconButton(tooltip:'تحديث الأذكار',onPressed:loadAdhkar,icon:const Icon(Icons.refresh_rounded))]),
    const SizedBox(height:6),Text('طمئن قلبك بذكر الله',style:TextStyle(color:Theme.of(context).hintColor)),
    const SizedBox(height:16),
    if(adhkarLoading) const Center(child:Padding(padding:EdgeInsets.all(28),child:CircularProgressIndicator()))
    else if(adhkar.isEmpty) const Card(child:Padding(padding:EdgeInsets.all(18),child:Text('لا توجد أذكار منشورة حالياً. تحقق من اتصال الإنترنت أو لوحة الإدارة.')))
    else for(var i=0;i<adhkar.length;i++) _dhikrCard(adhkar[i],i)
  ]);

  Widget _dhikrCard(Map<String,dynamic> item,int index) {
    final target=(item['repeat_count'] as num?)?.toInt()??1;
    final remaining=dhikrRemaining[index]??target;
    return Card(elevation:0,margin:const EdgeInsets.only(bottom:11),child:Padding(padding:const EdgeInsets.all(17),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[Expanded(child:Text((item['title']??'ذكر').toString(),style:const TextStyle(fontWeight:FontWeight.w800,fontSize:16))),Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:5),decoration:BoxDecoration(color:const Color(0xFFE6EEE7),borderRadius:BorderRadius.circular(20)),child:Text((item['category']??'عام').toString(),style:const TextStyle(color:forest,fontSize:11,fontWeight:FontWeight.w700)))]),
      const SizedBox(height:12),Text((item['content']??'').toString(),textDirection:TextDirection.rtl,textAlign:TextAlign.justify,style:const TextStyle(fontSize:19,height:1.95)),
      if((item['reference']??'').toString().isNotEmpty) Padding(padding:const EdgeInsets.only(top:8),child:Text('المرجع: ${item['reference']}',style:TextStyle(fontSize:11,color:Theme.of(context).hintColor))),
      const SizedBox(height:13),Row(children:[Expanded(child:Text(remaining==0?'اكتمل الذكر ✓':'المتبقي: $remaining من $target',style:TextStyle(color:remaining==0?leaf:Theme.of(context).hintColor,fontWeight:FontWeight.w700))),OutlinedButton.icon(onPressed:remaining==0?()=>setState(()=>dhikrRemaining[index]=target):()=>setState(()=>dhikrRemaining[index]=remaining-1),icon:Icon(remaining==0?Icons.refresh_rounded:Icons.touch_app_rounded),label:Text(remaining==0?'إعادة':'سبّح'))])
    ])));
  }

  Widget prayerPage() => ListView(padding:const EdgeInsets.all(20),children:[
    const Text('الصلاة والقبلة',style:TextStyle(fontSize:25,fontWeight:FontWeight.w900)),
    const SizedBox(height:6),Text('مواقيت الصلاة · $prayerCity',style:TextStyle(color:Theme.of(context).hintColor)),
    const SizedBox(height:18),
    Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:forest,borderRadius:BorderRadius.circular(22)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('$prayerCity، $prayerCountry',style:const TextStyle(color:Color(0xFFE8D4AD),fontWeight:FontWeight.w700)),
      const SizedBox(height:12),const Text('﴿ إِنَّ الصَّلَاةَ كَانَتْ عَلَى الْمُؤْمِنِينَ كِتَابًا مَّوْقُوتًا ﴾',textDirection:TextDirection.rtl,style:TextStyle(color:Colors.white,fontSize:18,height:1.8))
    ])),
    const SizedBox(height:12),
    if (prayerLoading) const Padding(padding:EdgeInsets.all(20),child:Center(child:CircularProgressIndicator()))
    else if (prayerTimes == null) Card(elevation:0,child:ListTile(
      leading:const Icon(Icons.wifi_off_rounded),title:const Text('تعذر تحميل المواقيت'),
      trailing:IconButton(onPressed:loadPrayerTimes,icon:const Icon(Icons.refresh_rounded))))
    else for(final p in const [('الفجر','Fajr'),('الشروق','Sunrise'),('الظهر','Dhuhr'),('العصر','Asr'),('المغرب','Maghrib'),('العشاء','Isha')])
      Card(elevation:0,child:ListTile(leading:const Icon(Icons.access_time_rounded,color:forest),title:Text(p.$1),
        trailing:Text(prayerTimes![p.$2]?.toString().split(' ').first ?? '--:--',style:const TextStyle(fontWeight:FontWeight.w800,color:forest)))),
    const SizedBox(height:12),
    Card(elevation:0,child:const ListTile(leading:Icon(Icons.explore_rounded,color:forest),title:Text('اتجاه القبلة'),subtitle:Text('اتجاه تقريبي من الدار البيضاء · شرق مائل إلى الجنوب')))
  ]);

  Widget settingsPage() => ListView(padding:const EdgeInsets.all(20),children:[
    const Text('الإعدادات',style:TextStyle(fontSize:25,fontWeight:FontWeight.w900)),
    const SizedBox(height:5),Text('خصص تجربتك مع SAKINA',style:TextStyle(color:Theme.of(context).hintColor)),
    const SizedBox(height:20),
    Card(elevation:0,child:ListTile(leading:const CircleAvatar(backgroundColor:Color(0xFFE6EEE7),child:Icon(Icons.record_voice_over,color:forest)),
      title:const Text('القارئ الافتراضي'),subtitle:Text(reciter),trailing:const Icon(Icons.chevron_right),
      onTap:chooseReciter)),
    Card(elevation:0,child:SwitchListTile(secondary:const Icon(Icons.dark_mode_rounded),title:const Text('الوضع الليلي'),subtitle:Text(widget.dark?'مفعّل':'غير مفعّل'),value:widget.dark,onChanged:widget.onDark)),
    const SizedBox(height:18),const Center(child:Text('صُمّم ليمنح يومك مزيداً من السكينة',style:TextStyle(color:gold,fontWeight:FontWeight.w600))),
    const SizedBox(height:15),const Center(child:Text('SAKINA · الإصدار 2.0',style:TextStyle(fontSize:11))),
  ]);

}
