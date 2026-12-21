import TicketsAPI from '../tickets';

describe('TicketsAPI#summarizeConversation', () => {
  const originalAxios = window.axios;

  beforeEach(() => vi.useFakeTimers());
  afterEach(() => {
    vi.useRealTimers();
    window.axios = originalAxios;
  });

  it('keeps asking while the summary is being generated', async () => {
    const post = vi
      .fn()
      .mockResolvedValueOnce({ data: { pending: true } })
      .mockResolvedValueOnce({ data: { message: 'Resumo' } });
    window.axios = { post };

    const request = TicketsAPI.summarizeConversation(7);
    await vi.advanceTimersByTimeAsync(2000);

    expect((await request).data.message).toBe('Resumo');
    expect(post).toHaveBeenLastCalledWith(
      expect.stringContaining('/7/summarize_conversation'),
      { waiting: true },
      { signal: undefined }
    );
  });
});
