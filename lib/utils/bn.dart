/// বাংলা সংখ্যায় রূপান্তর।
String bnNum(Object? value) {
  const digits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
  return value
      .toString()
      .split('')
      .map((c) => (c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57)
          ? digits[c.codeUnitAt(0) - 48]
          : c)
      .join();
}

String bnDate(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return bnNum('${two(d.day)}/${two(d.month)}/${d.year}');
}
