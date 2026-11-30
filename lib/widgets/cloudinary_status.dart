import 'package:flutter/material.dart';
import '../services/cloudinary_storage_service.dart';
import '../config/cloudinary_config.dart';

class CloudinaryStatus extends StatelessWidget {
  const CloudinaryStatus({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    bool isConfigured = CloudinaryStorageService.isConfigured();
    
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isConfigured 
          ? Colors.green.withValues(alpha: 0.1) 
          : Colors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isConfigured 
            ? Colors.green.withValues(alpha: 0.3) 
            : Colors.orange.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isConfigured ? Icons.cloud_done : Icons.cloud_off,
            color: isConfigured ? Colors.green : Colors.orange,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isConfigured 
                    ? '✅ Cloudinary Ready!' 
                    : '⚠️ Cloudinary Setup Needed',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isConfigured ? Colors.green : Colors.orange,
                  ),
                ),
                Text(
                  isConfigured 
                    ? 'Free storage: ${CloudinaryConfig.cloudName}' 
                    : 'Update cloudinary_config.dart with your credentials',
                  style: TextStyle(
                    fontSize: 12,
                    color: isConfigured ? Colors.green[700] : Colors.orange[700],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}