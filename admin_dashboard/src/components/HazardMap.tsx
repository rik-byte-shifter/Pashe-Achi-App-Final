import React, { useEffect, useRef } from 'react';
import L from 'leaflet';
import type { DangerAlertItem, SosIncident } from '../types';

export const HazardMap: React.FC<{
  sosList: SosIncident[];
  alerts: DangerAlertItem[];
}> = ({ sosList, alerts }) => {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const mapRef = useRef<L.Map | null>(null);
  const layerRef = useRef<L.LayerGroup | null>(null);

  useEffect(() => {
    if (!containerRef.current || mapRef.current) return;
    const map = L.map(containerRef.current).setView([23.8103, 90.4125], 7);
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
      attribution: '&copy; OpenStreetMap contributors',
      maxZoom: 19,
    }).addTo(map);
    mapRef.current = map;
    layerRef.current = L.layerGroup().addTo(map);

    return () => {
      map.remove();
      mapRef.current = null;
      layerRef.current = null;
    };
  }, []);

  useEffect(() => {
    const group = layerRef.current;
    if (!group) return;
    group.clearLayers();

    sosList.forEach((s) => {
      if (s.latitude == null || s.longitude == null) return;
      L.circleMarker([s.latitude, s.longitude], {
        radius: 9,
        color: '#FF2E7E',
        fillColor: '#FF2E7E',
        fillOpacity: 0.7,
      })
        .bindPopup(`<b>SOS (${s.event_type})</b><br/>Status: ${s.status}`)
        .addTo(group);
    });

    alerts.forEach((a) => {
      L.circleMarker([a.latitude, a.longitude], {
        radius: 7,
        color: '#22D3EE',
        fillColor: '#22D3EE',
        fillOpacity: 0.55,
      })
        .bindPopup(`<b>${a.alert_type}</b><br/>${a.title} (Severity ${a.severity})`)
        .addTo(group);
    });
  }, [sosList, alerts]);

  return (
    <div
      ref={containerRef}
      className="h-[460px] w-full rounded-xl border border-slate-800 bg-pashe-surface"
    />
  );
};
