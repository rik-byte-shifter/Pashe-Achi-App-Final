"""Division hazard topic push. Free Spark + GitHub Actions. Requires FIREBASE_SA."""
import os, json, requests, datetime as dt
import firebase_admin
from firebase_admin import credentials, firestore, messaging

firebase_admin.initialize_app(credentials.Certificate(json.loads(os.environ['FIREBASE_SA'])))
db = firestore.client()
OW_KEY = os.environ.get('OPENWEATHER_API_KEY')
if not OW_KEY:
    raise SystemExit('OPENWEATHER_API_KEY env var is required')
OW_BASE = 'https://api.openweathermap.org/data/2.5'
DIV = {
    'dhaka': (23.81, 90.41),
    'rajshahi': (24.37, 88.60),
    'khulna': (22.82, 89.55),
    'chattogram': (22.36, 91.78),
    'sylhet': (24.90, 91.87),
    'barishal': (22.70, 90.37),
    'rangpur': (25.74, 89.25),
    'mymensingh': (24.75, 90.40),
}
now = dt.datetime.now(dt.timezone.utc)
COOLDOWN_H = 6

def heat_index_c(temp_c, rh):
    t_f = temp_c * 9 / 5 + 32
    if t_f < 80:
        return temp_c
    hi = (-42.379 + 2.04901523 * t_f + 10.14333127 * rh - 0.22475541 * t_f * rh
          - 0.00683783 * t_f * t_f - 0.05481717 * rh * rh + 0.00122874 * t_f * t_f * rh
          + 0.00085282 * t_f * rh * rh - 0.00000199 * t_f * t_f * rh * rh)
    return (hi - 32) * 5 / 9

def cooled(key):
    ref = db.collection('hazard_state').document(key)
    last = ref.get().to_dict() or {}
    sent = last.get('sentAt')
    if sent and (now - sent).total_seconds() < COOLDOWN_H * 3600:
        return True
    return False

def mark(key):
    db.collection('hazard_state').document(key).set({'sentAt': firestore.SERVER_TIMESTAMP, 'updatedAt': firestore.SERVER_TIMESTAMP})

def push(topic, title, body, title_bn, body_bn, hazard_type):
    messaging.send(messaging.Message(
        topic=topic,
        notification=messaging.Notification(title=title, body=body),
        data={
            'type': 'hazard',
            'hazardType': hazard_type,
            'titleBn': title_bn,
            'bodyBn': body_bn,
        },
        android=messaging.AndroidConfig(priority='high'),
    ))

# Cyclone / GDACS once for Bangladesh box
if not cooled('bd_cyclone'):
    try:
        gdacs = requests.get(
            'https://www.gdacs.org/gdacsapi/api/events/geteventlist/SEARCH?alertlevel=Orange;Red',
            timeout=20,
        )
        if gdacs.status_code == 200:
            body = gdacs.json()
            features = body.get('features') if isinstance(body, dict) else []
            hit = False
            for feature in features or []:
                props = feature.get('properties') or {}
                text = f"{props.get('name','')} {props.get('country','')} {props.get('htmldescription','')}".lower()
                if 'bangladesh' in text or 'bay of bengal' in text:
                    hit = True
                    break
            if hit:
                for name in DIV:
                    push(
                        f'hazard_{name}',
                        'Cyclone / major alert',
                        'Check official Bangladesh weather notices. Call 999 if someone is in danger.',
                        'ঘূর্ণিঝড় / বড় সতর্কতা',
                        'সরকারি আবহাওয়া বিজ্ঞপ্তি দেখুন। বিপদে ৯৯৯-এ কল করুন।',
                        'cyclone',
                    )
                mark('bd_cyclone')
    except Exception as exc:
        print('gdacs failed', exc)

