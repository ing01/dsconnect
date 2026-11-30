import axios from 'axios';
import conversationQueueCount from '../../conversationQueueCount';
import types from '../../../mutation-types';

const { getters, actions, mutations } = conversationQueueCount;

global.axios = axios;
vi.mock('axios');

describe('conversationQueueCount', () => {
  describe('#getters', () => {
    it('getQueueCount returns the stored count', () => {
      expect(getters.getQueueCount({ queueCount: 5 })).toBe(5);
    });
  });

  describe('#mutations', () => {
    it('sets the count, coercing non-numeric values to 0', () => {
      const state = { queueCount: 0, queueCountByTeam: {} };
      mutations[types.SET_CONVERSATION_QUEUE_COUNT](state, {
        total: 7,
        byTeam: { 4: 3 },
      });
      expect(state.queueCount).toBe(7);
      expect(getters.getTeamQueueCount(state)(4)).toBe(3);

      mutations[types.SET_CONVERSATION_QUEUE_COUNT](state, {});
      expect(state.queueCount).toBe(0);
      expect(getters.getTeamQueueCount(state)(4)).toBe(0);
    });
  });

  describe('#actions', () => {
    const commit = vi.fn();

    beforeEach(() => {
      commit.mockClear();
      axios.get.mockReset();
    });

    it('commits the queue count when the API succeeds', async () => {
      axios.get.mockResolvedValue({
        data: { meta: { queue_count: 3, queue_count_by_team: { 4: 2 } } },
      });

      await actions.get({ commit });

      expect(axios.get.mock.calls[0][1].params).toMatchObject({
        status: 'open',
        by_team: true,
      });
      expect(commit).toHaveBeenCalledWith(types.SET_CONVERSATION_QUEUE_COUNT, {
        total: 3,
        byTeam: { 4: 2 },
      });
    });

    it('does not commit when the API fails', async () => {
      axios.get.mockRejectedValue({ message: 'Incorrect header' });

      await actions.get({ commit });

      expect(commit).not.toHaveBeenCalled();
    });
  });
});
