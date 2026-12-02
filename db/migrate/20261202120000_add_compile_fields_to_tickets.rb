# Desenvolvimento: quais modulos foram alterados (pra quem compila) e se e' preciso
# compilar a DLL, que tem outro procedimento. Tickets existentes ficam sem modulos
# e sem DLL.
class AddCompileFieldsToTickets < ActiveRecord::Migration[7.1]
  def change
    add_column :tickets, :compile_modules, :string, array: true, default: [], null: false
    add_column :tickets, :compile_dll, :boolean, default: false, null: false
  end
end
