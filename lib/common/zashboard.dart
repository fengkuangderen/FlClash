import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:dio/dio.dart';
import 'package:fl_clash/common/dashboard_url.dart';
import 'package:fl_clash/common/path.dart';
import 'package:fl_clash/common/request.dart';
import 'package:path/path.dart' as p;

const _zashboardDirectoryName = 'zashboard';
const _zashboardArchiveName = 'zashboard.zip';
const _zashboardPreferredPort = 17890;
const _zashboardArchiveUrl =
    'https://github.com/Zephyruso/zashboard/releases/latest/download/dist-cdn-fonts.zip';

const _contentTypes = {
  'html': 'text/html; charset=utf-8',
  'js': 'text/javascript; charset=utf-8',
  'mjs': 'text/javascript; charset=utf-8',
  'css': 'text/css; charset=utf-8',
  'json': 'application/json; charset=utf-8',
  'webmanifest': 'application/manifest+json',
  'map': 'application/json',
  'svg': 'image/svg+xml',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'gif': 'image/gif',
  'webp': 'image/webp',
  'ico': 'image/x-icon',
  'woff': 'font/woff',
  'woff2': 'font/woff2',
  'ttf': 'font/ttf',
  'wasm': 'application/wasm',
  'txt': 'text/plain; charset=utf-8',
};

/// Serves the Zashboard panel from this machine so the browser reaches the
/// Clash API wherever the app runs.
class ZashboardHost {
  ZashboardHost._();

  static final ZashboardHost instance = ZashboardHost._();

  HttpServer? _server;
  Future<HttpServer>? _starting;
  String? _root;

  Future<Uri> panelUri({
    required String controller,
    String secret = '',
  }) async {
    final server = await _ensureServer();
    return Uri.parse(
      zashboardUrl(
        '127.0.0.1:${server.port}',
        controller: controller,
        secret: secret,
      ),
    );
  }

  Future<HttpServer> _ensureServer() async {
    final running = _server;
    if (running != null) {
      return running;
    }
    return _starting ??= _start().whenComplete(() => _starting = null);
  }

  Future<HttpServer> _start() async {
    final root = await _ensureFiles();
    final server = await _bind();
    _root = root.path;
    _server = server;
    server.listen(_serve);
    return server;
  }

  Future<HttpServer> _bind() async {
    try {
      return await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        _zashboardPreferredPort,
      );
    } on SocketException {
      return HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    }
  }

  Future<Directory> _ensureFiles() async {
    final directory = Directory(
      p.join(await appPath.homeDirPath, _zashboardDirectoryName),
    );
    if (await File(p.join(directory.path, 'index.html')).exists()) {
      return directory;
    }
    final response = await request.dio.get<Uint8List>(
      _zashboardArchiveUrl,
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = response.data;
    if (bytes == null || bytes.isEmpty) {
      throw const FormatException('Empty Zashboard archive');
    }
    final archiveFile = File(
      p.join(await appPath.homeDirPath, _zashboardArchiveName),
    );
    await archiveFile.writeAsBytes(bytes, flush: true);
    final staging = Directory('${directory.path}.staging');
    if (await staging.exists()) {
      await staging.delete(recursive: true);
    }
    await staging.create(recursive: true);
    try {
      await _extract(archiveFile.path, staging.path);
    } catch (_) {
      if (await staging.exists()) {
        await staging.delete(recursive: true);
      }
      rethrow;
    } finally {
      if (await archiveFile.exists()) {
        await archiveFile.delete();
      }
    }
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
    await staging.rename(directory.path);
    return directory;
  }

  static Future<void> _extract(String archivePath, String outDir) async {
    final input = InputFileStream(archivePath);
    try {
      final archive = ZipDecoder().decodeStream(input);
      final files = archive.files.where((file) => file.isFile).toList();
      final prefix = _commonDirectoryOf(files.map((file) => file.name));
      for (final file in files) {
        final name = file.name.substring(prefix.length);
        final outPath = _safePath(outDir, name);
        if (outPath == null) {
          continue;
        }
        await Directory(p.dirname(outPath)).create(recursive: true);
        final output = OutputFileStream(outPath);
        try {
          file.writeContent(output);
        } finally {
          await output.close();
        }
      }
    } finally {
      await input.close();
    }
  }

  static String _commonDirectoryOf(Iterable<String> names) {
    String? prefix;
    for (final name in names) {
      final slash = name.indexOf('/');
      if (slash < 0) {
        return '';
      }
      final head = name.substring(0, slash + 1);
      if (prefix == null) {
        prefix = head;
      } else if (prefix != head) {
        return '';
      }
    }
    return prefix ?? '';
  }

  static String? _safePath(String root, String name) {
    final segments = [
      for (final segment in name.split('/'))
        if (segment.isNotEmpty && segment != '.') segment,
    ];
    if (segments.isEmpty ||
        segments.any(
          (segment) =>
              segment == '..' ||
              segment.contains('\\') ||
              segment.contains(':'),
        )) {
      return null;
    }
    return p.joinAll([root, ...segments]);
  }

  void _serve(HttpRequest request) {
    unawaited(
      _handle(request).catchError(
        (Object _) => request.response.close().catchError((Object _) {}),
      ),
    );
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    final root = _root;
    if (root == null) {
      response.statusCode = HttpStatus.serviceUnavailable;
      await response.close();
      return;
    }
    if (request.method != 'GET' && request.method != 'HEAD') {
      response.statusCode = HttpStatus.methodNotAllowed;
      await response.close();
      return;
    }
    final path = request.uri.path;
    final filePath = _safePath(
      root,
      path == '/' || path.isEmpty ? 'index.html' : path,
    );
    final file = filePath == null ? null : File(filePath);
    if (file == null || !await file.exists()) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    final extension = p
        .extension(file.path)
        .replaceFirst('.', '')
        .toLowerCase();
    response.headers.set(
      HttpHeaders.contentTypeHeader,
      _contentTypes[extension] ?? 'application/octet-stream',
    );
    response.headers.set(
      HttpHeaders.cacheControlHeader,
      extension == 'html' ? 'no-cache' : 'max-age=3600',
    );
    response.contentLength = await file.length();
    if (request.method == 'HEAD') {
      await response.close();
      return;
    }
    await response.addStream(file.openRead());
    await response.close();
  }
}
