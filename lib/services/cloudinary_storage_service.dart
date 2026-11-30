import 'dart:io';

import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

import '../config/cloudinary_config.dart';
import '../core/di/backend_locator.dart';
import '../core/logger.dart';

class CloudinaryStorageService {
  static String get cloudName => CloudinaryConfig.cloudName;
  static String get uploadPreset => CloudinaryConfig.uploadPreset;

  static CloudinaryPublic? _cloudinary;

  static CloudinaryPublic get cloudinary {
    if (cloudName == 'YOUR_CLOUD_NAME') {
      throw Exception('Cloudinary is not configured. Update CloudinaryConfig.');
    }
    _cloudinary ??= CloudinaryPublic(cloudName, uploadPreset, cache: false);
    return _cloudinary!;
  }

  static bool isConfigured() => cloudName != 'YOUR_CLOUD_NAME' && uploadPreset.isNotEmpty;

  static Future<String?> uploadDangerAlertImage(File imageFile) =>
      _upload(imageFile, CloudinaryConfig.dangerAlertsFolder, 'danger_alerts');

  static Future<String?> uploadProfilePicture(File imageFile) =>
      _upload(imageFile, CloudinaryConfig.profilesFolder, 'profiles');

  static Future<String?> uploadChatImage(File imageFile) =>
      _upload(imageFile, 'pashe_achi/chat', 'chat');

  static Future<String?> _upload(File imageFile, String folder, String publicPrefix) async {
    final user = BackendLocator.instance.authRepository.currentUser;
    if (user == null) {
      appLog('User not authenticated');
      return null;
    }
    final compressed = await _compress(imageFile);
    return _unsignedUpload(compressed, folder, '$publicPrefix/${user.id}_${DateTime.now().millisecondsSinceEpoch}');
  }

  static Future<File> _compress(File imageFile) async {
    try {
      final target = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}pashe_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      final result = await FlutterImageCompress.compressAndGetFile(
        imageFile.absolute.path,
        target.path,
        minWidth: 1280,
        minHeight: 1280,
        quality: 80,
        format: CompressFormat.jpeg,
      );
      return result != null ? File(result.path) : imageFile;
    } catch (error, stack) {
      appLog('Image compression failed; uploading original', error, stack);
      return imageFile;
    }
  }

  static Future<String?> _unsignedUpload(File imageFile, String folder, String publicId) async {
    try {
      final response = await cloudinary.uploadFile(
        CloudinaryFile.fromFile(
          imageFile.path,
          resourceType: CloudinaryResourceType.Image,
          folder: folder,
          publicId: publicId,
        ),
      );
      return response.secureUrl;
    } catch (error, stack) {
      appLog('Unsigned Cloudinary upload failed', error, stack);
      return null;
    }
  }
}
