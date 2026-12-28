# OUTSIDER (fotos em lote): um lote por vez (até 10 fotos), para um envio grande não prender a fila; chama o próximo no
# fim. A trava evita dois lotes do mesmo envio ao mesmo tempo (a ordem das fotos se perderia).
class Outsider::Teams::Batches::SendJob < MutexApplicationJob
  queue_as :default
  retry_on_lock_conflict wait: 15.seconds, attempts: 8, on_exhaustion: :skip

  LOCK = 5.minutes.to_i

  def perform(batch_id)
    more = false
    with_lock("OUTSIDER_TEAMS_BATCH::#{batch_id}", LOCK) do
      batch = Outsider::TeamsBatch.find_by(id: batch_id)
      more = batch.present? && Outsider::Teams::Batches::Sender.new(batch).perform
    end
    self.class.perform_later(batch_id) if more
  end

  # outro trabalho segue com o envio (ou o CheckJob retoma)
  def skip(_batch_id) = nil
end
