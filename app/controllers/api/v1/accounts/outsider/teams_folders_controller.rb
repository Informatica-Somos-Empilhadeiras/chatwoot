# OUTSIDER (fotos em lote): a pasta de fotos de uma mensagem do Teams aberta no Chatwoot e no app da Somos, com o acesso da
# própria pessoa à pasta (Outsider::Teams::Graph::FolderFiles).
#   show: os arquivos da pasta, no formato dos anexos de uma mensagem.
#   preview: { t: o download_url assinado de um deles }, para o visualizador do computador (página só para ler da Microsoft).
class Api::V1::Accounts::Outsider::TeamsFoldersController < Api::V1::Accounts::BaseController
  before_action :find_folder
  rescue_from ::Outsider::Teams::Graph::Client::Error, with: :render_graph_error

  def show
    render json: { payload: ::Outsider::Teams::Graph::FolderFiles.new(@link, @message, @index).list }
  end

  def preview
    data = ::Outsider::Teams::Graph::Files.read_media(params[:t])
    return head(:not_found) unless data && data['m'] == @message.id && data['f'].present?

    url = ::Outsider::Teams::Graph::Files.new(@link).preview_url(data['f'])
    render json: url ? { kind: 'preview', view_url: url } : { kind: 'none', reason: 'unsupported' }
  end

  private

  def find_folder
    @link = ::Outsider::TeamsLink.find_by!(account_id: Current.account.id, user_id: Current.user.id)
    @message = @link.threads.find(params[:id]).messages.find(params[:message_id])
    @index = params[:index].to_i
    head :not_found unless Array(@message.attachments)[@index].to_h['kind'] == 'folder'
  end

  # forbidden: a pessoa não tem acesso à pasta; gone: foi apagada ou mudou de lugar
  def render_graph_error(error)
    code = { 403 => 'forbidden', 404 => 'gone' }[error.status.to_i] || 'graph'
    render json: { error: code }, status: code == 'graph' ? :bad_gateway : :not_found
  end
end
