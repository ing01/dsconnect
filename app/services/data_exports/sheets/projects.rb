# Projetos e Sprints. O filtro de situacao vale so' para os Projetos (os Sprints
# tem outras situacoes); o periodo vale para os dois.
class DataExports::Sheets::Projects < DataExports::Sheets::Base
  PROJECT_HEADERS = ['ID', 'Nome', 'Empresa', 'Solicitante', 'Mesa', 'Módulo', 'Etapa', 'Situação', 'Implantador', 'Início',
                     'Prazo', 'Contrato assinado em', 'Início no sistema', 'Fim do suporte', 'Cancelado em',
                     'Motivo do cancelamento', 'Observações', 'Criado em'].freeze
  SPRINT_HEADERS = ['ID', 'Nome', 'Mesa', 'Início', 'Fim', 'Situação', 'Qtde de tickets', 'Criado em'].freeze
  PROJECT_STATUSES = { 'active' => 'Ativo', 'completed' => 'Concluído', 'cancelled' => 'Cancelado' }.freeze
  SPRINT_STATUSES = { 'upcoming' => 'Futuro', 'active' => 'Ativo', 'completed' => 'Concluído' }.freeze

  def sheets
    [projects_sheet, sprints_sheet]
  end

  private

  def projects_sheet
    scope = period(account.projects)
    scope = scope.where(status: filters['status']) if filters['status'].present?

    sheet(name: 'Projetos', headers: PROJECT_HEADERS, scope: scope,
          includes: [:company, :contact, :team, :project_module, :implementer]) do |batch|
      batch.map { |project| project_row(project) }
    end
  end

  def sprints_sheet
    sheet(name: 'Sprints', headers: SPRINT_HEADERS, scope: period(Sprint.where(account_id: account.id)), includes: [:team]) do |batch|
      counts = Ticket.where(sprint_id: batch.map(&:id)).group(:sprint_id).count
      batch.map { |sprint| sprint_row(sprint, counts[sprint.id].to_i) }
    end
  end

  def project_row(project)
    [project.id, project.name, project.company&.name, project.contact&.name, project.team&.name,
     project.project_module&.name, project.stage.to_s.humanize.presence, PROJECT_STATUSES[project.status.to_s],
     project.implementer&.name, date(project.start_date), date(project.due_date), date(project.contract_signed_on),
     date(project.system_started_on), date(project.support_ends_on), local_time(project.cancelled_at),
     project.cancellation_reason, project.notes, local_time(project.created_at)]
  end

  def sprint_row(sprint, tickets_count)
    [sprint.id, sprint.name, sprint.team&.name, date(sprint.starts_on), date(sprint.ends_on),
     SPRINT_STATUSES[sprint.status.to_s], tickets_count, local_time(sprint.created_at)]
  end
end
