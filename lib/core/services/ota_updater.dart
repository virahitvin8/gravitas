import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class OtaReleaseInfo {
  final String tagName;
  final String version;
  final String notes;
  final String? androidApkUrl;
  final String? iosBundleUrl;
  final String releasePageUrl;

  const OtaReleaseInfo({
    required this.tagName,
    required this.version,
    required this.notes,
    required this.androidApkUrl,
    required this.iosBundleUrl,
    required this.releasePageUrl,
  });
}

/// Over-The-Air (OTA) self-updater using GitHub Releases API.
/// Checks for newer releases in-app without requiring manual reinstallation.
class OtaUpdater {
  static const String currentVersion = '1.0.0';
  static const String latestReleaseApi =
      'https://api.github.com/repos/virahitvin8/gravitas/releases/latest';
  static const MethodChannel _otaChannel =
      MethodChannel('com.gravitas.measure/ota_updater');

  /// Fetches latest release metadata; returns null if offline or up-to-date.
  static Future<OtaReleaseInfo?> checkForUpdate() async {
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 6);
      final req = await client.getUrl(Uri.parse(latestReleaseApi));
      req.headers.set('User-Agent', 'Gravitas-OTA');
      final res = await req.close();
      if (res.statusCode != 200) return null;

      final raw = await res.transform(utf8.decoder).join();
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final tag = (json['tag_name'] as String?) ?? '';
      final remoteVer = tag.startsWith('v') ? tag.substring(1) : tag;
      if (!_isNewer(remoteVer, currentVersion)) return null;

      String? apkUrl;
      String? iosUrl;
      final assets = (json['assets'] as List<dynamic>?) ?? const [];
      for (final a in assets) {
        final m = a as Map<String, dynamic>;
        final name = (m['name'] as String?) ?? '';
        final url = m['browser_download_url'] as String?;
        if (name == 'Gravitas.apk' || name.endsWith('.apk')) {
          apkUrl ??= url;
        } else if (name == 'Gravitas-iOS.zip' || name.endsWith('.ipa')) {
          iosUrl ??= url;
        }
      }

      return OtaReleaseInfo(
        tagName: tag,
        version: remoteVer,
        notes: (json['body'] as String?) ?? '',
        androidApkUrl: apkUrl,
        iosBundleUrl: iosUrl,
        releasePageUrl: (json['html_url'] as String?) ??
            'https://github.com/virahitvin8/gravitas/releases',
      );
    } catch (_) {
      return null;
    }
  }

  /// Downloads Gravitas.apk on Android and launches the native in-app installer.
  static Future<bool> downloadAndInstallAndroid(
    String apkUrl, {
    void Function(double progress)? onProgress,
  }) async {
    if (!Platform.isAndroid) return false;
    try {
      final dir = await getTemporaryDirectory();
      final apkFile = File('${dir.path}/Gravitas-update.apk');
      final client = HttpClient();
      final req = await client.getUrl(Uri.parse(apkUrl));
      final res = await req.close();
      if (res.statusCode != 200) return false;

      final total = res.contentLength;
      int received = 0;
      final sink = apkFile.openWrite();
      await for (final chunk in res) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0 && onProgress != null) {
          onProgress(received / total);
        }
      }
      await sink.close();

      final ok = await _otaChannel.invokeMethod<bool>(
        'installApk',
        {'filePath': apkFile.path},
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static bool _isNewer(String remote, String local) {
    final r = remote.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final l = local.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (int i = 0; i < 3; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv > lv) return true;
      if (rv < lv) return false;
    }
    return false;
  }
}
