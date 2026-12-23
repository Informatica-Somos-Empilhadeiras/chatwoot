# OUTSIDER (app Android): a pessoa saiu do Chatwoot no app Somos Chat. O app não tem mais o login, só o token do Firebase
# deste aparelho, que só ele conhece: com ele o aparelho sai da lista e para de receber os avisos dessa pessoa.
class Outsider::PushAppDevicesController < ActionController::API
  def destroy
    token = params[:token].to_s
    return head :unprocessable_entity if token.length < 20

    NotificationSubscription.browser_push.where(identifier: "#{Outsider::Push::Fcm::PREFIX}#{token}").destroy_all
    head :no_content
  end
end
