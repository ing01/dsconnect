Rails.application.routes.draw do
  get '/privacidade', to: 'pages#privacy_policy'
  get '/exclusao-conta', to: 'pages#account_deletion'

  # AUTH STARTS
  mount_devise_token_auth_for 'User', at: 'auth', controllers: {
    confirmations: 'devise_overrides/confirmations',
    passwords: 'devise_overrides/passwords',
    sessions: 'devise_overrides/sessions',
    token_validations: 'devise_overrides/token_validations',
    omniauth_callbacks: 'devise_overrides/omniauth_callbacks'
  }, via: [:get, :post]

  post 'resend_confirmation', to: 'auth/resend_confirmations#create'

  ## renders the frontend paths only if its not an api only server
  if ActiveModel::Type::Boolean.new.cast(ENV.fetch('CW_API_ONLY_SERVER', false))
    root to: 'api#index'
  else
    root to: 'dashboard#index'

    get '/app', to: 'dashboard#index'
    get '/app/*params', to: 'dashboard#index'
    get '/app/accounts/:account_id/settings/inboxes/new/twitter', to: 'dashboard#index', as: 'app_new_twitter_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/microsoft', to: 'dashboard#index', as: 'app_new_microsoft_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/instagram', to: 'dashboard#index', as: 'app_new_instagram_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/tiktok', to: 'dashboard#index', as: 'app_new_tiktok_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_twitter_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_email_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_instagram_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_tiktok_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_instagram_inbox_settings'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_tiktok_inbox_settings'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_email_inbox_settings'
    get '/app/accounts/:account_id/onboarding/inbox-setup', to: 'dashboard#index', as: 'app_onboarding_inbox_setup'

    resource :widget, only: [:show]
    namespace :survey do
      resources :responses, only: [:show]
    end
    resource :slack_uploads, only: [:show]
  end

  get '/health', to: 'health#show'
  get '/api', to: 'api#index'
  namespace :api, defaults: { format: 'json' } do
    namespace :v1 do
      # A Area do Cliente. Fora de `accounts/:account_id` de proposito: a conta
      # do cliente vem do contato autenticado, nunca da URL - assim nao existe id
      # de conta para ele trocar.
      namespace :client do
        resource :session, only: [:create, :destroy], controller: 'sessions'
        # O app pergunta, antes do login, se existe versao nova (e se a dele ainda serve).
        resource :app_version, only: [:show], controller: 'app_versions'
        # Troca da senha padrao no primeiro acesso (sessao ja aberta).
        resource :password_change, only: [:update], controller: 'password_changes'
        resources :tickets, only: [:index, :show, :create] do
          # A resposta do cliente entra na conversa do ticket.
          resources :communications, only: [:create]
          # As propostas liberadas pela equipe. Sem `update`/`destroy`: o cliente
          # so' le o PDF e decide - e a decisao e' unica.
          resources :proposals, only: [] do
            member do
              get :pdf
              post :approve
              post :refuse
            end
          end
        end
        # O chat com a equipe: um item proprio do menu, sem relacao com ticket
        # nenhum - uma Conversation de verdade, visivel na tela de Conversas
        # dos atendentes.
        resource :chat, only: [:show], controller: 'chats' do
          resources :messages, only: [:create, :update], controller: 'chat_messages'
        end
        # O historico: sessoes de chat ja resolvidas, so leitura.
        resources :chat_history, only: [:index, :show]
        resource :push_subscription, only: [:create, :destroy], controller: 'push_subscriptions'
        resources :teams, only: [:index]
        # Os formularios publicados na Central de Ajuda, preenchidos pelo cliente logado.
        resources :forms, only: [:show] do
          resources :form_responses, only: [:create]
        end
        # A aba "Tutoriais": so' leitura - quem edita e' o administrador, em Configuracoes.
        resources :tutorials, only: [:index]
        # O Mural de Avisos: so' leitura - quem edita e' o administrador, em Configuracoes.
        resources :announcements, only: [:index]
        # Rascunho de ticket por IA (texto livre ou audio transcrito) - so
        # devolve categoria/titulo/descricao sugeridos, nunca cria o ticket.
        resources :ticket_drafts, only: [:create] do
          get :enabled, on: :collection
        end
        resources :notifications, only: [:index] do
          post :dismiss, on: :member
          post :dismiss_all, on: :collection
        end
        # O SAC: sugestoes, reclamacoes, elogios e pedidos de melhoria. Sem
        # `update` nem `destroy` - depois de registrada, o que o cliente faz e
        # acompanhar e responder.
        resources :manifestations, only: [:index, :show, :create] do
          resources :messages, only: [:create], controller: 'manifestation_messages'
        end
        # A avaliacao mensal de satisfacao. Recurso SINGULAR: do ponto de
        # vista do contato so existe "a avaliacao deste mes", nunca uma lista
        # com id para escolher.
        resource :monthly_satisfaction_survey, only: [:show, :create]
        # A lista plana de Categorias do formulario de abertura.
        resources :categories, only: [:index]
        # A redefinicao de senha. Sem sessao de proposito - quem esqueceu a
        # senha nao tem nenhuma; quem autoriza e o token do e-mail. O PEDIDO do
        # link entra pelo botao compartilhado da tela de login.
        resource :password, only: [:update], controller: 'passwords'
        resource :account, only: [:destroy], controller: 'accounts'
      end

      # A API de Integracao de Tickets - para um sistema EXTERNO (ex: a IA de
      # triagem de outro time) ler/rotear tickets. Fora de `accounts/:account_id`
      # pela mesma razao do `client` acima: a conta vem da chave de API
      # (header `X-Ticket-Api-Key`), nunca da URL.
      namespace :integrations do
        resources :tickets, only: [:index, :show, :create, :update] do
          patch :route, on: :member
          resources :comments, controller: 'ticket_comments', only: [:index]
          resources :attachments, controller: 'ticket_attachments', only: [:index, :create]
          resources :conversations, controller: 'ticket_conversations', only: [:index, :create, :destroy]
          # Ticket filho (o mesmo da aba Desenvolvimento): abrir, listar, vincular e desvincular.
          resources :children, controller: 'ticket_children', only: [:index, :create, :update, :destroy]
        end
        resources :teams, only: [:index]
        resources :companies, only: [:index, :show]
        resources :ticket_categories, only: [:index]
        resources :ticket_complexities, only: [:index]
        resources :service_catalog_items, only: [:index]
        resources :users, only: [:index, :show]
        resources :sprints, only: [:index]
      end

      # ----------------------------------
      # start of account scoped api routes
      resources :accounts, only: [:create, :show, :update] do
        member do
          post :update_active_at
          get :cache_keys
        end

        scope module: :accounts do
          namespace :actions do
            resource :contact_merge, only: [:create]
          end
          resource :bulk_actions, only: [:create]
          # `controller:` explicito - sem isso o Rails infere o controller no
          # PLURAL (ConversationDistributionsController) mesmo pra um
          # `resource` singular, e como a classe real e' singular
          # (Api::V1::Accounts::ConversationDistributionController), a rota
          # ficava registrada apontando pra uma classe inexistente - 404
          # "Not Found" mesmo com a rota presente (bug relatado pela Ingrid,
          # 2026-11-13).
          resource :conversation_distribution, only: [:create], controller: 'conversation_distribution'
          resource :onboarding, only: [:update] do
            get :help_center_generation
          end
          # Relatorio de apontamentos: horas por nivel e por pessoa. So leitura.
          resources :ticket_time_reports, only: [:index]
          resources :ticket_sla_reports, only: [:index]
          # Relatorio de tickets: uma linha por ticket, filtravel por cliente,
          # status, responsavel, catalogo e periodo. So leitura.
          resources :ticket_reports, only: [:index]
          # Relatorio "Chat detalhado": uma linha por conversa + resumo do periodo, e o mesmo
          # em Excel (`export`). So leitura.
          resources :chat_detail_reports, only: [:index] do
            get :export, on: :collection
          end
          # Atendimentos da IA: o que o Agente de atendimento resolveu, repassou ou nao
          # entendeu, com exportacao em Excel e PDF. So leitura.
          resources :ai_attendance_reports, only: [:index, :show] do
            get :export, on: :collection
          end
          # O arquivo com as conversas completas, montado em segundo plano.
          resources :ai_attendance_exports, only: [:create, :show] do
            get :download, on: :member
          end
          resources :agents, only: [:index, :create, :update, :destroy] do
            post :bulk_create, on: :collection
            # Atalho administrativo: a redefinicao normal depende do e-mail de
            # recuperacao, que nao chega onde nao ha SMTP.
            post :reset_password, on: :member
          end
          namespace :captain do
            resource :preferences, only: [:show, :update]
            resources :assistants do
              member do
                post :playground
                get :metrics
                get :faq_stats
                get :summary
                get :drilldown
              end
              resource :stats, only: [], controller: :assistant_stats do
                get :overview
                get :overview_summary
                get :resolution_flow
                get :resolution_trend
              end
              collection do
                get :tools
              end
              resources :inboxes, only: [:index, :create, :destroy], param: :inbox_id
              resources :scenarios
            end
            resources :agent_sessions, only: [:show]
            resources :assistant_responses do
              get :drilldown, on: :member
            end
            resources :faq_suggestions, only: [:index, :show, :update] do
              post :approve, on: :member
              post :dismiss, on: :member
            end
            resources :message_reports, only: [:create]
            resources :bulk_actions, only: [:create]
            resources :copilot_threads, only: [:index, :create, :destroy] do
              resources :copilot_messages, only: [:index, :create] do
                resource :feedback, only: [:create, :destroy], controller: 'copilot_message_feedbacks'
              end
            end
            resources :custom_tools do
              post :test, on: :collection
            end
            resources :documents, only: [:index, :show, :create, :destroy] do
              post :sync, on: :member
              get :drilldown, on: :member
            end
            resource :tasks, only: [], controller: 'tasks' do
              post :rewrite
              post :summarize
              post :reply_suggestion
              post :label_suggestion
              post :follow_up
            end
          end
          resource :saml_settings, only: [:show, :create, :update, :destroy]
          resources :agent_bots, only: [:index, :create, :show, :update, :destroy] do
            delete :avatar, on: :member
            post :reset_access_token, on: :member
            post :reset_secret, on: :member
            post :playground, on: :member
            post :playground_reset, on: :member
            get :playground_result, on: :member
          end
          resources :conversation_flows, only: [:index, :create, :show, :update, :destroy] do
            resources :flow_steps, only: [:index, :create, :update, :destroy] do
              collection do
                patch :reorder
              end
            end
          end
          resources :contact_inboxes, only: [] do
            collection do
              post :filter
            end
          end
          resources :assignable_agents, only: [:index]
          resource :audit_logs, only: [:show]
          resources :callbacks, only: [] do
            collection do
              post :register_facebook_page
              get :register_facebook_page
              post :facebook_pages
              post :reauthorize_page
            end
          end
          resources :canned_responses, only: [:index, :create, :update, :destroy]
          resources :automation_rules, only: [:index, :create, :show, :update, :destroy] do
            # O historico do fluxo pertence a regra, e so leitura.
            resources :flow_runs, module: 'automation_rules', only: [:index, :show]
            post :clone
          end
          resources :macros, only: [:index, :create, :show, :update, :destroy] do
            post :execute, on: :member
          end
          resources :sla_policies, only: [:index, :create, :show, :update, :destroy]
          resources :custom_roles, only: [:index, :create, :show, :update, :destroy]
          resources :agent_capacity_policies, only: [:index, :create, :show, :update, :destroy] do
            scope module: :agent_capacity_policies do
              resources :users, only: [:index, :create, :destroy]
              resources :inbox_limits, only: [:create, :update, :destroy]
            end
          end
          resources :campaigns, only: [:index, :create, :show, :update, :destroy] do
            if ChatwootApp.enterprise?
              get 'analytics/metrics', to: 'campaigns/analytics#metrics'
              get 'analytics/contacts', to: 'campaigns/analytics#contacts'
            end
          end
          resources :dashboard_apps, only: [:index, :show, :create, :update, :destroy]
          namespace :channels do
            resource :twilio_channel, only: [:create]
          end
          resources :conversations, only: [:index, :create, :show, :update, :destroy] do
            collection do
              get :meta
              get :search
              get :unread_counts, to: 'conversations/unread_counts#index'
              get :waiting_on_me, to: 'conversations/waiting_on_me#index'
              post :filter
            end
            scope module: :conversations do
              resources :messages, only: [:index, :create, :destroy, :update] do
                member do
                  post :translate
                  post :retry
                  post :edit_content
                end
              end
              resources :assignments, only: [:create]
              resources :labels, only: [:create, :index]
              resources :automation_flow_runs, only: [:index]
              resource :participants, only: [:show, :create, :update, :destroy]
              # Mensagens das conversas anteriores do mesmo cliente (historico
              # dentro da conversa nova).
              resource :contact_history, only: [:show]
              # Ficha do atendimento (motivo, o que foi feito, resolucao) gerada pela IA.
              resource :attendance_record, only: [:show, :create]
              # "Resumo do cliente": contato, empresa, tickets e conversas anteriores.
              if ChatwootApp.enterprise?
                resource :customer_briefing, only: [:show] do
                  post :summary
                end
              end
              resource :direct_uploads, only: [:create]
              resource :draft_messages, only: [:show, :update, :destroy]
              # "Abrir ticket automaticamente": a IA le a conversa e sugere
              # Mesa/Categoria/titulo/descricao - o atendente ainda confirma.
              resource :ticket_draft, only: [:create]
            end
            member do
              post :mute
              post :unmute
              post :transcript
              post :toggle_status
              post :extend_pause
              post :toggle_priority
              post :toggle_typing_status
              post :update_last_seen
              post :unread
              post :custom_attributes
              post :destroy_custom_attributes
              get :attachments
              get :linked_tickets
              get :inbox_assistant
              get :reporting_events if ChatwootApp.enterprise?
            end
          end

          resources :search, only: [:index] do
            collection do
              get :conversations
              get :messages
              get :contacts
              get :articles
            end
          end

          resources :companies, only: [:index, :show, :create, :update, :destroy] do
            collection do
              get :search
              post :bulk_update
              get :bulk_updates
            end
            member do
              post :destroy_custom_attributes
              delete :avatar
            end
            scope module: :companies do
              resources :contacts, only: [:index, :create, :destroy] do
                collection do
                  get :search
                end
              end
              resources :conversations, only: [:index]
              resources :notes, only: [:index]
              resources :tickets, only: [:index]
              resources :credentials, only: [:index, :show, :create, :update, :destroy]
            end
            collection do
              get :cnpj_lookup
            end
          end
          resources :system_modules, only: [:index, :create]
          resources :company_categories, only: [:index, :create]
          resources :company_niches, only: [:index, :create]
          resources :company_sub_niches, only: [:index, :create]
          resources :products, only: [:index, :create, :update, :destroy]
          resources :product_groups, only: [:index, :create, :update, :destroy]
          resources :contracts, only: [:index, :show, :create, :update, :destroy] do
            collection do
              get :search
            end
          end
          resources :mood_entries, only: [:index, :create] do
            collection do
              get :today
            end
          end
          resources :contacts, only: [:index, :show, :update, :create, :destroy] do
            collection do
              get :active
              get :search
              post :filter
              post :import
              post :export
            end
            member do
              get :contactable_inboxes
              # Quem ja esta atendendo este cliente (aviso antes de abrir outra conversa).
              get :attendance
              post :destroy_custom_attributes
              delete :avatar
              # Acesso do contato a Area do Cliente: ligar, desligar e definir
              # a credencial. E atributo do contato, entao mora na rota dele.
              patch :client_access
            end
            scope module: :contacts do
              resources :conversations, only: [:index]
              resources :contact_inboxes, only: [:create]
              resources :labels, only: [:create, :index]
              resources :notes
              get :attachments, to: 'attachments#index'
              post :call, on: :member, to: 'calls#create' if ChatwootApp.enterprise?
            end
          end
          # Exportacao para Excel (Configuracoes > Dados > Exportar): pede, acompanha, baixa.
          resources :data_exports, only: [:index, :create] do
            get :download, on: :member
          end
          resources :data_imports, only: [:index, :show, :create] do
            collection do
              post :validate_source
              post :upload
            end
            member do
              post :start
              post :retry, action: :retry_import
              post :abandon
              get :error_logs
              get :skip_logs
              get :unmatched_companies
              delete :unmatched_companies, action: :destroy_unmatched_companies
              get :duplicate_companies
              delete :duplicate_companies, action: :destroy_duplicate_companies
            end
          end
          resources :csat_survey_responses, only: [:index] do
            collection do
              get :metrics
              get :download
            end
            member do
              patch :update if ChatwootApp.enterprise?
            end
          end
          resources :applied_slas, only: [:index] do
            collection do
              get :metrics
              get :download
            end
          end
          resources :reporting_events, only: [:index] if ChatwootApp.enterprise?

          if ChatwootApp.enterprise?
            resources :calls, only: [:index]
            resources :whatsapp_calls, only: [:show] do
              member do
                post :accept
                post :reject
                post :terminate
                post :upload_recording
              end
              collection do
                post :initiate
              end
            end
          end

          resources :custom_attribute_definitions, only: [:index, :show, :create, :update, :destroy]
          resources :custom_filters, only: [:index, :show, :create, :update, :destroy]
          resource :branded_email_layout, only: [:show, :update]
          resources :inboxes, only: [:index, :show, :create, :update, :destroy] do
            get :assignable_agents, on: :member
            get :campaigns, on: :member
            get :agent_bot, on: :member
            get :message_templates, on: :member
            post :set_agent_bot, on: :member
            delete :avatar, on: :member
            post :greeting_attachment, on: :member
            delete :greeting_attachment, on: :member, action: :destroy_greeting_attachment
            post :sync_templates, on: :member
            put :whatsapp_business_management_token, on: :member
            get :health, on: :member
            post :register_webhook, on: :member
            post :reset_secret, on: :member
            if ChatwootApp.enterprise?
              resource :conference, only: %i[create destroy], controller: 'conference' do
                get :token, on: :member
              end
              post :enable_whatsapp_calling, on: :member
              post :disable_whatsapp_calling, on: :member
              post :set_inbound_calls, on: :member
            end

            resource :csat_template, only: [:show, :create], controller: 'inbox_csat_templates' do
              post :analyze, on: :collection
            end
          end

          resources :inbox_members, only: [:create, :show], param: :inbox_id do
            collection do
              delete :destroy
              patch :update
            end
          end
          resources :labels, only: [:index, :show, :create, :update, :destroy]

          resources :notifications, only: [:index, :update, :destroy] do
            collection do
              post :read_all
              get :unread_count
              post :destroy_all
            end
            member do
              post :snooze
              post :unread
            end
          end
          resource :notification_settings, only: [:show, :update]

          resources :teams do
            resources :team_members, only: [:index, :create] do
              collection do
                delete :destroy
                patch :update
                # Em quais niveis cada membro pode atuar. Fora do `update`
                # porque aquele trabalha com listas de ids, e nivel e atributo
                # de cada membro.
                patch :update_levels
              end
            end
            resources :ticket_columns, only: [:index, :create, :update, :destroy] do
              collection do
                patch :reorder
              end
            end
            resources :ticket_categories, only: [:index, :create, :update, :destroy]
            # Sprints do Modulo de Desenvolvimento - so' existem/aparecem em
            # Mesas com `development_module_enabled`, mas a rota e' igual a
            # qualquer outra configuracao aninhada na Mesa.
            resources :sprints, only: [:index, :create, :update] do
              member do
                post :activate
                post :conclude
              end
            end
            # A matriz Mesa x Prioridade dos prazos de atendimento e solucao.
            # Aninhada na Mesa porque e o que ela e: configuracao da Mesa.
            resources :ticket_sla_policies, only: [:index, :create, :update, :destroy]
            # O expediente da Mesa, que os tres SLAs respeitam.
            resource :working_hours, controller: 'team_working_hours', only: [:show, :update]
          end

          resources :queues, only: [:index, :create, :show, :update, :destroy] do
            collection do
              post :claim_next
            end
          end

          # Configuracao de Atendimento: dias/horarios em que a triagem
          # automatica pode comecar - conta inteira, nao por Inbox/Mesa.
          resources :attendance_windows, only: [:index] do
            collection do
              post :bulk_update
            end
          end

          # Banco de GIFs do Chat Interno (busca no Giphy, chave so no servidor).
          resources :chat_gifs, only: [:index]
          # Chat Interno: conversa entre funcionarios, separada das
          # Conversations com clientes.
          resources :chat_channels, only: [:index, :show, :create, :update, :destroy] do
            collection do
              post :direct
            end
            member do
              post :read
              post :mark_unread
              post :add_member
              delete :remove_member
            end
            # O upload vai direto para o storage; a aplicacao so registra o blob.
            resources :direct_uploads, module: 'chat_channels', only: [:create]
            resources :messages, controller: 'chat_messages', only: [:index, :create, :update, :destroy] do
              collection do
                get :pinned
              end
              member do
                post :toggle_reaction
                post :toggle_pin
                post :mark_unread
              end
            end
          end

          resources :ticket_bulk_operations, only: [:index, :show, :create] do
            collection { post :preview }
            member do
              post :undo
              post :retry_failed
            end
          end

          resources :tickets do
            collection do
              # Exportacao da Busca detalhada, nos mesmos filtros do index.
              get :export
              # O contador da Triagem no menu lateral - so o numero, sem os tickets.
              get :triage_count
              post :ensure_default_mesa
            end
            member do
              patch :move
              patch :resolve
              patch :reopen
              patch :close
              post :close_children
              patch :cancel
              patch :block
              patch :unblock
              # Da o visto no selo "filho concluido" do cartao.
              patch :acknowledge_child_completed
              # Triagem: aceitar o chamado do cliente e encaminha-lo.
              patch :approve_triage
              patch :classify
              patch :transfer
              patch :set_parent
              patch :assign_to_me
              post :create_child
              post :merge
              post :duplicate
              post :add_sla_hours
              post :summarize_conversation
            end
            resources :ticket_conversations, only: [:create, :destroy]
            resource :viewers, controller: 'ticket_viewers', only: [:create, :destroy]
            resources :comments, controller: 'ticket_comments', only: [:index, :create, :destroy]
            resources :activities, controller: 'ticket_activities', only: [:index]
            resources :attachments, controller: 'ticket_attachments', only: [:index, :create, :destroy] do
              collection { get :download_all }
            end
            resources :followers, controller: 'ticket_followers', only: [:index, :create, :destroy]
            resources :customer_communications, controller: 'ticket_customer_communications', only: [:index, :create]
            resources :checklist_items, controller: 'ticket_checklist_items', only: [:index, :create, :update, :destroy] do
              member do
                patch :toggle
                post :fill_form
              end
              collection do
                post :attach_checklist
              end
            end
            resources :time_entries, controller: 'ticket_time_entries', only: [:index, :create, :update, :destroy]
            # Cronometro de apontamento: inicia/pausa/continua/finaliza. Ao finalizar vira um
            # time_entry comum; so' o proprio agente enxerga e mexe nos seus.
            resources :timers, controller: 'ticket_timers', only: [:index, :create, :destroy] do
              member do
                post :pause
                post :resume
                post :finish
              end
            end
            # Aba Valorizacao: propostas comerciais de melhoria. `defaults` traz o
            # formulario preenchido com a Empresa do ticket; `pdf` entrega o documento.
            resources :proposals, controller: 'ticket_proposals', only: [:index, :create, :update, :destroy] do
              get :defaults, on: :collection
              get :pdf, on: :member
            end
          end

          # Importacao de tickets de outro sistema, via CSV - Configuracoes >
          # Tickets > Importar. Nao aninhado em `tickets`: importa um lote,
          # nao mexe num ticket especifico. `show` e consultado
          # periodicamente pra acompanhar o progresso (roda em segundo
          # plano - ver Tickets::ImportJob).
          resources :ticket_imports, only: [:index, :create, :show]

          # Quadro de Sugestoes de melhoria - 1 por conta, nao aninhado em Team.
          resources :suggestions, only: [:index, :create, :update, :destroy] do
            member do
              patch :move
              post :block
              post :unblock
            end
          end
          resources :suggestion_columns, only: [:index, :create, :update, :destroy] do
            collection do
              patch :reorder
            end
          end
          resources :suggestion_priorities, only: [:index, :create, :update, :destroy]
          resources :suggestion_categories, only: [:index, :create, :update, :destroy]
          # Tutoriais da aba "Tutoriais" da Area do Cliente (so' administrador).
          resources :client_tutorials, only: [:index, :create, :update, :destroy]
          resources :client_tutorial_modules, only: [:index, :create, :update, :destroy]
          # Mural de Avisos do Portal do Cliente (so' administrador).
          resources :client_announcements, only: [:index, :create, :update, :destroy]
          # Tempos e ritmo do Painel de Conversas (so' administrador).
          resource :conversation_panel_setting, only: [:show, :update]
          # O video vai direto ao storage; a aplicacao so' registra o blob.
          resource :client_tutorial_uploads, only: [:create], controller: 'client_tutorials/direct_uploads'

          resources :projects do
            collection do
              get :counts
            end
            member do
              post :generate_tickets
              post :create_schedule
              post :cancel
              post :reactivate
            end
          end
          resources :project_modules
          resources :project_task_templates
          resources :checklists
          # Os nichos e sub-nichos de empresa que cada agente atende (Configuracoes).
          resources :agent_niches, only: [:index, :update]
          resources :forms do
            resources :form_responses, only: [:index, :show, :create]
          end

          # Painel Comercial (CRM) - cadastro proprio, acesso restrito via
          # `commercial_manage` (ver Crm::ClientPolicy/Crm::SalePolicy).
          namespace :crm do
            resources :clients do
              member do
                patch :change_representative
              end
            end
            resources :sales
            resources :contract_templates, only: [:index, :create, :destroy]
            resources :generated_contracts, only: [:index, :create]
            resource :dashboard, only: [:show]
          end

          resources :implementation_reports, only: [] do
            collection do
              get :hours_summary
              get :monthly
              get :by_implementer
              get :by_module
              get :incidence
              get :complexity
            end
          end

          # Os niveis de Complexidade do ticket. Lista da CONTA, como o catalogo -
          # quais Mesas oferecem cada nivel vai no proprio registro.
          resources :ticket_complexities, only: [:index, :create, :update, :destroy]
          # Mensagens automaticas ao cliente, por Estagio ou por troca de Mesa.
          resources :ticket_customer_notice_rules, only: [:index, :create, :update, :destroy]
          # A chave usada pela API de Integracao de Tickets (ver
          # Api::V1::Integrations) - singular de proposito, uma por conta.
          resource :ticket_api_key, only: [:show, :create, :destroy]
          # O SAC do lado da equipe. `convert` cria o ticket pelo mecanismo
          # existente e guarda o vinculo - uma acao propria porque nao e uma
          # alteracao da manifestacao, e sim a criacao de outro registro.
          resources :manifestations do
            post :convert, on: :member
            post :convert_to_suggestion, on: :member
            resources :messages, only: [:create], controller: 'manifestation_messages'
          end
          # A avaliacao mensal, do lado interno - so leitura; quem grava e o
          # Portal.
          resources :monthly_satisfaction_surveys, only: [:index, :show]
          resources :service_catalogs do
            resources :areas, controller: 'service_catalog_areas', only: [:create, :update, :destroy] do
              resources :items, controller: 'service_catalog_items', only: [:create, :update, :destroy]
            end
          end

          resources :calendar_events, only: [:index, :create, :show, :update, :destroy]

          # Assignment V2 Routes
          resources :assignment_policies do
            resources :inboxes, only: [:index, :create, :destroy], module: :assignment_policies
          end

          resources :inboxes, only: [] do
            resource :assignment_policy, only: [:show, :create, :destroy], module: :inboxes
          end

          namespace :twitter do
            resource :authorization, only: [:create]
          end

          namespace :microsoft do
            resource :authorization, only: [:create]
          end

          namespace :google do
            resource :authorization, only: [:create]
          end

          namespace :instagram do
            resource :authorization, only: [:create]
          end

          namespace :tiktok do
            resource :authorization, only: [:create]
          end

          namespace :notion do
            resource :authorization, only: [:create]
          end

          namespace :whatsapp do
            resource :authorization, only: [:create]
          end

          resources :webhooks, only: [:index, :create, :update, :destroy]
          namespace :integrations do
            resources :apps, only: [:index, :show]
            resources :hooks, only: [:show, :create, :update, :destroy] do
              member do
                post :process_event
              end
            end
            resource :slack, only: [:create, :update, :destroy], controller: 'slack' do
              member do
                get :list_all_channels
              end
            end
            resource :dyte, controller: 'dyte', only: [] do
              collection do
                post :create_a_meeting
                post :add_participant_to_meeting
              end
            end
            resource :shopify, controller: 'shopify', only: [:destroy] do
              collection do
                post :auth
                get :orders
              end
            end
            resource :linear, controller: 'linear', only: [] do
              collection do
                delete :destroy
                get :teams
                get :team_entities
                post :create_issue
                post :link_issue
                post :unlink_issue
                get :search_issue
                get :linked_issues
              end
            end
            resource :notion, controller: 'notion', only: [] do
              collection do
                delete :destroy
              end
            end
          end
          resources :portals do
            member do
              patch :archive
              delete :logo
              post :send_instructions
              get :ssl_status
            end
            resources :categories do
              post :reorder, on: :collection
            end
            namespace :articles do
              resource :bulk_actions, only: [] do
                post :translate
                patch :update_status
                patch :update_category
                delete :delete_articles
              end
            end
            resources :articles do
              post :reorder, on: :collection
              get :tree, on: :collection
              patch :move, on: :member
            end
          end

          resources :upload, only: [:create]
        end
      end
      # end of account scoped api routes
      # ----------------------------------

      namespace :integrations do
        resources :webhooks, only: [:create]
      end

      # Frontend API endpoint to trigger SAML authentication flow
      post 'auth/saml_login', to: 'auth#saml_login'

      resource :profile, only: [:show, :update] do
        delete :avatar, on: :collection
        member do
          post :availability
          post :auto_offline
          put :set_active_account
          post :resend_confirmation
          post :reset_access_token
        end

        # MFA routes
        scope module: 'profile' do
          resource :mfa, controller: 'mfa', only: [:show, :create, :destroy] do
            post :verify
            post :backup_codes
          end
          resources :sessions, only: [:index, :destroy]
        end
      end

      resource :notification_subscriptions, only: [:create, :destroy]

      namespace :widget do
        resource :direct_uploads, only: [:create]
        resource :config, only: [:create]
        resources :campaigns, only: [:index]
        resources :events, only: [:create]
        resources :messages, only: [:index, :create, :update]
        resources :conversations, only: [:index, :create] do
          collection do
            post :destroy_custom_attributes
            post :set_custom_attributes
            post :update_last_seen
            post :toggle_typing
            post :transcript
            get  :toggle_status
          end
        end
        resource :contact, only: [:show, :update] do
          collection do
            post :destroy_custom_attributes
            patch :set_user
          end
        end
        resources :inbox_members, only: [:index]
        resources :labels, only: [:create, :destroy]
        namespace :integrations do
          resource :dyte, controller: 'dyte', only: [] do
            collection do
              post :add_participant_to_meeting
            end
          end
        end
      end
    end

    namespace :v2 do
      resources :accounts, only: [:create] do
        scope module: :accounts do
          resources :summary_reports, only: [] do
            collection do
              get :agent
              get :team
              get :inbox
              get :label
              get :channel
            end
          end
          resources :reports, only: [:index] do
            collection do
              get :summary
              get :bot_summary
              get :agents
              get :inboxes
              get :labels
              get :teams
              get :conversations
              get :conversations_summary
              get :conversation_traffic
              get :drilldown
              get :bot_metrics
              get :inbox_label_matrix
              get :first_response_time_distribution
              get :outgoing_messages_count
            end
          end
          resource :year_in_review, only: [:show]
          resource :helpdesk_overview, only: [:show]
          resource :conversation_panel, only: [:show], controller: 'conversation_panel'
          resources :live_reports, only: [] do
            collection do
              get :conversation_metrics
              get :grouped_conversation_metrics
            end
          end
        end
      end
    end
  end

  if ChatwootApp.enterprise?
    namespace :enterprise, defaults: { format: 'json' } do
      namespace :api do
        namespace :v1 do
          resources :accounts do
            member do
              post :checkout
              post :subscription
              post :select_billing_currency
              get :limits
              post :toggle_deletion
              post :topup_checkout
              get :topup_options
            end
          end
        end
      end

      post 'webhooks/stripe', to: 'webhooks/stripe#process_payload'
      post 'webhooks/firecrawl', to: 'webhooks/firecrawl#process_payload'
    end
  end

  # ----------------------------------------------------------------------
  # Routes for platform APIs
  namespace :platform, defaults: { format: 'json' } do
    namespace :api do
      namespace :v1 do
        resources :users, only: [:create, :show, :update, :destroy] do
          member do
            get :login
            post :token
          end
        end
        resources :agent_bots, only: [:index, :create, :show, :update, :destroy] do
          delete :avatar, on: :member
        end
        resources :accounts, only: [:index, :create, :show, :update, :destroy] do
          resources :account_users, only: [:index, :create] do
            collection do
              delete :destroy
            end
          end
          resources :email_channel_migrations, only: [:create]
        end
      end
    end
  end

  # ----------------------------------------------------------------------
  # Routes for inbox APIs Exposed to contacts
  namespace :public, defaults: { format: 'json' } do
    namespace :api do
      namespace :v1 do
        resources :inboxes do
          scope module: :inboxes do
            resources :contacts, only: [:create, :show, :update] do
              resources :conversations, only: [:index, :create, :show] do
                member do
                  post :toggle_status
                  post :toggle_typing
                  post :update_last_seen
                end

                resources :messages, only: [:index, :create, :update]
              end
            end
          end
        end

        resources :csat_survey, only: [:show, :update]

        # O formulario ABERTO (sem login): o codigo do link e' o `public_token`, nao o id.
        resources :forms, only: [:show], param: :token do
          post :responses, on: :member, action: :create
        end
      end
    end
  end

  get 'hc/:slug', to: 'public/api/v1/portals#show'
  get 'hc/:slug/sitemap.xml', to: 'public/api/v1/portals#sitemap'
  get 'hc/:slug/:locale', to: 'public/api/v1/portals#show', as: :public_portal_locale
  get 'hc/:slug/:locale/search', to: 'public/api/v1/portals/search#index', as: :portal_search
  get 'hc/:slug/:locale/articles', to: 'public/api/v1/portals/articles#index'
  get 'hc/:slug/:locale/categories', to: 'public/api/v1/portals/categories#index'
  get 'hc/:slug/:locale/categories/:category_slug', to: 'public/api/v1/portals/categories#show', as: :public_portal_category
  get 'hc/:slug/:locale/categories/:category_slug/articles', to: 'public/api/v1/portals/articles#index'
  get 'hc/:slug/articles/:article_slug.png', to: 'public/api/v1/portals/articles#tracking_pixel'
  get 'hc/:slug/articles/:article_slug.md', to: 'public/api/v1/portals/articles#show_markdown', as: :public_portal_article_markdown,
                                            defaults: { format: :md }
  get 'hc/:slug/articles/:article_slug', to: 'public/api/v1/portals/articles#show', as: :public_portal_article

  # ----------------------------------------------------------------------
  # Used in mailer templates
  resource :app, only: [:index] do
    resources :accounts do
      resources :conversations, only: [:show]
    end
  end

  # ----------------------------------------------------------------------
  # Routes for channel integrations
  mount Facebook::Messenger::Server, at: 'bot'
  get 'webhooks/twitter', to: 'api/v1/webhooks#twitter_crc'
  post 'webhooks/twitter', to: 'api/v1/webhooks#twitter_events'
  post 'webhooks/line/:line_channel_id', to: 'webhooks/line#process_payload'
  post 'webhooks/telegram/:bot_token', to: 'webhooks/telegram#process_payload'
  post 'webhooks/sms/:phone_number', to: 'webhooks/sms#process_payload'
  get 'webhooks/whatsapp/:phone_number', to: 'webhooks/whatsapp#verify'
  post 'webhooks/whatsapp/:phone_number', to: 'webhooks/whatsapp#process_payload'
  get 'webhooks/instagram', to: 'webhooks/instagram#verify'
  post 'webhooks/instagram', to: 'webhooks/instagram#events'
  post 'webhooks/tiktok', to: 'webhooks/tiktok#events'
  post 'webhooks/shopify', to: 'webhooks/shopify#events'

  namespace :twitter do
    resource :callback, only: [:show]
  end

  namespace :linear do
    resource :callback, only: [:show]
  end

  namespace :shopify do
    resource :callback, only: [:show]
  end

  namespace :twilio do
    resources :callback, only: [:create]
    resources :delivery_status, only: [:create]

    if ChatwootApp.enterprise?
      post 'voice/call/:phone', to: 'voice#call_twiml', as: :voice_call
      post 'voice/status/:phone', to: 'voice#status', as: :voice_status
      post 'voice/conference_status/:phone', to: 'voice#conference_status', as: :voice_conference_status
      post 'voice/recording_status/:phone', to: 'voice#recording_status', as: :voice_recording_status
    end
  end

  get 'microsoft/callback', to: 'microsoft/callbacks#show'
  get 'google/callback', to: 'google/callbacks#show'
  get 'instagram/callback', to: 'instagram/callbacks#show'
  get 'tiktok/callback', to: 'tiktok/callbacks#show'
  get 'notion/callback', to: 'notion/callbacks#show'
  # ----------------------------------------------------------------------
  # Routes for external service verifications
  get '.well-known/assetlinks.json' => 'android_app#assetlinks'
  get '.well-known/apple-app-site-association' => 'apple_app#site_association'
  get '.well-known/microsoft-identity-association.json' => 'microsoft#identity_association'
  get '.well-known/cf-custom-hostname-challenge/:id', to: 'custom_domains#verify'

  # ----------------------------------------------------------------------
  # Internal Monitoring Routes
  require 'sidekiq/web'
  require 'sidekiq/cron/web'

  devise_for :super_admins, path: 'super_admin', controllers: { sessions: 'super_admin/devise/sessions' }
  devise_scope :super_admin do
    get 'super_admin/logout', to: 'super_admin/devise/sessions#destroy'
    namespace :super_admin do
      root to: 'dashboard#index'

      resource :app_config, only: [:show, :create]
      resource :push_diagnostics, only: [:show, :create] do
        post :destroy_subscriptions, on: :collection
      end

      # order of resources affect the order of sidebar navigation in super admin
      resources :accounts, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        post :seed, on: :member
        post :reset_cache, on: :member
      end
      resources :users, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        delete :avatar, on: :member, action: :destroy_avatar
        post :resend_confirmation, on: :member
      end

      resources :access_tokens, only: [:index, :show]
      resources :installation_configs, only: [:index, :new, :create, :show, :edit, :update]
      resources :agent_bots, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        delete :avatar, on: :member, action: :destroy_avatar
      end
      resources :platform_apps, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :platform_banners
      resource :instance_status, only: [:show]

      resource :settings, only: [:show] do
        get :refresh, on: :collection
      end

      # resources that doesn't appear in primary navigation in super admin
      resources :account_users, only: [:new, :create, :show, :destroy]
    end
    authenticated :super_admin do
      mount Sidekiq::Web => '/monitoring/sidekiq'
    end
  end

  namespace :installation do
    get 'onboarding', to: 'onboarding#index'
    post 'onboarding', to: 'onboarding#create'
  end

  # ---------------------------------------------------------------------
  # Routes for swagger docs
  get '/swagger/*path', to: 'swagger#respond'
  get '/swagger', to: 'swagger#respond'

  # ----------------------------------------------------------------------
  # Routes for testing
  resources :widget_tests, only: [:index] unless Rails.env.production?
end
