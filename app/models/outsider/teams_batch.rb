# OUTSIDER (fotos em lote): um envio de dezenas de fotos para um chat ou canal do Teams. O celular manda as fotos (uma por
# pedido), o Chatwoot guarda só enquanto a fila anda e manda ao Teams num bloco só, em ordem (Outsider::Teams::Batches).
#   status: uploading (chegando do celular), sending (indo para o Teams), done, failed (alguma não foi e está guardada
#     para tentar de novo) e cancelled.
#   items: uma linha por foto: n (posição, de 0), name, size, type, state e, conforme anda, blob_id (a cópia guardada),
#     attachment (o arquivo já no OneDrive/SharePoint), message_id (a mensagem do Teams em que ela foi) e error.
#     state: waiting (ainda no celular), stored (no Chatwoot), sent (no Teams), failed e discarded.
#   folder: a pasta do Teams em que as fotos ficam (Outsider::Teams::Batches::Folder), vazio quando vão soltas na mensagem.
class Outsider::TeamsBatch < ApplicationRecord
  self.table_name = 'outsider_teams_batches'

  STATUSES = %w[uploading sending done failed cancelled].freeze
  STATES = %w[waiting stored sent failed discarded].freeze
  MAX_ITEMS = 100
  MAX_FILE = 25.megabytes
  MAX_TOTAL = 400.megabytes
  # anexos por mensagem no aplicativo do Teams (limite que a Microsoft documenta; ver Outsider::Teams::Batches::Sender)
  LOT = 10

  belongs_to :account
  belongs_to :user
  belongs_to :thread, class_name: 'Outsider::TeamsThread', inverse_of: :batches

  validates :status, inclusion: { in: STATUSES }
  validates :client_key, presence: true, length: { maximum: 60 }, uniqueness: { scope: :user_id }
  validates :caption, length: { maximum: 20_000 }
  before_destroy :purge_files

  scope :active, -> { where(status: %w[uploading sending failed]) }

  def active? = status.in?(%w[uploading sending])
  def quick? = items.size <= Outsider::Teams::Batches::QUICK

  def items_in(*states)
    items.select { |item| states.include?(item['state']) }
  end

  # fotos que contam no total (as descartadas saem da conta)
  def total = items.count { |item| item['state'] != 'discarded' }
  def sent_count = items_in('sent').size
  def message_ids = items.filter_map { |item| item['message_id'] }.uniq

  # muda uma foto sem perder as outras que estão chegando ao mesmo tempo (o celular manda até 3 juntas)
  def change_items!(numbers, attributes = {})
    numbers = Array(numbers)
    with_lock do
      list = items.map do |item|
        if numbers.include?(item['n'])
          item.merge(block_given? ? yield(item) : attributes)
        else
          item
        end
      end
      update!(items: list.map(&:compact))
    end
  end

  # apaga as cópias guardadas (de todas ou das fotos ditas) e tira o blob_id delas
  def purge_files(numbers = nil)
    chosen = items.select { |item| item['blob_id'].present? && (numbers.nil? || numbers.include?(item['n'])) }
    ActiveStorage::Blob.where(id: chosen.pluck('blob_id')).find_each(&:purge)
    change_items!(chosen.pluck('n'), 'blob_id' => nil) if chosen.any? && persisted? && !destroyed_by_association
    true
  end
end
