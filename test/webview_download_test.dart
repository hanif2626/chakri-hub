import 'package:flutter_test/flutter_test.dart';
import 'package:jobhub/services/webview_download.dart';

void main() {
  group('isDownloadUrl', () {
    test('pdf ও download URL ধরে', () {
      expect(
          WebViewDownload.isDownloadUrl(
              'https://ndr.teletalk.com.bd/appcopy.php?download=1'),
          isTrue);
      expect(
          WebViewDownload.isDownloadUrl('https://x.teletalk.com.bd/a/b.pdf'),
          isTrue);
    });

    test('Applicant Copy পেজ নিজে download নয়', () {
      expect(
          WebViewDownload.isDownloadUrl(
              'https://ndr.teletalk.com.bd/appcopy.php'),
          isFalse);
      expect(
          WebViewDownload.isDownloadUrl(
              'https://ndr.teletalk.com.bd/applicantcopy.php'),
          isFalse);
    });
  });

  group('parseMessage', () {
    test('form POST বার্তা ভাঙে', () {
      final parsed = WebViewDownload.parseMessage(
          '{"url":"https://ndr.teletalk.com.bd/appcopy.php",'
          '"method":"post","fields":{"download":"1","user":"PL28"},'
          '"page":"https://ndr.teletalk.com.bd/appcopy.php"}');
      expect(parsed, isNotNull);
      expect(parsed!.method, 'post');
      expect(parsed.fields['download'], '1');
      expect(parsed.fields['user'], 'PL28');
    });

    test('ভুল বার্তায় null', () {
      expect(WebViewDownload.parseMessage('not json'), isNull);
      expect(WebViewDownload.parseMessage('{"url":""}'), isNull);
    });
  });

  test('safeFileName', () {
    expect(WebViewDownload.safeFileName('applicant_copy_PL28TJHW'),
        'applicant_copy_PL28TJHW.pdf');
    expect(WebViewDownload.safeFileName('a/b c'), 'a_b_c.pdf');
    expect(WebViewDownload.safeFileName(''), 'applicant_copy.pdf');
  });

  test('isPdfBytes', () {
    expect(WebViewDownload.isPdfBytes('%PDF-1.4'.codeUnits), isTrue);
    expect(WebViewDownload.isPdfBytes('<html>'.codeUnits), isFalse);
  });

  test('hook শুধু Download বাটন ধরে, মেনু লিংক নয়', () {
    expect(WebViewDownload.hookJs, contains("txt === 'download'"));
    expect(WebViewDownload.hookJs, contains('DownloadFile.postMessage'));
  });
}
