import { shallowMount } from '@vue/test-utils';
import QueueDeadlineLabel from '../QueueDeadlineLabel.vue';

const mountAt = minutes =>
  shallowMount(QueueDeadlineLabel, {
    props: { dueAt: Math.floor(Date.now() / 1000) + minutes * 60 },
  });

describe('QueueDeadlineLabel', () => {
  it('turns amber close to the deadline and red after it', () => {
    expect(mountAt(60).classes()).toContain('text-n-slate-11');
    expect(mountAt(5).classes()).toContain('text-n-amber-11');
    expect(mountAt(-5).classes()).toContain('text-n-ruby-11');
  });

  it('renders nothing for a conversation that is not waiting', () => {
    const wrapper = shallowMount(QueueDeadlineLabel, { props: { dueAt: 0 } });
    expect(wrapper.find('span').exists()).toBe(false);
  });
});
