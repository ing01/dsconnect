# Equipe: usuarios, Mesas e Filas. Sem filtro - e' o cadastro da conta como esta
# agora. Nada de senha, token ou dado de acesso.
class DataExports::Sheets::Team < DataExports::Sheets::Base
  USER_HEADERS = ['ID', 'Nome', 'Nome de exibição', 'E-mail', 'Função', 'Disponibilidade', 'Mesas', 'Caixas de entrada',
                  'Último acesso', 'Criado em'].freeze
  TEAM_HEADERS = ['ID', 'Nome', 'Ativa', 'Gestor', 'Qtde de membros', 'Atende conversas', 'Atende projetos', 'Criada em'].freeze
  QUEUE_HEADERS = ['ID', 'Nome', 'Mesa', 'Ativa', 'Distribuição', 'Prioridade', 'Descrição'].freeze
  ROLES = { 'administrator' => 'Administrador', 'agent' => 'Agente' }.freeze
  AVAILABILITY = { 'online' => 'Online', 'offline' => 'Offline', 'busy' => 'Ocupado' }.freeze

  def sheets
    [users_sheet, teams_sheet, queues_sheet]
  end

  private

  def users_sheet
    sheet(name: 'Usuários', headers: USER_HEADERS, scope: account.account_users, includes: [:user]) do |batch|
      user_ids = batch.map(&:user_id)
      teams = TeamMember.where(user_id: user_ids).includes(:team).group_by(&:user_id)
      inboxes = InboxMember.where(user_id: user_ids).includes(:inbox).group_by(&:user_id)
      batch.map { |account_user| user_row(account_user, teams[account_user.user_id], inboxes[account_user.user_id]) }
    end
  end

  def user_row(account_user, team_members, inbox_members)
    user = account_user.user
    [user.id, user.name, user.display_name, user.email, ROLES[account_user.role.to_s], AVAILABILITY[account_user.availability.to_s],
     Array(team_members).filter_map { |member| member.team&.name }.join('; ').presence,
     Array(inbox_members).filter_map { |member| member.inbox&.name }.join('; ').presence,
     local_time(user.last_sign_in_at), local_time(user.created_at)]
  end

  def teams_sheet
    sheet(name: 'Mesas', headers: TEAM_HEADERS, scope: account.teams) do |batch|
      members = TeamMember.where(team_id: batch.map(&:id)).group(:team_id).count
      managers = User.where(id: batch.filter_map(&:manager_id)).index_by(&:id)
      batch.map { |team| team_row(team, members[team.id].to_i, managers[team.manager_id]) }
    end
  end

  def team_row(team, members_count, manager)
    [team.id, team.name, yes_no(team.active), manager&.name, members_count, yes_no(team.handles_conversations),
     yes_no(team.handles_projects), local_time(team.created_at)]
  end

  def queues_sheet
    sheet(name: 'Filas', headers: QUEUE_HEADERS, scope: account.queues, includes: [:team]) do |batch|
      batch.map do |queue|
        [queue.id, queue.name, queue.team&.name, yes_no(queue.active), queue.distribution_strategy, queue.priority_boost,
         queue.description]
      end
    end
  end
end
