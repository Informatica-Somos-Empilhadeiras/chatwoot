# OUTSIDER: índice da "última mensagem da conversa".
#
# Sem ele, o banco procurava a última mensagem de uma conversa parada há meses lendo a tabela de
# mensagens inteira, da mais nova para a mais velha (aba Esperando da lista de conversas).
# Só acrescenta um índice, sem travar a tabela: dá para usar o chat enquanto ele é criado.
class AddOutsiderIndexToMessagesByConversation < ActiveRecord::Migration[7.1]
  disable_ddl_transaction!

  INDEX = 'outsider_idx_messages_conversation_created'.freeze

  def up
    # criar o índice pode passar dos 14 s que o Chatwoot dá a cada consulta
    limit = select_value('SHOW statement_timeout')
    execute 'SET statement_timeout = 0'
    # uma tentativa interrompida deixa um índice inválido com o mesmo nome
    remove_index :messages, name: INDEX, algorithm: :concurrently, if_exists: true if invalid_leftover?
    add_index :messages, [:conversation_id, :created_at], name: INDEX, algorithm: :concurrently, if_not_exists: true
  ensure
    execute "SET statement_timeout = '#{limit}'"
  end

  def down
    remove_index :messages, name: INDEX, algorithm: :concurrently, if_exists: true
  end

  private

  def invalid_leftover?
    select_value(<<~SQL.squish).present?
      SELECT 1 FROM pg_index JOIN pg_class ON pg_class.oid = pg_index.indexrelid
      WHERE pg_class.relname = '#{INDEX}' AND NOT pg_index.indisvalid
    SQL
  end
end
