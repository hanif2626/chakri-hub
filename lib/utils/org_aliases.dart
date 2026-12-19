/// বাংলা-ইংরেজি প্রতিষ্ঠান/পদ alias — বাংলায় সার্চ করলেও
/// ইংরেজি নামের সার্কুলার (যেমন বেপজা → BEPZA) যেন আসে।
const orgAliases = <(String, String)>[
  ('বেপজা', 'bepza'),
  ('সাধারণ বীমা', 'sadharan bima'),
  ('সাধারণ বীমা', 'sbc'),
  ('জীবন বীমা', 'jiban bima'),
  ('জীবন বীমা', 'jbc'),
  ('বীমা', 'bima'),
  ('বীমা', 'insurance'),
  ('বিআরটিএ', 'brta'),
  ('বিআরটিসি', 'brtc'),
  ('পাসপোর্ট', 'passport'),
  ('টেলিটক', 'teletalk'),
  ('বিটিআরসি', 'btrc'),
  ('রাজউক', 'rajuk'),
  ('নেসকো', 'nesco'),
  ('ডেসকো', 'desco'),
  ('ডিপিডিসি', 'dpdc'),
  ('ওজোপাডিকো', 'wzpdcl'),
  ('পেট্রোবাংলা', 'petrobangla'),
  ('তিতাস', 'titas'),
  ('বিসিআইসি', 'bcic'),
  ('বিএসটিআই', 'bsti'),
  ('জাতীয় রাজস্ব', 'nbr'),
  ('আবহাওয়া', 'weather'),
  ('পরিসংখ্যান', 'statistics'),
  ('সমাজসেবা', 'social services'),
  ('যুব', 'youth'),
  ('মহিলা', 'women'),
  ('শ্রম', 'labour'),
  ('কর্মসংস্থান', 'employment'),
  ('প্রবাসী', 'expatriate'),
  ('হজ', 'hajj'),
  ('পানি উন্নয়ন', 'water development'),
  ('এলজিইডি', 'lged'),
  ('পৌরসভা', 'municipality'),
  ('সমবায়', 'cooperative'),
  ('পাট', 'jute'),
  ('বস্ত্র', 'textile'),
  ('চিনি', 'sugar'),
  ('কৃষি ব্যাংক', 'krishi bank'),
  ('বেসিক ব্যাংক', 'basic bank'),
  ('মাদক', 'narcotics'),
  ('পরিবহন', 'transport'),
  ('টেলিযোগাযোগ', 'telecom'),
  ('সংস্কৃতি', 'culture'),
  ('ক্রীড়া', 'sports'),
  ('পর্যটন', 'tourism'),
  ('দুর্যোগ', 'disaster'),
  ('ত্রাণ', 'relief'),
  ('বিপিএসসি', 'bpsc'),
  ('পিএসসি', 'psc'),
  ('এনটিআরসিএ', 'ntrca'),
  ('খাদ্য', 'food'),
  ('কর অঞ্চল', 'tax zone'),
  ('কর', 'tax'),
  ('কাস্টমস', 'customs'),
  ('পুলিশ', 'police'),
  ('সেনাবাহিনী', 'army'),
  ('নৌবাহিনী', 'navy'),
  ('বিমান বাহিনী', 'air force'),
  ('বিজিবি', 'bgb'),
  ('আনসার', 'ansar'),
  ('রেলওয়ে', 'railway'),
  ('বাংলাদেশ ব্যাংক', 'bangladesh bank'),
  ('সোনালী', 'sonali'),
  ('জনতা', 'janata'),
  ('অগ্রণী', 'agrani'),
  ('রূপালী', 'rupali'),
  ('ব্যাংক', 'bank'),
  ('ডাক', 'post'),
  ('বিটিসিএল', 'btcl'),
  ('পল্লী বিদ্যুৎ', 'palli bidyut'),
  ('বিদ্যুৎ', 'power'),
  ('পিডিবি', 'pdb'),
  ('ওয়াসা', 'wasa'),
  ('সিটি কর্পোরেশন', 'city corporation'),
  ('জেলা প্রশাসক', 'deputy commissioner'),
  ('জেলা প্রশাসকের কার্যালয়', 'dc office'),
  ('উপজেলা', 'upazila'),
  ('ভূমি', 'land'),
  ('শিক্ষা', 'education'),
  ('প্রাথমিক শিক্ষা', 'primary education'),
  ('মাধ্যমিক', 'secondary'),
  ('স্বাস্থ্য', 'health'),
  ('হাসপাতাল', 'hospital'),
  ('কৃষি', 'agriculture'),
  ('মৎস্য', 'fisheries'),
  ('প্রাণিসম্পদ', 'livestock'),
  ('বন', 'forest'),
  ('পরিবেশ', 'environment'),
  ('সড়ক', 'roads'),
  ('সেতু', 'bridge'),
  ('নৌপরিবহন', 'shipping'),
  ('বন্দর', 'port'),
  ('বিমানবন্দর', 'airport'),
  ('সিভিল এভিয়েশন', 'civil aviation'),
  ('নির্বাচন কমিশন', 'election commission'),
  ('দুদক', 'anti corruption'),
  ('আদালত', 'court'),
  ('কারাগার', 'prison'),
  ('ফায়ার সার্ভিস', 'fire service'),
  ('জাতীয় বিশ্ববিদ্যালয়', 'national university'),
  ('উন্মুক্ত বিশ্ববিদ্যালয়', 'open university'),
  ('বিশ্ববিদ্যালয়', 'university'),
  ('মেডিকেল', 'medical'),
  ('প্রকৌশল', 'engineering'),
  ('বুয়েট', 'buet'),
  ('ঢাকা বিশ্ববিদ্যালয়', 'dhaka university'),
  ('অধিদপ্তর', 'directorate'),
  ('মন্ত্রণালয়', 'ministry'),
  ('বিভাগ', 'division'),
  ('কমিশন', 'commission'),
  ('বোর্ড', 'board'),
  ('কর্তৃপক্ষ', 'authority'),
  ('সংস্থা', 'agency'),
  ('ইনস্টিটিউট', 'institute'),
  ('কলেজ', 'college'),
  ('স্কুল', 'school'),
  ('অফিস সহায়ক', 'office sohayok'),
  ('অফিস সহকারী', 'office assistant'),
  ('কম্পিউটার অপারেটর', 'computer operator'),
  ('হিসাব সহকারী', 'accounts assistant'),
  ('নিরাপত্তা প্রহরী', 'security guard'),
  ('গাড়ি চালক', 'driver'),
  ('ডাটা এন্ট্রি', 'data entry'),
  ('সাঁট মুদ্রাক্ষরিক', 'steno'),
  ('মুদ্রাক্ষরিক', 'typist'),
  ('ক্যাশিয়ার', 'cashier'),
  ('স্টোর কিপার', 'store keeper'),
  ('উচ্চমান সহকারী', 'upper division assistant'),
  ('ঢাকা', 'dhaka'),
  ('রাজশাহী', 'rajshahi'),
  ('চট্টগ্রাম', 'chattogram'),
  ('চট্টগ্রাম', 'chittagong'),
  ('খুলনা', 'khulna'),
  ('বরিশাল', 'barishal'),
  ('সিলেট', 'sylhet'),
  ('রংপুর', 'rangpur'),
  ('ময়মনসিংহ', 'mymensingh'),
  ('কুমিল্লা', 'cumilla'),
  ('নারায়ণগঞ্জ', 'narayanganj'),
  ('গাজীপুর', 'gazipur'),
  ('টাঙ্গাইল', 'tangail'),
  ('বগুড়া', 'bogura'),
  ('দিনাজপুর', 'dinajpur'),
  ('যশোর', 'jashore'),
  ('কক্সবাজার', 'cox'),
  ('পাবনা', 'pabna'),
  ('সিরাজগঞ্জ', 'sirajganj'),
  ('ফরিদপুর', 'faridpur'),
  ('জামালপুর', 'jamalpur'),
  ('কুষ্টিয়া', 'kushtia'),
  ('নোয়াখালী', 'noakhali'),
  ('ব্রাহ্মণবাড়িয়া', 'brahmanbaria'),
  ('হবিগঞ্জ', 'habiganj'),
  ('মৌলভীবাজার', 'moulvibazar'),
  ('সুনামগঞ্জ', 'sunamganj'),
  ('নেত্রকোণা', 'netrokona'),
  ('শেরপুর', 'sherpur'),
  ('কিশোরগঞ্জ', 'kishoreganj'),
  ('মানিকগঞ্জ', 'manikganj'),
  ('মুন্সিগঞ্জ', 'munshiganj'),
  ('রাজবাড়ী', 'rajbari'),
  ('গোপালগঞ্জ', 'gopalganj'),
  ('মাদারীপুর', 'madaripur'),
  ('শরীয়তপুর', 'shariatpur'),
  ('চাঁদপুর', 'chandpur'),
  ('লক্ষ্মীপুর', 'lakshmipur'),
  ('ফেনী', 'feni'),
  ('বান্দরবান', 'bandarban'),
  ('রাঙ্গামাটি', 'rangamati'),
  ('খাগড়াছড়ি', 'khagrachhari'),
  ('পটুয়াখালী', 'patuakhali'),
  ('ভোলা', 'bhola'),
  ('পিরোজপুর', 'pirojpur'),
  ('ঝালকাঠি', 'jhalokathi'),
  ('বরগুনা', 'barguna'),
  ('সাতক্ষীরা', 'satkhira'),
  ('বাগেরহাট', 'bagerhat'),
  ('নড়াইল', 'narail'),
  ('মাগুরা', 'magura'),
  ('ঝিনাইদহ', 'jhenaidah'),
  ('চুয়াডাঙ্গা', 'chuadanga'),
  ('মেহেরপুর', 'meherpur'),
  ('নাটোর', 'natore'),
  ('নওগাঁ', 'naogaon'),
  ('চাঁপাইনবাবগঞ্জ', 'chapainawabganj'),
  ('জয়পুরহাট', 'joypurhat'),
  ('গাইবান্ধা', 'gaibandha'),
  ('কুড়িগ্রাম', 'kurigram'),
  ('লালমনিরহাট', 'lalmonirhat'),
  ('নীলফামারী', 'nilphamari'),
  ('পঞ্চগড়', 'panchagarh'),
  ('ঠাকুরগাঁও', 'thakurgaon'),
];

