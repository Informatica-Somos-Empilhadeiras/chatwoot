# OUTSIDER: Novidades (anúncios para a equipe, com passo a passo com foco) e quem viu cada uma. Só cria tabelas novas.
class CreateOutsiderAnnouncements < ActiveRecord::Migration[7.1]
  def change
    create_table :outsider_announcements do |t|
      t.bigint :account_id, null: false
      t.bigint :created_by_id
      t.string :title, null: false
      t.string :kind, null: false, default: 'novidade'
      t.text :body
      t.string :status, null: false, default: 'draft'
      t.boolean :show_popup, null: false, default: true
      t.boolean :pinned, null: false, default: false
      t.jsonb :audience_profile_ids, null: false, default: []
      t.jsonb :steps, null: false, default: []
      t.string :action_label
      t.string :action_path
      t.date :starts_on
      t.date :ends_on
      t.datetime :published_at
      t.datetime :reset_at
      t.timestamps
    end
    add_index :outsider_announcements, [:account_id, :status]

    create_table :outsider_announcement_views do |t|
      t.bigint :account_id, null: false
      t.bigint :announcement_id, null: false
      t.bigint :user_id, null: false
      t.datetime :seen_at, null: false
      t.datetime :tour_done_at
      t.timestamps
    end
    add_index :outsider_announcement_views, [:announcement_id, :user_id], unique: true, name: 'index_outsider_announcement_views_unique'
    add_index :outsider_announcement_views, [:account_id, :user_id]
  end
end
