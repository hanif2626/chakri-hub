import '../models/models.dart';

/// নমুনা সার্কুলার — শুধু ইন্টারনেট ও ক্যাশ দুটোই না থাকলে দেখায়,
/// UI-তে "নমুনা" নোটসহ। আসল সার্কুলার Teletalk AllJobs থেকে আসে।
final sampleCirculars = <Circular>[
  Circular(
    id: 'sample-1',
    orgName: 'District Commissioner Office',
    orgNameBn: 'জেলা প্রশাসকের কার্যালয়',
    deadline: DateTime.now().add(const Duration(days: 12)),
    isSample: true,
    designations: const [
      Designation(
        id: 'sample-1a',
        titleBn: 'অফিস সহকারী কাম কম্পিউটার মুদ্রাক্ষরিক',
        titleEn: 'Office Assistant cum Computer Typist',
        vacancy: 5,
        applyUrl: 'https://alljobs.teletalk.com.bd',
        detailsUrl: 'https://alljobs.teletalk.com.bd',
      ),
      Designation(
        id: 'sample-1b',
        titleBn: 'অফিস সহায়ক',
        titleEn: 'Office Support Staff',
        vacancy: 8,
        applyUrl: 'https://alljobs.teletalk.com.bd',
        detailsUrl: 'https://alljobs.teletalk.com.bd',
      ),
    ],
  ),
  Circular(
    id: 'sample-2',
    orgName: 'Directorate General of Food',
    orgNameBn: 'খাদ্য অধিদপ্তর',
    deadline: DateTime.now().add(const Duration(days: 5)),
    isSample: true,
    designations: const [
      Designation(
        id: 'sample-2a',
        titleBn: 'অফিস সহায়ক',
        titleEn: 'Office Support Staff',
        vacancy: 120,
        applyUrl: 'https://alljobs.teletalk.com.bd',
        detailsUrl: 'https://alljobs.teletalk.com.bd',
      ),
      Designation(
        id: 'sample-2b',
        titleBn: 'নিরাপত্তা প্রহরী',
        titleEn: 'Security Guard',
        vacancy: 30,
        applyUrl: 'https://alljobs.teletalk.com.bd',
        detailsUrl: 'https://alljobs.teletalk.com.bd',
      ),
    ],
  ),
  Circular(
    id: 'sample-3',
    orgName: 'Directorate of Primary Education',
    orgNameBn: 'প্রাথমিক শিক্ষা অধিদপ্তর',
    deadline: DateTime.now().add(const Duration(days: 20)),
    isSample: true,
    designations: const [
      Designation(
        id: 'sample-3a',
        titleBn: 'হিসাব সহকারী',
        titleEn: 'Accounts Assistant',
        vacancy: 18,
        applyUrl: 'https://alljobs.teletalk.com.bd',
        detailsUrl: 'https://alljobs.teletalk.com.bd',
      ),
      Designation(
        id: 'sample-3b',
        titleBn: 'কম্পিউটার অপারেটর',
        titleEn: 'Computer Operator',
        vacancy: 4,
        applyUrl: 'https://alljobs.teletalk.com.bd',
        detailsUrl: 'https://alljobs.teletalk.com.bd',
      ),
    ],
  ),
];
