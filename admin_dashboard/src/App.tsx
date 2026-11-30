import React, { useCallback, useEffect, useState } from 'react';
import {
  Activity,
  AlertTriangle,
  BarChart3,
  CheckCircle2,
  ClipboardList,
  History,
  LayoutDashboard,
  LogOut,
  MapPin,
  Radio,
  Shield,
  ShieldAlert,
  UserCog,
  Users,
} from 'lucide-react';
import { apiRequest } from './api/client';
import { connectLiveSosSocket } from './api/ws';
import { AuthProvider, useAuth } from './auth/AuthContext';
import { AnalyticsCharts } from './components/AnalyticsCharts';
import { HazardMap } from './components/HazardMap';
import { EmptyState, ErrorState, LoadingState, PaginationBar } from './components/StateViews';
import type {
  AuditLogItem,
  DangerAlertItem,
  DivisionResilience,
  OverviewStats,
  SosIncident,
  SystemHealth,
  UserProfile,
} from './types';

type SectionKey =
  | 'overview'
  | 'live_sos'
  | 'history'
  | 'alerts'
  | 'moderation'
  | 'map'
  | 'analytics'
  | 'users'
  | 'moderators'
  | 'audit'
  | 'health';

const PAGE_LIMIT = 20;

const LoginScreen: React.FC = () => {
  const { login } = useAuth();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  const onSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    setSubmitting(true);
    try {
      await login(email, password);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Login failed');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="flex min-h-screen items-center justify-center bg-pashe-bg p-4">
      <form
        onSubmit={onSubmit}
        className="w-full max-w-md rounded-2xl border border-slate-800 bg-pashe-surface p-8 shadow-2xl"
      >
        <div className="mb-6 flex items-center gap-3">
          <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-pashe-pink/20 text-pashe-pink">
            <Shield className="h-6 w-6" />
          </div>
          <div>
            <h1 className="text-lg font-bold text-white">Pashe Achi 2.0</h1>
            <p className="text-xs text-slate-400">Emergency Operations &amp; Moderation</p>
          </div>
        </div>
        {error && <div className="mb-4"><ErrorState message={error} /></div>}
        <label className="block text-xs font-medium text-slate-300">Email</label>
        <input
          type="email"
          required
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          className="mt-1 mb-4 w-full rounded-lg border border-slate-700 bg-pashe-bg px-3 py-2 text-sm text-white focus:border-pashe-aqua focus:outline-none"
        />
        <label className="block text-xs font-medium text-slate-300">Password</label>
        <input
          type="password"
          required
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          className="mt-1 mb-6 w-full rounded-lg border border-slate-700 bg-pashe-bg px-3 py-2 text-sm text-white focus:border-pashe-aqua focus:outline-none"
        />
        <button
          disabled={submitting}
          type="submit"
          className="w-full rounded-lg bg-pashe-pink py-2.5 text-sm font-semibold text-white hover:opacity-90 disabled:opacity-50"
        >
          {submitting ? 'Signing in...' : 'Sign in to Command Dashboard'}
        </button>
      </form>
    </div>
  );
};

