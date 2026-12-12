import { resolveApiUrl } from './yalla-api';

const RECORD_SEPARATOR = '\x1e';

export type SlotStatusChangedEvent = {
  courtId: string;
  date: string;
  fromHour: number;
  toHour: number;
  status: 'Available' | 'Held' | 'Booked' | 'Blocked';
  reason?: string | null;
  scheduleVersion: number;
  timestampUtc: string;
};

type SubscriptionTarget =
  | { kind: 'court'; id: string; date: string }
  | { kind: 'venue'; id: string; date: string };

/**
 * Lightweight SignalR JSON-protocol client over native browser WebSockets.
 * Tracks monotonic scheduleVersion per court/date and triggers REST reconciliation
 * whenever a reconnect or version gap occurs.
 */
export class ScheduleRealtimeClient {
  private ws: WebSocket | null = null;
  private disposed = false;
  private retryAttempt = 0;
  private reconnectTimer: number | null = null;
  private pingTimer: number | null = null;
  private invocationId = 1;
  private currentTarget: SubscriptionTarget | null = null;
  private versions = new Map<string, number>();

  constructor(
    private readonly getToken: () => string | null,
    private readonly onSlotChanged: (event: SlotStatusChangedEvent) => void,
    private readonly onReconcile: () => void,
    private readonly onConnectionState?: (connected: boolean) => void
  ) {}

  seedVersion(courtId: string, date: string, version: number) {
    this.versions.set(`${courtId}:${date}`, version);
  }

  subscribeCourt(courtId: string, date: string) {
    const next: SubscriptionTarget = { kind: 'court', id: courtId, date };
    const previous = this.currentTarget;
    this.currentTarget = next;

    if (this.ws?.readyState === WebSocket.OPEN) {
      if (previous) this.sendLeave(previous);
      this.sendJoin(next);
      return;
    }

    this.ensureConnected();
  }

  subscribeVenue(venueId: string, date: string) {
    const next: SubscriptionTarget = { kind: 'venue', id: venueId, date };
    const previous = this.currentTarget;
    this.currentTarget = next;

    if (this.ws?.readyState === WebSocket.OPEN) {
      if (previous) this.sendLeave(previous);
      this.sendJoin(next);
      return;
    }

    this.ensureConnected();
  }

  dispose() {
    this.disposed = true;
    if (this.reconnectTimer !== null) window.clearTimeout(this.reconnectTimer);
    if (this.pingTimer !== null) window.clearInterval(this.pingTimer);
    this.ws?.close();
    this.ws = null;
  }

  private ensureConnected() {
    if (this.disposed || this.ws) return;
    const token = this.getToken();
    if (!token) return;

    const httpHubUrl = resolveApiUrl('/hubs/schedule');
    const wsUrl = httpHubUrl.replace(/^http/i, 'ws') + `?access_token=${encodeURIComponent(token)}`;
    const socket = new WebSocket(wsUrl);
    this.ws = socket;

    socket.onopen = () => {
      this.retryAttempt = 0;
      socket.send(JSON.stringify({ protocol: 'json', version: 1 }) + RECORD_SEPARATOR);
      this.onConnectionState?.(true);

      this.pingTimer = window.setInterval(() => {
        if (socket.readyState === WebSocket.OPEN) {
          socket.send(JSON.stringify({ type: 6 }) + RECORD_SEPARATOR);
        }
      }, 15_000);

      if (this.currentTarget) {
        this.sendJoin(this.currentTarget);
      }
      this.onReconcile();
    };

    socket.onmessage = (msg) => {
      if (typeof msg.data !== 'string') return;
      const frames = msg.data.split(RECORD_SEPARATOR).filter(Boolean);
      for (const frame of frames) {
        try {
          const parsed = JSON.parse(frame);
          if (parsed.type === 1 && parsed.target === 'SlotStatusChanged' && Array.isArray(parsed.arguments)) {
            this.handleSlotEvent(parsed.arguments[0] as SlotStatusChangedEvent);
          }
        } catch {
          // Ignore handshake ack or ping frames
        }
      }
    };

    socket.onclose = () => {
      if (this.pingTimer !== null) {
        window.clearInterval(this.pingTimer);
        this.pingTimer = null;
      }
      this.ws = null;
      this.onConnectionState?.(false);
      if (!this.disposed) {
        const delayMs = Math.min(15_000, 1000 * Math.pow(2, this.retryAttempt++));
        this.reconnectTimer = window.setTimeout(() => this.ensureConnected(), delayMs);
      }
    };
  }

  private handleSlotEvent(event: SlotStatusChangedEvent) {
    if (!event?.courtId || !event?.date) return;
    const key = `${event.courtId}:${event.date}`;
    const prev = this.versions.get(key);

    if (prev !== undefined) {
      if (event.scheduleVersion <= prev) {
        return; // Duplicate or out-of-order old event
      }
      if (event.scheduleVersion > prev + 1) {
        this.versions.set(key, event.scheduleVersion);
        this.onReconcile();
        return;
      }
    }

    this.versions.set(key, event.scheduleVersion);
    this.onSlotChanged(event);
  }

  private sendJoin(target: SubscriptionTarget) {
    const method = target.kind === 'court' ? 'JoinCourtRoom' : 'JoinVenueRoom';
    this.sendInvocation(method, [target.id, target.date]);
  }

  private sendLeave(target: SubscriptionTarget) {
    const method = target.kind === 'court' ? 'LeaveCourtRoom' : 'LeaveVenueRoom';
    this.sendInvocation(method, [target.id, target.date]);
  }

  private sendInvocation(target: string, args: unknown[]) {
    if (this.ws?.readyState !== WebSocket.OPEN) return;
    this.ws.send(
      JSON.stringify({
        type: 1,
        invocationId: String(this.invocationId++),
        target,
        arguments: args,
      }) + RECORD_SEPARATOR
    );
  }
}
