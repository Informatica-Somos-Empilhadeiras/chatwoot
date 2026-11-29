# OUTSIDER: uma novidade para a equipe (menu Novidades). O administrador escreve título, texto (markdown simples),
# imagem/GIF/vídeo curto, quem vê (perfis de acesso; vazio = todos), o período da janela ao entrar e os passos do
# passo a passo com foco (cada passo: ponto da tela, tela a abrir antes, título e texto). Ver
# app/services/outsider/announcements.rb.
# == Schema Information
#
# Table name: outsider_announcements
#
#  id                   :bigint           not null, primary key
#  action_label         :string
#  action_path          :string
#  audience_profile_ids :jsonb            not null
#  body                 :text
#  ends_on              :date
#  kind                 :string           default("novidade"), not null
#  pinned               :boolean          default(FALSE), not null
#  published_at         :datetime
#  reset_at             :datetime
#  show_popup           :boolean          default(TRUE), not null
#  starts_on            :date
#  status               :string           default("draft"), not null
#  steps                :jsonb            not null
#  title                :string           not null
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  account_id           :bigint           not null
#  created_by_id        :bigint
#
# Indexes
#
#  index_outsider_announcements_on_account_id_and_status  (account_id,status)
#
class Outsider::Announcement < ApplicationRecord
  include Rails.application.routes.url_helpers

  self.table_name = 'outsider_announcements'

  KINDS = %w[novidade melhoria correcao aviso].freeze
  STATUSES = %w[draft published].freeze
  MAX_STEPS = 15
  MEDIA_TYPES = %w[image/png image/jpeg image/gif image/webp video/mp4 video/webm].freeze
  MAX_MEDIA = 15.megabytes

  belongs_to :account
  belongs_to :created_by, class_name: 'User', optional: true
  has_many :views, class_name: 'Outsider::AnnouncementView', dependent: :delete_all, inverse_of: :announcement
  has_one_attached :media

  validates :title, presence: true, length: { maximum: 120 }
  validates :body, length: { maximum: 5000 }
  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :action_label, length: { maximum: 40 }
  validates :action_path, length: { maximum: 300 }
  validate :steps_shape
  validate :media_shape
  validate :period_order

  scope :published, -> { where(status: 'published') }
  scope :ordered, -> { order(pinned: :desc, published_at: :desc, id: :desc) }

  def published? = status == 'published'

  def media_url
    media.attached? ? url_for(media) : nil
  end

  def media_kind
    return nil unless media.attached?

    media.content_type.to_s.start_with?('video/') ? 'video' : 'image'
  end

  def for_everyone? = Array(audience_profile_ids).empty?

  def for_profile?(profile_id)
    for_everyone? || Array(audience_profile_ids).map(&:to_i).include?(profile_id.to_i)
  end

  # a janela ao entrar só aparece dentro do período (a página guarda o histórico)
  def popup_today?(today = Time.zone.today)
    show_popup && published? && (starts_on.nil? || starts_on <= today) && (ends_on.nil? || ends_on >= today)
  end

  def started?(today = Time.zone.today)
    starts_on.nil? || starts_on <= today
  end

  private

  def steps_shape
    list = steps
    return errors.add(:steps, :invalid) unless list.is_a?(Array)
    return errors.add(:steps, :too_long) if list.size > MAX_STEPS

    errors.add(:steps, :invalid) unless list.all? { |step| step.is_a?(Hash) && step['title'].to_s.size <= 120 && step['text'].to_s.size <= 1000 }
  end

  def media_shape
    return unless media.attached?

    errors.add(:media, :invalid) unless MEDIA_TYPES.include?(media.content_type)
    errors.add(:media, :too_long) if media.blob.byte_size > MAX_MEDIA
  end

  def period_order
    errors.add(:ends_on, :invalid) if starts_on && ends_on && ends_on < starts_on
  end
end
