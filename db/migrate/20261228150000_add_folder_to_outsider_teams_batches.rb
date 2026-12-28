# OUTSIDER (fotos em lote): só acrescenta uma coluna. folder: a pasta em que as fotos do envio ficam no Teams (aba
# "Compartilhado"), { name, url, drive_id, item_id, before }; vazio quando elas vão soltas na mensagem.
class AddFolderToOutsiderTeamsBatches < ActiveRecord::Migration[7.1]
  def change
    add_column :outsider_teams_batches, :folder, :jsonb
  end
end
