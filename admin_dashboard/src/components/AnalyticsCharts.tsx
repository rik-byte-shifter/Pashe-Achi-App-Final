import React from 'react';
import {
  Bar,
  BarChart,
  CartesianGrid,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts';
import type { DivisionResilience } from '../types';

export const AnalyticsCharts: React.FC<{
  divisions: DivisionResilience[];
}> = ({ divisions }) => {
  return (
    <div className="rounded-xl border border-slate-800 bg-pashe-card p-5">
      <h3 className="mb-4 text-sm font-semibold text-slate-200">
        Bangladesh Division Resilience Scores (0–100)
      </h3>
      <div className="h-72 w-full">
        <ResponsiveContainer width="100%" height="100%">
          <BarChart data={divisions}>
            <CartesianGrid strokeDasharray="3 3" stroke="#1e293b" />
            <XAxis dataKey="division" stroke="#94a3b8" fontSize={12} />
            <YAxis stroke="#94a3b8" domain={[0, 100]} fontSize={12} />
            <Tooltip
              contentStyle={{
                backgroundColor: '#111827',
                borderColor: '#334155',
                color: '#f8fafc',
              }}
            />
            <Bar dataKey="score" fill="#22D3EE" radius={[6, 6, 0, 0]} />
          </BarChart>
        </ResponsiveContainer>
      </div>
    </div>
  );
};
