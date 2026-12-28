<script setup>
import { computed, reactive, ref, onMounted, watch } from 'vue';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import CompaniesAPI from 'dashboard/api/companies';
import { useCompanyNichesStore } from 'dashboard/stores/companyNiches';
import { useCompanySubNichesStore } from 'dashboard/stores/companySubNiches';
import NextButton from 'dashboard/components-next/button/Button.vue';
import TicketListView from './TicketListView.vue';
import TicketSelect from './TicketSelect.vue';
import TicketExportButton from './TicketExportButton.vue';
import TicketBulkPanel from './TicketBulkPanel.vue';
import ClearableDateInput from 'dashboard/components-next/input/ClearableDateInput.vue';
import { LocalStorage } from 'shared/helpers/localStorage';

const props = defineProps({
  teams: {
    type: Array,
    default: () => [],
  },
  // A tela de Gestao avancada de tickets (rota dedicada) ja mostra seu
  // proprio titulo - so o modal de Busca detalhada precisa deste cabecalho.
  showHeader: {
    type: Boolean,
    default: true,
  },
  // Quando informado, a ultima busca fica guardada no navegador (por conta e
  // usuario) e volta ao abrir a tela de novo - ex.: entrar num ticket e voltar.
  persistKey: {
    type: String,
    default: '',
  },
});

const { t } = useI18n();
const store = useStore();
const agents = useMapGetter('agents/getAgents');
const nichesStore = useCompanyNichesStore();
const subNichesStore = useCompanySubNichesStore();
// Quantos tickets a busca encontrou. Vem do mesmo store que alimenta a lista,
// entao o botao de exportar sabe quando nao ha nada para exportar.
const listMeta = useMapGetter('tickets/getListMeta');
const resultCount = computed(() => listMeta.value?.count || 0);

// Defaults are computed at open time (not hardcoded): first day of the
// current month through today, in the viewer's local timezone.
const toDateInputValue = date => {
  const yyyy = date.getFullYear();
  const mm = String(date.getMonth() + 1).padStart(2, '0');
  const dd = String(date.getDate()).padStart(2, '0');
  return `${yyyy}-${mm}-${dd}`;
};
const today = new Date();
const firstDayOfMonth = new Date(today.getFullYear(), today.getMonth(), 1);

// Cada filtro guarda uma lista: escolher duas pessoas procura os tickets de uma
// OU de outra. Entre filtros diferentes continua valendo E.
const emptySelection = () => ({
  status: [],
  companyIds: [],
  // Perfil da Empresa do ticket (nicho, subnicho e nivel).
  companyNicheIds: [],
  companySubNicheIds: [],
  companyLevels: [],
  contactIds: [],
  assigneeIds: [],
  // Mesa e escolha unica: nenhuma, ou uma so. Os Estagios e as Categorias
  // pertencem a uma Mesa, entao permitir varias deixaria essas duas listas sem
  // dono definido.
  teamId: null,
  ticketColumnIds: [],
  priority: [],
  categoryIds: [],
  // Nao e zerada na troca de Mesa: a lista de Complexidade e da conta, e nao da
  // Mesa como os Estagios e as Categorias.
  complexityIds: [],
  // Lacunas e prazo (usados para achar o que falta no painel em lote).
  unassigned: false,
  uncategorized: false,
  // Atendimento por telefone (Suporte).
  phoneCall: false,
  dueAfter: '',
  dueBefore: '',
});

const defaultDraft = () => ({
  createdAfter: toDateInputValue(firstDayOfMonth),
  createdBefore: toDateInputValue(today),
  displayId: '',
  title: '',
  ...emptySelection(),
});

// Busca guardada no navegador. Separada por conta e usuario para quem divide o
// computador nao herdar o filtro de outra pessoa.
const storageKey = computed(() => {
  if (!props.persistKey) return '';
  const accountId = store.getters?.getCurrentAccountId;
  const userId = store.getters?.getCurrentUserID;
  return `${props.persistKey}::${accountId}::${userId}`;
});

const readSaved = () => {
  if (!storageKey.value) return null;
  const saved = LocalStorage.get(storageKey.value);
  return saved && typeof saved === 'object' && saved.filters ? saved : null;
};

