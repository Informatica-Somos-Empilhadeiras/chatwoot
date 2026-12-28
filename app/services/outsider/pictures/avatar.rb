# OUTSIDER: foto de perfil (contato, agente, caixa de entrada, robô) com endereço fixo.
module Outsider::Pictures::Avatar
  def avatar_url
    Outsider::Pictures.url(avatar) || ''
  end
end
