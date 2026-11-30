/// Division centroids for quick-locate. Coordinates are approximate public centroids
/// cross-checked against commonly published Bangladesh administrative maps.
/// Districts are a practical subset for UI chips; expand carefully with cited sources.
const Map<String, (double lat, double lng, String bn)> kBdDivisions = {
  'dhaka': (23.8103, 90.4125, 'ঢাকা'),
  'chattogram': (22.3569, 91.7832, 'চট্টগ্রাম'),
  'rajshahi': (24.3745, 88.6042, 'রাজশাহী'),
  'khulna': (22.8456, 89.5403, 'খুলনা'),
  'barishal': (22.7010, 90.3535, 'বরিশাল'),
  'sylhet': (24.8949, 91.8687, 'সিলেট'),
  'rangpur': (25.7439, 89.2752, 'রংপুর'),
  'mymensingh': (24.7471, 90.4203, 'ময়মনসিংহ'),
};

const Map<String, (double lat, double lng, String bn, String division)> kBdDistricts = {
  'dhaka': (23.8103, 90.4125, 'ঢাকা', 'dhaka'),
  'gazipur': (23.9999, 90.4203, 'গাজীপুর', 'dhaka'),
  'narayanganj': (23.6238, 90.5000, 'নারায়ণগঞ্জ', 'dhaka'),
  'chattogram': (22.3569, 91.7832, 'চট্টগ্রাম', 'chattogram'),
  'coxsbazar': (21.4272, 92.0058, "কক্সবাজার", 'chattogram'),
  'rajshahi': (24.3745, 88.6042, 'রাজশাহী', 'rajshahi'),
  'khulna': (22.8456, 89.5403, 'খুলনা', 'khulna'),
  'barishal': (22.7010, 90.3535, 'বরিশাল', 'barishal'),
  'sylhet': (24.8949, 91.8687, 'সিলেট', 'sylhet'),
  'rangpur': (25.7439, 89.2752, 'রংপুর', 'rangpur'),
  'mymensingh': (24.7471, 90.4203, 'ময়মনসিংহ', 'mymensingh'),
};