const saved = readSaved();

// So aproveita os campos conhecidos: um filtro removido de uma versao anterior
// nao volta para a busca.
const restoredDraft = () => {
  const base = defaultDraft();
  if (!saved) return base;
  Object.keys(base).forEach(key => {
    if (key in saved.filters) base[key] = saved.filters[key];
  });
  return base;
};

// Montado ja com a busca guardada (e nao trocado depois), senao o watch da Mesa
// zeraria os Estagios e as Categorias restaurados.
const draft = reactive(restoredDraft());

// Only applied (and therefore searched) once the agent clicks "Buscar" -
// keeps every keystroke in a text field from firing a request.
const appliedFilters = ref({ ...draft });

// Empresa e Solicitante buscam no servidor, entao a lista muda a cada pesquisa.
// O que ja foi escolhido e guardado a parte, senao o nome sumiria do campo
// assim que a proxima busca trocasse os resultados.
const companyOptions = ref([]);
const contactOptions = ref([]);
// Os nomes escolhidos voltam junto com a busca guardada, senao os chips
// mostrariam so os ids ate a lista de empresas carregar.
const chosenCompanies = ref(
  Array.isArray(saved?.chosenCompanies) ? saved.chosenCompanies : []
);
const chosenContacts = ref(
  Array.isArray(saved?.chosenContacts) ? saved.chosenContacts : []
);
const isSearchingCompanies = ref(false);
const isSearchingContacts = ref(false);

const mergeChosen = (options, chosen) => {
  const seen = new Set(options.map(option => String(option.value)));
  return [
    ...options,
    ...chosen.filter(option => !seen.has(String(option.value))),
  ];
};

const remember = (store_, values, options) => {
  const known = mergeChosen(options, store_.value);
  store_.value = known.filter(option =>
    values.some(value => String(value) === String(option.value))
  );
};

// Resposta de busca antiga (ex.: a lista inteira) nao pode sobrescrever a mais nova.
let companiesSearchToken = 0;
const searchCompanies = async (query = '') => {
  companiesSearchToken += 1;
  const token = companiesSearchToken;
  isSearchingCompanies.value = true;
  try {
    const response = query
      ? await CompaniesAPI.search(query)
      : await CompaniesAPI.get({ page: 1 });
    if (token !== companiesSearchToken) return;
    companyOptions.value = (response.data?.payload ?? []).map(company => ({
      value: company.id,
      label: company.name,
    }));
  } catch (error) {
    if (token === companiesSearchToken) companyOptions.value = [];
  } finally {
    if (token === companiesSearchToken) isSearchingCompanies.value = false;
  }
};

// O Solicitante e uma pessoa DA empresa: a lista vem dos contatos das empresas
// escolhidas (uma leitura por empresa, juntadas sem repetir). Sem empresa nao ha
// o que listar e o campo fica desabilitado.
let contactsSearchToken = 0;
const searchContacts = async (query = '') => {
  contactsSearchToken += 1;
  const token = contactsSearchToken;
  const companyIds = [...draft.companyIds];
  if (!companyIds.length) {
    contactOptions.value = [];
    isSearchingContacts.value = false;
    return;
  }

  isSearchingContacts.value = true;
  try {
    const responses = await Promise.all(
      companyIds.map(id => CompaniesAPI.listContacts(id, 1, query))
    );
    // Uma busca antiga e mais lenta nao pode sobrescrever a mais nova.
    if (token !== contactsSearchToken) return;
    const byId = new Map();
    responses.forEach(response =>
      (response.data?.payload ?? []).forEach(contact =>
        byId.set(contact.id, {
          value: contact.id,
          label: contact.name || contact.email || `#${contact.id}`,
          companyId: contact.company_id,
        })
      )
    );
    contactOptions.value = [...byId.values()].sort((a, b) =>
      a.label.localeCompare(b.label)
    );
  } catch (error) {
    if (token === contactsSearchToken) contactOptions.value = [];
  } finally {
    if (token === contactsSearchToken) isSearchingContacts.value = false;
  }
};

const statusOptions = computed(() =>
  ['open', 'resolved', 'closed', 'cancelled'].map(status => ({
    value: status,
    label: t(`TICKET.STATUS.${status.toUpperCase()}`),
  }))
);

