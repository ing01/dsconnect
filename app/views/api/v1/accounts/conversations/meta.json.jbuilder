json.meta do
  json.mine_count @conversations_count[:mine_count]
  json.assigned_count @conversations_count[:assigned_count]
  json.unassigned_count @conversations_count[:unassigned_count]
  json.all_count @conversations_count[:all_count]
  json.queue_count @conversations_count[:queue_count]
  json.queue_count_by_team @conversations_count[:queue_count_by_team] if @conversations_count.key?(:queue_count_by_team)
end