String _compact(String s) => s
    .toLowerCase()
    .replaceAll('\u09df', '\u09af\u09bc')
    .replaceAll(RegExp(r'[^a-z0-9\u0980-\u09FF]'), '');

/// Speed cache (typing lag fix): alias/name pair-এর compact রূপ,
/// প্রতিটা haystack-এর compact/phonetic/skeleton key, আর query-র
/// সব রূপ একবার হিসাব করে রাখা হয়। আগে প্রতি অক্ষরে, প্রতিটা
/// পদের জন্য এই হিসাব নতুন করে চলত। মিলের নিয়ম একই আছে।
final _aliasCompact = <(String, String)>[
  for (final (bn, en) in orgAliases) (_compact(bn), _compact(en)),
];
final _namePairsCompact = <(String, String)>[
  for (final (bn, en) in orgNamePairs) (_compact(bn), _compact(en)),
];

class _HaystackKeys {
  final String compact;
  final String phonetic;
  final String skeleton;
  const _HaystackKeys(this.compact, this.phonetic, this.skeleton);
}

final _haystackCache = <String, _HaystackKeys>{};

_HaystackKeys _keysFor(String haystack) {
  final cached = _haystackCache[haystack];
  if (cached != null) return cached;
  if (_haystackCache.length >= 5000) _haystackCache.clear();
  final phonetic = phoneticKey(haystack);
  final keys = _HaystackKeys(
    _compact(haystack),
    phonetic,
    phonetic.replaceAll(RegExp(r'[aeiou]'), ''),
  );
  _haystackCache[haystack] = keys;
  return keys;
}