const priorityOptions = computed(() =>
  ['low', 'medium', 'high', 'urgent'].map(priority => ({
    value: priority,
    label: t(`TICKET.FORM.PRIORITY.${priority.toUpperCase()}`),
  }))
);

// Todos os niveis, inclusive os desativados: a busca olha o PASSADO, e um ticket
// antigo pode carregar um nivel que ninguem usa mais - esconde-lo tornaria esse
// ticket impossivel de encontrar.
const complexityOptions = computed(() =>
  (store.getters['ticketComplexities/getComplexities'] || []).map(
    complexity => ({ value: complexity.id, label: complexity.name })
  )
);

const nicheOptions = computed(() =>
  nichesStore.getNiches.map(niche => ({ value: niche.id, label: niche.name }))
);
const subNicheOptions = computed(() =>
  subNichesStore.getSubNiches.map(item => ({
    value: item.id,
    label: item.name,
  }))
);
const levelOptions = computed(() =>
  [1, 2, 3, 4, 5].map(level => ({
    value: level,
    label: t('COMPANIES.LEVEL_BADGE', { n: level }),
  }))
);

const teamOptions = computed(() =>
  props.teams.map(team => ({ value: team.id, label: team.name }))
);

const agentOptions = computed(() =>
  agents.value.map(agent => ({ value: agent.id, label: agent.name }))
);

// Estagios e Categorias so fazem sentido depois que uma Mesa for escolhida, e
// sao sempre os daquela Mesa.
const columnOptions = computed(() => {
  if (!draft.teamId) return [];

  const board = store.getters['ticketColumns/getBoard'](Number(draft.teamId));
  return (board?.ticket_columns || []).map(column => ({
    value: column.id,
    label: column.name,
  }));
});

const categoryOptions = computed(() => {
  if (!draft.teamId) return [];

  return store.getters['ticketColumns/getCategories'](Number(draft.teamId)).map(
    category => ({ value: category.id, label: category.name })
  );
});

const hasTeam = computed(() => !!draft.teamId);

// Trocar a Mesa zera o que pertencia a anterior e carrega as listas da nova.
// Os demais filtros ficam como estao.
watch(
  () => draft.teamId,
  teamId => {
    draft.ticketColumnIds = [];
    draft.categoryIds = [];
    if (!teamId) return;

    store.dispatch('ticketColumns/fetchBoard', Number(teamId));
    store.dispatch('ticketColumns/fetchCategories', Number(teamId));
  }
);

const onCompaniesChange = values =>
  remember(chosenCompanies, values, companyOptions.value);
const onContactsChange = values =>
  remember(chosenContacts, values, contactOptions.value);

// Chips com "x" para tirar um item do filtro sem limpar os demais.
const chipsOf = (ids, chosen, options) =>
  mergeChosen(options, chosen).filter(option =>
    ids.some(id => String(id) === String(option.value))
  );
const companyChips = computed(() =>
  chipsOf(draft.companyIds, chosenCompanies.value, companyOptions.value)
);
const contactChips = computed(() =>
  chipsOf(draft.contactIds, chosenContacts.value, contactOptions.value)
);
const removeCompany = value => {
  draft.companyIds = draft.companyIds.filter(
    id => String(id) !== String(value)
  );
  onCompaniesChange(draft.companyIds);
};
const removeContact = value => {
  draft.contactIds = draft.contactIds.filter(
    id => String(id) !== String(value)
  );
  onContactsChange(draft.contactIds);
};

// Mudou a empresa: recarrega os solicitantes e tira do filtro os que nao
// pertencem mais a nenhuma empresa escolhida.
watch(
  () => draft.companyIds,
  async companyIds => {
    const allowed = new Set(companyIds.map(String));
    const known = mergeChosen(contactOptions.value, chosenContacts.value);
    const stays = known.filter(contact =>
      allowed.has(String(contact.companyId))
    );
    chosenContacts.value = chosenContacts.value.filter(contact =>
      allowed.has(String(contact.companyId))
    );
    draft.contactIds = draft.contactIds.filter(id =>
      stays.some(contact => String(contact.value) === String(id))
    );
    await searchContacts();
  },
  { deep: true }
);

