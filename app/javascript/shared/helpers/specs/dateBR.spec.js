import { formatDateBR, formatDateTimeBR, formatIsoDateBR } from '../dateBR';

describe('dateBR', () => {
  it('formatIsoDateBR vira dia/mes/ano sem mexer no fuso', () => {
    expect(formatIsoDateBR('2026-12-07')).toBe('07/12/2026');
    expect(formatIsoDateBR('2026-12-13T23:30:00-03:00')).toBe('13/12/2026');
    expect(formatIsoDateBR(null)).toBe('');
    expect(formatIsoDateBR('texto')).toBe('texto');
  });

  it('formatDateBR e formatDateTimeBR', () => {
    const date = new Date(2026, 11, 7, 14, 5);
    expect(formatDateBR(date)).toBe('07/12/2026');
    expect(formatDateTimeBR(date)).toBe('07/12/2026 14:05');
    expect(formatDateBR('invalida')).toBe('');
    expect(formatDateTimeBR(undefined)).toBe('');
  });
});