class _PreparedQuery {
  final List<String> variants;
  final String compact;
  final List<(String, String)> tokenKeys;
  const _PreparedQuery(this.variants, this.compact, this.tokenKeys);
}

final _queryCache = <String, _PreparedQuery>{};

_PreparedQuery _prepareQuery(String query) {
  final cached = _queryCache[query];
  if (cached != null) return cached;
  if (_queryCache.length >= 32) _queryCache.clear();
  final q = _compact(query.trim());
  final variants = <String>{};
  if (q.isNotEmpty) {
    variants.add(q);
    for (final (b, e) in _aliasCompact) {
      if (q.contains(b)) variants.add(q.replaceAll(b, e));
      if (q.contains(e)) variants.add(q.replaceAll(e, b));
    }
  }
  final tokenKeys = <(String, String)>[];
  for (final t in query.trim().split(RegExp(r'\s+'))) {
    if (t.isEmpty) continue;
    final phonetic = phoneticKey(t);
    tokenKeys.add((phonetic, phonetic.replaceAll(RegExp(r'[aeiou]'), '')));
  }
  final prepared = _PreparedQuery(
    List<String>.unmodifiable(variants),
    q,
    tokenKeys,
  );
  _queryCache[query] = prepared;
  return prepared;
}

/// query-র সব রূপ: আসলটা + alias বদলে পাওয়া রূপগুলো।
List<String> searchVariants(String query) =>
    _prepareQuery(query).variants;

