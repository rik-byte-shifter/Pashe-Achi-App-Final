import 'package:flutter/material.dart';
import '../../core/app_colors.dart';
import '../../core/di/backend_locator.dart';
import '../../core/form_validators.dart';
import '../../core/models/geo_types.dart';
import 'package:geolocator/geolocator.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/cloudinary_storage_service.dart';
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb, Uint8List;
import '../../models/danger_alert.dart';
import '../../models/chat_contact.dart';
import '../../services/danger_alert_service.dart';
import '../../services/chat_service.dart';
import '../../services/synthetic_data_service.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:latlong2/latlong.dart';
import '../../widgets/osm_map_widget.dart';
import '../../views/chat/chat_thread_screen.dart';
import '../../core/feature_flags.dart';
import '../../core/logger.dart';
import '../../services/ai/ai_consent.dart';
import '../../services/ai/alert_ai.dart';
import '../../services/ai/gemini_tools.dart';
import '../../services/ai/moderation.dart';
import '../../services/ai/on_device/disaster_vision_classifier.dart';
import '../../services/ai/rules_classifier.dart';
import '../../services/ai/assistant_context.dart';
import 'assistant_screen.dart';
import 'sos_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class DangerAlertScreen extends StatefulWidget {
  DangerAlertScreen({Key? key}) : super(key: key);

  @override
  _DangerAlertScreenState createState() => _DangerAlertScreenState();
}

