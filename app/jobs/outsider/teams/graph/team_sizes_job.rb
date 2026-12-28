# OUTSIDER (Teams com jeito de WhatsApp): conta as pessoas das equipes (Outsider::Teams::Graph::TeamSizes).
class Outsider::Teams::Graph::TeamSizesJob < ApplicationJob
  queue_as :low

  def perform(link_id, team_ids)
    link = Outsider::TeamsLink.find_by(id: link_id)
    return unless link&.status == 'active'

    Outsider::Teams::Graph::TeamSizes.new(link).refresh(team_ids)
  end
end
