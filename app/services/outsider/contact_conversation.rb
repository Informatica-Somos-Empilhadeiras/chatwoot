# OUTSIDER (Contatos): o botão "Abrir conversa" da página da pessoa e da Agenda. Leva para a conversa aberta do contato;
# se a mais recente estiver resolvida, reabre; se ele não tiver conversa, cria uma nova na caixa em que ele falou por
# último. Conversa sem responsável fica com quem clicou. inbox_id escolhe a caixa (ex.: o WhatsApp do "Avisar no WhatsApp").
class Outsider::ContactConversation
  class NoInbox < StandardError; end

  OPEN = %w[open pending snoozed].freeze

  def initialize(account_user, contact)
    @account_user = account_user
    @account = account_user.account
    @contact = contact
  end

  def open(inbox_id: nil)
    conversations = @account.conversations.where(contact_id: @contact.id)
    conversations = conversations.where(inbox_id: inbox_id) if inbox_id.present?
    current = conversations.where(status: OPEN).order(last_activity_at: :desc).first
    return result(current, 'opened') if current

    latest = conversations.order(last_activity_at: :desc).first
    return result(reopen(latest), 'reopened') if latest

    result(create(inbox_id), 'created')
  end

  private

  def result(conversation, action)
    claim(conversation)
    { display_id: conversation.display_id, inbox_id: conversation.inbox_id, action: action }
  end

  def reopen(conversation)
    conversation.update!(status: :open)
    conversation
  end

  def create(inbox_id)
    contact_inboxes = @contact.contact_inboxes.joins(:inbox).where(inboxes: { account_id: @account.id })
    contact_inboxes = contact_inboxes.where(inbox_id: inbox_id) if inbox_id.present?
    contact_inbox = contact_inboxes.order(updated_at: :desc).first
    raise NoInbox unless contact_inbox

    ConversationBuilder.new(params: ActionController::Parameters.new(status: 'open'), contact_inbox: contact_inbox).perform
  end

  # quem abre a conversa sem responsável fica com ela (como o "Atribuir a mim")
  def claim(conversation)
    return if conversation.assignee_id.present?
    return unless conversation.inbox.inbox_members.exists?(user_id: @account_user.user_id) || @account_user.administrator?

    conversation.update!(assignee_id: @account_user.user_id)
  end
end
