# OUTSIDER (Agenda): um contato registrado ("Registrar contato"): o resultado da ligação ou conversa, a observação, o
# que ele concluiu (tarefa do negócio, follow-up do ERP, retorno anterior) e o próximo retorno. Com negócio, o próximo
# retorno vira tarefa do negócio (next_task_id); sem negócio e sem gravar no ERP, ele fica aqui (next_at) e aparece na
# Agenda até alguém registrar o contato seguinte (next_done_at). Com negócio, o registro também entra na linha do tempo.
class Outsider::Crm::ContactLog < ApplicationRecord
  include Outsider::Crm::AccountScoped

  RESULTS = %w[answered no_answer voicemail callback not_interested wrong_number busy whatsapp visit scheduled other].freeze
  ERP_STATUSES = %w[none concluded created failed].freeze
  # como o resultado vai escrito na observação do follow-up do ERP (a tela traduz pelo i18n)
  RESULT_LABELS = {
    'answered' => 'Falou com o cliente', 'no_answer' => 'Não atendeu', 'voicemail' => 'Caixa postal',
    'callback' => 'Pediu para retornar', 'not_interested' => 'Sem interesse', 'wrong_number' => 'Número errado',
    'busy' => 'Ocupado', 'whatsapp' => 'Falou pelo WhatsApp', 'visit' => 'Visita', 'scheduled' => 'Retorno agendado',
    'other' => 'Outro'
  }.freeze

  def self.human_result(result) = RESULT_LABELS[result.to_s]

  belongs_to :contact, optional: true
  belongs_to :opportunity, class_name: 'Outsider::Crm::Opportunity', optional: true
  belongs_to :task, class_name: 'Outsider::Crm::Task', optional: true
  belongs_to :call, class_name: 'Outsider::Voice::Call', optional: true
  belongs_to :user, optional: true
  belongs_to :next_assignee, class_name: 'User', optional: true
  belongs_to :next_task, class_name: 'Outsider::Crm::Task', optional: true

  validates :result, inclusion: { in: RESULTS }
  validates :erp_status, inclusion: { in: ERP_STATUSES }
  validates :note, length: { maximum: 5000 }
  validates :next_note, length: { maximum: 500 }
  validate :contact_or_client
  validates_same_account :contact, :opportunity, :task, :call

  # retornos marcados aqui (sem negócio e sem ERP) que ainda não foram feitos
  scope :pending_callbacks, -> { where.not(next_at: nil).where(next_task_id: nil, next_done_at: nil) }

  after_commit :broadcast_change

  def callback_pending?
    next_at.present? && next_task_id.nil? && next_done_at.nil?
  end

  private

  # o registro é de uma pessoa do chat ou, sem ela, de um cliente do ERP (follow-up de um cliente sem contato ligado)
  def contact_or_client
    return if contact_id.present? || erp_ref.to_h['cliente'].to_i.positive?

    errors.add(:contact, :blank)
  end

  def broadcast_change
    Outsider::Crm::LiveUpdates.broadcast(account_id, 'contact_log', id: id, contact_id: contact_id, opportunity_id: opportunity_id,
                                                                    user_id: user_id, assignee_id: next_assignee_id)
  end
end
