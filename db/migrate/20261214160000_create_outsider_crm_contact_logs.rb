# OUTSIDER (Agenda): cada contato registrado depois de uma ligação ou conversa ("Registrar contato" da Agenda do CRM, da
# página da pessoa e do painel do chat). Guarda o resultado, a observação, a ligação (quando houve), o negócio e a tarefa
# concluída, o follow-up do ERP que ele concluiu e o próximo retorno. O próximo retorno vira tarefa do negócio quando há
# negócio; sem negócio (e sem gravar no ERP) ele fica aqui mesmo (next_at) e aparece na Agenda até ser feito.
# Só cria a tabela nova (rollback remove).
class CreateOutsiderCrmContactLogs < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/MethodLength
    create_table :outsider_crm_contact_logs do |t|
      t.bigint :account_id, null: false
      t.bigint :contact_id
      t.bigint :opportunity_id
      t.bigint :task_id
      t.bigint :call_id
      t.bigint :user_id
      t.string :result, limit: 30, null: false
      t.text :note
      # follow-up do ERP: { company, origem, codigo, sequencia, cliente, cliente_nome, kind }
      t.jsonb :erp_ref, null: false, default: {}
      # none | concluded | created | failed (e a mensagem do ERP quando falhou)
      t.string :erp_status, limit: 20, null: false, default: 'none'
      t.string :erp_message, limit: 255
      t.datetime :next_at
      t.string :next_note, limit: 500
      t.bigint :next_assignee_id
      t.bigint :next_task_id
      t.datetime :next_done_at
      t.timestamps
    end
    add_index :outsider_crm_contact_logs, [:account_id, :contact_id, :created_at], name: 'idx_ocrm_contact_logs_on_contact'
    add_index :outsider_crm_contact_logs, [:account_id, :opportunity_id], name: 'idx_ocrm_contact_logs_on_opportunity'
    add_index :outsider_crm_contact_logs, :call_id, name: 'idx_ocrm_contact_logs_on_call'
    add_index :outsider_crm_contact_logs, [:account_id, :next_assignee_id, :next_done_at], name: 'idx_ocrm_contact_logs_on_next'
  end
end
