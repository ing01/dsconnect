# Uma aba da planilha: o nome, o cabecalho, quantas linhas tem e como percorre-las.
#
# `producer` recebe um bloco e entrega cada linha (um array na ordem do cabecalho).
# Percorrer por bloco, em lotes, e' o que impede de carregar a tabela inteira na
# memoria.
DataExports::Sheet = Struct.new(:name, :headers, :count, :producer, keyword_init: true) do
  def each_row(&block)
    producer.call(&block)
  end
end
