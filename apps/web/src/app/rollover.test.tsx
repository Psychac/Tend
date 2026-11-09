import { cleanup, screen, waitFor } from '@testing-library/react';
import { createActivity } from '@tend/application';
import { createNodeSqliteDatabase } from '@tend/infrastructure/testing';
import { createServices } from './providers/AppProvider';
import { renderApp } from './test-utils';

const ZONE = Intl.DateTimeFormat().resolvedOptions().timeZone;

beforeEach(() => {
  // Only Date is faked; timers stay real.
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(new Date('2026-11-05T06:30:00.000Z'));
});
afterEach(() => {
  cleanup();
  vi.useRealTimers();
});

describe('an app left open past midnight (N6, A4)', () => {
  it('moves yesterday’s item to Overdue without a reload', async () => {
    const db = createNodeSqliteDatabase();
    const { deps } = createServices(db);
    const created = await createActivity(deps, {
      name: 'Water plants',
      type: 'routine',
      schedule: {
        strategy: { kind: 'calendar', interval: { every: 1, unit: 'day' } },
        timeZone: ZONE,
        startsOn: '2026-11-05',
      },
    });
    if (!created.ok) throw new Error(created.error.message);

    renderApp('/', { db, dayCheckMs: 30 });
    expect(await screen.findByRole('region', { name: 'Due today' })).toBeInTheDocument();
    expect(screen.queryByRole('region', { name: 'Overdue' })).not.toBeInTheDocument();

    // A day passes while the tab stays open and visible.
    vi.setSystemTime(new Date('2026-11-06T06:30:00.000Z'));

    await waitFor(() =>
      expect(screen.getByRole('region', { name: 'Overdue' })).toBeInTheDocument(),
    );
  });
});
