# OUTSIDER (fotos em lote): passa a cada 10 minutos por um envio que não acabou. O celular parou de mandar (app fechado,
# sem sinal): segue com as fotos que chegaram. O envio parou no servidor (reinício no meio): retoma de onde estava.
class Outsider::Teams::Batches::CheckJob < ApplicationJob
  queue_as :low

  def perform(batch_id)
    batch = Outsider::TeamsBatch.find_by(id: batch_id)
    return unless batch&.active?

    stalled = Outsider::Teams::Batches::STALLED
    if batch.updated_at < (stalled - 1.minute).ago
      batch.status == 'uploading' ? Outsider::Teams::Batches.start(batch) : Outsider::Teams::Batches::SendJob.perform_later(batch.id)
    end
    self.class.set(wait: stalled).perform_later(batch.id) if batch.reload.active?
  end
end