// Tickets marcados na lista para o painel em lote.
const selectedIds = ref([]);

const saveSearch = () => {
  if (!storageKey.value) return;
  try {
    LocalStorage.set(storageKey.value, {
      filters: appliedFilters.value,
      // Nome de cada empresa/solicitante do filtro, venha da lista carregada ou
      // de uma escolha anterior.
      chosenCompanies: companyChips.value,
      chosenContacts: contactChips.value,
    });
  } catch (error) {
    // Navegador sem espaco ou com armazenamento bloqueado: a busca segue
    // funcionando, so nao fica guardada.
  }
};

const search = () => {
  appliedFilters.value = { ...draft };
  selectedIds.value = [];
  saveSearch();
};

// Depois de uma operacao em lote a lista recarrega com os mesmos filtros.
const refreshList = () => {
  appliedFilters.value = { ...appliedFilters.value };
};

const clearFilters = () => {
  Object.assign(draft, {
    displayId: '',
    title: '',
    ...emptySelection(),
  });
  chosenCompanies.value = [];
  chosenContacts.value = [];
  search();
};

onMounted(() => {
  store.dispatch('agents/get');
  // A lista de Complexidade e da conta: uma leitura serve ao filtro inteiro, sem
  // depender da Mesa escolhida.
  store.dispatch('ticketComplexities/fetch');
  if (!nichesStore.getNiches.length) nichesStore.get();
  if (!subNichesStore.getSubNiches.length) subNichesStore.get();
  // Mesa restaurada da busca guardada: o watch nao dispara para o valor
  // inicial, entao os Estagios e as Categorias dela sao carregados aqui.
  if (draft.teamId) {
    store.dispatch('ticketColumns/fetchBoard', Number(draft.teamId));
    store.dispatch('ticketColumns/fetchCategories', Number(draft.teamId));
  }
  searchCompanies();
  searchContacts();
  search();
});
</script>

