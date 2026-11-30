import 'package:flutter/material.dart';
import '../../core/di/backend_locator.dart';
import '../../services/user_service.dart';
import '../../core/logger.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class UpdateProfileScreen extends StatefulWidget {
  const UpdateProfileScreen({Key? key}) : super(key: key);

  @override
  _UpdateProfileScreenState createState() => _UpdateProfileScreenState();
}

class _UpdateProfileScreenState extends State<UpdateProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _altPhoneController = TextEditingController();
  final TextEditingController _cityAreaController = TextEditingController();
  final TextEditingController _occupationTypeController = TextEditingController();
  final TextEditingController _workplaceController = TextEditingController();
  final TextEditingController _emergencyNoteController = TextEditingController();
  final UserService _userService = UserService();
  bool _isLoading = false;
  String? _selectedAgeRange;
  String? _selectedGender;
  String? _selectedBloodGroup;

  static const List<String> _ageRanges = [
    'Under 18',
    '18-25',
    '26-30',
    '31-35',
    '36-40',
    '41-50',
    '51-60',
    'Above 60',
  ];

  static const List<String> _genders = [
    'Male',
    'Female',
    'Other',
    'Prefer not to say',
  ];

  static const List<String> _bloodGroups = [
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];
  
  @override
  void initState() {
    super.initState();
    _loadUserData();
  }
  
  Future<void> _loadUserData() async {
    final user = BackendLocator.instance.authRepository.currentUser;
    if (user != null) {
      try {
        final data = await BackendLocator.instance.apiClient.get<Map<String, dynamic>>('/users/me');
        setState(() {
          _nameController.text =
              (data['display_name'] ?? data['name'] ?? user.displayName ?? '').toString();
          _phoneController.text =
              (data['phone_number'] ?? data['phoneNumber'] ?? data['phone'] ?? '').toString();
          _altPhoneController.text =
              (data['alternative_phone_number'] ?? data['alternativePhoneNumber'] ?? '').toString();
          _cityAreaController.text = (data['city_area'] ?? data['cityArea'] ?? '').toString();
          _occupationTypeController.text =
              (data['occupation_type'] ?? data['occupationType'] ?? '').toString();
          _workplaceController.text =
              (data['workplace_institution_name'] ?? data['workplaceInstitutionName'] ?? '')
                  .toString();
          _emergencyNoteController.text =
              (data['emergency_note'] ?? data['emergencyNote'] ?? '').toString();
          _selectedAgeRange = (data['age_range'] ?? data['ageRange']) as String?;
          _selectedGender = data['gender'] as String?;
          _selectedBloodGroup = (data['blood_group'] ?? data['bloodGroup']) as String?;
        });
      } catch (e) {
        appLog('Error loading user data: $e');
      }
    }
  }
  
  Future<void> _updateProfile() async {
    if (_formKey.currentState!.validate()) {
      setState(() {
        _isLoading = true;
      });
      
      try {
        final user = BackendLocator.instance.authRepository.currentUser;
        if (user != null) {
          await _userService.updateUserProfile(
            name: _nameController.text.trim(),
            phoneNumber: _phoneController.text.trim(),
            alternativePhoneNumber: _altPhoneController.text.trim(),
            ageRange: _selectedAgeRange,
            gender: _selectedGender,
            bloodGroup: _selectedBloodGroup,
            cityArea: _cityAreaController.text.trim(),
            occupationType: _occupationTypeController.text.trim(),
            workplaceInstitutionName: _workplaceController.text.trim(),
            emergencyNote: _emergencyNoteController.text.trim(),
          );
          
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.tr('Profile updated successfully'))),
          );
          
          Navigator.pop(context);
        }
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error updating profile: $e')),
        );
      } finally {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _altPhoneController.dispose();
    _cityAreaController.dispose();
    _occupationTypeController.dispose();
    _workplaceController.dispose();
    _emergencyNoteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = BackendLocator.instance.authRepository.currentUser;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Update Profile')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('Edit Your Profile'),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                initialValue: user?.email ?? '',
                enabled: false,
                decoration: InputDecoration(
                  labelText: context.tr('Email'),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: context.tr('Full Name'),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter your name';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: context.tr('Phone Number'),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter your phone number';
                  }
                  if (value.trim().length < 8) {
                    return 'Please enter a valid phone number';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _altPhoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: context.tr('Alternative Phone Number'),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value != null && value.trim().isNotEmpty && value.trim().length < 8) {
                    return 'Please enter a valid alternative phone number';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _selectedAgeRange,
                items: _ageRanges
                    .map((range) => DropdownMenuItem(value: range, child: Text(range)))
                    .toList(),
                decoration: InputDecoration(
                  labelText: context.tr('Age Range'),
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) => setState(() => _selectedAgeRange = value),
                validator: (value) =>
                    value == null || value.isEmpty ? 'Please select age range' : null,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _selectedGender,
                items: _genders
                    .map((gender) => DropdownMenuItem(value: gender, child: Text(gender)))
                    .toList(),
                decoration: InputDecoration(
                  labelText: context.tr('Gender'),
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) => setState(() => _selectedGender = value),
                validator: (value) =>
                    value == null || value.isEmpty ? 'Please select gender' : null,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _selectedBloodGroup,
                items: _bloodGroups
                    .map((group) => DropdownMenuItem(value: group, child: Text(group)))
                    .toList(),
                decoration: InputDecoration(
                  labelText: context.tr('Blood Group'),
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) => setState(() => _selectedBloodGroup = value),
                validator: (value) =>
                    value == null || value.isEmpty ? 'Please select blood group' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _cityAreaController,
                decoration: InputDecoration(
                  labelText: context.tr('City / Area'),
                  border: OutlineInputBorder(),
                ),
                validator: (value) =>
                    value == null || value.trim().isEmpty ? 'Please enter city/area' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _occupationTypeController,
                decoration: InputDecoration(
                  labelText: context.tr('Occupation Type'),
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Please enter occupation type'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _workplaceController,
                decoration: InputDecoration(
                  labelText: context.tr('Workplace / Institution Name'),
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Please enter workplace/institution name'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _emergencyNoteController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: context.tr('Emergency Note'),
                  hintText: context.tr('If found, please contact... or critical instruction'),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _updateProfile,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator()
                      : Text(context.tr('Save Changes')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}