class _DangerAlertScreenState extends State<DangerAlertScreen> with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final DangerAlertService _alertService = DangerAlertService();
  final ChatService _chatService = ChatService();
  
  // Form fields
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  
  String _alertType = 'Robbery';
  String? _depth;
  bool _anonymous = false;
  int _severity = 3;
  XFile? _imageFile;
  Uint8List? _imageBytes;
  bool _isLoading = false;
  Position? _currentPosition;
  TabController? _tabController;
  DateTime _selectedDate = DateTime.now();
  String _selectedRange = 'Week';
  AlertSuggestion? _suggestion;
  bool _suggestionDismissed = false;
  Timer? _classifyTimer;
  final List<String> _rangeOptions = const ['Day', 'Week', 'Month', 'All'];
  
  // Animation controllers for circular progress
  late AnimationController _reportProgressController;
  late AnimationController _viewProgressController;
  late Animation<double> _reportProgressAnimation;
  late Animation<double> _viewProgressAnimation;
  
  final List<String> _alertTypes = List<String>.from(kAlertTypes);
  static const _depthOptions = <(String, String)>[
    ('dry', 'Dry / শুকনো'),
    ('ankle', 'Ankle / গোড়ালি সমান'),
    ('knee', 'Knee / হাঁটু সমান'),
    ('waist', 'Waist / কোমর সমান'),
    ('impassable', 'Impassable / চলাচল অযোগ্য'),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _getCurrentLocation();
    _titleController.addListener(_scheduleClassify);
    _descriptionController.addListener(_scheduleClassify);
    
    // Initialize animation controllers for circular progress
    _reportProgressController = AnimationController(
      vsync: this,
      duration: Duration(seconds: 5),
    )..repeat();
    
    _viewProgressController = AnimationController(
      vsync: this,
      duration: Duration(seconds: 5),
    )..repeat();
    
    // Create tween animations for smooth progress animation
    _reportProgressAnimation = Tween<double>(
      begin: 0.65,
      end: 0.85,
    ).animate(
      CurvedAnimation(
        parent: _reportProgressController,
        curve: Curves.easeInOut,
      ),
    );
    
    _viewProgressAnimation = Tween<double>(
      begin: 0.70,
      end: 0.90,
    ).animate(
      CurvedAnimation(
        parent: _viewProgressController,
        curve: Curves.easeInOut,
      ),
    );
  }

  bool get _showAssist =>
      FeatureFlags.instance.aiAlertAssist || AiConsent.instance.alertAssist;

  void _scheduleClassify() {
    _classifyTimer?.cancel();
    if (!_showAssist) return;
    _classifyTimer = Timer(const Duration(milliseconds: 250), () {
      final text = '${_titleController.text} ${_descriptionController.text}'.trim();
      if (!mounted) return;
      if (text.isEmpty) {
        setState(() => _suggestion = null);
        return;
      }
      final suggestion = AlertAi.instance.suggest(text);
      final useful = suggestion.alertType != 'Other';
      setState(() {
        _suggestion = useful ? suggestion : null;
        if (useful) {
          _suggestionDismissed = false;
          // Auto-fill type/severity so the change is obvious while typing.
          if (_alertTypes.contains(suggestion.alertType)) {
            _alertType = suggestion.alertType;
            _severity = suggestion.severity;
            if (_alertType != 'Waterlogging') _depth = null;
          }
        }
      });
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _classifyTimer?.cancel();
    _descriptionController.dispose();
    _locationController.dispose();
    _tabController?.dispose();
    _reportProgressController.dispose();
    _viewProgressController.dispose();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        Fluttertoast.showToast(msg: context.tr('Location services are disabled'));
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          Fluttertoast.showToast(msg: context.tr('Location permissions are denied'));
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        Fluttertoast.showToast(
            msg: context.tr('Location permissions are permanently denied, we cannot request permissions.'));
        return;
      }

      Position position = await Geolocator.getCurrentPosition();
      if (mounted) {
        setState(() {
          _currentPosition = position;
          _locationController.text = 'Current Location';
        });
      }
    } catch (e) {
      appLog('Error getting location: $e');
      Fluttertoast.showToast(msg: 'Could not get location: $e');
    }
  }

  Future<void> _pickImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.camera);

    if (image != null && mounted) {
      final previewBytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() {
        _imageFile = image;
        _imageBytes = previewBytes;
      });
      try {
        var labelNames = <String>[];
        if (!kIsWeb) {
          final labeler = ImageLabeler(options: ImageLabelerOptions(confidenceThreshold: 0.6));
          final labels = await labeler.processImage(InputImage.fromFilePath(image.path));
          await labeler.close();
          labelNames = labels.map((label) => label.label).toList();
        }

        // On-device flood depth / road-hazard triage before upload.
        if (AiConsent.instance.alertAssist || FeatureFlags.instance.aiAlertAssist) {
          final bytes = previewBytes;
          final rgb = DisasterVisionClassifier.rgbFromBytesResized(bytes);
          final vision = await DisasterVisionClassifier.instance.classifyRgb(
            rgb,
            mlKitLabels: labelNames,
          );
          if (mounted && vision.confidence >= 0.35) {
            setState(() {
              if (_alertTypes.contains(vision.hazard)) {
                _alertType = vision.hazard;
              }
              final isFloodish = vision.hazard == 'Waterlogging' ||
                  ((vision.depthScores['knee'] ?? 0) > 0.4) ||
                  ((vision.depthScores['waist'] ?? 0) > 0.4) ||
                  ((vision.depthScores['impassable'] ?? 0) > 0.4);
              if (isFloodish && vision.hazard == 'Waterlogging') {
                _depth = vision.depth == 'impassable' ? 'impassable' : vision.depth;
              } else if (vision.hazard == 'Waterlogging') {
                _depth = vision.depth;
              } else {
                _depth = null;
              }
              _severity = vision.severity;
              if (_alertType == 'Live Wire' && _severity < 4) _severity = 4;
            });
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(
                  'On-device triage (${vision.source}): ${vision.hazard}'
                  '${_depth != null ? ' · depth $_depth' : ''} · severity $_severity',
                ),
              ));
            }
          }
        }

        final ok = photoLooksPlausible(
          alertType: _alertType,
          labels: labelNames,
        );
        if (!ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.tr('This photo doesn\'t seem to match the alert type. You can still post it.')),
          ));
        }
        final described = await describePhoto(image.path, _alertType);
        if (described != null && mounted && described['graphic'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.tr('This photo may be graphic. You can still choose not to post it.')),
          ));
        }
      } catch (error, stack) {
        appLog('Photo labels unavailable', error, stack);
      }
    }
  }

  Future<String?> _uploadImage() async {
    if (_imageFile == null) return null;

    try {
      return await CloudinaryStorageService.uploadDangerAlertImage(_imageFile!);
    } catch (e) {
      appLog('Error uploading image: $e');
      return null;
    }
  }

  void _showLocationMap() {
    if (_currentPosition == null) {
      Fluttertoast.showToast(msg: context.tr('Location not available'));
      return;
    }

    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: AppColors.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          height: 400,
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(context.tr('Select Location'),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              Expanded(
                child: OSMMapWidget(
                  initialCenter: LatLng(
                    _currentPosition!.latitude,
                    _currentPosition!.longitude,
                  ),
                  initialZoom: 15.0,
                  showUserLocation: true,
                  onTap: (LatLng point) {
                    setState(() {
                      _currentPosition = Position(
                        latitude: point.latitude,
                        longitude: point.longitude,
                        timestamp: DateTime.now(),
                        accuracy: 0,
                        altitude: 0,
                        altitudeAccuracy: 0,
                        heading: 0,
                        headingAccuracy: 0,
                        speed: 0,
                        speedAccuracy: 0,
                      );
                      _locationController.text = 'Selected Location';
                    });
                    Navigator.pop(context);
                    Fluttertoast.showToast(msg: context.tr('Location updated'));
                  },
                ),
              ),
              Text(context.tr('Tap on the map to select a location'),
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submitAlert() async {
    if (_formKey.currentState!.validate()) {
      if (_currentPosition == null) {
        Fluttertoast.showToast(msg: context.tr('Location is required'));
        return;
      }

      setState(() {
        _isLoading = true;
      });

      try {
        final moderation = moderateText('${_titleController.text} ${_descriptionController.text}');
        if (moderation.held) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Please remove: ${moderation.reasons.join(', ')}. Do not post phone or ID numbers.'),
          ));
          setState(() => _isLoading = false);
          return;
        }
        String? imageUrl;
        if (_imageFile != null) {
          imageUrl = await _uploadImage();
        }

        var severity = _severity;
        if (_alertType == 'Live Wire' && severity < 4) severity = 4;
        await _alertService.createDangerAlert(
          title: _titleController.text,
          description: _descriptionController.text,
          location: GeoPoint(_currentPosition!.latitude, _currentPosition!.longitude),
          locationName: _locationController.text,
          alertType: _alertType,
          severity: severity,
          imageUrl: imageUrl,
          depth: _alertType == 'Waterlogging' ? (_depth ?? 'ankle') : null,
          anonymous: _anonymous,
        );

        // Clear form
        _titleController.clear();
        _descriptionController.clear();
        if (mounted) {
          setState(() {
            _imageFile = null;
            _severity = 3;
            _alertType = 'Robbery';
            _depth = null;
            _isLoading = false;
          });
        }

        Fluttertoast.showToast(msg: context.tr('Danger alert submitted successfully'));
        
        // Switch to the alerts tab
        _tabController?.animateTo(1);
      } catch (e) {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
        Fluttertoast.showToast(msg: 'Error submitting alert: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Always use dark theme for this modern UI
    const isDark = true;
    
    return Scaffold(
      backgroundColor: AppColors.surfaceDark,
      appBar: AppBar(
        title: Text(context.tr('Alert Center'), 
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 18,
            color: Colors.white,
          )
        ),
        backgroundColor: AppColors.surfaceDark,
        elevation: 0,
        iconTheme: IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: Icon(Icons.calendar_today_outlined, size: 20),
            onPressed: _selectDate,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Report Alert'),
            Tab(text: 'View Alerts'),
          ],
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          indicatorColor: Colors.white,
          indicatorSize: TabBarIndicatorSize.label,
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildReportForm(isDark),
          _buildAlertsList(isDark),
        ],
      ),
    );
  }

  Widget _buildReportForm(bool isDark) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(16.0),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Alert Score with Circular Progress
            Center(
              child: Column(
                children: [
                  AnimatedBuilder(
                    animation: _reportProgressAnimation,
                    builder: (context, child) {
                      return Container(
                        width: 100,
                        height: 100,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 100,
                              height: 100,
                              child: CircularProgressIndicator(
                                value: _reportProgressAnimation.value,
                                strokeWidth: 8,
                                backgroundColor: Colors.grey.withValues(alpha: 0.2),
                                valueColor: AlwaysStoppedAnimation<Color>(Colors.red),
                              ),
                            ),
                            Container(
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.surfaceCard,
                              ),
                              child: Icon(Icons.warning_amber_rounded, size: 40, color: Colors.white),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  SizedBox(height: 16),
                  Text(context.tr('Alert Score'),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  AnimatedBuilder(
                    animation: _reportProgressAnimation,
                    builder: (context, child) {
                      final percentage = (_reportProgressAnimation.value * 100).toInt();
                      return Text(
                        '$percentage% activity',
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.white70,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            SizedBox(height: 30),
            
            // Set notification card
            Container(
              margin: EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(
                color: AppColors.warning,
                borderRadius: BorderRadius.circular(16),
              ),
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.tr('Set notification'),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(context.tr('It helps you don\'t forget to report emergencies'),
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.notifications, color: Colors.black),
                  ),
                ],
              ),
            ),
            
            // Time section
            Row(
              children: [
                Icon(Icons.wb_sunny, color: Colors.yellow),
                SizedBox(width: 8),
                Text(context.tr('Morning'),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            SizedBox(height: 16),
            
            // Alert Type Card
            Container(
              margin: EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(16),
              ),
              child: DropdownButtonFormField<String>(
                value: _alertType,
                dropdownColor: AppColors.surfaceCard,
                decoration: InputDecoration(
                  labelText: context.tr('Alert Type'),
                  labelStyle: TextStyle(color: Colors.white70),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  prefixIcon: Icon(Icons.category, color: Colors.white70),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                ),
                style: TextStyle(color: Colors.white),
                items: _alertTypes.map((String type) {
                  return DropdownMenuItem<String>(
                    value: type,
                    child: Text(type),
                  );
                }).toList(),
                onChanged: (String? newValue) {
                  setState(() {
                    _alertType = newValue!;
                    if (_alertType != 'Waterlogging') _depth = null;
                    if (_alertType == 'Live Wire' && _severity < 4) _severity = 4;
                  });
                },
              ),
            ),
            if (_alertType == 'Waterlogging')
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.tr('Water depth'), style: TextStyle(color: Colors.white70)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final option in _depthOptions)
                          ChoiceChip(
                            label: Text(option.$2),
                            selected: _depth == option.$1,
                            onSelected: (_) => setState(() => _depth = option.$1),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            if (_alertType == 'Live Wire')
              Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(context.tr('Stay away from live wires. Call 999. Do not touch water near downed lines.'),
                  style: TextStyle(color: Colors.orangeAccent),
                ),
              ),
            
            // Title Field Card
            Container(
              margin: EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(16),
              ),
              child: TextFormField(
                controller: _titleController,
                style: TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: context.tr('Alert Title'),
                  labelStyle: TextStyle(color: Colors.white70),
                  hintText: context.tr('E.g., Robbery at Main Street'),
                  hintStyle: TextStyle(color: Colors.white38),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  prefixIcon: Icon(Icons.title, color: Colors.white70),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                ),
                validator: validateAlertTitle,
              ),
            ),
            
            // Description Field Card
            Container(
              margin: EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(16),
              ),
              child: TextFormField(
                controller: _descriptionController,
                style: TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: context.tr('Description'),
                  labelStyle: TextStyle(color: Colors.white70),
                  hintText: context.tr('Describe what happened...'),
                  hintStyle: TextStyle(color: Colors.white38),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  prefixIcon: Icon(Icons.description, color: Colors.white70),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                ),
                maxLines: 3,
                validator: validateAlertDescription,
              ),
            ),
            if (_showAssist && _suggestion != null && !_suggestionDismissed) ...[
              if (_suggestion!.isEmergencyNow)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FilledButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SosScreen()),
                    ),
                    child: Text(context.tr('This looks like an emergency. Use SOS')),
                  ),
                ),
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B3A4B),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.lightBlueAccent.withValues(alpha: 0.5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${context.tr('Suggested')}: ${_suggestion!.alertType} · ${context.tr('Severity')} ${_suggestion!.severity}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                    if (_suggestion!.reasons.isNotEmpty)
                      Text(
                        _suggestion!.reasons.first,
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => setState(() => _suggestionDismissed = true),
                        child: Text(context.tr('Dismiss')),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            
            // Location Field Card with Map Preview
            Container(
              margin: EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  TextFormField(
                    controller: _locationController,
                    style: TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: context.tr('Location'),
                      labelStyle: TextStyle(color: Colors.white70),
                      hintText: context.tr('Your current location will be used'),
                      hintStyle: TextStyle(color: Colors.white38),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      prefixIcon: Icon(Icons.location_on, color: Colors.white70),
                      suffixIcon: IconButton(
                        icon: Icon(Icons.map, color: Colors.white70),
                        onPressed: () => _showLocationMap(),
                      ),
                      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    ),
                    validator: validateAlertLocation,
                  ),
                  if (_currentPosition != null)
                    Container(
                      height: 150,
                      margin: EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: OSMMapWidget(
                          initialCenter: LatLng(
                            _currentPosition!.latitude,
                            _currentPosition!.longitude,
                          ),
                          initialZoom: 15.0,
                          showUserLocation: true,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(height: 16),
            
            // Severity Card
            Container(
              margin: EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(16),
              ),
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(context.tr('Severity Level'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: Colors.white70,
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: _getSeverityColor(_severity),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _severity.toString(),
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 10),
                  SliderTheme(
                    data: SliderThemeData(
                      activeTrackColor: _getSeverityColor(_severity),
                      inactiveTrackColor: Colors.white.withValues(alpha: 0.2),
                      thumbColor: _getSeverityColor(_severity),
                      overlayColor: _getSeverityColor(_severity).withValues(alpha: 0.2),
                      trackHeight: 4,
                    ),
                    child: Slider(
                      value: _severity.toDouble(),
                      min: 1,
                      max: 5,
                      divisions: 4,
                      onChanged: (double value) {
                        setState(() {
                          _severity = value.toInt();
                        });
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(context.tr('Low'),
                        style: TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                      Text(context.tr('High'),
                        style: TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            
            // Image Upload Card
            Container(
              margin: EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(16),
              ),
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('Add Photo Evidence'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Colors.white70,
                    ),
                  ),
                  SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _pickImage,
                          icon: Icon(Icons.camera_alt),
                          label: Text(context.tr('Take Photo')),
                          style: ElevatedButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: Colors.white.withValues(alpha: 0.1),
                            padding: EdgeInsets.symmetric(vertical: 12),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.2),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_imageFile != null) ...[
                        SizedBox(width: 12),
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 5,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: _imageBytes != null
                                    ? Image.memory(_imageBytes!, fit: BoxFit.cover)
                                    : const SizedBox.shrink(),
                              ),
                              Positioned(
                                top: -10,
                                right: -10,
                                child: IconButton(
                                  icon: Container(
                                    padding: EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      color: Colors.red,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(Icons.close, size: 16, color: Colors.white),
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _imageFile = null;
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            
            SwitchListTile(
              value: _anonymous,
              onChanged: (value) => setState(() => _anonymous = value),
              title: Text(context.tr('Post without my name'), style: TextStyle(color: Colors.white)),
              subtitle: Text(context.tr('Your account stays in a private record so abuse can be limited. Other people see Anonymous.'), style: TextStyle(color: Colors.white54)),
            ),
            // Submit Button
            Container(
              margin: EdgeInsets.only(bottom: 16),
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submitAlert,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.warning,
                  foregroundColor: Colors.black,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isLoading
                    ? SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.black,
                          strokeWidth: 2,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_circle_outline, color: Colors.black),
                          SizedBox(width: 8),
                          Text(context.tr('New Alert'),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertsList(bool isDark) {
    return Padding(
      padding: EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Alert Score with Circular Progress
          Center(
            child: Column(
              children: [
                AnimatedBuilder(
                  animation: _viewProgressAnimation,
                  builder: (context, child) {
                    return Container(
                      width: 100,
                      height: 100,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 100,
                            height: 100,
                            child: CircularProgressIndicator(
                              value: _viewProgressAnimation.value,
                              strokeWidth: 8,
                              backgroundColor: Colors.grey.withValues(alpha: 0.2),
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.red),
                            ),
                          ),
                          TweenAnimationBuilder(
                            tween: Tween<double>(begin: 0.8, end: 1.0),
                            duration: Duration(seconds: 2),
                            curve: Curves.elasticOut,
                            builder: (context, double value, child) {
                              return Transform.scale(
                                scale: value,
                                child: Container(
                                  width: 80,
                                  height: 80,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppColors.surfaceCard,
                                  ),
                                  child: Icon(Icons.warning_amber_rounded, size: 40, color: Colors.white),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
                SizedBox(height: 16),
                Text(context.tr('Alert Score'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                AnimatedBuilder(
                  animation: _viewProgressAnimation,
                  builder: (context, child) {
                    final percentage = (_viewProgressAnimation.value * 100).toInt();
                    return Text(
                      '$percentage% activity',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.white70,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          SizedBox(height: 30),
          
          // Filter section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _dateLabel(),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: PopupMenuButton<String>(
                  tooltip: context.tr('Select range'),
                  color: AppColors.surfaceCard,
                  onSelected: (value) {
                    setState(() {
                      _selectedRange = value;
                      if (value == 'Day') {
                        // Keep day filter intuitive: default to current day unless
                        // user explicitly picked a date from calendar.
                        _selectedDate = DateTime.now();
                      }
                    });
                  },
                  itemBuilder: (context) {
                    return _rangeOptions
                        .map(
                          (range) => PopupMenuItem<String>(
                            value: range,
                            child: Row(
                              children: [
                                if (_selectedRange == range)
                                  Icon(Icons.check, color: Colors.white, size: 16)
                                else
                                  SizedBox(width: 16),
                                SizedBox(width: 8),
                                Text(
                                  range,
                                  style: TextStyle(color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList();
                  },
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        Text(
                          _selectedRange,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                            fontSize: 14,
                          ),
                        ),
                        Icon(Icons.arrow_drop_down, color: Colors.white),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 16),
          
          // Alerts List
          Expanded(
            child: StreamBuilder<List<DangerAlert>>(
              stream: _alertService.getActiveAlerts(),
              builder: (context, snapshot) {
                var source = snapshot.data ?? const <DangerAlert>[];
                if (source.isEmpty && SyntheticDataService.allowSamples) {
                  source = SyntheticDataService.instance.getDefaultSeedAlerts();
                }
                if (source.isEmpty &&
                    snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: Colors.white));
                }
                
                if (source.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.notifications_off,
                          size: 80,
                          color: Colors.grey[400],
                        ),
                        const SizedBox(height: 16),
                        Text(context.tr('No danger alerts reported'),
                          style: TextStyle(
                            fontSize: 18,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  );
                }
                
                List<DangerAlert> alerts = source
                    .where((alert) => _isWithinSelectedRange(alert.timestamp.toDate()))
                    .toList();

                if (alerts.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.filter_alt_off,
                          size: 72,
                          color: Colors.grey[500],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'No alerts for selected $_selectedRange range',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(context.tr('Change date or range from the top controls.'),
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.white54,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: alerts.length,
                  itemBuilder: (context, index) {
                    DangerAlert alert = alerts[index];
                    return _buildAlertCard(alert, isDark);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertCard(DangerAlert alert, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Alert Header
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _getSeverityColor(alert.severity).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _getAlertTypeIcon(alert.alertType),
                    color: _getSeverityColor(alert.severity),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        alert.title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        alert.alertType,
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: context.tr('Report this alert'),
                  onPressed: () async {
                    await _alertService.reportAlert(alert.id);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('Report saved for review. It is not public.'))));
                  },
                  icon: const Icon(Icons.flag_outlined, color: Colors.white70),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: _getSeverityColor(alert.severity),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.white,
                        size: 14,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Level ${alert.severity}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          
          // Alert Image if available
          if (alert.imageUrl != null)
            Container(
              height: 160,
              width: double.infinity,
              decoration: BoxDecoration(
                image: DecorationImage(
                  image: NetworkImage(alert.imageUrl!),
                  fit: BoxFit.cover,
                ),
              ),
            ),
          
          // Alert Content
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.description,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.location_on, size: 14, color: Colors.white60),
                        const SizedBox(width: 4),
                        Text(
                          alert.locationName,
                          style: TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Icon(Icons.access_time, size: 14, color: Colors.white60),
                        const SizedBox(width: 4),
                        Text(
                          _formatTimestamp(alert.timestamp),
                          style: TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (alert.userName.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Icon(Icons.person, size: 14, color: Colors.white60),
                      const SizedBox(width: 4),
                      Text(
                        'Reported by: ${alert.userName}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white60,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      final summary =
                          '${alert.alertType}, severity ${alert.severity}, near ${alert.locationName}. ${alert.title}';
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AssistantScreen(
                            launch: AssistantLaunchContext(
                              source: 'alert',
                              alertSummary: summary,
                              seedMessage:
                                  'What should I know about this ${alert.alertType} alert near ${alert.locationName}?',
                              autoSendSeed: true,
                              requestDailyBrief: false,
                            ),
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.support_agent, size: 18, color: Colors.white70),
                    label: Text(
                      context.tr('Ask about this'),
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.white38),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                ),
                if (alert.userId.isNotEmpty &&
                    alert.userId != BackendLocator.instance.authRepository.currentUser?.id) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _openChatWithVictim(context, alert),
                      icon: Icon(Icons.chat_bubble_outline, size: 18, color: Colors.white70),
                      label: Text(context.tr('Chat with victim'),
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: Colors.white38),
                        padding: EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                ],
                // Completion indicator
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: 0.7, // 70% complete
                    child: Container(
                      decoration: BoxDecoration(
                        color: _getSeverityColor(alert.severity),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _getSeverityColor(int severity) {
    switch (severity) {
      case 1:
        return AppColors.blueEnergy;
      case 2:
        return AppColors.success;
      case 3:
        return AppColors.raspberryPlum;
      case 4:
        return AppColors.neonPink;
      case 5:
        return AppColors.neonPink;
      default:
        return Colors.grey;
    }
  }

  IconData _getAlertTypeIcon(String alertType) {
    switch (alertType) {
      case 'Robbery':
        return Icons.money_off;
      case 'Assault':
        return Icons.personal_injury;
      case 'Suspicious Activity':
        return Icons.visibility;
      case 'Harassment':
      case 'Stalking / Being followed':
        return Icons.person_off;
      case 'Traffic Accident':
        return Icons.car_crash;
      case 'Fire':
        return Icons.local_fire_department;
      case 'Natural Disaster':
        return Icons.storm;
      case 'Waterlogging':
        return Icons.water_drop;
      case 'Open Manhole':
        return Icons.crisis_alert;
      case 'Fallen Tree or Pole':
        return Icons.park;
      case 'Live Wire':
        return Icons.electrical_services;
      case 'Road Blocked':
        return Icons.block;
      default:
        return Icons.warning_amber_rounded;
    }
  }

  String _formatTimestamp(Timestamp timestamp) {
    DateTime dateTime = timestamp.toDate();
    DateTime now = DateTime.now();
    Duration difference = now.difference(dateTime);
    
    if (difference.inDays > 0) {
      return '${difference.inDays} ${difference.inDays == 1 ? 'day' : 'days'} ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} ${difference.inHours == 1 ? 'hour' : 'hours'} ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} ${difference.inMinutes == 1 ? 'minute' : 'minutes'} ago';
    } else {
      return 'Just now';
    }
  }

  Future<void> _openChatWithVictim(BuildContext context, DangerAlert alert) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    String? photoUrl;
    try {
      final data = await BackendLocator.instance.apiClient
          .get<Map<String, dynamic>>('/users/${alert.userId}');
      photoUrl = (data['photo_url'] as String?) ?? (data['photoUrl'] as String?);
    } catch (_) {}
    final contact = ChatContact(
      uid: alert.userId,
      name: alert.userName.isNotEmpty ? alert.userName : 'Victim',
      email: '',
      photoUrl: photoUrl,
    );
    try {
      final thread = await _chatService.getOrCreateDirectThread(contact);
      if (!mounted) return;
      navigator.push(
        MaterialPageRoute(
          builder: (_) => ChatThreadScreen(
            threadId: thread.id,
            peerId: contact.uid,
            peerName: contact.name,
            peerPhotoUrl: contact.photoUrl,
            fromAlert: true,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(context.tr('Unable to open chat. Try again.'))),
      );
    }
  }

  Future<void> _selectDate() async {
    final now = DateTime.now();
    final firstDate = DateTime(now.year - 2, 1, 1);
    final lastDate = DateTime(now.year + 1, 12, 31);

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: firstDate,
      lastDate: lastDate,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppColors.warning,
              onPrimary: Colors.black,
              surface: AppColors.surfaceCard,
              onSurface: Colors.white,
            ),
            dialogTheme: const DialogThemeData(
              backgroundColor: AppColors.surfaceDark,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );

    if (pickedDate == null || !mounted) return;
    setState(() {
      _selectedDate = DateTime(pickedDate.year, pickedDate.month, pickedDate.day);
      // Date picker is for exact date targeting.
      _selectedRange = 'Day';
    });
  }

  bool _isWithinSelectedRange(DateTime timestamp) {
    final localTime = timestamp.isUtc ? timestamp.toLocal() : timestamp;
    final eventDay = DateTime(localTime.year, localTime.month, localTime.day);
    final anchor = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
    final anchorEndExclusive = anchor.add(const Duration(days: 1));

    if (_selectedRange == 'All') return true;
    if (_selectedRange == 'Day') return eventDay == anchor;

    if (_selectedRange == 'Week') {
      // Rolling 7-day window ending at selected date (more predictable UX).
      final windowStart = anchor.subtract(const Duration(days: 6));
      return !localTime.isBefore(windowStart) && localTime.isBefore(anchorEndExclusive);
    }

    if (_selectedRange == 'Month') {
      // Rolling 30-day window ending at selected date.
      final windowStart = anchor.subtract(const Duration(days: 29));
      return !localTime.isBefore(windowStart) && localTime.isBefore(anchorEndExclusive);
    }

    return true;
  }

  String _dateLabel() {
    if (_selectedRange == 'Day') {
      return _formatCompactDate(_selectedDate);
    }
    if (_selectedRange == 'Week') {
      final start = _selectedDate.subtract(const Duration(days: 6));
      final end = _selectedDate;
      return '${_formatCompactDate(start)} - ${_formatCompactDate(end)}';
    }
    if (_selectedRange == 'Month') {
      final start = _selectedDate.subtract(const Duration(days: 29));
      return '${_formatCompactDate(start)} - ${_formatCompactDate(_selectedDate)}';
    }
    return 'All Alerts';
  }

  String _formatCompactDate(DateTime date) {
    return '${_monthName(date.month)} ${date.day}';
  }

  String _monthName(int month) {
    const names = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return names[(month - 1).clamp(0, 11)];
  }
}