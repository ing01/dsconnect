import { createLatestRequestGuard } from '../latestRequest';

describe('createLatestRequestGuard', () => {
  it('only the last requested token is the latest', () => {
    const guard = createLatestRequestGuard();
    const first = guard.next();
    const second = guard.next();

    expect(guard.isLatest(first)).toBe(false);
    expect(guard.isLatest(second)).toBe(true);
  });

  it('drops the answer of a slow older request', async () => {
    const guard = createLatestRequestGuard();
    let shown = null;

    const run = async (value, delay) => {
      const token = guard.next();
      await new Promise(resolve => {
        setTimeout(resolve, delay);
      });
      if (!guard.isLatest(token)) return;
      shown = value;
    };

    vi.useFakeTimers();
    const slowFullList = run('lista inteira', 100);
    const fastSearch = run('Acme', 10);
    await vi.advanceTimersByTimeAsync(200);
    await Promise.all([slowFullList, fastSearch]);
    vi.useRealTimers();

    expect(shown).toBe('Acme');
  });
});