/// haystack-এ query-র যেকোনো রূপ (বাংলা/ইংরেজি) মিললেই true।
bool matchesSearch(String haystack, String query) {
  final hay = _keysFor(haystack).compact;
  for (final v in _prepareQuery(query).variants) {
    if (hay.contains(v)) return true;
  }
  return false;
}

/// প্রতিষ্ঠানের বাংলা + ইংরেজি/সংক্ষেপ নাম (ওয়েব থেকে সংগ্রহ করা) —
/// সার্চে দুই নামই মিলবে, ধ্বনিগত সিস্টেমের পাশাপাশি।
const orgNamePairs = <(String, String)>[
  ('বাংলাদেশ সরকারি কর্ম কমিশন', 'bpsc'),
  ('জনপ্রশাসন মন্ত্রণালয়', 'mopa'),
  ('হিসাব মহানিয়ন্ত্রক', 'cga'),
  ('ডিফেন্স ফাইন্যান্স', 'cgdf'),
  ('দুর্নীতি দমন কমিশন', 'acc'),
  ('মাদকদ্রব্য নিয়ন্ত্রণ', 'dnc'),
  ('সড়ক পরিবহন কর্তৃপক্ষ', 'brta'),
  ('সড়ক পরিবহন করপোরেশন', 'brtc'),
  ('প্রাথমিক শিক্ষা অধিদপ্তর', 'dpe'),
  ('মাধ্যমিক ও উচ্চশিক্ষা', 'dshe'),
  ('মাউশি', 'dshe'),
  ('স্থানীয় সরকার প্রকৌশল', 'lged'),
  ('গণপূর্ত অধিদপ্তর', 'pwd'),
  ('রাজধানী উন্নয়ন কর্তৃপক্ষ', 'rajuk'),
  ('সেতু কর্তৃপক্ষ', 'bba'),
  ('স্বাস্থ্য অধিদপ্তর', 'dghs'),
  ('পরিবার পরিকল্পনা অধিদপ্তর', 'dgfp'),
  ('বিদ্যুৎ উন্নয়ন বোর্ড', 'bpdb'),
  ('তথ্য অধিদপ্তর', 'pid'),
  ('অর্থনৈতিক অঞ্চল কর্তৃপক্ষ', 'beza'),
  ('বেজা', 'beza'),
  ('মান ও পরীক্ষণ', 'bsti'),
  ('কৃষি উন্নয়ন কর্পোরেশন', 'badc'),
  ('কৃষি গবেষণা ইনস্টিটিউট', 'bari'),
  ('কৃষি গবেষণা কাউন্সিল', 'barc'),
  ('পারমাণবিক শক্তি কমিশন', 'atomic energy'),
  ('বাংলা একাডেমি', 'bangla academy'),
  ('বাংলাদেশ বেতার', 'bangladesh betar'),
  ('পেট্রোলিয়াম কর্পোরেশন', 'bpc'),
  ('বিনিয়োগ উন্নয়ন কর্তৃপক্ষ', 'bida'),
  ('অভ্যন্তরীণ নৌপরিবহন কর্তৃপক্ষ', 'biwta'),
  ('অভ্যন্তরীণ নৌপরিবহন করপোরেশন', 'biwtc'),
  ('চট্টগ্রাম বন্দর কর্তৃপক্ষ', 'cpa'),
  ('মোংলা বন্দর কর্তৃপক্ষ', 'mpa'),
  ('পায়রা বন্দর', 'payra port'),
  ('জনস্বাস্থ্য প্রকৌশল অধিদপ্তর', 'dphe'),
  ('স্বাস্থ্য প্রকৌশল অধিদপ্তর', 'hed'),
  ('মাদ্রাসা শিক্ষা অধিদপ্তর', 'dme'),
  ('কারিগরি ও মাদ্রাসা শিক্ষা বিভাগ', 'tmed'),
  ('কারিগরি শিক্ষা অধিদপ্তর', 'dter'),
  ('কৃষি বিপণন অধিদপ্তর', 'dam'),
  ('কৃষি তথ্য সার্ভিস', 'ais'),
  ('পল্লী উন্নয়ন একাডেমি', 'rda'),
  ('বিয়াম ফাউন্ডেশন', 'biam'),
  ('প্রধানমন্ত্রীর কার্যালয়', 'prime minister office'),
  ('ঢাকা দক্ষিণ সিটি কর্পোরেশন', 'dscc'),
  ('ঢাকা উত্তর সিটি কর্পোরেশন', 'dncc'),
  ('সাধারণ বীমা কর্পোরেশন', 'sbc'),
  ('জীবন বীমা কর্পোরেশন', 'jbc'),
  ('বিনিয়োগ কর্পোরেশন', 'icb'),
  ('ট্রেডিং কর্পোরেশন', 'tcb'),
  ('রাসায়নিক শিল্প কর্পোরেশন', 'bcic'),
  ('বস্ত্রকল কর্পোরেশন', 'btmc'),
  ('পাটকল কর্পোরেশন', 'bjmc'),
  ('চিনি ও খাদ্য শিল্প কর্পোরেশন', 'bsfic'),
  ('পাওয়ার গ্রিড', 'pgcb'),
  ('আশুগঞ্জ পাওয়ার', 'apscl'),
  ('কোল পাওয়ার জেনারেশন', 'cpgcbl'),
  ('বাখরাবাদ গ্যাস', 'bakhrabad gas'),
  ('কর্ণফুলী গ্যাস', 'karnaphuli gas'),
  ('জালালাবাদ গ্যাস', 'jalalabad gas'),
  ('সুন্দরবন গ্যাস', 'sundarban gas'),
  ('রূপান্তরিত প্রাকৃতিক গ্যাস', 'rupantarita prakritik gas'),
  ('গ্যাস ফিল্ডস', 'bgfcl'),
  ('সিলেট গ্যাস ফিল্ডস', 'sgfl'),
  ('জনশক্তি রপ্তানি', 'boesl'),
  ('জনশক্তি কর্মসংস্থান ও প্রশিক্ষণ', 'bmet'),
  ('প্রবাসী কল্যাণ ব্যাংক', 'probashi kallyan bank'),
  ('ওয়েজ আর্নার্স কল্যাণ বোর্ড', 'wage earners welfare board'),
  ('জাতীয় পরিচয়পত্র', 'nid'),
  ('পরিসংখ্যান ব্যুরো', 'bbs'),
  ('আবহাওয়া অধিদপ্তর', 'bmd'),
  ('পানি উন্নয়ন বোর্ড', 'bwdb'),
  ('পানি সম্পদ পরিকল্পনা', 'warpo'),
  ('সড়ক ও জনপথ অধিদপ্তর', 'rhd'),
  ('বেসামরিক বিমান চলাচল কর্তৃপক্ষ', 'caab'),
  ('বিমান বাংলাদেশ এয়ারলাইন্স', 'biman bangladesh airlines'),
  ('হযরত শাহজালাল আন্তর্জাতিক বিমানবন্দর', 'hazrat shahjalal international airport'),
  ('খুলনা প্রকৌশল ও প্রযুক্তি বিশ্ববিদ্যালয়', 'kuet'),
  ('রাজশাহী প্রকৌশল ও প্রযুক্তি বিশ্ববিদ্যালয়', 'ruet'),
  ('চট্টগ্রাম প্রকৌশল ও প্রযুক্তি বিশ্ববিদ্যালয়', 'cuet'),
  ('ঢাকা প্রকৌশল ও প্রযুক্তি বিশ্ববিদ্যালয়', 'duet'),
  ('শাহজালাল বিজ্ঞান ও প্রযুক্তি বিশ্ববিদ্যালয়', 'sust'),
  ('পঙ্গু হাসপাতাল', 'nitor'),
  ('বঙ্গবন্ধু শেখ মুজিব মেডিকেল বিশ্ববিদ্যালয়', 'bsmmu'),
  ('ঢাকা মেডিকেল কলেজ', 'dhaka medical college'),
  ('ওসমানী মেডিকেল কলেজ', 'osmani medical college'),
  ('শের-ই-বাংলা মেডিকেল কলেজ', 'sher e bangla medical college'),
  ('শহীদ জিয়াউর রহমান মেডিকেল কলেজ', 'shaheed ziaur rahman medical college'),
  ('আব্দুর রহিম মেডিকেল কলেজ', 'abdur rahim medical college'),
  ('রাজশাহী কৃষি উন্নয়ন ব্যাংক', 'rajshahi krishi unnayan bank'),
  ('আনসার ভিডিপি উন্নয়ন ব্যাংক', 'ansar vdp unnayan bank'),
  ('কর্মসংস্থান ব্যাংক', 'karmasangsthan bank'),
  ('বাংলাদেশ ডেভেলপমেন্ট ব্যাংক', 'bdbl'),
  ('গৃহায়ন অর্থায়ন কর্পোরেশন', 'house building finance corporation'),
  ('রপ্তানি প্রক্রিয়াকরণ এলাকা কর্তৃপক্ষ', 'bepza'),
  ('কারা অধিদপ্তর', 'prison directorate'),
  ('বর্ডার গার্ড বাংলাদেশ', 'bgb'),
  ('খাদ্য অধিদপ্তর', 'directorate general of food'),
  ('সমাজসেবা অধিদপ্তর', 'department of social services'),
  ('যুব উন্নয়ন অধিদপ্তর', 'department of youth development'),
  ('মহিলা বিষয়ক অধিদপ্তর', 'department of women affairs'),
  ('শ্রম অধিদপ্তর', 'department of labour'),
  ('বন অধিদপ্তর', 'forest department'),
  ('মৎস্য অধিদপ্তর', 'department of fisheries'),
  ('প্রাণিসম্পদ অধিদপ্তর', 'department of livestock services'),
  ('কৃষি সম্প্রসারণ অধিদপ্তর', 'department of agricultural extension'),
  ('পরিবেশ অধিদপ্তর', 'department of environment'),
  ('ফায়ার সার্ভিস ও সিভিল ডিফেন্স', 'fire service and civil defence'),
  ('জাতীয় রাজস্ব বোর্ড', 'nbr'),
  ('কাস্টমস এক্সাইজ ও ভ্যাট', 'customs excise and vat'),
  ('আয়কর গোয়েন্দা ও তদন্ত ইউনিট', 'itiiu'),
  ('উৎসে কর ব্যবস্থাপনা ইউনিট', 'wtmu'),
  ('কম্পিউটার কাউন্সিল', 'bcc'),
  ('জাতীয় কম্পিউটার প্রশিক্ষণ ও গবেষণা একাডেমী', 'nactar'),
  ('নেকটার', 'nactar'),
  ('জাতীয় জনসংখ্যা গবেষণা ও প্রশিক্ষণ ইনস্টিটিউট', 'niport'),
  ('নিপোর্ট', 'niport'),
  ('ক্ষুদ্র কৃষক উন্নয়ন ফাউন্ডেশন', 'sfdf'),
  ('ক্রীড়া পরিদপ্তর', 'directorate of sports'),
  ('পর্যটন কর্পোরেশন', 'parjatan corporation'),
  ('টেলিযোগাযোগ কোম্পানি', 'btcl'),
  ('যোগাযোগ স্যাটেলাইট কোম্পানি', 'bangladesh communication satellite company'),
  ('সমবায় অধিদপ্তর', 'department of cooperatives'),
  ('পল্লী দারিদ্র্য বিমোচন ফাউন্ডেশন', 'pdbf'),
  ('সামাজিক উন্নয়ন ফাউন্ডেশন', 'sdf'),
  ('বাংলাদেশ পল্লী উন্নয়ন বোর্ড', 'brdb'),
  ('বিআরডিবি', 'brdb'),
  ('জাতীয় গৃহায়ন কর্তৃপক্ষ', 'national housing authority'),
  ('রাজধানী উন্নয়ন কর্তৃপক্ষ', 'rajuk'),
  ('চট্টগ্রাম উন্নয়ন কর্তৃপক্ষ', 'cda'),
  ('খুলনা উন্নয়ন কর্তৃপক্ষ', 'kda'),
  ('রাজশাহী উন্নয়ন কর্তৃপক্ষ', 'rda rajshahi'),
  ('কক্সবাজার উন্নয়ন কর্তৃপক্ষ', 'coxda'),
];

