import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'api_client.dart';

/// Service for downloading PDF / CSV files from the backend
/// and sharing them via platform share sheet.
class FileDownloadService {
  /// Download a PDF report and share/open it.
  /// Returns the saved file path on success, or throws on error.
  static Future<String> downloadAndSharePdf(String athleteId) async {
    final response = await ApiClient.getBytes(
      '/api/v1/reports/pdf/$athleteId',
    );

    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response);
    }

    final bytes = response.bodyBytes;
    if (bytes.isEmpty) {
      throw ApiException(500, 'Received empty PDF file');
    }

    // Verify it looks like a PDF (starts with %PDF)
    if (bytes.length >= 4) {
      final header = String.fromCharCodes(bytes.take(4));
      if (header != '%PDF') {
        throw ApiException(500, 'Downloaded file is not a valid PDF');
      }
    }

    final dir = await _getDownloadDirectory();
    final filePath = '${dir.path}/report_$athleteId.pdf';
    final file = File(filePath);
    await file.writeAsBytes(bytes);

    // Share/open the file
    await _shareFile(filePath, 'report_$athleteId.pdf');

    return filePath;
  }

  /// Download the full study CSV and share/open it.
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

    final dir = await _getDownloadDirectory();
    final filePath = '${dir.path}/study_dataset_export.csv';
    final file = File(filePath);
    await file.writeAsBytes(bytes);

    await _shareFile(filePath, 'study_dataset_export.csv');

    return filePath;
  }

  /// Download per-athlete sensor CSV and share/open it.
  static Future<String> downloadAndShareSensorCsv(String athleteId) async {
    final response = await ApiClient.getBytes(
      '/api/v1/reports/sensor-csv/$athleteId',
    );

    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response);
    }

    final bytes = response.bodyBytes;
    if (bytes.isEmpty) {
      throw ApiException(500, 'Received empty CSV file');
    }

    final dir = await _getDownloadDirectory();
    final filePath = '${dir.path}/sensor_data_$athleteId.csv';
    final file = File(filePath);
    await file.writeAsBytes(bytes);

    await _shareFile(filePath, 'sensor_data_$athleteId.csv');

    return filePath;
  }

  /// Get a suitable directory for saving downloads.
  static Future<Directory> _getDownloadDirectory() async {
    if (kIsWeb) {
      throw UnsupportedError('File downloads are not supported on web');
    }
    final dir = await getApplicationDocumentsDirectory();
    final downloadDir = Directory('${dir.path}/psycopia_exports');
    if (!await downloadDir.exists()) {
      await downloadDir.create(recursive: true);
    }
    return downloadDir;
  }

  /// Share/open a downloaded file using the platform share sheet.
  static Future<void> _shareFile(String filePath, String fileName) async {
    if (kIsWeb) return;
    await Share.shareXFiles(
      [XFile(filePath)],
      subject: fileName,
    );
  }
}
