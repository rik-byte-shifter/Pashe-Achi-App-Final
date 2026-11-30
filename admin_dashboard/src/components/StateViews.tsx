import React from 'react';

export const LoadingState: React.FC<{ label?: string }> = ({ label = 'Loading data...' }) => (
  <div className="flex items-center justify-center rounded-xl border border-slate-800 bg-pashe-card p-10 text-slate-400">
    <div className="mr-3 h-5 w-5 animate-spin rounded-full border-2 border-pashe-aqua border-t-transparent" />
    <span>{label}</span>
  </div>
);

export const EmptyState: React.FC<{ title: string; subtitle?: string }> = ({ title, subtitle }) => (
  <div className="rounded-xl border border-slate-800 bg-pashe-card p-10 text-center">
    <p className="text-sm font-semibold text-slate-200">{title}</p>
    {subtitle && <p className="mt-1 text-xs text-slate-400">{subtitle}</p>}
  </div>
);

export const ErrorState: React.FC<{ message: string; onRetry?: () => void }> = ({
  message,
  onRetry,
}) => (
  <div className="flex items-center justify-between rounded-xl border border-rose-500/40 bg-rose-950/30 p-4 text-sm text-rose-200">
    <span>{message}</span>
    {onRetry && (
      <button
        onClick={onRetry}
        className="rounded-lg bg-rose-600 px-3 py-1 text-xs font-semibold text-white hover:bg-rose-500"
      >
        Retry
      </button>
    )}
  </div>
);

export const PaginationBar: React.FC<{
  offset: number;
  limit: number;
  count: number;
  onChange: (nextOffset: number) => void;
}> = ({ offset, limit, count, onChange }) => (
  <div className="mt-4 flex items-center justify-between text-xs text-slate-400">
    <span>
      Showing {count === 0 ? 0 : offset + 1}–{offset + count}
    </span>
    <div className="flex gap-2">
      <button
        disabled={offset === 0}
        onClick={() => onChange(Math.max(0, offset - limit))}
        className="rounded-lg border border-slate-700 bg-pashe-surface px-3 py-1.5 text-slate-200 disabled:opacity-40"
      >
        Previous
      </button>
      <button
        disabled={count < limit}
        onClick={() => onChange(offset + limit)}
        className="rounded-lg border border-slate-700 bg-pashe-surface px-3 py-1.5 text-slate-200 disabled:opacity-40"
      >
        Next
      </button>
    </div>
  </div>
);
