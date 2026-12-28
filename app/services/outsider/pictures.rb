# OUTSIDER: endereço fixo para as fotos (perfil, miniaturas, logo e fundo da conta).
#
# O endereço do Chatwoot para uma foto é um redirecionamento que vale 5 minutos e leva a outro
# endereço que muda toda vez: a mesma foto era baixada de novo o dia inteiro, em cada computador e
# celular, e cada uma custava dois pedidos ao servidor. Aqui o endereço depende só do arquivo, e um
# arquivo nunca muda (foto nova é arquivo novo): o navegador e o app guardam de vez.
#
# A proteção é a de sempre: o endereço leva o código do arquivo assinado pelo servidor.
# Quem entrega é o Outsider::PicturesController.
module Outsider::Pictures
  # a mesma redução que o Chatwoot já faz: aproveita as que estão prontas no disco
  SIZES = { 'perfil' => { resize_to_fill: [250, nil] }, 'original' => nil }.freeze

  module_function

  # nil quando o arquivo não é uma imagem que dá para reduzir
  def url(file, size: 'perfil')
    return unless file.attached?
    return if SIZES.fetch(size) && !file.representable?

    helpers.outsider_picture_url(**address(file, size))
  end

  def path(file, size: 'original')
    helpers.outsider_picture_path(**address(file, size)) if file.attached?
  end

  def address(file, size)
    { signed_id: file.blob.signed_id, size: size, filename: file.filename.sanitized.presence || 'foto' }
  end

  def helpers
    Rails.application.routes.url_helpers
  end
end
