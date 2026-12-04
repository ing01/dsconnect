# Ticket filho pela API de Integracao - o mesmo que a aba Desenvolvimento do ticket faz
# na tela: abrir um chamado na Mesa de Desenvolvimento a partir do chamado do cliente
# (o pai, ex.: na Mesa Especialistas), ou vincular/desvincular um que ja existe.
#
#   GET    /tickets/:ticket_id/children            os filhos do ticket
#   POST   /tickets/:ticket_id/children            abre o filho  { "ticket": { ... } }
#   PUT    /tickets/:ticket_id/children/:id        vincula um ticket que ja existe como filho
#   DELETE /tickets/:ticket_id/children/:id        desvincula (o ticket continua existindo)
#
# Na abertura, o que nao vier e' preenchido como a tela preenche:
#   - Mesa: a de Desenvolvimento (a com o Modulo de Desenvolvimento ligado; senao a que tem
#     "desenvolv" no nome). Com `team_id`, vale a Mesa enviada;
#   - Estagio: o primeiro da Mesa;
#   - Titulo, Empresa e Solicitante: os do pai;
#   - Descricao: a do pai, em texto puro;
#   - Prioridade: media;
#   - Anexos do pai: copiados para o filho (`copy_attachments: false` desliga).
# A Categoria continua obrigatoria (da Mesa do filho), como na tela. Todos os outros campos
# do `POST /tickets` valem aqui (tipo, sprint, campos do Jira, estimativa...).
class Api::V1::Integrations::TicketChildrenController < Api::V1::Integrations::TicketsController
  DEV_TEAM_NAME = '%desenvolv%'.freeze

  before_action :set_parent

  def index
    @tickets = @parent.children.includes(:team, :ticket_column, :ticket_category, :company, :assignee, :children, :conversations).order(:id)
    @tickets_count = @tickets.size
    @current_page = 1
    render 'api/v1/integrations/tickets/index'
  end

  def create
    @ticket = current_account.tickets.new(create_attributes)
    @ticket.origin = 'integration_api'
    apply_child_defaults
    validate_new_dev_fields!
    validate_new_company!
    ActiveRecord::Base.transaction do
      @ticket.save!
      apply_company_level(@ticket.company, create_params)
      copy_parent_attachments if copy_attachments?
      log_child_created
      log_parent_change(previous: nil, current: @parent)
    end
    show_child(:created)
  end

  def update
    @ticket = current_account.tickets.find(params[:id])
    return show_child(:ok) if @ticket.parent_id == @parent.id

    previous = @ticket.parent
    ActiveRecord::Base.transaction do
      @ticket.update!(parent: @parent)
      log_parent_change(previous: previous, current: @parent)
    end
    show_child(:ok)
  end

  def destroy
    @ticket = @parent.children.find(params[:id])
    ActiveRecord::Base.transaction do
      @ticket.update!(parent: nil)
      log_parent_change(previous: @parent, current: nil)
    end
    head :no_content
  end

  private

  def set_parent
    @parent = current_account.tickets.find(params[:ticket_id])
  end

  # Sem `ticket` no corpo tudo vem do pai - so' a Categoria fica faltando (422).
  def create_params
    params[:ticket].present? ? super : ActionController::Parameters.new.permit
  end

  def apply_child_defaults
    @ticket.parent = @parent
    place_in_team
    @ticket.title = @parent.title if @ticket.title.blank?
    @ticket.description = plain_text(@parent.description) if @ticket.description.blank?
    @ticket.company_id ||= @parent.company_id
    @ticket.contact_id ||= @parent.contact_id
    @ticket.priority = 'medium' if create_params[:priority].blank?
  end

  # Mesa: a enviada, a do Estagio enviado, ou a de Desenvolvimento. Estagio: o enviado
  # (tem de ser da Mesa - o model recusa) ou o primeiro da Mesa.
  def place_in_team
    @ticket.team_id ||= @ticket.ticket_column&.team_id
    @ticket.team ||= development_team
    return if @ticket.ticket_column_id.present?

    @ticket.ticket_column = @ticket.team.ticket_columns.order(:position, :id).first ||
                            raise(InvalidRequest.new('the Mesa has no stages (ticket_column_id)', field: 'team_id'))
  end

  def development_team
    current_account.teams.where(development_module_enabled: true).order(:id).first ||
      current_account.teams.where('teams.name ILIKE ?', DEV_TEAM_NAME).order(:id).first ||
      raise(InvalidRequest.new('there is no Mesa de Desenvolvimento in the account; send team_id', field: 'team_id'))
  end

  def plain_text(html)
    ActionController::Base.helpers.strip_tags(html.to_s).gsub('&nbsp;', ' ').strip.presence
  end

  def copy_attachments?
    ActiveModel::Type::Boolean.new.cast(params.fetch(:copy_attachments, true)) != false
  end

  # Cada anexo ganha a PROPRIA copia do arquivo: apagar o anexo de um ticket nao pode
  # sumir com o do outro (a mesma regra do Tickets::ChildBuilder).
  def copy_parent_attachments
    @parent.ticket_attachments.each do |attachment|
      next unless attachment.file.attached?

      copy = @ticket.ticket_attachments.new(account_id: @ticket.account_id, user_id: attachment.user_id)
      attachment.file.blob.open do |file|
        blob = ActiveStorage::Blob.create_and_upload!(
          io: file, filename: attachment.file.filename.to_s, content_type: attachment.file.content_type
        )
        copy.file.attach(blob)
      end
      copy.save!
    end
  end

  # O mesmo Historico da tela: "abriu o filho #N" no pai (so' na abertura) e a troca de
  # pai no filho (abrir, vincular e desvincular).
  def log_child_created
    @parent.ticket_activities.create!(
      account_id: @parent.account_id, user: nil, activity_type: :child_created,
      new_value: @ticket.display_id.to_s, meta: { ticket_id: @ticket.id, source: 'integration' }
    )
  end

  def log_parent_change(previous:, current:)
    @ticket.ticket_activities.create!(
      account_id: @ticket.account_id, user: nil, activity_type: :parent_changed,
      previous_value: previous&.display_id&.to_s, new_value: current&.display_id&.to_s,
      meta: { ticket_id: current&.id, source: 'integration' }.compact
    )
  end

  def show_child(status)
    @ticket = current_account.tickets.includes(SHOW_INCLUDES).find(@ticket.id)
    render 'api/v1/integrations/tickets/show', status: status
  end
end
