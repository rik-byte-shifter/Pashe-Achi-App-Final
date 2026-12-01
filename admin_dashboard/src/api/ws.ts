import { getAccessToken } from './client';

const WS_BASE =
  import.meta.env.VITE_WS_BASE_URL ||
  (window.location.port !== '5173'
    ? `${window.location.protocol === 'https:' ? 'wss' : 'ws'}://${window.location.host}/ws`
    : 'ws://localhost:8000/ws');

export interface WsEnvelope {
  event_id: string;
  event_type: string;
  resource_id: string;
  occurred_at: string;
  data: Record<string, unknown>;
}

export function connectLiveSosSocket(
  onEvent: (ev: WsEnvelope) => void,
  onStatus: (connected: boolean) => void
): () => void {
  const token = getAccessToken();
  if (!token) return () => {};

  let closed = false;
  let ws: WebSocket | null = null;

  const connect = () => {
    if (closed) return;
    ws = new WebSocket(`${WS_BASE}?token=${encodeURIComponent(token)}`);
    ws.onopen = () => {
      onStatus(true);
      ws?.send(JSON.stringify({ action: 'subscribe', channel: 'sos:live' }));
    };
    ws.onmessage = (msg) => {
      try {
        const parsed = JSON.parse(msg.data) as WsEnvelope;
        if (parsed.event_type) {
          onEvent(parsed);
        }
      } catch {
        // ignore non-envelope control frames
      }
    };
    ws.onclose = () => {
      onStatus(false);
      if (!closed) {
        setTimeout(connect, 5000);
      }
    };
  };

  connect();
  return () => {
    closed = true;
    ws?.close();
  };
}