const _cons = {
  'ক': 'k', 'খ': 'kh', 'গ': 'g', 'ঘ': 'gh', 'ঙ': 'ng', 'চ': 'ch',
  'ছ': 'chh', 'জ': 'j', 'ঝ': 'jh', 'ঞ': 'n', 'ট': 't', 'ঠ': 'th',
  'ড': 'd', 'ঢ': 'dh', 'ণ': 'n', 'ত': 't', 'থ': 'th', 'দ': 'd',
  'ধ': 'dh', 'ন': 'n', 'প': 'p', 'ফ': 'f', 'ব': 'b', 'ভ': 'bh',
  'ম': 'm', 'য': 'j', 'র': 'r', 'ল': 'l', 'শ': 'sh', 'ষ': 'sh',
  'স': 's', 'হ': 'h',
};
const _vow = {
  'অ': 'a', 'আ': 'a', 'ই': 'i', 'ঈ': 'i', 'উ': 'u', 'ঊ': 'u',
  'ঋ': 'ri', 'এ': 'e', 'ঐ': 'oi', 'ও': 'o', 'ঔ': 'ou',
};
const _matra = {
  'া': 'a', 'ি': 'i', 'ী': 'i', 'ু': 'u', 'ূ': 'u', 'ৃ': 'ri',
  'ে': 'e', 'ৈ': 'oi', 'ো': 'o', 'ৌ': 'ou',
};

