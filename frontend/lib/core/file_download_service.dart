import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'api_client.dart';

/// Production service for downloading PDF / CSV dossiers from FastAPI Cloud,
/// saving a local copy (including Android Downloads when accessible), and
/// opening/sharing via the OS share sheet with explicit MIME types.
class FileDownloadService {
  /// Download a single athlete's PDF report and share/open it.
  static Future<String> downloadAndSharePdf(
    String athleteId, {
    String? patientName,
  }) async {
    final response = await ApiClient.getBytes(
      '/api/v1/reports/pdf/$athleteId',
    );

    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response);
    }

    final bytes = response.bodyBytes;
    _validatePdfBytes(bytes);

    final safeSlug = _slugify(patientName ?? athleteId.substring(0, athleteId.length.clamp(0, 8)));
    final fileName = 'Psycopia_Report_$safeSlug.pdf';
    return _persistAndShare(
      bytes: bytes,
      fileName: fileName,
      mimeType: 'application/pdf',
    );
  }

  /// Download combined multi-patient caseload / study cohort PDF report.
  static Future<String> downloadAndShareCaseloadPdf() async {
    final response = await ApiClient.getBytes(
      '/api/v1/reports/caseload-pdf',
    );

    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response);
    }

    final bytes = response.bodyBytes;
    _validatePdfBytes(bytes);

    final stamp = DateTime.now().toIso8601String().split('T').first;
    final fileName = 'Psycopia_All_Patients_Report_$stamp.pdf';
    return _persistAndShare(
      bytes: bytes,
      fileName: fileName,
      mimeType: 'application/pdf',
    );
  }

  /// Download the full consolidated study CSV for Researcher statistical analysis.
  static Future<String> downloadAndShareStudyCsv() async {
    final response = await ApiClient.getBytes(
      '/api/v1/reports/export/csv',
    );

    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response);
    }

    final bytes = response.bodyBytes;
    if (bytes.isEmpty) {
      throw ApiException(500, 'Received empty CSV file');
    }

    final stamp = DateTime.now().toIso8601String().split('T').first;
    final fileName = 'Psycopia_Study_Dataset_$stamp.csv';
    return _persistAndShare(
      bytes: bytes,
      fileName: fileName,
      mimeType: 'text/csv',
    );
  }

  /// Download per-athlete raw high-frequency BLE sensor stream CSV.
  static Future<String> downloadAndShareSensorCsv(
    String athleteId, {
    String? patientName,
  }) async {
    final response = await ApiClient.getBytes(
      '/api/v1/reports/sensor-csv/$athleteId',
    );

    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response);
    }

    final bytes = response.bodyBytes;
    if (bytes.isEmpty) {
      throw ApiException(500, 'Received empty sensor CSV file');
    }

    final safeSlug = _slugify(patientName ?? athleteId.substring(0, athleteId.length.clamp(0, 8)));
    final fileName = 'Psycopia_Sensor_Stream_$safeSlug.csv';
    return _persistAndShare(
      bytes: bytes,
      fileName: fileName,
      mimeType: 'text/csv',
    );
  }

  static void _validatePdfBytes(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw ApiException(500, 'Received empty PDF file from server');
    }
    if (bytes.length >= 4) {
      final header = String.fromCharCodes(bytes.take(4));
      if (header != '%PDF') {
        throw ApiException(500, 'Server response was not a valid PDF document');
      }
    }
  }

  static String _slugify(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    return cleaned.isEmpty ? 'Athlete' : cleaned;
  }

  static Future<String> _persistAndShare({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    if (kIsWeb) {
      throw UnsupportedError('File downloads are not supported on web');
    }

    // 1. Always write to app's guaranteed writable documents directory for FileProvider sharing
    final appDir = await _getAppExportDirectory();
    final appFilePath = '${appDir.path}/$fileName';
    final appFile = File(appFilePath);
    await appFile.writeAsBytes(bytes, flush: true);

    // 2. On Android, also attempt saving a direct user-visible copy into /storage/emulated/0/Download
    String savedPath = appFilePath;
    if (Platform.isAndroid) {
      try {
        final publicDownloadDir = Directory('/storage/emulated/0/Download');
        if (await publicDownloadDir.exists()) {
          String targetPath = '${publicDownloadDir.path}/$fileName';
          if (await File(targetPath).exists()) {
            final ts = DateTime.now().millisecondsSinceEpoch;
            final dot = fileName.lastIndexOf('.');
            final base = dot > 0 ? fileName.substring(0, dot) : fileName;
            final ext = dot > 0 ? fileName.substring(dot) : '';
            targetPath = '${publicDownloadDir.path}/${base}_$ts$ext';
          }
          await File(targetPath).writeAsBytes(bytes, flush: true);
          savedPath = targetPath;
        }
      } catch (_) {
        // Scoped storage fallback: try Android external app storage directory
        try {
          final extDir = await getExternalStorageDirectory();
          if (extDir != null) {
            final extFile = File('${extDir.path}/$fileName');
            await extFile.writeAsBytes(bytes, flush: true);
            savedPath = extFile.path;
          }
        } catch (_) {}
      }
    }

    // 3. Open system share/viewer sheet with explicit MIME type
    await Share.shareXFiles(
      [
        XFile(
          appFilePath,
          mimeType: mimeType,
          name: fileName,
        ),
      ],
      subject: fileName,
      text: 'Psycopia Rehabilitation Export: $fileName',
    );

    return savedPath;
  }

  static Future<Directory> _getAppExportDirectory() async {
    final dir = await getApplicationDocumentsDirectory();
    final downloadDir = Directory('${dir.path}/psycopia_exports');
    if (!await downloadDir.exists()) {
      await downloadDir.create(recursive: true);
    }
    return downloadDir;
  }
}
