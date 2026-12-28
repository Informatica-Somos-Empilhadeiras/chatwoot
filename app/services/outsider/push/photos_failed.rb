# OUTSIDER (fotos em lote): aviso (push) para quem mandou as fotos quando alguma não foi para o Teams. A pessoa pode já ter
# fechado o app, e a cópia das que faltaram só fica guardada por 7 dias.
class Outsider::Push::PhotosFailed
  def initialize(batch)
    @batch = batch
    @thread = batch.thread
  end

  def perform
    return 0 unless Outsider::Push.enabled?

    Outsider::Push::Sender.new(@batch.user).deliver(payload)
  end

  private

  def body
    failed = @batch.items_in('failed').size
    "#{failed} de #{@batch.total} #{failed == 1 ? 'não foi' : 'não foram'} para o Teams. Toque para tentar de novo."
  end

  def payload
    area = @thread.kind == 'channel' ? 'channels' : 'chats'
    Outsider::Push.payload(
      kind: 'teams', title: "⚠️ Fotos não enviadas · #{@thread.title.presence || 'Teams'}", body: body, tag: "photos-#{@batch.id}",
      url: "#{Outsider::Push.site}/app/accounts/#{@batch.account_id}/teams/#{area}/#{@thread.id}"
    )
  end
end
