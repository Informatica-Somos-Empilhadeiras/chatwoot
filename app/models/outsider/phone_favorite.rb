# OUTSIDER (app Somos Chat): um favorito do telefone (a estrela em Ramais, Recentes, Contatos e Teclado). Fica no
# servidor, por pessoa e conta: não some ao limpar o app, trocar de celular ou abrir no computador.
class Outsider::PhoneFavorite < ApplicationRecord
  self.table_name = 'outsider_phone_favorites'

  MAX_PER_USER = 100

  belongs_to :account
  belongs_to :user

  before_validation { self.number = self.class.digits(number) }
  validates :number, presence: true, length: { maximum: 40 }, uniqueness: { scope: [:account_id, :user_id] }
  validates :name, length: { maximum: 160 }

  scope :ordered, -> { order(:position, :id) }

  def self.digits(value)
    value.to_s.delete('^0-9*#')
  end

  # o mesmo número com ou sem 55 na frente conta como um só (compara os 10 últimos dígitos); ramal compara inteiro
  def self.same?(first, second)
    a = digits(first)
    b = digits(second)
    return false if a.empty? || b.empty?
    return a == b if a.length <= 4 || b.length <= 4

    a.last(10) == b.last(10)
  end
end
