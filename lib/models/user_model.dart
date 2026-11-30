import '../core/models/geo_types.dart';

class UserModel {
  final String uid;
  final String email;
  final String name;
  final String? photoUrl;
  final String? phoneNumber;
  final GeoPoint? lastKnownLocation;
  final String? fcmToken; // For push notifications
  final bool isOnline;
  final Timestamp createdAt;
  final Timestamp lastSeen;
  final List<String> emergencyContacts;
  final Map<String, dynamic> preferences;
  final String? ageRange;
  final String? gender;
  final String? bloodGroup;
  final String? cityArea;
  final String? occupationType;
  final String? workplaceInstitutionName;
  final String? emergencyNote;
  final String? alternativePhoneNumber;

  UserModel({
    required this.uid,
    required this.email,
    required this.name,
    this.photoUrl,
    this.phoneNumber,
    this.lastKnownLocation,
    this.fcmToken,
    this.isOnline = false,
    required this.createdAt,
    required this.lastSeen,
    this.emergencyContacts = const [],
    this.preferences = const {},
    this.ageRange,
    this.gender,
    this.bloodGroup,
    this.cityArea,
    this.occupationType,
    this.workplaceInstitutionName,
    this.emergencyNote,
    this.alternativePhoneNumber,
  });

  // Create from Firebase User and additional data
  factory UserModel.fromFirebaseUser(
    String uid,
    String email,
    String name, {
    String? photoUrl,
    String? phoneNumber,
  }) {
    return UserModel(
      uid: uid,
      email: email,
      name: name,
      photoUrl: photoUrl,
      phoneNumber: phoneNumber,
      createdAt: Timestamp.now(),
      lastSeen: Timestamp.now(),
      isOnline: true,
    );
  }

  factory UserModel.fromMap(String uid, Map<String, dynamic> data) {
    return UserModel(
      uid: uid,
      email: data['email'] ?? '',
      name: data['name'] ?? data['display_name'] ?? '',
      photoUrl: data['photoUrl'],
      phoneNumber: data['phoneNumber'] ?? data['phone'],
      lastKnownLocation: data['lastKnownLocation'] is GeoPoint ? data['lastKnownLocation'] as GeoPoint : null,
      fcmToken: data['fcmToken'],
      isOnline: data['isOnline'] ?? false,
      createdAt: data['createdAt'] is Timestamp ? data['createdAt'] as Timestamp : Timestamp.now(),
      lastSeen: data['lastSeen'] is Timestamp ? data['lastSeen'] as Timestamp : Timestamp.now(),
      emergencyContacts: List<String>.from(data['emergencyContacts'] ?? []),
      preferences: Map<String, dynamic>.from(data['preferences'] ?? {}),
      ageRange: data['ageRange'],
      gender: data['gender'],
      bloodGroup: data['bloodGroup'],
      cityArea: data['cityArea'],
      occupationType: data['occupationType'],
      workplaceInstitutionName: data['workplaceInstitutionName'],
      emergencyNote: data['emergencyNote'],
      alternativePhoneNumber: data['alternativePhoneNumber'],
    );
  }

  // Convert to Map for Firestore
  Map<String, dynamic> toMap() {
    return {
      'email': email,
      'name': name,
      'photoUrl': photoUrl,
      'phoneNumber': phoneNumber,
      'lastKnownLocation': lastKnownLocation,
      'fcmToken': fcmToken,
      'isOnline': isOnline,
      'createdAt': createdAt,
      'lastSeen': lastSeen,
      'emergencyContacts': emergencyContacts,
      'preferences': preferences,
      'ageRange': ageRange,
      'gender': gender,
      'bloodGroup': bloodGroup,
      'cityArea': cityArea,
      'occupationType': occupationType,
      'workplaceInstitutionName': workplaceInstitutionName,
      'emergencyNote': emergencyNote,
      'alternativePhoneNumber': alternativePhoneNumber,
    };
  }

  // Create a copy with updated fields
  UserModel copyWith({
    String? email,
    String? name,
    String? photoUrl,
    String? phoneNumber,
    GeoPoint? lastKnownLocation,
    String? fcmToken,
    bool? isOnline,
    Timestamp? lastSeen,
    List<String>? emergencyContacts,
    Map<String, dynamic>? preferences,
    String? ageRange,
    String? gender,
    String? bloodGroup,
    String? cityArea,
    String? occupationType,
    String? workplaceInstitutionName,
    String? emergencyNote,
    String? alternativePhoneNumber,
  }) {
    return UserModel(
      uid: uid,
      email: email ?? this.email,
      name: name ?? this.name,
      photoUrl: photoUrl ?? this.photoUrl,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      lastKnownLocation: lastKnownLocation ?? this.lastKnownLocation,
      fcmToken: fcmToken ?? this.fcmToken,
      isOnline: isOnline ?? this.isOnline,
      createdAt: createdAt,
      lastSeen: lastSeen ?? this.lastSeen,
      emergencyContacts: emergencyContacts ?? this.emergencyContacts,
      preferences: preferences ?? this.preferences,
      ageRange: ageRange ?? this.ageRange,
      gender: gender ?? this.gender,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      cityArea: cityArea ?? this.cityArea,
      occupationType: occupationType ?? this.occupationType,
      workplaceInstitutionName:
          workplaceInstitutionName ?? this.workplaceInstitutionName,
      emergencyNote: emergencyNote ?? this.emergencyNote,
      alternativePhoneNumber:
          alternativePhoneNumber ?? this.alternativePhoneNumber,
    );
  }
}