# OUTSIDER: o texto do aviso: a mensagem, ou "📷 Foto", "🎤 Áudio", "📄 nome do arquivo" quando vem só o anexo.
module Outsider::Push::Text
  module_function

  def of_message(message)
    text = message.content.to_s.squish
    return text if text.present?

    files = message.attachments.to_a
    return '' if files.empty?

    many_photos(files.map(&:file_type)) || of_file(files.first.file_type, files.first.file&.filename&.to_s)
  end

  # "📷 10 fotos" quando a mensagem só tem fotos
  def many_photos(kinds)
    "📷 #{kinds.size} fotos" if kinds.size > 1 && kinds.uniq == ['image']
  end

  def of_file(type, name = nil)
    case type.to_s
    when 'image' then '📷 Foto'
    when 'audio' then '🎤 Áudio'
    when 'video' then '🎬 Vídeo'
    when 'location' then '📍 Localização'
    when 'contact' then '👤 Contato'
    else "📄 #{name.presence || 'Arquivo'}"
    end
  end

  def of_teams(message)
    text = message.content.to_s.squish
    return text if text.present?

    files = Array(message.attachments)
    return '' if files.empty?

    many_photos(files.pluck('kind')) || of_teams_file(files.first)
  end

  def of_teams_file(file)
    return '📷 Foto' if file['kind'] == 'image'
    return '🎤 Áudio' if Outsider::Teams::Graph::Files.audio?(file['name'])

    "📄 #{file['name'].presence || 'Arquivo'}"
  end
end
