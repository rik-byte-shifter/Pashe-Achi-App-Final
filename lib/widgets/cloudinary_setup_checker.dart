import 'package:flutter/material.dart';
import '../core/app_colors.dart';
import '../services/cloudinary_storage_service.dart';
import '../config/cloudinary_config.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class CloudinarySetupChecker extends StatelessWidget {
  final Widget child;
  
  const CloudinarySetupChecker({Key? key, required this.child}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Check if Cloudinary is properly configured
    if (!CloudinaryStorageService.isConfigured()) {
      return Scaffold(
        backgroundColor: AppColors.surfaceDark,
        body: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.cloud_off,
                size: 80,
                color: Colors.orange,
              ),
              const SizedBox(height: 20),
              
              Text(context.tr('🔧 Cloudinary Setup Required'),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              
              Text(context.tr('Your app needs Cloudinary configured for image storage.\\nDon\'t worry - it\'s completely FREE!'),
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.white70,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 30),
              
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.tr('📋 Quick Setup Steps:'),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    
                    _buildStep('1', 'Go to cloudinary.com and sign up FREE'),
                    _buildStep('2', 'Copy your Cloud Name from dashboard'),
                    _buildStep('3', 'Create upload preset: "pashe_achi_preset"'),
                    _buildStep('4', 'Update lib/config/cloudinary_config.dart'),
                    _buildStep('5', 'Restart the app'),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.check_circle, color: Colors.green, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(context.tr('✅ 25GB storage + 25GB bandwidth FREE forever!'),
                        style: TextStyle(
                          color: Colors.green,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              
              Text(
                'Current config: ${CloudinaryConfig.cloudName}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.white38,
                ),
              ),
            ],
          ),
        ),
      );
    }
    
    return child;
  }
  
  Widget _buildStep(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.orange,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                number,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}