const DashboardShell: React.FC = () => {
  const { user, isAdmin, logout } = useAuth();
  const [section, setSection] = useState<SectionKey>('overview');
  const [wsConnected, setWsConnected] = useState(false);

  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [offset, setOffset] = useState(0);

  const [overview, setOverview] = useState<OverviewStats | null>(null);
  const [liveSos, setLiveSos] = useState<SosIncident[]>([]);
  const [historySos, setHistorySos] = useState<SosIncident[]>([]);
  const [alerts, setAlerts] = useState<DangerAlertItem[]>([]);
  const [pendingAlerts, setPendingAlerts] = useState<DangerAlertItem[]>([]);
  const [divisions, setDivisions] = useState<DivisionResilience[]>([]);
  const [users, setUsers] = useState<UserProfile[]>([]);
  const [auditLogs, setAuditLogs] = useState<AuditLogItem[]>([]);
  const [health, setHealth] = useState<SystemHealth | null>(null);

  const loadSection = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      if (section === 'overview') {
        setOverview(await apiRequest<OverviewStats>('/admin/overview'));
      } else if (section === 'live_sos') {
        setLiveSos(await apiRequest<SosIncident[]>(`/admin/sos?view=live&limit=${PAGE_LIMIT}&offset=${offset}`));
      } else if (section === 'history') {
        setHistorySos(await apiRequest<SosIncident[]>(`/admin/sos?view=history&limit=${PAGE_LIMIT}&offset=${offset}`));
      } else if (section === 'alerts') {
        setAlerts(await apiRequest<DangerAlertItem[]>(`/admin/alerts?limit=${PAGE_LIMIT}&offset=${offset}`));
      } else if (section === 'moderation') {
        setPendingAlerts(await apiRequest<DangerAlertItem[]>(`/admin/alerts/pending?limit=${PAGE_LIMIT}&offset=${offset}`));
      } else if (section === 'map') {
        const [s, a] = await Promise.all([
          apiRequest<SosIncident[]>('/admin/sos?view=live&limit=50&offset=0'),
          apiRequest<DangerAlertItem[]>('/admin/alerts?limit=50&offset=0'),
        ]);
        setLiveSos(s);
        setAlerts(a);
      } else if (section === 'analytics') {
        setDivisions(await apiRequest<DivisionResilience[]>('/resilience/divisions'));
      } else if ((section === 'users' || section === 'moderators') && isAdmin) {
        setUsers(await apiRequest<UserProfile[]>(`/admin/users?limit=${PAGE_LIMIT}&offset=${offset}`));
      } else if (section === 'audit' && isAdmin) {
        setAuditLogs(await apiRequest<AuditLogItem[]>(`/admin/audit-logs?limit=${PAGE_LIMIT}&offset=${offset}`));
      } else if (section === 'health') {
        setHealth(await apiRequest<SystemHealth>('/admin/system-health'));
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load data');
    } finally {
      setLoading(false);
    }
  }, [section, offset, isAdmin]);

  useEffect(() => {
    loadSection();
  }, [loadSection]);

  useEffect(() => {
    return connectLiveSosSocket(
      (ev) => {
        if (ev.event_type === 'sos.created') {
          const item = ev.data as unknown as SosIncident;
          setLiveSos((prev) => [item, ...prev.filter((x) => x.id !== item.id)]);
        }
      },
      setWsConnected
    );
  }, []);

  const navItems: Array<{ key: SectionKey; label: string; icon: React.ReactNode; adminOnly?: boolean }> = [
    { key: 'overview', label: 'Overview', icon: <LayoutDashboard className="h-4 w-4" /> },
    { key: 'live_sos', label: 'Live SOS', icon: <Radio className="h-4 w-4 text-pashe-pink" /> },
    { key: 'history', label: 'Incident History', icon: <History className="h-4 w-4" /> },
    { key: 'alerts', label: 'Danger Alerts', icon: <AlertTriangle className="h-4 w-4" /> },
    { key: 'moderation', label: 'Moderation Queue', icon: <ShieldAlert className="h-4 w-4" /> },
    { key: 'map', label: 'Regional Hazard Map', icon: <MapPin className="h-4 w-4" /> },
    { key: 'analytics', label: 'Flood & Resilience', icon: <BarChart3 className="h-4 w-4" /> },
    { key: 'users', label: 'User Management', icon: <Users className="h-4 w-4" />, adminOnly: true },
    { key: 'moderators', label: 'Moderators', icon: <UserCog className="h-4 w-4" />, adminOnly: true },
    { key: 'audit', label: 'Audit Logs', icon: <ClipboardList className="h-4 w-4" />, adminOnly: true },
    { key: 'health', label: 'System Health', icon: <Activity className="h-4 w-4" /> },
  ];

  const moderate = async (id: string, decision: 'approve' | 'reject' | 'resolve') => {
    await apiRequest(`/admin/alerts/${id}/${decision}`, {
      method: 'POST',
      body: JSON.stringify({ reason: `Dashboard ${decision}` }),
    });
    loadSection();
  };

  const toggleModerator = async (u: UserProfile) => {
    const hasMod = u.roles.includes('moderator');
    await apiRequest(`/admin/users/${u.id}/roles`, {
      method: 'POST',
      body: JSON.stringify({ role: 'moderator', action: hasMod ? 'revoke' : 'grant' }),
    });
    loadSection();
  };

  return (
    <div className="flex min-h-screen bg-pashe-bg text-slate-100">
      <aside className="hidden w-64 flex-col border-r border-slate-800 bg-pashe-surface p-4 md:flex">
        <div className="mb-6 flex items-center gap-2.5 px-2">
          <Shield className="h-6 w-6 text-pashe-pink" />
          <div>
            <p className="text-sm font-bold text-white">Pashe Achi 2.0</p>
            <p className="text-[11px] text-slate-400">Command Center</p>
          </div>
        </div>
        <nav className="flex-1 space-y-1">
          {navItems
            .filter((n) => !n.adminOnly || isAdmin)
            .map((item) => (
              <button
                key={item.key}
                onClick={() => {
                  setOffset(0);
                  setSection(item.key);
                }}
                className={`flex w-full items-center gap-2.5 rounded-lg px-3 py-2 text-left text-xs font-medium transition ${
                  section === item.key
                    ? 'bg-pashe-card text-pashe-aqua'
                    : 'text-slate-400 hover:bg-pashe-card/50 hover:text-slate-200'
                }`}
              >
                {item.icon}
                <span>{item.label}</span>
              </button>
            ))}
        </nav>
        <div className="border-t border-slate-800 pt-3 text-xs">
          <p className="truncate font-semibold text-slate-200">{user?.display_name}</p>
          <p className="truncate text-[11px] text-slate-400">{user?.roles.join(', ')}</p>
          <button
            onClick={logout}
            className="mt-3 flex w-full items-center justify-center gap-2 rounded-lg border border-slate-700 py-1.5 text-slate-300 hover:bg-slate-800"
          >
            <LogOut className="h-3.5 w-3.5" /> Sign out
          </button>
        </div>
      </aside>

      <main className="flex-1 p-6">
        <header className="mb-6 flex flex-wrap items-center justify-between gap-3">
          <h2 className="text-xl font-bold text-white">
            {navItems.find((n) => n.key === section)?.label}
          </h2>
          <div className="flex items-center gap-3">
            <span
              className={`inline-flex items-center gap-1.5 rounded-full px-3 py-1 text-xs font-medium ${
                wsConnected
                  ? 'bg-emerald-500/15 text-emerald-300'
                  : 'bg-slate-800 text-slate-400'
              }`}
            >
              <span className={`h-2 w-2 rounded-full ${wsConnected ? 'bg-emerald-400' : 'bg-slate-500'}`} />
              {wsConnected ? 'Live SOS WS Connected' : 'WS Reconnecting'}
            </span>
          </div>
        </header>

        {error && <div className="mb-4"><ErrorState message={error} onRetry={loadSection} /></div>}
        {loading && <LoadingState />}

        {!loading && !error && section === 'overview' && overview && (
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3">
            {[
              ['Active SOS', overview.active_sos, 'text-pashe-pink'],
              ['Resolved SOS', overview.resolved_sos, 'text-emerald-400'],
              ['Pending Moderation', overview.pending_alerts, 'text-amber-400'],
              ['Active Danger Alerts', overview.active_alerts, 'text-pashe-aqua'],
              ['Total Users', overview.total_users, 'text-slate-100'],
              ['Pending Notification Jobs', overview.pending_notifications, 'text-sky-400'],
            ].map(([label, val, color]) => (
              <div key={String(label)} className="rounded-xl border border-slate-800 bg-pashe-card p-5">
                <p className="text-xs text-slate-400">{label}</p>
                <p className={`mt-2 text-3xl font-bold ${color}`}>{val}</p>
              </div>
            ))}
          </div>
        )}

        {!loading && !error && (section === 'live_sos' || section === 'history') && (
          <>
            {(section === 'live_sos' ? liveSos : historySos).length === 0 ? (
              <EmptyState title="No SOS incidents in this view" subtitle="Real-time incidents appear here automatically." />
            ) : (
              <div className="overflow-x-auto rounded-xl border border-slate-800 bg-pashe-card">
                <table className="w-full text-left text-xs">
                  <thead className="border-b border-slate-800 text-slate-400">
                    <tr>
                      <th className="p-3">ID</th>
                      <th className="p-3">Type</th>
                      <th className="p-3">Status</th>
                      <th className="p-3">Location</th>
                      <th className="p-3">Created</th>
                    </tr>
                  </thead>
                  <tbody>
                    {(section === 'live_sos' ? liveSos : historySos).map((s) => (
                      <tr key={s.id} className="border-b border-slate-800/60">
                        <td className="p-3 font-mono text-[11px]">{s.id.slice(0, 8)}…</td>
                        <td className="p-3">{s.event_type}</td>
                        <td className="p-3 font-semibold text-pashe-aqua">{s.status}</td>
                        <td className="p-3">
                          {s.latitude != null && s.longitude != null
                            ? `${s.latitude.toFixed(4)}, ${s.longitude.toFixed(4)}`
                            : 'Unavailable'}
                        </td>
                        <td className="p-3 text-slate-400">{new Date(s.created_at).toLocaleString()}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
            <PaginationBar
              offset={offset}
              limit={PAGE_LIMIT}
              count={(section === 'live_sos' ? liveSos : historySos).length}
              onChange={setOffset}
            />
          </>
        )}

        {!loading && !error && (section === 'alerts' || section === 'moderation') && (
          <>
            {(section === 'alerts' ? alerts : pendingAlerts).length === 0 ? (
              <EmptyState title="No alerts found" />
            ) : (
              <div className="space-y-3">
                {(section === 'alerts' ? alerts : pendingAlerts).map((a) => (
                  <div key={a.id} className="flex flex-wrap items-center justify-between gap-4 rounded-xl border border-slate-800 bg-pashe-card p-4">
                    <div>
                      <p className="text-sm font-semibold text-white">
                        [{a.alert_type}] {a.title}
                      </p>
                      <p className="mt-1 text-xs text-slate-400">
                        Severity {a.severity} · Status: {a.status} · {a.is_anonymous ? 'Anonymous' : 'Verified Reporter'}
                      </p>
                    </div>
                    <div className="flex gap-2">
                      <button onClick={() => moderate(a.id, 'approve')} className="rounded-lg bg-emerald-600 px-3 py-1.5 text-xs font-semibold text-white">Approve</button>
                      <button onClick={() => moderate(a.id, 'reject')} className="rounded-lg bg-rose-600 px-3 py-1.5 text-xs font-semibold text-white">Reject</button>
                      <button onClick={() => moderate(a.id, 'resolve')} className="rounded-lg bg-slate-700 px-3 py-1.5 text-xs font-semibold text-white">Resolve</button>
                    </div>
                  </div>
                ))}
              </div>
            )}
            <PaginationBar
              offset={offset}
              limit={PAGE_LIMIT}
              count={(section === 'alerts' ? alerts : pendingAlerts).length}
              onChange={setOffset}
            />
          </>
        )}

        {!loading && !error && section === 'map' && <HazardMap sosList={liveSos} alerts={alerts} />}
        {!loading && !error && section === 'analytics' && <AnalyticsCharts divisions={divisions} />}

        {!loading && !error && (section === 'users' || section === 'moderators') && (
          <>
            <div className="overflow-x-auto rounded-xl border border-slate-800 bg-pashe-card">
              <table className="w-full text-left text-xs">
                <thead className="border-b border-slate-800 text-slate-400">
                  <tr>
                    <th className="p-3">Name</th>
                    <th className="p-3">Email</th>
                    <th className="p-3">Roles</th>
                    <th className="p-3">Status</th>
                    <th className="p-3">Action</th>
                  </tr>
                </thead>
                <tbody>
                  {users
                    .filter((u) => section === 'users' || u.roles.includes('moderator') || u.roles.includes('admin'))
                    .map((u) => (
                      <tr key={u.id} className="border-b border-slate-800/60">
                        <td className="p-3 font-medium">{u.display_name}</td>
                        <td className="p-3 text-slate-400">{u.email}</td>
                        <td className="p-3">{u.roles.join(', ')}</td>
                        <td className="p-3">{u.account_status}</td>
                        <td className="p-3">
                          <button
                            onClick={() => toggleModerator(u)}
                            className="rounded-lg border border-slate-700 px-2.5 py-1 text-xs hover:bg-slate-800"
                          >
                            {u.roles.includes('moderator') ? 'Revoke Moderator' : 'Grant Moderator'}
                          </button>
                        </td>
                      </tr>
                    ))}
                </tbody>
              </table>
            </div>
            <PaginationBar offset={offset} limit={PAGE_LIMIT} count={users.length} onChange={setOffset} />
          </>
        )}

        {!loading && !error && section === 'audit' && (
          <>
            {auditLogs.length === 0 ? (
              <EmptyState title="No audit logs recorded yet" />
            ) : (
              <div className="space-y-2">
                {auditLogs.map((l) => (
                  <div key={l.id} className="rounded-lg border border-slate-800 bg-pashe-card px-4 py-2.5 text-xs">
                    <span className="font-semibold text-pashe-aqua">{l.action}</span> · {l.resource_type}{' '}
                    <span className="font-mono text-slate-400">{l.resource_id}</span> ·{' '}
                    <span className="text-slate-500">{new Date(l.created_at).toLocaleString()}</span>
                  </div>
                ))}
              </div>
            )}
            <PaginationBar offset={offset} limit={PAGE_LIMIT} count={auditLogs.length} onChange={setOffset} />
          </>
        )}

        {!loading && !error && section === 'health' && health && (
          <div className="rounded-xl border border-slate-800 bg-pashe-card p-6 text-sm">
            <div className="flex items-center gap-2 font-semibold text-emerald-400">
              <CheckCircle2 className="h-5 w-5" /> API Status: {health.api}
            </div>
            <p className="mt-3 text-xs text-slate-300">
              PostgreSQL: {health.database.status} · PostGIS: {health.database.postgis_version ?? 'N/A'}
            </p>
          </div>
        )}
      </main>
    </div>
  );
};

const Root: React.FC = () => {
  const { user, loading } = useAuth();
  if (loading) return <div className="p-10"><LoadingState label="Restoring session..." /></div>;
  return user ? <DashboardShell /> : <LoginScreen />;
};

export default function App() {
  return (
    <AuthProvider>
      <Root />
    </AuthProvider>
  );
}
