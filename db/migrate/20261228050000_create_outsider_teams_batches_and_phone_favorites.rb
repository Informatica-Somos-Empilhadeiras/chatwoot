# OUTSIDER (app Somos Chat): duas tabelas novas (rollback remove as duas; nada que já existe muda).
#   outsider_teams_batches: envio de dezenas de fotos para o Teams. As fotos ficam no Chatwoot só até o Teams confirmar
#     (Outsider::Teams::Batches); aqui fica a lista delas (items), a legenda e o andamento.
#   outsider_phone_favorites: os favoritos do telefone de cada pessoa (antes ficavam só no aparelho e sumiam).
class CreateOutsiderTeamsBatchesAndPhoneFavorites < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/MethodLength
    create_table :outsider_teams_batches do |t|
      t.bigint :account_id, null: false
      t.bigint :user_id, null: false
      t.bigint :thread_id, null: false
      # chave criada no celular: repetir o pedido (sinal ruim) não cria outro envio
      t.string :client_key, limit: 60, null: false
      # uploading | sending | done | failed | cancelled
      t.string :status, limit: 20, null: false, default: 'uploading'
      t.text :caption
      t.string :reply_to_graph_id
      t.jsonb :quote
      # [{ n, name, size, type, state, blob_id, attachment, message_id, error }]
      t.jsonb :items, null: false, default: []
      t.string :error, limit: 255
      t.datetime :uploaded_at
      t.datetime :finished_at
      t.timestamps
    end
    add_index :outsider_teams_batches, [:user_id, :client_key], unique: true, name: 'idx_outsider_teams_batches_on_key'
    add_index :outsider_teams_batches, [:thread_id, :status], name: 'idx_outsider_teams_batches_on_thread'
    add_index :outsider_teams_batches, [:status, :updated_at], name: 'idx_outsider_teams_batches_on_status'

    create_table :outsider_phone_favorites do |t|
      t.bigint :account_id, null: false
      t.bigint :user_id, null: false
      t.string :number, limit: 40, null: false
      t.string :name, limit: 160
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :outsider_phone_favorites, [:account_id, :user_id, :number], unique: true, name: 'idx_outsider_phone_favorites_on_number'
  end
end
