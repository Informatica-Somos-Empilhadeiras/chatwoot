# OUTSIDER (app Android): de quem é o aviso: nome, foto e um código fixo da pessoa. Com o código, o app guarda a foto no
# celular (o próximo aviso dela já nasce com a foto, mesmo com sinal ruim) e o Android junta os avisos da mesma pessoa.
# Colega sem foto no Chatwoot aparece com a do Microsoft 365, se conectou o Teams; sem foto nenhuma, ficam as iniciais.
module Outsider::Push::Face
  module_function

  def of(person, account = nil)
    case person
    when Contact then { person: person.name, person_id: "contact:#{person.id}", photo: person.avatar_url.presence }
    when User then { person: person.name, person_id: "user:#{person.id}", photo: person.avatar_url.presence || teams_photo(person, account) }
    else {}
    end
  end

  # quem escreveu no Teams, com a foto que a própria pessoa avisada (link) pode ver
  def of_teams(link, ms_id, name)
    { person: name, person_id: ms_id.present? ? "teams:#{ms_id}" : nil, photo: Outsider::Teams::Graph::Photo.url(link, ms_id) }.compact
  end

  def teams_photo(user, account)
    link = account && Outsider::TeamsLink.active.find_by(account_id: account.id, user_id: user.id)
    Outsider::Teams::Graph::Photo.url(link, link&.ms_user_id)
  end
end
