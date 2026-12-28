import { removedOriginLabel } from '../ticketOrigin';

// Traducao de mentira: devolve a chave e os parametros, o que basta para ver
// qual texto foi escolhido.
const t = (key, params) => `${key}|${JSON.stringify(params)}`;

describe('removedOriginLabel', () => {
  it('devolve null sem informacao de chat, para o chamador mostrar "Manual"', () => {
    expect(removedOriginLabel(null, t)).toBeNull();
    expect(removedOriginLabel({}, t)).toBeNull();
  });

  it('diz que a conversa foi apagada, com a caixa e o numero', () => {
    const origin = {
      display_id: 1980,
      inbox_name: 'Whatsapp',
      removed: 'deleted',
    };
    expect(removedOriginLabel(origin, t)).toBe(
      'TICKET.DETAIL.ORIGIN.REMOVED_DELETED|{"inbox":"Whatsapp","id":1980}'
    );
  });

  it('diz que a conversa foi desvinculada', () => {
    const origin = { display_id: 7, inbox_name: 'Portal', removed: 'unlinked' };
    expect(removedOriginLabel(origin, t)).toContain('REMOVED_UNLINKED');
  });

  it('mostra so o numero quando a caixa nao e conhecida', () => {
    const origin = { display_id: 7, inbox_name: null, removed: 'deleted' };
    expect(removedOriginLabel(origin, t)).toBe(
      'TICKET.DETAIL.ORIGIN.REMOVED_NO_INBOX|{"id":7}'
    );
  });
});
