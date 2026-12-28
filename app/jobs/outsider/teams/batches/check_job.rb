# OUTSIDER (fotos em lote): acompanha um envio que não acabou. O celular parou de mandar (app fechado, sem sinal): acorda o app
# por um aviso silencioso, cada vez mais espaçado, e espera por ele; depois de um dia segue com as fotos que chegaram. O
# envio parou no servidor (reinício no meio): retoma de onde estava.
class Outsider::Teams::Batches::CheckJob < ApplicationJob
  queue_as :low

  FIRST = 2.minutes
  LONGEST = 1.hour

  def perform(batch_id)
    batch = Outsider::TeamsBatch.find_by(id: batch_id)
    return unless batch&.active?

    batch.status == 'uploading' ? wait_for_phone(batch) : resume(batch)
  end

  private

  def wait_for_phone(batch)
    quiet = Time.current - (batch.uploaded_at || batch.created_at)
    return Outsider::Teams::Batches.start(batch) if quiet > Outsider::Teams::Batches::WAIT_FOR_PHONE

    Outsider::Push::PhotosWake.new(batch.user).perform if quiet > FIRST / 2
    again(batch, quiet.clamp(FIRST, LONGEST))
  end

  def resume(batch)
    stalled = Outsider::Teams::Batches::STALLED
    Outsider::Teams::Batches::SendJob.start(batch) if batch.updated_at < (stalled - 1.minute).ago
    again(batch, stalled)
  end

  def again(batch, wait)
    self.class.set(wait: wait).perform_later(batch.id)
  end
end
