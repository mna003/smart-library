import 'dart:io';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

abstract interface class CsvShareAdapter {
  Future<void> share(String path, String filename);
}

class AndroidCsvShareAdapter implements CsvShareAdapter {
  static const _channel = MethodChannel('smart_library/report_share');
  @override
  Future<void> share(String path, String filename) async {
    await _channel.invokeMethod<void>('shareCsv', {
      'path': path,
      'filename': filename,
    });
  }
}

abstract interface class CsvExportApi {
  Future<void> shareCsv({required String filename, required String contents});
}

class CsvExportService implements CsvExportApi {
  CsvExportService({
    CsvShareAdapter? shareAdapter,
    Future<Directory> Function()? tempDirectory,
  }) : _shareAdapter = shareAdapter ?? AndroidCsvShareAdapter(),
       _tempDirectory = tempDirectory ?? getTemporaryDirectory;
  final CsvShareAdapter _shareAdapter;
  final Future<Directory> Function() _tempDirectory;

  @override
  Future<void> shareCsv({
    required String filename,
    required String contents,
  }) async {
    final safeName = filename.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
    final cacheDirectory = await _tempDirectory();
    for (final entry in cacheDirectory.listSync().whereType<File>()) {
      if (!entry.uri.pathSegments.last.startsWith('smart_library_report_')) {
        continue;
      }
      if (DateTime.now().difference(await entry.lastModified()) >
          const Duration(days: 1)) {
        await entry.delete();
      }
    }
    final file = File('${cacheDirectory.path}/$safeName');
    await file.writeAsBytes(utf8.encode(contents), flush: true);
    await _shareAdapter.share(file.path, safeName);
  }
}
