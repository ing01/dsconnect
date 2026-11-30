import { mount } from '@vue/test-utils';
import InboxCard from 'dashboard/components-next/Inbox/InboxCard.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import { mutations } from 'dashboard/store/modules/notifications/mutations';
import types from 'dashboard/store/mutation-types';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const card = (inboxItem = {}) =>
  mount(InboxCard, {
    props: {
      inboxItem: {
        notificationType: 'ticket_mention',
        primaryActorType: 'Ticket',
        primaryActor: { id: 7, displayId: 38038 },
        pushMessageBody: 'Bruno: confere',
        ...inboxItem,
      },
    },
    global: {
      stubs: { Avatar: true, Icon: true, InboxContextMenu: true },
      directives: { tooltip: {}, dompurifyHtml: {} },
    },
  });
const nome = wrapper => wrapper.findComponent(Avatar).props('name');

describe('cartao do aviso de ticket', () => {
  it('mostra quem escreveu o comentario', () => {
    const wrapper = card({
      secondaryActor: { id: 1, content: 'x', user: { id: 2, name: 'Bruno' } },
    });

    expect(nome(wrapper)).toBe('Bruno');
  });

  it('mostra quem escreveu a mensagem ao cliente', () => {
    const wrapper = card({ secondaryActor: { id: 1, authorName: 'Carla' } });

    expect(nome(wrapper)).toBe('Carla');
  });

  it('diz o numero do ticket', () => {
    expect(card().text()).toContain('INBOX.TYPES_NEXT.TICKET_MENTION · #38038');
  });

  it('o aviso do chat interno continua com o remetente', () => {
    const wrapper = card({
      notificationType: 'internal_chat_message',
      primaryActorType: 'ChatMessage',
      primaryActor: { id: 3 },
      secondaryActor: { id: 4, name: 'Ana' },
    });

    expect(nome(wrapper)).toBe('Ana');
    expect(wrapper.text()).not.toContain('· #');
  });
});

describe('lista de avisos', () => {
  it('ticket e conversa com o mesmo numero nao se substituem', () => {
    const state = { records: {} };
    const aviso = (id, tipo) => ({
      id,
      primary_actor_id: 5,
      primary_actor_type: tipo,
    });

    mutations[types.SET_NOTIFICATIONS](state, [
      aviso(1, 'Conversation'),
      aviso(2, 'Ticket'),
    ]);
    expect(Object.keys(state.records)).toEqual(['1', '2']);

    mutations[types.SET_NOTIFICATIONS](state, [aviso(3, 'Ticket')]);
    expect(Object.keys(state.records)).toEqual(['1', '3']);
  });
});
