import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/admin_whatsapp_button.dart';

/// আবেদন ফি → সার্ভিসসহ মোট পেমেন্ট।
const feeToTotal = <int, int>{56: 70, 112: 130, 168: 190};

/// TallyPay থেকে পেলে এখানে বসবে:
/// ১) [paymentLink] — সবচেয়ে ভালো পথ। নিজের ফোনের স্ক্রিনের QR
///    নিজের ফোনে scan করা যায় না, কিন্তু লিংকে চাপ দিলেই বিকাশ/
///    রকেট/নগদ অ্যাপ খুলে সরাসরি পেমেন্ট করা যায়।
/// ২) [merchantNumber] — লিংক না চললে নম্বর copy করে অ্যাপে
///    পেমেন্টের বিকল্প পথ।
const paymentLink = '';
const merchantNumber = '';

/// টেলিটক সিম না থাকলে ফি পেমেন্ট স্ক্রিন।
/// প্রধান পথ payment link, QR শুধু অন্য ফোন থেকে scan বা
/// gallery থেকে আপলোডের জন্য।
class PaymentScreen extends StatefulWidget {
  final String orgName;
  final String postTitle;
  final String? applyUrl;
  final String? userId;
  final String? keyword;
  final int? knownFee;

  const PaymentScreen({
    super.key,
    required this.orgName,
    required this.postTitle,
    this.applyUrl,
    this.userId,
    this.keyword,
    this.knownFee,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  late int _fee;

  @override
  void initState() {
    super.initState();
    _fee = feeToTotal.containsKey(widget.knownFee) ? widget.knownFee! : 56;
  }

  int get _total => feeToTotal[_fee]!;

  Future<void> _notifyWhatsApp() async {
    final code = orgCodeFromUrl(widget.applyUrl);
    final keyword = (widget.keyword ?? '').trim();
    final head = [
      if (keyword.isNotEmpty) keyword else if (code.isNotEmpty) code,
      if ((widget.userId ?? '').trim().isNotEmpty) widget.userId!.trim(),
    ].join(' ');
    final text = '${head.isEmpty ? '' : '$head\n'}'
        'পেমেন্ট সম্পন্ন করেছি — মোট ৳$_total (আবেদন ফি ৳$_fee)। '
        'অনুগ্রহ করে ফি জমা দিয়ে জানাবেন।';
    final uri = Uri.parse(
        'https://wa.me/$adminWhatsAppNumber?text=${Uri.encodeComponent(text)}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('ফি পেমেন্ট')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          // হেডার কার্ড
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1565C0), Color(0xFF3949AB)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.work, color: Colors.white, size: 26),
                    SizedBox(width: 8),
                    Text('Job Hub',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold)),
                    Spacer(),
                    Icon(Icons.verified_user,
                        color: Colors.white70, size: 20),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('টেলিটক সিম নেই? কোনো সমস্যা নেই!',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                const Text(
                    'নিচের বাটনে চাপ দিয়েই পেমেন্ট করুন — আবেদন ফি আমরাই জমা দিয়ে দেব।',
                    style: TextStyle(color: Colors.white70, fontSize: 13.5)),
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${widget.orgName} — ${widget.postTitle}'
                    '${(widget.userId ?? '').isNotEmpty ? '\nUser ID: ${widget.userId}' : ''}',
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // ফি বাছাই
          Text('আবেদন ফি বেছে নিন',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final fee in feeToTotal.keys) ...[
                Expanded(
                  child: ChoiceChip(
                    label: SizedBox(
                      width: double.infinity,
                      child: Text('৳$fee',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                    selected: _fee == fee,
                    onSelected: (_) => setState(() => _fee = fee),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
                if (fee != feeToTotal.keys.last) const SizedBox(width: 10),
              ],
            ],
          ),
          const SizedBox(height: 16),

          // মোট টাকা
          Card(
            elevation: 0,
            color: theme.colorScheme.primaryContainer,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _amountRow('আবেদন ফি', '৳$_fee'),
                  const SizedBox(height: 6),
                  _amountRow('সার্ভিস চার্জ', '৳${_total - _fee}'),
                  const Divider(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('মোট পেমেন্ট',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                      Text('৳$_total',
                          style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.primary)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // প্রধান পথ: payment link (নিজের ফোনেই চাপ দিয়ে পেমেন্ট)।
          // নিজের স্ক্রিনের QR নিজের ফোনে scan করা যায় না বলে
          // QR-এর উপর নির্ভর করা যাবে না।
          FilledButton.icon(
            onPressed: paymentLink.isEmpty
                ? null
                : () => launchUrl(Uri.parse(paymentLink),
                    mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.open_in_new),
            label: Text(paymentLink.isEmpty
                ? 'পেমেন্ট লিংক শীঘ্রই আসছে'
                : 'পেমেন্ট করুন — ৳$_total'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              textStyle:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: merchantNumber.isEmpty
                      ? null
                      : () async {
                          await Clipboard.setData(
                              const ClipboardData(text: merchantNumber));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('নম্বর copy হয়েছে')),
                            );
                          }
                        },
                  icon: const Icon(Icons.copy, size: 18),
                  label: Text(merchantNumber.isEmpty
                      ? 'নম্বর শীঘ্রই আসছে'
                      : 'নম্বর copy করুন'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(
                        ClipboardData(text: '$_total'));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('টাকার পরিমাণ copy হয়েছে')),
                      );
                    }
                  },
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  label: Text('৳$_total copy করুন'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // QR জায়গা (TallyPay QR এলে এখানে বসবে) — অন্য ফোন থেকে
          // scan, অথবা screenshot নিয়ে বিকাশ অ্যাপের gallery থেকে আপলোড।
          Center(child: _qrPlaceholder(theme)),
          const SizedBox(height: 10),
          const Center(
            child: Text('Bangla QR — সব অ্যাপ থেকে পেমেন্ট চলবে',
                style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 14),

          // পেমেন্ট মাধ্যম
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _payBadge('বিকাশ', const Color(0xFFE2136E)),
              const SizedBox(width: 10),
              _payBadge('রকেট', const Color(0xFF8C3494)),
              const SizedBox(width: 10),
              _payBadge('নগদ', const Color(0xFFF6921E)),
            ],
          ),
          const SizedBox(height: 20),

          // নির্দেশনা
          Text('কীভাবে পেমেন্ট করবেন',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          _step(1, 'উপরের “পেমেন্ট করুন” বাটনে চাপ দিন — বিকাশ / রকেট / নগদ অ্যাপ নিজে খুলবে'),
          _step(2, 'মোট ৳$_total পেমেন্ট করুন'),
          _step(3,
              'লিংক না চললে: QR-এর screenshot নিয়ে বিকাশ অ্যাপে QR scan → gallery থেকে ছবি দিন, অথবা অন্য ফোন দিয়ে scan করুন (নিজের স্ক্রিন নিজের ফোনে scan হয় না)'),
          _step(4, 'পেমেন্ট শেষে নিচের বাটনে WhatsApp-এ জানান'),
          _step(5, 'ফি জমা হলে User ID ও Password WhatsApp-এ পেয়ে যাবেন'),
          const SizedBox(height: 20),

          FilledButton.icon(
            onPressed: _notifyWhatsApp,
            icon: const Icon(Icons.chat),
            label: const Text('পেমেন্ট করেছি — WhatsApp-এ জানান'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF25D366),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(54),
              textStyle:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 12),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock, size: 15, color: Colors.grey),
              SizedBox(width: 5),
              Text('নিরাপদ পেমেন্ট • ফি জমা না হলে টাকা ফেরত',
                  style: TextStyle(color: Colors.grey, fontSize: 12.5)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _amountRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 14.5)),
        Text(value,
            style:
                const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _qrPlaceholder(ThemeData theme) {
    return Container(
      width: 230,
      height: 230,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.primary, width: 2),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 14,
              offset: const Offset(0, 5)),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.qr_code_2,
              size: 110, color: theme.colorScheme.primary.withValues(alpha: 0.55)),
          const SizedBox(height: 8),
          const Text('QR কোড শীঘ্রই আসছে',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 3),
          const Text('TallyPay Bangla QR',
              style: TextStyle(color: Colors.grey, fontSize: 12.5)),
        ],
      ),
    );
  }

  Widget _payBadge(String name, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(name,
          style: TextStyle(color: color, fontWeight: FontWeight.bold)),
    );
  }

  Widget _step(int n, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: const Color(0xFF1565C0),
            child: Text('$n',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14.5))),
        ],
      ),
    );
  }
}