<template>
  <div class="flex flex-col h-auto overflow-auto">
    <woot-modal-header
      v-if="showHeader"
      :header-title="t('TICKET.SEARCH.TITLE')"
    />
    <div class="flex flex-col gap-4 px-8 pb-4">
      <div class="grid grid-cols-2 gap-3 md:grid-cols-4">
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.DATE_FROM') }}
          </span>
          <ClearableDateInput
            v-model="draft.createdAfter"
            type="date"
            class="px-2 text-sm bg-transparent border rounded-lg h-10 border-n-strong"
          />
        </label>
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.DATE_TO') }}
          </span>
          <ClearableDateInput
            v-model="draft.createdBefore"
            type="date"
            class="px-2 text-sm bg-transparent border rounded-lg h-10 border-n-strong"
          />
        </label>
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.NUMBER') }}
          </span>
          <input
            v-model="draft.displayId"
            type="number"
            class="px-2 text-sm bg-transparent border rounded-lg h-10 border-n-strong"
          />
        </label>

        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.STATUS') }}
          </span>
          <TicketSelect
            v-model="draft.status"
            multiple
            :options="statusOptions"
            :placeholder="t('TICKET.FILTERS.ALL_STATUSES')"
            :aria-label="t('TICKET.SEARCH.STATUS')"
          />
        </label>

        <label class="flex flex-col gap-1 col-span-2">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.TITLE_FIELD') }}
          </span>
          <input
            v-model="draft.title"
            type="text"
            class="px-2 text-sm bg-transparent border rounded-lg h-10 border-n-strong"
          />
        </label>

        <label class="flex flex-col gap-1 col-span-2">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.COMPANY') }}
          </span>
          <TicketSelect
            v-model="draft.companyIds"
            multiple
            show-search
            disable-local-filtering
            :options="mergeChosen(companyOptions, chosenCompanies)"
            :is-searching="isSearchingCompanies"
            :placeholder="t('TICKET.COMPANY.PLACEHOLDER')"
            :search-placeholder="t('TICKET.COMPANY.SEARCH')"
            :aria-label="t('TICKET.SEARCH.COMPANY')"
            empty-state-message="TICKET.COMPANY.EMPTY"
            @search="searchCompanies"
            @select="onCompaniesChange"
          />
          <ul
            v-if="companyChips.length"
            class="flex flex-wrap gap-1 p-0 m-0 list-none"
            data-testid="company-chips"
          >
            <li
              v-for="chip in companyChips"
              :key="chip.value"
              class="inline-flex items-center gap-1 max-w-full py-0.5 pl-2 pr-1 text-xs border rounded-full border-n-strong bg-n-alpha-1 text-n-slate-12"
            >
              <span class="truncate">{{ chip.label }}</span>
              <NextButton
                type="button"
                ghost
                ruby
                xs
                icon="i-lucide-x"
                class="!size-5 shrink-0"
                :aria-label="chip.label"
                :data-testid="`company-remove-${chip.value}`"
                @click.prevent="removeCompany(chip.value)"
              />
            </li>
          </ul>
        </label>

        <!-- Dados da Empresa do ticket: nicho, subnicho e nivel. -->
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.COMPANY_NICHE') }}
          </span>
          <TicketSelect
            v-model="draft.companyNicheIds"
            multiple
            show-search
            :options="nicheOptions"
            :placeholder="t('TICKET.SEARCH.ALL_NICHES')"
            :aria-label="t('TICKET.SEARCH.COMPANY_NICHE')"
          />
        </label>
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.COMPANY_SUB_NICHE') }}
          </span>
          <TicketSelect
            v-model="draft.companySubNicheIds"
            multiple
            show-search
            :options="subNicheOptions"
            :placeholder="t('TICKET.SEARCH.ALL_SUB_NICHES')"
            :aria-label="t('TICKET.SEARCH.COMPANY_SUB_NICHE')"
          />
        </label>
        <label class="flex flex-col gap-1 col-span-2">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.COMPANY_LEVEL') }}
          </span>
          <TicketSelect
            v-model="draft.companyLevels"
            multiple
            :options="levelOptions"
            :placeholder="t('TICKET.SEARCH.ALL_LEVELS')"
            :aria-label="t('TICKET.SEARCH.COMPANY_LEVEL')"
          />
        </label>

        <label class="flex flex-col gap-1 col-span-2">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.CONTACT') }}
          </span>
          <TicketSelect
            v-model="draft.contactIds"
            multiple
            show-search
            disable-local-filtering
            :options="mergeChosen(contactOptions, chosenContacts)"
            :is-searching="isSearchingContacts"
            :disabled="!draft.companyIds.length"
            :placeholder="
              draft.companyIds.length
                ? t('TICKET.SEARCH.CONTACT')
                : t('TICKET.SEARCH.CONTACT_NEEDS_COMPANY')
            "
            :aria-label="t('TICKET.SEARCH.CONTACT')"
            @search="searchContacts"
            @select="onContactsChange"
          />
          <ul
            v-if="contactChips.length"
            class="flex flex-wrap gap-1 p-0 m-0 list-none"
            data-testid="contact-chips"
          >
            <li
              v-for="chip in contactChips"
              :key="chip.value"
              class="inline-flex items-center gap-1 max-w-full py-0.5 pl-2 pr-1 text-xs border rounded-full border-n-strong bg-n-alpha-1 text-n-slate-12"
            >
              <span class="truncate">{{ chip.label }}</span>
              <NextButton
                type="button"
                ghost
                ruby
                xs
                icon="i-lucide-x"
                class="!size-5 shrink-0"
                :aria-label="chip.label"
                :data-testid="`contact-remove-${chip.value}`"
                @click.prevent="removeContact(chip.value)"
              />
            </li>
          </ul>
        </label>

        <label class="flex flex-col gap-1 col-span-2">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.ASSIGNEE') }}
          </span>
          <TicketSelect
            v-model="draft.assigneeIds"
            multiple
            show-search
            :options="agentOptions"
            :placeholder="t('TICKET.FORM.ASSIGNEE.NONE')"
            :aria-label="t('TICKET.SEARCH.ASSIGNEE')"
          />
        </label>

        <label class="flex flex-col gap-1 col-span-2">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.MESA') }}
          </span>
          <TicketSelect
            v-model="draft.teamId"
            :options="teamOptions"
            clearable
            :clear-label="t('TICKET.SEARCH.ALL_MESAS')"
            :placeholder="t('TICKET.SEARCH.ALL_MESAS')"
            :aria-label="t('TICKET.SEARCH.MESA')"
          />
        </label>

        <label class="flex flex-col gap-1 col-span-2">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.SEARCH.ESTAGIO') }}
          </span>
          <TicketSelect
            v-model="draft.ticketColumnIds"
            multiple
            :disabled="!hasTeam"
            :options="columnOptions"
            :placeholder="t('TICKET.SEARCH.ALL_ESTAGIOS')"
            :aria-label="t('TICKET.SEARCH.ESTAGIO')"
          />
        </label>

        <label class="flex flex-col gap-1 col-span-2">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.FORM.PRIORITY.LABEL') }}
          </span>
          <TicketSelect
            v-model="draft.priority"
            multiple
            :options="priorityOptions"
            :placeholder="t('TICKET.FILTERS.ALL_PRIORITIES')"
            :aria-label="t('TICKET.FORM.PRIORITY.LABEL')"
          />
        </label>

        <label class="flex flex-col gap-1 col-span-2">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.CREATE.CATEGORY') }}
          </span>
          <TicketSelect
            v-model="draft.categoryIds"
            multiple
            :disabled="!hasTeam"
            :options="categoryOptions"
            :placeholder="t('TICKET.SEARCH.ALL_CATEGORIES')"
            :aria-label="t('TICKET.CREATE.CATEGORY')"
          />
        </label>

        <!-- Sem depender da Mesa: a lista e da conta. -->
        <label class="flex flex-col gap-1 col-span-2">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.COMPLEXITY.LABEL') }}
          </span>
          <TicketSelect
            v-model="draft.complexityIds"
            multiple
            :options="complexityOptions"
            :placeholder="t('TICKET.SEARCH.ALL_COMPLEXITIES')"
            :aria-label="t('TICKET.COMPLEXITY.LABEL')"
          />
        </label>
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.BULK.FILTERS.DUE_AFTER') }}
          </span>
          <ClearableDateInput
            v-model="draft.dueAfter"
            type="date"
            class="px-2 text-sm bg-transparent border rounded-lg h-10 border-n-strong"
          />
        </label>
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">
            {{ t('TICKET.BULK.FILTERS.DUE_BEFORE') }}
          </span>
          <ClearableDateInput
            v-model="draft.dueBefore"
            type="date"
            class="px-2 text-sm bg-transparent border rounded-lg h-10 border-n-strong"
          />
        </label>
        <label class="flex items-center gap-2 text-sm text-n-slate-11">
          <input v-model="draft.unassigned" type="checkbox" />
          {{ t('TICKET.BULK.FILTERS.UNASSIGNED') }}
        </label>
        <label class="flex items-center gap-2 text-sm text-n-slate-11">
          <input v-model="draft.uncategorized" type="checkbox" />
          {{ t('TICKET.BULK.FILTERS.UNCATEGORIZED') }}
        </label>
        <label class="flex items-center gap-2 text-sm text-n-slate-11">
          <input
            v-model="draft.phoneCall"
            type="checkbox"
            data-testid="filter-phone-call"
          />
          {{ t('TICKET.PHONE_CALL.FILTER') }}
        </label>
      </div>

      <div class="flex items-center justify-end gap-2">
        <NextButton
          ghost
          slate
          size="sm"
          :label="t('TICKET.FILTERS.CLEAR')"
          @click="clearFilters"
        />
        <NextButton
          size="sm"
          icon="i-lucide-search"
          :label="t('TICKET.SEARCH.SUBMIT')"
          @click="search"
        />

        <!-- Exporta o resultado da busca aplicada, nao a pagina aberta. -->
        <TicketExportButton :filters="appliedFilters" :count="resultCount" />
      </div>

      <TicketBulkPanel
        :selected-ids="selectedIds"
        :filters="appliedFilters"
        :result-count="resultCount"
        :teams="teams"
        @done="refreshList"
        @clear-selection="selectedIds = []"
      />

      <TicketListView
        v-model:selected-ids="selectedIds"
        selectable
        :filters="appliedFilters"
        class="h-96"
      />
    </div>
  </div>
</template>
