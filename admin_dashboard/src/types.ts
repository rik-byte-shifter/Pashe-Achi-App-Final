export interface UserProfile {
  id: string;
  email: string | null;
  display_name: string;
  preferred_language: string;
  email_verified: boolean;
  roles: string[];
  account_status?: string;
  created_at: string;
}

export interface OverviewStats {
  active_sos: number;
  resolved_sos: number;
  pending_alerts: number;
  active_alerts: number;
  total_users: number;
  pending_notifications: number;
}

export interface SosIncident {
  id: string;
  user_id: string;
  event_type: string;
  status: string;
  latitude: number | null;
  longitude: number | null;
  is_automatic: boolean;
  is_stealth: boolean;
  description: string | null;
  created_at: string;
  acknowledged_at: string | null;
  resolved_at: string | null;
}

export interface DangerAlertItem {
  id: string;
  reporter_id: string | null;
  alert_type: string;
  title: string;
  description: string;
  latitude: number;
  longitude: number;
  location_name: string | null;
  severity: number;
  water_depth_level: number | null;
  status: string;
  is_anonymous: boolean;
  confirm_count: number;
  deny_count: number;
  created_at: string;
}

export interface DivisionResilience {
  division: string;
  latitude: number;
  longitude: number;
  score: number;
  band: string;
}

export interface AuditLogItem {
  id: number;
  actor_id: string | null;
  action: string;
  resource_type: string;
  resource_id: string | null;
  details: Record<string, unknown>;
  created_at: string;
}

export interface SystemHealth {
  api: string;
  database: {
    status: string;
    database?: string;
    postgis_version?: string | null;
    error?: string;
  };
}
