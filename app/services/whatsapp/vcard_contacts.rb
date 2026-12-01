# Le o cartao de contato que o cliente envia pelo WhatsApp (UAZAPI) e devolve nome
# e telefones no formato do WhatsApp oficial, que o resto do sistema ja sabe
# mostrar: `{ name: { formatted_name:, first_name: }, phones: [{ phone:, wa_id: }] }`.
#
# O conteudo chega como `{ displayName:, vcard: }` (um contato) ou como uma lista
# em `contacts` (varios), em Hash ou em texto JSON. O que nao der para ler volta
# vazio, e quem chamou trata como mensagem nao suportada.
class Whatsapp::VcardContacts
  LISTS = %i[contacts Contacts contactMessages].freeze
  TEL_LINE = /\A(?:[\w-]+\.)?TEL[;:]/i
  NAME_LINE = /\A(?:[\w-]+\.)?FN[;:]/i
  STRUCTURED_NAME_LINE = /\A(?:[\w-]+\.)?N[;:]/i

  def self.parse(content)
    new.parse(content)
  end

  def parse(content)
    content = as_hash(content)
    entries = LISTS.filter_map { |key| content[key] }.first
    entries = [content] unless entries.is_a?(Array)

    entries.filter_map { |entry| card(as_hash(entry)) }
  end

  private

  def as_hash(value)
    value = JSON.parse(value) if value.is_a?(String) && value.strip.start_with?('{')
    value.is_a?(Hash) ? value.with_indifferent_access : {}
  rescue JSON::ParserError
    {}
  end

  def card(entry)
    vcard = (entry[:vcard] || entry[:Vcard] || entry[:vCard]).to_s
    phones = phones_from(vcard)
    name = name_from(vcard).presence || (entry[:displayName] || entry[:DisplayName]).to_s.strip.presence
    return if name.blank? && phones.blank?

    { name: { formatted_name: name, first_name: name }.compact, phones: phones }
  end

  # O cartao vem em linhas `CAMPO;parametros:valor`; uma linha que comeca com
  # espaco continua a anterior.
  def lines(vcard)
    vcard.gsub(/\r?\n[ \t]/, '').split(/\r?\n/).map(&:strip).compact_blank
  end

  def name_from(vcard)
    all = lines(vcard)
    full = all.grep(NAME_LINE).first
    return full.split(':', 2).last.to_s.strip if full

    structured = all.grep(STRUCTURED_NAME_LINE).first
    return '' unless structured

    family, given = structured.split(':', 2).last.to_s.split(';')
    [given, family].compact_blank.join(' ').strip
  end

  def phones_from(vcard)
    lines(vcard).grep(TEL_LINE).filter_map { |line| phone_from(line) }.uniq { |phone| phone[:wa_id] }
  end

  def phone_from(line)
    head, value = line.split(':', 2)
    # `waid=5511...` e' o numero ja limpo; sem ele, vale o que foi digitado.
    digits = head[/waid=(\d+)/i, 1] || with_country_code(value.to_s)
    return if digits.blank?

    { phone: "+#{digits}", wa_id: digits }
  end

  # Sem o codigo do pais (numero digitado como "(11) 99999-9999"): Brasil.
  def with_country_code(value)
    digits = value.gsub(/\D/, '')
    return digits if value.strip.start_with?('+') || [10, 11].exclude?(digits.length)

    "55#{digits}"
  end
end
