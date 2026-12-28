# OUTSIDER: listas de conversas (abas, busca, filtros e as conversas de um contato) sem uma
# consulta por conversa.
#
# A tela original pergunta ao banco, conversa por conversa, a última mensagem, os anexos dela,
# quem mandou e quantas estão sem ler: perto de 400 consultas em cada página de 25. E a "última
# mensagem" de uma conversa parada há meses fazia o banco ler a tabela de mensagens de trás para
# a frente até achar: por isso a aba Esperando demorava segundos ou passava do limite de tempo.
#
# Encaixado nos controllers que montam essas listas (ver config/initializers/outsider_conversation_list.rb),
# junta tudo em poucas consultas logo antes de a tela ser montada. O JSON é o mesmo de sempre: a tela do
# Chatwoot não foi copiada nem alterada.
module Outsider::ConversationList
  private

  def default_render(...)
    Outsider::ConversationList::Preloader.new(@conversations, Current.account).perform if @conversations.present?
    super
  end
end
