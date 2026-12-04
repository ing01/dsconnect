import {
  EXPORT_KINDS,
  buildFilters,
  emptyFilters,
  isActiveExport,
} from '../exportKinds';

describe('buildFilters', () => {
  it('sends only filled filters, in API format', () => {
    const form = {
      ...emptyFilters(),
      createdFrom: '2026-01-01',
      createdTo: '2026-01-31',
      status: 'open',
      teamId: '7',
    };
    expect(buildFilters('tickets', form)).toEqual({
      created_from: '2026-01-01',
      created_to: '2026-01-31',
      status: 'open',
      team_id: '7',
    });
  });

  it('drops blank values', () => {
    expect(buildFilters('tickets', emptyFilters())).toEqual({});
  });

  it('drops filters the kind does not show', () => {
    const form = { ...emptyFilters(), status: 'open', teamId: '7' };
    expect(buildFilters('contacts', form)).toEqual({});
    expect(buildFilters('conversations', { ...form, inboxId: '3' })).toEqual({
      status: 'open',
      inbox_id: '3',
    });
  });

  it('team export has no filters', () => {
    expect(EXPORT_KINDS.find(kind => kind.key === 'team').filters).toEqual([]);
  });
});

describe('isActiveExport', () => {
  it('is true only while pending or processing', () => {
    expect(isActiveExport({ status: 'pending' })).toBe(true);
    expect(isActiveExport({ status: 'processing' })).toBe(true);
    expect(isActiveExport({ status: 'completed' })).toBe(false);
    expect(isActiveExport({ status: 'failed' })).toBe(false);
  });
});
