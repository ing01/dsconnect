import { computed } from 'vue';
import { useTextDraft } from './useTextDraft';

const parse = value => {
  try {
    const ids = JSON.parse(value);
    return Array.isArray(ids) ? ids.filter(Number.isInteger) : [];
  } catch (error) {
    return [];
  }
};

// As pessoas marcadas acompanham o rascunho do texto: sem isto o texto voltaria
// e a marcacao nao, e a mensagem sairia sem avisar ninguem.
export function useMentionDraft(scope, id) {
  const draft = useTextDraft(scope, id);

  const ids = computed({
    get: () => parse(draft.text.value),
    set: value => {
      draft.text.value = value.length ? JSON.stringify(value) : '';
    },
  });

  return {
    ids,
    snapshot: draft.snapshot,
    clear: draft.clear,
    discard: draft.discard,
  };
}
