import {
  attendantConfigFromBot,
  attendantPayload,
  isAgentUrl,
  needsUrl,
} from '../attendantAgentConfig';
import { appendAttendantFields } from 'dashboard/store/modules/agentBots';

const form = extra => ({
  botType: 'attendant',
  ...attendantConfigFromBot(),
  ...extra,
});

describe('Agente de atendimento: configuracao do bot', () => {
  it('webhook e agente pedem endereco; fluxo nao', () => {
    expect(needsUrl('webhook')).toBe(true);
    expect(needsUrl('attendant')).toBe(true);
    expect(needsUrl('flow')).toBe(false);
  });

  it('aceita o endereco interno do agente, sem ponto no host', () => {
    expect(isAgentUrl('http://dsconnect-atendimento:3340')).toBe(true);
    expect(isAgentUrl('https://agente.exemplo.com')).toBe(true);
    expect(isAgentUrl('dsconnect-atendimento:3340')).toBe(false);
    expect(isAgentUrl('ftp://agente')).toBe(false);
  });

  it('le o bot salvo, sem nunca trazer o token', () => {
    expect(
      attendantConfigFromBot({
        auth_token_configured: true,
        bot_config: {
          timeout_seconds: '20',
          default_queue_id: '4',
          holding_queue_id: '9',
          ticket_team_id: 7,
          ticket_column_id: '65',
          handoff_column_id: '2',
        },
      })
    ).toEqual({
      authToken: '',
      authTokenConfigured: true,
      timeoutSeconds: '20',
      defaultQueueId: 4,
      holdingQueueId: 9,
      ticketTeamId: 7,
      ticketColumnId: 65,
      handoffColumnId: 2,
    });
  });

  it('manda a configuracao e o token so quando digitado', () => {
    const payload = attendantPayload(
      form({
        authToken: ' abc ',
        timeoutSeconds: '15',
        defaultQueueId: 4,
        holdingQueueId: 9,
        ticketTeamId: 7,
        ticketColumnId: 65,
        handoffColumnId: 2,
      })
    );

    expect(payload).toEqual({
      auth_token: 'abc',
      bot_config: {
        timeout_seconds: 15,
        default_queue_id: 4,
        holding_queue_id: 9,
        ticket_team_id: 7,
        ticket_column_id: 65,
        handoff_column_id: 2,
      },
    });
    expect(attendantPayload(form({ authToken: '' }))).not.toHaveProperty(
      'auth_token'
    );
  });

  it('sem Mesa, o estagio nao vai', () => {
    expect(
      attendantPayload(form({ ticketColumnId: 65 })).bot_config.ticket_column_id
    ).toBeNull();
  });

  it('outros tipos de bot nao mandam nada do agente', () => {
    expect(attendantPayload(form({ botType: 'webhook' }))).toEqual({});
  });

  it('no envio, cada campo vai separado e vazio limpa', () => {
    const formData = new FormData();
    appendAttendantFields(formData, {
      auth_token: 'abc',
      bot_config: { timeout_seconds: 15, default_queue_id: null },
    });

    expect(formData.get('bot_config[timeout_seconds]')).toBe('15');
    expect(formData.get('bot_config[default_queue_id]')).toBe('');
    expect(formData.get('auth_token')).toBe('abc');
  });
});
