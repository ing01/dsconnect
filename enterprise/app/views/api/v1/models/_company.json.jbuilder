json.id resource.id
json.name resource.name
json.contacts_count resource.contacts_count
json.domain resource.domain
json.description resource.description
json.custom_attributes resource.custom_attributes
json.avatar_url resource.avatar_url
json.legal_name resource.legal_name
json.cnpj resource.cnpj
json.codigo resource.codigo
json.ie resource.ie
json.im resource.im
json.address_zip_code resource.address_zip_code
json.address_street resource.address_street
json.address_number resource.address_number
json.address_complement resource.address_complement
json.address_neighborhood resource.address_neighborhood
json.address_city resource.address_city
json.address_state resource.address_state
json.billing_type resource.billing_type
json.billing_amount resource.billing_amount
json.implementation_fee resource.implementation_fee
json.system_started_on resource.system_started_on
json.projects_count resource.projects.count
json.contract_id resource.contract_id
if resource.contract.present?
  json.contract do
    json.id resource.contract.id
    json.description resource.contract.description
    json.display_label resource.contract.display_label
    json.contract_type resource.contract.contract_type
    json.computed_total_value resource.contract.computed_total_value
    json.company_names resource.contract.companies.pluck(:name)
  end
else
  json.contract nil
end
json.system_modules resource.system_modules.map { |system_module| { id: system_module.id, name: system_module.name } }
json.classification_level resource.classification_level
# O nome da empresa no DueRules, enviado ao Agente de atendimento.
json.duerules_client resource.duerules_client
json.campaign_opt_in resource.campaign_opt_in
json.blocked resource.blocked
json.status resource.status
json.company_category_id resource.company_category_id
json.company_category (resource.company_category ? { id: resource.company_category.id, name: resource.company_category.name } : nil)
json.company_niche_id resource.company_niche_id
json.company_niche (resource.company_niche ? { id: resource.company_niche.id, name: resource.company_niche.name } : nil)
json.company_sub_niche_id resource.company_sub_niche_id
json.company_sub_niche (resource.company_sub_niche ? { id: resource.company_sub_niche.id, name: resource.company_sub_niche.name } : nil)
json.specialist_id resource.specialist_id
json.specialist (resource.specialist ? { id: resource.specialist.id, name: resource.specialist.name } : nil)
json.default_queue_id resource.default_queue_id
json.default_queue (resource.default_queue ? { id: resource.default_queue.id, name: resource.default_queue.name } : nil)
json.last_activity_at resource.last_activity_at.to_i if resource[:last_activity_at].present?
json.created_at resource.created_at.to_i if resource[:created_at].present?
json.updated_at resource.updated_at.to_i if resource[:updated_at].present?