for name, (lat, lon) in DIV.items():
    current = requests.get(f'{OW_BASE}/weather', timeout=20, params={
        'lat': lat, 'lon': lon, 'appid': OW_KEY, 'units': 'metric',
    }).json()
    forecast = requests.get(f'{OW_BASE}/forecast', timeout=20, params={
        'lat': lat, 'lon': lon, 'appid': OW_KEY, 'units': 'metric',
    }).json()
    slots = forecast.get('list') or []
    weather_ids = [((item.get('weather') or [{}])[0] or {}).get('id', 800) for item in slots[:2]]
    current_id = ((current.get('weather') or [{}])[0] or {}).get('id', 800)
    rain_3h = float(((slots[0].get('rain') or {}) if slots else {}).get('3h') or 0)
    main = current.get('main') or {}
    temp = main.get('temp')
    humidity = main.get('humidity')

    if (any(200 <= int(c) < 300 for c in weather_ids) or 200 <= int(current_id) < 300) and not cooled(f'{name}_lightning'):
        push(
            f'hazard_{name}',
            'Lightning risk in the next hours',
            'Go indoors. Avoid open fields, trees and water. Call 999 if someone is hurt.',
            'বজ্রপাতের ঝুঁকি',
            'বাড়ির ভিতরে যান। খোলা মাঠ, গাছ ও পানি এড়িয়ে চলুন।',
            'lightning',
        )
        mark(f'{name}_lightning')

    if rain_3h / 3 >= 15 and not cooled(f'{name}_rain'):
        push(
            f'hazard_{name}',
            'Heavy rain expected',
            'Avoid flooded roads and live wires in water. Call 999 in an emergency.',
            'ভারী বৃষ্টির সম্ভাবনা',
            'জলাবদ্ধ রাস্তা ও পানিতে বিদ্যুৎ তার এড়িয়ে চলুন।',
            'rain',
        )
        mark(f'{name}_rain')

    if temp is not None and humidity is not None:
        hi = heat_index_c(float(temp), float(humidity))
        if hi >= 41 and not cooled(f'{name}_heat'):
            push(
                f'hazard_{name}',
                'Dangerous heat index',
                'Rest in shade, drink safe water if conscious, call 999 if confused or fainting.',
                'বিপজ্জনক তাপমাত্রা',
                'ছায়ায় বিশ্রাম নিন। অচেতন বা বিভ্রান্ত হলে ৯৯৯-এ কল করুন।',
                'heat',
            )
            mark(f'{name}_heat')

    try:
        air = requests.get(f'{OW_BASE}/air_pollution', timeout=20, params={
            'lat': lat, 'lon': lon, 'appid': OW_KEY,
        }).json()
        items = air.get('list') or []
        aqi = ((items[0].get('main') or {}).get('aqi') if items else None)
        # OpenWeather AQI 5 ~= very unhealthy / hazardous
        if aqi is not None and int(aqi) >= 5 and not cooled(f'{name}_aqi'):
            push(
                f'hazard_{name}',
                'Very unhealthy air quality',
                'Limit outdoor exertion. Call 999 for medical emergencies.',
                'অত্যন্ত খারাপ বায়ুমান',
                'বাইরের পরিশ্রম কমান। জরুরি অবস্থায় ৯৯৯।',
                'aqi',
            )
            mark(f'{name}_aqi')
    except Exception as exc:
        print('aqi failed', name, exc)

    try:
        since = (now - dt.timedelta(hours=24)).isoformat().replace('+00:00', 'Z')
        quake = requests.get(
            'https://earthquake.usgs.gov/fdsnws/event/1/query',
            timeout=20,
            params={
                'format': 'geojson', 'latitude': lat, 'longitude': lon,
                'maxradiuskm': 300, 'minmagnitude': 5, 'starttime': since,
            },
        ).json()
        if (quake.get('features') or []) and not cooled(f'{name}_quake'):
            push(
                f'hazard_{name}',
                'Earthquake nearby (USGS)',
                'Drop, cover, hold on. Call 999 if people are trapped.',
                'কাছাকাছি ভূমিকম্প',
                'ড্রপ-কভার-হোল্ড। আটকে থাকলে ৯৯৯।',
                'quake',
            )
            mark(f'{name}_quake')
    except Exception as exc:
        print('quake failed', name, exc)

print('hazard_push done', now.isoformat())
