# OUTSIDER: quando uma pessoa viu uma novidade (e se terminou o passo a passo). "Mostrar de novo para todos" não apaga
# nada: a visita anterior ao reset_at da novidade deixa de contar. Ver app/services/outsider/announcements.rb.
# == Schema Information
#
# Table name: outsider_announcement_views
#
#  id              :bigint           not null, primary key
#  seen_at         :datetime         not null
#  tour_done_at    :datetime
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  account_id      :bigint           not null
#  announcement_id :bigint           not null
#  user_id         :bigint           not null
#
# Indexes
#
#  index_outsider_announcement_views_on_account_id_and_user_id  (account_id,user_id)
#  index_outsider_announcement_views_unique                     (announcement_id,user_id) UNIQUE
#
class Outsider::AnnouncementView < ApplicationRecord
  self.table_name = 'outsider_announcement_views'

  belongs_to :account
  belongs_to :user
  belongs_to :announcement, class_name: 'Outsider::Announcement', inverse_of: :views
end
