<script setup>
import { computed, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';

// Para onde a conversa vai ja' na abertura: uma Fila (que traz o time dela) ou so' um time.
// Opcional. O valor e' `{ teamId, queueId }` ou null.
const props = defineProps({
  modelValue: { type: Object, default: null },
});
const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();
const store = useStore();
const allTeams = useMapGetter('teams/getTeams');
const allQueues = useMapGetter('queues/getQueues');

onMounted(() => {
  store.dispatch('teams/get');
  store.dispatch('queues/get');
});

const byName = (a, b) => a.name.localeCompare(b.name, 'pt-BR');

const teams = computed(() =>
  allTeams.value
    .filter(team => team.handles_conversations !== false)
    .slice()
    .sort(byName)
);
const queues = computed(() =>
  allQueues.value
    .filter(queue => queue.active !== false)
    .slice()
    .sort(byName)
    .map(queue => {
      const team = allTeams.value.find(item => item.id === queue.team_id);
      return {
        ...queue,
        label: team ? `${queue.name} (${team.name})` : queue.name,
      };
    })
);

const selected = computed(() => {
  if (props.modelValue?.queueId) return `queue:${props.modelValue.queueId}`;
  if (props.modelValue?.teamId) return `team:${props.modelValue.teamId}`;
  return '';
});

const onChange = event => {
  const [kind, id] = event.target.value.split(':');
  if (!id) {
    emit('update:modelValue', null);
    return;
  }
  if (kind === 'team') {
    emit('update:modelValue', { teamId: Number(id), queueId: null });
    return;
  }
  const queue = queues.value.find(item => item.id === Number(id));
  emit('update:modelValue', { teamId: queue.team_id, queueId: queue.id });
};
</script>

<template>
  <div class="flex items-center w-full gap-3 px-4 py-3">
    <label
      for="compose-destination"
      class="mb-0 text-sm font-medium text-n-slate-11 whitespace-nowrap"
    >
      {{ t('COMPOSE_NEW_CONVERSATION.FORM.DESTINATION.LABEL') }}
    </label>
    <select
      id="compose-destination"
      :value="selected"
      class="flex-1 min-w-0 mb-0 text-sm"
      data-testid="compose-destination"
      @change="onChange"
    >
      <option value="">
        {{ t('COMPOSE_NEW_CONVERSATION.FORM.DESTINATION.NONE') }}
      </option>
      <optgroup
        v-if="queues.length"
        :label="t('COMPOSE_NEW_CONVERSATION.FORM.DESTINATION.QUEUES')"
      >
        <option
          v-for="queue in queues"
          :key="queue.id"
          :value="`queue:${queue.id}`"
        >
          {{ queue.label }}
        </option>
      </optgroup>
      <optgroup
        v-if="teams.length"
        :label="t('COMPOSE_NEW_CONVERSATION.FORM.DESTINATION.TEAMS')"
      >
        <option v-for="team in teams" :key="team.id" :value="`team:${team.id}`">
          {{ team.name }}
        </option>
      </optgroup>
    </select>
  </div>
</template>
