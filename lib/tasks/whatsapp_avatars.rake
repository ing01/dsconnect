# Uso: bundle exec rails whatsapp:avatars            (todos os contatos)
#      bundle exec rails whatsapp:avatars LIMIT=20   (so os 20 mais recentes de cada caixa)
# INTERVAL = segundos entre uma consulta e outra (padrao 0.5).
namespace :whatsapp do
  desc 'Busca a foto de perfil dos contatos antigos das caixas UAZAPI'
  task avatars: :environment do
    Whatsapp::UazapiAvatarBackfill.new(
      interval: ENV.fetch('INTERVAL', '0.5').to_f, limit: ENV['LIMIT'].presence&.to_i, output: $stdout
    ).perform
  end
end
