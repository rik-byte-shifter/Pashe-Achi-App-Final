import 'dart:typed_data';

import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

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

  static Future<String?> uploadDangerAlertImage(XFile imageFile) =>
      _upload(imageFile, CloudinaryConfig.dangerAlertsFolder, 'danger_alerts');

  static Future<String?> uploadProfilePicture(XFile imageFile) =>
      _upload(imageFile, CloudinaryConfig.profilesFolder, 'profiles');

  static Future<String?> uploadChatImage(XFile imageFile) =>
      _upload(imageFile, 'pashe_achi/chat', 'chat');

  static Future<String?> _upload(XFile imageFile, String folder, String publicPrefix) async {
    final user = BackendLocator.instance.authRepository.currentUser;
    if (user == null) {
      appLog('User not authenticated');
      return null;
    }
    final original = await imageFile.readAsBytes();
    final bytes = await _compress(original);
    final name = '${user.id}_${DateTime.now().millisecondsSinceEpoch}';
    return _unsignedUpload(bytes, folder, '$publicPrefix/$name', name);
  }

  static Future<Uint8List> _compress(Uint8List original) async {
    try {
      final result = await FlutterImageCompress.compressWithList(
        original,
        minWidth: 1280,
        minHeight: 1280,
        quality: 80,
        format: CompressFormat.jpeg,
      );
      return result.isNotEmpty ? result : original;
    } catch (error, stack) {
      appLog('Image compression failed; uploading original', error, stack);
      return original;
    }
  }

  static Future<String?> _unsignedUpload(Uint8List bytes, String folder, String publicId, String name) async {
    try {
      final response = await cloudinary.uploadFile(
        CloudinaryFile.fromBytesData(
          bytes,
          identifier: '$name.jpg',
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
