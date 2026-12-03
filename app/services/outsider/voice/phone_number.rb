# OUTSIDER: números de telefone da central (Entrega 22). A operadora e o vendedor mandam o número de jeitos
# diferentes ("062 99999-8888", "5562999998888", "+55 62 ..."); aqui vira o número nacional (DDD + número)
# para discar e comparar, e o formato do Chatwoot (+55...) para gravar e achar o contato.
module Outsider::Voice::PhoneNumber
  # 0800, 0300 (11 dígitos) e número único nacional de 8 dígitos (3003, 3004, 4000, 4001, 4002, 4003, 4004, 4007,
  # 4020, 4062, 4090) são liberados; 0900 (pago) e internacional não. Só esses prefixos: 40xx-xxxx de outro jeito
  # é número fixo comum de cidade (ex.: 62 4052-xxxx) e continua pedindo o DDD
  SPECIAL = /\A(0800|0300)\d{7}\z|\A(300[34]|400[0-47]|4020|4062|4090)\d{4}\z/
  NATIONAL = /\A[1-9][1-9]\d{8,9}\z/

  module_function

  def digits(value)
    value.to_s.delete('^0-9')
  end

  # DDD + número (10 ou 11 dígitos), número especial liberado ou nil; "+" de outro país não passa
  def national(value)
    number = digits(value)
    return number if number.match?(SPECIAL)
    return if value.to_s.strip.start_with?('+') && !number.start_with?('55')

    # 55 ou 0 na frente de DDD + número
    number = number.sub(/\A(?:55|0)(?=\d{10,11}\z)/, '')
    number if number.match?(NATIONAL)
  end

  def e164(value)
    number = national(value)
    return if number.nil? || number.match?(SPECIAL)

    "+55#{number}"
  end

  # Número de outro país ("+1 415...", "001415..."), guardado com o "+" para o painel saber que é internacional
  # (Entrega 25); nil se for do Brasil ou não parecer internacional
  def foreign(value)
    text = value.to_s.strip
    number = digits(text)
    number = number.delete_prefix('00') if text.start_with?('00')
    return unless text.start_with?('+', '00') && number.length >= 7 && !number.start_with?('55')

    "+#{number}"
  end

  # Mesmo número com ou sem o 9 da frente: compara DDD e os 8 últimos dígitos. Número único nacional (4004 1234)
  # também vale quando a operadora o manda com um DDD na frente (11 4004 1234)
  def same?(first, second)
    a = national(first)
    b = national(second)
    return false if a.blank? || b.blank?
    return special_same?(a, b) if a.match?(SPECIAL) || b.match?(SPECIAL)

    a[0, 2] == b[0, 2] && a[-8..] == b[-8..]
  end

  def special_same?(first, second)
    short, long = [first, second].sort_by(&:length)
    short == long || (short.length == 8 && long.length == 10 && long.end_with?(short))
  end

  # (62) 99999-8888 para mostrar nos avisos; internacional e especiais como vieram
  def pretty(value)
    number = national(value)
    return value.to_s unless number&.match?(NATIONAL)

    "(#{number[0, 2]}) #{number[2..-5]}-#{number[-4..]}"
  end

  # Contato da conta com esse número; o que falou por último primeiro
  def find_contact(account, value)
    number = national(value)
    return if number.nil? || number.match?(SPECIAL)

    account.contacts.where('phone_number LIKE ?', "%#{number[-8..]}").order(Arel.sql('last_activity_at DESC NULLS LAST'))
           .find { |contact| same?(contact.phone_number, number) }
  end
end
