import 'dart:convert';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import 'backup_service.dart';
import 'profile_store.dart';

/// Google Drive ব্যাকআপ: ব্যবহারকারীর নিজের Google অ্যাকাউন্টের
/// Drive-এর appDataFolder-এ (শুধু এই অ্যাপই দেখতে পায় এমন গোপন
/// জায়গা) ব্যাকআপ JSON রাখা হয়। আমাদের কোনো সার্ভারে তথ্য যায় না।
///
/// চালু হতে Google Cloud Console-এ Android OAuth client নিবন্ধন
/// লাগে (package com.hanif.jobhub + signing SHA-1) এবং Drive API
/// enable করতে হয়। নিবন্ধন না থাকলে sign-in ব্যর্থ হবে, অ্যাপের
/// বাকি সব আগের মতোই চলবে।
class DriveBackupService {
  final ProfileStore store;
  DriveBackupService(this.store);

  static const _scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const _fileName = 'jobhub-backup.json';

  /// Web OAuth client ID (ঐচ্ছিক)। --dart-define=GOOGLE_SERVER_CLIENT_ID
  /// দিয়ে বসানো যায়; না থাকলেও Android client দিয়ে authorization হয়।
  static const _serverClientId =
      String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID',
          defaultValue:
              '1027434643658-4pm5024tg2pfkbm3kg69rp47h6fm5340.apps.googleusercontent.com');

  static bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(
      serverClientId: _serverClientId.isEmpty ? null : _serverClientId,
    );
    _initialized = true;
  }

  /// ব্যবহারকারী নিজে অ্যাকাউন্ট বাছেন (account picker আসে)।
  Future<GoogleSignInAccount> signIn() async {
    await _ensureInitialized();
    final account =
        await GoogleSignIn.instance.authenticate(scopeHint: [_scope]);
    await store.saveDriveAccountEmail(account.email);
    return account;
  }

  /// আগের সাইন-ইন থাকলে নীরবে ফেরত আনা (UI ছাড়া)।
  /// ব্যর্থ হলে কারণটা ধরে রাখা হয়, যাতে শেষ চেষ্টার ফলাফলে
  /// আসল কারণ দেখা যায় (চুপচাপ হারিয়ে না যায়)।
  Object? _silentSignInError;

  Future<GoogleSignInAccount?> signInSilently() async {
    await _ensureInitialized();
    try {
      final account = await GoogleSignIn.instance
          .attemptLightweightAuthentication();
      if (account == null) {
        _silentSignInError =
            'আগের Google সাইন-ইন পাওয়া যায়নি (অ্যাপ খুলে একবার '
            'Drive ব্যাকআপ বোতামে সাইন-ইন করুন)';
      }
      return account;
    } catch (e) {
      _silentSignInError = e;
      return null;
    }
  }

  Future<void> signOut() async {
    await _ensureInitialized();
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await store.saveDriveAccountEmail(null);
  }

  Future<String> _accessToken(GoogleSignInAccount account,
      {required bool interactive}) async {
    var auth =
        await account.authorizationClient.authorizationForScopes([_scope]);
    if (auth == null) {
      if (!interactive) {
        throw StateError('Drive অনুমতি এখনো দেওয়া হয়নি');
      }
      auth = await account.authorizationClient.authorizeScopes([_scope]);
    }
    return auth.accessToken;
  }

  Future<GoogleSignInAccount> _account({required bool interactive}) async {
    final silent = await signInSilently();
    if (silent != null) return silent;
    if (!interactive) {
      throw StateError(
          'Google অ্যাকাউন্ট সাইন-ইন করা নেই: $_silentSignInError');
    }
    return signIn();
  }

  Map<String, String> _headers(String token) =>
      {'Authorization': 'Bearer $token'};

  /// appDataFolder-এ আগের ব্যাকআপ ফাইলের id (না থাকলে null)।
  Future<String?> _findBackupId(String token) async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'spaces': 'appDataFolder',
      'q': "name='$_fileName'",
      'fields': 'files(id,modifiedTime)',
    });
    final res = await http.get(uri, headers: _headers(token));
    if (res.statusCode != 200) {
      throw StateError('Drive তালিকা পাওয়া যায়নি (${res.statusCode})');
    }
    final files = (jsonDecode(res.body) as Map)['files'] as List? ?? [];
    if (files.isEmpty) return null;
    return (files.first as Map)['id']?.toString();
  }

  /// এখনই ব্যাকআপ: প্রোফাইল + ট্র্যাকার + আবেদন + ডকুমেন্ট
  /// (NID ছবি বাদ — ফাইল ব্যাকআপের একই নিয়ম)।
  /// সফল/ব্যর্থ — দুটোই শেষ চেষ্টা হিসেবে সেভ হয়, যাতে
  /// Settings-এ আসল কারণসহ দেখা যায়; ব্যর্থ হলে error উপরে যায়।
  Future<DateTime> backupNow({bool interactive = true}) async {
    try {
      final at = await _backupNow(interactive: interactive);
      await store.saveDriveBackupAttempt(at, 'সফল ✅');
      return at;
    } catch (e) {
      try {
        final msg = e.toString();
        await store.saveDriveBackupAttempt(DateTime.now(),
            'ব্যর্থ: ${msg.length > 300 ? msg.substring(0, 300) : msg}');
      } catch (_) {}
      rethrow;
    }
  }

  Future<DateTime> _backupNow({required bool interactive}) async {
    final account = await _account(interactive: interactive);
    final token = await _accessToken(account, interactive: interactive);
    final data = await BackupService(store).buildBackupData();
    final body = jsonEncode(data);
    final existingId = await _findBackupId(token);

    final http.Response res;
    if (existingId == null) {
      // multipart create: metadata + content, parents=appDataFolder
      const boundary = 'jobhub-boundary-7d1a';
      final metadata = jsonEncode({
        'name': _fileName,
        'parents': ['appDataFolder'],
      });
      final payload = '--$boundary\r\n'
          'Content-Type: application/json; charset=UTF-8\r\n\r\n'
          '$metadata\r\n'
          '--$boundary\r\n'
          'Content-Type: application/json\r\n\r\n'
          '$body\r\n'
          '--$boundary--';
      res = await http.post(
        Uri.https('www.googleapis.com', '/upload/drive/v3/files',
            {'uploadType': 'multipart'}),
        headers: {
          ..._headers(token),
          'Content-Type': 'multipart/related; boundary=$boundary',
        },
        body: payload,
      );
    } else {
      res = await http.patch(
        Uri.https('www.googleapis.com', '/upload/drive/v3/files/$existingId',
            {'uploadType': 'media'}),
        headers: {..._headers(token), 'Content-Type': 'application/json'},
        body: body,
      );
    }
    if (res.statusCode != 200) {
      throw StateError('Drive ব্যাকআপ হয়নি (${res.statusCode})');
    }
    final now = DateTime.now();
    await store.saveLastDriveBackupAt(now);
    await store.saveDriveAccountEmail(account.email);
    return now;
  }

  /// Drive থেকে ব্যাকআপ ফেরত আনা (additive — বিদ্যমান ডেটা মুছে না)।
  Future<({int applications, int profiles})> restore() async {
    final account = await _account(interactive: true);
    final token = await _accessToken(account, interactive: true);
    final id = await _findBackupId(token);
    if (id == null) {
      throw StateError('এই Google অ্যাকাউন্টে Job Hub ব্যাকআপ পাওয়া যায়নি');
    }
    final res = await http.get(
      Uri.https('www.googleapis.com', '/drive/v3/files/$id',
          {'alt': 'media'}),
      headers: _headers(token),
    );
    if (res.statusCode != 200) {
      throw StateError('Drive থেকে ব্যাকআপ আনা যায়নি (${res.statusCode})');
    }
    final result = await BackupService(store).importFromJson(res.body);
    await store.saveDriveAccountEmail(account.email);
    return result;
  }

  /// অটো ব্যাকআপ চালু থাকলে ও বাছা ব্যবধান (১/৭/৩০ দিন)
  /// পেরোলে নীরবে ব্যাকআপ নেয়। অ্যাপ খোলার সময় ও background
  /// কাজ — দুই জায়গা থেকেই ডাকা হয়।
  /// ফেরত: true = ব্যাকআপ হয়েছে বা এখন due নয়;
  /// false = due ছিল কিন্তু ব্যর্থ (কারণ শেষ চেষ্টায় সেভ হয়েছে,
  /// background কাজ তখন backoff দিয়ে আবার চেষ্টা করবে, আর শেষ
  /// সফল সময় বদলায়নি বলে পরের অ্যাপ খোলাতেও আবার চেষ্টা হবে)।
  Future<bool> autoBackupIfDue() async {
    try {
      if (!await store.driveAutoBackupEnabled()) return true;
      final days = await store.driveAutoBackupIntervalDays();
      final last = await store.lastDriveBackupAt();
      if (last != null &&
          DateTime.now().difference(last) < Duration(days: days)) {
        return true;
      }
      await backupNow(interactive: false);
      return true;
    } catch (_) {
      return false;
    }
  }
}
