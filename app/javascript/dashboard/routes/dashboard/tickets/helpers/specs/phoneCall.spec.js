import { canFlagPhoneCall, isSupportTeamName } from '../phoneCall';

describe('isSupportTeamName', () => {
  it('reconhece a Mesa de Suporte, com ou sem acento e maiuscula', () => {
    expect(isSupportTeamName('Suporte')).toBe(true);
    expect(isSupportTeamName('Mesa Suporte')).toBe(true);
    expect(isSupportTeamName('SUPORTE TÉCNICO')).toBe(true);
  });

  it('nao reconhece as outras Mesas', () => {
    expect(isSupportTeamName('Implantação')).toBe(false);
    expect(isSupportTeamName('Desenvolvimento')).toBe(false);
    expect(isSupportTeamName('')).toBe(false);
    expect(isSupportTeamName(undefined)).toBe(false);
  });
});

describe('canFlagPhoneCall', () => {
  it('libera na Mesa de Suporte', () => {
    expect(canFlagPhoneCall('Mesa Suporte')).toBe(true);
  });

  it('nao libera em outra Mesa', () => {
    expect(canFlagPhoneCall('Implantação')).toBe(false);
  });

  it('mantem liberado o ticket ja marcado, mesmo fora do Suporte', () => {
    expect(canFlagPhoneCall('Implantação', true)).toBe(true);
  });
});
