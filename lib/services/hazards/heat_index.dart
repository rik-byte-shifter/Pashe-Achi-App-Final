import 'dart:math' as math;

/// NWS Rothfusz regression. Valid mainly for warmer conditions; cooler air uses a simpler blend.
double heatIndexC({required double tempC, required double relativeHumidity}) {
  final tF = tempC * 9 / 5 + 32;
  final rh = relativeHumidity.clamp(0, 100);
  if (tF < 80) {
    return tempC + 0.05 * (rh - 50) / 10;
  }
  var hi = -42.379 +
      2.04901523 * tF +
      10.14333127 * rh -
      0.22475541 * tF * rh -
      0.00683783 * tF * tF -
      0.05481717 * rh * rh +
      0.00122874 * tF * tF * rh +
      0.00085282 * tF * rh * rh -
      0.00000199 * tF * tF * rh * rh;
  if (rh < 13 && tF >= 80 && tF <= 112) {
    hi -= ((13 - rh) / 4) * math.sqrt((17 - (tF - 95).abs()) / 17);
  } else if (rh > 85 && tF >= 80 && tF <= 87) {
    hi += ((rh - 85) / 10) * ((87 - tF) / 5);
  }
  return (hi - 32) * 5 / 9;
}

String heatBand(double heatIndexC) {
  if (heatIndexC.isNaN) return 'insufficient data';
  if (heatIndexC < 27) return 'Low';
  if (heatIndexC < 32) return 'Moderate';
  if (heatIndexC < 41) return 'High';
  return 'Severe';
}

int heatRiskScore(double heatIndexC) {
  if (heatIndexC.isNaN) return -1;
  if (heatIndexC < 27) return 10;
  if (heatIndexC < 32) return 35;
  if (heatIndexC < 41) return 65;
  return 90;
}

int aqiRiskScore(num? usAqi) {
  if (usAqi == null) return -1;
  final value = usAqi.toDouble();
  if (value < 51) return 10;
  if (value < 101) return 30;
  if (value < 151) return 50;
  if (value < 201) return 70;
  if (value < 301) return 85;
  return 95;
}

int rainRiskScore({required double next3hMm, required double next24hMm}) {
  final hourly = next3hMm / 3;
  if (hourly >= 30 || next24hMm >= 100) return 90;
  if (hourly >= 15 || next24hMm >= 50) return 70;
  if (hourly >= 7.6 || next24hMm >= 25) return 45;
  // Trace drizzle should not look like meaningful flood risk.
  if (next3hMm >= 2 || next24hMm >= 5) return 20;
  if (next3hMm > 0.2 || next24hMm > 1) return 12;
  return 5;
}