/// বাংলা লেখাকে ইংরেজি ধ্বনিতে বদলায় (বীমা→bima, বেপজা→bepja)।
String transliterateBn(String s) {
  final chars = s.runes.map(String.fromCharCode).toList();
  String peek(int i, int k) => i + k < chars.length ? chars[i + k] : '';
  final out = StringBuffer();
  var i = 0;
  while (i < chars.length) {
    final c = chars[i];
    // য় ড় ঢ় (য/ড/ঢ + ়)
    if ((c == 'য' || c == 'ড' || c == 'ঢ') && peek(i, 1) == '\u09bc') {
      out.write(c == 'য' ? 'y' : (c == 'ড' ? 'r' : 'rh'));
      final nxt = peek(i, 2);
      if (_matra.containsKey(nxt)) {
        out.write(_matra[nxt]);
        i += 3;
      } else if (nxt == '্') {
        i += 3;
      } else {
        i += 2;
      }
      continue;
    }
    // ক্ষ + কার (সাতক্ষীরা→satkhira), ক্ষ্ম নয় (লক্ষ্মী→lakshmi)
    if (c == 'ক' &&
        peek(i, 1) == '্' &&
        peek(i, 2) == 'ষ' &&
        _matra.containsKey(peek(i, 3)) &&
        peek(i, 4) != 'ম') {
      out.write('kh${_matra[peek(i, 3)]}');
      i += 4;
      continue;
    }
    if (_cons.containsKey(c)) {
      out.write(_cons[c]);
      final nxt = peek(i, 1);
      if (_matra.containsKey(nxt)) {
        out.write(_matra[nxt]);
        i += 2;
      } else if (nxt == '্') {
        i += 2;
      } else if (nxt == 'ং' || nxt == 'ঁ') {
        out.write('a');
        i += 1;
      } else {
        // অন্তর্নিহিত 'অ': পরের ব্যঞ্জনে কার থাকলে বাদ (বেপজা→bepja),
        // নইলে থাকে (সাধারণ→sadharan); শব্দশেষে থাকে না।
        if (_cons.containsKey(nxt)) {
          var nn = peek(i, 2);
          if (nn == '\u09bc') nn = peek(i, 3);
          if (!_matra.containsKey(nn)) out.write('a');
        }
        i += 1;
      }
      continue;
    }
    if (_vow.containsKey(c)) {
      out.write(_vow[c]);
    } else if (c == 'ং') {
      out.write('ng');
    } else if (c == 'ঃ') {
      out.write('h');
    } else if (_matra.containsKey(c)) {
      out.write(_matra[c]);
    } else if (c != '্' && c != 'ঁ') {
      out.write(c.toLowerCase());
    }
    i += 1;
  }
  return out.toString();
}

