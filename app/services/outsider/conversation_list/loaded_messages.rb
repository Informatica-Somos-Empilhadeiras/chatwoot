# OUTSIDER: o que a lista pergunta a conversation.messages, já respondido.
#
# Só conhece as perguntas da lista (última mensagem, última que não é aviso, última recebida).
# Qualquer outra vai para as mensagens de verdade: se uma atualização do Chatwoot mudar a tela,
# ela continua certa e só volta a consultar o banco naquele pedaço.
class Outsider::ConversationList::LoadedMessages
  # um recorte das mensagens do qual só se conhece uma das pontas
  class Slice
    def initialize(relation, known)
      @relation = relation
      @known = known
    end

    def first(*args)
      answer(:first, args)
    end

    def last(*args)
      answer(:last, args)
    end

    def respond_to_missing?(name, include_private = false)
      @relation.call.respond_to?(name, include_private) || super
    end

    def method_missing(name, ...)
      @relation.call.public_send(name, ...)
    end

    private

    def answer(edge, args)
      return @known[edge] if args.empty? && @known.key?(edge)

      @relation.call.public_send(edge, *args)
    end
  end

  def initialize(relation, account_id, newest)
    @relation = relation
    @account_id = account_id
    @newest = newest
  end

  # a tela sempre recorta pela conta da própria conversa; os outros recortes são consultas novas
  def where(*args, **conditions)
    return self if args.empty? && conditions == { account_id: @account_id }

    @relation.call.where(*args, **conditions)
  end

  # anexos e arquivos já vieram junto
  def includes(*)
    self
  end

  def last(*args)
    args.empty? ? @newest[:any] : @relation.call.last(*args)
  end

  def non_activity_messages
    Slice.new(-> { @relation.call.non_activity_messages }, first: @newest[:non_activity])
  end

  def incoming
    Slice.new(-> { @relation.call.incoming }, last: @newest[:incoming])
  end

  def respond_to_missing?(name, include_private = false)
    @relation.call.respond_to?(name, include_private) || super
  end

  def method_missing(name, ...)
    @relation.call.public_send(name, ...)
  end
end
