# OUTSIDER: fotos com endereço fixo, que o navegador e o app guardam (ver app/services/outsider/pictures.rb)
Rails.application.config.to_prepare do
  Avatarable.prepend(Outsider::Pictures::Avatar) unless Avatarable < Outsider::Pictures::Avatar
end

Rails.autoloaders.main.on_load('Attachment') do |klass, _path|
  klass.prepend(Outsider::Pictures::Thumb) unless klass < Outsider::Pictures::Thumb
end

Rails.application.routes.prepend do
  get 'outsider/fotos/:signed_id/:size/:filename', to: 'outsider/pictures#show', as: :outsider_picture, format: false,
                                                   constraints: { signed_id: %r{[^/]+}, filename: %r{[^/]+} }
end
