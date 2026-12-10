# OUTSIDER: o relatório dos técnicos visto por um vendedor (Outsider::Erp::TechnicianReport): só o que é dele. Em cada
# pedido, vale o vendedor da OS de cada técnico; linha sem vendedor na OS vale pelo vendedor do pedido. Pedido com OS de
# outros vendedores fica só com as linhas dele, e "peso" diz a parte do pedido que é dele (para os totais). Pedido sem
# técnico (sem OS no ERP) vale pelo vendedor do pedido. Código 0 (pessoa sem usuário do ERP nas Configurações): nada.
class Outsider::Erp::TechnicianReport::SellerFilter
  def initialize(code)
    @code = code.to_i
  end

  def apply(raw)
    {
      'attributed' => with_lines(raw['attributed']), 'pending' => with_lines(raw['pending']),
      'unattributed' => raw['unattributed'].select { |sale| mine?(sale['vendedor_codigo']) }
    }
  end

  private

  def mine?(code) = @code.positive? && code.to_i == @code

  def with_lines(sales)
    sales.filter_map do |sale|
      lines = sale['linhas'].select { |line| mine?(line_seller(sale, line)) }
      next if lines.empty?

      total = sale['linhas'].sum { |line| line['parte'].to_f }
      own = lines.sum { |line| line['parte'].to_f }
      sale.merge('linhas' => lines, 'peso' => total.positive? ? (own / total).round(4) : 1)
    end
  end

  def line_seller(sale, line)
    line['vendedor_codigo'].to_i.positive? ? line['vendedor_codigo'] : sale['vendedor_codigo']
  end
end
