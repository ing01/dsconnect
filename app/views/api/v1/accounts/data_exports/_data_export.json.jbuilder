json.id data_export.id
json.kind data_export.kind
json.status data_export.status
json.filters data_export.filters
json.row_count data_export.row_count
json.error_message data_export.error_message
json.requested_by data_export.user&.name || data_export.requested_by_name
json.created_at data_export.created_at.to_i
json.started_at data_export.started_at&.to_i
json.completed_at data_export.completed_at&.to_i
json.expires_at data_export.expires_at&.to_i
json.downloadable data_export.downloadable?
json.file_size data_export.file.attached? ? data_export.file.byte_size : nil
