json.totals do
  json.hours @report[:totals][:hours]
  json.entries @report[:totals][:entries]
end

json.by_level @report[:by_level] do |row|
  json.level row[:level]
  json.hours row[:hours]
end

json.by_user @report[:by_user] do |row|
  json.user_id row[:user_id]
  json.user_name row[:user_name]
  json.level row[:level]
  json.hours row[:hours]
end

json.by_company @report[:by_company] do |row|
  json.company_id row[:company_id]
  json.company_name row[:company_name]
  json.hours row[:hours]
end

# O tempo de cada categoria, inclusive o de ligacao, que fica separado das demais.
json.by_category @report[:by_category] do |row|
  json.category row[:category]
  json.hours row[:hours]
end
