import { cloudinarySignature, coverPrefixes, encodeGeohash, haversineKm, phoneHash, successor } from '../src/geo';

describe('geohash', () => {
  it('matches the well-known Wikipedia vector', () => {
    expect(encodeGeohash(57.64911, 10.40744, 11)).toBe('u4pruydqqvj');
  });

  it('encodes Dhaka, Rajshahi and Khulna to stable precision-6 cells', () => {
    expect(encodeGeohash(23.8103, 90.4125, 6)).toBe(encodeGeohash(23.8103, 90.4125, 9).slice(0, 6));
    expect(encodeGeohash(24.3745, 88.6042, 6)).toHaveLength(6);
    expect(encodeGeohash(22.8456, 89.5403, 6)).toHaveLength(6);
  });

  it('builds an exclusive successor', () => {
    expect(successor('u4pru')).toBe('u4prv');
    expect(successor('zzzz')).toBe('zzzzz');
  });
});

describe('haversine', () => {
  it('is zero for the same point and hundreds of km between Dhaka and Rajshahi', () => {
    expect(haversineKm(23.81, 90.41, 23.81, 90.41)).toBeCloseTo(0, 5);
    const km = haversineKm(23.8103, 90.4125, 24.3745, 88.6042);
    expect(km).toBeGreaterThan(150);
    expect(km).toBeLessThan(250);
  });
});

describe('coverPrefixes', () => {
  it('includes the center cell for a 5 km Dhaka query', () => {
    const prefixes = coverPrefixes(23.8103, 90.4125, 5);
    expect(prefixes).toContain(encodeGeohash(23.8103, 90.4125, 5));
    expect(prefixes.every((prefix) => prefix.length === 5)).toBe(true);
  });
});

describe('phone and cloudinary helpers', () => {
  it('hashes digits only', () => {
    expect(phoneHash('+880 1712-000000')).toBe(phoneHash('8801712000000'));
    expect(phoneHash('')).toBe('');
  });

  it('signs Cloudinary params in sorted order', () => {
    const signature = cloudinarySignature(
      { timestamp: '1315060510', folder: 'pashe_achi/chat' },
      'secret',
    );
    expect(signature).toHaveLength(40);
  });
});
