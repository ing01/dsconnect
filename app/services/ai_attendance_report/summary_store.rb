# O resumo (pedido e resolucao) fica gravado na conversa, para nao ser gerado de novo a
# cada vez que o relatorio abre. Vale ate' chegar mensagem nova.
module AiAttendanceReport::SummaryStore
  KEY = 'ai_report_summary'.freeze

  module_function

  def read(conversation, message_id)
    data = conversation.additional_attributes.to_h[KEY]
    data if data.is_a?(Hash) && data['message_id'] == message_id
  end

  # Sem callbacks: gravar o resumo nao e' uma atualizacao da conversa (nao deve reabrir,
  # notificar nem mexer na data de atividade).
  def write(conversation, message_id, summary)
    conversation.reload
    attributes = conversation.additional_attributes.to_h.merge(KEY => summary.stringify_keys.merge('message_id' => message_id))
    conversation.update_columns(additional_attributes: attributes) # rubocop:disable Rails/SkipsModelValidations
  end
end
