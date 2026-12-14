# Mensagem que e' so' cumprimento, agradecimento ou despedida ("oi", "bom dia, obrigada!",
# "por enquanto so isso mesmo") - nao e' o pedido do cliente.
module AiAttendanceReport::SmallTalk
  # "nao" fica de fora de proposito: "nao deu certo" e' um problema.
  WORDS = %w[
    oi oie ola opa bom boa dia tarde noite tudo bem td obrigado obrigada obg brigado brigada valeu vlw ok okay blz
    beleza certo show ta por enquanto so isso mesmo era deu agora muito sim entendi perfeito otimo ate mais logo
    tchau de nada agradeco joia legal e ai pessoal gente
  ].to_set.freeze

  module_function

  def only?(text)
    words = I18n.transliterate(text.to_s).downcase.gsub(/\bnao,?\s+obrigad[oa]\b/, ' ').scan(/[a-z0-9]+/)
    words.all? { |word| WORDS.include?(word) }
  end
end
