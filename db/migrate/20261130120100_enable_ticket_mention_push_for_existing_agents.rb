# Liga o push de "marcaram voce no ticket" (notification_type novo, ver app/models/notification.rb)
# para quem JA tinha uma NotificationSetting gravada. So' LIGA, nunca desliga nada que o agente
# tenha escolhido para outro tipo. O aviso chega so' a quem foi marcado.
class EnableTicketMentionPushForExistingAgents < ActiveRecord::Migration[7.2]
  def up
    NotificationSetting.find_each do |setting|
      next if setting.push_ticket_mention?

      setting.push_ticket_mention = true
      setting.save!
    end
  end

  def down
    NotificationSetting.find_each do |setting|
      next unless setting.push_ticket_mention?

      setting.push_ticket_mention = false
      setting.save!
    end
  end
end
