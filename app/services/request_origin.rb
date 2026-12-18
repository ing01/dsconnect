# Por onde uma alteracao chegou: tela (sessao), token de acesso de um usuario ou
# chave de integracao, e de qual IP e programa. O programa vem do User-Agent, que
# quem chama pode falsificar: e' pista, nao prova.
class RequestOrigin
  # A ordem importa: o PowerShell tambem se apresenta como "Mozilla".
  CLIENTS = {
    'powershell' => /powershell/i, 'curl' => /\Acurl/i, 'python' => /python/i,
    'node' => /\A(node|axios|undici)/i, 'app' => /\ADart/, 'browser' => /Mozilla/
  }.freeze

  def self.build(request, via:)
    agent = request.user_agent.to_s
    {
      'via' => via,
      'client' => CLIENTS.find { |_, pattern| agent.match?(pattern) }&.first || 'other',
      'ip' => request.remote_ip,
      'user_agent' => agent.first(200)
    }
  end
end
