import { mount } from '@vue/test-utils';
import DestinationSelector from '../DestinationSelector.vue';
import {
  createConversationPayload,
  createWhatsAppConversationPayload,
} from 'dashboard/store/modules/contactConversations';

const dispatch = vi.fn();

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/store', async () => {
  const { computed } = await import('vue');
  const data = {
    'teams/getTeams': [
      { id: 2, name: 'suporte' },
      { id: 3, name: 'comercial' },
      { id: 4, name: 'projetos', handles_conversations: false },
    ],
    'queues/getQueues': [
      { id: 10, name: 'N1', team_id: 2, active: true },
      { id: 11, name: 'Antiga', team_id: 2, active: false },
    ],
  };
  return {
    useStore: () => ({ dispatch }),
    useMapGetter: name => computed(() => data[name]),
  };
});

const mountSelector = (modelValue = null) =>
  mount(DestinationSelector, { props: { modelValue } });
const select = wrapper => wrapper.find('[data-testid="compose-destination"]');
const last = wrapper => wrapper.emitted('update:modelValue').at(-1)[0];

describe('DestinationSelector', () => {
  it('lista as filas ativas (com o time) e os times que atendem conversa', () => {
    const wrapper = mountSelector();

    const options = wrapper.findAll('option').map(option => option.text());
    expect(options).toEqual([
      'COMPOSE_NEW_CONVERSATION.FORM.DESTINATION.NONE',
      'N1 (suporte)',
      'comercial',
      'suporte',
    ]);
    expect(dispatch).toHaveBeenCalledWith('queues/get');
  });

  it('escolher a fila leva o time dela', async () => {
    const wrapper = mountSelector();

    await select(wrapper).setValue('queue:10');

    expect(last(wrapper)).toEqual({ teamId: 2, queueId: 10 });
  });

  it('escolher so o time, e voltar a nao definir', async () => {
    const wrapper = mountSelector();

    await select(wrapper).setValue('team:3');
    expect(last(wrapper)).toEqual({ teamId: 3, queueId: null });

    await select(wrapper).setValue('');
    expect(last(wrapper)).toBeNull();
  });

  it('mostra o que ja estava escolhido', () => {
    expect(
      select(mountSelector({ teamId: 2, queueId: 10 })).element.value
    ).toBe('queue:10');
  });
});

describe('o pedido de criacao leva o time e a fila', () => {
  const params = {
    inboxId: 1,
    sourceId: 'x',
    assigneeId: 9,
    contactId: 5,
    message: { content: 'oi' },
    teamId: 2,
    queueId: 10,
  };

  it('no envio com anexo/e-mail (FormData)', () => {
    const payload = createConversationPayload({ params, contactId: 5 });

    expect(payload.get('team_id')).toBe('2');
    expect(payload.get('queue_id')).toBe('10');
  });

  it('no envio de WhatsApp, e nada quando nao foi escolhido', () => {
    expect(createWhatsAppConversationPayload({ params })).toMatchObject({
      team_id: 2,
      queue_id: 10,
    });

    const empty = createWhatsAppConversationPayload({
      params: { ...params, teamId: undefined, queueId: null },
    });
    expect(empty).not.toHaveProperty('team_id');
    expect(empty).not.toHaveProperty('queue_id');
  });
});
