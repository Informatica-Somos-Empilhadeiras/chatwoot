# OUTSIDER (fotos em lote): uma vez por dia apaga as fotos que falharam e ninguém reenviou em 7 dias, e as linhas dos
# envios com mais de 30 dias.
class Outsider::Teams::Batches::CleanupJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    batches = Outsider::Teams::Batches
    Outsider::TeamsBatch.where(status: %w[failed uploading], updated_at: ...batches::KEEP_FILES.ago).find_each do |batch|
      batches.discard(batch)
    rescue StandardError => e
      Rails.logger.error("[outsider_teams_batches] cleanup batch=#{batch.id} #{e.class}: #{e.message}")
    end
    Outsider::TeamsBatch.where(status: %w[done cancelled], updated_at: ...batches::KEEP_ROWS.ago).find_each(&:destroy)
  end
end
