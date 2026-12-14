import { mount, flushPromises, RouterLinkStub } from '@vue/test-utils';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import AiAttendanceReports from '../AiAttendanceReports.vue';
import AiAttendanceReportsAPI from 'dashboard/api/aiAttendanceReports';
import { downloadBlob } from 'dashboard/helper/downloadHelper';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', async () => {
  const { ref } = await import('vue');
  return {
    useStore: () => ({ dispatch: vi.fn() }),
    useMapGetter: getter => ref(getter === 'getCurrentAccountId' ? 1 : []),
  };
});
vi.mock('dashboard/helper/downloadHelper', () => ({ downloadBlob: vi.fn() }));
vi.mock('dashboard/api/aiAttendanceReports', () => ({
  default: {
    fetch: vi.fn(),
    conversation: vi.fn(),
    requestFullExport: vi.fn(),
    fullExportStatus: vi.fn(),
    downloadFullExport: vi.fn(),
  },
}));

const response = {
  data: {
    payload: [
      {
        id: 9,
        display_id: 2336,
        contact: 'Maria',
        outcome_label: 'Passada ao suporte',
        not_understood: true,
        handoff_reason: 'erro na nota',
      },
    ],
    summary: {
      total: 3,
      resolved: 1,
      handed_off: 1,
      taken_over: 1,
      with_ai: 0,
      no_request: 0,
      not_understood: 1,
    },
    meta: { count: 1, page: 1, per_page: 25 },
  },
};

const mountPage = async () => {
  const wrapper = mount(AiAttendanceReports, {
    global: {
      stubs: {
        RouterLink: RouterLinkStub,
        Spinner: true,
        Dialog: {
          template: '<div><slot /></div>',
          methods: { open() {} },
        },
        Button: {
          props: ['label', 'disabled'],
          emits: ['click'],
          template:
            '<button :disabled="disabled" @click="$emit(\'click\')">{{ label }}</button>',
        },
      },
    },
  });
  await flushPromises();
  return wrapper;
};

describe('AiAttendanceReports', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    AiAttendanceReportsAPI.fetch.mockResolvedValue(response);
    AiAttendanceReportsAPI.requestFullExport.mockResolvedValue({
      data: { id: 7, status: 'pending' },
    });
    AiAttendanceReportsAPI.fullExportStatus.mockResolvedValue({
      data: { status: 'completed' },
    });
    AiAttendanceReportsAPI.downloadFullExport.mockResolvedValue({
      data: new Blob(),
      headers: {},
    });
  });

  it('shows the totals and each conversation with its link', async () => {
    const wrapper = await mountPage();

    expect(wrapper.get('[data-testid="ai-card-total"]').text()).toContain('3');
    expect(wrapper.get('[data-testid="ai-row"]').text()).toContain(
      'erro na nota'
    );
    expect(wrapper.getComponent(RouterLinkStub).props('to')).toBe(
      '/app/accounts/1/conversations/2336'
    );
  });

  it('opens the whole conversation', async () => {
    AiAttendanceReportsAPI.conversation.mockResolvedValue({
      data: {
        messages: [
          {
            id: 1,
            role: 'customer',
            content: 'A nota foi rejeitada',
            attachments: [],
          },
        ],
      },
    });
    const wrapper = await mountPage();

    await wrapper.get('[data-testid="ai-view-conversation"]').trigger('click');
    await flushPromises();

    expect(AiAttendanceReportsAPI.conversation).toHaveBeenCalledWith(2336);
    expect(wrapper.get('[data-testid="ai-conversation"]').text()).toContain(
      'A nota foi rejeitada'
    );
  });

  it('builds the full conversations file in the background', async () => {
    AiAttendanceReportsAPI.fullExportStatus.mockResolvedValueOnce({
      data: { status: 'processing' },
    });
    const wrapper = await mountPage();
    vi.useFakeTimers();

    await wrapper.get('[data-testid="ai-include-messages"]').setValue(true);
    await wrapper.get('[data-testid="ai-export-xlsx"]').trigger('click');
    await vi.advanceTimersByTimeAsync(6000);
    vi.useRealTimers();

    expect(AiAttendanceReportsAPI.requestFullExport).toHaveBeenCalledWith(
      'xlsx',
      expect.objectContaining({ include_messages: true })
    );
    expect(AiAttendanceReportsAPI.downloadFullExport).toHaveBeenCalledWith(7);
    expect(downloadBlob).toHaveBeenCalled();
  });

  it('shows the whole record when asked', async () => {
    AiAttendanceReportsAPI.fetch.mockResolvedValue({
      data: {
        ...response.data,
        themes: [['Nota fiscal', 1]],
        payload: [
          {
            ...response.data.payload[0],
            steps: ['IA orientou'],
            done: '• IA orientou',
          },
        ],
      },
    });
    const wrapper = await mountPage();

    expect(wrapper.get('[data-testid="ai-themes"]').text()).toContain(
      'Nota fiscal'
    );
    expect(wrapper.text()).not.toContain('IA orientou');
    await wrapper.get('[data-testid="ai-details"]').trigger('click');
    expect(wrapper.text()).toContain('IA orientou');
  });

  it('filters by the clicked card and exports with the same filter', async () => {
    const wrapper = await mountPage();

    await wrapper
      .get('[data-testid="ai-card-not_understood"]')
      .trigger('click');
    await flushPromises();
    vi.useFakeTimers();
    await wrapper.get('[data-testid="ai-export-pdf"]').trigger('click');
    await vi.advanceTimersByTimeAsync(3000);
    vi.useRealTimers();

    expect(AiAttendanceReportsAPI.fetch).toHaveBeenLastCalledWith(
      expect.objectContaining({ outcome: 'not_understood' })
    );
    expect(AiAttendanceReportsAPI.requestFullExport).toHaveBeenCalledWith(
      'pdf',
      expect.objectContaining({
        outcome: 'not_understood',
        include_messages: false,
      })
    );
    expect(downloadBlob).toHaveBeenCalledWith(
      expect.any(Blob),
      'atendimentos-ia.pdf',
      undefined
    );
  });
});
