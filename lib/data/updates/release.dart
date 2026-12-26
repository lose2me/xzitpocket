import 'dart:convert';

import '../../domain/values.dart';
import '../network.dart';

enum ReleaseSource {
  github(
    'GitHub',
    String.fromEnvironment(
      'NEXIO_RELEASE_API',
      defaultValue: 'https://api.github.com/repos/lose2me/xzitpocket/releases',
    ),
  ),
  gitee('Gitee', String.fromEnvironment('NEXIO_GITEE_RELEASE_API'));

  const ReleaseSource(this.label, this.api);
  final String label, api;

  bool allows(Uri uri) {
    if (uri.scheme != 'https' || uri.userInfo.isNotEmpty || uri.port != 443) {
      return false;
    }
    final host = uri.host;
    return switch (this) {
      github => const {
        'github.com',
        'release-assets.githubusercontent.com',
        'objects.githubusercontent.com',
        'github-releases.githubusercontent.com',
      }.contains(host),
      gitee =>
        host == 'gitee.com' ||
            host.endsWith('.gitee.com') ||
            host.endsWith('.giteeusercontent.com'),
    };
  }
}

class ReleaseVersion implements Comparable<ReleaseVersion> {
  ReleaseVersion._(this.tag, this.parts);
  final String tag;
  final List<int> parts;
  bool get beta => parts.length > 3 || _preview.hasMatch(tag);
  String get number => parts.join('.');
  static final _valid = RegExp(
    r'^[vV]?(\d{1,8}(?:\.\d{1,8}){1,3})(?:[-+][A-Za-z0-9.+_-]{1,36})?$',
  );
  static final _preview = RegExp(
    r'-(?:beta|alpha|rc|preview)',
    caseSensitive: false,
  );
  static ReleaseVersion? parse(String tag) {
    final m = _valid.firstMatch(tag.trim());
    return m == null
        ? null
        : ReleaseVersion._(m[0]!, m[1]!.split('.').map(int.parse).toList());
  }

  @override
  int compareTo(ReleaseVersion other) {
    for (var i = 0; i < 4; i++) {
      final diff =
          (parts.elementAtOrNull(i) ?? 0) -
          (other.parts.elementAtOrNull(i) ?? 0);
      if (diff != 0) return diff;
    }
    if (_preview.hasMatch(tag) != _preview.hasMatch(other.tag)) {
      return _preview.hasMatch(tag) ? -1 : 1;
    }
    return 0;
  }
}

List<String> releaseNotes(String body) {
  const headings = {'更新日志', '更新内容', '更新说明', 'changelog', 'release notes'};
  final bullet = RegExp(r'^(?:[-*\u2022\u00b7]|\d+[.、)])\s*');
  return const LineSplitter()
      .convert(
        body.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n'),
      )
      .map(
        (line) => line
            .trim()
            .replaceFirst(RegExp(r'^#+\s*'), '')
            .replaceFirst(bullet, '')
            .replaceAll('**', '')
            .replaceAll('\x60', '')
            .replaceAll(RegExp(r'\s*[\u00b7\u2022\u30fb]\s*'), ' ')
            .trim(),
      )
      .where(
        (line) => line.isNotEmpty && !headings.contains(line.toLowerCase()),
      )
      .toList();
}

class PackageAsset {
  const PackageAsset(this.url, this.size, this.sha256);
  final Uri url;
  final int size;
  final String? sha256;
  static const maxSize = 300 * 1024 * 1024;

  Json toJson() => {
    'browser_download_url': url.toString(),
    'size': size,
    if (sha256 != null) 'digest': 'sha256:$sha256',
  };

  static PackageAsset? read(ReleaseSource source, Json data) {
    final url = Uri.tryParse(data.str('browser_download_url'));
    final size = data.integer('size');
    final digest = data.str('digest');
    if (url == null || !source.allows(url) || size <= 0 || size > maxSize) {
      return null;
    }
    if (digest.isNotEmpty &&
        !RegExp(r'^sha256:[0-9a-fA-F]{64}$').hasMatch(digest)) {
      return null;
    }
    return PackageAsset(
      url,
      size,
      digest.isEmpty ? null : digest.substring(7).toLowerCase(),
    );
  }

  static final _abi = RegExp(
    r'arm64-v8a|armeabi-v7a|x86_64|x86|arm64|armeabi|riscv64',
  );
  static PackageAsset? choose(
    ReleaseSource source,
    List<Json> assets,
    List<String> abis,
  ) {
    if (abis.isEmpty) return null;
    PackageAsset? best;
    var score = abis.length + 1;
    for (final asset in assets) {
      final name = asset.str('name').toLowerCase();
      if (!name.endsWith('.apk') ||
          name.contains('debug') ||
          name.contains('androidtest')) {
        continue;
      }
      final arch = _abi.firstMatch(name)?[0];
      final rank = arch == null
          ? abis.length
          : abis.indexOf(arch == 'arm64' ? 'arm64-v8a' : arch);
      if (rank < 0 || rank >= score) continue;
      final file = read(source, asset);
      if (file == null) continue;
      best = file;
      score = rank;
    }
    return best;
  }
}

class AppRelease {
  const AppRelease(this.version, this.body, this.package);
  final ReleaseVersion version;
  final String body;
  final PackageAsset? package;

  Json toJson() => {
    'tag': version.tag,
    'body': body,
    if (package != null) 'asset': package!.toJson(),
  };
  static AppRelease? cached(ReleaseSource source, Json json) {
    final version = ReleaseVersion.parse(json.str('tag'));
    return version == null
        ? null
        : AppRelease(
            version,
            json.str('body'),
            PackageAsset.read(source, object(json['asset'])),
          );
  }

  static Future<AppRelease?> newest(
    Network net,
    ReleaseSource source,
    bool beta,
    List<String> abis,
  ) async {
    final endpoint = Uri.parse(source.api).replace(
      queryParameters: const {
        'page': '1',
        'per_page': '10',
        'direction': 'desc',
      },
    );
    final response = await net.request(
      endpoint,
      headers: source == ReleaseSource.github
          ? const {'Accept': 'application/vnd.github+json'}
          : const {},
      limit: 2 * 1024 * 1024,
      timeout: const Duration(seconds: 10),
    );
    final items = jsonDecode(response);
    if (items is! List) throw const FormatException('检查更新失败');
    AppRelease? best;
    for (final data in items.whereType<Json>()) {
      if (data.flag('draft')) continue;
      final version = ReleaseVersion.parse(data.str('tag_name'));
      if (version == null ||
          !beta && (version.beta || data.flag('prerelease'))) {
        continue;
      }
      if (best != null && version.compareTo(best.version) <= 0) continue;
      final body = data.str('body');
      best = AppRelease(
        version,
        body.length > 24000 ? body.substring(0, 24000) : body,
        PackageAsset.choose(source, objects(data['assets']), abis),
      );
    }
    return best;
  }
}
