import { describe, expect, it, vi } from 'vitest';

import {
  createProviderRefusalAlerts,
  providerRefusalAlertAfterMs,
  providerRefusalAlertIntervalMs,
  providerRefusalStretchGapMs
} from './providerRefusalAlerts.js';

const minute = 60_000;

const setup = () => {
  let clock = Date.parse('2026-12-08T03:00:00.000Z');
  const onAlert = vi.fn();
  const alerts = createProviderRefusalAlerts({ onAlert, nowMs: () => clock });
  return { alerts, onAlert, advance: (ms: number) => { clock += ms; } };
};

describe('provider refusal alerts', () => {
  it.each(['NO_CREDITS', 'UNAUTHORIZED'] as const)('alerts at once for %s, then at most once an hour', (reason) => {
    const { alerts, onAlert, advance } = setup();

    alerts.noteRefusal({ reason });
    expect(onAlert).toHaveBeenCalledExactlyOnceWith({ reason, refusingForMinutes: 0 });

    // The pause ends and the next try is refused again: no second push yet.
    advance(10 * minute);
    alerts.noteRefusal({ reason });
    advance(10 * minute);
    alerts.noteRefusal({ reason });
    expect(onAlert).toHaveBeenCalledOnce();

    advance(providerRefusalAlertIntervalMs);
    alerts.noteRefusal({ reason });
    expect(onAlert).toHaveBeenCalledTimes(2);
  });

  it.each(['UNAVAILABLE', 'RATE_LIMITED'] as const)('alerts for %s only after refusals have lasted 30 minutes', (reason) => {
    const { alerts, onAlert, advance } = setup();

    for (let elapsed = 0; elapsed < providerRefusalAlertAfterMs; elapsed += 5 * minute) {
      alerts.noteRefusal({ reason });
      advance(5 * minute);
    }
    expect(onAlert).not.toHaveBeenCalled();

    alerts.noteRefusal({ reason });
    expect(onAlert).toHaveBeenCalledExactlyOnceWith({ reason, refusingForMinutes: 30 });

    advance(5 * minute);
    alerts.noteRefusal({ reason });
    expect(onAlert).toHaveBeenCalledOnce();
  });

  it('starts over when a post goes through', () => {
    const { alerts, onAlert, advance } = setup();

    alerts.noteRefusal({ reason: 'UNAVAILABLE' });
    advance(20 * minute);
    alerts.noteRefusal({ reason: 'UNAVAILABLE' });
    alerts.noteAccepted();
    advance(5 * minute);
    alerts.noteRefusal({ reason: 'UNAVAILABLE' });
    advance(20 * minute);
    alerts.noteRefusal({ reason: 'UNAVAILABLE' });

    expect(onAlert).not.toHaveBeenCalled();
  });

  it('starts over after a long quiet gap between refusals', () => {
    const { alerts, onAlert, advance } = setup();

    alerts.noteRefusal({ reason: 'RATE_LIMITED' });
    advance(providerRefusalStretchGapMs + minute);
    alerts.noteRefusal({ reason: 'RATE_LIMITED' });

    expect(onAlert).not.toHaveBeenCalled();
  });

  it('never lets a failing alert reach publishing', () => {
    const alerts = createProviderRefusalAlerts({
      onAlert: () => { throw new Error('push down'); },
      nowMs: () => Date.now()
    });
    const rejecting = createProviderRefusalAlerts({
      onAlert: async () => { throw new Error('push down'); },
      nowMs: () => Date.now()
    });

    expect(() => alerts.noteRefusal({ reason: 'NO_CREDITS' })).not.toThrow();
    expect(() => rejecting.noteRefusal({ reason: 'UNAUTHORIZED' })).not.toThrow();
  });
});
