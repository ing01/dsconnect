import { reportTabItems } from '../reportCards';
import {
  flattenMenu,
  resolveEntry,
} from 'dashboard/components-next/workspace-tabs/workspacePages';

describe('abas dos relatorios', () => {
  const to = name => ({ name, params: { accountId: 1 } });
  const menu = {
    label: 'Relatórios',
    to: to('reports_hub'),
    activeOn: ['reports_hub', 'agent_reports_index', 'agent_reports_show'],
  };
  const catalog = flattenMenu([...reportTabItems(key => key, to), menu]);
  const tabFor = (name, params = {}) =>
    resolveEntry(catalog, { name, params: { accountId: '1', ...params } });

  it('cada relatorio tem a propria aba', () => {
    expect(tabFor('ai_attendance_reports').label).toBe(
      'AI_ATTENDANCE_REPORTS.TITLE'
    );
    expect(tabFor('reports_hub').label).toBe('Relatórios');
  });

  it('o detalhe continua na aba do relatorio de onde veio', () => {
    expect(tabFor('agent_reports_show', { id: '3' }).key).toBe(
      tabFor('agent_reports_index').key
    );
  });
});
