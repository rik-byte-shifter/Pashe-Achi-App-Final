import React, { createContext, useContext, useEffect, useState } from 'react';
import { apiRequest, clearTokens, getAccessToken, setTokens } from '../api/client';
import type { UserProfile } from '../types';

interface AuthContextValue {
  user: UserProfile | null;
  loading: boolean;
  isAdmin: boolean;
  isModerator: boolean;
  login: (email: string, password: string) => Promise<void>;
  logout: () => Promise<void>;
}

const AuthContext = createContext<AuthContextValue | null>(null);

export const AuthProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [user, setUser] = useState<UserProfile | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const token = getAccessToken();
    if (!token) {
      setLoading(false);
      return;
    }
    apiRequest<UserProfile>('/auth/me')
      .then(setUser)
      .catch(() => {
        clearTokens();
        setUser(null);
      })
      .finally(() => setLoading(false));
  }, []);

  const login = async (email: string, password: string) => {
    const res = await apiRequest<{
      access_token: string;
      refresh_token: string;
      user: UserProfile;
    }>('/auth/login', {
      method: 'POST',
      body: JSON.stringify({
        email,
        password,
        device: { device_fingerprint: 'admin-web-dashboard', platform: 'web' },
      }),
    });
    if (!res.user.roles.includes('admin') && !res.user.roles.includes('moderator')) {
      throw new Error('Access denied: moderator or admin role required.');
    }
    setTokens(res.access_token, res.refresh_token);
    setUser(res.user);
  };

  const logout = async () => {
    try {
      await apiRequest('/auth/logout', { method: 'POST' });
    } finally {
      clearTokens();
      setUser(null);
    }
  };

  const roles = user?.roles ?? [];
  return (
    <AuthContext.Provider
      value={{
        user,
        loading,
        isAdmin: roles.includes('admin'),
        isModerator: roles.includes('moderator') || roles.includes('admin'),
        login,
        logout,
      }}
    >
      {children}
    </AuthContext.Provider>
  );
};

export function useAuth(): AuthContextValue {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error('useAuth must be used inside AuthProvider');
  return ctx;
}
