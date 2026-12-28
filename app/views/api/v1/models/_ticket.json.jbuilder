json.id resource.id
json.display_id resource.display_id
json.title resource.title
json.description resource.description
# Observacao livre do ticket (qualquer Mesa); nula quando nao ha.
json.observation resource.observation
json.priority resource.priority
json.status resource.status
json.position resource.position
json.account_id resource.account_id
json.ticket_column_id resource.ticket_column_id
json.ticket_column_name resource.ticket_column.name
json.ticket_column_kind resource.ticket_column.kind
json.assignee_id resource.assignee_id
json.assignee_name resource.assignee&.name
# Os responsaveis do Nivel 2 em diante, so os niveis que a Mesa deste ticket usa.
# Emitir todos os cinco sempre engordaria o payload do Kanban, que inlina cada
# ticket de cada Estagio, com campos que aquela Mesa nao tem como preencher.
(AssigneeLeveled::MIN_LEVEL..resource.team.assignee_levels_count).each do |level|
  json.set! AssigneeLeveled.assignee_column(level), resource[AssigneeLeveled.assignee_column(level)]
  json.set! :"assignee_#{level}_name", resource.assignee_for_level(level)&.name
end
json.team_id resource.team_id
json.team_name resource.team.name
# Modulo de Desenvolvimento - `nil` quando a Mesa nao usa o modulo, ou quando
# o ticket ainda esta no Backlog (sem sprint).
json.sprint_id resource.sprint_id
json.sprint_name resource.sprint&.name
json.development_type resource.development_type
json.compile_modules resource.compile_modules
json.compile_dll resource.compile_dll
json.module_version resource.module_version
json.custom_attributes resource.custom_attributes
# Solicitante still comes from a linked Conversation's Contact - there is no
# ticket->contact FK. Empresa, in contrast, is now a real association on the
# ticket, so it is read straight from it.
json.requester_name resource.requester_contact&.name
json.contact_id resource.contact_id
json.service_catalog_item_id resource.service_catalog_item_id
json.ticket_category_id resource.ticket_category_id
json.ticket_category_name resource.ticket_category&.name
# Cor do selo da Categoria no card do Kanban (Configuracoes > Tickets > Categorias).
json.ticket_category_color resource.ticket_category&.color
json.ticket_complexity_id resource.ticket_complexity_id
json.ticket_complexity_name resource.ticket_complexity&.name
json.company_id resource.company_id
json.company_name resource.company&.name
json.project_id resource.project_id
json.project_name resource.project&.name
json.project_task_template_id resource.project_task_template_id
json.due_date resource.due_date&.iso8601
json.scheduled_at resource.scheduled_at&.iso8601
json.next_project_stage resource.next_project_stage
json.resolved_at resource.resolved_at&.to_i
json.closed_at resource.closed_at&.to_i
json.cancelled_at resource.cancelled_at&.to_i
# Why the ticket left the open state ('merged', 'cancelled', or nil for a plain
# close). Plain columns, so the board pays nothing extra for them, and the
# Kanban card can badge a grouped or child ticket without a second request.
json.close_reason resource.close_reason

# Impedimento. Vai no partial enxuto - e nao so no detalhe - porque o cartao do
# Kanban precisa marcar visualmente o ticket impedido, e a listagem precisa
# mostra-lo sem uma segunda consulta.
# Triagem: chamado aberto pelo cliente que ainda nao foi aceito pela equipe.
json.pending_triage resource.pending_triage
json.triaged_at resource.triaged_at&.to_i
json.blocked resource.blocked?
json.blocked_at resource.blocked_at&.to_i
json.blocked_reason resource.blocked_reason
json.blocked_by do
  if resource.blocked_by.present?
    json.id resource.blocked_by.id
    json.name resource.blocked_by.name
  else
    json.nil!
  end
end
json.jira_key resource.jira_key
# Ticket para atendimento por telefone (Suporte). No partial enxuto porque o cartao
# do Kanban e a listagem mostram o selo sem uma segunda consulta.
json.phone_call resource.phone_call
json.parent_id resource.parent_id
# Selo "filho concluido" no cartao do Kanban: um ticket filho de desenvolvimento
# foi concluido e o analista do pai ainda nao deu o visto.
json.child_completed_at resource.child_completed_at&.to_i
json.child_completed_display_id resource.child_completed_display_id
json.merged_into_id resource.merged_into_id
json.created_at resource.created_at.to_i
json.updated_at resource.updated_at.to_i
# `.map` em vez de `.pluck`: `pluck` sempre vai ao banco, mesmo com a
# associacao pre-carregada pelo `includes` da listagem - usar o array ja em
# memoria e o que evita uma consulta por ticket.
json.conversation_ids resource.ticket_conversations.map(&:conversation_id)
# Sem `.ordered` aqui: chamar um scope sobre a associacao pre-carregada
# dispara uma consulta nova, ignorando o preload. A associacao ja vem
# ordenada por `position, id` (e' a ordem padrao declarada no `has_many`).
json.checklist_items resource.ticket_checklist_items do |item|
  json.id item.id
  json.title item.title
  json.completed item.completed
  json.completed_at item.completed_at&.iso8601
  json.completed_by_id item.completed_by_id
  json.position item.position
end
