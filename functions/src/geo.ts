import { createHash } from 'crypto';

const ALPHABET = '0123456789bcdefghjkmnpqrstuvwxyz';
const EARTH_RADIUS_KM = 6371;

export function haversineKm(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const rad = (degrees: number) => (degrees * Math.PI) / 180;
  const dLat = rad(lat2 - lat1);
  const dLng = rad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(dLng / 2) ** 2;
  return EARTH_RADIUS_KM * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

export function encodeGeohash(latitude: number, longitude: number, precision = 9): string {
  let latMin = -90;
  let latMax = 90;
  let lngMin = -180;
  let lngMax = 180;
  let evenBit = true;
  let bit = 0;
  let index = 0;
  let hash = '';

  while (hash.length < precision) {
    if (evenBit) {
      const mid = (lngMin + lngMax) / 2;
      if (longitude >= mid) {
        index = index * 2 + 1;
        lngMin = mid;
      } else {
        index *= 2;
        lngMax = mid;
      }
    } else {
      const mid = (latMin + latMax) / 2;
      if (latitude >= mid) {
        index = index * 2 + 1;
        latMin = mid;
      } else {
        index *= 2;
        latMax = mid;
      }
    }
    evenBit = !evenBit;
    bit += 1;
    if (bit === 5) {
      hash += ALPHABET[index];
      bit = 0;
      index = 0;
    }
  }
  return hash;
}

export function successor(hash: string): string {
  const chars = hash.split('');
  for (let i = chars.length - 1; i >= 0; i -= 1) {
    const index = ALPHABET.indexOf(chars[i]);
    if (index < ALPHABET.length - 1) {
      chars[i] = ALPHABET[index + 1];
      return chars.join('');
    }
    chars[i] = ALPHABET[0];
  }
  return `${hash}${ALPHABET[ALPHABET.length - 1]}`;
}

export function coverPrefixes(latitude: number, longitude: number, radiusKm: number): string[] {
  const precision = radiusKm <= 1.2 ? 6 : 5;
  const center = encodeGeohash(latitude, longitude, precision);
  const prefixes = new Set<string>([center]);
  const latStep = radiusKm / 110.574;
  const lngDenom = 111.32 * Math.cos((latitude * Math.PI) / 180);
  const lngStep = radiusKm / (Math.abs(lngDenom) < 0.01 ? 1 : lngDenom);
  for (let i = -2; i <= 2; i += 1) {
    for (let j = -2; j <= 2; j += 1) {
      prefixes.add(encodeGeohash(latitude + i * latStep, longitude + j * lngStep, precision));
    }
  }
  return [...prefixes];
}

export function phoneHash(phone: string): string {
  const digits = phone.replace(/\D/g, '');
  if (!digits) return '';
  return createHash('sha256').update(digits).digest('hex');
}

export function cloudinarySignature(params: Record<string, string>, apiSecret: string): string {
  const serialized = Object.keys(params)
    .sort()
    .map((key) => `${key}=${params[key]}`)
    .join('&');
  return createHash('sha1').update(serialized + apiSecret).digest('hex');
}
