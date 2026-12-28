# OUTSIDER: miniatura das imagens das conversas com endereço fixo.
module Outsider::Pictures::Thumb
  def thumb_url
    (image? && Outsider::Pictures.url(file)) || super
  end
end
