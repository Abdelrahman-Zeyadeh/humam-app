import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:humam_app/core/data/zip_range_extractor.dart';

void main() {
  late HttpServer server;
  late Directory tempDir;
  late Uint8List zipBytes;
  late String archiveUrl;
  late List<String> requestedRanges;

  setUp(() async {
    ZipRangeExtractor.clearCacheForTesting();
    tempDir = await Directory.systemTemp.createTemp('zip_range_test_');
    requestedRanges = [];

    final archive = Archive();
    for (var i = 1; i <= 12; i++) {
      final content = utf8.encode(
        'QCF-FONT-PAGE-$i-${'DATA' * (600 + i * 25)}',
      );
      archive.addFile(ArchiveFile('p${i.toString().padLeft(3, '0')}.ttf', content.length, content));
    }
    zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final rangeHeader = req.headers.value(HttpHeaders.rangeHeader);
      if (req.method == 'HEAD') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.set(HttpHeaders.contentLengthHeader, zipBytes.length);
        await req.response.close();
        return;
      }

      if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
        requestedRanges.add(rangeHeader);
        final parts = rangeHeader.substring(6).split('-');
        final start = int.parse(parts[0]);
        final end = int.parse(parts[1]).clamp(start, zipBytes.length - 1);
        final slice = zipBytes.sublist(start, end + 1);
        req.response.statusCode = HttpStatus.partialContent;
        req.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/${zipBytes.length}',
        );
        req.response.headers.set(HttpHeaders.contentLengthHeader, slice.length);
        req.response.add(slice);
        await req.response.close();
        return;
      }

      req.response.statusCode = HttpStatus.ok;
      req.response.headers.set(HttpHeaders.contentLengthHeader, zipBytes.length);
      req.response.add(zipBytes);
      await req.response.close();
    });

    archiveUrl = 'http://${server.address.address}:${server.port}/fonts.zip';
  });

  tearDown(() async {
    await server.close(force: true);
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
    ZipRangeExtractor.clearCacheForTesting();
  });

  test('يقرأ Central Directory ويخزن الفهرس محلياً ثم يسترجع أي صفحة بمفردها', () async {
    final dio = Dio();
    final cacheFile = File('${tempDir.path}/index.cd.json');

    final index = await ZipRangeExtractor.loadIndex(
      dio: dio,
      url: archiveUrl,
      cacheFile: cacheFile,
    );

    expect(index.entries.length, 12);
    expect(await cacheFile.exists(), isTrue);

    final entry7 = index.findByBaseName('p007.ttf');
    expect(entry7, isNotNull);

    final outFile = File('${tempDir.path}/out/p007.ttf');
    await ZipRangeExtractor.extractSingleEntry(
      dio: dio,
      url: archiveUrl,
      entry: entry7!,
      destination: outFile,
    );

    expect(await outFile.exists(), isTrue);
    final extracted = await outFile.readAsString();
    expect(extracted.startsWith('QCF-FONT-PAGE-7-'), isTrue);

    // التحقق من استخدام الفهرس المخزّن بدون إعادة الطلب بعد المسح من الذاكرة
    ZipRangeExtractor.clearCacheForTesting();
    final requestsBefore = requestedRanges.length;
    final cachedIndex = await ZipRangeExtractor.loadIndex(
      dio: dio,
      url: archiveUrl,
      cacheFile: cacheFile,
    );
    expect(cachedIndex.entries.length, 12);
    expect(requestedRanges.length, requestsBefore);
  });

  test('التنزيل التدريجي يحفظ كل دفعة فورياً ويحتفظ بما تم تنزيله عند الإيقاف', () async {
    final dio = Dio();
    final index = await ZipRangeExtractor.loadIndex(
      dio: dio,
      url: archiveUrl,
    );

    final outDir = Directory('${tempDir.path}/progressive');
    final cancelToken = CancelToken();
    var writtenCount = 0;

    await ZipRangeExtractor.extractEntriesInBatches(
      dio: dio,
      url: archiveUrl,
      entries: index.entries,
      destinationFor: (e) => File('${outDir.path}/${e.name}'),
      cancelToken: cancelToken,
      // إجبار دفعات صغيرة جداً حتى يتحفّز التوقف في المنتصف
      maxBatchBytes: 600,
      maxBatchGapBytes: 0,
      onEntryWritten: (entry) async {
        writtenCount++;
        if (writtenCount == 4) {
          cancelToken.cancel('user paused');
        }
      },
    );

    expect(writtenCount, 4);
    for (var i = 1; i <= 4; i++) {
      final f = File('${outDir.path}/p${i.toString().padLeft(3, '0')}.ttf');
      expect(await f.exists(), isTrue);
    }
    expect(
      await File('${outDir.path}/p012.ttf').exists(),
      isFalse,
    );
  });
}
