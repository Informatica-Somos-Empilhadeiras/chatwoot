# OUTSIDER: entrega as fotos de endereço fixo (ver app/services/outsider/pictures.rb).
class Outsider::PicturesController < ActionController::Base # rubocop:disable Rails/ApplicationController
  CACHE = "private, max-age=#{1.year.to_i}, immutable".freeze
  # SVG fica de fora: pode levar código dentro
  PICTURE = %r{\Aimage/(?!svg)}

  def show
    picture = find_picture
    return missing unless picture && PICTURE.match?(picture.content_type.to_s)

    response.headers['Cache-Control'] = CACHE
    deliver(picture)
  rescue ActiveSupport::MessageVerifier::InvalidSignature, ActiveRecord::RecordNotFound, ActionController::MissingFile
    missing
  rescue StandardError => e
    Rails.logger.warn "[outsider] foto #{params[:filename]}: #{e.class} #{e.message}"
    missing
  end

  private

  # sem guardar: se o arquivo voltar, a foto aparece na próxima vez
  def missing
    response.headers['Cache-Control'] = 'no-store'
    head :not_found
  end

  # o arquivo guardado (o original ou a redução, que é feita na primeira vez que alguém pede)
  def find_picture
    return unless Outsider::Pictures::SIZES.key?(params[:size])

    blob = ActiveStorage::Blob.find_signed!(params[:signed_id])
    reduction = Outsider::Pictures::SIZES[params[:size]]
    reduction ? blob.representation(reduction).processed.image : blob
  end

  def deliver(picture)
    options = { type: picture.content_type, filename: picture.filename.to_s, disposition: 'inline' }
    # no disco da VPS o arquivo sai direto, sem passar inteiro pela memória do Rails
    if picture.service.respond_to?(:path_for)
      send_file(picture.service.path_for(picture.key), **options)
    else
      send_data(picture.download, **options)
    end
  end
end
