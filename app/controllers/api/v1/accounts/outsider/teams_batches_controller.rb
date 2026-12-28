# OUTSIDER (fotos em lote): dezenas de fotos de uma vez para um chat ou canal do Teams (Outsider::Teams::Batches). Cada
# pessoa só vê e mexe nos próprios envios.
#   index: os últimos envios deste chat (em andamento, com falha e terminados: as fotos deles formam um álbum só na tela).
#   create: { client_key, caption, folder, reply_to_graph_id, quote_id, files: [{ name, size, type }] }. folder: o nome da pasta
#     em que as fotos ficam no Teams (vazio: vão soltas na mensagem).
#   create_now: poucas fotos num pedido só: payload (o mesmo do create, em JSON) + photo_0, photo_1...; já começa a mandar.
#   files: uma foto (number + file); finish: acabou de mandar; retry: tentar de novo as que falharam;
#   destroy: cancelar (enquanto sobe) ou descartar as que falharam.
class Api::V1::Accounts::Outsider::TeamsBatchesController < Api::V1::Accounts::BaseController
  before_action :find_thread, only: [:index, :create, :create_now]
  before_action :read_payload, only: [:create_now]
  before_action :find_batch, except: [:index, :create, :create_now]
  rescue_from ::Outsider::Teams::Batches::Invalid, with: :render_invalid

  def index
    recent = @thread.batches.where(user_id: Current.user.id).where.not(status: 'cancelled').order(:id).last(20)
    render json: { payload: recent.map { |batch| batches.json(batch) } }
  end

  def show
    render json: batches.json(@batch)
  end

  def create
    return render_error('not_connected') unless my_link.status == 'active'

    batch = batches.create(**batch_options)
    batches.notify(batch)
    render json: batches.json(batch), status: :created
  end

  def create_now
    return render_error('not_connected') unless my_link.status == 'active'

    photos = files_param.each_index.index_with { |number| params.require("photo_#{number}") }
    raise ::Outsider::Teams::Batches::Invalid, 'too_many_files' if photos.size > ::Outsider::Teams::Batches::QUICK

    render json: batches.json(batches.send_now(photos: photos, **batch_options)), status: :created
  end

  def files
    batches.store(@batch, params.require(:number).to_i, params.require(:file))
    batches.notify(@batch)
    render json: batches.json(@batch)
  end

  def finish
    render json: batches.json(batches.start(@batch))
  end

  def retry
    render json: batches.json(batches.retry(@batch))
  end

  def destroy
    render json: batches.json(batches.discard(@batch))
  end

  private

  def batches = ::Outsider::Teams::Batches

  def my_link
    @my_link ||= ::Outsider::TeamsLink.find_by(account_id: Current.account.id, user_id: Current.user.id)
  end

  def find_thread
    return render_error('not_connected', :not_found) unless my_link

    @thread = my_link.threads.find(params[:id])
  end

  def find_batch
    @batch = ::Outsider::TeamsBatch.find_by!(account_id: Current.account.id, user_id: Current.user.id, id: params[:id])
  end

  def batch_options
    { user: Current.user, thread: @thread, client_key: params.require(:client_key), files: files_param, caption: params[:caption],
      folder: params[:folder],
      reply_to_graph_id: reply_target, quote: quoted_message }
  end

  # junto com as fotos (multipart), os dados do envio vêm num campo só
  def read_payload
    params.merge!(JSON.parse(params.require(:payload)).slice('client_key', 'caption', 'reply_to_graph_id', 'quote_id', 'files'))
  rescue JSON::ParserError
    render_error('empty')
  end

  def files_param
    Array(params[:files]).filter_map { |file| file.permit(:name, :size, :type).to_h if file.respond_to?(:permit) }
  end

  # no canal: resposta dentro de uma publicação que existe
  def reply_target
    target = params[:reply_to_graph_id].presence
    return nil unless target && @thread.channel?

    @thread.messages.exists?(graph_id: target) ? target : raise(::Outsider::Teams::Batches::Invalid, 'reply_to')
  end

  def quoted_message
    return nil if params[:quote_id].blank?

    quoted = @thread.messages.find_by(id: params[:quote_id])
    raise ::Outsider::Teams::Batches::Invalid, 'reply_to' unless quoted&.graph_id

    text = (quoted.content.presence || Array(quoted.attachments).first.to_h['name']).to_s.squish.first(300)
    { 'graph_id' => quoted.graph_id, 'sender' => quoted.mine ? my_link.display_name.to_s : quoted.sender_name.to_s, 'text' => text,
      'message_id' => quoted.id }
  end

  def render_invalid(error)
    render_error(error.message)
  end

  def render_error(code, status = :unprocessable_entity)
    render json: { error: code, message: code }, status: status
  end
end
