import 'dart:io';
import 'package:flutter/material.dart';
import '../../core/app_colors.dart';
import '../../core/di/backend_locator.dart';
import '../../core/network/api_error.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/ai/ai_consent.dart';
import '../../services/auth_service.dart';
import '../../services/cloudinary_storage_service.dart';
import '../../services/notification_service.dart';
import '../../services/stealth_sos_service.dart';
import '../../services/user_service.dart';
import '../auth/login_screen.dart';
import '../../core/locale_controller.dart';
import 'ai_privacy_screen.dart';
import 'impact_screen.dart';
import 'update_profile_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final UserService _userService = UserService();
  final AuthService _authService = AuthService();
  bool _isUploadingImage = false;

  Stream<Map<String, dynamic>> getUserData() async* {
    final user = BackendLocator.instance.authRepository.currentUser;
    if (user == null) return;
    try {
      yield await BackendLocator.instance.apiClient.get<Map<String, dynamic>>('/users/me');
    } catch (_) {
      yield <String, dynamic>{
        'name': user.displayName,
        'email': user.email ?? '',
      };
    }
  }

  Future<void> _changeProfileImage(ImageSource source) async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(source: source, imageQuality: 75);
    if (xFile == null) return;

    setState(() => _isUploadingImage = true);
    try {
      final imageUrl = await CloudinaryStorageService.uploadProfilePicture(File(xFile.path));
      if (imageUrl == null) {
        Fluttertoast.showToast(msg: context.tr('Failed to upload profile image'));
        return;
      }

      await _userService.updateUserProfile(photoUrl: imageUrl);
      Fluttertoast.showToast(msg: context.tr('Profile photo updated'));
    } catch (e) {
      Fluttertoast.showToast(msg: 'Photo update failed: $e');
    } finally {
      if (mounted) {
        setState(() => _isUploadingImage = false);
      }
    }
  }

  Future<void> _showPhotoPicker() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera),
                title: Text(context.tr('Take photo')),
                onTap: () {
                  Navigator.pop(context);
                  _changeProfileImage(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: Text(context.tr('Choose from gallery')),
                onTap: () {
                  Navigator.pop(context);
                  _changeProfileImage(ImageSource.gallery);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showChangePasswordDialog() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(context.tr('Change Password')),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: currentCtrl,
                      obscureText: true,
                      decoration: InputDecoration(labelText: context.tr('Current password')),
                      validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                    ),
                    TextFormField(
                      controller: newCtrl,
                      obscureText: true,
                      decoration: InputDecoration(labelText: context.tr('New password')),
                      validator: (v) {
                        if (v == null || v.isEmpty) return 'Required';
                        if (v.length < 6) return 'At least 6 characters';
                        return null;
                      },
                    ),
                    TextFormField(
                      controller: confirmCtrl,
                      obscureText: true,
                      decoration: InputDecoration(labelText: context.tr('Confirm new password')),
                      validator: (v) {
                        if (v == null || v.isEmpty) return 'Required';
                        if (v != newCtrl.text) return 'Passwords do not match';
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogContext),
                  child: Text(context.tr('Cancel')),
                ),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setDialogState(() => saving = true);
                          try {
                            await _authService.updatePassword(currentCtrl.text, newCtrl.text);
                            if (mounted) Navigator.pop(dialogContext);
                            Fluttertoast.showToast(msg: context.tr('Password updated'));
                          } on ApiException catch (e) {
                            Fluttertoast.showToast(msg: 'Failed: ${e.message}');
                          } catch (e) {
                            Fluttertoast.showToast(msg: 'Failed: $e');
                          } finally {
                            if (mounted) {
                              setDialogState(() => saving = false);
                            }
                          }
                        },
                  child: saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(context.tr('Update')),
                ),
              ],
            );
          },
        );
      },
    );
    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
  }

  Future<void> _showSettingsDialog(Map<String, dynamic> userData) async {
    final hostContext = context;
    final prefs = await SharedPreferences.getInstance();
    await AiConsent.instance.load();
    final existingPrefs = Map<String, dynamic>.from(
      (userData['preferences'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    );
    bool alertsEnabled =
        (existingPrefs['alertsEnabled'] as bool?) ??
        prefs.getBool('alertsEnabled') ??
        true;
    bool silentSosMode =
        (existingPrefs['silentSosMode'] as bool?) ??
        prefs.getBool('silentSosMode') ??
        false;
    String locationSharingMode =
        (existingPrefs['locationSharingMode'] as String?) ??
        prefs.getString('locationSharingMode') ??
        'sos_only';
    bool stealthShakeSosEnabled =
        prefs.getBool('stealthShakeSosEnabled') ??
        (existingPrefs['stealthShakeSosEnabled'] as bool?) ??
        false;
    bool fallDetectEnabled =
        AiConsent.instance.fallDetect || AiConsent.instance.smartStealth;
    bool savingAlerts = false;
    bool savingSilent = false;
    bool savingLocation = false;
    bool savingStealth = false;
    bool savingFall = false;
    String? saveError;

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> persistPrefs(Map<String, dynamic> updatedPrefs) async {
              await prefs.setBool('alertsEnabled', alertsEnabled);
              await prefs.setBool('silentSosMode', silentSosMode);
              await prefs.setString('locationSharingMode', locationSharingMode);
              await prefs.setBool('stealthShakeSosEnabled', stealthShakeSosEnabled);
              await _userService.updateUserProfile(preferences: updatedPrefs);
            }

            return AlertDialog(
              title: Text(context.tr('Settings')),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  ListTile(
                    title: Text(context.tr('AI & privacy')),
                    subtitle: Text(context.tr('Optional on-device helpers')),
                    onTap: () {
                      Navigator.of(dialogContext).pop();
                      Navigator.of(hostContext).push(
                        MaterialPageRoute(builder: (_) => const AiPrivacyScreen()),
                      );
                    },
                  ),
                  ListTile(
                    title: Text(context.tr('Impact')),
                    subtitle: Text(context.tr('Anonymous weekly report counts')),
                    onTap: () {
                      Navigator.of(dialogContext).pop();
                      Navigator.of(hostContext).push(
                        MaterialPageRoute(builder: (_) => const ImpactScreen()),
                      );
                    },
                  ),
                  ListTile(
                    title: Text(context.tr('Language')),
                    subtitle: Text(LocaleController.instance.languageCode == 'bn' ? 'বাংলা' : 'English'),
                    onTap: () async {
                      await LocaleController.instance.toggle();
                      setDialogState(() {});
                      if (mounted) setState(() {});
                    },
                  ),
                  SwitchListTile(
                    value: alertsEnabled,
                    title: Text(context.tr('Emergency alert notifications')),
                    secondary: savingAlerts
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                    onChanged: (value) async {
                      setDialogState(() {
                        savingAlerts = true;
                        saveError = null;
                        alertsEnabled = value;
                      });
                      final updatedPrefs = {
                        ...existingPrefs,
                        'alertsEnabled': alertsEnabled,
                        'silentSosMode': silentSosMode,
                        'locationSharingMode': locationSharingMode,
                        'stealthShakeSosEnabled': stealthShakeSosEnabled,
                      };
                      try {
                        await persistPrefs(updatedPrefs);
                        if (value) {
                          await NotificationService.subscribeToTopic('general_alerts');
                        } else {
                          await NotificationService.unsubscribeFromTopic('general_alerts');
                        }
                      } catch (e) {
                        setDialogState(() {
                          saveError = 'Saved locally (server sync failed).';
                        });
                      } finally {
                        setDialogState(() => savingAlerts = false);
                      }
                    },
                  ),
                  SwitchListTile(
                    value: silentSosMode,
                    title: Text(context.tr('Silent SOS mode')),
                    subtitle: Text(context.tr('No alert sound when SOS is sent')),
                    secondary: savingSilent
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                    onChanged: (value) async {
                      setDialogState(() {
                        savingSilent = true;
                        saveError = null;
                        silentSosMode = value;
                      });
                      final updatedPrefs = {
                        ...existingPrefs,
                        'alertsEnabled': alertsEnabled,
                        'silentSosMode': silentSosMode,
                        'locationSharingMode': locationSharingMode,
                        'stealthShakeSosEnabled': stealthShakeSosEnabled,
                      };
                      try {
                        await persistPrefs(updatedPrefs);
                      } catch (e) {
                        setDialogState(() {
                          saveError = 'Saved locally (server sync failed).';
                        });
                      } finally {
                        setDialogState(() => savingSilent = false);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(context.tr('Location sharing mode'),
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: locationSharingMode,
                          items: [
                            DropdownMenuItem(value: 'always', child: Text(context.tr('Always'), overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'sos_only', child: Text(context.tr('Only during SOS'), overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'off', child: Text(context.tr('Off'), overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (value) async {
                            if (value == null) return;
                            setDialogState(() {
                              savingLocation = true;
                              saveError = null;
                              locationSharingMode = value;
                            });
                            final updatedPrefs = {
                              ...existingPrefs,
                              'alertsEnabled': alertsEnabled,
                              'silentSosMode': silentSosMode,
                              'locationSharingMode': locationSharingMode,
                              'stealthShakeSosEnabled': stealthShakeSosEnabled,
                            };
                            try {
                              await persistPrefs(updatedPrefs);
                            } catch (e) {
                              setDialogState(() {
                                saveError = 'Saved locally (server sync failed).';
                              });
                            } finally {
                              setDialogState(() => savingLocation = false);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    value: stealthShakeSosEnabled,
                    title: Text(context.tr('Stealth SOS shake trigger')),
                    subtitle: Text(context.tr('Triple-shake hard in 2s to trigger SOS silently (cooldown: 20s, app open)'),
                    ),
                    secondary: savingStealth
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                    onChanged: (value) async {
                      setDialogState(() {
                        savingStealth = true;
                        saveError = null;
                        stealthShakeSosEnabled = value;
                      });
                      await prefs.setBool('stealthShakeSosEnabled', stealthShakeSosEnabled);
                      await StealthSosService.instance.refreshFromPreferences();
                      final updatedPrefs = {
                        ...existingPrefs,
                        'alertsEnabled': alertsEnabled,
                        'silentSosMode': silentSosMode,
                        'locationSharingMode': locationSharingMode,
                        'stealthShakeSosEnabled': stealthShakeSosEnabled,
                      };
                      try {
                        await persistPrefs(updatedPrefs);
                        existingPrefs['stealthShakeSosEnabled'] = stealthShakeSosEnabled;
                      } catch (e) {
                        setDialogState(() {
                          saveError = 'Saved locally (server sync failed).';
                        });
                      } finally {
                        setDialogState(() => savingStealth = false);
                      }
                    },
                  ),
                  SwitchListTile(
                    value: fallDetectEnabled,
                    title: Text(context.tr('Fall & drop detection (ML + sensors)')),
                    subtitle: Text(context.tr('Uses accelerometer, gyroscope & gesture.tflite to check if you are OK after a drop or crash')),
                    secondary: savingFall
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                    onChanged: (value) async {
                      setDialogState(() {
                        savingFall = true;
                        fallDetectEnabled = value;
                      });
                      await prefs.setBool('ai_consent_fallDetect', value);
                      await prefs.setBool('ai_consent_smartStealth', value);
                      await AiConsent.instance.load();
                      await StealthSosService.instance.refreshFromPreferences();
                      setDialogState(() => savingFall = false);
                    },
                  ),
                  if (savingLocation)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  if (saveError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        saveError!,
                        style: const TextStyle(color: AppColors.neonPink),
                      ),
                    ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () async {
                      try {
                        await NotificationService.testNotificationSound();
                        if (hostContext.mounted) {
                          ScaffoldMessenger.of(hostContext).showSnackBar(
                            SnackBar(
                              content: Text(context.tr('🔔 Notification sound test played')),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        }
                      } catch (e) {
                        if (hostContext.mounted) {
                          ScaffoldMessenger.of(hostContext).showSnackBar(
                            SnackBar(
                              content: Text('❌ Sound test failed: $e'),
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.volume_up),
                    label: Text(context.tr('Test Notification Sound')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue.shade100,
                      foregroundColor: Colors.blue.shade800,
                    ),
                  ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(context.tr('Close')),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showInfoDialog() {
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(context.tr('Information')),
          content: Text(context.tr('Pashe Achi helps users send SOS alerts, report danger areas, and stay connected with emergency contacts.'),
          ),
        );
      },
    );
  }

  void _showLogoutDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(context.tr('Logout')),
          content: Text(context.tr('Are you sure you want to logout?')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(context.tr('Cancel')),
            ),
            TextButton(
              onPressed: () async {
                await _authService.signOut();
                if (!mounted) return;
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => LoginScreen()),
                  (route) => false,
                );
              },
              child: Text(context.tr('Logout')),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = BackendLocator.instance.authRepository.currentUser;

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceDark,
        elevation: 0,
        title: Text(
          context.tr('Profile'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined, color: AppColors.skyAqua),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const UpdateProfileScreen()),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: StreamBuilder<Map<String, dynamic>>(
              stream: getUserData(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: AppColors.skyAqua));
                }
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}', style: const TextStyle(color: Colors.white70)));
                }
                final userData = snapshot.data ?? <String, dynamic>{};
                final name = (userData['display_name'] as String?) ??
                    (userData['name'] as String?) ??
                    (currentUser?.displayName ?? 'User');
                final email = (userData['email'] as String?) ??
                    (currentUser?.email ?? 'No email');
                final imageUrl =
                    (userData['photo_url'] as String?) ??
                    (userData['photoUrl'] as String?) ??
                    (userData['profileImage'] as String?);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Profile Header Card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [AppColors.surfaceDark, AppColors.surfaceCard],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Center(
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: 124,
                                  height: 124,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: AppColors.primaryGradient,
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.electricSapphire.withValues(alpha: 0.4),
                                        blurRadius: 18,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                ),
                                CircleAvatar(
                                  radius: 58,
                                  backgroundColor: AppColors.surfaceDark,
                                  backgroundImage: (imageUrl != null && imageUrl.isNotEmpty)
                                      ? NetworkImage(imageUrl)
                                      : null,
                                  child: (imageUrl == null || imageUrl.isEmpty)
                                      ? Text(
                                          name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                          style: const TextStyle(fontSize: 44, fontWeight: FontWeight.bold, color: Colors.white),
                                        )
                                      : null,
                                ),
                                Positioned(
                                  bottom: 0,
                                  right: 0,
                                  child: GestureDetector(
                                    onTap: _isUploadingImage ? null : _showPhotoPicker,
                                    child: Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        gradient: AppColors.sosGradient,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: AppColors.backgroundDark, width: 2),
                                      ),
                                      child: _isUploadingImage
                                          ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : const Icon(Icons.camera_alt, color: Colors.white, size: 16),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            email,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppColors.skyAqua.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.skyAqua.withValues(alpha: 0.4)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.verified_user_rounded, color: AppColors.skyAqua, size: 14),
                                const SizedBox(width: 6),
                                Text(
                                  context.tr('Verified Citizen · Pashe Achi'),
                                  style: const TextStyle(color: AppColors.skyAqua, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      context.tr('Account & Safety Settings'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _ProfileOption(
                      icon: Icons.tune_rounded,
                      title: context.tr('Settings'),
                      color: AppColors.skyAqua,
                      onPressed: () => _showSettingsDialog(userData),
                    ),
                    _ProfileOption(
                      icon: Icons.lock_outline_rounded,
                      title: context.tr('Change Password'),
                      color: AppColors.electricSapphire,
                      onPressed: _showChangePasswordDialog,
                    ),
                    _ProfileOption(
                      icon: Icons.info_outline_rounded,
                      title: context.tr('Information'),
                      color: AppColors.raspberryPlum,
                      onPressed: _showInfoDialog,
                    ),
                    const SizedBox(height: 24),
                    Container(
                      width: double.infinity,
                      height: 50,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.neonPink.withValues(alpha: 0.5)),
                      ),
                      child: TextButton.icon(
                        onPressed: _showLogoutDialog,
                        icon: const Icon(Icons.logout_rounded, color: AppColors.neonPink),
                        label: Text(
                          context.tr('Logout'),
                          style: const TextStyle(color: AppColors.neonPink, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 80),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback onPressed;

  const _ProfileOption({
    required this.icon,
    required this.title,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ),
                const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.white38),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
