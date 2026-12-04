import { mount, flushPromises } from '@vue/test-utils';
import ExportTab from '../components/ExportTab.vue';
import DataExportsAPI from 'dashboard/api/dataExports';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', async () => {
  const { ref } = await import('vue');
  return { useMapGetter: () => ref([]) };
});
vi.mock('dashboard/api/dataExports', () => ({
  default: { get: vi.fn(), create: vi.fn(), download: vi.fn() },
}));

const ButtonStub = {
  name: 'Button',
  props: { label: { type: String, default: '' } },
  emits: ['click'],
  template: `<button :data-label="label" @click="$emit('click')">{{ label }}</button>`,
};

const mountTab = () =>
  mount(ExportTab, {
    global: {
      stubs: {
        Button: ButtonStub,
        Icon: true,
        Select: true,
        ClearableDateInput: true,
      },
    },
  });

const row = (overrides = {}) => ({
  id: 1,
  kind: 'tickets',
  status: 'completed',
  filters: {},
  row_count: 10,
  requested_by: 'Ana',
  created_at: 1700000000,
  downloadable: true,
  ...overrides,
});

describe('ExportTab', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    DataExportsAPI.get.mockResolvedValue({ data: { payload: [] } });
    DataExportsAPI.create.mockResolvedValue({
      data: row({ status: 'pending' }),
    });
  });

  it('requests the export of the clicked kind', async () => {
    const wrapper = mountTab();
    await flushPromises();
    const buttons = wrapper.findAll(
      'button[data-label="DATA_IMPORTS.EXPORT.ACTION"]'
    );
    expect(buttons).toHaveLength(6);
    await buttons[2].trigger('click');
    await flushPromises();
    expect(DataExportsAPI.create).toHaveBeenCalledWith({
      kind: 'tickets',
      filters: {},
    });
    wrapper.unmount();
  });

  it('lists a finished export with a download button', async () => {
    DataExportsAPI.get.mockResolvedValue({ data: { payload: [row()] } });
    const wrapper = mountTab();
    await flushPromises();
    expect(
      wrapper
        .find('button[data-label="DATA_IMPORTS.EXPORT.RECENT.DOWNLOAD"]')
        .exists()
    ).toBe(true);
    wrapper.unmount();
  });

  it('shows expired instead of download when the file is gone', async () => {
    DataExportsAPI.get.mockResolvedValue({
      data: { payload: [row({ downloadable: false })] },
    });
    const wrapper = mountTab();
    await flushPromises();
    expect(
      wrapper
        .find('button[data-label="DATA_IMPORTS.EXPORT.RECENT.DOWNLOAD"]')
        .exists()
    ).toBe(false);
    expect(wrapper.text()).toContain('DATA_IMPORTS.EXPORT.RECENT.EXPIRED');
    wrapper.unmount();
  });

  it('polls while an export is in progress', async () => {
    vi.useFakeTimers();
    DataExportsAPI.get.mockResolvedValue({
      data: { payload: [row({ status: 'processing', downloadable: false })] },
    });
    const wrapper = mountTab();
    await flushPromises();
    const calls = DataExportsAPI.get.mock.calls.length;
    await vi.advanceTimersByTimeAsync(4100);
    expect(DataExportsAPI.get.mock.calls.length).toBeGreaterThan(calls);
    wrapper.unmount();
    vi.useRealTimers();
  });
});