/// দুই ভাষার লেখাকেই এক ধ্বনিগত রূপে আনে, যাতে বাংলা সার্চ
/// ইংরেজি নামে ও ইংরেজি সার্চ বাংলা নামে মেলে — alias ছাড়াই।
String phoneticKey(String s) {
  var t = transliterateBn(s).toLowerCase();
  t = t.replaceAll(RegExp(r'[^a-z0-9]'), '');
  t = t
      .replaceAll('chh', 'ch')
      .replaceAll('sh', 's')
      .replaceAll('ph', 'f')
      .replaceAll('bh', 'v')
      .replaceAll('w', 'b')
      .replaceAll('z', 'j')
      .replaceAll('x', 'ks');
  t = t.replaceAllMapped(
      RegExp(r'c(?=[aou])'), (_) => 'k');
  t = t.replaceAllMapped(
      RegExp(r'c(?=[ei])'), (_) => 's');
  t = t.replaceAll('c', 'k');
  t = t
      .replaceAll('ou', 'u')
      .replaceAll('oi', 'ai')
      .replaceAll('ee', 'i')
      .replaceAll('oo', 'u')
      .replaceAll('o', 'a');
  // দ্বিত্ব বর্ণ এক করা (কুমিল্লা/Cumilla, office/অফিস)
  t = t.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m.group(1)!);
  t = t.replaceAll('y', '').replaceAll('lh', 'l');
  t = t.replaceAll(RegExp(r'alk$'), 'ak');
  if (t.endsWith('e')) t = t.substring(0, t.length - 1);
  if (t.length > 3 && t.endsWith('h')) t = t.substring(0, t.length - 1);
  return t;
}

bool _tokenMatches(
    String hayPhonetic, String haySkeleton, (String, String) tokenKey) {
  final (p, sk) = tokenKey;
  if (p.isNotEmpty && hayPhonetic.contains(p)) return true;
  return sk.length >= 3 && haySkeleton.contains(sk);
}

/// অটো সিস্টেম: alias + প্রতিষ্ঠানের বাংলা/ইংরেজি নাম +
/// ধ্বনিগত মিল — যেকোনো একটায় মিললেই true।
/// haystack ও query-র key cache থেকে আসে, তাই প্রতি অক্ষরে
/// phonetic/regex হিসাব আর চলে না।
bool matchesSearchAuto(String haystack, String query) {
  if (matchesSearch(haystack, query)) return true;
  final keys = _keysFor(haystack);
  final prepared = _prepareQuery(query);
  final q = prepared.compact;
  for (final (b, e) in _namePairsCompact) {
    if (q.contains(b) && keys.compact.contains(e)) return true;
    if (q.contains(e) && keys.compact.contains(b)) return true;
  }
  if (prepared.tokenKeys.isEmpty) return false;
  return prepared.tokenKeys
      .every((t) => _tokenMatches(keys.phonetic, keys.skeleton, t));
}
