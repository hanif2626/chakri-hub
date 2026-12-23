import 'package:flutter/material.dart';

/// নীতির সংস্করণ। বড় বদল হলে সংখ্যা বাড়াতে হবে — তখন
/// ব্যবহারকারীকে আবার পড়ে সম্মতি দিতে হবে।
const int policyVersion = 1;

/// প্রথমবার অ্যাপ খুললে সব নীতি এক পর্দায়: পড়ে সম্মতি না দিলে
/// ভেতরে ঢোকা যায় না। Profile থেকে আবার পড়া যায় (readOnly)।
class PolicyScreen extends StatefulWidget {
  final bool readOnly;
  final Future<void> Function()? onAccept;
  const PolicyScreen({super.key, this.readOnly = false, this.onAccept});

  @override
  State<PolicyScreen> createState() => _PolicyScreenState();
}

class _PolicyScreenState extends State<PolicyScreen> {
  bool _agreed = false;
  bool _declined = false;

  static const _points = <(IconData, String, String)>[
    (
      Icons.info_outline,
      'সরকারি অ্যাপ নয়',
      'Job Hub কোনো সরকারি অ্যাপ নয় এবং কোনো সরকারি প্রতিষ্ঠানের '
          'সাথে যুক্ত নয়। এটি একটি বেসরকারি সহায়ক অ্যাপ।',
    ),
    (
      Icons.source_outlined,
      'তথ্যের উৎস',
      'সার্কুলারের তথ্য Teletalk AllJobs থেকে নেওয়া হয়। আসল '
          'সার্কুলার ও আবেদন Teletalk-এর ওয়েবসাইটেই হয় — আবেদনের '
          'আগে আসল সার্কুলার PDF দেখে নিন।',
    ),
    (
      Icons.payments_outlined,
      'ফি সেবা',
      'এটি Job Hub-এর সহায়তা সেবা; সরকারি ফি Teletalk-এর '
          'মাধ্যমে জমা হয়। ফি-র টাকা সরাসরি সরকারের কাছে যাচ্ছে না — '
          'Job Hub আপনার হয়ে ফি জমা দিয়ে দেয়।',
    ),
    (
      Icons.phone_android_outlined,
      'প্রোফাইলের তথ্য ফোনেই থাকে',
      'আপনার প্রোফাইল, ডকুমেন্ট ও আবেদনের তথ্য আপনার নিজের '
          'ফোনেই থাকে। Job Hub-এর কোনো সার্ভারে এসব পাঠানো হয় না।',
    ),
    (
      Icons.ads_click_outlined,
      'বিজ্ঞাপন',
      'অ্যাপে বিজ্ঞাপন দেখানো হতে পারে। বিজ্ঞাপন দেখানোর জন্য '
          'Google AdMob কিছু তথ্য (যেমন বিজ্ঞাপন আইডি) ব্যবহার '
          'করতে পারে — বিস্তারিত গোপনীয়তা নীতিতে আছে।',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('নীতি ও শর্তাবলি'),
        automaticallyImplyLeading: widget.readOnly,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                children: [
                  Text(
                    widget.readOnly
                        ? 'Job Hub-এর নীতি ও শর্তাবলি'
                        : 'শুরু করার আগে জেনে নিন',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'নিচের বিষয়গুলো পড়ুন। এগুলো মেনে নিলেই অ্যাপ '
                    'ব্যবহার করা যাবে।',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (final (icon, title, body) in _points)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(icon,
                                color: theme.colorScheme.primary, size: 26),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: theme.textTheme.titleSmall
                                        ?.copyWith(
                                            fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(body,
                                      style: theme.textTheme.bodyMedium),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (!widget.readOnly)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_declined)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'সম্মতি ছাড়া অ্যাপ ব্যবহার করা যাবে না। '
                          'নীতিগুলো মেনে নিলে নিচে টিক দিয়ে শুরু করুন।',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _agreed,
                      onChanged: (v) => setState(() {
                        _agreed = v ?? false;
                        if (_agreed) _declined = false;
                      }),
                      title: const Text(
                          'আমি নীতিগুলো পড়েছি ও সম্মত আছি'),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () =>
                                setState(() => _declined = true),
                            child: const Text('সম্মত নই'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton(
                            onPressed: _agreed
                                ? () async {
                                    await widget.onAccept?.call();
                                  }
                                : null,
                            child: const Text('সম্মতি দিয়ে শুরু করুন'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
