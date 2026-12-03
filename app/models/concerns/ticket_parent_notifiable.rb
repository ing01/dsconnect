# Avisa o ticket PAI quando um ticket FILHO de uma Mesa de desenvolvimento e
# concluido - o analista que cuida do pai precisa saber que o desenvolvimento
# terminou sem ficar abrindo o filho para conferir.
#
# "Concluido" e' uma das duas coisas: o filho ENTRAR num Estagio Finalizado
# (`kind: completed`) - e' o que o desenvolvimento faz, arrastando no Kanban ou
# trocando o Estagio, sem fechar o ticket - ou ser fechado fora dele. As duas
# condicoes se excluem, para o pai nao receber tudo duas vezes: quem ja esta no
# Finalizado nao avisa de novo ao ser fechado, e o ticket fechado que depois e'
# levado para la tambem nao.
#
# Como em TicketBroadcastable, a marca e anotada no `after_update` (dentro da
# transacao) e lida depois do commit: o `saved_change_to_status?` nao sobrevive a
# um `reload` ou a outro salvamento na mesma transacao.
module TicketParentNotifiable
  extend ActiveSupport::Concern

  included do
    after_update :remember_completion
    after_rollback { @completed_now = nil }
    after_update_commit :enqueue_parent_notice
  end

  private

  def remember_completion
    return if parent_id.blank?

    @completed_now = true if entered_finalized_stage? || closed_outside_finalized_stage?
  end

  def entered_finalized_stage?
    saved_change_to_attribute?('ticket_column_id') && !closed? && !cancelled? && ticket_column&.kind == 'completed'
  end

  def closed_outside_finalized_stage?
    saved_change_to_attribute?('status') && closed? && ticket_column&.kind != 'completed'
  end

  def enqueue_parent_notice
    return unless @completed_now

    @completed_now = nil
    return unless team&.development_module_enabled?

    Tickets::ChildCompletedJob.perform_later(id)
  end
end
